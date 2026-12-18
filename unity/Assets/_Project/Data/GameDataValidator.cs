using System;
using System.Collections.Generic;

namespace SpaceGladiator.Data
{
    public sealed class ValidationResult
    {
        public List<string> Errors { get; } = new List<string>();
        public List<string> Warnings { get; } = new List<string>();
        public bool IsValid => Errors.Count == 0;
    }

    /// <summary>
    /// Validates cross-file integrity of exported JSON SSOT catalogs.
    /// </summary>
    public static class GameDataValidator
    {
        public static ValidationResult Validate(GameDatabase db)
        {
            var result = new ValidationResult();
            if (db == null)
            {
                result.Errors.Add("GameDatabase is null.");
                return result;
            }

            ValidateRarities(db, result);
            ValidateChassis(db, result);
            ValidateModules(db, result);
            ValidateRigs(db, result);
            ValidateTechTrees(db, result);
            ValidateLocalization(db, result);
            ValidateEnemyTypes(db, result);
            return result;
        }

        private static void ValidateRarities(GameDatabase db, ValidationResult result)
        {
            if (db.Rarities.Items.Count == 0)
                result.Errors.Add("rarity.json contains no items.");
            var ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var r in db.Rarities.Items)
            {
                if (string.IsNullOrEmpty(r.Id))
                    result.Errors.Add("rarity.json has an entry with missing id.");
                else if (!ids.Add(r.Id))
                    result.Errors.Add($"Duplicate rarity id '{r.Id}'.");
            }
        }

        private static void ValidateChassis(GameDatabase db, ValidationResult result)
        {
            if (db.Chassis.Items.Count == 0)
                result.Errors.Add("chassis.json contains no items.");
            if (db.Chassis.Get(db.Chassis.DefaultId) == null)
                result.Errors.Add($"Default chassis '{db.Chassis.DefaultId}' not found.");

            var ids = new HashSet<string>(StringComparer.Ordinal);
            foreach (var ch in db.Chassis.Items)
            {
                if (string.IsNullOrEmpty(ch.Id))
                {
                    result.Errors.Add("chassis.json has an entry with missing id.");
                    continue;
                }
                if (!ids.Add(ch.Id))
                    result.Errors.Add($"Duplicate chassis id '{ch.Id}'.");

                if (!ch.Locked && ch.BaseStats == null)
                    result.Errors.Add($"Unlocked chassis '{ch.Id}' is missing baseStats.");

                foreach (var kvp in ch.Hardpoints)
                {
                    if (db.Chassis.GetSlotType(kvp.Key) == null)
                        result.Errors.Add($"Chassis '{ch.Id}' references unknown slotType '{kvp.Key}'.");
                    if (kvp.Value < 0)
                        result.Errors.Add($"Chassis '{ch.Id}' has negative hardpoint count for '{kvp.Key}'.");
                }
            }
        }

        private static void ValidateModules(GameDatabase db, ValidationResult result)
        {
            if (db.Modules.Items.Count == 0)
                result.Errors.Add("modules.json contains no items.");

            var ids = new HashSet<string>(StringComparer.Ordinal);
            foreach (var mod in db.Modules.Items)
            {
                if (string.IsNullOrEmpty(mod.Id))
                {
                    result.Errors.Add("modules.json has an entry with missing id.");
                    continue;
                }
                if (!ids.Add(mod.Id))
                    result.Errors.Add($"Duplicate module id '{mod.Id}'.");

                if (!db.Modules.HasCategory(mod.Category))
                    result.Errors.Add($"Module '{mod.Id}' references unknown category '{mod.Category}'.");

                if (!db.Rarities.Contains(mod.Rarity))
                    result.Errors.Add($"Module '{mod.Id}' references unknown rarity '{mod.Rarity}'.");

                if (mod.Weight < 0.0)
                    result.Errors.Add($"Module '{mod.Id}' has negative weight {mod.Weight}.");

                if (mod.StatTags != null)
                {
                    foreach (var tagEntry in mod.StatTags)
                    {
                        if (!db.Modules.HasStatTag(tagEntry.Key))
                            result.Errors.Add($"Module '{mod.Id}' references unknown statTag '{tagEntry.Key}'.");
                        if (tagEntry.Value == null) continue;
                        foreach (string statKey in tagEntry.Value)
                        {
                            if (!mod.TryGetNumericStat(statKey, out _))
                                result.Warnings.Add($"Module '{mod.Id}' statTag '{tagEntry.Key}' lists stat '{statKey}' with no numeric field.");
                        }
                    }
                }
            }
        }

        private static void ValidateRigs(GameDatabase db, ValidationResult result)
        {
            if (db.Rigs.Items.Count == 0)
                result.Errors.Add("rigs.json contains no items.");

            var ids = new HashSet<string>(StringComparer.Ordinal);
            foreach (var rig in db.Rigs.Items)
            {
                if (string.IsNullOrEmpty(rig.Id))
                {
                    result.Errors.Add("rigs.json has an entry with missing id.");
                    continue;
                }
                if (!ids.Add(rig.Id))
                    result.Errors.Add($"Duplicate rig id '{rig.Id}'.");

                if (!db.Rarities.Contains(rig.Rarity))
                    result.Errors.Add($"Rig '{rig.Id}' references unknown rarity '{rig.Rarity}'.");

                if (!string.IsNullOrEmpty(rig.Target) &&
                    rig.Target != "any" &&
                    rig.Target != "weapon" &&
                    !db.Modules.HasCategory(rig.Target))
                {
                    result.Errors.Add($"Rig '{rig.Id}' has invalid target '{rig.Target}'.");
                }
            }
        }

        private static void ValidateTechTrees(GameDatabase db, ValidationResult result)
        {
            if (db.TechTrees.CoordinateSystem != "unity_y_up_ccw")
                result.Errors.Add($"tech_trees.json expected coordinateSystem 'unity_y_up_ccw' but got '{db.TechTrees.CoordinateSystem}'.");

            foreach (var tree in db.TechTrees.Trees)
            {
                var nodeMap = new Dictionary<string, TechNodeDef>(StringComparer.Ordinal);
                foreach (var node in tree.Nodes)
                {
                    if (string.IsNullOrEmpty(node.Id))
                    {
                        result.Errors.Add($"Tech tree '{tree.Id}' contains a node with missing id.");
                        continue;
                    }
                    if (!nodeMap.TryAdd(node.Id, node))
                        result.Errors.Add($"Duplicate node id '{node.Id}' in tech tree '{tree.Id}'.");
                }

                foreach (var node in tree.Nodes)
                {
                    if (node.Prerequisites == null) continue;
                    foreach (string pre in node.Prerequisites)
                    {
                        if (!nodeMap.ContainsKey(pre))
                            result.Errors.Add($"Tech node '{node.Id}' in '{tree.Id}' references missing prerequisite '{pre}'.");
                    }
                }

                // 3-color DFS cycle detection (0 = unvisited, 1 = visiting, 2 = done)
                var color = new Dictionary<string, int>(StringComparer.Ordinal);
                foreach (var node in tree.Nodes)
                {
                    if (!string.IsNullOrEmpty(node.Id) && !color.ContainsKey(node.Id))
                    {
                        if (HasCycle(node.Id, nodeMap, color))
                        {
                            result.Errors.Add($"Cycle detected in tech tree '{tree.Id}' starting around '{node.Id}'.");
                            break;
                        }
                    }
                }
            }
        }

        private static bool HasCycle(string nodeId, Dictionary<string, TechNodeDef> nodes, Dictionary<string, int> color)
        {
            color[nodeId] = 1;
            if (nodes.TryGetValue(nodeId, out var def) && def.Prerequisites != null)
            {
                foreach (string pre in def.Prerequisites)
                {
                    if (!nodes.ContainsKey(pre)) continue;
                    int c = color.TryGetValue(pre, out int existing) ? existing : 0;
                    if (c == 1) return true;
                    if (c == 0 && HasCycle(pre, nodes, color)) return true;
                }
            }
            color[nodeId] = 2;
            return false;
        }

        private static void ValidateLocalization(GameDatabase db, ValidationResult result)
        {
            if (!db.Localization.Strings.TryGetValue("en", out var en) || en.Count == 0)
            {
                result.Errors.Add("i18n.json is missing 'en' string table.");
                return;
            }
            if (!db.Localization.Strings.TryGetValue("ko", out var ko) || ko.Count == 0)
            {
                result.Errors.Add("i18n.json is missing 'ko' string table.");
                return;
            }

            foreach (string key in en.Keys)
            {
                if (!ko.ContainsKey(key))
                    result.Warnings.Add($"Localization key '{key}' is missing in 'ko'.");
            }
            foreach (string key in ko.Keys)
            {
                if (!en.ContainsKey(key))
                    result.Warnings.Add($"Localization key '{key}' is missing in 'en'.");
            }
        }

        private static void ValidateEnemyTypes(GameDatabase db, ValidationResult result)
        {
            if (db.EnemyTypes.CoordinateSystem != "unity_y_up_ccw")
                result.Errors.Add($"enemy_types.json expected coordinateSystem 'unity_y_up_ccw' but got '{db.EnemyTypes.CoordinateSystem}'.");

            if (db.EnemyTypes.Items.Count == 0)
                result.Errors.Add("enemy_types.json contains no enemy archetypes.");

            var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var et in db.EnemyTypes.Items)
            {
                if (string.IsNullOrEmpty(et.Name))
                {
                    result.Errors.Add("enemy_types.json has an entry with missing name.");
                    continue;
                }
                if (!names.Add(et.Name))
                    result.Errors.Add($"Duplicate enemy type name '{et.Name}'.");

                if (et.Vertices == null || et.Vertices.Length < 6 || (et.Vertices.Length % 2) != 0)
                    result.Errors.Add($"Enemy '{et.Name}' has invalid vertex array length.");

                if (et.Radius <= 0f || et.Mass <= 0f || et.MaxHp <= 0f)
                    result.Errors.Add($"Enemy '{et.Name}' must have positive radius, mass, and maxHp.");
            }
        }
    }
}
