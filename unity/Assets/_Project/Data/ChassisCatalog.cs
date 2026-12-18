using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace SpaceGladiator.Data
{
    public sealed class SlotTypeDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("nameEn")] public string NameEn { get; set; }
        [JsonProperty("nameKo")] public string NameKo { get; set; }
        [JsonProperty("tag")] public string Tag { get; set; }
        [JsonProperty("en")] public string En { get; set; }
        [JsonProperty("inputHint")] public string InputHint { get; set; }
        [JsonProperty("required")] public bool Required { get; set; }
    }

    public sealed class ChassisBaseStats
    {
        [JsonProperty("weight")] public float Weight { get; set; }
        [JsonProperty("maxShield")] public float MaxShield { get; set; }
        [JsonProperty("maxArmor")] public float MaxArmor { get; set; }
        [JsonProperty("maxHull")] public int MaxHull { get; set; }
        [JsonProperty("maxBattery")] public float MaxBattery { get; set; }
        [JsonProperty("batteryRecharge")] public float BatteryRecharge { get; set; }
        [JsonProperty("thrust")] public float Thrust { get; set; }
        [JsonProperty("boostThrust")] public float BoostThrust { get; set; }
        [JsonProperty("boostDuration")] public float BoostDuration { get; set; }
        [JsonProperty("boostCost")] public float BoostCost { get; set; }
        [JsonProperty("thrustBatteryCost")] public float ThrustBatteryCost { get; set; }
        [JsonProperty("shieldRegen")] public float ShieldRegen { get; set; }
        [JsonProperty("shieldRegenBatteryCost")] public float ShieldRegenBatteryCost { get; set; }
        [JsonProperty("turnSpeed")] public float TurnSpeed { get; set; }
        [JsonProperty("brake")] public float Brake { get; set; }

        [JsonExtensionData]
        public IDictionary<string, JToken> ExtraFields { get; set; }
    }

    public sealed class ChassisDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("code")] public string Code { get; set; }
        [JsonProperty("index")] public int Index { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("nameEn")] public string NameEn { get; set; }
        [JsonProperty("nameKo")] public string NameKo { get; set; }
        [JsonProperty("locked")] public bool Locked { get; set; }
        [JsonProperty("description")] public string Description { get; set; }
        [JsonProperty("descriptionEn")] public string DescriptionEn { get; set; }
        [JsonProperty("descriptionKo")] public string DescriptionKo { get; set; }
        [JsonProperty("specialEffect")] public string SpecialEffect { get; set; }
        [JsonProperty("baseStats")] public ChassisBaseStats BaseStats { get; set; }
        [JsonProperty("hardpoints")] public Dictionary<string, int> Hardpoints { get; set; } = new Dictionary<string, int>();
    }

    public sealed class HardpointSlotDef
    {
        public string Id { get; set; }
        public int Index { get; set; }
        public string SlotType { get; set; }
        public int TypeIndex { get; set; }
        public int TypeCount { get; set; }
        public string Label { get; set; }
        public string Tag { get; set; }
        public string En { get; set; }
        public string InputHint { get; set; }
        public bool Required { get; set; }
    }

    public sealed class ChassisDatabase
    {
        [JsonProperty("defaultId")] public string DefaultId { get; set; } = "striker";
        [JsonProperty("slotOrder")] public List<string> SlotOrder { get; set; } = new List<string>();
        [JsonProperty("slotTypes")] public List<SlotTypeDef> SlotTypes { get; set; } = new List<SlotTypeDef>();
        [JsonProperty("items")] public List<ChassisDef> Items { get; set; } = new List<ChassisDef>();

        private Dictionary<string, ChassisDef> _byId;
        private Dictionary<string, SlotTypeDef> _slotTypesById;

        public void BuildIndex()
        {
            _byId = new Dictionary<string, ChassisDef>(StringComparer.Ordinal);
            foreach (var item in Items)
            {
                if (!string.IsNullOrEmpty(item?.Id))
                    _byId[item.Id] = item;
            }

            _slotTypesById = new Dictionary<string, SlotTypeDef>(StringComparer.Ordinal);
            foreach (var st in SlotTypes)
            {
                if (!string.IsNullOrEmpty(st?.Id))
                    _slotTypesById[st.Id] = st;
            }
        }

        public ChassisDef Get(string id)
        {
            if (_byId == null) BuildIndex();
            if (!string.IsNullOrEmpty(id) && _byId.TryGetValue(id, out var found))
                return found;
            return !string.IsNullOrEmpty(DefaultId) && _byId.TryGetValue(DefaultId, out var def) ? def : null;
        }

        public SlotTypeDef GetSlotType(string slotTypeId)
        {
            if (_slotTypesById == null) BuildIndex();
            return !string.IsNullOrEmpty(slotTypeId) && _slotTypesById.TryGetValue(slotTypeId, out var st) ? st : null;
        }

        public ChassisDef GetUnlockedDefault()
        {
            foreach (var item in Items)
            {
                if (!item.Locked)
                    return item;
            }
            return Items.Count > 0 ? Items[0] : null;
        }

        public List<HardpointSlotDef> BuildSlots(ChassisDef chassis)
        {
            if (_slotTypesById == null) BuildIndex();
            var slots = new List<HardpointSlotDef>();
            if (chassis?.Hardpoints == null) return slots;

            int idx = 0;
            foreach (string slotType in SlotOrder)
            {
                var meta = GetSlotType(slotType);
                if (meta == null) continue;
                int typeCount = chassis.Hardpoints.TryGetValue(slotType, out int rawCount) ? Math.Max(0, rawCount) : 0;
                for (int typeIndex = 1; typeIndex <= typeCount; typeIndex++)
                {
                    idx++;
                    string label = typeCount > 1 ? $"{meta.Name} {typeIndex}" : meta.Name;
                    string tag = typeCount > 1 ? $"{meta.Tag}-{typeIndex}" : meta.Tag;
                    slots.Add(new HardpointSlotDef
                    {
                        Id = $"{slotType}_{typeIndex}",
                        Index = idx,
                        SlotType = slotType,
                        TypeIndex = typeIndex,
                        TypeCount = typeCount,
                        Label = label,
                        Tag = tag,
                        En = meta.En,
                        InputHint = meta.InputHint,
                        Required = meta.Required
                    });
                }
            }
            return slots;
        }
    }
}
