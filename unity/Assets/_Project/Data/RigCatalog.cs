using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace SpaceGladiator.Data
{
    public sealed class RigDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("nameEn")] public string NameEn { get; set; }
        [JsonProperty("nameKo")] public string NameKo { get; set; }
        [JsonProperty("rarity")] public string Rarity { get; set; }
        [JsonProperty("target")] public string Target { get; set; }
        [JsonProperty("tag")] public string Tag { get; set; }
        [JsonProperty("description")] public string Description { get; set; }
        [JsonProperty("descriptionEn")] public string DescriptionEn { get; set; }
        [JsonProperty("descriptionKo")] public string DescriptionKo { get; set; }
        [JsonProperty("modifiers")] public JObject Modifiers { get; set; }
        [JsonProperty("shipStats")] public JObject ShipStats { get; set; }
        [JsonProperty("effects")] public JObject Effects { get; set; }
        [JsonProperty("specRows")] public List<JObject> SpecRows { get; set; }
    }

    public sealed class RigDatabase
    {
        [JsonProperty("items")] public List<RigDef> Items { get; set; } = new List<RigDef>();

        private Dictionary<string, RigDef> _byId;

        public void BuildIndex()
        {
            _byId = new Dictionary<string, RigDef>(StringComparer.Ordinal);
            foreach (var item in Items)
            {
                if (item == null) continue;
                item.Rarity = RarityDatabase.Normalize(item.Rarity);
                if (!string.IsNullOrEmpty(item.Id))
                    _byId[item.Id] = item;
            }
        }

        public RigDef Get(string id)
        {
            if (_byId == null) BuildIndex();
            return !string.IsNullOrEmpty(id) && _byId.TryGetValue(id, out var def) ? def : null;
        }

        public static bool IsCompatible(RigDef rigDef, ModuleDef moduleDef)
        {
            if (rigDef == null || moduleDef == null) return false;
            if (string.IsNullOrEmpty(rigDef.Target) || rigDef.Target == "any")
                return true;
            if (rigDef.Target == "weapon")
                return moduleDef.Category == "primary_weapon" || moduleDef.Category == "secondary_weapon";
            return rigDef.Target == moduleDef.Category;
        }
    }
}
