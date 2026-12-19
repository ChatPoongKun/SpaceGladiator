using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// 60Hz deterministic player ship physics, 3-layer defense, boost/overdrive/phase-shift,
    /// and toroidal wraparound solver matching src/combat/ship.lua 1:1 in Unity +Y Up, CCW coords.
    /// </summary>
    public static class ShipPhysics
    {
        public static DamageLayer TakeDamage(
            ShipState ship,
            float amount,
            Vec2 knockDir,
            float knockMult = 1f,
            SimEventBuffer events = null)
        {
            if (amount <= 0f || ship.IsDestroyed || ship.IsInvulnerable)
                return DamageLayer.None;

            float kMult = MathF.Max(0f, knockMult) * (1f - MathUtil.Clamp(ship.KnockbackReduction, 0f, 0.85f));
            amount *= 1f - MathUtil.Clamp(ship.DamageReduction, 0f, 0.85f);

            if (ship.Braking && ship.BrakingDamageReduction > 0f)
            {
                amount *= 1f - MathUtil.Clamp(ship.BrakingDamageReduction, 0f, 0.85f);
            }

            if (ship.DirectionalBarrierActive && knockDir.LengthSquared > 1e-6f)
            {
                float incomingAngle = (-knockDir).ToAngle();
                float diff = MathUtil.ShortestAngleDiff(ship.DirectionalBarrierAngle, incomingAngle);
                if (MathF.Abs(diff) <= ship.DirectionalBarrierHalfAngleRad)
                {
                    amount *= 1f - MathUtil.Clamp(ship.DirectionalBarrierDamageReduction, 0f, 0.95f);
                }
            }

            if (amount <= 0f)
                return DamageLayer.None;

            float effectiveDamage = amount;
            if (ship.DamageToBatteryRatio > 0f)
            {
                ship.RechargeBattery(effectiveDamage * ship.DamageToBatteryRatio);
            }

            ship.ShieldRegenTimer = ship.ShieldRegenDelay > 0f ? ship.ShieldRegenDelay : ShipConstants.ShieldRegenDelay;
            ship.DamageCount++;

            DamageLayer hitLayer = DamageLayer.None;
            if (ship.HasShield)
            {
                float absorbedShield = MathF.Min(ship.Shield, amount);
                ship.Shield -= absorbedShield;
                ship.ShieldDamageTaken += absorbedShield;
                amount -= absorbedShield;
                hitLayer = DamageLayer.Shield;
            }

            if (amount <= 0f)
            {
                TriggerDamageRecovery(ship, effectiveDamage);
                ApplyKnockback(ship, knockDir, ShipConstants.HitKnockbackSpeed * kMult);
                ship.LastHitLayer = hitLayer;
                events?.Emit(SimEventType.HitShield, ship.Position, effectiveDamage);
                return hitLayer;
            }

            float absorbedArmor = MathF.Min(ship.Armor, amount);
            ship.Armor -= absorbedArmor;
            ship.ArmorDamageTaken += absorbedArmor;
            hitLayer = DamageLayer.Armor;

            if (amount > absorbedArmor)
            {
                hitLayer = DamageLayer.Hull;
                ship.Hull = Math.Max(0, ship.Hull - 1);
                ship.HullDamageCount++;

                if (ship.IsDestroyed)
                {
                    ship.DestructionAge = 0f;
                    ship.InvulnTimer = 0f;
                    ship.InvulnDuration = 0f;
                    ship.Velocity = Vec2.Zero;
                    ship.WrapVelocity = Vec2.Zero;
                    ship.KnockbackVelocity = Vec2.Zero;
                    ship.Accelerating = false;
                    ship.Braking = false;
                    ship.StopBoost(false, events);
                    ship.BoostFailTimer = 0f;
                    ship.BoostCooldownTimer = 0f;
                    ship.LastHitLayer = hitLayer;
                    events?.Emit(SimEventType.ShipDestroyed, ship.Position);
                    return hitLayer;
                }

                if (ship.HullHitArmorRegenEffects.Count > 0)
                {
                    float totalRate = 0f;
                    float maxDur = 0f;
                    for (int i = 0; i < ship.HullHitArmorRegenEffects.Count; i++)
                    {
                        var eff = ship.HullHitArmorRegenEffects[i];
                        if (eff != null && eff.Percent > 0f && eff.Duration > 0f && ship.MaxArmor > 0f)
                        {
                            totalRate += (ship.MaxArmor * eff.Percent) / eff.Duration;
                            if (eff.Duration > maxDur) maxDur = eff.Duration;
                        }
                    }
                    if (totalRate > 0f && maxDur > 0f)
                    {
                        ship.HullHitArmorRegen = new TimedRegenBuff
                        {
                            Rate = totalRate,
                            Remaining = maxDur,
                            Uninterruptible = true
                        };
                    }
                }
                else if (ship.HullHitArmorRegenPct > 0f && ship.HullHitArmorRegenDuration > 0f && ship.MaxArmor > 0f)
                {
                    ship.HullHitArmorRegen = new TimedRegenBuff
                    {
                        Rate = (ship.MaxArmor * ship.HullHitArmorRegenPct) / ship.HullHitArmorRegenDuration,
                        Remaining = ship.HullHitArmorRegenDuration,
                        Uninterruptible = true
                    };
                }

                events?.Emit(SimEventType.HitHull, ship.Position, 1f);
            }
            else
            {
                events?.Emit(SimEventType.HitArmor, ship.Position, absorbedArmor);
            }

            TriggerDamageRecovery(ship, effectiveDamage);
            float kbSpeed = hitLayer == DamageLayer.Hull ? ShipConstants.HullKnockbackSpeed : ShipConstants.HitKnockbackSpeed;
            ApplyKnockback(ship, knockDir, kbSpeed * kMult);
            ship.LastHitLayer = hitLayer;
            ship.GrantInvulnerability(ShipConstants.HitInvulnDuration);
            return hitLayer;
        }

        public static void ApplyKnockback(ShipState ship, Vec2 dir, float speed)
        {
            if (speed <= 0f) return;
            float lenSq = dir.LengthSquared;
            if (lenSq <= 1e-12f) return;
            float inv = 1f / MathF.Sqrt(lenSq);
            ship.KnockbackVelocity = new Vec2(dir.X * inv * speed, dir.Y * inv * speed);
        }

        public static void Update(
            ShipState ship,
            float dt,
            float turn,
            bool thrust,
            bool brake,
            bool boostHeld,
            ArenaBounds arena,
            SimEventBuffer events = null,
            bool disableWrapDetection = false)
        {
            if (dt <= 0f) return;
            ship.PrevPosition = ship.Position;

            if (ship.IsDestroyed)
            {
                ship.DestructionAge += dt;
                return;
            }

            ship.BoostFailTimer = MathF.Max(0f, ship.BoostFailTimer - dt);
            ship.EvadeFlashTimer = MathF.Max(0f, ship.EvadeFlashTimer - dt);

            if (ship.FlywheelTimer > 0f)
            {
                ship.FlywheelTimer = MathF.Max(0f, ship.FlywheelTimer - dt);
                if (ship.FlywheelTimer <= 1e-9f) ship.FlywheelTimer = 0f;
            }
            if (ship.PhaseAmpTimer > 0f)
            {
                ship.PhaseAmpTimer = MathF.Max(0f, ship.PhaseAmpTimer - dt);
                if (ship.PhaseAmpTimer <= 1e-9f) ship.PhaseAmpTimer = 0f;
            }

            float cooldownConsumedDt = 0f;
            if (ship.BoostCooldownTimer > 0f)
            {
                cooldownConsumedDt = MathF.Min(dt, ship.BoostCooldownTimer);
                ship.BoostCooldownTimer = MathF.Max(0f, ship.BoostCooldownTimer - dt);
                if (ship.BoostCooldownTimer <= 1e-9f) ship.BoostCooldownTimer = 0f;
            }
            float cooldownBeforeBoost = ship.BoostCooldownTimer;

            // Turning (+CCW radians)
            ship.Angle = MathUtil.PositiveMod(ship.Angle + turn * ship.TurnSpeed * dt, MathUtil.Tau);

            float boostDuration = MathF.Max(0f, ship.BoostDuration);
            float minDuration = MathF.Min(boostDuration, ShipConstants.BoostMinDuration);
            float boostCostRate = MathF.Max(0f, ship.BoostCost);
            float thrustDrain = MathF.Max(0f, ship.ThrustBatteryCost);
            bool canThrust = thrust && !brake;

            if (ship.PhaseShiftActive)
            {
                ship.PhaseShiftElapsed += dt;
                if (ship.PhaseShiftElapsed >= (ship.PhaseShiftDuration > 0f ? ship.PhaseShiftDuration : 0.1f))
                {
                    ship.PhaseShiftActive = false;
                }
            }

            if (!boostHeld)
            {
                ship.BoostLockout = false;
                if ((ship.Boosting || ship.BoostRemaining > 0f) && ship.BoostMinRemaining <= 1e-9f)
                {
                    ship.StopBoost(false, events);
                }
            }

            if (brake)
            {
                if (ship.FlywheelDuration > 0f)
                    ship.FlywheelTimer = ship.FlywheelDuration;

                if (ship.Boosting || ship.BoostRemaining > 0f)
                    ship.StopBoost(boostHeld, events);
            }

            // Boost / Phase Shift activation
            if (!ship.DisableBoost && boostHeld && !brake && !ship.Boosting && !ship.BoostLockout &&
                ship.BoostCooldownTimer <= 0f && boostDuration > 0f)
            {
                Vec2 forward = Vec2.FromAngle(ship.Angle);
                if (ship.PhaseShiftDistance > 0f)
                {
                    float shiftCost = boostCostRate * boostDuration;
                    if (ship.CanSpendBattery(shiftCost))
                    {
                        ship.SpendBattery(shiftCost);
                        Vec2 origin = ship.Position;
                        Vec2 target = arena.Wrap(origin + forward * ship.PhaseShiftDistance);
                        ship.Position = target;
                        ship.PrevPosition = target;
                        ship.PhaseShiftActive = true;
                        ship.PhaseShiftElapsed = 0f;
                        ship.PhaseShiftDuration = boostDuration;
                        ship.PhaseShiftOrigin = origin;
                        ship.PhaseShiftTarget = target;

                        ship.Boosting = true;
                        ship.BoostRemaining = boostDuration;
                        ship.BoostMinRemaining = boostDuration;
                        ship.BoostDir = forward;
                        ship.BoostOrigin = origin;
                        ship.BoostFailTimer = 0f;
                        ActivateBoostShieldRegen(ship);
                        if (ship.PhaseAmpDuration > 0f)
                            ship.PhaseAmpTimer = ship.PhaseAmpDuration;

                        events?.Emit(SimEventType.PhaseShift, target, ship.PhaseShiftDistance);
                    }
                    else
                    {
                        TriggerBoostFail(ship, events);
                    }
                }
                else
                {
                    float netDrainRate = (boostCostRate + (canThrust ? thrustDrain : 0f)) - ship.BatteryRecharge;
                    float requiredBattery = netDrainRate > 0f ? netDrainRate * boostDuration : 0f;
                    if (netDrainRate <= 0f || ship.CanOverdrive || (ship.Battery + 1e-6f >= requiredBattery && ship.Battery > 1e-6f))
                    {
                        ship.Boosting = true;
                        ship.BoostRemaining = boostDuration;
                        ship.BoostMinRemaining = minDuration;
                        ship.BoostDir = forward;
                        ship.BoostOrigin = ship.Position;
                        ship.BoostFailTimer = 0f;
                        ActivateBoostShieldRegen(ship);
                        events?.Emit(SimEventType.BoostStart, ship.Position);
                    }
                    else
                    {
                        TriggerBoostFail(ship, events);
                    }
                }
            }

            float boostDt = 0f;
            bool isPhaseBoosting = ship.PhaseShiftActive;
            float batteryPool = ship.Battery;
            float baseRechargeRate = ship.BatteryRecharge;
            if (ship.MaxShield > 0f && ship.Shield >= ship.MaxShield - 1e-6f && ship.FullShieldBatteryRechargeMult > 1f)
            {
                baseRechargeRate *= ship.FullShieldBatteryRechargeMult;
            }
            float rechargePauseTimer = ship.BatteryRechargeTimer;
            float rechargeRate = rechargePauseTimer > 1e-9f ? 0f : baseRechargeRate;
            bool spentActiveBattery = false;
            float usableMax = ship.UsableMaxBattery;

            if (ship.Boosting && ship.BoostRemaining > 0f)
            {
                if (isPhaseBoosting)
                {
                    boostDt = MathF.Min(dt, ship.BoostRemaining);
                    ship.BoostRemaining = MathF.Max(0f, ship.BoostRemaining - boostDt);
                    ship.BoostMinRemaining = MathF.Max(0f, ship.BoostMinRemaining - boostDt);
                    if (ship.BoostRemaining <= 1e-9f)
                        ship.StopBoost(boostHeld, events);
                }
                else
                {
                    float activeLimit = ship.BoostRemaining;
                    if (!boostHeld)
                        activeLimit = MathF.Min(activeLimit, ship.BoostMinRemaining);

                    float maxBoostDt = MathF.Min(dt, MathF.Max(0f, activeLimit));
                    float boostPropulsionDrain = boostCostRate + (canThrust ? thrustDrain : 0f);
                    if (boostPropulsionDrain > 0f && maxBoostDt > 0f)
                    {
                        spentActiveBattery = true;
                        if (ship.BatteryRechargeDelay > 0f)
                            rechargeRate = 0f;
                    }

                    float netBoostDrain = boostPropulsionDrain - rechargeRate;
                    if (netBoostDrain > 0f)
                    {
                        if (ship.CanOverdrive)
                        {
                            boostDt = maxBoostDt;
                            batteryPool -= netBoostDrain * boostDt;
                            ship.BoostRemaining = MathF.Max(0f, ship.BoostRemaining - boostDt);
                            ship.BoostMinRemaining = MathF.Max(0f, ship.BoostMinRemaining - boostDt);
                            if (ship.BoostRemaining <= 1e-9f || (!boostHeld && ship.BoostMinRemaining <= 1e-9f))
                                ship.StopBoost(boostHeld, events);
                        }
                        else
                        {
                            float affordableTime = MathF.Max(0f, batteryPool) / netBoostDrain;
                            if (affordableTime <= maxBoostDt)
                            {
                                boostDt = MathF.Max(0f, affordableTime);
                                batteryPool = MathF.Min(0f, batteryPool);
                                ship.StopBoost(boostHeld, events);
                            }
                            else
                            {
                                boostDt = maxBoostDt;
                                batteryPool -= netBoostDrain * boostDt;
                                ship.BoostRemaining = MathF.Max(0f, ship.BoostRemaining - boostDt);
                                ship.BoostMinRemaining = MathF.Max(0f, ship.BoostMinRemaining - boostDt);
                                if (ship.BoostRemaining <= 1e-9f || (!boostHeld && ship.BoostMinRemaining <= 1e-9f))
                                    ship.StopBoost(boostHeld, events);
                            }
                        }
                    }
                    else
                    {
                        boostDt = maxBoostDt;
                        batteryPool = MathF.Min(usableMax, batteryPool + (-netBoostDrain) * boostDt);
                        ship.BoostRemaining = MathF.Max(0f, ship.BoostRemaining - boostDt);
                        ship.BoostMinRemaining = MathF.Max(0f, ship.BoostMinRemaining - boostDt);
                        if (ship.BoostRemaining <= 1e-9f || (!boostHeld && ship.BoostMinRemaining <= 1e-9f))
                            ship.StopBoost(boostHeld, events);
                    }
                }
            }

            if (cooldownBeforeBoost <= 0f && ship.BoostCooldownTimer > 0f)
            {
                float postBoostCooldownDt = MathF.Max(0f, dt - cooldownConsumedDt - boostDt);
                if (postBoostCooldownDt > 0f)
                {
                    ship.BoostCooldownTimer = MathF.Max(0f, ship.BoostCooldownTimer - postBoostCooldownDt);
                    if (ship.BoostCooldownTimer <= 1e-9f)
                        ship.BoostCooldownTimer = 0f;
                }
            }

            if (ship.Boosting && ship.BoostRemaining > 0f)
            {
                ship.BoostDir = Vec2.FromAngle(ship.Angle);
                ship.BoostLevel = 1f;
            }
            else
            {
                ship.BoostLevel = 0f;
            }

            float regenDt = 0f;
            if (ship.MaxShield > 0f && ship.Shield < ship.MaxShield && ship.ShieldRegen > 0f)
            {
                float timer = ship.ShieldRegenTimer;
                if (timer > 0f)
                {
                    regenDt = MathF.Max(0f, dt - timer);
                    timer = MathF.Max(0f, timer - dt);
                    if (timer <= 1e-9f) timer = 0f;
                    ship.ShieldRegenTimer = timer;
                }
                else
                {
                    regenDt = dt;
                }
            }
            else if (ship.ShieldRegenTimer > 0f)
            {
                float timer = MathF.Max(0f, ship.ShieldRegenTimer - dt);
                ship.ShieldRegenTimer = timer <= 1e-9f ? 0f : timer;
            }

            float postBoostDt = isPhaseBoosting ? dt : MathF.Max(0f, dt - boostDt);
            float thrustDt = (canThrust && !isPhaseBoosting) ? boostDt : 0f;
            if (postBoostDt > 0f)
            {
                float activeRechargeDt = postBoostDt;
                if (rechargePauseTimer > 0f)
                {
                    float paused = MathF.Min(postBoostDt, rechargePauseTimer);
                    rechargePauseTimer = MathF.Max(0f, rechargePauseTimer - paused);
                    activeRechargeDt = MathF.Max(0f, postBoostDt - paused);
                }

                if (canThrust && thrustDrain > 0f)
                {
                    float thrustCost = thrustDrain * postBoostDt;
                    float preRecharge = ship.BatteryRechargeDelay > 0f ? 0f : (activeRechargeDt * baseRechargeRate);
                    if ((batteryPool + preRecharge) >= thrustCost || ship.CanOverdrive)
                    {
                        batteryPool = batteryPool + preRecharge - thrustCost;
                        thrustDt += postBoostDt;
                        spentActiveBattery = true;
                    }
                    else
                    {
                        batteryPool += activeRechargeDt * baseRechargeRate;
                        canThrust = false;
                    }
                }
                else
                {
                    batteryPool += activeRechargeDt * baseRechargeRate;
                    if (canThrust)
                        thrustDt += postBoostDt;
                }
            }

            if (ship.PassiveBatteryDrain > 0f)
            {
                batteryPool -= ship.PassiveBatteryDrain * dt;
            }

            if (regenDt > 0f)
            {
                float gain = MathF.Min(ship.MaxShield - ship.Shield, ship.ShieldRegen * regenDt);
                if (gain > 0f)
                {
                    if (ship.ShieldRegenBatteryCost > 0f)
                    {
                        float activeTime = gain / ship.ShieldRegen;
                        float shieldCost = ship.ShieldRegenBatteryCost * activeTime;
                        if (batteryPool >= shieldCost)
                        {
                            batteryPool -= shieldCost;
                            ship.Shield = MathF.Min(ship.MaxShield, ship.Shield + gain);
                            spentActiveBattery = true;
                        }
                        else if (batteryPool > 0f)
                        {
                            float ratio = batteryPool / shieldCost;
                            batteryPool = 0f;
                            ship.Shield = MathF.Min(ship.MaxShield, ship.Shield + gain * ratio);
                            spentActiveBattery = true;
                        }
                    }
                    else
                    {
                        ship.Shield = MathF.Min(ship.MaxShield, ship.Shield + gain);
                    }
                }
            }

            if (batteryPool < 0f)
            {
                if (ship.CanOverdrive)
                {
                    ship.OverdriveActive = true;
                    ship.OverdriveTimer += dt;
                    if (ship.OverdriveTimer >= ship.OverdriveMaxDuration)
                    {
                        ship.OverdriveActive = false;
                        ship.OverdriveExhausted = true;
                        if (ship.Boosting)
                            ship.StopBoost(boostHeld, events);
                    }
                }
                else if (!ship.OverdriveExhausted)
                {
                    batteryPool = 0f;
                }
            }
            else
            {
                ship.OverdriveActive = false;
                ship.OverdriveTimer = 0f;
                ship.OverdriveExhausted = false;
            }

            ship.BatteryRechargeTimer = (spentActiveBattery && ship.BatteryRechargeDelay > 0f)
                ? MathF.Max(rechargePauseTimer, ship.BatteryRechargeDelay)
                : rechargePauseTimer;

            float minBattery = (ship.CanOverdrive || ship.OverdriveActive || ship.OverdriveExhausted)
                ? float.NegativeInfinity
                : 0f;
            ship.Battery = MathF.Min(usableMax, MathF.Max(minBattery, batteryPool));

            float flightBoostDt = isPhaseBoosting ? 0f : boostDt;
            float preSpeed = ship.Speed;
            Vec2 oldVel = UpdateFlightVelocity(ship, dt, canThrust, brake, flightBoostDt, thrustDt);
            float postSpeed = ship.Speed;
            if (postSpeed < preSpeed && ship.DecelEnergyGain > 0f)
            {
                ship.RechargeBattery((preSpeed - postSpeed) * ship.DecelEnergyGain);
            }

            UpdateRecoveryStacks(ship, dt);
            UpdateTimedRegenBuffs(ship, dt);

            if (ship.InvulnTimer > 0f)
            {
                ship.InvulnTimer = MathF.Max(0f, ship.InvulnTimer - dt);
                if (ship.InvulnTimer <= 1e-9f)
                {
                    ship.InvulnTimer = 0f;
                    ship.InvulnDuration = 0f;
                }
            }

            Vec2 kOld = ship.KnockbackVelocity;
            if (kOld.X != 0f || kOld.Y != 0f)
            {
                float kDecay = MathF.Exp(-ShipConstants.KnockbackDecay * dt);
                Vec2 kNew = kOld * kDecay;
                if (kNew.LengthSquared < 4f)
                    kNew = Vec2.Zero;
                ship.KnockbackVelocity = kNew;
            }
            Vec2 kNewVel = ship.KnockbackVelocity;

            float margin = ship.HitRadius + 1f;
            float wrapSpeed = disableWrapDetection ? ShipConstants.WrapBonusSpeed : ship.WrapBonusSpeed;

            float newX = CrossEdge(
                ship.Position.X,
                oldVel.X + kOld.X,
                ship.Velocity.X + kNewVel.X,
                ship.WrapVelocity.X,
                arena.Width,
                margin,
                dt,
                wrapSpeed,
                out float newWrapVx,
                out bool wrappedX);
            if (ship.Velocity.X * newWrapVx < 0f)
                ship.Velocity = new Vec2(0f, ship.Velocity.Y);

            float newY = CrossEdge(
                ship.Position.Y,
                oldVel.Y + kOld.Y,
                ship.Velocity.Y + kNewVel.Y,
                ship.WrapVelocity.Y,
                arena.Height,
                margin,
                dt,
                wrapSpeed,
                out float newWrapVy,
                out bool wrappedY);
            if (ship.Velocity.Y * newWrapVy < 0f)
                ship.Velocity = new Vec2(ship.Velocity.X, 0f);

            ship.Position = new Vec2(newX, newY);
            ship.WrapVelocity = new Vec2(newWrapVx, newWrapVy);

            if (!disableWrapDetection && (wrappedX || wrappedY))
            {
                ship.WrapEvents++;
                if (ship.WrapInvulnDuration > 0f)
                    ship.GrantInvulnerability(ship.WrapInvulnDuration);
                events?.Emit(SimEventType.ShipWrap, ship.Position);
            }
        }

        private static Vec2 UpdateFlightVelocity(ShipState ship, float dt, bool thrust, bool brake, float boostDt, float thrustDt)
        {
            boostDt = MathUtil.Clamp(boostDt, 0f, dt);
            thrustDt = MathUtil.Clamp(thrustDt, 0f, dt);

            ship.Braking = brake;
            ship.Accelerating = thrust && !brake && thrustDt > 0f;
            Vec2 oldVel = ship.Velocity;

            if (ship.Braking)
            {
                float damping = MathF.Exp(-ship.Brake * dt);
                ship.Velocity *= damping;
                ApplyLowSpeedDecel(ship, dt);
                if (ship.Speed < ShipConstants.BrakeStopSpeed)
                    ship.Velocity = Vec2.Zero;
                return oldVel;
            }

            Vec2 forward = Vec2.FromAngle(ship.Angle);

            if (boostDt > 0f)
            {
                float bThrustDt = MathF.Min(boostDt, thrustDt);
                float boostAccel = ship.BoostThrust * boostDt + (bThrustDt > 0f ? ship.Thrust * bThrustDt : 0f);
                if (boostAccel > 0f)
                    ship.Velocity += forward * boostAccel;

                float boostCap = MathF.Max(ship.MaxSpeed, ship.BoostSpeed);
                float speed = ship.Speed;
                if (speed > boostCap && speed > 0f)
                    ship.Velocity *= boostCap / speed;
            }

            float postBoostDt = MathF.Max(0f, dt - boostDt);
            if (postBoostDt > 0f)
            {
                float prevSpeed = ship.Speed;
                float postThrustDt = MathF.Max(0f, thrustDt - boostDt);
                float cap = ship.MaxSpeed;
                bool wasOverspeed = prevSpeed > cap;
                float speedLimit = cap;

                if (wasOverspeed)
                {
                    speedLimit = cap + (prevSpeed - cap) * MathF.Exp(-ShipConstants.BoostOverspeedDecay * postBoostDt);
                    if (speedLimit - cap < 0.5f)
                        speedLimit = cap;
                }

                if (postThrustDt > 0f)
                {
                    ship.Velocity += forward * (ship.Thrust * postThrustDt);
                }

                float speed = ship.Speed;
                if (speed > speedLimit && speed > 0f)
                    ship.Velocity *= speedLimit / speed;

                if (!wasOverspeed && postThrustDt == 0f)
                    ApplyNaturalCoast(ship, postBoostDt);
            }

            return oldVel;
        }

        private static void ApplyLowSpeedDecel(ShipState ship, float t)
        {
            float speed = ship.Speed;
            if (speed > 0f && speed < ShipConstants.DriftThreshold && t > 0f)
            {
                float remaining = MathF.Max(0f, speed - ShipConstants.DriftDeceleration * t);
                ship.Velocity *= remaining / speed;
            }
        }

        private static void ApplyNaturalCoast(ShipState ship, float dragTime)
        {
            float speed = ship.Speed;
            if (dragTime <= 0f || speed <= 0f) return;

            float dragRate = ShipConstants.NaturalDrag > 0f ? -MathF.Log(1f - ShipConstants.NaturalDrag) : 0f;
            float remaining = speed;
            float t = dragTime;

            if (dragRate > 0f)
            {
                if (remaining >= ShipConstants.DriftThreshold && ShipConstants.DriftThreshold > 0f && ShipConstants.DriftDeceleration > 0f)
                {
                    float toThreshold = MathF.Log(remaining / ShipConstants.DriftThreshold) / dragRate;
                    if (t <= toThreshold)
                    {
                        remaining *= MathF.Exp(-dragRate * t);
                        t = 0f;
                    }
                    else
                    {
                        remaining = ShipConstants.DriftThreshold;
                        t -= toThreshold;
                    }
                }

                if (t > 0f)
                {
                    if (ShipConstants.DriftDeceleration > 0f && remaining <= ShipConstants.DriftThreshold)
                    {
                        float offset = ShipConstants.DriftDeceleration / dragRate;
                        remaining = MathF.Max(0f, (remaining + offset) * MathF.Exp(-dragRate * t) - offset);
                    }
                    else
                    {
                        remaining *= MathF.Exp(-dragRate * t);
                    }
                }
            }
            else if (remaining < ShipConstants.DriftThreshold)
            {
                remaining = MathF.Max(0f, remaining - ShipConstants.DriftDeceleration * t);
            }

            ship.Velocity *= remaining / speed;
        }

        private static float CrossEdge(
            float position,
            float oldVelocity,
            float velocity,
            float bonus,
            float extent,
            float margin,
            float dt,
            float wrapBonusSpeed,
            out float nextBonus,
            out bool started)
        {
            started = false;
            nextBonus = bonus;

            if (nextBonus == 0f)
            {
                float travel = (oldVelocity + velocity) * 0.5f * dt;
                float nextPosition = position + travel;
                if (nextPosition < margin || nextPosition > extent - margin)
                {
                    float direction = travel > 0f ? 1f : -1f;
                    if (travel == 0f && nextPosition > extent - margin) direction = 1f;
                    nextBonus = direction * wrapBonusSpeed;
                    started = true;
                }
            }

            if (oldVelocity * nextBonus < 0f) oldVelocity = 0f;
            if (velocity * nextBonus < 0f) velocity = 0f;

            float wrappedPos = MathUtil.WrapCoord(position + ((oldVelocity + velocity) * 0.5f + nextBonus) * dt, extent);
            if (wrappedPos >= margin && wrappedPos <= extent - margin)
                nextBonus = 0f;

            return wrappedPos;
        }

        private static void TriggerBoostFail(ShipState ship, SimEventBuffer events)
        {
            ship.BoostLockout = true;
            ship.BoostFailTimer = ShipConstants.BoostFailDuration;
            ship.BoostFailSeed++;
            ship.BoostFailOrigin = ship.Position;
            ship.BoostFailAngle = ship.Angle;
            events?.Emit(SimEventType.BoostFail, ship.Position);
        }

        public static bool UpdateBoostFlame(
            ShipState ship,
            float dt,
            ref float tickTimer,
            ITargetQuery targets,
            ArenaBounds arena,
            HashSet<int> hitSet = null,
            List<TargetHitInfo> hitResults = null,
            Dictionary<int, float> perTargetTimers = null)
        {
            if (tickTimer > 0f)
                tickTimer = MathF.Max(0f, tickTimer - dt);

            if (perTargetTimers != null && perTargetTimers.Count > 0)
            {
                var keys = new List<int>(perTargetTimers.Keys);
                for (int i = 0; i < keys.Count; i++)
                {
                    int k = keys[i];
                    float nv = perTargetTimers[k] - dt;
                    if (nv <= 0f) perTargetTimers.Remove(k);
                    else perTargetTimers[k] = nv;
                }
            }

            var bf = ship?.BoostFlame;
            if (ship == null || bf == null || bf.Damage <= 0f || ship.IsDestroyed || (!ship.Boosting && ship.BoostLevel <= 0.01f))
                return false;

            if (perTargetTimers == null && tickTimer > 0f)
                return false;

            float interval = MathF.Max(0.02f, bf.TickInterval);
            if (perTargetTimers == null) tickTimer = interval;
            if (targets == null) return true;

            Vec2 backDir = -Vec2.FromAngle(ship.Angle);
            Vec2 start = ship.Position + backDir * 18f;
            Vec2 end = start + backDir * MathF.Max(24f, bf.Length);

            var set = hitSet ?? new HashSet<int>();
            var results = hitResults ?? new List<TargetHitInfo>(16);
            set.Clear();
            results.Clear();
            targets.FindCapsuleHitsAll(start, end, bf.Width * 0.5f, set, results);
            bool hitAny = false;
            for (int i = 0; i < results.Count; i++)
            {
                int tid = results[i].TargetId;
                if (perTargetTimers != null)
                {
                    if (perTargetTimers.ContainsKey(tid)) continue;
                    perTargetTimers[tid] = interval;
                }
                targets.DamageTarget(tid, bf.Damage, results[i].HitPosition);
                hitAny = true;
            }
            return hitAny || results.Count > 0;
        }

        private static void TriggerDamageRecovery(ShipState ship, float effectiveDamage)
        {
            if (ship.DamageRecoveryEffects.Count > 0)
            {
                for (int i = 0; i < ship.DamageRecoveryEffects.Count; i++)
                {
                    var eff = ship.DamageRecoveryEffects[i];
                    if (eff == null || eff.Ratio <= 0f || eff.Duration <= 0f) continue;
                    if (ship.RecoveryStackCount >= ShipState.MaxRecoveryStacks) break;

                    ship.RecoveryStacks[ship.RecoveryStackCount++] = new DamageRecoveryStack
                    {
                        Rate = (effectiveDamage * eff.Ratio) / eff.Duration,
                        Remaining = eff.Duration,
                        Layer = eff.Layer
                    };
                }
                return;
            }

            if (ship.DamageRecoveryRatio <= 0f || ship.DamageRecoveryDuration <= 0f) return;
            if (ship.RecoveryStackCount >= ShipState.MaxRecoveryStacks) return;

            ship.RecoveryStacks[ship.RecoveryStackCount++] = new DamageRecoveryStack
            {
                Rate = (effectiveDamage * ship.DamageRecoveryRatio) / ship.DamageRecoveryDuration,
                Remaining = ship.DamageRecoveryDuration,
                Layer = ship.DamageRecoveryLayer
            };
        }

        private static void ActivateBoostShieldRegen(ShipState ship)
        {
            if (ship.BoostShieldRegenEffects.Count > 0)
            {
                float totalRate = 0f;
                float maxDur = 0f;
                bool uninterruptible = false;
                for (int i = 0; i < ship.BoostShieldRegenEffects.Count; i++)
                {
                    var eff = ship.BoostShieldRegenEffects[i];
                    if (eff != null && eff.Rate > 0f && eff.Duration > 0f)
                    {
                        totalRate += eff.Rate;
                        if (eff.Duration > maxDur) maxDur = eff.Duration;
                        uninterruptible |= eff.Uninterruptible;
                    }
                }
                if (totalRate > 0f && maxDur > 0f)
                {
                    ship.BoostShieldRegenBuff = new TimedRegenBuff
                    {
                        Rate = totalRate,
                        Remaining = maxDur,
                        Uninterruptible = uninterruptible
                    };
                }
                return;
            }

            if (ship.BoostShieldRegenRate > 0f && ship.BoostShieldRegenDuration > 0f)
            {
                ship.BoostShieldRegenBuff = new TimedRegenBuff
                {
                    Rate = ship.BoostShieldRegenRate,
                    Remaining = ship.BoostShieldRegenDuration,
                    Uninterruptible = true
                };
            }
        }

        private static void UpdateRecoveryStacks(ShipState ship, float dt)
        {
            float remDt = dt;
            while (remDt > 1e-9f && ship.RecoveryStackCount > 0)
            {
                int bestIdx = -1;
                float bestRate = -1f;
                for (int i = 0; i < ship.RecoveryStackCount; i++)
                {
                    ref readonly var st = ref ship.RecoveryStacks[i];
                    if (st.Remaining > 1e-9f && st.Rate > bestRate)
                    {
                        bestIdx = i;
                        bestRate = st.Rate;
                    }
                }
                if (bestIdx < 0) break;

                float step = MathF.Min(remDt, ship.RecoveryStacks[bestIdx].Remaining);
                float heal = bestRate * step;
                if (ship.RecoveryStacks[bestIdx].Layer == DamageLayer.Shield)
                {
                    if (ship.MaxShield > 0f && ship.Shield < ship.MaxShield)
                        ship.Shield = MathF.Min(ship.MaxShield, ship.Shield + heal);
                }
                else
                {
                    if (ship.MaxArmor > 0f && ship.Armor < ship.MaxArmor)
                        ship.Armor = MathF.Min(ship.MaxArmor, ship.Armor + heal);
                }

                for (int i = ship.RecoveryStackCount - 1; i >= 0; i--)
                {
                    ship.RecoveryStacks[i].Remaining -= step;
                    if (ship.RecoveryStacks[i].Remaining <= 1e-9f)
                    {
                        ship.RecoveryStacks[i] = ship.RecoveryStacks[ship.RecoveryStackCount - 1];
                        ship.RecoveryStackCount--;
                    }
                }
                remDt -= step;
            }
        }

        private static void UpdateTimedRegenBuffs(ShipState ship, float dt)
        {
            if (ship.HullHitArmorRegen.Remaining > 0f)
            {
                float step = MathF.Min(dt, ship.HullHitArmorRegen.Remaining);
                if (ship.MaxArmor > 0f && ship.Armor < ship.MaxArmor)
                    ship.Armor = MathF.Min(ship.MaxArmor, ship.Armor + ship.HullHitArmorRegen.Rate * step);
                ship.HullHitArmorRegen.Remaining -= step;
                if (ship.HullHitArmorRegen.Remaining <= 1e-9f)
                    ship.HullHitArmorRegen = default;
            }

            if (ship.BoostShieldRegenBuff.Remaining > 0f)
            {
                float step = MathF.Min(dt, ship.BoostShieldRegenBuff.Remaining);
                if (ship.MaxShield > 0f && ship.Shield < ship.MaxShield)
                    ship.Shield = MathF.Min(ship.MaxShield, ship.Shield + ship.BoostShieldRegenBuff.Rate * step);
                ship.BoostShieldRegenBuff.Remaining -= step;
                if (ship.BoostShieldRegenBuff.Remaining <= 1e-9f)
                    ship.BoostShieldRegenBuff = default;
            }
        }
    }
}
