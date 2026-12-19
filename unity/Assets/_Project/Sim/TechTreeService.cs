using System;
using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    public sealed class TechBonusSummary
    {
        public float MaxShieldFlat;
        public float MaxArmorFlat;
        public int MaxHullFlat;
        public float MaxBatteryFlat;
        public float BatteryRechargePct;
        public float ShieldRegenPct;
        public float ThrustPct;
        public float TurnSpeedFlat;
        public float BrakeFlat;
        public float WeaponPowerPct;
        public float WeightReductionPct;
        public int ExtraFlexSlots;
        public HashSet<string> UnlockedItemIds { get; } = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    }

    /// <summary>
    /// Pure C# Tech Tree progression service managing node unlocks, prerequisite checks (AND/OR),
    /// GP point currency, node refund/reset, undirected BFS Fog-of-War visibility, and bonus aggregation.
    /// Ports src/progression/tech_tree.lua.
    /// </summary>
    public sealed class TechTreeService
    {
        public const int FogRevealHops = 2;

        private readonly GameDatabase _db;
        private readonly Dictionary<string, HashSet<string>> _unlockedByChassis = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);
        public int GladiatorPoints { get; private set; }

        public event Action Changed;

        public TechTreeService(GameDatabase db, int initialGladiatorPoints = 0)
        {
            _db = db ?? throw new ArgumentNullException(nameof(db));
            GladiatorPoints = Math.Max(0, initialGladiatorPoints);
        }

        public void SetGladiatorPoints(int points)
        {
            GladiatorPoints = Math.Max(0, points);
            Changed?.Invoke();
        }

        public void AddGladiatorPoints(int delta)
        {
            if (delta == 0) return;
            GladiatorPoints = Math.Max(0, GladiatorPoints + delta);
            Changed?.Invoke();
        }

        public HashSet<string> EnsureChassisInit(string chassisId)
        {
            string key = string.IsNullOrEmpty(chassisId) ? "striker" : chassisId;
            if (!_unlockedByChassis.TryGetValue(key, out HashSet<string> set))
            {
                set = new HashSet<string>(StringComparer.Ordinal);
                TechTreeDef tree = _db.TechTrees?.Get(key);
                if (tree != null)
                {
                    for (int i = 0; i < tree.Nodes.Count; i++)
                    {
                        if (string.Equals(tree.Nodes[i].Tier, "start", StringComparison.OrdinalIgnoreCase))
                        {
                            set.Add(tree.Nodes[i].Id);
                            break;
                        }
                    }
                }
                _unlockedByChassis[key] = set;
            }
            return set;
        }

        public bool IsUnlocked(string chassisId, string nodeId)
        {
            if (string.IsNullOrEmpty(nodeId)) return false;
            return EnsureChassisInit(chassisId).Contains(nodeId);
        }

        public TechNodeDef GetNode(string chassisId, string nodeId)
        {
            TechTreeDef tree = _db.TechTrees?.Get(chassisId);
            if (tree == null || string.IsNullOrEmpty(nodeId)) return null;
            for (int i = 0; i < tree.Nodes.Count; i++)
            {
                if (tree.Nodes[i].Id == nodeId) return tree.Nodes[i];
            }
            return null;
        }

        public bool CanUnlock(string chassisId, string nodeId, bool checkCost = true)
        {
            TechTreeDef tree = _db.TechTrees?.Get(chassisId);
            TechNodeDef node = GetNode(chassisId, nodeId);
            if (tree == null || node == null) return false;
            if (string.Equals(node.Tier, "start", StringComparison.OrdinalIgnoreCase)) return false;

            HashSet<string> unlocked = EnsureChassisInit(chassisId);
            if (unlocked.Contains(nodeId)) return false;

            if (checkCost && GladiatorPoints < Math.Max(0, node.Cost)) return false;

            List<string> prereqs = CollectPrerequisites(tree, node);
            if (prereqs.Count == 0) return false;

            bool isOrLogic = string.Equals(node.UnlockLogic, "OR", StringComparison.OrdinalIgnoreCase);
            if (isOrLogic)
            {
                for (int i = 0; i < prereqs.Count; i++)
                {
                    if (unlocked.Contains(prereqs[i])) return true;
                }
                return false;
            }

            for (int i = 0; i < prereqs.Count; i++)
            {
                if (!unlocked.Contains(prereqs[i])) return false;
            }
            return true;
        }

        public bool UnlockNode(string chassisId, string nodeId, bool spendPoints = true)
        {
            if (!CanUnlock(chassisId, nodeId, checkCost: spendPoints)) return false;
            TechNodeDef node = GetNode(chassisId, nodeId);
            if (spendPoints)
            {
                GladiatorPoints -= Math.Max(0, node.Cost);
            }
            EnsureChassisInit(chassisId).Add(nodeId);
            Changed?.Invoke();
            return true;
        }

        public bool CanUnassign(string chassisId, string nodeId)
        {
            TechTreeDef tree = _db.TechTrees?.Get(chassisId);
            TechNodeDef node = GetNode(chassisId, nodeId);
            if (tree == null || node == null) return false;
            if (string.Equals(node.Tier, "start", StringComparison.OrdinalIgnoreCase)) return false;

            HashSet<string> unlocked = EnsureChassisInit(chassisId);
            if (!unlocked.Contains(nodeId)) return false;

            // Block unassign if any unlocked child node relies solely on this node
            for (int i = 0; i < tree.Nodes.Count; i++)
            {
                TechNodeDef other = tree.Nodes[i];
                if (!unlocked.Contains(other.Id) || other.Id == nodeId) continue;

                List<string> prereqs = CollectPrerequisites(tree, other);
                if (!prereqs.Contains(nodeId)) continue;

                bool isOrLogic = string.Equals(other.UnlockLogic, "OR", StringComparison.OrdinalIgnoreCase);
                if (!isOrLogic) return false;

                int remainingSatisfied = 0;
                for (int k = 0; k < prereqs.Count; k++)
                {
                    if (prereqs[k] != nodeId && unlocked.Contains(prereqs[k]))
                        remainingSatisfied++;
                }
                if (remainingSatisfied == 0) return false;
            }

            return true;
        }

        public bool UnassignNode(string chassisId, string nodeId, bool refundPoints = true)
        {
            if (!CanUnassign(chassisId, nodeId)) return false;
            TechNodeDef node = GetNode(chassisId, nodeId);
            EnsureChassisInit(chassisId).Remove(nodeId);
            if (refundPoints)
            {
                GladiatorPoints += Math.Max(0, node.Cost);
            }
            Changed?.Invoke();
            return true;
        }

        public int ResetChassis(string chassisId, bool refundPoints = true)
        {
            TechTreeDef tree = _db.TechTrees?.Get(chassisId);
            HashSet<string> unlocked = EnsureChassisInit(chassisId);
            int refunded = 0;
            if (tree != null)
            {
                for (int i = 0; i < tree.Nodes.Count; i++)
                {
                    TechNodeDef node = tree.Nodes[i];
                    if (unlocked.Contains(node.Id) && !string.Equals(node.Tier, "start", StringComparison.OrdinalIgnoreCase))
                    {
                        refunded += Math.Max(0, node.Cost);
                    }
                }
            }

            _unlockedByChassis.Remove(string.IsNullOrEmpty(chassisId) ? "striker" : chassisId);
            EnsureChassisInit(chassisId);
            if (refundPoints) GladiatorPoints += refunded;
            Changed?.Invoke();
            return refunded;
        }

        public HashSet<string> ComputeVisibleNodes(string chassisId)
        {
            var visible = new HashSet<string>(StringComparer.Ordinal);
            TechTreeDef tree = _db.TechTrees?.Get(chassisId);
            if (tree == null) return visible;

            HashSet<string> unlocked = EnsureChassisInit(chassisId);
            var queue = new Queue<(string id, int depth)>();
            foreach (string id in unlocked)
            {
                visible.Add(id);
                queue.Enqueue((id, 0));
            }

            var adj = new Dictionary<string, List<string>>(StringComparer.Ordinal);
            if (tree.Edges != null && tree.Edges.Count > 0)
            {
                for (int i = 0; i < tree.Edges.Count; i++)
                {
                    var e = tree.Edges[i];
                    if (!adj.TryGetValue(e.From, out var fromList)) adj[e.From] = fromList = new List<string>();
                    if (!adj.TryGetValue(e.To, out var toList)) adj[e.To] = toList = new List<string>();
                    fromList.Add(e.To);
                    toList.Add(e.From);
                }
            }
            else if (tree.Nodes != null)
            {
                for (int i = 0; i < tree.Nodes.Count; i++)
                {
                    var n = tree.Nodes[i];
                    List<string> prereqs = CollectPrerequisites(tree, n);
                    for (int p = 0; p < prereqs.Count; p++)
                    {
                        string pre = prereqs[p];
                        if (!adj.TryGetValue(pre, out var fromList)) adj[pre] = fromList = new List<string>();
                        if (!adj.TryGetValue(n.Id, out var toList)) adj[n.Id] = toList = new List<string>();
                        fromList.Add(n.Id);
                        toList.Add(pre);
                    }
                }
            }

            while (queue.Count > 0)
            {
                var (id, depth) = queue.Dequeue();
                if (depth >= FogRevealHops) continue;
                if (!adj.TryGetValue(id, out var neighbors)) continue;
                for (int i = 0; i < neighbors.Count; i++)
                {
                    string next = neighbors[i];
                    if (visible.Add(next))
                    {
                        queue.Enqueue((next, depth + 1));
                    }
                }
            }

            return visible;
        }

        public TechBonusSummary ComputeBonuses(string chassisId)
        {
            var summary = new TechBonusSummary();
            TechTreeDef tree = _db.TechTrees?.Get(chassisId);
            if (tree == null) return summary;

            HashSet<string> unlocked = EnsureChassisInit(chassisId);
            for (int i = 0; i < tree.Nodes.Count; i++)
            {
                TechNodeDef node = tree.Nodes[i];
                if (!unlocked.Contains(node.Id)) continue;
                ApplyNodeBonuses(node, summary);
            }
            return summary;
        }

        public Dictionary<string, List<string>> ExportUnlockedMap()
        {
            var copy = new Dictionary<string, List<string>>(StringComparer.Ordinal);
            foreach (var kv in _unlockedByChassis)
            {
                copy[kv.Key] = new List<string>(kv.Value);
            }
            return copy;
        }

        public void ImportUnlockedMap(IDictionary<string, List<string>> map)
        {
            _unlockedByChassis.Clear();
            if (map != null)
            {
                foreach (var kv in map)
                {
                    HashSet<string> set = EnsureChassisInit(kv.Key);
                    if (kv.Value != null)
                    {
                        for (int i = 0; i < kv.Value.Count; i++)
                        {
                            if (!string.IsNullOrEmpty(kv.Value[i]))
                                set.Add(kv.Value[i]);
                        }
                    }
                }
            }
            Changed?.Invoke();
        }

        private static List<string> CollectPrerequisites(TechTreeDef tree, TechNodeDef node)
        {
            var prereqs = new List<string>();
            if (node.Prerequisites != null)
            {
                for (int i = 0; i < node.Prerequisites.Count; i++)
                {
                    string p = node.Prerequisites[i];
                    if (!string.IsNullOrEmpty(p) && !prereqs.Contains(p)) prereqs.Add(p);
                }
            }
            for (int i = 0; i < tree.Edges.Count; i++)
            {
                var e = tree.Edges[i];
                if (e.To == node.Id && !string.IsNullOrEmpty(e.From) && !prereqs.Contains(e.From))
                    prereqs.Add(e.From);
            }
            return prereqs;
        }

        private static void ApplyNodeBonuses(TechNodeDef node, TechBonusSummary summary)
        {
            if (node.ExtraFields != null)
            {
                if (node.ExtraFields.TryGetValue("unlockTargets", out var targetsTok) && targetsTok is JArray arr)
                {
                    foreach (var item in arr)
                    {
                        string id = item.Value<string>()?.Trim();
                        if (!string.IsNullOrEmpty(id)) summary.UnlockedItemIds.Add(id);
                    }
                }
                else if (node.ExtraFields.TryGetValue("unlockTarget", out var singleTok))
                {
                    string id = singleTok.Value<string>()?.Trim();
                    if (!string.IsNullOrEmpty(id)) summary.UnlockedItemIds.Add(id);
                }
            }

            if (string.Equals(node.Tier, "start", StringComparison.OrdinalIgnoreCase)) return;
            // Restrict substring stat heuristics strictly to upgrade nodes (never module/rig unlock nodes).
            if (!string.Equals(node.NodeType, "upgrade", StringComparison.OrdinalIgnoreCase)) return;

            // Parse numeric stat modifiers cleanly by node ID convention + designSpec
            string idLower = (node.Id ?? string.Empty).ToLowerInvariant();
            if (idLower.Contains("weapon_power")) summary.WeaponPowerPct += 0.05f;
            else if (idLower.Contains("shield_regen")) summary.ShieldRegenPct += 0.08f;
            else if (idLower.Contains("_shield")) summary.MaxShieldFlat += 12f;
            else if (idLower.Contains("_armor") || idLower.Contains("upg_armor")) summary.MaxArmorFlat += 25f;
            else if (idLower.Contains("turn")) summary.TurnSpeedFlat += 0.4f;
            else if (idLower.Contains("brake")) summary.BrakeFlat += 0.35f;
            else if (idLower.Contains("weapon_weight") || idLower.Contains("ultralight")) summary.WeightReductionPct += 0.05f;
            else if (idLower.Contains("flex_slot") || idLower.Contains("cargo_expand")) summary.ExtraFlexSlots += 1;
            else if (idLower.Contains("heavy_frame")) summary.MaxHullFlat += 1;
            else if (idLower.Contains("battery") || idLower.Contains("capacitor")) summary.MaxBatteryFlat += 40f;
            else if (idLower.Contains("thrust")) summary.ThrustPct += 0.06f;
        }
    }
}
