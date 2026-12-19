using System;
using System.Collections.Generic;
using System.Text;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Chassis-driven hardpoint slot inventory and rig socket manager
    /// matching src/progression/inventory.lua 1:1.
    /// </summary>
    public sealed class LoadoutInventory
    {
        private readonly GameDatabase _db;
        private int _nextId = 1;

        public string ChassisId { get; private set; }
        public ChassisDef Chassis { get; private set; }
        public int MetaPoints { get; set; }
        public List<HardpointSlotState> Slots { get; } = new List<HardpointSlotState>();
        public List<RigInstance> Rigs { get; } = new List<RigInstance>();

        private readonly Dictionary<string, HardpointSlotState> _slotsById = new Dictionary<string, HardpointSlotState>(StringComparer.Ordinal);

        public LoadoutInventory(GameDatabase db, string chassisId = null, int metaPoints = 0)
        {
            _db = db ?? throw new ArgumentNullException(nameof(db));
            MetaPoints = metaPoints;
            SetChassis(string.IsNullOrEmpty(chassisId) ? db.Chassis.DefaultId : chassisId);
        }

        public static LoadoutInventory CreateStarter(GameDatabase db, string chassisId = null)
        {
            var inv = new LoadoutInventory(db, chassisId);
            if (inv.Chassis != null && !inv.Chassis.Locked)
            {
                inv.EquipModule("primary_weapon_1", "spread turret");
                inv.EquipModule("thruster_1", "small drift thruster");
                inv.EquipModule("generator_1", "core generator");
            }
            return inv;
        }

        public ChassisDef SetChassis(string chassisId)
        {
            Chassis = _db.Chassis.Get(chassisId);
            ChassisId = Chassis?.Id ?? _db.Chassis.DefaultId;
            Slots.Clear();
            _slotsById.Clear();
            Rigs.Clear();

            if (Chassis != null)
            {
                foreach (var slotDef in _db.Chassis.BuildSlots(Chassis))
                {
                    var state = new HardpointSlotState(slotDef);
                    Slots.Add(state);
                    _slotsById[slotDef.Id] = state;
                }
            }
            return Chassis;
        }

        public HardpointSlotState GetSlot(string slotId)
        {
            return !string.IsNullOrEmpty(slotId) && _slotsById.TryGetValue(slotId, out var slot) ? slot : null;
        }

        public ModuleInstance CreateModule(string defId, string rarityOverride = null)
        {
            ModuleDef def = _db.Modules.Get(defId);
            if (def == null)
                throw new ArgumentException($"Unknown module id: '{defId}'", nameof(defId));
            return new ModuleInstance(_nextId++, def, rarityOverride);
        }

        public RigInstance CreateRig(string rigId, string rarityOverride = null)
        {
            RigDef def = _db.Rigs.Get(rigId);
            if (def == null)
                throw new ArgumentException($"Unknown rig id: '{rigId}'", nameof(rigId));
            return new RigInstance(_nextId++, def, rarityOverride);
        }

        public RigInstance AddRig(string rigId, string rarityOverride = null)
        {
            var rig = CreateRig(rigId, rarityOverride);
            Rigs.Add(rig);
            return rig;
        }

        public RigInstance AddRig(RigInstance rig)
        {
            if (rig == null) return null;
            if (!Rigs.Contains(rig)) Rigs.Add(rig);
            return rig;
        }

        public bool RemoveRig(RigInstance rig) => rig != null && Rigs.Remove(rig);

        public bool CanEquipModule(string slotId, string defId, out string reason)
        {
            if (Chassis != null && Chassis.Locked)
            {
                reason = "locked_chassis";
                return false;
            }
            HardpointSlotState slot = GetSlot(slotId);
            if (slot == null)
            {
                reason = "invalid_slot";
                return false;
            }
            ModuleDef def = _db.Modules.Get(defId);
            if (def == null)
            {
                reason = "unknown_module";
                return false;
            }
            if (def.Category != slot.SlotType)
            {
                reason = "incompatible_slot";
                return false;
            }
            reason = null;
            return true;
        }

        public bool EquipModule(string slotId, string defId, string rarityOverride = null)
        {
            return EquipModule(slotId, defId, out _, rarityOverride);
        }

        public bool EquipModule(string slotId, string defId, out ModuleInstance equipped, string rarityOverride = null)
        {
            if (!CanEquipModule(slotId, defId, out _))
            {
                equipped = null;
                return false;
            }
            ModuleInstance mod = CreateModule(defId, rarityOverride);
            bool ok = EquipModule(slotId, mod, out _);
            equipped = ok ? mod : null;
            return ok;
        }

        public bool EquipModule(string slotId, ModuleInstance mod, out ModuleInstance previous)
        {
            previous = null;
            if (mod == null || !CanEquipModule(slotId, mod.DefId, out _))
                return false;

            HardpointSlotState slot = GetSlot(slotId);
            if (!string.IsNullOrEmpty(mod.SlotId) && mod.SlotId != slot.Id)
            {
                HardpointSlotState oldSlot = GetSlot(mod.SlotId);
                if (oldSlot != null && oldSlot.Module == mod)
                    oldSlot.Module = null;
            }

            previous = slot.Module;
            if (previous == mod)
                return true;

            if (previous != null)
                previous.SlotId = null;

            slot.Module = mod;
            mod.SlotId = slot.Id;
            return true;
        }

        public ModuleInstance UnequipModule(string slotId)
        {
            HardpointSlotState slot = GetSlot(slotId);
            if (slot?.Module == null) return null;

            ModuleInstance removed = slot.Module;
            slot.Module = null;
            removed.SlotId = null;
            return removed;
        }

        public bool EquipRig(string slotId, int socketIndex, RigInstance rig, out string reason)
        {
            HardpointSlotState slot = GetSlot(slotId);
            return EquipRig(slot?.Module, socketIndex, rig, out reason);
        }

        public bool EquipRig(ModuleInstance mod, int socketIndex, RigInstance rig, out string reason)
        {
            if (mod == null || rig == null)
            {
                reason = "invalid_args";
                return false;
            }
            if (socketIndex < 0 || socketIndex >= mod.MaxSockets)
            {
                reason = "invalid_socket";
                return false;
            }
            if (!RigDatabase.IsCompatible(rig.Def, mod.Def))
            {
                reason = "incompatible_target";
                return false;
            }

            RigInstance previous = mod.Sockets[socketIndex];
            if (previous == rig)
            {
                reason = null;
                return true;
            }

            Rigs.Remove(rig);
            if (FindEquippedRig(rig, out ModuleInstance oldMod, out int oldIdx))
                oldMod.Sockets[oldIdx] = null;

            if (previous != null)
                Rigs.Add(previous);

            mod.Sockets[socketIndex] = rig;
            reason = null;
            return true;
        }

        public RigInstance UnequipRig(ModuleInstance mod, int socketIndex, bool returnToBag = true)
        {
            if (mod == null || socketIndex < 0 || socketIndex >= mod.MaxSockets)
                return null;
            RigInstance rig = mod.Sockets[socketIndex];
            if (rig == null) return null;

            mod.Sockets[socketIndex] = null;
            if (returnToBag)
                Rigs.Add(rig);
            return rig;
        }

        public bool FindEquippedRig(RigInstance rig, out ModuleInstance ownerMod, out int socketIndex)
        {
            if (rig != null)
            {
                foreach (var slot in Slots)
                {
                    ModuleInstance mod = slot.Module;
                    if (mod == null) continue;
                    for (int i = 0; i < mod.Sockets.Length; i++)
                    {
                        if (mod.Sockets[i] == rig)
                        {
                            ownerMod = mod;
                            socketIndex = i;
                            return true;
                        }
                    }
                }
            }
            ownerMod = null;
            socketIndex = -1;
            return false;
        }

        public int CountByCategory(string category)
        {
            int count = 0;
            foreach (var slot in Slots)
            {
                if (slot.Module?.Def == null) continue;
                string cat = slot.Module.Def.Category;
                if (category == "weapon")
                {
                    if (ModuleEffectsPipeline.IsWeaponCategory(cat)) count++;
                }
                else if (cat == category)
                {
                    count++;
                }
            }
            return count;
        }

        public ComputedBuild ComputeBuild(in BuildEvalContext ctx = default)
        {
            return StatCalculator.ComputeBuild(_db, this, in ctx);
        }

        public LoadoutValidationResult ValidateLoadout(in BuildEvalContext ctx = default)
        {
            ComputedBuild build = ComputeBuild(in ctx);
            var res = new LoadoutValidationResult { Build = build };

            int primaryCount = CountByCategory("primary_weapon");
            int thrusterCount = CountByCategory("thruster");
            int generatorCount = CountByCategory("generator");

            if (Chassis != null && Chassis.Locked)
                res.Warnings.Add(new LoadoutWarning("locked_chassis", _db.Localization.Get("en", "inventory.warn.lockedChassis")));
            if (primaryCount < 1)
                res.Warnings.Add(new LoadoutWarning("missing_primary_weapon", _db.Localization.Get("en", "inventory.warn.missingPrimary")));
            if (thrusterCount < 1)
                res.Warnings.Add(new LoadoutWarning("missing_thruster", _db.Localization.Get("en", "inventory.warn.missingThruster")));
            if (generatorCount < 1)
                res.Warnings.Add(new LoadoutWarning("missing_generator", _db.Localization.Get("en", "inventory.warn.missingGenerator")));
            if (thrusterCount >= 1 && build.MaxSpeed <= 0f)
                res.Warnings.Add(new LoadoutWarning("overweight", "Insufficient thrust to move chassis weight."));
            if (build.WeightStatus == WeightStatus.Blocked)
                res.Warnings.Add(new LoadoutWarning("weight_overload_blocked", "Weight exceeds 300% maximum limit."));
            if (build.MaxWeaponBatteryCost > build.UsableMaxBattery)
                res.Warnings.Add(new LoadoutWarning("weapon_battery_exceeded", "Weapon energy cost exceeds usable battery."));
            if (!build.DisableBoost && build.BoostPeakBatteryCost > build.UsableMaxBattery)
                res.Warnings.Add(new LoadoutWarning("boost_battery_exceeded", "Boost energy cost exceeds usable battery."));

            return res;
        }

        public LoadoutInventory Clone()
        {
            var copy = new LoadoutInventory(_db, ChassisId, MetaPoints);
            foreach (var slot in Slots)
            {
                if (slot.Module == null) continue;
                var newMod = copy.CreateModule(slot.Module.DefId, slot.Module.Rarity);
                copy.EquipModule(slot.Id, newMod, out _);
                for (int i = 0; i < slot.Module.Sockets.Length; i++)
                {
                    RigInstance rig = slot.Module.Sockets[i];
                    if (rig != null)
                    {
                        var newRig = copy.CreateRig(rig.DefId, rig.Rarity);
                        copy.EquipRig(newMod, i, newRig, out _);
                    }
                }
            }
            foreach (var rig in Rigs)
            {
                copy.AddRig(rig.DefId, rig.Rarity);
            }
            return copy;
        }

        public string SerializeLoadout()
        {
            var sb = new StringBuilder();
            sb.Append("format=hardpoints_v1\n");
            sb.Append("chassis=").Append(ChassisId).Append('\n');
            foreach (var slot in Slots)
            {
                if (slot.Module != null)
                    sb.Append("slot=").Append(slot.Id).Append(',').Append(slot.Module.DefId).Append('\n');
            }
            return sb.ToString();
        }

        public static LoadoutInventory DeserializeLoadout(GameDatabase db, string data)
        {
            if (db == null || string.IsNullOrWhiteSpace(data)) return null;

            string[] lines = data.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            string formatTag = null;
            string chassisId = null;
            var slotPairs = new List<(string slotId, string defId)>();

            foreach (string rawLine in lines)
            {
                string line = rawLine.Trim();
                if (line.StartsWith("format=", StringComparison.Ordinal))
                    formatTag = line.Substring("format=".Length);
                else if (line.StartsWith("chassis=", StringComparison.Ordinal))
                    chassisId = line.Substring("chassis=".Length);
                else if (line.StartsWith("slot=", StringComparison.Ordinal))
                {
                    string rest = line.Substring("slot=".Length);
                    int comma = rest.IndexOf(',');
                    if (comma > 0)
                        slotPairs.Add((rest.Substring(0, comma).Trim(), rest.Substring(comma + 1).Trim()));
                }
            }

            if (formatTag != "hardpoints_v1") return null;
            ChassisDef chassis = db.Chassis.Get(chassisId);
            if (chassis == null || chassis.Locked) return null;

            var inv = new LoadoutInventory(db, chassis.Id);
            foreach (var (slotId, defId) in slotPairs)
            {
                if (!inv.EquipModule(slotId, defId))
                    return null;
            }
            if (!inv.ValidateLoadout().IsValid)
                return null;
            return inv;
        }
    }
}
