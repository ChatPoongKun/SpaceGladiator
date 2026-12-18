using System;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    public struct ShipBuildParams
    {
        public string ChassisId;
        public bool FromChassis;
        public bool NoShield;
        public float MaxShield;
        public float ShieldRegen;
        public float ShieldRegenBatteryCost;
        public float ShieldRegenDelay;
        public float MaxArmor;
        public int MaxHull;
        public float MaxBattery;
        public float BatteryRecharge;
        public float BatteryReserve;
        public float PassiveBatteryDrain;
        public float BatteryRechargeDelay;
        public float FullShieldBatteryRechargeMult;
        public float TotalWeight;
        public float MaxSpeed;
        public float Thrust;
        public float BoostSpeed;
        public float BoostThrust;
        public float BoostDuration;
        public float BoostCost;
        public float BoostCooldown;
        public float ThrustBatteryCost;
        public float TurnSpeed;
        public float Brake;
        public float WrapBonusSpeed;
        public float WrapInvulnDuration;
        public bool DisableBoost;
        public float DecelEnergyGain;
        public float DamageReduction;
        public float BrakingDamageReduction;
        public float KnockbackReduction;
        public float DamageToBatteryRatio;
        public float OverdriveMaxDuration;
        public float OverdrivePenalty;
        public float PhaseShiftDistance;
        public float PhaseShiftDuration;
        public float FlywheelDuration;
        public float PhaseAmpDuration;

        public static ShipBuildParams CreateDefault()
        {
            return new ShipBuildParams
            {
                ChassisId = "striker",
                FromChassis = true,
                MaxShield = 200f,
                ShieldRegen = 10f,
                ShieldRegenBatteryCost = 0f,
                ShieldRegenDelay = ShipConstants.ShieldRegenDelay,
                MaxArmor = 500f,
                MaxHull = 3,
                MaxBattery = 20f,
                BatteryRecharge = 4f,
                FullShieldBatteryRechargeMult = 1f,
                TotalWeight = 55f,
                MaxSpeed = 250f,
                Thrust = 350f,
                BoostSpeed = 450f,
                BoostThrust = 1800f,
                BoostDuration = 0.48f,
                BoostCost = 10f,
                TurnSpeed = 4.5f,
                Brake = 2.5f,
                WrapBonusSpeed = ShipConstants.WrapBonusSpeed,
                OverdrivePenalty = 0.5f,
            };
        }

        /// <summary>
        /// Builds the starter Striker loadout stats from GameDatabase
        /// (striker + spread turret + small drift thruster + core generator).
        /// </summary>
        public static ShipBuildParams CreateStarterStriker(GameDatabase db)
        {
            if (db == null) return CreateDefault();

            ChassisDef chassis = db.Chassis.Get("striker");
            ModuleDef spread = db.Modules.Get("spread turret");
            ModuleDef thruster = db.Modules.Get("small drift thruster");
            ModuleDef generator = db.Modules.Get("core generator");

            if (chassis?.BaseStats == null) return CreateDefault();

            float totalWeight = chassis.BaseStats.Weight
                + (float)(spread?.Weight ?? 0)
                + (float)(thruster?.Weight ?? 0)
                + (float)(generator?.Weight ?? 0);

            float rawThrust = chassis.BaseStats.Thrust + Stat(thruster, "thrust");
            float rawBoostThrust = chassis.BaseStats.BoostThrust + Stat(thruster, "boostThrust");
            float maxSpeed = ComputeSpeed(rawThrust, totalWeight);
            float accel = ComputeAcceleration(rawThrust, totalWeight);
            float boostSpeed = ComputeSpeed(rawBoostThrust, totalWeight);
            float boostAccel = ComputeAcceleration(rawBoostThrust, totalWeight);

            return new ShipBuildParams
            {
                ChassisId = chassis.Id,
                FromChassis = true,
                MaxShield = chassis.BaseStats.MaxShield,
                ShieldRegen = chassis.BaseStats.ShieldRegen,
                ShieldRegenBatteryCost = chassis.BaseStats.ShieldRegenBatteryCost,
                ShieldRegenDelay = ShipConstants.ShieldRegenDelay,
                MaxArmor = chassis.BaseStats.MaxArmor,
                MaxHull = Math.Max(1, chassis.BaseStats.MaxHull),
                MaxBattery = chassis.BaseStats.MaxBattery + Stat(generator, "maxBattery"),
                BatteryRecharge = chassis.BaseStats.BatteryRecharge + Stat(generator, "batteryRecharge"),
                FullShieldBatteryRechargeMult = 1f,
                TotalWeight = totalWeight,
                MaxSpeed = maxSpeed,
                Thrust = accel,
                BoostSpeed = boostSpeed,
                BoostThrust = boostAccel,
                BoostDuration = chassis.BaseStats.BoostDuration + Stat(thruster, "boostDuration"),
                BoostCost = MathF.Max(0f, chassis.BaseStats.BoostCost + Stat(thruster, "boostCost")),
                ThrustBatteryCost = MathF.Max(0f, chassis.BaseStats.ThrustBatteryCost + Stat(thruster, "thrustBatteryCost")),
                TurnSpeed = MathF.Max(0f, chassis.BaseStats.TurnSpeed + Stat(thruster, "turnSpeed")),
                Brake = MathF.Max(0f, chassis.BaseStats.Brake + Stat(thruster, "brake")),
                WrapBonusSpeed = ShipConstants.WrapBonusSpeed,
                OverdrivePenalty = 0.5f,
            };
        }

        private static float Stat(ModuleDef mod, string key)
        {
            return (mod != null && mod.TryGetNumericStat(key, out double v)) ? (float)v : 0f;
        }

        public static float ComputeSpeed(float thrust, float weight)
        {
            if (thrust <= 0f || weight <= 0f) return 0f;
            return 2000f * MathF.Pow(thrust, 0.8f) / MathF.Pow(weight, 1.2f);
        }

        public static float ComputeAcceleration(float thrust, float weight)
        {
            float speed = ComputeSpeed(thrust, weight);
            if (speed <= 0f || weight <= 0f) return 0f;
            return speed * 20f / MathF.Pow(weight, 0.5f);
        }
    }
}
