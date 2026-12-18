using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace SpaceGladiator.Data
{
    public sealed class ModuleCategoryDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("order")] public int Order { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("nameEn")] public string NameEn { get; set; }
        [JsonProperty("nameKo")] public string NameKo { get; set; }
        [JsonProperty("tag")] public string Tag { get; set; }
    }

    public sealed class StatTagDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("short")] public string Short { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("label")] public string Label { get; set; }
        [JsonProperty("labelEn")] public string LabelEn { get; set; }
        [JsonProperty("labelKo")] public string LabelKo { get; set; }
        [JsonProperty("color")] public float[] Color { get; set; } = Array.Empty<float>();
    }

    public sealed class ModuleDef
    {
        [JsonProperty("id")] public string Id { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("nameEn")] public string NameEn { get; set; }
        [JsonProperty("nameKo")] public string NameKo { get; set; }
        [JsonProperty("category")] public string Category { get; set; }
        [JsonProperty("rarity")] public string Rarity { get; set; }
        [JsonProperty("weaponIndex")] public int? WeaponIndex { get; set; }
        [JsonProperty("fireMode")] public string FireMode { get; set; }
        [JsonProperty("projectileStyle")] public string ProjectileStyle { get; set; }
        [JsonProperty("impactStyle")] public string ImpactStyle { get; set; }
        [JsonProperty("fireSfx")] public string FireSfx { get; set; }
        [JsonProperty("impactSfx")] public string ImpactSfx { get; set; }
        [JsonProperty("damage")] public double? Damage { get; set; }
        [JsonProperty("shotCount")] public int? ShotCount { get; set; }
        [JsonProperty("fireInterval")] public double? FireInterval { get; set; }
        [JsonProperty("projectileSpeed")] public double? ProjectileSpeed { get; set; }
        [JsonProperty("projectileRange")] public double? ProjectileRange { get; set; }
        [JsonProperty("maxSockets")] public int MaxSockets { get; set; }
        [JsonProperty("weight")] public double Weight { get; set; }
        [JsonProperty("baseBatteryCost")] public double? BaseBatteryCost { get; set; }
        [JsonProperty("stats")] public JObject Stats { get; set; }
        [JsonProperty("statTags")] public Dictionary<string, List<string>> StatTags { get; set; } = new Dictionary<string, List<string>>();
        [JsonProperty("effects")] public JObject Effects { get; set; }
        [JsonProperty("description")] public string Description { get; set; }
        [JsonProperty("descriptionEn")] public string DescriptionEn { get; set; }
        [JsonProperty("descriptionKo")] public string DescriptionKo { get; set; }

        [JsonExtensionData]
        public IDictionary<string, JToken> ExtraFields { get; set; } = new Dictionary<string, JToken>();

        private Dictionary<string, string> _tagByStat;

        public void BuildTagIndex()
        {
            _tagByStat = new Dictionary<string, string>(StringComparer.Ordinal);
            if (StatTags == null) return;
            foreach (var kvp in StatTags)
            {
                if (kvp.Value == null) continue;
                foreach (string statKey in kvp.Value)
                {
                    if (!string.IsNullOrEmpty(statKey))
                        _tagByStat[statKey] = kvp.Key;
                }
            }
        }

        public string GetStatTag(string statKey)
        {
            if (_tagByStat == null) BuildTagIndex();
            return !string.IsNullOrEmpty(statKey) && _tagByStat.TryGetValue(statKey, out string tag) ? tag : null;
        }

        public bool TryGetNumericStat(string statKey, out double value)
        {
            switch (statKey)
            {
                case "damage":
                    if (Damage.HasValue) { value = Damage.Value; return true; }
                    break;
                case "shotCount":
                    if (ShotCount.HasValue) { value = ShotCount.Value; return true; }
                    break;
                case "fireInterval":
                    if (FireInterval.HasValue) { value = FireInterval.Value; return true; }
                    break;
                case "projectileSpeed":
                    if (ProjectileSpeed.HasValue) { value = ProjectileSpeed.Value; return true; }
                    break;
                case "projectileRange":
                    if (ProjectileRange.HasValue) { value = ProjectileRange.Value; return true; }
                    break;
                case "maxSockets":
                    value = MaxSockets;
                    return true;
                case "weight":
                    value = Weight;
                    return true;
                case "baseBatteryCost":
                    if (BaseBatteryCost.HasValue) { value = BaseBatteryCost.Value; return true; }
                    break;
            }

            if (Stats != null && Stats.TryGetValue(statKey, out var statTok) &&
                (statTok.Type == JTokenType.Float || statTok.Type == JTokenType.Integer))
            {
                value = statTok.Value<double>();
                return true;
            }

            if (ExtraFields != null && ExtraFields.TryGetValue(statKey, out var tok) &&
                (tok.Type == JTokenType.Float || tok.Type == JTokenType.Integer))
            {
                value = tok.Value<double>();
                return true;
            }

            value = 0.0;
            return false;
        }
    }

    public enum StatPenaltyMode
    {
        None,
        Decrease,
        Increase,
        SignedDelay
    }

    public sealed class ModuleDatabase
    {
        [JsonProperty("maxStatsPerTag")] public int MaxStatsPerTag { get; set; } = 2;
        [JsonProperty("statTagOrder")] public List<string> StatTagOrder { get; set; } = new List<string>();
        [JsonProperty("statTags")] public List<StatTagDef> StatTags { get; set; } = new List<StatTagDef>();
        [JsonProperty("categories")] public List<ModuleCategoryDef> Categories { get; set; } = new List<ModuleCategoryDef>();
        [JsonProperty("increasePenaltyStats")] public List<string> IncreasePenaltyStats { get; set; } = new List<string>();
        [JsonProperty("signedDelayStats")] public List<string> SignedDelayStats { get; set; } = new List<string>();
        [JsonProperty("integerMin1Stats")] public List<string> IntegerMin1Stats { get; set; } = new List<string>();
        [JsonProperty("items")] public List<ModuleDef> Items { get; set; } = new List<ModuleDef>();

        private Dictionary<string, ModuleDef> _byId;
        private Dictionary<int, ModuleDef> _byWeaponIndex;
        private Dictionary<string, ModuleCategoryDef> _categoriesById;
        private Dictionary<string, StatTagDef> _statTagsById;
        private HashSet<string> _increasePenaltySet;
        private HashSet<string> _signedDelaySet;
        private HashSet<string> _integerMin1Set;

        public void BuildIndex()
        {
            _byId = new Dictionary<string, ModuleDef>(StringComparer.Ordinal);
            _byWeaponIndex = new Dictionary<int, ModuleDef>();
            foreach (var item in Items)
            {
                if (item == null) continue;
                item.Rarity = RarityDatabase.Normalize(item.Rarity);
                item.BuildTagIndex();
                if (!string.IsNullOrEmpty(item.Id))
                    _byId[item.Id] = item;
                if (item.WeaponIndex.HasValue)
                    _byWeaponIndex[item.WeaponIndex.Value] = item;
            }

            _categoriesById = new Dictionary<string, ModuleCategoryDef>(StringComparer.Ordinal);
            foreach (var c in Categories)
            {
                if (!string.IsNullOrEmpty(c?.Id))
                    _categoriesById[c.Id] = c;
            }

            _statTagsById = new Dictionary<string, StatTagDef>(StringComparer.Ordinal);
            foreach (var t in StatTags)
            {
                if (!string.IsNullOrEmpty(t?.Id))
                    _statTagsById[t.Id] = t;
            }

            _increasePenaltySet = new HashSet<string>(IncreasePenaltyStats ?? new List<string>(), StringComparer.Ordinal);
            _signedDelaySet = new HashSet<string>(SignedDelayStats ?? new List<string>(), StringComparer.Ordinal);
            _integerMin1Set = new HashSet<string>(IntegerMin1Stats ?? new List<string>(), StringComparer.Ordinal);
        }

        public ModuleDef Get(string id)
        {
            if (_byId == null) BuildIndex();
            return !string.IsNullOrEmpty(id) && _byId.TryGetValue(id, out var def) ? def : null;
        }

        public ModuleDef GetByWeaponIndex(int weaponIndex)
        {
            if (_byWeaponIndex == null) BuildIndex();
            return _byWeaponIndex.TryGetValue(weaponIndex, out var def) ? def : null;
        }

        public bool HasCategory(string categoryId)
        {
            if (_categoriesById == null) BuildIndex();
            return !string.IsNullOrEmpty(categoryId) && _categoriesById.ContainsKey(categoryId);
        }

        public bool HasStatTag(string tagId)
        {
            if (_statTagsById == null) BuildIndex();
            return !string.IsNullOrEmpty(tagId) && _statTagsById.ContainsKey(tagId);
        }

        public bool IsIntegerMin1Stat(string statKey)
        {
            if (_integerMin1Set == null) BuildIndex();
            return !string.IsNullOrEmpty(statKey) && _integerMin1Set.Contains(statKey);
        }

        public List<ModuleDef> GetByCategory(string categoryId)
        {
            var result = new List<ModuleDef>();
            foreach (var item in Items)
            {
                if (item.Category == categoryId)
                    result.Add(item);
            }
            return result;
        }

        public StatPenaltyMode GetStatPenaltyMode(ModuleDef def, string statKey)
        {
            if (_increasePenaltySet == null) BuildIndex();
            string tagId = def?.GetStatTag(statKey);
            if (string.IsNullOrEmpty(tagId))
                return StatPenaltyMode.None;
            if (_signedDelaySet.Contains(statKey))
                return StatPenaltyMode.SignedDelay;
            if (tagId == "cost" || _increasePenaltySet.Contains(statKey))
                return StatPenaltyMode.Increase;
            return StatPenaltyMode.Decrease;
        }

        public double ApplyOverloadPenalty(ModuleDef def, string statKey, double value, double penaltyRatio)
        {
            if (penaltyRatio <= 0.0)
                return value;

            var mode = GetStatPenaltyMode(def, statKey);
            if (mode == StatPenaltyMode.None)
                return value;

            double result;
            switch (mode)
            {
                case StatPenaltyMode.Increase:
                    result = value * (1.0 + penaltyRatio);
                    break;
                case StatPenaltyMode.SignedDelay:
                    if (value > 0.0) result = value * (1.0 + penaltyRatio);
                    else if (value < 0.0) result = value * (1.0 - penaltyRatio);
                    else result = 0.0;
                    break;
                default:
                    result = value * (1.0 - penaltyRatio);
                    break;
            }

            if (IsIntegerMin1Stat(statKey))
            {
                if (value <= 0.0) return 0.0;
                return Math.Max(1.0, Math.Floor(result + 0.5));
            }
            return result;
        }

        public double ApplyTagPenalties(ModuleDef def, string statKey, double value, double overloadPenalty, double extraPenalty)
        {
            double v = ApplyOverloadPenalty(def, statKey, value, overloadPenalty);
            if (extraPenalty > 0.0)
                v = ApplyOverloadPenalty(def, statKey, v, extraPenalty);
            return v;
        }
    }
}
