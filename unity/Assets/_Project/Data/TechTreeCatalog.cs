using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace SpaceGladiator.Data
{
    public sealed class TechNodeDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("tier")] public string Tier { get; set; }
        [JsonProperty("ring")] public int Ring { get; set; }
        [JsonProperty("angleDeg")] public float AngleDeg { get; set; }
        [JsonProperty("x")] public float X { get; set; }
        [JsonProperty("y")] public float Y { get; set; }
        [JsonProperty("nodeType")] public string NodeType { get; set; }
        [JsonProperty("category")] public string Category { get; set; }
        [JsonProperty("unlockScope")] public string UnlockScope { get; set; }
        [JsonProperty("cost")] public int Cost { get; set; }
        [JsonProperty("unlockLogic")] public string UnlockLogic { get; set; }
        [JsonProperty("prerequisites")] public List<string> Prerequisites { get; set; } = new List<string>();
        [JsonProperty("designSpec")] public string DesignSpec { get; set; }

        [JsonExtensionData]
        public IDictionary<string, JToken> ExtraFields { get; set; }
    }

    public sealed class TechEdgeDef
    {
        [JsonProperty("from")] public string From { get; set; }
        [JsonProperty("to")] public string To { get; set; }
    }

    public sealed class TechTreeDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("code")] public string Code { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("color")] public string Color { get; set; }
        [JsonProperty("nodes")] public List<TechNodeDef> Nodes { get; set; } = new List<TechNodeDef>();
        [JsonProperty("edges")] public List<TechEdgeDef> Edges { get; set; } = new List<TechEdgeDef>();
    }

    public sealed class TechTreeDatabase
    {
        [JsonProperty("coordinateSystem")] public string CoordinateSystem { get; set; }
        [JsonProperty("ringStep")] public float RingStep { get; set; } = 110f;
        [JsonProperty("spokeStepDeg")] public float SpokeStepDeg { get; set; } = 30f;
        [JsonProperty("trees")] public List<TechTreeDef> Trees { get; set; } = new List<TechTreeDef>();

        private Dictionary<string, TechTreeDef> _byId;

        public void BuildIndex()
        {
            _byId = new Dictionary<string, TechTreeDef>(StringComparer.Ordinal);
            foreach (var tree in Trees)
            {
                if (!string.IsNullOrEmpty(tree?.Id))
                    _byId[tree.Id] = tree;
            }
        }

        public TechTreeDef Get(string chassisId)
        {
            if (_byId == null) BuildIndex();
            return !string.IsNullOrEmpty(chassisId) && _byId.TryGetValue(chassisId, out var tree) ? tree : null;
        }
    }
}
