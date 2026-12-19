using System;
using System.Collections.Generic;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    public enum WeightStatus
    {
        Normal = 0,
        Overload = 1,
        Blocked = 2
    }

    public sealed class RigInstance
    {
        public int Id { get; }
        public string DefId { get; }
        public RigDef Def { get; }
        public string Rarity { get; }

        public RigInstance(int id, RigDef def, string rarityOverride = null)
        {
            Id = id;
            Def = def ?? throw new ArgumentNullException(nameof(def));
            DefId = def.Id;
            Rarity = RarityDatabase.Normalize(string.IsNullOrEmpty(rarityOverride) ? def.Rarity : rarityOverride);
        }
    }

    public sealed class ModuleInstance
    {
        public int Id { get; }
        public string DefId { get; }
        public ModuleDef Def { get; }
        public string Rarity { get; }
        public string SlotId { get; internal set; }
        public int MaxSockets { get; }
        public RigInstance[] Sockets { get; }

        public ModuleInstance(int id, ModuleDef def, string rarityOverride = null)
        {
            Id = id;
            Def = def ?? throw new ArgumentNullException(nameof(def));
            DefId = def.Id;
            Rarity = RarityDatabase.Normalize(string.IsNullOrEmpty(rarityOverride) ? def.Rarity : rarityOverride);
            MaxSockets = Math.Max(0, def.MaxSockets);
            Sockets = new RigInstance[MaxSockets];
        }

        public int EquippedSocketCount
        {
            get
            {
                int count = 0;
                for (int i = 0; i < Sockets.Length; i++)
                {
                    if (Sockets[i] != null) count++;
                }
                return count;
            }
        }
    }

    public sealed class HardpointSlotState
    {
        public HardpointSlotDef Def { get; }
        public ModuleInstance Module { get; internal set; }

        public string Id => Def.Id;
        public string SlotType => Def.SlotType;
        public bool Required => Def.Required;

        public HardpointSlotState(HardpointSlotDef def)
        {
            Def = def ?? throw new ArgumentNullException(nameof(def));
        }
    }

    public struct BuildEvalContext
    {
        public bool FeverActive;
        public float ExtraPenalty;
        public bool FlywheelActive;
        public bool PhaseAmpActive;
    }

    public sealed class LoadoutWarning
    {
        public string Code { get; }
        public string Message { get; }

        public LoadoutWarning(string code, string message)
        {
            Code = code;
            Message = message;
        }
    }

    public sealed class BoostFlameSpec
    {
        public float Damage;
        public float TickInterval = 0.1f;
        public float Length = 160f;
        public float Width = 28f;
        public float VisualScale = 2.0f;
    }

    public sealed class DamageRecoveryEffectSpec
    {
        public float Ratio;
        public float Duration = 4.0f;
        public DamageLayer Layer = DamageLayer.Armor;
    }

    public sealed class HullHitArmorRegenSpec
    {
        public float Percent;
        public float Duration = 4.0f;
    }

    public sealed class BoostShieldRegenSpec
    {
        public float Rate;
        public float Duration = 0.5f;
        public bool Uninterruptible = true;
    }

    public sealed class SpeedEvasionSpec
    {
        public float MinSpeedPx = 200f;
        public float Chance = 0.5f;
    }

    public sealed class SpeedScaledEvasionSpec
    {
        public float MinSpeedKm = 10f;
        public float MaxSpeedKm = 50f;
        public float MinChance = 0.10f;
        public float MaxChance = 0.50f;
    }

    public sealed class ComputedBuild
    {
        public string ChassisId;
        public ChassisDef Chassis;
        public int UsedSlots;
        public int TotalSlots;

        public float ChassisWeight;
        public float ModuleWeight;
        public float TotalWeight;
        public WeightStatus WeightStatus;
        public float WeightRatio;
        public int WeightPct;
        public float WeightWarnLimit;
        public float WeightMaxLimit;
        public int OverloadExcessPct;
        public float OverloadPenalty;
        public int OverloadPenaltyPct;

        public float MaxShield;
        public float ShieldRegen;
        public float ShieldRegenBatteryCost;
        public float ShieldRegenDelay = ShipConstants.ShieldRegenDelay;
        public float MaxArmor;
        public int MaxHull = 3;
        public float MaxBattery;
        public float UsableMaxBattery;
        public float BatteryRecharge;
        public float BatteryReserve;
        public float PassiveBatteryDrain;
        public float BatteryRechargeDelay;
        public float FullShieldBatteryRechargeMult = 1f;

        public float Thrust;
        public float MaxSpeed;
        public float Acceleration;
        public float BoostSpeed;
        public float BoostAcceleration;
        public float BoostDuration;
        public float BoostCost;
        public float ThrustBatteryCost;
        public float TurnSpeed;
        public float Brake;

        public bool NoShield;
        public bool DisableBoost;
        public float WrapSpeedMult = 1f;
        public float WrapInvulnDuration;
        public float DamageReduction;
        public float BrakingDamageReduction;
        public float KnockbackReduction;
        public float DamageToBatteryRatio;
        public float DecelEnergyGain;
        public float VelocityAmmoPctPerKm;
        public float TurretTurnSpeedMult = 1f;
        public float FlywheelDuration;
        public float PhaseAmpDuration;

        public float OverdriveMaxDuration;
        public float OverdrivePenalty = 0.5f;
        public float PhaseShiftDistance;
        public float PhaseShiftDuration;
        public BoostFlameSpec BoostFlame;
        public SpeedEvasionSpec SpeedEvasion;

        public List<DamageRecoveryEffectSpec> DamageRecoveryEffects { get; } = new List<DamageRecoveryEffectSpec>();
        public List<HullHitArmorRegenSpec> HullHitArmorRegenEffects { get; } = new List<HullHitArmorRegenSpec>();
        public List<BoostShieldRegenSpec> BoostShieldRegenEffects { get; } = new List<BoostShieldRegenSpec>();
        public List<SpeedScaledEvasionSpec> SpeedScaledEvasions { get; } = new List<SpeedScaledEvasionSpec>();
        public List<DroneBaySpec> DefenseDroneBays { get; } = new List<DroneBaySpec>();

        public List<WeaponConfig> PrimaryWeaponModules { get; } = new List<WeaponConfig>();
        public List<WeaponConfig> SecondaryWeaponModules { get; } = new List<WeaponConfig>();
        public List<WeaponConfig> AllWeaponModules { get; } = new List<WeaponConfig>();

        public float MaxWeaponBatteryCost;
        public string MaxWeaponBatteryName;
        public float BoostPeakBatteryCost;
        public float MaxSingleActionBatteryCost;
        public float MaxPartBatteryCost;
        public string MaxPartBatteryName;
        public float TotalDps;

        // Intermediate accumulators used during build computation
        internal float MaxShieldBonus;
        internal float ShieldRegenBonus;
        internal float ShieldRegenMult = 1f;
        internal float ShieldRegenBatteryCostBonus;
        internal float ShieldRegenBatteryCostMult = 1f;
        internal float ShieldRegenDelayMult = 1f;
        internal float MaxArmorBonus;
        internal float MaxHullBonus;
        internal float MaxBatteryBonus;
        internal float BatteryRechargeBonus;
        internal float BatteryRechargeMult = 1f;
        internal float ThrustBonus;
        internal float BoostThrustBonus;
        internal float BoostDurationBonus;
        internal float BoostCostBase;
        internal float BoostCostBonus;
        internal float ThrustBatteryCostBonus;
        internal float TurnSpeedBonus;
        internal float BrakeBonus;

        public ShipBuildParams ToShipBuildParams()
        {
            return new ShipBuildParams
            {
                ChassisId = ChassisId,
                FromChassis = true,
                NoShield = NoShield,
                MaxShield = MaxShield,
                ShieldRegen = ShieldRegen,
                ShieldRegenBatteryCost = ShieldRegenBatteryCost,
                ShieldRegenDelay = ShieldRegenDelay,
                MaxArmor = MaxArmor,
                MaxHull = MaxHull,
                MaxBattery = MaxBattery,
                BatteryRecharge = BatteryRecharge,
                BatteryReserve = BatteryReserve,
                PassiveBatteryDrain = PassiveBatteryDrain,
                BatteryRechargeDelay = BatteryRechargeDelay,
                FullShieldBatteryRechargeMult = FullShieldBatteryRechargeMult,
                TotalWeight = TotalWeight,
                MaxSpeed = MaxSpeed,
                Thrust = Acceleration,
                BoostSpeed = BoostSpeed,
                BoostThrust = BoostAcceleration,
                BoostDuration = BoostDuration,
                BoostCost = BoostCost,
                ThrustBatteryCost = ThrustBatteryCost,
                TurnSpeed = TurnSpeed,
                Brake = Brake,
                WrapBonusSpeed = ShipConstants.WrapBonusSpeed * WrapSpeedMult,
                WrapInvulnDuration = WrapInvulnDuration,
                DisableBoost = DisableBoost,
                DecelEnergyGain = DecelEnergyGain,
                DamageReduction = DamageReduction,
                BrakingDamageReduction = BrakingDamageReduction,
                KnockbackReduction = KnockbackReduction,
                DamageToBatteryRatio = DamageToBatteryRatio,
                OverdriveMaxDuration = OverdriveMaxDuration,
                OverdrivePenalty = OverdrivePenalty,
                PhaseShiftDistance = PhaseShiftDistance,
                PhaseShiftDuration = PhaseShiftDuration,
                FlywheelDuration = FlywheelDuration,
                PhaseAmpDuration = PhaseAmpDuration
            };
        }
    }

    public sealed class LoadoutValidationResult
    {
        public bool IsValid => Warnings.Count == 0;
        public List<LoadoutWarning> Warnings { get; } = new List<LoadoutWarning>();
        public ComputedBuild Build { get; set; }
    }
}
