using System;
using SpaceGladiator.Data;
using UnityEngine;

namespace SpaceGladiator.App
{
    /// <summary>
    /// Live KO/EN Localization & UI Font service backed by i18n.json and Resources/Fonts.
    /// Ports src/core/i18n.lua and src/core/fonts.lua.
    /// </summary>
    public sealed class LocalizationService
    {
        public const string FontApril16 = "april16_promise";
        public const string FontDrift = "drift";
        public const string FontMulmaru = "Mulmaru";

        private readonly LocalizationDatabase _locDb;
        private string _language = "ko";
        private string _fontId = FontApril16;

        public string Language => _language;
        public string FontId => _fontId;

        public event Action Changed;

        public LocalizationService(LocalizationDatabase locDb, string initialLanguage = "ko", string initialFontId = FontApril16)
        {
            _locDb = locDb;
            _language = NormalizeLang(initialLanguage);
            _fontId = IsValidFont(initialFontId) ? initialFontId : FontApril16;
        }

        public static string NormalizeLang(string lang)
        {
            return string.Equals(lang, "en", StringComparison.OrdinalIgnoreCase) ? "en" : "ko";
        }

        public static bool IsValidFont(string id)
        {
            return id == FontApril16 || id == FontDrift || id == FontMulmaru;
        }

        public void SetLanguage(string lang)
        {
            string norm = NormalizeLang(lang);
            if (_language == norm) return;
            _language = norm;
            Changed?.Invoke();
        }

        public void ToggleLanguage()
        {
            SetLanguage(_language == "ko" ? "en" : "ko");
        }

        public void SetFont(string id)
        {
            if (!IsValidFont(id) || _fontId == id) return;
            _fontId = id;
            Changed?.Invoke();
        }

        public void CycleFont(int dir = 1)
        {
            string[] order = { FontApril16, FontDrift, FontMulmaru };
            int idx = Array.IndexOf(order, _fontId);
            if (idx < 0) idx = 0;
            int next = ((idx + (dir < 0 ? -1 : 1)) % order.Length + order.Length) % order.Length;
            SetFont(order[next]);
        }

        public string Get(string key, string fallback = null)
        {
            if (string.IsNullOrEmpty(key)) return fallback ?? string.Empty;
            if (_locDb != null)
            {
                string val = _locDb.Get(_language, key);
                if (!string.IsNullOrEmpty(val) && val != key)
                {
                    return val;
                }
            }
            return fallback ?? key;
        }

        public string Pick(string enText, string koText)
        {
            return _language == "ko" ? (koText ?? enText ?? string.Empty) : (enText ?? koText ?? string.Empty);
        }

        public string GetFontLabel()
        {
            return Get($"settings.font.{_fontId}", _fontId);
        }

        public Font LoadActiveUnityFont()
        {
            string path = _fontId switch
            {
                FontDrift => "Fonts/DriftMenu",
                FontMulmaru => "Fonts/MulmaruMono",
                _ => "Fonts/April16th-Promise"
            };
            return Resources.Load<Font>(path)
                   ?? Resources.Load<Font>("Fonts/Pretendard-Regular")
                   ?? Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
        }
    }
}
