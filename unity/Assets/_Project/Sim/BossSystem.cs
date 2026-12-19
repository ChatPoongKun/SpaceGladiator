using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public sealed class BossPartInfo
    {
        public string Id;
        public string Label;
        public float Hp;
        public float MaxHp;
        public bool Destroyed;
    }

    public sealed class BossHudState
    {
        public string Id;
        public string Name;
        public string Subtitle;
        public string StateLabel;
        public float R, G, B;
        public float Hp;
        public float MaxHp;
        public float[] PhaseMarkers;
        public string GimmickType;
        public string Mode;
        public bool Overdrive;
        public bool Shielded;
        public float CoreDamageMult;
        public readonly List<BossPartInfo> Parts = new List<BossPartInfo>(8);
    }

    public sealed class BossCollider
    {
        public int IntId;
        public string Id;
        public Vec2 Position;
        public Vec2 PrevPosition;
        public Vec2 Velocity;
        public float Radius = 24f;
        public float Mass = 50f;
        public bool Tangible = true;
        public bool Hittable = true;
        public float DamageMult = 1f;
        public bool AllowContact = true;
        public bool TrackNearMiss = true;
        public bool IsCore;
        public bool HasSubPart;
        public bool SubPartDestroyed;
        public object SubPartRef;
        public string Label;
    }

    public sealed class BossBeamState
    {
        public string Id;
        public Vec2 Start;
        public Vec2 End;
        public float Width = 16f;
        public float Damage = 140f;
        public string State = "telegraph"; // "telegraph" or "active"
        public float Progress;
        public float HitCooldown;
        public float? Ttl;
        public float R = 1f, G = 0.74f, B = 0.22f;
    }

    public sealed class BossPortalState
    {
        public Vec2 Position;
        public float Radius = 48f;
        public float Open = 1f;
        public float Spin = 3.5f;
        public float R = 0.76f, G = 0.34f, B = 1f;
        public float CoreR = 0.44f, CoreG = 0.94f, CoreB = 1f;
    }

    public interface IBossEntity
    {
        string Id { get; }
        string Name { get; }
        string Subtitle { get; }
        Vec2 Position { get; }
        float CombatPower { get; }
        float DeathRadius { get; }
        float AccentR { get; }
        float AccentG { get; }
        float AccentB { get; }
        bool Dead { get; set; }
        bool IsEnterPhase { get; }
        float EmpTimer { get; set; }
        IReadOnlyList<BossCollider> GetColliders();
        bool ApplyDamage(BossCollider collider, float amount, Vec2 hitPos, BossSystem bosses, out bool killed);
        void Update(float dt, ShipState ship, Vec2 aggroTargetPos, BossSystem bosses, ArenaBounds arena, SimEventBuffer events);
        BossHudState GetHudState();
    }

    /// <summary>
    /// Lifecycle, collider routing, beam collision, and death sequence manager
    /// for Dreadnought, Ouroboros, and Citadel matching src/combat/bosses/init.lua.
    /// </summary>
    public sealed class BossSystem
    {
        public static readonly string[] Order = { "dreadnought", "ouroboros", "citadel" };
        public const float DeathDuration = 1.35f;

        private readonly Dictionary<string, int> _killsById = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, float> _contactCooldowns = new Dictionary<string, float>(StringComparer.Ordinal);
        private readonly Dictionary<string, float> _hitFlashes = new Dictionary<string, float>(StringComparer.Ordinal);
        private readonly Dictionary<string, NearMissTracker> _nearMissTrackers = new Dictionary<string, NearMissTracker>(StringComparer.Ordinal);
        private readonly List<string> _expiredKeyScratch = new List<string>(16);

        private readonly List<(BossCollider Col, Vec2 Pos)> _partHitScratch = new List<(BossCollider, Vec2)>(8);
        private readonly Dictionary<int, float> _companionBeamCooldowns = new Dictionary<int, float>(8);

        public EnemySystem Enemies { get; }
        public IBossEntity Active { get; private set; }
        public int Kills { get; private set; }
        public float DeathTimer { get; private set; }
        public float DeathEmitAccum { get; private set; }
        public Vec2 DeathPos { get; private set; }
        public float DeathRadius { get; private set; } = 180f;
        public float DeathR { get; private set; } = 1f;
        public float DeathG { get; private set; } = 0.72f;
        public float DeathB { get; private set; } = 0.28f;

        public List<BossBeamState> Beams { get; } = new List<BossBeamState>(12);
        public List<BossPortalState> Portals { get; } = new List<BossPortalState>(8);

        public BossSystem(EnemySystem enemies)
        {
            Enemies = enemies;
        }

        public static string ResolveId(int oneBasedIndex)
        {
            int idx = Math.Max(1, oneBasedIndex);
            return Order[(idx - 1) % Order.Length];
        }

        public static string ResolveId(string idOrIndex)
        {
            if (int.TryParse(idOrIndex, out int num))
                return ResolveId(num);
            if (!string.IsNullOrEmpty(idOrIndex))
            {
                for (int i = 0; i < Order.Length; i++)
                {
                    if (string.Equals(Order[i], idOrIndex, StringComparison.OrdinalIgnoreCase))
                        return Order[i];
                }
            }
            return Order[0];
        }

        public static int ComputeStableColliderIntId(string colliderId)
        {
            unchecked
            {
                uint hash = 2166136261u;
                for (int i = 0; i < colliderId.Length; i++)
                {
                    hash ^= colliderId[i];
                    hash *= 16777619u;
                }
                return 1_000_000 + (int)(hash & 0x0FFFFFFFu);
            }
        }

        public void Clear()
        {
            Active = null;
            DeathTimer = 0f;
            DeathEmitAccum = 0f;
            Beams.Clear();
            Portals.Clear();
            _contactCooldowns.Clear();
            _hitFlashes.Clear();
            _nearMissTrackers.Clear();
            _companionBeamCooldowns.Clear();
        }

        public void SetReplayState(IBossEntity replayBoss, IReadOnlyList<BossBeamState> beams, IReadOnlyList<BossPortalState> portals)
        {
            Active = replayBoss;
            Beams.Clear();
            if (beams != null)
            {
                for (int i = 0; i < beams.Count; i++) Beams.Add(beams[i]);
            }
            Portals.Clear();
            if (portals != null)
            {
                for (int i = 0; i < portals.Count; i++) Portals.Add(portals[i]);
            }
        }

        public void ResetRun()
        {
            Clear();
            Kills = 0;
            _killsById.Clear();
        }

        public int GetKillsFor(string bossId)
        {
            return !string.IsNullOrEmpty(bossId) && _killsById.TryGetValue(bossId, out int c) ? c : 0;
        }

        public bool HasActiveBoss => Active != null && !Active.Dead;

        public bool IsDefeatedAndSettled => Active == null && DeathTimer <= 0f;

        public IBossEntity Spawn(string idOrIndex, int stageNumber, ArenaBounds arena, Xoshiro128StarStar rng, float? hpScaleOverride = null, SimEventBuffer events = null)
        {
            string bossId = ResolveId(idOrIndex);
            Clear();

            int loopIdx = Math.Max(0, (Math.Max(1, stageNumber) - 1) / (Order.Length * 3));
            float hpScale = hpScaleOverride ?? (1f + 0.25f * loopIdx);
            arena ??= new ArenaBounds(ArenaBounds.BossScale);

            IBossEntity boss = bossId switch
            {
                "ouroboros" => new BossOuroboros(hpScale, arena, rng),
                "citadel" => new BossCitadel(hpScale, arena, rng),
                _ => new BossDreadnought(hpScale, arena, rng)
            };

            Active = boss;
            events?.Emit(SimEventType.BossSpawned, boss.Position, stageNumber);
            return boss;
        }

        public void TriggerHitFlash(string colliderId, float duration = 0.09f)
        {
            if (string.IsNullOrEmpty(colliderId)) return;
            float prev = _hitFlashes.TryGetValue(colliderId, out float f) ? f : 0f;
            _hitFlashes[colliderId] = MathF.Max(prev, duration);
        }

        public float GetHitFlash(string colliderId)
        {
            return !string.IsNullOrEmpty(colliderId) && _hitFlashes.TryGetValue(colliderId, out float f) ? f : 0f;
        }

        public void EmitBurst(Vec2 pos, float maxRadius, float r, float g, float b, int particleCount = 18, float duration = 0.36f)
        {
            Enemies?.SpawnCustomBurst(pos, maxRadius, r, g, b, particleCount, duration);
        }

        public bool ApplyDamage(BossCollider collider, float amount, Vec2 hitPos, SimEventBuffer events = null)
        {
            if (!HasActiveBoss || collider == null) return false;
            bool damaged = Active.ApplyDamage(collider, amount, hitPos, this, out bool killed);
            if (damaged)
                TriggerHitFlash(collider.Id, 0.09f);
            if (killed && !Active.Dead)
                OnBossDefeated(Active, events);
            return damaged;
        }

        public bool DamageByColliderIntId(int intId, float amount, Vec2 hitPos, SimEventBuffer events = null)
        {
            if (!HasActiveBoss) return false;
            var cols = Active.GetColliders();
            for (int i = 0; i < cols.Count; i++)
            {
                if (cols[i].IntId == intId)
                    return ApplyDamage(cols[i], amount, hitPos, events);
            }
            return false;
        }

        public bool TryFindSegmentHit(Vec2 start, Vec2 end, int excludeTargetId, out TargetHitInfo hit)
        {
            hit = default;
            if (!HasActiveBoss) return false;

            Vec2 seg = end - start;
            float bestT = float.PositiveInfinity;
            bool found = false;
            var cols = Active.GetColliders();

            for (int i = 0; i < cols.Count; i++)
            {
                var c = cols[i];
                if (!c.Hittable || c.IntId == excludeTargetId) continue;
                Vec2 rx = start - c.PrevPosition;
                Vec2 relV = seg - (c.Position - c.PrevPosition);
                if (Collision2D.CircleEntry(rx, relV, c.Radius + 2f, out float thit) && thit < bestT)
                {
                    bestT = thit;
                    hit = new TargetHitInfo
                    {
                        TargetId = c.IntId,
                        HitPosition = start + seg * thit,
                        T = thit,
                        IsBoss = true
                    };
                    found = true;
                }
            }
            return found;
        }

        public void FindSegmentHitsAll(Vec2 start, Vec2 end, HashSet<int> alreadyHit, List<TargetHitInfo> results)
        {
            if (!HasActiveBoss) return;
            Vec2 seg = end - start;
            var cols = Active.GetColliders();
            for (int i = 0; i < cols.Count; i++)
            {
                var c = cols[i];
                if (!c.Hittable) continue;
                if (alreadyHit != null && alreadyHit.Contains(c.IntId)) continue;
                Vec2 rx = start - c.PrevPosition;
                Vec2 relV = seg - (c.Position - c.PrevPosition);
                if (Collision2D.CircleEntry(rx, relV, c.Radius + 2f, out float thit))
                {
                    results.Add(new TargetHitInfo
                    {
                        TargetId = c.IntId,
                        HitPosition = start + seg * thit,
                        T = thit,
                        IsBoss = true
                    });
                }
            }
        }

        public bool HitArea(Vec2 center, float radius, float damage, SimEventBuffer events = null)
        {
            if (!HasActiveBoss) return false;
            var cols = Active.GetColliders();
            _partHitScratch.Clear();
            BossCollider bestShared = null;
            Vec2 bestSharedPos = Vec2.Zero;
            float bestSharedScore = float.NegativeInfinity;

            for (int i = 0; i < cols.Count; i++)
            {
                var c = cols[i];
                if (!c.Hittable) continue;
                float rSum = radius + c.Radius;
                if ((c.Position - center).LengthSquared <= rSum * rSum)
                {
                    if (c.HasSubPart && !c.SubPartDestroyed)
                    {
                        _partHitScratch.Add((c, c.Position));
                    }
                    else if (c.DamageMult > bestSharedScore)
                    {
                        bestSharedScore = c.DamageMult;
                        bestShared = c;
                        bestSharedPos = c.Position;
                    }
                }
            }

            bool hitAny = false;
            for (int i = 0; i < _partHitScratch.Count; i++)
            {
                var (col, pos) = _partHitScratch[i];
                if (ApplyDamage(col, damage, pos, events)) hitAny = true;
                if (Active == null || Active.Dead) return true;
            }
            if (bestShared != null && Active != null && !Active.Dead)
            {
                if (ApplyDamage(bestShared, damage, bestSharedPos, events)) hitAny = true;
            }
            return hitAny;
        }

        public bool ApplyEmpArea(Vec2 center, float radius, float duration)
        {
            if (!HasActiveBoss || Active.IsEnterPhase || duration <= 0f) return false;
            var cols = Active.GetColliders();
            for (int i = 0; i < cols.Count; i++)
            {
                var c = cols[i];
                if (!c.Hittable) continue;
                float rSum = radius + c.Radius;
                if ((c.Position - center).LengthSquared <= rSum * rSum)
                {
                    Active.EmpTimer = MathF.Max(Active.EmpTimer, duration);
                    return true;
                }
            }
            return false;
        }

        public bool TryFindNearestCollider(Vec2 origin, float maxRange, int excludeIntId, out int intId, out Vec2 pos)
        {
            intId = 0;
            pos = Vec2.Zero;
            if (!HasActiveBoss) return false;
            float maxSq = maxRange * maxRange;
            float bestSq = float.PositiveInfinity;
            var cols = Active.GetColliders();
            for (int i = 0; i < cols.Count; i++)
            {
                var c = cols[i];
                if (!c.Hittable || c.IntId == excludeIntId) continue;
                float dSq = (c.Position - origin).LengthSquared;
                if (dSq <= maxSq && dSq < bestSq)
                {
                    bestSq = dSq;
                    intId = c.IntId;
                    pos = c.Position;
                }
            }
            return intId != 0;
        }

        public bool TryGetColliderPosition(int intId, out Vec2 pos, out bool alive)
        {
            pos = Vec2.Zero;
            alive = false;
            if (!HasActiveBoss) return false;
            var cols = Active.GetColliders();
            for (int i = 0; i < cols.Count; i++)
            {
                if (cols[i].IntId == intId && cols[i].Hittable)
                {
                    pos = cols[i].Position;
                    alive = true;
                    return true;
                }
            }
            return false;
        }

        public void Update(
            float dt,
            ShipState ship,
            CompanionSystem companions,
            GladiatorScoreSystem gladiator,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            if (dt <= 0f) return;

            DecayDict(_contactCooldowns, dt);
            DecayDict(_hitFlashes, dt);
            DecayIntDict(_companionBeamCooldowns, dt);

            if (DeathTimer > 0f)
            {
                UpdateDeathSequence(dt, rng);
                return;
            }

            if (!HasActiveBoss) return;

            if (Active.EmpTimer > 0f)
            {
                Active.EmpTimer = MathF.Max(0f, Active.EmpTimer - dt);
            }
            else
            {
                Vec2 aggro = companions != null
                    ? companions.GetAggroPosition(ship, Active.Position)
                    : (ship?.Position ?? new Vec2(arena.Width * 0.5f, arena.Height * 0.5f));
                Active.Update(dt, ship, aggro, this, arena, events);
            }

            ResolveShipCollisionsAndGraze(ship, gladiator, arena, events);
            UpdateBeams(dt, ship, companions, gladiator, events);
        }

        private void OnBossDefeated(IBossEntity boss, SimEventBuffer events)
        {
            boss.Dead = true;
            Beams.Clear();
            Portals.Clear();
            DeathTimer = DeathDuration;
            DeathEmitAccum = 0f;
            DeathPos = boss.Position;
            DeathRadius = boss.DeathRadius;
            DeathR = boss.AccentR;
            DeathG = boss.AccentG;
            DeathB = boss.AccentB;

            Kills++;
            if (!string.IsNullOrEmpty(boss.Id))
                _killsById[boss.Id] = GetKillsFor(boss.Id) + 1;

            Enemies?.ResetWaveSchedule();
            Enemies?.ClearNonBossEnemiesOnBossDeath();
            Enemies?.Gladiator?.RecordDestroy(boss.CombatPower, ShipConstants.CombatPower, boss.Position, events);
            EmitBurst(DeathPos, DeathRadius * 0.85f, DeathR, DeathG, DeathB, 34, 0.48f);
            events?.Emit(SimEventType.BossDefeated, DeathPos);
        }

        private void UpdateDeathSequence(float dt, Xoshiro128StarStar rng)
        {
            DeathTimer = MathF.Max(0f, DeathTimer - dt);
            DeathEmitAccum += dt;

            while (DeathEmitAccum >= 0.16f && DeathTimer > 0f)
            {
                DeathEmitAccum -= 0.16f;
                float ang = (rng?.NextFloat() ?? 0.3f) * MathUtil.Tau;
                float dist = (rng?.NextFloat() ?? 0.5f) * DeathRadius * 0.65f;
                Vec2 bPos = DeathPos + new Vec2(MathF.Cos(ang) * dist, MathF.Sin(ang) * dist);
                EmitBurst(bPos, 45f + (rng?.NextFloat() ?? 0.5f) * 55f, DeathR, DeathG, DeathB, 14, 0.34f);
            }

            if (DeathTimer <= 0f)
            {
                EmitBurst(DeathPos, DeathRadius * 1.35f, 1.0f, 0.92f, 0.78f, 42, 0.56f);
                Active = null;
            }
        }

        private void ResolveShipCollisionsAndGraze(ShipState ship, GladiatorScoreSystem gladiator, ArenaBounds arena, SimEventBuffer events)
        {
            if (ship == null || ship.IsDestroyed || !HasActiveBoss) return;

            var cols = Active.GetColliders();
            float shipRadius = ship.HitRadius;
            float invShip = 1f / MathF.Max(0.1f, ship.Mass);
            Vec2 shipVel = ship.WorldVelocity + ship.ExternalPushVelocity;

            for (int i = 0; i < cols.Count; i++)
            {
                var c = cols[i];
                if (!c.Tangible) continue;

                float minDist = shipRadius + c.Radius;
                Vec2 delta = arena.WrappedDelta(c.Position, ship.Position);
                float distSq = delta.LengthSquared;
                bool collided = distSq < minDist * minDist;

                if (collided)
                {
                    float dist = MathF.Sqrt(distSq);
                    Vec2 n = dist > 1e-6f ? (delta / dist) : new Vec2(0f, 1f);
                    float overlap = minDist - dist;
                    float invEnemy = 1f / MathF.Max(1f, c.Mass);
                    float shareShip = invShip / (invShip + invEnemy);
                    ship.DisplaceWrapped(n * (overlap * shareShip), arena.Width, arena.Height);

                    float relVn = Vec2.Dot(shipVel - c.Velocity, n);
                    float targetSep = MathF.Min(260f, 125f + MathF.Max(0f, -relVn) * 0.35f);
                    if (relVn < targetSep)
                        ship.AddPush(n * (targetSep - relVn), 260f);

                    float cd = _contactCooldowns.TryGetValue(c.Id, out float cdVal) ? cdVal : 0f;
                    if (c.AllowContact && !ship.HasShield && !ship.IsInvulnerable && cd <= 0f)
                    {
                        float relSpeed = MathF.Max(0f, -relVn);
                        float dmg = MathF.Min(240f, MathF.Max(95f, MathF.Floor(95f + relSpeed * 0.35f)));
                        ShipPhysics.TakeDamage(ship, dmg, n, 1.1f, events);
                        gladiator?.SyncPlayerDamage(ship);
                        _contactCooldowns[c.Id] = 0.45f;
                    }
                }

                if (gladiator != null && c.TrackNearMiss && !ship.IsInvulnerable)
                {
                    float dist = MathF.Sqrt(distSq);
                    _nearMissTrackers.TryGetValue(c.Id, out var tracker);
                    float relSpd = (shipVel - c.Velocity).Length;
                    Vec2 grazePos = c.Position + delta * 0.5f;
                    gladiator.TrackNearMiss(ref tracker, dist, dist, shipRadius + c.Radius, relSpd, ScoreCategory.Aerobatics, collided, grazePos, events);
                    _nearMissTrackers[c.Id] = tracker;
                }
            }
        }

        private void UpdateBeams(float dt, ShipState ship, CompanionSystem companions, GladiatorScoreSystem gladiator, SimEventBuffer events)
        {
            bool shipAlive = ship != null && !ship.IsDestroyed;
            float hitRadius = shipAlive ? ship.HitRadius : 23f;

            for (int i = Beams.Count - 1; i >= 0; i--)
            {
                var beam = Beams[i];
                beam.HitCooldown = MathF.Max(0f, beam.HitCooldown - dt);
                if (beam.Ttl.HasValue)
                {
                    beam.Ttl = beam.Ttl.Value - dt;
                    if (beam.Ttl.Value <= 0f)
                    {
                        Beams.RemoveAt(i);
                        continue;
                    }
                }

                if (beam.State == "active" && companions != null)
                {
                    Vec2 seg = beam.End - beam.Start;
                    float beamR = beam.Width * 0.45f;
                    var drones = companions.Drones;
                    for (int di = 0; di < drones.Count; di++)
                    {
                        var d = drones[di];
                        if (d.Dead) continue;
                        if (_companionBeamCooldowns.TryGetValue(d.Id, out float ccd) && ccd > 0f) continue;
                        if (Collision2D.ClosestDistance(beam.Start - d.Position, seg, out _) <= d.Radius + beamR)
                        {
                            companions.DamageDrone(d, beam.Damage);
                            _companionBeamCooldowns[d.Id] = 0.35f;
                        }
                    }
                    var decoys = companions.Decoys;
                    for (int di = 0; di < decoys.Count; di++)
                    {
                        var dec = decoys[di];
                        if (dec.IsDestroyed) continue;
                        int key = dec.Id + 10000;
                        if (_companionBeamCooldowns.TryGetValue(key, out float ccd) && ccd > 0f) continue;
                        if (Collision2D.ClosestDistance(beam.Start - dec.Position, seg, out _) <= dec.Radius + beamR)
                        {
                            companions.DamageDecoy(dec, beam.Damage);
                            _companionBeamCooldowns[key] = 0.35f;
                        }
                    }
                }

                if (beam.State == "active" && shipAlive && !ship.IsInvulnerable)
                {
                    Vec2 seg = beam.End - beam.Start;
                    float dist = Collision2D.ClosestDistance(beam.Start - ship.Position, seg, out float t);
                    float beamR = beam.Width * 0.45f;
                    float totalR = hitRadius + beamR;
                    if (dist <= totalR)
                    {
                        if (beam.HitCooldown <= 0f)
                        {
                            Vec2 hitP = beam.Start + seg * t;
                            Vec2 knock = ship.Position - hitP;
                            if (knock.LengthSquared < 1e-4f)
                                knock = seg.LengthSquared > 1e-4f ? new Vec2(-seg.Y, seg.X) : new Vec2(0f, 1f);
                            ShipPhysics.TakeDamage(ship, beam.Damage, knock, 1f, events);
                            gladiator?.SyncPlayerDamage(ship);
                            beam.HitCooldown = 0.35f;
                        }
                    }
                    else if (gladiator != null)
                    {
                        float clearance = dist - totalR;
                        if (clearance > 0f && clearance <= GladiatorScoreSystem.MissileMargin)
                        {
                            Vec2 px = beam.Start + seg * t;
                            float relSpeed = MathF.Max(320f, ship.Speed + 180f);
                            gladiator.ObserveMissileThreat(clearance, relSpeed, (ship.Position + px) * 0.5f, "LASER GRAZE");
                        }
                    }
                }
            }
        }

        private void DecayDict(Dictionary<string, float> dict, float dt)
        {
            if (dict.Count == 0) return;
            _expiredKeyScratch.Clear();
            foreach (var kvp in dict) _expiredKeyScratch.Add(kvp.Key);
            for (int i = 0; i < _expiredKeyScratch.Count; i++)
            {
                string k = _expiredKeyScratch[i];
                float v = dict[k] - dt;
                if (v <= 0f) dict.Remove(k);
                else dict[k] = v;
            }
        }

        private static void DecayIntDict(Dictionary<int, float> dict, float dt)
        {
            if (dict.Count == 0) return;
            var keys = new List<int>(dict.Keys);
            for (int i = 0; i < keys.Count; i++)
            {
                int k = keys[i];
                float v = dict[k] - dt;
                if (v <= 0f) dict.Remove(k);
                else dict[k] = v;
            }
        }
    }
}
