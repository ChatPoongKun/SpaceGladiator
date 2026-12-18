using System;
using UnityEngine;

namespace SpaceGladiator.Presentation.Audio
{
    /// <summary>
    /// Ports src/audio/bgm.lua: continuous looping level BGM playback across stage transitions,
    /// using Resources/Audio/BGM/BGM_Level_1 with procedural ambient synth fallback.
    /// </summary>
    public sealed class ProceduralBgmPlayer : IDisposable
    {
        public const float DefaultBaseVolume = 0.45f;

        private readonly AudioSettingsState _settings;
        private AudioSource _source;
        private AudioClip _loadedClip;
        private AudioClip _synthClip;
        private float _baseVolume = DefaultBaseVolume;
        private float _pitch = 1.0f;
        private int _currentLevel;
        private bool _playing;
        private bool _paused;

        public bool IsPlaying => _playing && !_paused;
        public int CurrentLevel => _currentLevel;

        public ProceduralBgmPlayer(AudioSettingsState settings = null, AudioSource source = null)
        {
            _settings = settings ?? new AudioSettingsState();
            _source = source;
            _settings.Changed += ApplyVolume;
        }

        public void AttachSource(AudioSource source)
        {
            _source = source;
            if (_source != null)
            {
                _source.loop = true;
                _source.spatialBlend = 0f;
                ApplyVolume();
            }
        }

        public void PlayForLevel(int level)
        {
            int targetLevel = Math.Max(1, level);
            if (_playing && _currentLevel == targetLevel)
            {
                if (_paused) Resume();
                return;
            }

            _currentLevel = targetLevel;
            _playing = true;
            _paused = false;

            if (_source != null)
            {
                AudioClip clip = GetOrLoadClip(targetLevel);
                if (clip != null)
                {
                    _source.clip = clip;
                    _source.loop = true;
                    _source.pitch = _pitch;
                    ApplyVolume();
                    _source.Play();
                }
            }
        }

        public void Pause()
        {
            _paused = true;
            if (_source != null && _source.isPlaying) _source.Pause();
        }

        public void Resume()
        {
            _paused = false;
            if (_source != null && _playing) _source.UnPause();
        }

        public void Stop()
        {
            _playing = false;
            _paused = false;
            if (_source != null) _source.Stop();
        }

        public void SetPitch(float pitch)
        {
            _pitch = MathF.Max(0.35f, pitch);
            if (_source != null) _source.pitch = _pitch;
        }

        public void SetBaseVolume(float volume)
        {
            _baseVolume = Math.Clamp(volume, 0f, 1f);
            ApplyVolume();
        }

        public void ApplyVolume()
        {
            if (_source == null) return;
            float scale = _settings != null ? _settings.EffectiveBgmScale : 1f;
            _source.volume = Math.Clamp(_baseVolume * scale, 0f, 1f);
        }

        private AudioClip GetOrLoadClip(int level)
        {
            if (_loadedClip == null)
            {
                _loadedClip = Resources.Load<AudioClip>("Audio/BGM/BGM_Level_1");
            }
            if (_loadedClip != null) return _loadedClip;

            if (_synthClip == null)
            {
                const int sr = 22050;
                const int len = sr * 2;
                float[] data = new float[len];
                for (int i = 0; i < len; i++)
                {
                    float t = i / (float)sr;
                    float pad = MathF.Sin(Mathf.PI * 2f * 55f * t) * 0.25f
                              + MathF.Sin(Mathf.PI * 2f * 82.41f * t) * 0.16f
                              + MathF.Sin(Mathf.PI * 2f * 110f * t) * 0.12f;
                    data[i] = pad;
                }
                _synthClip = AudioClip.Create("SG_SynthBgmLoop", len, 1, sr, false);
                _synthClip.SetData(data, 0);
            }
            return _synthClip;
        }

        public void Dispose()
        {
            _settings.Changed -= ApplyVolume;
            if (_synthClip != null)
            {
                UnityEngine.Object.DestroyImmediate(_synthClip);
                _synthClip = null;
            }
        }
    }
}
