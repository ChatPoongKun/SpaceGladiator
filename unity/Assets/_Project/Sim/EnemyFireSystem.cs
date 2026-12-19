using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public enum EnemyShotKind
    {
        Bullet = 1,
        Laser = 2,
        Curtain = 4,
        Spiral = 5
    }

    public sealed class EnemyShotProfile
    {
        public string Id;
        public float Speed = 440f;
        public float Lifetime = 1.65f;
        public float Radius = 3.5f;
        public float Damage = 60f;
        public float Trail = 15f;
        public float Hp = 1f;
        public bool Destructible = true;
        public bool IsLaser;
        public bool IsOrb;
        public bool Grazable;
        public EnemyShotKind ReplayKind = EnemyShotKind.Bullet;
        public float R = 1f, G = 0.45f, B = 0.23f;
    }

    public struct EnemyShotState
    {
        public int Id;
        public Vec2 Position;
        public Vec2 PrevPosition;
        public Vec2 Velocity;
        public float Age;
        public float Lifetime;
        public float Delay;
        public float Hp;
        public float MaxHp;
        public bool Destructible;
        public bool Harmless;
        public float HarmlessExpireAt;
        public bool Spent;
        public float SlowTimer;
        public float SlowMult;
        public EnemyShotProfile Profile;
        public bool ExplodeOnExpireToPlasma;
    }

    public struct EnemyShotImpact
    {
        public Vec2 Position;
        public float Age;
        public bool Shield;
        public EnemyShotProfile Profile;
    }

    public struct EnemyBurstState
    {
        public string Kind; // "rail", "curtain", "spiral", "ring"
        public int EnemyId;
        public float BaseAngle;
        public int Wave;
        public int Remaining;
        public float Delay;
    }

    /// <summary>
    /// Pooled hostile projectile, staggered burst queue, interception/graze,
    /// and kinetic-barrier collision system matching src/combat/enemy_fire.lua.
    /// </summary>
    public sealed class EnemyFireSystem
    {
        public const int MaxShots = 512;
        public const float ImpactLifetime = 0.24f;
        public const int RailCount = 3;
        public const float RailInterval = 0.055f;
        public const float CurtainWaveInterval = 0.34f;
        public const int SpiralArms = 4;
        public const int SpiralWaves = 5;
        public const float SpiralInterval = 0.15f;
        public const float SpiralStepRad = 18f * (MathUtil.Pi / 180f);
        public const int RingCount = 10;
        public const int RingWaves = 2;
        public const float RingInterval = 0.32f;
        public const float RingSpeed = 225f;

        private readonly int[] _curtainOddDeg = { 0, -18, 18, -36, 36 };
        private readonly int[] _curtainEvenDeg = { -9, 9, -27, 27, -45, 45 };

        private readonly Dictionary<string, EnemyShotProfile> _profiles = new Dictionary<string, EnemyShotProfile>(StringComparer.Ordinal);
        private readonly EnemyShotState[] _shots = new EnemyShotState[MaxShots];
        private readonly List<EnemyBurstState> _bursts = new List<EnemyBurstState>(32);
        private readonly List<EnemyShotImpact> _impacts = new List<EnemyShotImpact>(64);

        private struct ShotContact
        {
            public int ShotIndex;
            public Vec2 HitPos;
            public float At;
            public Vec2 OldPos;
            public float Start;
            public float Step;
            public bool HitBarrier;
        }

        private struct MissileStepEntry
        {
            public int ShotIndex;
            public Vec2 OldPos;
            public float Start;
            public float Step;
        }

        private readonly List<ShotContact> _contactsScratch = new List<ShotContact>(32);
        private readonly List<MissileStepEntry> _missileStepsScratch = new List<MissileStepEntry>(64);
        private readonly List<EnemyShotState> _expiredBossMinesScratch = new List<EnemyShotState>(8);
        private readonly List<int> _harmlessOrderScratch = new List<int>(MaxShots);

        private int _nextShotId = 1;
        public int ShotCount { get; private set; }
        public ReadOnlySpan<EnemyShotState> ActiveShots => new ReadOnlySpan<EnemyShotState>(_shots, 0, ShotCount);
        public IReadOnlyList<EnemyShotImpact> Impacts => _impacts;

        public EnemyFireSystem()
        {
            RegisterDefaultProfiles();
        }

        public void Clear()
        {
            ShotCount = 0;
            _bursts.Clear();
            _impacts.Clear();
        }

        public void SetReplayShots(ReadOnlySpan<EnemyShotState> shots)
        {
            int count = Math.Min(shots.Length, MaxShots);
            for (int i = 0; i < count; i++)
            {
                _shots[i] = shots[i];
            }
            ShotCount = count;
        }

        public EnemyShotProfile GetProfile(string id)
        {
            if (string.IsNullOrEmpty(id)) return _profiles["bullet"];
            return _profiles.TryGetValue(id, out var p) ? p : _profiles["bullet"];
        }

        public void CancelBurstsForEnemy(int enemyId)
        {
            for (int i = _bursts.Count - 1; i >= 0; i--)
            {
                if (_bursts[i].EnemyId == enemyId)
                {
                    _bursts[i] = _bursts[_bursts.Count - 1];
                    _bursts.RemoveAt(_bursts.Count - 1);
                }
            }
        }

        public bool HasActiveBurstForEnemy(int enemyId)
        {
            for (int i = 0; i < _bursts.Count; i++)
            {
                if (_bursts[i].EnemyId == enemyId && _bursts[i].Remaining > 0)
                    return true;
            }
            return false;
        }

        public void SpawnShot(
            Vec2 pos,
            Vec2 velocity,
            string profileId,
            float delay = 0f,
            float? lifetimeOverride = null,
            float? hpOverride = null,
            bool? destructibleOverride = null,
            bool explodeOnExpireToPlasma = false)
        {
            if (ShotCount >= MaxShots) return;
            EnemyShotProfile prof = GetProfile(profileId);
            float hp = hpOverride ?? prof.Hp;
            _shots[ShotCount++] = new EnemyShotState
            {
                Id = _nextShotId++,
                Position = pos,
                PrevPosition = pos,
                Velocity = velocity,
                Age = 0f,
                Lifetime = lifetimeOverride ?? prof.Lifetime,
                Delay = delay,
                Hp = hp,
                MaxHp = hp,
                Destructible = destructibleOverride ?? prof.Destructible,
                Harmless = false,
                SlowMult = 1f,
                Profile = prof,
                ExplodeOnExpireToPlasma = explodeOnExpireToPlasma
            };
        }

        public bool Shoot(
            int enemyId,
            int enemyKind,
            Vec2 enemyPos,
            float enemyRadius,
            float enemyAngle,
            ShipState ship,
            float? angleOverride = null,
            bool single = false,
            string pattern = null,
            SimEventBuffer events = null)
        {
            if (ship == null || ship.IsDestroyed) return false;

            float BearingToShip()
            {
                Vec2 d = ship.Position - enemyPos;
                return d.LengthSquared > 1e-6f ? d.ToAngle() : enemyAngle;
            }

            void Launch(float angle, string profId, float delay, float? spdOverride = null)
            {
                EnemyShotProfile prof = GetProfile(profId);
                Vec2 dir = Vec2.FromAngle(angle);
                Vec2 muzzle = enemyPos + dir * (enemyRadius * 0.7f);
                float spd = spdOverride ?? prof.Speed;
                SpawnShot(muzzle, dir * spd, profId, delay);
            }

            if (enemyKind == 1)
            {
                float a = angleOverride ?? BearingToShip();
                Launch(a, "bullet", 0f);
                events?.Emit(SimEventType.EnemyFired, enemyPos, 1f);
                return false;
            }

            if (enemyKind == 2)
            {
                float a = angleOverride ?? BearingToShip();
                Launch(a, "laser", 0f);
                events?.Emit(SimEventType.EnemyFired, enemyPos, 2f);
                if (single) return false;
                _bursts.Add(new EnemyBurstState
                {
                    Kind = "rail",
                    EnemyId = enemyId,
                    BaseAngle = a,
                    Remaining = RailCount - 1,
                    Delay = RailInterval
                });
                return true;
            }

            if (enemyKind == 3)
            {
                float aim = angleOverride ?? BearingToShip();
                for (int i = 0; i < _curtainOddDeg.Length; i++)
                    Launch(aim + _curtainOddDeg[i] * (MathUtil.Pi / 180f), "curtain", 0f);
                events?.Emit(SimEventType.EnemyFired, enemyPos, 3f);
                _bursts.Add(new EnemyBurstState
                {
                    Kind = "curtain",
                    EnemyId = enemyId,
                    BaseAngle = aim,
                    Wave = 2,
                    Remaining = 2,
                    Delay = CurtainWaveInterval
                });
                return true;
            }

            // Kind 4: SPINNER
            float baseA = angleOverride ?? enemyAngle;
            if (pattern == "ring")
            {
                for (int k = 0; k < RingCount; k++)
                {
                    float a = baseA + k * (MathUtil.Tau / RingCount);
                    Launch(a, "spiral", 0f, RingSpeed);
                }
                events?.Emit(SimEventType.EnemyFired, enemyPos, 4f);
                _bursts.Add(new EnemyBurstState
                {
                    Kind = "ring",
                    EnemyId = enemyId,
                    BaseAngle = baseA + MathUtil.Pi / RingCount,
                    Remaining = RingWaves - 1,
                    Delay = RingInterval
                });
            }
            else
            {
                for (int arm = 0; arm < SpiralArms; arm++)
                {
                    float a = baseA + arm * (MathUtil.Tau / SpiralArms);
                    Launch(a, "spiral", 0f);
                }
                events?.Emit(SimEventType.EnemyFired, enemyPos, 4f);
                _bursts.Add(new EnemyBurstState
                {
                    Kind = "spiral",
                    EnemyId = enemyId,
                    BaseAngle = baseA + SpiralStepRad,
                    Remaining = SpiralWaves - 1,
                    Delay = SpiralInterval
                });
            }
            return true;
        }

        public bool TryFindNearestEnemyShot(Vec2 origin, float maxRadius, out int shotId, out Vec2 shotPos)
        {
            float maxSq = maxRadius * maxRadius;
            float bestSq = float.PositiveInfinity;
            shotId = 0;
            shotPos = Vec2.Zero;
            bool found = false;

            for (int i = 0; i < ShotCount; i++)
            {
                ref readonly var s = ref _shots[i];
                if (s.Spent || s.Harmless || !s.Destructible) continue;
                float dSq = (s.Position - origin).LengthSquared;
                if (dSq <= maxSq && dSq < bestSq)
                {
                    bestSq = dSq;
                    shotId = s.Id;
                    shotPos = s.Position;
                    found = true;
                }
            }
            return found;
        }

        public void FindShotSegmentHits(
            Vec2 start,
            Vec2 end,
            float radiusBonus,
            HashSet<int> excludeSet,
            List<ShotHitInfo> results)
        {
            if (ShotCount == 0) return;
            Vec2 seg = end - start;
            for (int i = 0; i < ShotCount; i++)
            {
                ref readonly var s = ref _shots[i];
                if (s.Spent || s.Harmless || !s.Destructible) continue;
                if (excludeSet != null && excludeSet.Contains(s.Id)) continue;

                Vec2 rx = start - s.PrevPosition;
                Vec2 relV = seg - (s.Position - s.PrevPosition);
                float sr = (s.Profile?.Radius ?? 4f) + radiusBonus;
                if (Collision2D.CircleEntry(rx, relV, sr, out float tHit))
                {
                    results.Add(new ShotHitInfo
                    {
                        ShotId = s.Id,
                        HitPosition = start + seg * tHit,
                        T = tHit
                    });
                }
            }
            results.Sort((a, b) => a.T.CompareTo(b.T));
        }

        public bool DamageShot(int shotId, float damage, Vec2 hitPos)
        {
            for (int i = 0; i < ShotCount; i++)
            {
                ref var s = ref _shots[i];
                if (s.Id != shotId || s.Spent || s.Harmless || !s.Destructible) continue;

                s.Hp -= MathF.Max(0f, damage);
                if (s.Hp <= 0f)
                {
                    s.Hp = 0f;
                    s.Spent = true;
                    _impacts.Add(new EnemyShotImpact
                    {
                        Position = hitPos.LengthSquared > 0f ? hitPos : s.Position,
                        Age = 0f,
                        Shield = true,
                        Profile = s.Profile
                    });
                    _shots[i] = _shots[--ShotCount];
                    return true;
                }
                return false;
            }
            return false;
        }

        public int DamageShotsArea(Vec2 center, float radius, float damage)
        {
            int killed = 0;
            float dmg = MathF.Max(0f, damage);
            for (int i = ShotCount - 1; i >= 0; i--)
            {
                ref var s = ref _shots[i];
                if (s.Spent || s.Harmless || !s.Destructible) continue;
                float limit = radius + (s.Profile?.Radius ?? 4f);
                if ((s.Position - center).LengthSquared <= limit * limit)
                {
                    s.Hp -= dmg;
                    if (s.Hp <= 0f)
                    {
                        _impacts.Add(new EnemyShotImpact
                        {
                            Position = s.Position,
                            Age = 0f,
                            Shield = true,
                            Profile = s.Profile
                        });
                        _shots[i] = _shots[--ShotCount];
                        killed++;
                    }
                }
            }
            return killed;
        }

        public int ApplySlowArea(Vec2 center, float radius, float speedMult, float duration)
        {
            float mult = MathUtil.Clamp(speedMult, 0.05f, 1.0f);
            float dur = MathF.Max(0.05f, duration);
            int affected = 0;
            for (int i = 0; i < ShotCount; i++)
            {
                ref var s = ref _shots[i];
                if (s.Spent || s.Harmless) continue;
                float limit = radius + (s.Profile?.Radius ?? 4f);
                if ((s.Position - center).LengthSquared <= limit * limit)
                {
                    s.SlowTimer = MathF.Max(s.SlowTimer, dur);
                    s.SlowMult = s.SlowMult > 0f && s.SlowMult < 1f ? MathF.Min(s.SlowMult, mult) : mult;
                    affected++;
                }
            }
            return affected;
        }

        public void BeginHarmlessExpiry()
        {
            _bursts.Clear();
            if (ShotCount == 0) return;

            _harmlessOrderScratch.Clear();
            for (int i = 0; i < ShotCount; i++) _harmlessOrderScratch.Add(i);
            _harmlessOrderScratch.Sort((a, b) =>
                (_shots[a].Lifetime - _shots[a].Age).CompareTo(_shots[b].Lifetime - _shots[b].Age));

            float maxSpan = MathF.Min(0.95f, 0.12f + 0.09f * ShotCount);
            for (int k = 0; k < _harmlessOrderScratch.Count; k++)
            {
                int idx = _harmlessOrderScratch[k];
                float frac = ShotCount > 1 ? (k / (float)(ShotCount - 1)) : 0f;
                float delay = 0.12f + frac * MathF.Max(0f, maxSpan - 0.12f);
                _shots[idx].Harmless = true;
                _shots[idx].HarmlessExpireAt = MathF.Min(_shots[idx].Lifetime, _shots[idx].Age + delay);
                _shots[idx].Delay = 0f;
            }
        }

        public void UpdateHarmless(float dt)
        {
            if (dt <= 0f) return;
            StepImpacts(dt);

            for (int i = ShotCount - 1; i >= 0; i--)
            {
                ref var s = ref _shots[i];
                s.PrevPosition = s.Position;
                float expireAt = s.HarmlessExpireAt > 0f ? s.HarmlessExpireAt : s.Lifetime;
                float step = MathF.Min(dt, MathF.Max(0f, expireAt - s.Age));
                if (step > 0f)
                    MoveShot(ref s, step);

                if (s.Age >= expireAt - 1e-6f)
                {
                    _impacts.Add(new EnemyShotImpact
                    {
                        Position = s.Position,
                        Age = 0f,
                        Shield = true,
                        Profile = s.Profile
                    });
                    _shots[i] = _shots[--ShotCount];
                }
            }
        }

        public void Update(
            float dt,
            ShipState ship,
            EnemySystem enemies,
            GladiatorScoreSystem gladiator,
            CompanionSystem companions,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            if (dt <= 0f) return;
            gladiator?.SyncPlayerDamage(ship);

            for (int i = 0; i < ShotCount; i++)
                _shots[i].PrevPosition = _shots[i].Position;

            StepImpacts(dt);
            StepBursts(dt, ship, enemies, events);

            if (ShotCount == 0 || ship == null)
            {
                gladiator?.AdvanceMissileSituation(dt, ship, false, events);
                return;
            }

            Vec2 shipStart = ship.PrevPosition;
            Vec2 shipDelta = arena.WrappedDelta(shipStart, ship.Position);
            Vec2 shipMotionVel = shipDelta / dt;

            float elapsed = 0f;
            const float stepCap = 1f / 60f;
            while (elapsed < dt - 1e-7f && ShotCount > 0)
            {
                float finish = MathF.Min(dt, elapsed + stepCap);
                StepShotsSub(ship, shipStart, shipMotionVel, elapsed, finish, gladiator, companions, arena, rng, events);
                elapsed = finish;
            }

            if (gladiator != null && elapsed < dt - 1e-7f)
                gladiator.AdvanceMissileSituation(dt - elapsed, ship, false, events);

            for (int i = 0; i < ShotCount; i++)
                _shots[i].Delay = 0f;
        }

        private void StepImpacts(float dt)
        {
            for (int i = _impacts.Count - 1; i >= 0; i--)
            {
                var imp = _impacts[i];
                imp.Age += dt;
                if (imp.Age >= ImpactLifetime)
                {
                    _impacts[i] = _impacts[_impacts.Count - 1];
                    _impacts.RemoveAt(_impacts.Count - 1);
                }
                else
                {
                    _impacts[i] = imp;
                }
            }
        }

        private void StepBursts(float dt, ShipState ship, EnemySystem enemies, SimEventBuffer events)
        {
            bool shipDead = ship == null || ship.IsDestroyed;
            for (int i = _bursts.Count - 1; i >= 0; i--)
            {
                var b = _bursts[i];
                Vec2 pos = Vec2.Zero;
                float radius = 16f;
                bool cancelled = shipDead || enemies == null || !enemies.TryGetEnemyPose(b.EnemyId, out pos, out radius, out _);
                if (!cancelled)
                {
                    while (b.Remaining > 0 && b.Delay <= dt + 1e-6f)
                    {
                        float shotDelay = MathF.Min(dt, MathF.Max(0f, b.Delay));
                        if (b.Kind == "rail")
                        {
                            LaunchAngle(pos, radius, b.BaseAngle, "laser", shotDelay);
                            b.Remaining--;
                            b.Delay += RailInterval;
                        }
                        else if (b.Kind == "curtain")
                        {
                            int[] angles = (b.Wave % 2 == 0) ? _curtainEvenDeg : _curtainOddDeg;
                            for (int k = 0; k < angles.Length; k++)
                                LaunchAngle(pos, radius, b.BaseAngle + angles[k] * (MathUtil.Pi / 180f), "curtain", shotDelay);
                            b.Wave++;
                            b.Remaining--;
                            b.Delay += CurtainWaveInterval;
                        }
                        else if (b.Kind == "spiral")
                        {
                            for (int arm = 0; arm < SpiralArms; arm++)
                                LaunchAngle(pos, radius, b.BaseAngle + arm * (MathUtil.Tau / SpiralArms), "spiral", shotDelay);
                            b.BaseAngle += SpiralStepRad;
                            b.Remaining--;
                            b.Delay += SpiralInterval;
                        }
                        else if (b.Kind == "ring")
                        {
                            for (int k = 0; k < RingCount; k++)
                                LaunchAngle(pos, radius, b.BaseAngle + k * (MathUtil.Tau / RingCount), "spiral", shotDelay, RingSpeed);
                            b.BaseAngle += MathUtil.Pi / RingCount;
                            b.Remaining--;
                            b.Delay += RingInterval;
                        }
                        else
                        {
                            b.Remaining = 0;
                        }
                        events?.Emit(SimEventType.EnemyFired, pos, 0f);
                    }
                    b.Delay -= dt;
                }

                if (cancelled || b.Remaining <= 0)
                {
                    _bursts[i] = _bursts[_bursts.Count - 1];
                    _bursts.RemoveAt(_bursts.Count - 1);
                }
                else
                {
                    _bursts[i] = b;
                }
            }

            void LaunchAngle(Vec2 ePos, float eRad, float angle, string profId, float delay, float? spdOverride = null)
            {
                EnemyShotProfile prof = GetProfile(profId);
                Vec2 dir = Vec2.FromAngle(angle);
                Vec2 muzzle = ePos + dir * (eRad * 0.7f);
                SpawnShot(muzzle, dir * (spdOverride ?? prof.Speed), profId, delay);
            }
        }

        private void StepShotsSub(
            ShipState ship,
            Vec2 shipStart,
            Vec2 shipMotionVel,
            float elapsed,
            float finish,
            GladiatorScoreSystem gladiator,
            CompanionSystem companions,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            _contactsScratch.Clear();
            _missileStepsScratch.Clear();
            float hitRadius = ship.HitRadius;

            for (int i = 0; i < ShotCount; i++)
            {
                ref var s = ref _shots[i];
                float start = MathF.Max(elapsed, s.Delay);
                float step = MathF.Min(finish - start, s.Lifetime - s.Age);
                if (step <= 0f || s.Spent) continue;

                Vec2 oldPos = s.Position;
                MoveShot(ref s, step);

                // 1. Evaluate companion (drone / decoy) hit time vs player hit time (earliest wins)
                float compAt = float.PositiveInfinity;
                bool compIsDrone = false;
                int compIdx = -1;
                if (!s.Harmless && companions != null)
                {
                    if (CheckCompanionHit(companions, oldPos, s.Position, s.Profile?.Radius ?? 4f, out float bestCompT, out bool isDrone, out int cIdx))
                    {
                        compAt = start + step * bestCompT;
                        compIsDrone = isDrone;
                        compIdx = cIdx;
                    }
                }

                // 2. Evaluate player hit (including outer +18px kinetic barrier front arc)
                bool playerHit = false;
                Vec2 playerHitP = default;
                float playerAt = float.PositiveInfinity;
                bool playerHitBarrier = false;
                if (!ship.IsDestroyed && !ship.IsInvulnerable)
                {
                    playerHit = TryPlayerHit(ref s, ship, shipStart, shipMotionVel, oldPos, start, step, hitRadius, arena,
                        out playerHitP, out playerAt, out playerHitBarrier);
                }

                if (compIdx >= 0 && compAt <= playerAt)
                {
                    float bestCompT = (compAt - start) / MathF.Max(1e-6f, step);
                    Vec2 hitPos = oldPos + (s.Position - oldPos) * bestCompT;
                    if (compIsDrone)
                        companions.DamageDrone(companions.Drones[compIdx], s.Profile?.Damage ?? 60f);
                    else
                        companions.DamageDecoy(companions.Decoys[compIdx], s.Profile?.Damage ?? 60f);
                    _impacts.Add(new EnemyShotImpact { Position = hitPos, Age = 0f, Shield = false, Profile = s.Profile });
                    s.Spent = true;
                    continue;
                }

                if (playerHit)
                {
                    _contactsScratch.Add(new ShotContact
                    {
                        ShotIndex = i,
                        HitPos = playerHitP,
                        At = playerAt,
                        OldPos = oldPos,
                        Start = start,
                        Step = step,
                        HitBarrier = playerHitBarrier
                    });
                }

                if (gladiator != null && !ship.IsDestroyed && !ship.IsInvulnerable && (s.Profile?.Grazable ?? false))
                {
                    _missileStepsScratch.Add(new MissileStepEntry
                    {
                        ShotIndex = i,
                        OldPos = oldPos,
                        Start = start,
                        Step = step
                    });
                }
            }

            // Process player contacts ordered earliest -> latest, re-evaluating remaining contacts if shield breaks mid-step
            while (_contactsScratch.Count > 0 && !ship.IsDestroyed && !ship.IsInvulnerable)
            {
                int first = 0;
                for (int k = 1; k < _contactsScratch.Count; k++)
                {
                    if (_contactsScratch[k].At < _contactsScratch[first].At) first = k;
                }

                ShotContact hit = _contactsScratch[first];
                _contactsScratch.RemoveAt(first);
                ref var s = ref _shots[hit.ShotIndex];

                if (!s.Harmless && ship.TryEvadeProjectile(rng, events))
                {
                    s.Harmless = true;
                }
                else
                {
                    bool hadShield = ship.HasShield;
                    bool shieldUp = hit.HitBarrier || hadShield;
                    _impacts.Add(new EnemyShotImpact { Position = hit.HitPos, Age = 0f, Shield = shieldUp, Profile = s.Profile });
                    Vec2 shipAtPos = arena.Wrap(shipStart + shipMotionVel * hit.At);
                    Vec2 knock = arena.WrappedDelta(hit.HitPos, shipAtPos);
                    if (knock.LengthSquared < 1e-4f)
                        knock = s.Velocity;
                    ShipPhysics.TakeDamage(ship, s.Profile?.Damage ?? 60f, knock, 1f, events);
                    gladiator?.SyncPlayerDamage(ship);
                    s.Spent = true;

                    if (hadShield && !ship.HasShield && _contactsScratch.Count > 0)
                    {
                        float newHitR = ship.HitRadius;
                        for (int k = _contactsScratch.Count - 1; k >= 0; k--)
                        {
                            var rem = _contactsScratch[k];
                            ref var rs = ref _shots[rem.ShotIndex];
                            if (TryPlayerHit(ref rs, ship, shipStart, shipMotionVel, rem.OldPos, rem.Start, rem.Step, newHitR, arena,
                                out Vec2 np, out float nat, out bool nbar))
                            {
                                rem.HitPos = np;
                                rem.At = nat;
                                rem.HitBarrier = nbar;
                                _contactsScratch[k] = rem;
                            }
                            else
                            {
                                _contactsScratch.RemoveAt(k);
                            }
                        }
                    }
                }
            }

            // Near-miss graze check
            bool missileThreatened = false;
            if (gladiator != null && !ship.IsDestroyed && !ship.IsInvulnerable)
            {
                for (int m = 0; m < _missileStepsScratch.Count; m++)
                {
                    var entry = _missileStepsScratch[m];
                    ref readonly var s = ref _shots[entry.ShotIndex];
                    if (s.Spent) continue;

                    if (TryPlayerRelativeSegment(s.Position, shipStart, shipMotionVel, entry.OldPos, entry.Start, entry.Step, arena,
                        out Vec2 rx, out Vec2 relV, out float spanStart, out float span))
                    {
                        float minDist = Collision2D.ClosestDistance(rx, relV, out float minT);
                        float clearance = minDist - (hitRadius + (s.Profile?.Radius ?? 4f));
                        if (clearance > 0f && clearance <= GladiatorScoreSystem.MissileMargin)
                        {
                            float spanStep = entry.Step * span;
                            float relSpd = spanStep > 1e-5f ? (relV.Length / spanStep) : 0f;
                            float at = spanStart + spanStep * minT;
                            Vec2 shipAt = arena.Wrap(shipStart + shipMotionVel * at);
                            Vec2 grazePos = shipAt + (rx + relV * minT) * 0.5f;
                            if (gladiator.ObserveMissileThreat(clearance, relSpd, grazePos, "BULLET GRAZE"))
                                missileThreatened = true;
                        }
                    }
                }
            }

            // Remove expired or spent shots + spawn mine radial burst if flagged
            _expiredBossMinesScratch.Clear();
            for (int i = ShotCount - 1; i >= 0; i--)
            {
                ref readonly var s = ref _shots[i];
                if (s.Spent || s.Age >= s.Lifetime - 1e-6f)
                {
                    if (!s.Spent && !s.Harmless && s.ExplodeOnExpireToPlasma)
                        _expiredBossMinesScratch.Add(s);
                    _shots[i] = _shots[--ShotCount];
                }
            }

            for (int i = 0; i < _expiredBossMinesScratch.Count; i++)
            {
                Vec2 mPos = _expiredBossMinesScratch[i].Position;
                for (int k = 0; k < 8; k++)
                {
                    float a = (k / 8f) * MathUtil.Tau;
                    SpawnShot(mPos, Vec2.FromAngle(a) * 235f, "boss_plasma");
                }
            }

            gladiator?.AdvanceMissileSituation(finish - elapsed, ship, missileThreatened, events);
        }

        private static bool CheckCompanionHit(
            CompanionSystem companions,
            Vec2 start,
            Vec2 end,
            float shotRadius,
            out float bestT,
            out bool isDrone,
            out int index)
        {
            bestT = float.PositiveInfinity;
            isDrone = false;
            index = -1;
            Vec2 seg = end - start;

            var drones = companions.Drones;
            for (int i = 0; i < drones.Count; i++)
            {
                var d = drones[i];
                if (d.Dead || d.Armor <= 0f) continue;
                if (Collision2D.CircleEntry(start - d.Position, seg, d.Radius + shotRadius, out float thit) && thit < bestT)
                {
                    bestT = thit;
                    isDrone = true;
                    index = i;
                }
            }

            var decoys = companions.Decoys;
            for (int i = 0; i < decoys.Count; i++)
            {
                var dec = decoys[i];
                if (dec.IsDestroyed) continue;
                if (Collision2D.CircleEntry(start - dec.Position, seg, dec.Radius + shotRadius, out float thit) && thit < bestT)
                {
                    bestT = thit;
                    isDrone = false;
                    index = i;
                }
            }

            return index >= 0;
        }

        private static bool TryPlayerRelativeSegment(
            Vec2 shotPos,
            Vec2 shipStart,
            Vec2 shipMotionVel,
            Vec2 oldPos,
            float elapsed,
            float step,
            ArenaBounds arena,
            out Vec2 rx,
            out Vec2 vx,
            out float startTime,
            out float span)
        {
            Vec2 d = shotPos - oldPos;
            Collision2D.RectangleInterval(oldPos, d, arena.Width, arena.Height, out float near, out float far);
            float entry = MathF.Max(0f, near);
            float leave = MathF.Min(1f, far);
            if (entry > leave)
            {
                rx = default;
                vx = default;
                startTime = 0f;
                span = 0f;
                return false;
            }

            startTime = elapsed + step * entry;
            span = leave - entry;
            Vec2 p = oldPos + d * entry;
            float rxRaw = p.X - shipStart.X - shipMotionVel.X * startTime;
            float ryRaw = p.Y - shipStart.Y - shipMotionVel.Y * startTime;
            float vxVal = (d.X - shipMotionVel.X * step) * span;
            float vyVal = (d.Y - shipMotionVel.Y * step) * span;

            rx = new Vec2(
                rxRaw - MathF.Floor((rxRaw + vxVal * 0.5f) / arena.Width + 0.5f) * arena.Width,
                ryRaw - MathF.Floor((ryRaw + vyVal * 0.5f) / arena.Height + 0.5f) * arena.Height);
            vx = new Vec2(vxVal, vyVal);
            return true;
        }

        private static bool TryPlayerHit(
            ref EnemyShotState s,
            ShipState ship,
            Vec2 shipStart,
            Vec2 shipMotionVel,
            Vec2 oldPos,
            float elapsed,
            float step,
            float hitRadius,
            ArenaBounds arena,
            out Vec2 hitPos,
            out float atTime,
            out bool hitBarrier)
        {
            hitBarrier = false;
            if (!TryPlayerRelativeSegment(s.Position, shipStart, shipMotionVel, oldPos, elapsed, step, arena,
                out Vec2 rx, out Vec2 relV, out float startTime, out float span))
            {
                hitPos = default;
                atTime = 0f;
                return false;
            }

            float sr = s.Profile?.Radius ?? 4f;
            Vec2 d = s.Position - oldPos;
            float entry = (startTime - elapsed) / MathF.Max(1e-6f, step);

            // Check outer +18px kinetic barrier arc first (only inward approaching hits inside front arc)
            if (ship != null && ship.TryGetKineticBarrierGeom(out float barrierR, out _, out _))
            {
                if (Collision2D.CircleEntry(rx, relV, barrierR + sr, out float bHit))
                {
                    Vec2 relAtHit = rx + relV * bHit;
                    float dotInward = Vec2.Dot(relAtHit, relV);
                    if (dotInward < 0f && ship.IsPointInKineticBarrierArc(relAtHit))
                    {
                        hitPos = oldPos + d * (entry + span * bHit);
                        atTime = startTime + step * span * bHit;
                        hitBarrier = true;
                        return true;
                    }
                }
            }

            if (Collision2D.CircleEntry(rx, relV, hitRadius + sr, out float tHit))
            {
                hitPos = oldPos + d * (entry + span * tHit);
                atTime = startTime + step * span * tHit;
                return true;
            }

            hitPos = default;
            atTime = 0f;
            return false;
        }

        private static void MoveShot(ref EnemyShotState s, float step)
        {
            s.Age += step;
            float mult = 1f;
            if (s.SlowTimer > 0f)
            {
                mult = s.SlowMult;
                s.SlowTimer = MathF.Max(0f, s.SlowTimer - step);
                if (s.SlowTimer <= 1e-6f)
                {
                    s.SlowTimer = 0f;
                    s.SlowMult = 1f;
                }
            }
            s.Position += s.Velocity * (step * mult);
        }

        private void RegisterDefaultProfiles()
        {
            _profiles["bullet"] = new EnemyShotProfile
            {
                Id = "bullet", Speed = 440f, Lifetime = 1.65f, Radius = 3.5f, Damage = 60f, Trail = 15f,
                ReplayKind = EnemyShotKind.Bullet, R = 1f, G = 0.45f, B = 0.23f
            };
            _profiles["laser"] = new EnemyShotProfile
            {
                Id = "laser", Speed = 1150f, Lifetime = 0.95f, Radius = 4.5f, Damage = 140f, Trail = 56f,
                IsLaser = true, Grazable = true, ReplayKind = EnemyShotKind.Laser, R = 1f, G = 0.24f, B = 0.65f
            };
            _profiles["curtain"] = new EnemyShotProfile
            {
                Id = "curtain", Speed = 255f, Lifetime = 3.8f, Radius = 5.0f, Damage = 70f, Trail = 10f,
                IsOrb = true, Grazable = true, ReplayKind = EnemyShotKind.Curtain, R = 1.0f, G = 0.78f, B = 0.24f
            };
            _profiles["spiral"] = new EnemyShotProfile
            {
                Id = "spiral", Speed = 210f, Lifetime = 4.2f, Radius = 5.0f, Damage = 60f, Trail = 10f,
                IsOrb = true, Grazable = true, ReplayKind = EnemyShotKind.Spiral, R = 0.82f, G = 0.34f, B = 1.0f
            };
            _profiles["boss_rail"] = new EnemyShotProfile
            {
                Id = "boss_rail", Speed = 920f, Lifetime = 1.6f, Radius = 5.5f, Damage = 130f, Trail = 64f,
                IsLaser = true, Grazable = true, ReplayKind = EnemyShotKind.Laser, R = 1.0f, G = 0.34f, B = 0.24f
            };
            _profiles["boss_plasma"] = new EnemyShotProfile
            {
                Id = "boss_plasma", Speed = 275f, Lifetime = 4.6f, Radius = 6.5f, Damage = 85f, Trail = 14f,
                IsOrb = true, Grazable = true, ReplayKind = EnemyShotKind.Curtain, R = 1.0f, G = 0.72f, B = 0.20f
            };
            _profiles["boss_mine"] = new EnemyShotProfile
            {
                Id = "boss_mine", Speed = 115f, Lifetime = 2.6f, Radius = 9.5f, Damage = 110f, Trail = 8f,
                IsOrb = true, Grazable = true, ReplayKind = EnemyShotKind.Curtain, R = 1.0f, G = 0.48f, B = 0.18f
            };
            _profiles["boss_void"] = new EnemyShotProfile
            {
                Id = "boss_void", Speed = 245f, Lifetime = 4.8f, Radius = 6.0f, Damage = 75f, Trail = 12f,
                IsOrb = true, Grazable = true, ReplayKind = EnemyShotKind.Spiral, R = 0.76f, G = 0.36f, B = 1.0f
            };
            _profiles["boss_prism"] = new EnemyShotProfile
            {
                Id = "boss_prism", Speed = 340f, Lifetime = 4.4f, Radius = 5.5f, Damage = 80f, Trail = 18f,
                IsOrb = true, Grazable = true, ReplayKind = EnemyShotKind.Curtain, R = 0.22f, G = 0.96f, B = 0.78f
            };
        }
    }
}
