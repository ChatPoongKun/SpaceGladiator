using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace SpaceGladiator.Data
{
    public sealed class LocalizationDatabase
    {
        [JsonProperty("languages")] public List<string> Languages { get; set; } = new List<string>();
        [JsonProperty("defaultLanguage")] public string DefaultLanguage { get; set; } = "en";
        [JsonProperty("strings")] public Dictionary<string, Dictionary<string, string>> Strings { get; set; }
            = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);

        public string Pick(string language, string enText, string koText)
        {
            if (string.Equals(language, "ko", StringComparison.OrdinalIgnoreCase))
                return koText ?? enText ?? string.Empty;
            return enText ?? koText ?? string.Empty;
        }

        public string Get(string language, string key)
        {
            if (string.IsNullOrEmpty(key)) return string.Empty;
            string lang = string.IsNullOrEmpty(language) ? DefaultLanguage : language;

            if (Strings.TryGetValue(lang, out var table) && table.TryGetValue(key, out string localized))
                return localized;

            if (Strings.TryGetValue(DefaultLanguage, out var fallbackTable) && fallbackTable.TryGetValue(key, out string fallback))
                return fallback;

            return key;
        }
    }
}
