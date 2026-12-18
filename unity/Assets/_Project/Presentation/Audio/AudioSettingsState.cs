using System;
using System.Globalization;
using System.IO;
using System.Text;
using UnityEngine;

namespace SpaceGladiator.Presentation.Audio
{
    public enum AudioChannel
    {
        Master,
        Bgm,
        Sfx
    }

    /// <summary>
    /// Ports src/audio/audio_settings.lua: Master, BGM, and SFX volume channels
    /// with 1% quantization, ^1.5 perceptual loudness curve, and plain-text persistence.
    /// </summary>
    public sealed class AudioSettingsState
    {
        public const string SettingsFileName = "audio_settings.txt";
        public const float DefaultMaster = 1.0f;
        public const float DefaultBgm = 1.0f;
        public const float DefaultSfx = 1.0f;
        public const float Step = 0.05f;
        public const float GainExponent = 1.5f;

        public float Master { get; private set; } = DefaultMaster;
        public float Bgm { get; private set; } = DefaultBgm;
        public float Sfx { get; private set; } = DefaultSfx;

        public event Action Changed;

        public static float RoundPercent(float value)
        {
            if (float.IsNaN(value) || float.IsInfinity(value)) return 1.0f;
            float clamped = Math.Clamp(value, 0f, 1f);
            return MathF.Floor(clamped * 100f + 0.5f) / 100f;
        }

        public static float ToGain(float level)
        {
            if (float.IsNaN(level) || float.IsInfinity(level)) return 1.0f;
            float clamped = Math.Clamp(level, 0f, 1f);
            if (clamped <= 0f) return 0f;
            if (clamped >= 1f) return 1f;
            return MathF.Pow(clamped, GainExponent);
        }

        public float EffectiveBgmScale => ToGain(Master * Bgm);
        public float EffectiveSfxScale => ToGain(Master * Sfx);

        public float GetVolume(AudioChannel channel) => channel switch
        {
            AudioChannel.Master => Master,
            AudioChannel.Bgm => Bgm,
            AudioChannel.Sfx => Sfx,
            _ => 1f
        };

        public bool SetVolume(AudioChannel channel, float value)
        {
            if (float.IsNaN(value) || float.IsInfinity(value)) return false;
            float q = RoundPercent(value);
            float prev = GetVolume(channel);
            if (MathF.Abs(prev - q) <= 1e-6f) return false;

            switch (channel)
            {
                case AudioChannel.Master: Master = q; break;
                case AudioChannel.Bgm: Bgm = q; break;
                case AudioChannel.Sfx: Sfx = q; break;
            }
            Changed?.Invoke();
            return true;
        }

        public bool StepVolume(AudioChannel channel, int dir, float step = Step)
        {
            int sign = dir < 0 ? -1 : 1;
            return SetVolume(channel, GetVolume(channel) + sign * step);
        }

        public void SetAll(float master, float bgm, float sfx)
        {
            Master = RoundPercent(master);
            Bgm = RoundPercent(bgm);
            Sfx = RoundPercent(sfx);
            Changed?.Invoke();
        }

        public void ResetDefaults()
        {
            SetAll(DefaultMaster, DefaultBgm, DefaultSfx);
        }

        public static string FormatPercent(float value)
        {
            float clamped = float.IsNaN(value) || float.IsInfinity(value) ? 0f : Math.Clamp(value, 0f, 1f);
            return $"{(int)MathF.Floor(clamped * 100f + 0.5f)}%";
        }

        public string Serialize()
        {
            var sb = new StringBuilder();
            sb.AppendFormat(CultureInfo.InvariantCulture, "master={0:0.00}\n", RoundPercent(Master));
            sb.AppendFormat(CultureInfo.InvariantCulture, "bgm={0:0.00}\n", RoundPercent(Bgm));
            sb.AppendFormat(CultureInfo.InvariantCulture, "sfx={0:0.00}\n", RoundPercent(Sfx));
            return sb.ToString();
        }

        public bool TryParseAndApply(string content)
        {
            if (string.IsNullOrWhiteSpace(content)) return false;

            bool foundAny = false;
            float nextMaster = DefaultMaster;
            float nextBgm = DefaultBgm;
            float nextSfx = DefaultSfx;

            string[] lines = content.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            for (int i = 0; i < lines.Length; i++)
            {
                string line = lines[i].Trim();
                int eq = line.IndexOf('=');
                if (eq <= 0) continue;
                string key = line.Substring(0, eq).Trim().ToLowerInvariant();
                string valStr = line.Substring(eq + 1).Trim();
                if (!float.TryParse(valStr, NumberStyles.Float, CultureInfo.InvariantCulture, out float num)) continue;
                if (float.IsNaN(num) || float.IsInfinity(num) || num < 0f || num > 1f) continue;

                float q = RoundPercent(num);
                switch (key)
                {
                    case "master": nextMaster = q; foundAny = true; break;
                    case "bgm": nextBgm = q; foundAny = true; break;
                    case "sfx": nextSfx = q; foundAny = true; break;
                }
            }

            if (!foundAny) return false;
            SetAll(nextMaster, nextBgm, nextSfx);
            return true;
        }

        public static string GetDefaultFilePath() => Path.Combine(Application.persistentDataPath, SettingsFileName);

        public bool SaveToFile(string filePath = null)
        {
            string target = string.IsNullOrEmpty(filePath) ? GetDefaultFilePath() : filePath;
            try
            {
                string dir = Path.GetDirectoryName(target);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                File.WriteAllText(target, Serialize());
                return true;
            }
            catch
            {
                return false;
            }
        }

        public bool LoadFromFile(string filePath = null)
        {
            string target = string.IsNullOrEmpty(filePath) ? GetDefaultFilePath() : filePath;
            try
            {
                if (!File.Exists(target)) return false;
                string content = File.ReadAllText(target);
                return TryParseAndApply(content);
            }
            catch
            {
                return false;
            }
        }
    }
}
