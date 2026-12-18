using System;
using SpaceGladiator.Core;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    public enum WeaponFireMode
    {
        Projectile = 0,
        Rocket = 1,
        Beam = 2,
        Mine = 3,
        DroneBay = 4,
        Decoy = 5,
        KineticBarrier = 6
    }

    public sealed class ChargeSpec
    {
        public float MaxTime = 1.5f;
        public float DamageMultMax = 1f;
        public float RangeMultMax = 1f;
        public float SpeedMultMax = 1f;
        public float ExtraBatteryCost;
    }

    public sealed class AmmoSpec
    {
        public int Max = 1;
        public float RechargeInterval = 1f;
        public float FireInterval = 0.1f;
    }

    public sealed class MineSpec
    {
        public float EjectSpeedMin = 155f;
        public float EjectSpeedMax = 245f;
        public float Drag = 4.0f;
        public float ArmDelay = 0.22f;
        public float ChainDelay = 0.08f;
        public float TriggerRadius = 26f;
        public float BlastRadius = 78f;
        public float Lifetime = 4.0f;
        public bool RandomDirection = true;
    }

    public sealed class ChainSpec
    {
        public int Count = 3;
        public float Radius = 200f;
        public float DamageMult = 1f;
    }

    public sealed class SpinUpSpec
    {
        public float DrainPerSec = 45f;
        public float RampTime = 3.0f;
        public float DecayRate = 1.5f;
        public float MinInterval = 0.06f;
    }

    public sealed class KineticBarrierSpec
    {
        public float HalfAngleDeg = 12f;
        public float HalfAngleRad = 12f * (MathUtil.Pi / 180f);
        public float DamageReduction = 0.50f;
        public float DrainPerSec = 35f;
    }

    public sealed class SlowFieldSpec
    {
        public float Radius = 260f;
        public float Duration = 5.0f;
        public float SpeedMult = 0.30f;
    }

    public sealed class DroneBaySpec
    {
        public string DefId;
        public string Role = "assault";
        public bool AutoDeploy = true;
        public int MaxCount = 3;
        public float SpawnInterval = 5.0f;
        public float Armor = 160f;
        public float Radius = 10f;
        public float Damage = 30f;
        public float FireInterval = 0.85f;
        public float ProjectileRange = 500f;
        public float ProjectileSpeed = 600f;
        public bool Homing = true;
        public float HomingTurnRate = 200f * (MathUtil.Pi / 180f);
        public float InterceptRadius = 200f;
        public float InterceptCooldown = 0.45f;
        public float InterceptDamage = 1f;
        public InterceptSpec InterceptProjectiles;
    }

    public sealed class DecoySpec
    {
        public bool CanAttack = true;
        public int MaxActive = 1;
        public float Duration = 10.0f;
        public float Armor = 350f;
        public float Radius = 23f;
        public float AggroRadius = 540f;
        public float RoamSpeed = 220f;
        public float AttackDamage = 35f;
        public float AttackInterval = 0.6f;
        public float DamageMult = 0.5f;
        public float ProjectileSpeed = 760f;
        public float ProjectileRange = 500f;
        public InterceptSpec InterceptProjectiles;
    }

    public sealed class InterceptSpec
    {
        public float Damage = 1f;
        public float RadiusBonus = 6f;
        public bool ConsumeOnHit = true;
    }

    public sealed class LowBatteryPowerSpec
    {
        public float StartRatio = 0.75f;
        public float MaxRatio = 0.15f;
        public float MinBonus = 0.05f;
        public float MaxBonus = 0.35f;
    }

    public sealed class WeaponConfig
    {
        public string SlotId;
        public string SlotType;
        public int ModuleInstanceId;
        public string DefId;
        public string Name;
        public int? WeaponIndex;
        public WeaponFireMode FireMode = WeaponFireMode.Projectile;
        public string ProjectileStyle = "twin_dart";
        public string ImpactStyle = "scatter_ring";
        public string FireSfx = "projectile";
        public string ImpactSfx = "impact";

        public float Damage = 50f;
        public int ShotCount = 1;
        public int BurstCount = 1;
        public float BurstInterval = 0.06f;
        public float[] EjectAnglesDeg;
        public float EjectBend = 38f;
        public float FireInterval = 0.18f;
        public float BeamDuration;
        public float BeamTickInterval = 0.1f;
        public float SpreadDeg;
        public float AngleInaccuracy;
        public float TargetScatterRadius;
        public float ProjectileSpeed = 900f;
        public float ProjectileRange = 600f;
        public float ProjectileRadius = 3.5f;
        public float BlastRadius = 90f;
        public float BaseBatteryCost;

        public bool Installed = true;
        public bool Disabled;
        public int ExtraCount;
        public float ExtraSpreadDeg;
        public int ExtraBurst;
        public float DamageMult = 1f;
        public float CooldownMult = 1f;
        public float ManualCooldownMult = 1f;
        public float AreaMult = 1f;
        public int Bounces;

        public bool Homing;
        public float HomingTurnRate;
        public string HomingMode = "nearest";
        public float HomingConeRad = 65f * (MathUtil.Pi / 180f);
        public int PierceCount;
        public float ProjectileSpeedJitter;
        public bool LinearFlight;
        public float EmpDuration;
        public int AwakeningTrigger;

        public ChargeSpec Charge;
        public AmmoSpec Ammo;
        public MineSpec Mine;
        public ChainSpec Chain;
        public SpinUpSpec SpinUp;
        public KineticBarrierSpec KineticBarrier;
        public SlowFieldSpec SlowField;
        public DroneBaySpec DroneBay;
        public DecoySpec Decoy;
        public InterceptSpec InterceptProjectiles;
        public LowBatteryPowerSpec LowBatteryPower;

        public static WeaponFireMode ParseFireMode(string mode)
        {
            switch (mode)
            {
                case "rocket": return WeaponFireMode.Rocket;
                case "beam": return WeaponFireMode.Beam;
                case "mine": return WeaponFireMode.Mine;
                case "drone_bay": return WeaponFireMode.DroneBay;
                case "decoy": return WeaponFireMode.Decoy;
                case "kinetic_barrier": return WeaponFireMode.KineticBarrier;
                default: return WeaponFireMode.Projectile;
            }
        }

        public static WeaponConfig CreateDefaultSpreadTurret()
        {
            return new WeaponConfig
            {
                DefId = "spread turret",
                Name = "Spread Turret",
                WeaponIndex = 1,
                FireMode = WeaponFireMode.Projectile,
                ProjectileStyle = "twin_dart",
                ImpactStyle = "scatter_ring",
                FireSfx = "projectile",
                ImpactSfx = "impact_projectile",
                Damage = 50f,
                ShotCount = 3,
                BurstCount = 1,
                FireInterval = 0.18f,
                SpreadDeg = 5f,
                AngleInaccuracy = 0.03f,
                ProjectileSpeed = 900f,
                ProjectileRange = 600f,
                BaseBatteryCost = 0f,
                ProjectileRadius = 3.5f
            };
        }

        public static WeaponConfig FromModule(ModuleDef def)
        {
            if (def == null) return CreateDefaultSpreadTurret();
            return ModuleEffectsPipeline.BuildWeaponConfig(null, def, null, null, 0.0, 0.0, default);
        }

        public WeaponConfig ShallowCopy()
        {
            return (WeaponConfig)MemberwiseClone();
        }
    }
}
