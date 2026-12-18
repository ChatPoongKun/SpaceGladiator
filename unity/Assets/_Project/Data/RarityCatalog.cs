using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace SpaceGladiator.Data
{
    public sealed class RarityDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("nameEn")] public string NameEn { get; set; }
        [JsonProperty("nameKo")] public string NameKo { get; set; }
        [JsonProperty("color")] public float[] Color { get; set; } = Array.Empty<float>();
    }

    public sealed class RarityDatabase
    {
        [JsonProperty("order")] public List<string> Order { get; set; } = new List<string>();
        [JsonProperty("items")] public List<RarityDef> Items { get; set; } = new List<RarityDef>();

        private Dictionary<string, RarityDef> _byId;

        public void BuildIndex()
        {
            _byId = new Dictionary<string, RarityDef>(StringComparer.OrdinalIgnoreCase);
            foreach (var item in Items)
            {
                if (!string.IsNullOrEmpty(item?.Id))
                    _byId[item.Id] = item;
            }
        }

        public static string Normalize(string id)
        {
            if (string.IsNullOrWhiteSpace(id)) return "NORMAL";
            string upper = id.Trim().ToUpperInvariant();
            if (upper == "COMMON") return "NORMAL";
            return upper;
        }

        public bool Contains(string id)
        {
            if (_byId == null) BuildIndex();
            return _byId.ContainsKey(Normalize(id));
        }

        public RarityDef Get(string id)
        {
            if (_byId == null) BuildIndex();
            if (_byId.TryGetValue(Normalize(id), out var def))
                return def;
            return _byId.TryGetValue("NORMAL", out var fallback) ? fallback : null;
        }
    }
}
