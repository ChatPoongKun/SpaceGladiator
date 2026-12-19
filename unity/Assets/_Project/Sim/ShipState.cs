using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public static class ShipConstants
    {
        public const float Radius = 23f;
        public const float ShieldMargin = 1.3f;
        public const float DestructionDuration = 0.7f;
        public const float HitInvulnDuration = 0.5f;
        public const float InvulnBlinkInterval = 0.05f;
        public const float DriftThreshold = 50f;
        public const float DriftDeceleration = 100f;
        public const float BrakeStopSpeed = 10f;
        public const float NaturalDrag = 0.5f;
        public const float BoostMinDuration = 0.2f;
        public const float BoostMinCooldown = 0.5f;
        public const float BoostOverspeedDecay = 8f;
        public const float BoostFailDuration = 0.48f;
        public const float ShieldRegenDelay = 2.0f;
        public const float WrapBonusSpeed = 110f;
        public const float HitKnockbackSpeed = 190f;
        public const float HullKnockbackSpeed = 270f;
        public const float KnockbackDecay = 14f;
        public const float DefaultMass = 1.6f;
        public const float MassWeightScale = 60f;
        public const float MinMass = 0.5f;
        public const float CombatPower = 100f;
        public const float PushDecay = 8f;
    }

    public enum DamageLayer
    {
        None = 0,
        Shield = 1,
        Armor = 2,
        Hull = 3
    }

    public struct DamageRecoveryStack
    {
        public float Rate;
        public float Remaining;
        public DamageLayer Layer;
    }

    public struct TimedRegenBuff
    {
        public float Rate;
        public float Remaining;
        public bool Uninterruptible;
    }

    /// <summary>
    /// Simulation state for the player ship matching src/combat/ship.lua with 4 separated velocity channels
    /// and Unity +Y Up, CCW angle convention (pi/2 = facing +Y up).
    /// </summary>
    public sealed class ShipState
    {
        public const int MaxRecoveryStacks = 16;

        public string ChassisId = "striker";
        public Vec2 Position;
        public Vec2 PrevPosition;
        public float Angle; // CCW radians, pi/2 = Up (+Y)

        // 4 separated velocity channels
        public Vec2 Velocity;
        public Vec2 WrapVelocity;
        public Vec2 KnockbackVelocity;
        public Vec2 ExternalPushVelocity;

        public float Mass = ShipConstants.DefaultMass;
        public float TotalWeight;

        public bool Accelerating;
        public bool Braking;
        public float TurnSpeed = 4.5f;
        public float Brake = 2.5f;
        public float Thrust = 350f;
        public float MaxSpeed = 250f;

        // Boost & Phase Shift
        public bool Boosting;
        public bool BoostLockout;
        public bool DisableBoost;
        public float BoostRemaining;
        public float BoostMinRemaining;
        public float BoostLevel;
        public float BoostCooldownTimer;
        public float BoostCooldown;
        public float BoostDuration = 0.48f;
        public float BoostSpeed = 450f;
        public float BoostThrust = 1800f;
        public float BoostCost = 250f;
        public float ThrustBatteryCost;
        public Vec2 BoostDir = Vec2.Up;
        public Vec2 BoostOrigin;
        public float BoostFailTimer;
        public int BoostFailSeed;
        public Vec2 BoostFailOrigin;
        public float BoostFailAngle;

        public bool PhaseShiftActive;
        public float PhaseShiftElapsed;
        public float PhaseShiftDuration;
        public float PhaseShiftDistance;
        public Vec2 PhaseShiftOrigin;
        public Vec2 PhaseShiftTarget;

        // 3-layer defense + battery
        public float Shield = 1000f;
        public float MaxShield = 1000f;
        public float ShieldRegen;
        public float ShieldRegenBatteryCost;
        public float ShieldRegenDelay = ShipConstants.ShieldRegenDelay;
        public float ShieldRegenTimer;

        public float Armor = 1000f;
        public float MaxArmor = 1000f;

        public int Hull = 3;
        public int MaxHull = 3;

        public float Battery = 1000f;
        public float MaxBattery = 1000f;
        public float BatteryRecharge = 120f;
        public float BatteryReserve;
        public float PassiveBatteryDrain;
        public float BatteryRechargeDelay;
        public float BatteryRechargeTimer;
        public float FullShieldBatteryRechargeMult = 1f;

        // Overdrive
        public float OverdriveMaxDuration;
        public float OverdrivePenalty = 0.5f;
        public bool OverdriveActive;
        public float OverdriveTimer;
        public bool OverdriveExhausted;

        // Wrap & invulnerability & combat telemetry
        public float WrapBonusSpeed = ShipConstants.WrapBonusSpeed;
        public float WrapInvulnDuration;
        public int WrapEvents;
        public float InvulnTimer;
        public float InvulnDuration;
        public float DestructionAge;

        public int DamageCount;
        public int HullDamageCount;
        public DamageLayer LastHitLayer;
        public float ShieldDamageTaken;
        public float ArmorDamageTaken;

        // Module modifiers & timed buffs
        public float DamageReduction;
        public float BrakingDamageReduction;
        public float KnockbackReduction;
        public float DamageToBatteryRatio;
        public float DecelEnergyGain;
        public float FlywheelDuration;
        public float FlywheelTimer;
        public float PhaseAmpDuration;
        public float PhaseAmpTimer;
        public float EvadeFlashTimer;

        public float DamageRecoveryRatio;
        public float DamageRecoveryDuration;
        public DamageLayer DamageRecoveryLayer = DamageLayer.Armor;
        public readonly DamageRecoveryStack[] RecoveryStacks = new DamageRecoveryStack[MaxRecoveryStacks];
        public int RecoveryStackCount;

        public float HullHitArmorRegenPct;
        public float HullHitArmorRegenDuration;
        public TimedRegenBuff HullHitArmorRegen;

        public float BoostShieldRegenRate;
        public float BoostShieldRegenDuration;
        public TimedRegenBuff BoostShieldRegenBuff;

        public bool DirectionalBarrierActive;
        public float DirectionalBarrierAngle;
        public float DirectionalBarrierHalfAngleRad = 12f * (MathUtil.Pi / 180f);
        public float DirectionalBarrierDamageReduction = 0.5f;

        // Phase 2 ComputedBuild specs & effect lists
        public float VelocityAmmoPctPerKm;
        public float TurretTurnSpeedMult = 1f;
        public BoostFlameSpec BoostFlame;
        public SpeedEvasionSpec SpeedEvasion;
        public List<SpeedScaledEvasionSpec> SpeedScaledEvasions { get; } = new List<SpeedScaledEvasionSpec>(2);
        public List<DamageRecoveryEffectSpec> DamageRecoveryEffects { get; } = new List<DamageRecoveryEffectSpec>(4);
        public List<HullHitArmorRegenSpec> HullHitArmorRegenEffects { get; } = new List<HullHitArmorRegenSpec>(2);
        public List<BoostShieldRegenSpec> BoostShieldRegenEffects { get; } = new List<BoostShieldRegenSpec>(2);

        public ShipState(float arenaWidth = ArenaBounds.BaseWidth, float arenaHeight = ArenaBounds.BaseHeight)
        {
            ResetPose(new Vec2(arenaWidth * 0.5f, arenaHeight * 0.5f), MathUtil.Pi * 0.5f);
        }

        public static float MassFromWeight(float weight)
        {
            if (weight <= 0f) return ShipConstants.DefaultMass;
            return MathF.Max(ShipConstants.MinMass, weight / ShipConstants.MassWeightScale);
        }

        public void ResetPose(Vec2 position, float angle = MathUtil.Pi * 0.5f)
        {
            Position = position;
            PrevPosition = position;
            Angle = MathUtil.PositiveMod(angle, MathUtil.Tau);
            Velocity = Vec2.Zero;
            WrapVelocity = Vec2.Zero;
            KnockbackVelocity = Vec2.Zero;
            ExternalPushVelocity = Vec2.Zero;
            BoostDir = Vec2.FromAngle(Angle);
            BoostOrigin = position;
            BoostFailOrigin = position;
            Accelerating = false;
            Braking = false;
            Boosting = false;
            BoostLockout = false;
            BoostRemaining = 0f;
            BoostMinRemaining = 0f;
            BoostLevel = 0f;
            BoostCooldownTimer = 0f;
            BoostFailTimer = 0f;
            PhaseShiftActive = false;
            InvulnTimer = 0f;
            InvulnDuration = 0f;
            DestructionAge = 0f;
            WrapEvents = 0;
        }

        public float Speed => Velocity.Length;

        public Vec2 WorldVelocity => Velocity + WrapVelocity + KnockbackVelocity;

        public bool HasShield => MaxShield > 0f && Shield > 0f;

        public float HitRadius => HasShield ? ShipConstants.Radius * ShipConstants.ShieldMargin : ShipConstants.Radius;

        public bool IsDestroyed => Hull <= 0;

        public bool IsInvulnerable => InvulnTimer > 0f;

        public float UsableMaxBattery => MathF.Max(0f, MaxBattery - BatteryReserve);

        public bool CanOverdrive => OverdriveMaxDuration > 0f && !OverdriveExhausted;

        public bool IsFlywheelActive => FlywheelTimer > 0f;

        public bool IsPhaseAmpActive => PhaseAmpTimer > 0f;

        public bool CanSpendBattery(float amount)
        {
            if (amount <= 0f) return true;
            if (Battery >= amount) return true;
            return CanOverdrive;
        }

        public bool SpendBattery(float amount)
        {
            if (amount <= 0f) return true;
            if (!CanSpendBattery(amount)) return false;

            Battery -= amount;
            if (BatteryRechargeDelay > 0f)
                BatteryRechargeTimer = MathF.Max(BatteryRechargeTimer, BatteryRechargeDelay);

            if (Battery < 0f && CanOverdrive && !OverdriveActive)
            {
                OverdriveActive = true;
                OverdriveTimer = 0f;
            }
            return true;
        }

        public void RechargeBattery(float amount)
        {
            if (amount <= 0f) return;
            Battery = MathF.Min(UsableMaxBattery, Battery + amount);
            if (Battery >= 0f)
            {
                OverdriveActive = false;
                OverdriveTimer = 0f;
                OverdriveExhausted = false;
            }
        }

        public void GrantInvulnerability(float duration)
        {
            if (duration <= 0f) return;
            if (duration > InvulnTimer)
            {
                InvulnTimer = duration;
                InvulnDuration = duration;
            }
        }

        public float ComputeProjectileEvasionChance()
        {
            float speedPx = Speed;
            float combined = 0f;

            if (SpeedEvasion != null && speedPx >= SpeedEvasion.MinSpeedPx)
            {
                float c = MathUtil.Clamp(SpeedEvasion.Chance, 0f, 0.95f);
                combined = 1f - (1f - combined) * (1f - c);
            }

            if (SpeedScaledEvasions.Count > 0)
            {
                float speedKm = Units.PxToKm(speedPx);
                for (int i = 0; i < SpeedScaledEvasions.Count; i++)
                {
                    var spec = SpeedScaledEvasions[i];
                    if (spec == null || speedKm < spec.MinSpeedKm) continue;
                    float span = MathF.Max(0.001f, spec.MaxSpeedKm - spec.MinSpeedKm);
                    float t = MathUtil.Clamp((speedKm - spec.MinSpeedKm) / span, 0f, 1f);
                    float c = MathUtil.Clamp(spec.MinChance + (spec.MaxChance - spec.MinChance) * t, 0f, 0.95f);
                    combined = 1f - (1f - combined) * (1f - c);
                }
            }

            return MathUtil.Clamp(combined, 0f, 0.95f);
        }

        public bool TryGetKineticBarrierGeom(out float radius, out float angle, out float halfAngleRad)
        {
            if (DirectionalBarrierActive && !IsDestroyed)
            {
                radius = HitRadius + 18f;
                angle = DirectionalBarrierAngle;
                halfAngleRad = DirectionalBarrierHalfAngleRad;
                return true;
            }
            radius = 0f;
            angle = 0f;
            halfAngleRad = 0f;
            return false;
        }

        public bool IsPointInKineticBarrierArc(Vec2 relPos)
        {
            if (!DirectionalBarrierActive || relPos.LengthSquared <= 1e-6f) return false;
            float diff = MathF.Abs(MathUtil.ShortestAngleDiff(DirectionalBarrierAngle, relPos.ToAngle()));
            return diff <= DirectionalBarrierHalfAngleRad;
        }

        public void ResetMotionForTransition(Vec2 pos)
        {
            Position = pos;
            PrevPosition = pos;
            Velocity = Vec2.Zero;
            WrapVelocity = Vec2.Zero;
            ExternalPushVelocity = Vec2.Zero;
            KnockbackVelocity = Vec2.Zero;
            Boosting = false;
            BoostRemaining = 0f;
            BoostLevel = 0f;
            BoostCooldownTimer = 0f;
            BoostLockout = false;
            PhaseShiftActive = false;
            PhaseShiftElapsed = 0f;
            DirectionalBarrierActive = false;
        }

        public bool TryEvadeProjectile(Xoshiro128StarStar rng, SimEventBuffer events = null)
        {
            if (IsDestroyed || IsInvulnerable) return false;
            float chance = ComputeProjectileEvasionChance();
            if (chance <= 0f) return false;

            float roll = rng != null ? rng.NextFloat() : 0f;
            if (roll < chance)
            {
                EvadeFlashTimer = 0.20f;
                events?.Emit(SimEventType.Evasion, Position, chance);
                return true;
            }
            return false;
        }

        public void StopBoost(bool lockout, SimEventBuffer events = null)
        {
            bool wasBoosting = Boosting || BoostRemaining > 0f;
            Boosting = false;
            BoostRemaining = 0f;
            BoostMinRemaining = 0f;
            BoostLevel = 0f;
            if (wasBoosting)
            {
                float cooldown = MathF.Max(ShipConstants.BoostMinCooldown, BoostCooldown);
                if (cooldown > BoostCooldownTimer)
                    BoostCooldownTimer = cooldown;
                events?.Emit(SimEventType.BoostStop, Position);
            }
            if (lockout)
                BoostLockout = true;
        }

        public void AddPush(Vec2 deltaVel, float maxSpeed = 260f)
        {
            Vec2 v = ExternalPushVelocity + deltaVel;
            if (maxSpeed > 0f && v.LengthSquared > maxSpeed * maxSpeed)
                v = v.Normalized * maxSpeed;
            ExternalPushVelocity = v;
        }

        public void DisplaceWrapped(Vec2 delta, float arenaWidth, float arenaHeight)
        {
            Position = new Vec2(
                MathUtil.WrapCoord(Position.X + delta.X, arenaWidth),
                MathUtil.WrapCoord(Position.Y + delta.Y, arenaHeight));
        }

        public void RestoreVitals(float shieldDelta = 0f, bool fullShield = false, bool fullArmor = false, int hullDelta = 0)
        {
            if (fullShield) Shield = MaxShield;
            else if (shieldDelta > 0f) Shield = MathF.Min(MaxShield, Shield + shieldDelta);

            if (fullArmor) Armor = MaxArmor;
            if (hullDelta > 0) Hull = Math.Min(MaxHull, Hull + hullDelta);
        }

        public void SetWarpPose(Vec2? pos, float angle, Vec2 vel, Vec2 dir, float boostLevel, bool accelerating)
        {
            if (pos.HasValue)
            {
                PrevPosition = Position;
                Position = pos.Value;
            }
            Angle = MathUtil.PositiveMod(angle, MathUtil.Tau);
            Velocity = vel;
            WrapVelocity = Vec2.Zero;
            KnockbackVelocity = Vec2.Zero;
            ExternalPushVelocity = Vec2.Zero;
            BoostDir = dir;
            BoostLevel = MathUtil.Clamp(boostLevel, 0f, 1f);
            Accelerating = accelerating;
            Braking = false;
            Boosting = boostLevel > 0.05f;
        }

        public void FinishWarpPose(Vec2 pos, float angle, float exitSpeed = 42f)
        {
            Position = pos;
            PrevPosition = pos;
            Angle = MathUtil.PositiveMod(angle, MathUtil.Tau);
            Velocity = Vec2.FromAngle(Angle) * exitSpeed;
            WrapVelocity = Vec2.Zero;
            KnockbackVelocity = Vec2.Zero;
            ExternalPushVelocity = Vec2.Zero;
            Boosting = false;
            BoostLevel = 0f;
            Accelerating = false;
            Braking = false;
            PhaseShiftActive = false;
        }

        public void ApplyBuild(in ShipBuildParams build, bool resetVitals = false, bool overdriveSync = false)
        {
            float prevMaxShield = MaxShield;
            float prevMaxArmor = MaxArmor;
            float prevMaxBattery = MaxBattery;

            ChassisId = string.IsNullOrEmpty(build.ChassisId) ? "striker" : build.ChassisId;
            MaxShield = build.NoShield ? 0f : MathF.Max(0f, build.MaxShield);
            ShieldRegen = build.NoShield ? 0f : MathF.Max(0f, build.ShieldRegen);
            ShieldRegenBatteryCost = build.NoShield ? 0f : MathF.Max(0f, build.ShieldRegenBatteryCost);
            ShieldRegenDelay = build.ShieldRegenDelay > 0f ? build.ShieldRegenDelay : ShipConstants.ShieldRegenDelay;
            MaxArmor = MathF.Max(0f, build.MaxArmor);
            MaxHull = Math.Max(1, build.MaxHull > 0 ? build.MaxHull : 3);
            MaxBattery = MathF.Max(0f, build.MaxBattery);
            BatteryRecharge = MathF.Max(0f, build.BatteryRecharge);
            TotalWeight = MathF.Max(0f, build.TotalWeight);
            Mass = MassFromWeight(TotalWeight);
            MaxSpeed = MathF.Max(0f, build.MaxSpeed);
            Thrust = build.Thrust;
            BoostSpeed = MathF.Max(0f, build.BoostSpeed);
            BoostThrust = build.BoostThrust;
            BoostDuration = MathF.Max(0f, build.BoostDuration);
            if (BoostRemaining > BoostDuration) BoostRemaining = BoostDuration;
            if (BoostMinRemaining > BoostDuration) BoostMinRemaining = BoostDuration;
            BoostCost = MathF.Max(0f, build.BoostCost);
            BoostCooldown = MathF.Max(0f, build.BoostCooldown);
            ThrustBatteryCost = MathF.Max(0f, build.ThrustBatteryCost);
            WrapBonusSpeed = build.WrapBonusSpeed > 0f ? build.WrapBonusSpeed : ShipConstants.WrapBonusSpeed;
            TurnSpeed = MathF.Max(0f, build.TurnSpeed);
            Brake = MathF.Max(0f, build.Brake);
            WrapInvulnDuration = MathF.Max(0f, build.WrapInvulnDuration);

            DisableBoost = build.DisableBoost;
            BatteryReserve = MathF.Max(0f, build.BatteryReserve);
            PassiveBatteryDrain = MathF.Max(0f, build.PassiveBatteryDrain);
            BatteryRechargeDelay = MathF.Max(0f, build.BatteryRechargeDelay);
            FullShieldBatteryRechargeMult = build.FullShieldBatteryRechargeMult > 0f ? build.FullShieldBatteryRechargeMult : 1f;
            DecelEnergyGain = MathF.Max(0f, build.DecelEnergyGain);
            DamageReduction = MathUtil.Clamp(build.DamageReduction, 0f, 0.85f);
            BrakingDamageReduction = MathUtil.Clamp(build.BrakingDamageReduction, 0f, 0.85f);
            KnockbackReduction = MathUtil.Clamp(build.KnockbackReduction, 0f, 0.85f);
            DamageToBatteryRatio = MathF.Max(0f, build.DamageToBatteryRatio);
            OverdriveMaxDuration = MathF.Max(0f, build.OverdriveMaxDuration);
            OverdrivePenalty = build.OverdrivePenalty > 0f ? build.OverdrivePenalty : 0.5f;
            PhaseShiftDistance = MathF.Max(0f, build.PhaseShiftDistance);
            PhaseShiftDuration = MathF.Max(0f, build.PhaseShiftDuration);
            FlywheelDuration = MathF.Max(0f, build.FlywheelDuration);
            PhaseAmpDuration = MathF.Max(0f, build.PhaseAmpDuration);

            if (resetVitals)
            {
                RecoveryStackCount = 0;
                HullHitArmorRegen = default;
                BoostShieldRegenBuff = default;
                PhaseShiftActive = false;
                BoostCooldownTimer = 0f;
                OverdriveActive = false;
                OverdriveTimer = 0f;
                OverdriveExhausted = false;
                BatteryRechargeTimer = 0f;
                EvadeFlashTimer = 0f;
                FlywheelTimer = 0f;
                PhaseAmpTimer = 0f;
                DirectionalBarrierActive = false;
                DamageCount = 0;
                HullDamageCount = 0;
                ShieldDamageTaken = 0f;
                ArmorDamageTaken = 0f;
                LastHitLayer = DamageLayer.None;

                Shield = MaxShield;
                ShieldRegenTimer = 0f;
                Armor = MaxArmor;
                Hull = MaxHull;
                Battery = UsableMaxBattery;
            }
            else if (overdriveSync)
            {
                if (Battery >= 0f)
                    Battery = MathF.Min(UsableMaxBattery, Battery);
            }
            else
            {
                if (MaxShield > prevMaxShield) Shield += MaxShield - prevMaxShield;
                Shield = MathF.Min(MaxShield, Shield);
                if (MaxArmor > prevMaxArmor) Armor += MaxArmor - prevMaxArmor;
                Armor = MathF.Min(MaxArmor, Armor);
                Hull = Math.Min(MaxHull, Hull);
                if (MaxBattery > prevMaxBattery) Battery += MaxBattery - prevMaxBattery;
                Battery = MathF.Min(UsableMaxBattery, Battery);
            }
        }

        public void ApplyBuild(ComputedBuild build, bool resetVitals = false, bool overdriveSync = false)
        {
            if (build == null) return;

            ShipBuildParams p = build.ToShipBuildParams();
            ApplyBuild(in p, resetVitals, overdriveSync);

            VelocityAmmoPctPerKm = MathF.Max(0f, build.VelocityAmmoPctPerKm);
            TurretTurnSpeedMult = build.TurretTurnSpeedMult > 0f ? build.TurretTurnSpeedMult : 1f;
            BoostFlame = build.BoostFlame;
            SpeedEvasion = build.SpeedEvasion;

            SpeedScaledEvasions.Clear();
            SpeedScaledEvasions.AddRange(build.SpeedScaledEvasions);

            DamageRecoveryEffects.Clear();
            DamageRecoveryEffects.AddRange(build.DamageRecoveryEffects);
            if (DamageRecoveryEffects.Count > 0)
            {
                DamageRecoveryRatio = DamageRecoveryEffects[0].Ratio;
                DamageRecoveryDuration = DamageRecoveryEffects[0].Duration;
                DamageRecoveryLayer = DamageRecoveryEffects[0].Layer;
            }
            else
            {
                DamageRecoveryRatio = 0f;
                DamageRecoveryDuration = 0f;
                DamageRecoveryLayer = DamageLayer.Armor;
            }

            HullHitArmorRegenEffects.Clear();
            HullHitArmorRegenEffects.AddRange(build.HullHitArmorRegenEffects);
            if (HullHitArmorRegenEffects.Count > 0)
            {
                HullHitArmorRegenPct = HullHitArmorRegenEffects[0].Percent;
                HullHitArmorRegenDuration = HullHitArmorRegenEffects[0].Duration;
            }
            else
            {
                HullHitArmorRegenPct = 0f;
                HullHitArmorRegenDuration = 0f;
            }

            BoostShieldRegenEffects.Clear();
            BoostShieldRegenEffects.AddRange(build.BoostShieldRegenEffects);
            if (BoostShieldRegenEffects.Count > 0)
            {
                BoostShieldRegenRate = BoostShieldRegenEffects[0].Rate;
                BoostShieldRegenDuration = BoostShieldRegenEffects[0].Duration;
            }
            else
            {
                BoostShieldRegenRate = 0f;
                BoostShieldRegenDuration = 0f;
            }
        }
    }
}
