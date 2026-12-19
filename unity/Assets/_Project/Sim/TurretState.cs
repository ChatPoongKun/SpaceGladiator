using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Full multi-weapon turret system matching src/combat/turret.lua:
    /// supports independent primary/secondary weapon cadences, sub-step splitting,
    /// burst salvos, ammo stockpiles, charge weapons, spin-up cannons, channelled & instant beams,
    /// chain lightning, rockets, mines, slow fields, kinetic barrier, and companion deployment.
    /// </summary>
    public sealed class TurretState
    {
        public const float DefaultTurnSpeed = MathUtil.Tau;
        public const float MuzzleLength = 22f;
        public const float InaccuracyRefDeg = 90f;
        public const float LowBatteryFlashDuration = 0.42f;
        public const float BeamLifetime = 0.10f;
        public const float ExplosionLifetime = 0.45f;
        public const float RocketMaxBend = 38f;
        public const float CooldownIndicatorThreshold = 1.0f;

        private sealed class AmmoRuntime
        {
            public int Count;
            public int Max;
            public float RechargeInterval;
            public float RechargeTimer;
        }

        private sealed class ChargeRuntime
        {
            public float ChargeTime;
            public bool Held;
        }

        private sealed class SpinUpRuntime
        {
            public float Heat;
        }

        public float Angle;
        public float TurnSpeed = DefaultTurnSpeed;
        public float Cooldown;
        public float LowBatteryFlashTimer;
        public int ShotsFired;
        public int ShotsHit;
        public int NextProjectileId;

        public void RegisterHit() => ShotsHit++;

        public bool CooldownIndicatorActive;
        public float CooldownIndicatorDuration;
        public float CooldownIndicatorRemaining;
        public float ActiveChargeRatio;
        public int ActiveAmmoCount;
        public int ActiveAmmoMax;

        private int _launchSide = 1;
        private int _nextChannelId = 1;
        private bool _wasLowBatteryBlocked;
        private bool _wasPrimaryFiring;
        private bool _wasSecondaryFiring;
        private readonly WeaponConfig[] _singleWeaponScratch = new WeaponConfig[1];
        private readonly Dictionary<string, float> _weaponCooldowns = new Dictionary<string, float>(StringComparer.Ordinal);
        private readonly List<string> _cooldownKeysScratch = new List<string>(16);
        private readonly Dictionary<string, AmmoRuntime> _ammoStates = new Dictionary<string, AmmoRuntime>(StringComparer.Ordinal);
        private readonly Dictionary<string, ChargeRuntime> _chargeStates = new Dictionary<string, ChargeRuntime>(StringComparer.Ordinal);
        private readonly Dictionary<string, SpinUpRuntime> _spinUpStates = new Dictionary<string, SpinUpRuntime>(StringComparer.Ordinal);

        private readonly List<BurstQueueItem> _burstQueue = new List<BurstQueueItem>(32);
        private readonly List<ActiveBeamChannel> _activeBeams = new List<ActiveBeamChannel>(8);
        private readonly List<BeamSegmentEffect> _beams = new List<BeamSegmentEffect>(32);
        private readonly List<ChainArcEffect> _chainArcs = new List<ChainArcEffect>(32);
        private readonly List<SlowFieldEffect> _slowFields = new List<SlowFieldEffect>(16);
        private readonly List<ExplosionEffect> _explosions = new List<ExplosionEffect>(64);
        private readonly List<ShotHitInfo> _shotHitsScratch = new List<ShotHitInfo>(16);
        private readonly HashSet<int> _chainVisited = new HashSet<int>();

        public IReadOnlyList<BeamSegmentEffect> BeamSegments => _beams;
        public IReadOnlyList<ChainArcEffect> ChainArcs => _chainArcs;
        public IReadOnlyList<SlowFieldEffect> SlowFields => _slowFields;
        public IReadOnlyList<ExplosionEffect> Explosions => _explosions;
        public IReadOnlyList<ActiveBeamChannel> ActiveBeams => _activeBeams;

        public void SetReplayVisualEffects(
            IReadOnlyList<BeamSegmentEffect> beams,
            IReadOnlyList<ChainArcEffect> arcs,
            IReadOnlyList<ExplosionEffect> explosions,
            IReadOnlyList<SlowFieldEffect> slowFields)
        {
            _beams.Clear();
            if (beams != null)
                for (int i = 0; i < beams.Count; i++) _beams.Add(beams[i]);

            _chainArcs.Clear();
            if (arcs != null)
                for (int i = 0; i < arcs.Count; i++) _chainArcs.Add(arcs[i]);

            _explosions.Clear();
            if (explosions != null)
                for (int i = 0; i < explosions.Count; i++) _explosions.Add(explosions[i]);

            _slowFields.Clear();
            if (slowFields != null)
                for (int i = 0; i < slowFields.Count; i++) _slowFields.Add(slowFields[i]);
        }

        public TurretState(float initialAngle = MathUtil.Pi * 0.5f)
        {
            Angle = MathUtil.PositiveMod(initialAngle, MathUtil.Tau);
        }

        public void Reset(float initialAngle = MathUtil.Pi * 0.5f)
        {
            Angle = MathUtil.PositiveMod(initialAngle, MathUtil.Tau);
            Cooldown = 0f;
            LowBatteryFlashTimer = 0f;
            ShotsFired = 0;
            ShotsHit = 0;
            NextProjectileId = 0;
            _launchSide = 1;
            _nextChannelId = 1;
            _wasLowBatteryBlocked = false;
            _wasPrimaryFiring = false;
            _wasSecondaryFiring = false;
            CooldownIndicatorActive = false;
            CooldownIndicatorDuration = 0f;
            CooldownIndicatorRemaining = 0f;
            ActiveChargeRatio = 0f;
            ActiveAmmoCount = 0;
            ActiveAmmoMax = 0;
            _weaponCooldowns.Clear();
            _ammoStates.Clear();
            _chargeStates.Clear();
            _spinUpStates.Clear();
            _burstQueue.Clear();
            _activeBeams.Clear();
            _beams.Clear();
            _chainArcs.Clear();
            _slowFields.Clear();
            _explosions.Clear();
        }

        /// <summary>Phase 1 single-weapon overload kept for compatibility.</summary>
        public void Update(
            float dt,
            ShipState ship,
            Vec2 aimWorldPos,
            bool firePrimary,
            in WeaponConfig weapon,
            ProjectilePool pool,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            _singleWeaponScratch[0] = weapon;
            Update(dt, ship, aimWorldPos, firePrimary, false, _singleWeaponScratch, null, pool, null, null, arena, rng, events);
        }

        public void Update(
            float dt,
            ShipState ship,
            Vec2 aimWorldPos,
            bool firePrimary,
            bool fireSecondary,
            IReadOnlyList<WeaponConfig> primaryWeapons,
            IReadOnlyList<WeaponConfig> secondaryWeapons,
            ProjectilePool pool,
            CompanionSystem companions,
            ITargetQuery targets,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events,
            float turretTurnSpeedMult = 1f)
        {
            if (dt <= 0f) return;

            LowBatteryFlashTimer = MathF.Max(0f, LowBatteryFlashTimer - dt);

            Vec2 aimDelta = aimWorldPos - ship.Position;
            if (aimDelta.X != 0f || aimDelta.Y != 0f)
            {
                float targetAngle = MathUtil.PositiveMod(aimDelta.ToAngle(), MathUtil.Tau);
                float delta = MathUtil.ShortestAngleDiff(Angle, targetAngle);
                float limit = TurnSpeed * MathF.Max(0.1f, turretTurnSpeedMult) * dt;
                Angle = MathUtil.PositiveMod(Angle + MathUtil.Clamp(delta, -limit, limit), MathUtil.Tau);
            }

            bool shipDestroyed = ship.IsDestroyed;
            if (shipDestroyed)
            {
                if (_activeBeams.Count > 0)
                {
                    for (int i = 0; i < _activeBeams.Count; i++)
                        RemoveChannelBeams(_activeBeams[i].Id);
                    _activeBeams.Clear();
                }
                _chargeStates.Clear();
                _spinUpStates.Clear();
                _burstQueue.Clear();
                ship.DirectionalBarrierActive = false;
                CooldownIndicatorActive = false;
                CooldownIndicatorDuration = 0f;
                CooldownIndicatorRemaining = 0f;
                ActiveChargeRatio = 0f;
                LowBatteryFlashTimer = 0f;
                _wasLowBatteryBlocked = false;
                _wasPrimaryFiring = false;
                _wasSecondaryFiring = false;
                firePrimary = false;
                fireSecondary = false;
            }

            const float eps = 1e-6f;
            float remaining = dt;
            bool barrierActiveThisFrame = false;
            float barrierAngle = Angle;
            float barrierHalfAngleRad = 12f * (MathUtil.Pi / 180f);
            float barrierDr = 0.50f;
            bool lowBatteryTriggered = false;
            bool anyFiredDuringUpdate = false;
            bool firePressed = (firePrimary && !_wasPrimaryFiring) || (fireSecondary && !_wasSecondaryFiring);
            int zeroStepGuard = 0;

            while (remaining > eps)
            {
                float step = remaining;

                if (!shipDestroyed)
                {
                    ConsiderWeaponListStep(ship, primaryWeapons, firePrimary, "p", ref step, eps);
                    ConsiderWeaponListStep(ship, secondaryWeapons, fireSecondary, "s", ref step, eps);

                    for (int i = 0; i < _burstQueue.Count; i++)
                    {
                        float d = _burstQueue[i].Delay;
                        if (d <= eps) { step = 0f; break; }
                        if (d < step) step = d;
                    }

                    for (int i = 0; i < _activeBeams.Count; i++)
                    {
                        var ch = _activeBeams[i];
                        float remDur = ch.Duration - ch.Elapsed;
                        if (remDur <= eps) { step = 0f; break; }
                        if (remDur < step) step = remDur;
                        if (ch.TicksFired < ch.MaxTicks)
                        {
                            if (ch.TickTimer <= eps) { step = 0f; break; }
                            if (ch.TickTimer < step) step = ch.TickTimer;
                        }
                    }
                }

                if (pool != null)
                {
                    step = pool.FindNextMineChainStep(step);
                }

                if (step <= eps)
                {
                    zeroStepGuard++;
                    if (zeroStepGuard > 32) step = remaining;
                }
                else
                {
                    zeroStepGuard = 0;
                }

                // Step visual effects & active beam channels
                StepBeamSegments(step);
                StepActiveBeams(step, ship, companions, targets, arena, rng, eps);
                StepBurstQueue(step, ship, aimWorldPos, pool, companions, targets, primaryWeapons, arena, rng, events, eps);
                StepExplosionsAndArcs(step);
                StepSlowFields(step, targets);

                if (pool != null)
                {
                    pool.StepAll(step, arena, targets, this, events);
                }

                remaining -= step;
                if (!shipDestroyed)
                {
                    TickWeaponCooldowns(step, eps);
                    RechargeAmmoList(primaryWeapons, "p", step);
                    RechargeAmmoList(secondaryWeapons, "s", step);

                    bool firedThisStep = false;
                    bool anyBlockedByBattery = false;

                    ProcessWeaponList(
                        step, ship, aimWorldPos, primaryWeapons, firePrimary, "p",
                        pool, companions, targets, primaryWeapons, arena, rng, events, eps,
                        ref firedThisStep, ref anyBlockedByBattery,
                        ref barrierActiveThisFrame, ref barrierAngle, ref barrierHalfAngleRad, ref barrierDr);

                    ProcessWeaponList(
                        step, ship, aimWorldPos, secondaryWeapons, fireSecondary, "s",
                        pool, companions, targets, primaryWeapons, arena, rng, events, eps,
                        ref firedThisStep, ref anyBlockedByBattery,
                        ref barrierActiveThisFrame, ref barrierAngle, ref barrierHalfAngleRad, ref barrierDr);

                    if (firedThisStep) anyFiredDuringUpdate = true;
                    if (anyBlockedByBattery && !firedThisStep) lowBatteryTriggered = true;
                }
            }

            ship.DirectionalBarrierActive = barrierActiveThisFrame;
            if (barrierActiveThisFrame)
            {
                ship.DirectionalBarrierAngle = barrierAngle;
                ship.DirectionalBarrierHalfAngleRad = barrierHalfAngleRad;
                ship.DirectionalBarrierDamageReduction = barrierDr;
            }

            if (!shipDestroyed && lowBatteryTriggered && !anyFiredDuringUpdate)
            {
                LowBatteryFlashTimer = LowBatteryFlashDuration;
                if (firePressed || !_wasLowBatteryBlocked)
                {
                    events?.Emit(SimEventType.WeaponLowBattery, ship.Position);
                }
                _wasLowBatteryBlocked = true;
            }
            else if (anyFiredDuringUpdate || (!firePrimary && !fireSecondary))
            {
                _wasLowBatteryBlocked = false;
            }

            _wasPrimaryFiring = firePrimary;
            _wasSecondaryFiring = fireSecondary;
            UpdateIndicatorTelemetry(primaryWeapons, secondaryWeapons, firePrimary, fireSecondary);
        }

        public void BeginStageClear()
        {
            for (int i = 0; i < _activeBeams.Count; i++)
                RemoveChannelBeams(_activeBeams[i].Id);
            _activeBeams.Clear();
            _burstQueue.Clear();
            _chargeStates.Clear();
            _spinUpStates.Clear();
            ActiveChargeRatio = 0f;
            LowBatteryFlashTimer = 0f;
            _wasLowBatteryBlocked = false;
            _wasPrimaryFiring = false;
            _wasSecondaryFiring = false;
        }

        public void UpdateEffectsOnly(float dt, ShipState ship, ProjectilePool pool, ArenaBounds arena)
        {
            if (dt <= 0f) return;
            if (ship != null) ship.DirectionalBarrierActive = false;
            StepBeamSegments(dt);
            StepExplosionsAndArcs(dt);
            StepSlowFields(dt, null);
            if (pool != null)
            {
                pool.StepAll(dt, arena, null, this, null);
            }
        }

        public void StopCompanionBeams(int decoyId)
        {
            for (int i = _activeBeams.Count - 1; i >= 0; i--)
            {
                if (_activeBeams[i].IsCompanion && _activeBeams[i].DecoyId == decoyId)
                {
                    RemoveChannelBeams(_activeBeams[i].Id);
                    _activeBeams[i] = _activeBeams[_activeBeams.Count - 1];
                    _activeBeams.RemoveAt(_activeBeams.Count - 1);
                }
            }
        }

        public void TriggerAwakeningWeapons(
            ShipState ship,
            Vec2 aimWorldPos,
            IReadOnlyList<WeaponConfig> primaryWeapons,
            IReadOnlyList<WeaponConfig> secondaryWeapons,
            ProjectilePool pool,
            CompanionSystem companions,
            ITargetQuery targets,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            if (ship == null || ship.IsDestroyed) return;

            void TriggerList(IReadOnlyList<WeaponConfig> list)
            {
                if (list == null) return;
                for (int i = 0; i < list.Count; i++)
                {
                    WeaponConfig wCfg = list[i];
                    if (wCfg != null && wCfg.AwakeningTrigger > 0 && wCfg.KineticBarrier == null)
                    {
                        for (int k = 0; k < wCfg.AwakeningTrigger; k++)
                        {
                            FireWeapon(ship, aimWorldPos, wCfg, pool, companions, targets, primaryWeapons, arena, rng, events, free: true, fromBurst: false, fixedAngle: null);
                        }
                    }
                }
            }

            TriggerList(primaryWeapons);
            TriggerList(secondaryWeapons);
        }

        public bool FireWeapon(
            ShipState ship,
            Vec2 targetWorld,
            WeaponConfig cfg,
            ProjectilePool pool,
            CompanionSystem companions,
            ITargetQuery targets,
            IReadOnlyList<WeaponConfig> primaryWeapons,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events,
            bool free = false,
            bool fromBurst = false,
            float? fixedAngle = null,
            float chargeRatio = 0f,
            bool isCompanion = false,
            int decoyId = 0,
            string weaponKey = null,
            int burstIndex = 1,
            float damageMultOverride = 1f,
            Vec2? originOverride = null)
        {
            if (cfg == null || ship == null || (!isCompanion && ship.IsDestroyed)) return false;

            if (!free && cfg.BaseBatteryCost > 0f)
            {
                if (!ship.SpendBattery(cfg.BaseBatteryCost))
                    return false;
            }

            float baseAngle = fixedAngle ?? Angle;
            int totalFollowUps = Math.Max(0, (Math.Max(1, cfg.BurstCount) - 1) + Math.Max(0, cfg.ExtraBurst));
            float burstIv = cfg.BurstInterval > 0f ? cfg.BurstInterval : 0.06f;

            if (totalFollowUps > 0 && !fromBurst)
            {
                for (int b = 1; b <= totalFollowUps; b++)
                {
                    _burstQueue.Add(new BurstQueueItem
                    {
                        Delay = b * burstIv,
                        FixedAngle = fixedAngle,
                        TargetWorld = targetWorld,
                        Config = cfg,
                        BurstIndex = b + 1,
                        IsCompanion = isCompanion,
                        DecoyId = decoyId,
                        DamageMultOverride = damageMultOverride,
                        WeaponKey = weaponKey
                    });
                }
            }

            if (!isCompanion) ShotsFired++;

            float lowBatBonus = (!isCompanion && cfg.LowBatteryPower != null)
                ? ModuleEffectsPipeline.ComputeLowBatteryPowerBonus(cfg.LowBatteryPower, ship)
                : 0f;
            float lowBatMult = 1f + lowBatBonus;
            float damage = MathF.Max(0.1f, cfg.Damage * cfg.DamageMult * lowBatMult * damageMultOverride);
            float empDuration = cfg.EmpDuration * lowBatMult;
            Vec2 shooterOrigin = originOverride ?? ship.Position;
            Vec2 shooterVel = isCompanion ? Vec2.Zero : ship.WorldVelocity;

            switch (cfg.FireMode)
            {
                case WeaponFireMode.Beam:
                    return FireBeam(shooterOrigin, baseAngle, cfg, damage, targets, arena, rng, isCompanion, decoyId);

                case WeaponFireMode.Rocket:
                    return FireRocket(shooterOrigin, targetWorld, baseAngle, cfg, damage, empDuration, lowBatMult, burstIndex, pool, arena, rng, isCompanion);

                case WeaponFireMode.Mine:
                    return FireMine(shooterOrigin, shooterVel, baseAngle, cfg, damage, empDuration, pool, arena, rng, isCompanion);

                case WeaponFireMode.DroneBay:
                    return companions != null && companions.SpawnDrone(ship, cfg, weaponKey ?? cfg.DefId, arena) != null;

                case WeaponFireMode.Decoy:
                    return companions != null && companions.SpawnDecoy(ship, cfg, weaponKey ?? cfg.DefId, primaryWeapons, arena, rng) != null;

                default:
                    return FireProjectile(ship, shooterOrigin, shooterVel, targetWorld, baseAngle, cfg, damage, empDuration, chargeRatio, pool, targets, arena, rng, events, isCompanion);
            }
        }

        public void AddExplosion(Vec2 position, float radius, string style = "scatter_ring")
        {
            float life = style switch
            {
                "beam_impact" => 0.22f,
                "salvo_spark" => 0.30f,
                "emp_burst" => 0.50f,
                "stasis_burst" => 0.55f,
                "mine_blast" => 0.48f,
                "rail_impact" => 0.26f,
                "intercept" => 0.20f,
                _ => ExplosionLifetime
            };
            _explosions.Add(new ExplosionEffect
            {
                Position = position,
                Radius = radius,
                Age = 0f,
                Lifetime = life,
                Style = style ?? "scatter_ring"
            });
        }

        public void AddSlowField(Vec2 position, float radius, float duration, float speedMult)
        {
            _slowFields.Add(new SlowFieldEffect
            {
                Position = position,
                Radius = radius,
                Duration = duration,
                SpeedMult = speedMult,
                Age = 0f
            });
        }

        public int TriggerChainLightning(ITargetQuery targets, Vec2 startPos, int firstTargetId, ChainSpec chain, float baseDamage)
        {
            if (targets == null || chain == null) return 0;
            int maxBounces = Math.Max(1, chain.Count);
            float radius = MathF.Max(20f, chain.Radius);
            float dmg = MathF.Max(0.1f, baseDamage * chain.DamageMult);

            _chainVisited.Clear();
            if (firstTargetId > 0) _chainVisited.Add(firstTargetId);

            Vec2 cur = startPos;
            int chained = 0;
            for (int b = 0; b < maxBounces; b++)
            {
                if (!targets.TryFindNearestTargetExcluding(cur, radius, _chainVisited, out int foundId, out Vec2 foundPos))
                    break;

                if (foundId <= 0) break;
                _chainVisited.Add(foundId);
                targets.DamageTarget(foundId, dmg, foundPos);
                _chainArcs.Add(new ChainArcEffect { Start = cur, End = foundPos, Age = 0f, Lifetime = 0.22f });
                cur = foundPos;
                chained++;
            }

            return chained;
        }

        private bool FireProjectile(
            ShipState ship,
            Vec2 shooterOrigin,
            Vec2 shipVel,
            Vec2 targetWorld,
            float baseAngle,
            WeaponConfig cfg,
            float damage,
            float empDuration,
            float chargeRatio,
            ProjectilePool pool,
            ITargetQuery targets,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events,
            bool isCompanion)
        {
            if (pool == null) return false;

            float clampedCharge = MathUtil.Clamp(chargeRatio, 0f, 1f);
            float projSpeed = MathF.Max(50f, cfg.ProjectileSpeed);
            float projRange = MathF.Max(50f, cfg.ProjectileRange);

            if (!isCompanion && ship.VelocityAmmoPctPerKm > 0f)
            {
                float speedKm = Units.PxPerSecToKmPerSec(ship.Speed);
                if (speedKm > 0f)
                    damage = MathF.Max(0.1f, damage * (1f + speedKm * ship.VelocityAmmoPctPerKm));
            }

            if (cfg.Charge != null)
            {
                damage = MathF.Max(0.1f, damage * (1f + clampedCharge * (cfg.Charge.DamageMultMax - 1f)));
                projRange *= 1f + clampedCharge * (cfg.Charge.RangeMultMax - 1f);
                projSpeed *= 1f + clampedCharge * (cfg.Charge.SpeedMultMax - 1f);
            }

            float baseLife = projRange / MathF.Max(50f, projSpeed);
            int total = Math.Max(1, cfg.ShotCount + cfg.ExtraCount);
            float stepRad = cfg.SpreadDeg * (MathUtil.Pi / 180f) + cfg.ExtraSpreadDeg * (MathUtil.Pi / 180f) * 0.25f;
            float maxJitterRad = cfg.AngleInaccuracy > 0f ? cfg.AngleInaccuracy * InaccuracyRefDeg * (MathUtil.Pi / 180f) : 0f;

            Vec2 muzzlePos = shooterOrigin + Vec2.FromAngle(baseAngle) * MuzzleLength;
            bool useForwardLaunch = cfg.Homing && cfg.HomingMode == "forward_random";

            for (int i = 0; i < total; i++)
            {
                float spreadOff = total > 1 && stepRad > 0f ? (i - (total - 1) * 0.5f) * stepRad : 0f;
                float jitter = maxJitterRad > 0f && rng != null ? (rng.NextFloat() * 2f - 1f) * maxJitterRad : 0f;
                float shotAngle = MathUtil.PositiveMod(baseAngle + spreadOff + jitter, MathUtil.Tau);

                float spd = projSpeed;
                float life = baseLife;
                if (cfg.ProjectileSpeedJitter > 0f && rng != null)
                {
                    float factor = 1f + (rng.NextFloat() * 2f - 1f) * cfg.ProjectileSpeedJitter;
                    spd = MathF.Max(50f, projSpeed * factor);
                    life = projRange / spd;
                }

                Vec2 vel = Vec2.FromAngle(shotAngle) * spd + shipVel;
                int launchPhase = 0;
                float ejectAngle = shotAngle;
                float cruiseSpd = 0f;
                int homingTargetId = 0;

                if (useForwardLaunch)
                {
                    if (targets != null && targets.TryFindForwardConeTarget(muzzlePos, shotAngle, cfg.HomingConeRad, projRange, targetWorld, 100f, out int tid, out _))
                        homingTargetId = tid;

                    float halfCone = 120f * (MathUtil.Pi / 180f);
                    float r1 = rng != null ? rng.NextFloat() : 0.5f;
                    float r2 = rng != null ? rng.NextFloat() : 0.5f;
                    ejectAngle = MathUtil.PositiveMod(shotAngle + (r1 * 2f - 1f) * halfCone, MathUtil.Tau);
                    float ejectSpd = 170f + r2 * (250f - 170f);
                    vel = Vec2.FromAngle(ejectAngle) * ejectSpd + shipVel * 0.5f;
                    life += ProjectilePool.EjectDuration + ProjectilePool.BoostAccelTime;
                    cruiseSpd = spd;
                    launchPhase = 1;
                }

                pool.Spawn(new ProjectileState
                {
                    Id = ++NextProjectileId,
                    Position = muzzlePos,
                    StartPosition = muzzlePos,
                    PrevPosition = muzzlePos,
                    Velocity = vel,
                    Angle = ejectAngle,
                    Age = 0f,
                    Lifetime = life,
                    BaseLifetime = life,
                    Speed = vel.Length,
                    Damage = damage,
                    Radius = cfg.ProjectileRadius > 0f ? cfg.ProjectileRadius : 3.5f,
                    FireMode = WeaponFireMode.Projectile,
                    Style = cfg.ProjectileStyle,
                    ImpactStyle = cfg.ImpactStyle,
                    IsCompanion = isCompanion,
                    ChargeRatio = clampedCharge,
                    PierceCount = cfg.PierceCount,
                    Bounces = cfg.Bounces,
                    LastHitTargetId = -1,
                    EmpDuration = empDuration,
                    Homing = cfg.Homing,
                    HomingTurnRate = cfg.HomingTurnRate,
                    HomingMode = cfg.HomingMode,
                    HomingTargetId = homingTargetId,
                    HasCruiseAngle = true,
                    LaunchPhase = launchPhase,
                    FacingAngle = ejectAngle,
                    CruiseAngle = shotAngle,
                    CruiseSpeed = cruiseSpd,
                    Chain = cfg.Chain,
                    Intercept = cfg.InterceptProjectiles
                });
            }

            events?.Emit(SimEventType.ProjectileFired, muzzlePos, total);
            return true;
        }

        private bool FireRocket(
            Vec2 shooterOrigin,
            Vec2 targetWorld,
            float baseAngle,
            WeaponConfig cfg,
            float damage,
            float empDuration,
            float lowBatMult,
            int burstIndex,
            ProjectilePool pool,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            bool isCompanion)
        {
            if (pool == null) return false;

            float blastRadius = (cfg.BlastRadius > 0f ? cfg.BlastRadius : 90f) * cfg.AreaMult;
            float rocketSpeed = MathF.Max(50f, cfg.ProjectileSpeed > 0f ? cfg.ProjectileSpeed : 600f);
            float maxRange = cfg.ProjectileRange > 0f ? cfg.ProjectileRange : 600f;
            float maxBend = cfg.EjectBend > 0f ? cfg.EjectBend : RocketMaxBend;
            Vec2 origin = shooterOrigin + Vec2.FromAngle(baseAngle) * MuzzleLength;
            float baseDist = (targetWorld - origin).Length;

            SlowFieldSpec scaledSlowField = cfg.SlowField;
            if (cfg.SlowField != null && lowBatMult > 1.0001f)
            {
                scaledSlowField = new SlowFieldSpec
                {
                    Radius = cfg.SlowField.Radius,
                    Duration = cfg.SlowField.Duration * lowBatMult,
                    SpeedMult = cfg.SlowField.SpeedMult
                };
            }

            int total = Math.Max(1, cfg.ShotCount + cfg.ExtraCount);
            float stepRad = cfg.SpreadDeg * (MathUtil.Pi / 180f) + cfg.ExtraSpreadDeg * (MathUtil.Pi / 180f) * 0.25f;
            float maxJitterRad = cfg.AngleInaccuracy > 0f ? cfg.AngleInaccuracy * InaccuracyRefDeg * (MathUtil.Pi / 180f) : 0f;

            for (int i = 0; i < total; i++)
            {
                float spreadOff = total > 1 && stepRad > 0f ? (i - (total - 1) * 0.5f) * stepRad : 0f;
                float jitter = spreadOff != 0f && maxJitterRad > 0f && rng != null ? (rng.NextFloat() * 2f - 1f) * maxJitterRad : 0f;
                float a = MathUtil.PositiveMod(baseAngle + spreadOff + jitter, MathUtil.Tau);
                Vec2 rdir = Vec2.FromAngle(a);

                Vec2 tgt = spreadOff != 0f ? origin + rdir * MathF.Max(120f, baseDist) : targetWorld;
                if (cfg.TargetScatterRadius > 0f && rng != null)
                {
                    float sa = rng.NextFloat() * MathUtil.Tau;
                    float sr = MathF.Sqrt(rng.NextFloat()) * cfg.TargetScatterRadius;
                    tgt += Vec2.FromAngle(sa) * sr;
                }

                Vec2 delta = tgt - origin;
                float dist = delta.Length;
                if (maxRange > 0f && dist > maxRange)
                {
                    tgt = origin + (delta / dist) * maxRange;
                    dist = maxRange;
                }

                float life = MathF.Max(0.05f, dist / rocketSpeed);
                Vec2 fdir = dist > 1e-4f ? (tgt - origin) / dist : rdir;

                Vec2 bendVec = Vec2.Zero;
                Vec2 vel = fdir * rocketSpeed;
                if (!cfg.LinearFlight)
                {
                    float bend = MathF.Min(maxBend, dist * 0.18f);
                    Vec2 rightPerp = new Vec2(fdir.Y, -fdir.X);
                    if (cfg.EjectAnglesDeg != null && cfg.EjectAnglesDeg.Length > 0)
                    {
                        int idx = (Math.Max(0, burstIndex - 1) + i) % cfg.EjectAnglesDeg.Length;
                        float phi = cfg.EjectAnglesDeg[idx] * (MathUtil.Pi / 180f);
                        Vec2 ejectDir = fdir * MathF.Cos(phi) + rightPerp * MathF.Sin(phi);
                        bendVec = ejectDir * bend;
                    }
                    else
                    {
                        float signedBend = _launchSide * bend;
                        _launchSide = -_launchSide;
                        bendVec = rightPerp * signedBend;
                    }
                }

                pool.Spawn(new ProjectileState
                {
                    Id = ++NextProjectileId,
                    Position = origin,
                    StartPosition = origin,
                    PrevPosition = origin,
                    Velocity = vel,
                    Angle = fdir.ToAngle(),
                    Age = 0f,
                    Lifetime = life,
                    BaseLifetime = life,
                    Speed = rocketSpeed,
                    Damage = damage,
                    Radius = 5f,
                    FireMode = WeaponFireMode.Rocket,
                    Style = cfg.ProjectileStyle,
                    ImpactStyle = cfg.ImpactStyle,
                    IsCompanion = isCompanion,
                    LastHitTargetId = -1,
                    EmpDuration = empDuration,
                    BlastRadius = blastRadius,
                    LinearFlight = cfg.LinearFlight,
                    RocketTargetPos = tgt,
                    RocketBend = bendVec,
                    SlowField = scaledSlowField,
                    Intercept = cfg.InterceptProjectiles
                });
            }

            return true;
        }

        private bool FireMine(
            Vec2 shooterOrigin,
            Vec2 shipVel,
            float baseAngle,
            WeaponConfig cfg,
            float damage,
            float empDuration,
            ProjectilePool pool,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            bool isCompanion)
        {
            if (pool == null) return false;

            MineSpec ms = cfg.Mine ?? new MineSpec();
            int count = Math.Max(1, cfg.ShotCount + cfg.ExtraCount);
            float spawnDist = ShipConstants.Radius + 4f;
            float maxJitterRad = cfg.AngleInaccuracy > 0f ? cfg.AngleInaccuracy * InaccuracyRefDeg * (MathUtil.Pi / 180f) : 0f;

            for (int i = 0; i < count; i++)
            {
                float r1 = rng != null ? rng.NextFloat() : 0.5f;
                float r2 = rng != null ? rng.NextFloat() : 0.5f;
                float ejectAngle = ms.RandomDirection
                    ? r1 * MathUtil.Tau
                    : MathUtil.PositiveMod(baseAngle + (i - (count - 1) * 0.5f) * 0.35f + ((r1 * 2f - 1f) * maxJitterRad), MathUtil.Tau);

                Vec2 dir = Vec2.FromAngle(ejectAngle);
                float ejectSpd = ms.EjectSpeedMin + r2 * MathF.Max(0f, ms.EjectSpeedMax - ms.EjectSpeedMin);
                Vec2 pos = shooterOrigin + dir * spawnDist;
                Vec2 vel = dir * ejectSpd + shipVel * 0.35f;

                pool.Spawn(new ProjectileState
                {
                    Id = ++NextProjectileId,
                    Position = pos,
                    StartPosition = pos,
                    PrevPosition = pos,
                    Velocity = vel,
                    Angle = ejectAngle,
                    Age = 0f,
                    Lifetime = ms.Lifetime,
                    BaseLifetime = ms.Lifetime,
                    Speed = vel.Length,
                    Damage = damage,
                    Radius = 7f,
                    FireMode = WeaponFireMode.Mine,
                    Style = cfg.ProjectileStyle ?? "space_mine",
                    ImpactStyle = cfg.ImpactStyle ?? "mine_blast",
                    IsCompanion = isCompanion,
                    LastHitTargetId = -1,
                    EmpDuration = empDuration,
                    BlastRadius = ms.BlastRadius * cfg.AreaMult,
                    MineDrag = ms.Drag,
                    MineArmDelay = ms.ArmDelay,
                    MineChainDelay = ms.ChainDelay,
                    MineTriggerRadius = ms.TriggerRadius * cfg.AreaMult,
                    MineChainTimer = -1f,
                    MineSpinRate = ((i % 2 == 0) ? 1f : -1f) * 10f,
                    MineSpinAngle = ejectAngle,
                    Intercept = cfg.InterceptProjectiles
                });
            }

            return true;
        }

        private bool FireBeam(
            Vec2 shooterOrigin,
            float baseAngle,
            WeaponConfig cfg,
            float damage,
            ITargetQuery targets,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            bool isCompanion,
            int decoyId)
        {
            if (cfg.BeamDuration > 0f)
            {
                float tickIv = MathF.Max(0.01f, cfg.BeamTickInterval);
                int maxTicks = Math.Max(1, (int)MathF.Floor(cfg.BeamDuration / tickIv + 1e-6f));
                var channel = new ActiveBeamChannel
                {
                    Id = _nextChannelId++,
                    Elapsed = 0f,
                    Duration = cfg.BeamDuration,
                    TickInterval = tickIv,
                    TickTimer = tickIv,
                    TicksFired = 1,
                    MaxTicks = maxTicks,
                    FollowShooterAngle = !isCompanion,
                    FixedAngle = isCompanion ? baseAngle : (float?)null,
                    IsCompanion = isCompanion,
                    DecoyId = decoyId,
                    OriginOverride = shooterOrigin,
                    Config = cfg,
                    Damage = damage,
                    AreaMult = cfg.AreaMult,
                    Bounces = cfg.Bounces
                };
                _activeBeams.Add(channel);
                EvaluateBeamChannel(channel, shooterOrigin, baseAngle, targets, arena, rng, applyDamage: true);
                return true;
            }

            ExecuteBeamVolley(0, shooterOrigin, baseAngle, cfg, damage, targets, arena, rng, sustained: false, applyDamage: true, isCompanion: isCompanion);
            return true;
        }

        private void EvaluateBeamChannel(ActiveBeamChannel ch, Vec2 origin, float angle, ITargetQuery targets, ArenaBounds arena, Xoshiro128StarStar rng, bool applyDamage)
        {
            RemoveChannelBeams(ch.Id);
            ExecuteBeamVolley(ch.Id, origin, angle, ch.Config, ch.Damage, targets, arena, rng, sustained: true, applyDamage: applyDamage, isCompanion: ch.IsCompanion);
        }

        private void ExecuteBeamVolley(
            int channelId,
            Vec2 origin,
            float baseAngle,
            WeaponConfig cfg,
            float damage,
            ITargetQuery targets,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            bool sustained,
            bool applyDamage,
            bool isCompanion)
        {
            int total = Math.Max(1, cfg.ShotCount + cfg.ExtraCount);
            float stepRad = cfg.SpreadDeg * (MathUtil.Pi / 180f) + cfg.ExtraSpreadDeg * (MathUtil.Pi / 180f) * 0.25f;
            float maxJitterRad = cfg.AngleInaccuracy > 0f ? cfg.AngleInaccuracy * InaccuracyRefDeg * (MathUtil.Pi / 180f) : 0f;
            bool infiniteRange = cfg.ProjectileRange <= 0f;
            float diagLen = arena != null ? MathF.Sqrt(arena.Width * arena.Width + arena.Height * arena.Height) + 64f : 1600f;
            float maxRange = infiniteRange ? diagLen : cfg.ProjectileRange;
            bool anyHit = false;

            for (int i = 0; i < total; i++)
            {
                float spreadOff = total > 1 && stepRad > 0f ? (i - (total - 1) * 0.5f) * stepRad : 0f;
                float jitter = maxJitterRad > 0f && rng != null ? (rng.NextFloat() * 2f - 1f) * maxJitterRad : 0f;
                float a = MathUtil.PositiveMod(baseAngle + spreadOff + jitter, MathUtil.Tau);
                Vec2 dir = Vec2.FromAngle(a);
                Vec2 endPoint = origin + dir * maxRange;

                if (arena != null && infiniteRange)
                {
                    Collision2D.RectangleInterval(origin, endPoint - origin, arena.Width, arena.Height, out float tNear, out float tFar);
                    if (tNear <= tFar)
                    {
                        float clippedT = MathUtil.Clamp(tFar, 0f, 1f);
                        endPoint = origin + (endPoint - origin) * clippedT;
                    }
                }

                if (targets != null)
                {
                    if (targets.TryFindSegmentHit(origin, endPoint, -1, out TargetHitInfo hit))
                    {
                        endPoint = hit.HitPosition;
                        if (applyDamage)
                        {
                            anyHit = true;
                            targets.DamageTarget(hit.TargetId, damage, hit.HitPosition);
                            AddExplosion(hit.HitPosition, 28f * cfg.AreaMult, cfg.ImpactStyle);
                            if (cfg.Chain != null && !sustained)
                                TriggerChainLightning(targets, hit.HitPosition, hit.TargetId, cfg.Chain, damage);
                            if (cfg.Bounces > 0 && targets.TryFindNearestTarget(hit.HitPosition, maxRange, hit.TargetId, out int bounceId, out Vec2 bouncePos))
                            {
                                targets.DamageTarget(bounceId, damage, bouncePos);
                                _beams.Add(new BeamSegmentEffect
                                {
                                    ChannelId = channelId,
                                    Origin = hit.HitPosition,
                                    Direction = (bouncePos - hit.HitPosition).Normalized,
                                    EndPoint = bouncePos,
                                    Age = 0f,
                                    Lifetime = BeamLifetime,
                                    Sustained = false,
                                    Style = cfg.ProjectileStyle
                                });
                            }
                        }
                    }

                    if (cfg.InterceptProjectiles != null && applyDamage)
                    {
                        _shotHitsScratch.Clear();
                        targets.FindShotSegmentHits(origin, endPoint, cfg.InterceptProjectiles.RadiusBonus, null, _shotHitsScratch);
                        for (int s = 0; s < _shotHitsScratch.Count; s++)
                        {
                            targets.DamageShot(_shotHitsScratch[s].ShotId, cfg.InterceptProjectiles.Damage, _shotHitsScratch[s].HitPosition);
                            AddExplosion(_shotHitsScratch[s].HitPosition, 16f, "intercept");
                        }
                    }
                }

                _beams.Add(new BeamSegmentEffect
                {
                    ChannelId = channelId,
                    Origin = origin,
                    Direction = dir,
                    EndPoint = endPoint,
                    Age = 0f,
                    Lifetime = BeamLifetime,
                    Sustained = sustained,
                    Style = cfg.ProjectileStyle
                });
            }

            if (anyHit && !isCompanion)
                ShotsHit++;
        }

        private void ConsiderWeaponListStep(ShipState ship, IReadOnlyList<WeaponConfig> list, bool isFiring, string prefix, ref float step, float eps)
        {
            if (!isFiring || list == null || list.Count == 0) return;
            for (int i = 0; i < list.Count; i++)
            {
                WeaponConfig wCfg = list[i];
                if (wCfg == null || wCfg.Disabled) continue;
                if ((wCfg.DroneBay != null && wCfg.DroneBay.AutoDeploy) || wCfg.KineticBarrier != null) continue;
                if (wCfg.SpinUp != null && wCfg.SpinUp.DrainPerSec > 0f && !ship.CanSpendBattery(wCfg.SpinUp.DrainPerSec * 0.01f)) continue;

                string key = GetWeaponKey(wCfg, prefix, i);
                AmmoRuntime ammo = EnsureAmmoState(wCfg, key);
                if (ammo != null && ammo.Count < 1)
                {
                    float remRec = MathF.Max(0f, ammo.RechargeInterval - ammo.RechargeTimer);
                    if (remRec > eps && remRec < step) step = remRec;
                }
                else if (ship.CanSpendBattery(wCfg.BaseBatteryCost))
                {
                    float cd = _weaponCooldowns.TryGetValue(key, out float val) ? val : 0f;
                    if (wCfg.Charge != null)
                    {
                        var ch = EnsureChargeState(wCfg, key);
                        if (!ch.Held && cd < step) step = cd;
                    }
                    else if (cd < step)
                    {
                        step = cd;
                    }
                }
            }
        }

        private void ProcessWeaponList(
            float step,
            ShipState ship,
            Vec2 aimWorldPos,
            IReadOnlyList<WeaponConfig> list,
            bool isFiring,
            string prefix,
            ProjectilePool pool,
            CompanionSystem companions,
            ITargetQuery targets,
            IReadOnlyList<WeaponConfig> primaryWeapons,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events,
            float eps,
            ref bool firedThisStep,
            ref bool anyBlockedByBattery,
            ref bool barrierActive,
            ref float barrierAngle,
            ref float barrierHalfAngleRad,
            ref float barrierDr)
        {
            if (list == null) return;
            for (int i = 0; i < list.Count; i++)
            {
                WeaponConfig wCfg = list[i];
                if (wCfg == null || wCfg.Disabled) continue;
                if (wCfg.DroneBay != null && wCfg.DroneBay.AutoDeploy) continue;

                string key = GetWeaponKey(wCfg, prefix, i);
                float cd = _weaponCooldowns.TryGetValue(key, out float val) ? val : 0f;

                if (wCfg.KineticBarrier != null)
                {
                    if (isFiring)
                    {
                        float drain = wCfg.KineticBarrier.DrainPerSec * step;
                        if (drain <= 0f || ship.SpendBattery(drain))
                        {
                            float lbp = wCfg.LowBatteryPower != null ? ModuleEffectsPipeline.ComputeLowBatteryPowerBonus(wCfg.LowBatteryPower, ship) : 0f;
                            barrierActive = true;
                            barrierAngle = Angle;
                            barrierHalfAngleRad = wCfg.KineticBarrier.HalfAngleRad;
                            barrierDr = MathF.Min(0.95f, wCfg.KineticBarrier.DamageReduction * (1f + lbp));
                            firedThisStep = true;
                        }
                        else
                        {
                            anyBlockedByBattery = true;
                        }
                    }
                    continue;
                }

                if (wCfg.SpinUp != null)
                {
                    var su = EnsureSpinUpState(key);
                    float rampT = MathF.Max(0.1f, wCfg.SpinUp.RampTime);
                    float decayRate = MathF.Max(0.1f, wCfg.SpinUp.DecayRate);
                    if (isFiring)
                    {
                        float drain = wCfg.SpinUp.DrainPerSec * step;
                        if (drain <= 0f || ship.SpendBattery(drain))
                        {
                            su.Heat = MathF.Min(1f, su.Heat + step / rampT);
                            if (cd <= eps && ship.CanSpendBattery(wCfg.BaseBatteryCost))
                            {
                                if (FireWeapon(ship, aimWorldPos, wCfg, pool, companions, targets, primaryWeapons, arena, rng, events, weaponKey: key))
                                {
                                    float baseIv = GetWeaponInterval(wCfg);
                                    float minIv = MathF.Max(0.02f, MathF.Min(baseIv, wCfg.SpinUp.MinInterval));
                                    _weaponCooldowns[key] = baseIv + (minIv - baseIv) * su.Heat;
                                    firedThisStep = true;
                                }
                            }
                            else if (cd <= eps)
                            {
                                anyBlockedByBattery = true;
                            }
                        }
                        else
                        {
                            su.Heat = MathF.Max(0f, su.Heat - (step * decayRate) / rampT);
                            anyBlockedByBattery = true;
                        }
                    }
                    else
                    {
                        su.Heat = MathF.Max(0f, su.Heat - (step * decayRate) / rampT);
                    }
                    continue;
                }

                if (wCfg.Charge != null)
                {
                    var ch = EnsureChargeState(wCfg, key);
                    float maxT = MathF.Max(0.05f, wCfg.Charge.MaxTime);
                    if (isFiring)
                    {
                        if (cd <= eps)
                        {
                            if (!ch.Held && !ship.CanSpendBattery(wCfg.BaseBatteryCost))
                            {
                                anyBlockedByBattery = true;
                            }
                            else
                            {
                                ch.Held = true;
                                if (ch.ChargeTime < maxT && step > 0f)
                                {
                                    float chargeDt = MathF.Min(step, maxT - ch.ChargeTime);
                                    float drain = (wCfg.Charge.ExtraBatteryCost / maxT) * chargeDt;
                                    if (drain <= 0f || ship.SpendBattery(drain))
                                        ch.ChargeTime = MathF.Min(maxT, ch.ChargeTime + chargeDt);
                                }
                            }
                        }
                    }
                    else if (ch.Held)
                    {
                        float ratio = MathUtil.Clamp(ch.ChargeTime / maxT, 0f, 1f);
                        ch.ChargeTime = 0f;
                        ch.Held = false;
                        if (ship.CanSpendBattery(wCfg.BaseBatteryCost))
                        {
                            if (FireWeapon(ship, aimWorldPos, wCfg, pool, companions, targets, primaryWeapons, arena, rng, events, chargeRatio: ratio, weaponKey: key))
                            {
                                _weaponCooldowns[key] = GetWeaponInterval(wCfg);
                                firedThisStep = true;
                            }
                        }
                        else
                        {
                            anyBlockedByBattery = true;
                        }
                    }
                    continue;
                }

                if (isFiring && cd <= eps)
                {
                    AmmoRuntime ammo = EnsureAmmoState(wCfg, key);
                    if (ammo != null && ammo.Count < 1)
                        continue;

                    if (ship.CanSpendBattery(wCfg.BaseBatteryCost))
                    {
                        if (FireWeapon(ship, aimWorldPos, wCfg, pool, companions, targets, primaryWeapons, arena, rng, events, weaponKey: key))
                        {
                            if (ammo != null)
                            {
                                ammo.Count = Math.Max(0, ammo.Count - 1);
                                _weaponCooldowns[key] = MathF.Max(0.02f, wCfg.Ammo.FireInterval);
                            }
                            else
                            {
                                _weaponCooldowns[key] = GetWeaponInterval(wCfg);
                            }
                            firedThisStep = true;
                        }
                    }
                    else
                    {
                        anyBlockedByBattery = true;
                    }
                }
            }
        }

        private void StepBeamSegments(float step)
        {
            for (int i = _beams.Count - 1; i >= 0; i--)
            {
                var b = _beams[i];
                if (!b.Sustained)
                {
                    b.Age += step;
                    if (b.Age >= b.Lifetime)
                    {
                        _beams[i] = _beams[_beams.Count - 1];
                        _beams.RemoveAt(_beams.Count - 1);
                        continue;
                    }
                    _beams[i] = b;
                }
            }
        }

        private void StepActiveBeams(float step, ShipState ship, CompanionSystem companions, ITargetQuery targets, ArenaBounds arena, Xoshiro128StarStar rng, float eps)
        {
            for (int i = _activeBeams.Count - 1; i >= 0; i--)
            {
                var ch = _activeBeams[i];
                ch.Elapsed += step;
                ch.TickTimer -= step;

                bool shooterDead = ship.IsDestroyed;
                Vec2 origin = ship.Position;
                float angle = ch.FollowShooterAngle ? Angle : (ch.FixedAngle ?? Angle);

                if (ch.IsCompanion)
                {
                    if (companions != null && companions.TryGetDecoyPose(ch.DecoyId, out Vec2 dp, out float da))
                    {
                        origin = dp;
                        angle = da;
                        shooterDead = false;
                    }
                    else
                    {
                        shooterDead = true;
                    }
                }

                if (shooterDead || ch.Elapsed >= ch.Duration - eps)
                {
                    RemoveChannelBeams(ch.Id);
                    _activeBeams[i] = _activeBeams[_activeBeams.Count - 1];
                    _activeBeams.RemoveAt(_activeBeams.Count - 1);
                }
                else
                {
                    bool doTick = ch.TicksFired < ch.MaxTicks && ch.TickTimer <= eps;
                    if (doTick)
                    {
                        ch.TicksFired++;
                        ch.TickTimer += ch.TickInterval;
                    }
                    EvaluateBeamChannel(ch, origin, angle, targets, arena, rng, doTick);
                }
            }
        }

        private void StepBurstQueue(
            float step,
            ShipState ship,
            Vec2 aimWorldPos,
            ProjectilePool pool,
            CompanionSystem companions,
            ITargetQuery targets,
            IReadOnlyList<WeaponConfig> primaryWeapons,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events,
            float eps)
        {
            for (int i = _burstQueue.Count - 1; i >= 0; i--)
            {
                var q = _burstQueue[i];
                q.Delay -= step;
                if (q.Delay <= eps)
                {
                    _burstQueue[i] = _burstQueue[_burstQueue.Count - 1];
                    _burstQueue.RemoveAt(_burstQueue.Count - 1);

                    if (!ship.IsDestroyed || q.IsCompanion)
                    {
                        Vec2 qTarget = q.IsCompanion ? q.TargetWorld : aimWorldPos;
                        Vec2? qOrigin = null;
                        float? qAngle = q.FixedAngle;
                        if (q.IsCompanion && companions != null)
                        {
                            if (!companions.TryGetDecoyPose(q.DecoyId, out Vec2 dp, out float da))
                                continue;
                            qOrigin = dp;
                            qAngle = da;
                        }
                        FireWeapon(
                            ship, qTarget, q.Config, pool, companions, targets, primaryWeapons, arena, rng, events,
                            free: true, fromBurst: true, fixedAngle: qAngle, isCompanion: q.IsCompanion,
                            decoyId: q.DecoyId, weaponKey: q.WeaponKey, burstIndex: q.BurstIndex,
                            damageMultOverride: q.DamageMultOverride > 0f ? q.DamageMultOverride : 1f,
                            originOverride: qOrigin);
                    }
                }
                else
                {
                    _burstQueue[i] = q;
                }
            }
        }

        private void StepExplosionsAndArcs(float step)
        {
            for (int i = _explosions.Count - 1; i >= 0; i--)
            {
                var ex = _explosions[i];
                ex.Age += step;
                if (ex.Age >= ex.Lifetime)
                {
                    _explosions[i] = _explosions[_explosions.Count - 1];
                    _explosions.RemoveAt(_explosions.Count - 1);
                }
                else
                {
                    _explosions[i] = ex;
                }
            }

            for (int i = _chainArcs.Count - 1; i >= 0; i--)
            {
                var arc = _chainArcs[i];
                arc.Age += step;
                if (arc.Age >= arc.Lifetime)
                {
                    _chainArcs[i] = _chainArcs[_chainArcs.Count - 1];
                    _chainArcs.RemoveAt(_chainArcs.Count - 1);
                }
                else
                {
                    _chainArcs[i] = arc;
                }
            }
        }

        private void StepSlowFields(float step, ITargetQuery targets)
        {
            for (int i = _slowFields.Count - 1; i >= 0; i--)
            {
                var sf = _slowFields[i];
                sf.Age += step;
                if (sf.Age >= sf.Duration)
                {
                    _slowFields[i] = _slowFields[_slowFields.Count - 1];
                    _slowFields.RemoveAt(_slowFields.Count - 1);
                }
                else
                {
                    _slowFields[i] = sf;
                    if (targets != null)
                    {
                        targets.ApplySlowArea(sf.Position, sf.Radius, sf.SpeedMult, 0.15f);
                        targets.ApplyShotSlowArea(sf.Position, sf.Radius, sf.SpeedMult, 0.15f);
                    }
                }
            }
        }

        private void TickWeaponCooldowns(float dt, float eps)
        {
            if (_weaponCooldowns.Count == 0) return;
            _cooldownKeysScratch.Clear();
            foreach (var k in _weaponCooldowns.Keys)
                _cooldownKeysScratch.Add(k);

            for (int i = 0; i < _cooldownKeysScratch.Count; i++)
            {
                string key = _cooldownKeysScratch[i];
                float next = _weaponCooldowns[key] - dt;
                if (next <= eps) _weaponCooldowns.Remove(key);
                else _weaponCooldowns[key] = next;
            }
        }

        private void RechargeAmmoList(IReadOnlyList<WeaponConfig> list, string prefix, float step)
        {
            if (list == null) return;
            for (int i = 0; i < list.Count; i++)
            {
                WeaponConfig wCfg = list[i];
                if (wCfg?.Ammo == null) continue;
                var ammo = EnsureAmmoState(wCfg, GetWeaponKey(wCfg, prefix, i));
                if (ammo.Count < ammo.Max)
                {
                    ammo.RechargeTimer += step;
                    while (ammo.RechargeTimer >= ammo.RechargeInterval && ammo.Count < ammo.Max)
                    {
                        ammo.RechargeTimer -= ammo.RechargeInterval;
                        ammo.Count++;
                    }
                    if (ammo.Count >= ammo.Max) ammo.RechargeTimer = 0f;
                }
                else
                {
                    ammo.RechargeTimer = 0f;
                }
            }
        }

        public void CollectWeaponGauges(
            IReadOnlyList<WeaponConfig> primaryWeapons,
            IReadOnlyList<WeaponConfig> secondaryWeapons,
            CompanionSystem companions,
            List<WeaponGaugeEntry> outPrimary,
            List<WeaponGaugeEntry> outSecondary)
        {
            outPrimary?.Clear();
            outSecondary?.Clear();
            CollectGaugeSide(primaryWeapons, "p", companions, outPrimary);
            CollectGaugeSide(secondaryWeapons, "s", companions, outSecondary);
        }

        private void CollectGaugeSide(IReadOnlyList<WeaponConfig> list, string prefix, CompanionSystem companions, List<WeaponGaugeEntry> outList)
        {
            if (list == null || outList == null) return;
            for (int i = 0; i < list.Count; i++)
            {
                WeaponConfig wCfg = list[i];
                if (wCfg == null || !wCfg.Installed || wCfg.Disabled) continue;
                string key = GetWeaponKey(wCfg, prefix, i);

                if (wCfg.Ammo != null)
                {
                    var st = _ammoStates.TryGetValue(key, out var a) ? a : null;
                    int maxC = Math.Max(1, st?.Max ?? wCfg.Ammo.Max);
                    int charges = st != null ? Math.Clamp(st.Count, 0, maxC) : maxC;
                    float recIv = MathF.Max(0.02f, st?.RechargeInterval ?? wCfg.Ammo.RechargeInterval);
                    float prog = charges < maxC && st != null ? MathUtil.Clamp(st.RechargeTimer / recIv, 0f, 1f) : 0f;
                    outList.Add(new WeaponGaugeEntry
                    {
                        Key = key,
                        IsCharges = true,
                        Charges = charges,
                        MaxCharges = maxC,
                        Progress = prog,
                        Ready = charges >= 1,
                        Full = charges >= maxC
                    });
                }
                else if (wCfg.DroneBay != null && wCfg.DroneBay.AutoDeploy)
                {
                    int maxC = Math.Max(1, wCfg.DroneBay.MaxCount);
                    int active = companions != null ? Math.Clamp(companions.CountAliveDrones(key), 0, maxC) : 0;
                    float spawnIv = MathF.Max(0.25f, wCfg.DroneBay.SpawnInterval);
                    float timer = companions != null ? companions.GetSpawnerTimer(key) : 0f;
                    float prog = active < maxC ? MathUtil.Clamp(timer / spawnIv, 0f, 1f) : 0f;
                    outList.Add(new WeaponGaugeEntry
                    {
                        Key = key,
                        IsCharges = true,
                        Charges = active,
                        MaxCharges = maxC,
                        Progress = prog,
                        Ready = active >= maxC,
                        Full = active >= maxC
                    });
                }
                else if (wCfg.Charge != null)
                {
                    bool held = _chargeStates.TryGetValue(key, out var ch) && ch.Held;
                    float maxT = MathF.Max(0.05f, wCfg.Charge.MaxTime);
                    float cd = _weaponCooldowns.TryGetValue(key, out float c) ? c : 0f;
                    float iv = GetWeaponInterval(wCfg);
                    float prog = held ? MathUtil.Clamp(ch.ChargeTime / maxT, 0f, 1f) : MathUtil.Clamp(1f - cd / iv, 0f, 1f);
                    outList.Add(new WeaponGaugeEntry
                    {
                        Key = key,
                        IsCharges = false,
                        Progress = prog,
                        Ready = cd <= 1e-4f,
                        Full = held ? prog >= 0.99f : cd <= 1e-4f
                    });
                }
                else
                {
                    float iv = GetWeaponInterval(wCfg);
                    if (iv >= CooldownIndicatorThreshold - 1e-4f)
                    {
                        float cd = _weaponCooldowns.TryGetValue(key, out float c) ? c : 0f;
                        float prog = MathUtil.Clamp(1f - cd / iv, 0f, 1f);
                        bool ready = cd <= 1e-4f;
                        outList.Add(new WeaponGaugeEntry
                        {
                            Key = key,
                            IsCharges = false,
                            Progress = prog,
                            Ready = ready,
                            Full = ready
                        });
                    }
                }
            }
        }

        private void UpdateIndicatorTelemetry(
            IReadOnlyList<WeaponConfig> primaryWeapons,
            IReadOnlyList<WeaponConfig> secondaryWeapons,
            bool firePrimary,
            bool fireSecondary)
        {
            float minCd = float.PositiveInfinity;
            foreach (float cd in _weaponCooldowns.Values)
            {
                if (cd < minCd) minCd = cd;
            }
            Cooldown = float.IsInfinity(minCd) ? 0f : minCd;

            var indicatorList = (primaryWeapons != null && primaryWeapons.Count > 0 && (firePrimary || !fireSecondary))
                ? primaryWeapons
                : secondaryWeapons;
            string prefix = ReferenceEquals(indicatorList, primaryWeapons) ? "p" : "s";

            float bestCharge = 0f;
            ActiveAmmoCount = 0;
            ActiveAmmoMax = 0;
            if (indicatorList != null)
            {
                for (int i = 0; i < indicatorList.Count; i++)
                {
                    WeaponConfig wCfg = indicatorList[i];
                    if (wCfg == null) continue;
                    string key = GetWeaponKey(wCfg, prefix, i);
                    if (wCfg.Charge != null && _chargeStates.TryGetValue(key, out var ch) && ch.Held)
                    {
                        float r = ch.ChargeTime / MathF.Max(0.05f, wCfg.Charge.MaxTime);
                        if (r > bestCharge) bestCharge = r;
                    }
                    if (wCfg.Ammo != null && _ammoStates.TryGetValue(key, out var ammo) && ActiveAmmoMax == 0)
                    {
                        ActiveAmmoCount = ammo.Count;
                        ActiveAmmoMax = ammo.Max;
                    }
                }
            }
            ActiveChargeRatio = bestCharge;
        }

        private void RemoveChannelBeams(int channelId)
        {
            for (int i = _beams.Count - 1; i >= 0; i--)
            {
                if (_beams[i].ChannelId == channelId)
                {
                    _beams[i] = _beams[_beams.Count - 1];
                    _beams.RemoveAt(_beams.Count - 1);
                }
            }
        }

        private AmmoRuntime EnsureAmmoState(WeaponConfig wCfg, string key)
        {
            if (wCfg?.Ammo == null) return null;
            if (!_ammoStates.TryGetValue(key, out var st))
            {
                st = new AmmoRuntime
                {
                    Count = wCfg.Ammo.Max,
                    Max = wCfg.Ammo.Max,
                    RechargeInterval = wCfg.Ammo.RechargeInterval
                };
                _ammoStates[key] = st;
            }
            else
            {
                st.Max = wCfg.Ammo.Max;
                st.RechargeInterval = wCfg.Ammo.RechargeInterval;
                if (st.Count > st.Max) st.Count = st.Max;
            }
            return st;
        }

        private ChargeRuntime EnsureChargeState(WeaponConfig wCfg, string key)
        {
            if (!_chargeStates.TryGetValue(key, out var st))
            {
                st = new ChargeRuntime();
                _chargeStates[key] = st;
            }
            return st;
        }

        private SpinUpRuntime EnsureSpinUpState(string key)
        {
            if (!_spinUpStates.TryGetValue(key, out var st))
            {
                st = new SpinUpRuntime();
                _spinUpStates[key] = st;
            }
            return st;
        }

        private static string GetWeaponKey(WeaponConfig wCfg, string prefix, int index)
        {
            if (!string.IsNullOrEmpty(wCfg.SlotId)) return $"{prefix}_{wCfg.SlotId}";
            if (wCfg.ModuleInstanceId > 0) return $"{prefix}_m{wCfg.ModuleInstanceId}";
            if (!string.IsNullOrEmpty(wCfg.DefId)) return $"{prefix}_{wCfg.DefId}_{index}";
            return $"{prefix}_weapon_{index}";
        }

        private static float GetWeaponInterval(WeaponConfig wCfg)
        {
            float baseIv = wCfg.FireInterval > 0f ? wCfg.FireInterval : 0.18f;
            float mult = wCfg.CooldownMult * wCfg.ManualCooldownMult;
            return MathF.Max(0.02f, baseIv * mult);
        }
    }
}
