using System;
using System.Collections.Generic;
using UnityEngine;

namespace SpaceGladiator.Presentation.Audio
{
    public readonly struct SfxCueSpec
    {
        public readonly string Name;
        public readonly string AssetName;
        public readonly float Volume;
        public readonly float BasePitch;
        public readonly int Voices;
        public readonly float MinInterval;
        public readonly float PitchJitter;

        public SfxCueSpec(string name, string assetName, float volume, float basePitch, int voices, float minInterval, float pitchJitter)
        {
            Name = name;
            AssetName = assetName;
            Volume = volume;
            BasePitch = basePitch;
            Voices = voices;
            MinInterval = minInterval;
            PitchJitter = pitchJitter;
        }
    }

    /// <summary>
    /// Ports src/audio/sfx.lua: 32 combat/UI SFX cues with per-cue polyphony,
    /// min-interval throttling, Resources.Load AudioClip loading, and procedural PCM waveform fallback.
    /// </summary>
    public sealed class ProceduralSfxLibrary : IDisposable
    {
        private readonly Dictionary<string, SfxCueSpec> _cues = new Dictionary<string, SfxCueSpec>(StringComparer.Ordinal);
        private readonly Dictionary<string, AudioClip> _clips = new Dictionary<string, AudioClip>(StringComparer.Ordinal);
        private readonly List<AudioClip> _ownedSynthClips = new List<AudioClip>();
        private readonly Dictionary<string, float> _lastPlayedTime = new Dictionary<string, float>(StringComparer.Ordinal);
        private readonly Dictionary<string, AudioSource[]> _pools = new Dictionary<string, AudioSource[]>(StringComparer.Ordinal);
        private readonly Dictionary<string, int> _cursors = new Dictionary<string, int>(StringComparer.Ordinal);

        private Transform _audioHost;
        private AudioSettingsState _settings;
        private bool _muted;
        private float _internalClock;

        public event Action<string, float> CuePlayed;
        public IReadOnlyDictionary<string, SfxCueSpec> Cues => _cues;

        public ProceduralSfxLibrary(AudioSettingsState settings = null, Transform audioHost = null)
        {
            _settings = settings ?? new AudioSettingsState();
            _audioHost = audioHost;
            RegisterAllCues();
        }

        public void AttachHost(Transform host, AudioSettingsState settings)
        {
            _audioHost = host;
            if (settings != null) _settings = settings;
        }

        public void SetMuted(bool muted) => _muted = muted;
        public bool IsMuted => _muted;

        public void AdvanceClock(float dt)
        {
            _internalClock += Math.Max(0f, dt);
        }

        public float GetEffectiveCueVolume(string name)
        {
            if (!_cues.TryGetValue(name, out var cue)) return 0f;
            float scale = _settings != null ? _settings.EffectiveSfxScale : 1f;
            return Math.Clamp(cue.Volume * scale, 0f, 1f);
        }

        public AudioClip GetOrCreateClip(string cueName)
        {
            if (!_cues.TryGetValue(cueName, out var cue)) return null;
            if (_clips.TryGetValue(cueName, out var cached) && cached != null) return cached;

            AudioClip loaded = Resources.Load<AudioClip>($"Audio/{cue.AssetName}");
            if (loaded != null)
            {
                _clips[cueName] = loaded;
                return loaded;
            }

            AudioClip synth = SynthesizeCueClip(cueName);
            _clips[cueName] = synth;
            return synth;
        }

        public bool Play(string cueName, float pitchScale = 1f, bool notifyListeners = true)
        {
            if (_muted || string.IsNullOrEmpty(cueName)) return false;
            if (!_cues.TryGetValue(cueName, out var cue)) return false;

            float now = _internalClock;
            if (_lastPlayedTime.TryGetValue(cueName, out float last) && (now - last) < cue.MinInterval)
            {
                return false;
            }
            _lastPlayedTime[cueName] = now;

            float jitterOffset = cue.PitchJitter > 0f ? (UnityEngine.Random.value * 2f - 1f) * cue.PitchJitter : 0f;
            float pitch = MathF.Max(0.35f, (cue.BasePitch + jitterOffset) * MathF.Max(0.35f, pitchScale));

            if (_audioHost != null)
            {
                AudioSource source = AcquireSource(cue);
                AudioClip clip = GetOrCreateClip(cueName);
                if (source != null && clip != null)
                {
                    source.clip = clip;
                    source.volume = GetEffectiveCueVolume(cueName);
                    source.pitch = pitch;
                    source.Play();
                }
            }

            if (notifyListeners)
            {
                CuePlayed?.Invoke(cueName, pitchScale);
            }
            return true;
        }

        private AudioSource AcquireSource(SfxCueSpec cue)
        {
            if (!_pools.TryGetValue(cue.Name, out AudioSource[] pool))
            {
                int voices = Math.Max(1, cue.Voices);
                pool = new AudioSource[voices];
                for (int i = 0; i < voices; i++)
                {
                    var go = new GameObject($"SFX_{cue.Name}_{i}");
                    go.transform.SetParent(_audioHost, false);
                    var src = go.AddComponent<AudioSource>();
                    src.playOnAwake = false;
                    src.spatialBlend = 0f;
                    pool[i] = src;
                }
                _pools[cue.Name] = pool;
                _cursors[cue.Name] = 0;
            }

            int cursor = _cursors[cue.Name];
            AudioSource chosen = pool[cursor];
            _cursors[cue.Name] = (cursor + 1) % pool.Length;
            return chosen;
        }

        public AudioClip SynthesizeCueClip(string cueName)
        {
            const int sampleRate = 22050;
            float duration = cueName switch
            {
                "ship_destroy" or "stage_clear" or "warp_jump" => 0.48f,
                "fever_start" or "warp_arrive" => 0.36f,
                "low_shield" or "low_armor" => 0.24f,
                "ui_hover" or "ui_click" => 0.07f,
                _ => 0.16f
            };

            int sampleCount = Math.Max(256, (int)(sampleRate * duration));
            float[] samples = new float[sampleCount];

            for (int i = 0; i < sampleCount; i++)
            {
                float t = i / (float)sampleRate;
                float u = i / (float)sampleCount;
                float env = MathF.Exp(-u * 5.2f);
                float val;

                if (cueName.Contains("laser", StringComparison.Ordinal))
                {
                    float freq = Mathf.Lerp(980f, 320f, u);
                    val = MathF.Sin(Mathf.PI * 2f * freq * t) * 0.55f;
                }
                else if (cueName.Contains("destroy", StringComparison.Ordinal) || cueName.Contains("impact", StringComparison.Ordinal))
                {
                    float sub = MathF.Sin(Mathf.PI * 2f * Mathf.Lerp(150f, 45f, u) * t);
                    float noise = MathF.Sin(i * 12.9898f) * 0.45f;
                    val = (sub * 0.6f + noise * 0.4f);
                }
                else if (cueName.StartsWith("ui_", StringComparison.Ordinal))
                {
                    float freq = cueName == "ui_error" ? 210f : (cueName == "ui_equip" ? 660f : 520f);
                    val = MathF.Sin(Mathf.PI * 2f * freq * t) * 0.45f;
                }
                else if (cueName == "fever_start" || cueName == "stage_clear")
                {
                    float f1 = 440f * (u < 0.33f ? 1f : (u < 0.66f ? 1.25f : 1.5f));
                    val = MathF.Sin(Mathf.PI * 2f * f1 * t) * 0.55f;
                }
                else
                {
                    float freq = Mathf.Lerp(620f, 220f, u);
                    val = MathF.Sin(Mathf.PI * 2f * freq * t) * 0.5f;
                }

                samples[i] = Math.Clamp(val * env, -0.95f, 0.95f);
            }

            AudioClip clip = AudioClip.Create($"Synth_{cueName}", sampleCount, 1, sampleRate, false);
            clip.SetData(samples, 0);
            _ownedSynthClips.Add(clip);
            return clip;
        }

        private void RegisterAllCues()
        {
            Add("projectile", "projectile", 0.48f, 1.00f, 3, 0.03f, 0.04f);
            Add("missile", "rocket", 0.64f, 1.00f, 3, 0.04f, 0.04f);
            Add("laser", "laser", 0.54f, 1.00f, 2, 0.04f, 0.03f);
            Add("enemyProjectile", "enemy_projectile", 0.34f, 1.00f, 4, 0.045f, 0.05f);
            Add("enemyLaser", "enemy_laser", 0.36f, 1.00f, 4, 0.04f, 0.03f);
            Add("enemyOrb", "enemy_orb", 0.32f, 1.00f, 4, 0.05f, 0.04f);
            Add("impact", "impact", 0.68f, 1.00f, 3, 0.03f, 0.06f);
            Add("impact_projectile", "impact_projectile", 0.56f, 1.00f, 4, 0.025f, 0.07f);
            Add("impact_missile", "impact_missile", 0.72f, 1.00f, 4, 0.035f, 0.05f);
            Add("impact_laser", "impact_laser", 0.50f, 1.00f, 3, 0.04f, 0.06f);
            Add("player_hit_shield", "player_hit_shield", 0.72f, 1.00f, 3, 0.04f, 0.04f);
            Add("player_hit_armor", "player_hit_armor", 0.82f, 1.00f, 2, 0.05f, 0.03f);
            Add("player_hit_hull", "player_hit_hull", 0.92f, 1.00f, 2, 0.05f, 0.02f);
            Add("low_shield", "low_shield", 0.58f, 1.00f, 1, 0.40f, 0.00f);
            Add("low_armor", "low_armor", 0.68f, 1.00f, 1, 0.50f, 0.00f);
            Add("boost", "boost", 0.60f, 1.00f, 1, 0.08f, 0.02f);
            Add("boost_fail", "boost_fail", 0.58f, 1.00f, 1, 0.12f, 0.03f);
            Add("weapon_fail", "weapon_fail", 0.46f, 1.00f, 1, 0.16f, 0.02f);
            Add("ship_destroy", "ship_destroy", 0.82f, 1.00f, 1, 0.10f, 0.00f);
            Add("enemy_destroy", "enemy_destroy", 0.72f, 1.00f, 4, 0.035f, 0.08f);
            Add("enemy_warp_arrive", "enemy_warp_arrive", 0.44f, 1.00f, 3, 0.08f, 0.05f);
            Add("evasion", "evasion", 0.56f, 1.00f, 3, 0.05f, 0.05f);
            Add("fever_start", "fever_start", 0.76f, 1.00f, 1, 0.20f, 0.00f);
            Add("stage_clear", "stage_clear", 0.72f, 1.00f, 1, 0.20f, 0.00f);
            Add("shutter_close", "shutter_close", 0.68f, 1.00f, 1, 0.15f, 0.00f);
            Add("shutter_open", "shutter_open", 0.62f, 1.00f, 1, 0.15f, 0.00f);
            Add("warp_jump", "warp_jump", 0.76f, 1.00f, 1, 0.20f, 0.00f);
            Add("warp_arrive", "warp_arrive", 0.68f, 1.00f, 1, 0.20f, 0.00f);
            Add("ui_hover", "ui_hover", 0.38f, 1.00f, 2, 0.03f, 0.02f);
            Add("ui_click", "ui_click", 0.54f, 1.00f, 2, 0.03f, 0.02f);
            Add("ui_equip", "ui_equip", 0.60f, 1.00f, 2, 0.04f, 0.03f);
            Add("ui_error", "ui_error", 0.54f, 1.00f, 1, 0.06f, 0.00f);
        }

        private void Add(string name, string asset, float vol, float pitch, int voices, float minInterval, float jitter)
        {
            _cues[name] = new SfxCueSpec(name, asset, vol, pitch, voices, minInterval, jitter);
        }

        public void Dispose()
        {
            for (int i = 0; i < _ownedSynthClips.Count; i++)
            {
                if (_ownedSynthClips[i] != null) UnityEngine.Object.DestroyImmediate(_ownedSynthClips[i]);
            }
            _ownedSynthClips.Clear();
            _clips.Clear();
        }
    }
}
