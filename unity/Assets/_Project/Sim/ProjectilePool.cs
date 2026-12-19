using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public struct ProjectileState
    {
        public int Id;
        public Vec2 Position;
        public Vec2 StartPosition;
        public Vec2 PrevPosition;
        public Vec2 Velocity;
        public float Angle;
        public float Age;
        public float Lifetime;
        public float BaseLifetime;
        public float Distance;
        public float Speed;
        public float Damage;
        public float Radius;

        public WeaponFireMode FireMode;
        public string Style;
        public string ImpactStyle;
        public bool IsCompanion;
        public bool HasRegisteredHit;
        public float ChargeRatio;

        public int PierceCount;
        public int Bounces;
        public int LastHitTargetId;
        public float EmpDuration;
        public float BlastRadius;

        // Homing state (launch phases: 0 = direct, 1 = eject, 2 = boost, 3 = cruise)
        public bool Homing;
        public float HomingTurnRate;
        public string HomingMode;
        public int HomingTargetId;
        public bool HasCruiseAngle;
        public int LaunchPhase;
        public float LaunchAge;
        public float FacingAngle;
        public float CruiseAngle;
        public float CruiseSpeed;

        // Rocket curved-trajectory state
        public bool LinearFlight;
        public Vec2 RocketTargetPos;
        public Vec2 RocketBend;

        // Mine state
        public float MineDrag;
        public float MineArmDelay;
        public float MineChainDelay;
        public float MineTriggerRadius;
        public float MineChainTimer; // < 0 means not queued for chain detonation
        public float MineSpinRate;
        public float MineSpinAngle;

        // Optional attached payloads
        public ChainSpec Chain;
        public SlowFieldSpec SlowField;
        public InterceptSpec Intercept;
        public HashSet<int> HitTargets;
        public HashSet<int> HitShots;
    }

    /// <summary>
    /// Pre-allocated fixed-capacity projectile, rocket, and space-mine simulation pool.
    /// </summary>
    public sealed class ProjectilePool
    {
        public const int DefaultCapacity = 512;

        public const float EjectDrag = 6.0f;
        public const float EjectDuration = 0.20f;
        public const float FacingTurnRate = 7.0f;
        public const float IgnitionSpeedFrac = 0.35f;
        public const float BoostAccelTime = 0.18f;
        public const float BoostTurnMult = 2.4f;
        public const float BoostPhaseDuration = 0.35f;

        private readonly ProjectileState[] _items;
        private readonly List<TargetHitInfo> _hitBuffer = new List<TargetHitInfo>(32);
        private readonly List<ShotHitInfo> _shotHitBuffer = new List<ShotHitInfo>(32);
        private readonly List<(Vec2 pos, float radius, float chainDelay)> _mineBlasts = new List<(Vec2, float, float)>(16);

        public int Count { get; private set; }
        public int Capacity => _items.Length;

        public ProjectilePool(int capacity = DefaultCapacity)
        {
            _items = new ProjectileState[capacity > 0 ? capacity : DefaultCapacity];
        }

        public ReadOnlySpan<ProjectileState> Active => new ReadOnlySpan<ProjectileState>(_items, 0, Count);

        public void Clear()
        {
            Count = 0;
        }

        public bool Spawn(in ProjectileState state)
        {
            if (Count >= _items.Length) return false;
            _items[Count++] = state;
            return true;
        }

        public float FindNextMineChainStep(float maxStep)
        {
            float step = maxStep;
            for (int i = 0; i < Count; i++)
            {
                if (_items[i].FireMode == WeaponFireMode.Mine && _items[i].MineChainTimer >= 0f)
                {
                    if (_items[i].MineChainTimer <= 1e-6f) return 0f;
                    if (_items[i].MineChainTimer < step) step = _items[i].MineChainTimer;
                }
            }
            return step;
        }

        public void StepAll(float dt, ArenaBounds arena)
        {
            StepAll(dt, arena, null, null, null);
        }

        public void StepAll(
            float dt,
            ArenaBounds arena,
            ITargetQuery targets,
            TurretState turretEffects,
            SimEventBuffer events)
        {
            if (dt < 0f) return;

            _mineBlasts.Clear();

            for (int i = Count - 1; i >= 0; i--)
            {
                ref ProjectileState p = ref _items[i];
                Vec2 oldPos = p.Position;
                float flightTime = MathF.Min(dt, MathF.Max(0f, p.Lifetime - p.Age));
                float elapsed = p.Age + dt;
                p.Age = MathF.Min(p.Lifetime, elapsed);
                p.PrevPosition = oldPos;

                bool isMine = p.FireMode == WeaponFireMode.Mine;
                bool isRocket = p.FireMode == WeaponFireMode.Rocket;

                if (isMine)
                {
                    StepMineMotion(ref p, flightTime, arena);
                }
                else if (isRocket)
                {
                    StepRocketMotion(ref p, flightTime, arena);
                }
                else
                {
                    StepProjectileMotion(ref p, flightTime, arena, targets);
                }

                if (isMine)
                {
                    bool triggered = false;
                    if (p.MineChainTimer >= 0f)
                    {
                        p.MineChainTimer -= dt;
                        if (p.MineChainTimer <= 1e-6f)
                            triggered = true;
                    }

                    if (!triggered && targets != null && p.Age >= p.MineArmDelay)
                    {
                        if (targets.HasTargetWithinTrigger(p.Position, p.MineTriggerRadius))
                            triggered = true;
                    }

                    if (triggered || elapsed >= p.Lifetime - 1e-6f)
                    {
                        DetonateMine(ref p, targets, turretEffects, events);
                        _items[i] = _items[--Count];
                    }
                    continue;
                }

                if (p.PierceCount > 0 && !isRocket)
                {
                    bool removed = ProcessPiercingHits(ref p, oldPos, targets, turretEffects);
                    if (removed || elapsed >= p.Lifetime)
                    {
                        _items[i] = _items[--Count];
                    }
                    continue;
                }

                // Standard single-hit projectile or rocket
                bool hitTarget = false;
                TargetHitInfo targetHit = default;
                bool interceptedShot = false;
                ShotHitInfo shotHit = default;

                if (targets != null)
                {
                    if (isRocket)
                    {
                        hitTarget = targets.TryFindSegmentHit(oldPos, p.Position, p.LastHitTargetId, out targetHit);
                    }
                    else if (p.Intercept != null)
                    {
                        hitTarget = targets.TryFindSegmentHit(oldPos, p.Position, p.LastHitTargetId, out targetHit);
                        _shotHitBuffer.Clear();
                        targets.FindShotSegmentHits(oldPos, p.Position, p.Intercept.RadiusBonus, p.HitShots, _shotHitBuffer);
                        if (_shotHitBuffer.Count > 0)
                        {
                            if (p.Intercept.ConsumeOnHit && (!hitTarget || _shotHitBuffer[0].T <= targetHit.T))
                            {
                                interceptedShot = true;
                                shotHit = _shotHitBuffer[0];
                            }
                            else if (!p.Intercept.ConsumeOnHit)
                            {
                                float maxT = hitTarget ? targetHit.T : 1f;
                                for (int si = 0; si < _shotHitBuffer.Count; si++)
                                {
                                    var sh = _shotHitBuffer[si];
                                    if (sh.T <= maxT)
                                    {
                                        p.HitShots ??= new HashSet<int>();
                                        p.HitShots.Add(sh.ShotId);
                                        targets.DamageShot(sh.ShotId, p.Intercept.Damage, sh.HitPosition);
                                    }
                                }
                            }
                        }
                    }
                    else
                    {
                        hitTarget = targets.TryFindSegmentHit(oldPos, p.Position, p.LastHitTargetId, out targetHit);
                    }
                }

                if (interceptedShot)
                {
                    targets.DamageShot(shotHit.ShotId, p.Intercept.Damage, shotHit.HitPosition);
                    turretEffects?.AddExplosion(shotHit.HitPosition, 16f, p.ImpactStyle);
                    _items[i] = _items[--Count];
                }
                else if (hitTarget || elapsed >= p.Lifetime)
                {
                    Vec2 hitPos = hitTarget ? targetHit.HitPosition : p.Position;
                    if (isRocket)
                    {
                        float blastR = p.BlastRadius > 0f ? p.BlastRadius : 90f;
                        if (targets != null)
                        {
                            bool hitAny = targets.HitArea(hitPos, blastR, p.Damage);
                            if (hitAny && !p.HasRegisteredHit && !p.IsCompanion)
                            {
                                p.HasRegisteredHit = true;
                                turretEffects?.RegisterHit();
                            }
                            if (p.EmpDuration > 0f)
                                targets.ApplyEmpArea(hitPos, blastR, p.EmpDuration);
                            if (p.Intercept != null)
                                targets.DamageShotsArea(hitPos, blastR, p.Intercept.Damage);
                            if (p.SlowField != null)
                            {
                                float sfRad = p.SlowField.Radius > 0f ? p.SlowField.Radius : blastR;
                                turretEffects?.AddSlowField(hitPos, sfRad, p.SlowField.Duration, p.SlowField.SpeedMult);
                                targets.ApplySlowArea(hitPos, sfRad, p.SlowField.SpeedMult, 0.15f);
                                targets.ApplyShotSlowArea(hitPos, sfRad, p.SlowField.SpeedMult, 0.15f);
                            }
                        }
                        else if (p.SlowField != null)
                        {
                            float sfRad = p.SlowField.Radius > 0f ? p.SlowField.Radius : blastR;
                            turretEffects?.AddSlowField(hitPos, sfRad, p.SlowField.Duration, p.SlowField.SpeedMult);
                        }
                        turretEffects?.AddExplosion(hitPos, blastR, p.ImpactStyle);
                        _items[i] = _items[--Count];
                    }
                    else
                    {
                        if (hitTarget && targets != null)
                        {
                            targets.DamageTarget(targetHit.TargetId, p.Damage, hitPos);
                            if (!p.HasRegisteredHit && !p.IsCompanion)
                            {
                                p.HasRegisteredHit = true;
                                turretEffects?.RegisterHit();
                            }
                            if (p.EmpDuration > 0f && !targetHit.IsBoss)
                                targets.ApplyEmp(targetHit.TargetId, p.EmpDuration);
                            if (p.Chain != null)
                                turretEffects?.TriggerChainLightning(targets, hitPos, targetHit.TargetId, p.Chain, p.Damage);
                        }

                        turretEffects?.AddExplosion(hitPos, 24f, p.ImpactStyle);

                        if (hitTarget && p.Bounces > 0 && targets != null &&
                            targets.TryFindNearestTarget(hitPos, 900f, targetHit.TargetId, out _, out Vec2 nextPos))
                        {
                            Vec2 delta = nextPos - hitPos;
                            float len = delta.Length;
                            if (len > 1e-4f)
                            {
                                p.Bounces--;
                                p.LastHitTargetId = targetHit.TargetId;
                                p.StartPosition = hitPos;
                                p.Position = hitPos;
                                p.Velocity = (delta / len) * p.Speed;
                                p.Angle = p.Velocity.ToAngle();
                                p.Age = 0f;
                                p.Lifetime = (p.BaseLifetime > 0f ? p.BaseLifetime : p.Lifetime) * 0.7f;
                                continue;
                            }
                        }

                        _items[i] = _items[--Count];
                    }
                }
            }

            // Propagate mine chain detonations
            if (_mineBlasts.Count > 0)
            {
                for (int b = 0; b < _mineBlasts.Count; b++)
                {
                    var (bx, br, baseDelay) = _mineBlasts[b];
                    float brSq = br * br;
                    for (int i = 0; i < Count; i++)
                    {
                        ref ProjectileState other = ref _items[i];
                        if (other.FireMode != WeaponFireMode.Mine) continue;
                        float distSq = (other.Position - bx).LengthSquared;
                        if (distSq <= brSq)
                        {
                            float dist = MathF.Sqrt(distSq);
                            float delay = baseDelay * (0.65f + 0.50f * MathF.Min(1f, dist / MathF.Max(1f, br)));
                            if (other.MineChainTimer < 0f || delay < other.MineChainTimer)
                                other.MineChainTimer = delay;
                        }
                    }
                }
            }
        }

        private static void StepMineMotion(ref ProjectileState p, float flightTime, ArenaBounds arena)
        {
            if (flightTime <= 0f) return;
            float damp = MathF.Exp(-MathF.Max(0f, p.MineDrag) * flightTime);
            Vec2 newVel = p.Velocity * damp;
            p.Position = p.Position + (p.Velocity + newVel) * (0.5f * flightTime);
            p.Velocity = newVel;
            p.Speed = newVel.Length;
            p.MineSpinAngle += p.MineSpinRate * damp * flightTime;
        }

        private static void StepRocketMotion(ref ProjectileState p, float flightTime, ArenaBounds arena)
        {
            if (p.LinearFlight)
            {
                if (flightTime <= 0f) return;
                Vec2 step = p.Velocity * flightTime;
                p.Position = p.Position + step;
                p.Distance += step.Length;
                return;
            }

            float t = p.Lifetime > 0f ? MathUtil.Clamp(p.Age / p.Lifetime, 0f, 1f) : 1f;
            float fwd = t * t;
            float arc = MathF.Sin(MathF.PI * t);
            Vec2 nextPos = Vec2.Lerp(p.StartPosition, p.RocketTargetPos, fwd) + p.RocketBend * arc;
            Vec2 delta = nextPos - p.Position;
            if (delta.LengthSquared > 1e-6f)
            {
                p.Angle = delta.ToAngle();
                p.Speed = flightTime > 0f ? delta.Length / flightTime : p.Speed;
            }
            p.Position = nextPos;
            p.Distance += delta.Length;
        }

        private static void StepProjectileMotion(ref ProjectileState p, float flightTime, ArenaBounds arena, ITargetQuery targets)
        {
            if (flightTime <= 0f) return;

            if (p.LaunchPhase == 1 || p.LaunchPhase == 2)
            {
                StepHomingLaunch(ref p, flightTime, arena, targets);
                return;
            }

            if (p.Homing && targets != null)
            {
                bool hasTarget = false;
                Vec2 targetPos = Vec2.Zero;
                if (p.HomingMode == "forward_random")
                {
                    if (p.HomingTargetId > 0 && targets.TryGetTargetPosition(p.HomingTargetId, out targetPos, out bool alive) && alive)
                    {
                        hasTarget = true;
                    }
                    else
                    {
                        p.HomingTargetId = 0;
                        p.HasCruiseAngle = false;
                    }
                }
                else
                {
                    if (targets.TryFindNearestTarget(p.Position, 1200f, -1, out int tid, out targetPos))
                    {
                        p.HomingTargetId = tid;
                        hasTarget = true;
                    }
                }

                if (hasTarget)
                {
                    float desired = (targetPos - p.Position).ToAngle();
                    float maxTurn = (p.HomingTurnRate > 0f ? p.HomingTurnRate : 4.0f) * flightTime;
                    SteerToward(ref p, desired, maxTurn);
                }

                Vec2 step = p.Velocity * flightTime;
                p.Position = p.Position + step;
                p.Distance += step.Length;
                return;
            }

            Vec2 linearStep = p.Velocity * flightTime;
            p.Position = p.Position + linearStep;
            p.Distance += linearStep.Length;
        }

        private static void StepHomingLaunch(ref ProjectileState p, float flightTime, ArenaBounds arena, ITargetQuery targets)
        {
            bool hasDesired = false;
            float desiredAngle = p.CruiseAngle;

            if (targets != null && p.HomingTargetId > 0)
            {
                if (targets.TryGetTargetPosition(p.HomingTargetId, out Vec2 tPos, out bool alive) && alive)
                {
                    desiredAngle = (tPos - p.Position).ToAngle();
                    hasDesired = true;
                }
                else
                {
                    p.HomingTargetId = 0;
                    p.HasCruiseAngle = false;
                }
            }
            else if (p.HasCruiseAngle)
            {
                hasDesired = true;
            }

            if (p.LaunchPhase == 1)
            {
                float damp = MathF.Exp(-EjectDrag * flightTime);
                Vec2 nv = p.Velocity * damp;
                Vec2 step = (p.Velocity + nv) * (0.5f * flightTime);
                p.Position = p.Position + step;
                p.Velocity = nv;
                p.Speed = MathF.Max(1e-3f, nv.Length);
                p.Distance += step.Length;

                if (hasDesired)
                {
                    float diff = MathUtil.ShortestAngleDiff(p.FacingAngle, desiredAngle);
                    float maxTurn = FacingTurnRate * flightTime;
                    p.FacingAngle = MathUtil.PositiveMod(p.FacingAngle + MathUtil.Clamp(diff, -maxTurn, maxTurn), MathUtil.Tau);
                }

                p.LaunchAge += flightTime;
                if (p.LaunchAge >= EjectDuration)
                {
                    float dir = p.FacingAngle;
                    float cruise = p.CruiseSpeed > 0f ? p.CruiseSpeed : p.Speed;
                    float spd = MathF.Max(p.Speed, cruise * IgnitionSpeedFrac);
                    Vec2 fwd = Vec2.FromAngle(dir);
                    p.Velocity = fwd * spd;
                    p.Speed = spd;
                    p.Angle = dir;
                    p.FacingAngle = dir;
                    p.LaunchPhase = 2;
                    p.LaunchAge = 0f;
                }
                return;
            }

            // LaunchPhase == 2 (Boost)
            p.LaunchAge += flightTime;
            float targetCruise = p.CruiseSpeed > 0f ? p.CruiseSpeed : p.Speed;
            float accel = targetCruise / BoostAccelTime;
            p.Speed = MathF.Min(targetCruise, p.Speed + accel * flightTime);

            if (hasDesired)
            {
                float turnRate = (p.HomingTurnRate > 0f ? p.HomingTurnRate : 3.2f) * BoostTurnMult;
                SteerToward(ref p, desiredAngle, turnRate * flightTime);
            }
            else
            {
                p.Velocity = Vec2.FromAngle(p.Angle) * p.Speed;
            }

            Vec2 boostStep = p.Velocity * flightTime;
            p.Position = p.Position + boostStep;
            p.Distance += boostStep.Length;

            if (p.LaunchAge >= BoostPhaseDuration)
                p.LaunchPhase = 3;
        }

        private static void SteerToward(ref ProjectileState p, float desiredAngle, float maxTurn)
        {
            float curAngle = p.Velocity.LengthSquared > 1e-6f ? p.Velocity.ToAngle() : p.Angle;
            float diff = MathUtil.ShortestAngleDiff(curAngle, desiredAngle);
            float newAngle = MathUtil.PositiveMod(curAngle + MathUtil.Clamp(diff, -maxTurn, maxTurn), MathUtil.Tau);
            p.Velocity = Vec2.FromAngle(newAngle) * p.Speed;
            p.Angle = newAngle;
        }

        private void DetonateMine(ref ProjectileState p, ITargetQuery targets, TurretState turretEffects, SimEventBuffer events)
        {
            float br = p.BlastRadius > 0f ? p.BlastRadius : 78f;
            if (targets != null)
            {
                bool hitAny = targets.HitArea(p.Position, br, p.Damage);
                if (hitAny && !p.HasRegisteredHit && !p.IsCompanion)
                {
                    p.HasRegisteredHit = true;
                    turretEffects?.RegisterHit();
                }
                if (p.EmpDuration > 0f)
                    targets.ApplyEmpArea(p.Position, br, p.EmpDuration);
                if (p.Intercept != null)
                    targets.DamageShotsArea(p.Position, br, p.Intercept.Damage);
            }
            turretEffects?.AddExplosion(p.Position, br, p.ImpactStyle);
            _mineBlasts.Add((p.Position, br, p.MineChainDelay > 0f ? p.MineChainDelay : 0.08f));
        }

        private bool ProcessPiercingHits(ref ProjectileState p, Vec2 oldPos, ITargetQuery targets, TurretState turretEffects)
        {
            if (targets == null) return false;

            _hitBuffer.Clear();
            targets.FindSegmentHitsAll(oldPos, p.Position, p.HitTargets, _hitBuffer);

            _shotHitBuffer.Clear();
            if (p.Intercept != null)
                targets.FindShotSegmentHits(oldPos, p.Position, p.Intercept.RadiusBonus, p.HitShots, _shotHitBuffer);

            int hi = 0;
            int si = 0;
            while (hi < _hitBuffer.Count || si < _shotHitBuffer.Count)
            {
                bool takeShot = si < _shotHitBuffer.Count &&
                    (hi >= _hitBuffer.Count || _shotHitBuffer[si].T <= _hitBuffer[hi].T);

                if (takeShot)
                {
                    var sh = _shotHitBuffer[si++];
                    p.HitShots ??= new HashSet<int>();
                    p.HitShots.Add(sh.ShotId);
                    targets.DamageShot(sh.ShotId, p.Intercept.Damage, sh.HitPosition);
                    if (p.Intercept.ConsumeOnHit && p.PierceCount < 999999)
                    {
                        p.PierceCount--;
                        if (p.PierceCount < 0) return true;
                    }
                }
                else
                {
                    var h = _hitBuffer[hi++];
                    p.HitTargets ??= new HashSet<int>();
                    p.HitTargets.Add(h.TargetId);
                    targets.DamageTarget(h.TargetId, p.Damage, h.HitPosition);
                    if (!p.HasRegisteredHit && !p.IsCompanion)
                    {
                        p.HasRegisteredHit = true;
                        turretEffects?.RegisterHit();
                    }
                    if (p.EmpDuration > 0f && !h.IsBoss)
                        targets.ApplyEmp(h.TargetId, p.EmpDuration);
                    turretEffects?.AddExplosion(h.HitPosition, 26f, p.ImpactStyle);
                    if (p.PierceCount < 999999)
                    {
                        p.PierceCount--;
                        if (p.PierceCount < 0) return true;
                    }
                }
            }

            return false;
        }
    }
}
