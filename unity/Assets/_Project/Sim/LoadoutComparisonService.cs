using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    public sealed class LoadoutDeltaReport
    {
        public ComputedBuild Current;
        public ComputedBuild Candidate;
        public float DeltaMaxShield;
        public float DeltaMaxArmor;
        public int DeltaMaxHull;
        public float DeltaMaxBattery;
        public float DeltaBatteryRecharge;
        public float DeltaMaxSpeed;
        public int DeltaWeightPct;
        public float DeltaTotalDps;
        public WeightStatus CandidateWeightStatus;
    }

    /// <summary>
    /// Compares current Armory build stats against equipping a candidate ModuleDef or RigDef
    /// into a target hardpoint slot without mutating the active inventory.
    /// </summary>
    public static class LoadoutComparisonService
    {
        public static LoadoutDeltaReport CompareModuleCandidate(
            GameDatabase db,
            LoadoutInventory current,
            string slotId,
            ModuleDef candidateModule,
            TechBonusSummary techBonuses = null)
        {
            ComputedBuild curBuild = StatCalculator.ComputeBuild(db, current, default, techBonuses);

            LoadoutInventory clone = current.Clone();
            if (candidateModule == null)
            {
                clone.UnequipModule(slotId);
            }
            else
            {
                clone.EquipModule(slotId, candidateModule.Id, candidateModule.Rarity);
            }

            ComputedBuild candBuild = StatCalculator.ComputeBuild(db, clone, default, techBonuses);
            return BuildReport(curBuild, candBuild);
        }

        public static LoadoutDeltaReport CompareRigCandidate(
            GameDatabase db,
            LoadoutInventory current,
            string slotId,
            int socketIndex,
            RigDef candidateRig,
            TechBonusSummary techBonuses = null)
        {
            ComputedBuild curBuild = StatCalculator.ComputeBuild(db, current, default, techBonuses);

            LoadoutInventory clone = current.Clone();
            HardpointSlotState targetSlot = clone.GetSlot(slotId);
            if (targetSlot?.Module != null)
            {
                if (candidateRig == null)
                {
                    clone.UnequipRig(targetSlot.Module, socketIndex, returnToBag: false);
                }
                else
                {
                    RigInstance rig = clone.CreateRig(candidateRig.Id, candidateRig.Rarity);
                    clone.EquipRig(targetSlot.Module, socketIndex, rig, out _);
                }
            }

            ComputedBuild candBuild = StatCalculator.ComputeBuild(db, clone, default, techBonuses);
            return BuildReport(curBuild, candBuild);
        }

        private static LoadoutDeltaReport BuildReport(ComputedBuild curBuild, ComputedBuild candBuild)
        {
            return new LoadoutDeltaReport
            {
                Current = curBuild,
                Candidate = candBuild,
                DeltaMaxShield = candBuild.MaxShield - curBuild.MaxShield,
                DeltaMaxArmor = candBuild.MaxArmor - curBuild.MaxArmor,
                DeltaMaxHull = candBuild.MaxHull - curBuild.MaxHull,
                DeltaMaxBattery = candBuild.MaxBattery - curBuild.MaxBattery,
                DeltaBatteryRecharge = candBuild.BatteryRecharge - curBuild.BatteryRecharge,
                DeltaMaxSpeed = candBuild.MaxSpeed - curBuild.MaxSpeed,
                DeltaWeightPct = candBuild.WeightPct - curBuild.WeightPct,
                DeltaTotalDps = candBuild.TotalDps - curBuild.TotalDps,
                CandidateWeightStatus = candBuild.WeightStatus
            };
        }
    }
}
