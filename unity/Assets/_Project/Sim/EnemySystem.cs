using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    public struct EnemyTelegraph
    {
        public string Kind; // "dive", "salvo", "laser_track", "laser_lock", "curtain", "spiral", "ring"
        public float Progress;
        public float Angle;
        public Vec2 Direction;
        public bool Locked;
    }

    public struct DeathBurstEffect
    {
        public Vec2 Position;
        public float MaxRadius;
        public float Age;
        public float Duration;
        public float R, G, B;
    }

    public struct DeathParticleEffect
    {
        public Vec2 Position;
        public Vec2 Velocity;
        public float Drag;
        public float Age;
        public float Lifetime;
        public float Size;
        public bool IsShard;
        public float Angle;
        public float Spin;
        public float R, G, B;
    }

    public sealed class EnemyArchetypeSpec
    {
        public int Kind;
        public string Name;
        public float Radius;
        public float Mass;
        public float EvadeSpeed;
        public float TurnSpeed;
        public float Thrust;
        public float Brake;
        public float MaxSpeed;
        public float PatrolMin;
        public float PatrolMax;
        public float ArrivalRadius;
        public float CombatPower;
        public float MaxHp;
        public float[] Vertices;
    }

    public sealed class WedgeFormationState
    {
        public int Id;
        public EnemyState Leader;
        public float OrbitRadius = 255f;
        public int Side = 1;
        public string State = "orbit";
        public float Timer = 1.6f;
        public Vec2 DiveDir;
        public float Heading;
        public string LastPattern;
        public int PatternStreak;
    }

    public sealed class EnemyState
    {
        public int Id;
        public int Kind; // 1=WEDGE, 2=EQUILATERAL, 3=OBTUSE, 4=SPINNER
        public Vec2 Position;
        public Vec2 PrevPosition;
        public Vec2 Velocity;
        public Vec2 PushVelocity;
        public float Angle;
        public float Radius;
        public float Mass;
        public float CombatPower;
        public float Hp;
        public float MaxHp;
        public float MaxSpeed;
        public float Thrust;
        public float TurnSpeed;
        public float Brake;
        public float DriftThreshold;
        public float DriftDeceleration;
        public float BrakeStopSpeed = 10f;

        public string Phase = "patrol"; // "warping", "edge_warning", "entering", "patrol", "leaving"
        public float PhaseRemaining;
        public float WarpDuration;
        public float EdgeWarningDuration;
        public float EntryDuration;
        public float EntrySpeed = 120f;
        public int EntryEdge;
        public float? PatrolDuration;
        public float Elapsed;

        public int WaveNumber;
        public string WaveTheme;
        public int Slot = 1;
        public float AiDelay;
        public string AiState;
        public float AiTimer;
        public float LockGrace;
        public float LockAngle;
        public float OrbitRadius = 250f;
        public float PreferredDist = 320f;
        public int StrafeDir = 1;
        public float AimHeading;
        public Vec2 Anchor;
        public Vec2 DiveDir;
        public int AttackIndex;
        public string NextPattern;
        public float TelegraphDuration;
        public string LastPattern;
        public int PatternStreak;

        public int WedgeFormationId;
        public int WedgeSlotIndex;

        public float HitFlash;
        public float SlowTimer;
        public float SlowMult = 1f;
        public float EmpTimer;
        public float EvadeTime;
        public float EvadeCooldown;
        public float EvadeDir = 1f;
        public Vec2 Separation;
        public float CollisionCooldown;
        public float ContactRadius;
        public NearMissTracker NearMiss;

        public bool Aimed;
        public bool Diving;
        public bool Dead;
        public bool BossSummon;
        public bool HasTelegraph;
        public EnemyTelegraph Telegraph;
    }

    public sealed class EnemySpawnSpec
    {
        public int Kind;
        public bool IsEdge;
        public string Edge = "primary";
        public float T = 0.5f;
        public float Speed = 280f;
        public float Extra;
        public float? Rx;
        public float? Ry;
        public int Slot = 1;
        public float AiDelay;
    }

    public sealed class WaveBatchSpec
    {
        public float Delay;
        public List<EnemySpawnSpec> Spawns = new List<EnemySpawnSpec>(8);
    }

    public sealed class WaveKillTriggerSpec
    {
        public int? Kind;
        public int? WaveNumber;
        public int Threshold = 1;
        public int MaxTriggers = 1;
        public List<WaveBatchSpec> Batches = new List<WaveBatchSpec>(4);
    }

    public sealed class WaveBlueprint
    {
        public string Name;
        public float Interval = 16f;
        public bool IsBoss;
        public List<WaveBatchSpec> Batches = new List<WaveBatchSpec>(4);
        public List<WaveKillTriggerSpec> Triggers = new List<WaveKillTriggerSpec>(2);
    }

    /// <summary>
    /// Hostile archetype AI, 18-wave blueprints per level, AttackDirector pacing,
    /// toroidal player/enemy collisions, and full ITargetQuery implementation
    /// matching src/combat/enemies.lua.
    /// </summary>
    public sealed class EnemySystem : ITargetQuery
    {
        public const int KindWedge = 1;
        public const int KindEquilateral = 2;
        public const int KindObtuse = 3;
        public const int KindSpinner = 4;

        public const int MaxCountDefault = 15;
        public const int WaveMaxCount = 40;
        public const int MaxActiveWedges = 10;
        public const int WaveOverlapThreshold = 8;
        public const int MaxConcurrentLasers = 2;
        public const int MaxConcurrentDives = 2;
        public const float DefaultWaveInterval = 16.0f;
        public const float WarpDuration = 0.90f;
        public const float EdgeWarningDuration = 0.60f;
        public const float FlybyEntrySpeed = 280f;
        public const float CollisionMinSpeed = 60f;
        public const float CollisionRefSpeed = 300f;
        public const float CollisionSpeedExponent = 1.25f;
        public const float CollisionMaxSpeedFactor = 2.6f;
        public const float CollisionMomentumBaseSpeed = 120f;
        public const float CollisionRefMass = 100f / 60f;
        public const float CollisionEnemyDamageScale = 140f;
        public const float CollisionPlayerDamageScale = 180f;
        public const float CollisionCooldown = 0.30f;
        public const float CollisionRamKillKnockMult = 0.40f;
        public const float ObtuseAttackGap = 1.2f;
        public const float SpinnerAttackGap = 1.1f;
        public const float WrapGraceDuration = 0.35f;

        private sealed class PendingBatchRuntime
        {
            public float Delay;
            public List<EnemySpawnSpec> Spawns = new List<EnemySpawnSpec>(8);
            public int WaveNumber;
            public string WaveTheme;
            public int PrimaryEdge;
        }

        private sealed class ActiveTriggerRuntime
        {
            public int? Kind;
            public int? WaveNumber;
            public int Threshold = 1;
            public int Count;
            public int MaxTriggers = 1;
            public int Triggered;
            public List<WaveBatchSpec> Batches;
            public int PrimaryEdge;
        }

        private readonly EnemyArchetypeSpec[] _specs = new EnemyArchetypeSpec[4];
        private readonly WaveBlueprint[] _stage1Waves = new WaveBlueprint[18];

        private readonly List<EnemyState> _items = new List<EnemyState>(48);
        private readonly List<PendingBatchRuntime> _pendingSpawns = new List<PendingBatchRuntime>(16);
        private readonly List<ActiveTriggerRuntime> _waveTriggers = new List<ActiveTriggerRuntime>(8);
        private readonly List<WedgeFormationState> _wedgeFormations = new List<WedgeFormationState>(4);
        private readonly List<DeathBurstEffect> _deathBursts = new List<DeathBurstEffect>(32);
        private readonly List<DeathParticleEffect> _deathParticles = new List<DeathParticleEffect>(256);
        private readonly List<Vec2> _occupiedScratch = new List<Vec2>(48);
        private readonly HashSet<int> _contactedScratch = new HashSet<int>();

        public EnemyFireSystem Fire { get; }
        public BossSystem Bosses { get; }
        public GladiatorScoreSystem Gladiator { get; }

        public float ArenaWidth { get; private set; } = ArenaBounds.BaseWidth;
        public float ArenaHeight { get; private set; } = ArenaBounds.BaseHeight;

        public bool WaveMode { get; set; } = true;
        public float SpawnRate { get; set; } = 0.25f;
        public int TotalWaves { get; set; } = 6;
        public int BossWave { get; set; }
        public string BossId { get; set; }
        public bool BossWaveSpawned { get; set; }
        public int CurrentWave { get; set; }
        public float WaveInterval { get; set; } = DefaultWaveInterval;
        public float WaveTimer { get; set; }
        public int SquadsRemaining { get; set; }
        public int StageNumber { get; set; } = 1;
        public int StageLevel { get; set; } = 1;
        public bool IsBossStage { get; set; }

        public int Kills { get; private set; }
        private int _nextEnemyId = 1;
        private float _obtuseCooldown;
        private float _spinnerCooldown;
        private float _wrapGrace;
        private int _lastWrapEvents = -1;

        public IReadOnlyList<EnemyState> Items => _items;
        public IReadOnlyList<DeathBurstEffect> DeathBursts => _deathBursts;
        public IReadOnlyList<DeathParticleEffect> DeathParticles => _deathParticles;

        public EnemySystem(GladiatorScoreSystem gladiator = null, EnemyTypeDatabase db = null)
        {
            Gladiator = gladiator;
            Fire = new EnemyFireSystem();
            Bosses = new BossSystem(this);
            InitArchetypes(db);
            BuildStage1Blueprints();
        }

        public void SetEnemyDatabase(EnemyTypeDatabase db) => InitArchetypes(db);

        public void SetArenaSize(float width, float height)
        {
            ArenaWidth = MathF.Max(100f, width);
            ArenaHeight = MathF.Max(100f, height);
        }

        public EnemyArchetypeSpec GetArchetype(int kind)
        {
            int idx = Math.Clamp(kind - 1, 0, _specs.Length - 1);
            return _specs[idx];
        }

        public List<EnemyState> GetMutableItemsListForReplay() => _items;
        public List<DeathBurstEffect> GetMutableDeathBurstsForReplay() => _deathBursts;

        public void SetReplayState(int wave, int kills)
        {
            CurrentWave = wave;
            Kills = kills;
        }

        public void ResetRun(ArenaBounds arena = null)
        {
            if (arena != null) SetArenaSize(arena.Width, arena.Height);
            _items.Clear();
            _pendingSpawns.Clear();
            _waveTriggers.Clear();
            _wedgeFormations.Clear();
            _deathBursts.Clear();
            _deathParticles.Clear();
            Fire.Clear();
            Bosses.ResetRun();
            Kills = 0;
            CurrentWave = 0;
            BossWaveSpawned = false;
            _obtuseCooldown = 0f;
            _spinnerCooldown = 0f;
            _wrapGrace = 0f;
            _lastWrapEvents = -1;
        }

        public void ResetWaveSchedule()
        {
            _pendingSpawns.Clear();
            _waveTriggers.Clear();
            _wedgeFormations.Clear();
        }

        public bool HasPendingWaveSpawns => _pendingSpawns.Count > 0;

        public int EffectiveMaxCount => WaveMode ? Math.Max(MaxCountDefault, WaveMaxCount) : MaxCountDefault;

        public static bool IsIntangible(EnemyState e) =>
            e == null || e.Dead || e.Phase == "warping" || e.Phase == "edge_warning";

        public bool TryGetEnemyPose(int enemyId, out Vec2 pos, out float radius, out float angle)
        {
            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (e.Id == enemyId && !e.Dead)
                {
                    pos = e.Position;
                    radius = e.Radius;
                    angle = e.Angle;
                    return true;
                }
            }
            pos = Vec2.Zero;
            radius = 16f;
            angle = 0f;
            return false;
        }

        public void ClearNonBossEnemiesOnBossDeath(SimEventBuffer events = null)
        {
            for (int i = _items.Count - 1; i >= 0; i--)
                DestroyAtIndex(i, suppressTriggers: true, events);
        }

        public WaveBlueprint GetWaveBlueprint(int stageNumber, int waveNumber)
        {
            int sNum = Math.Max(1, stageNumber);
            int wNum = Math.Max(1, waveNumber);
            int stageInLevel = ((sNum - 1) % 3) + 1;
            int levelIdx = ((sNum - 1) / 3) + 1;
            int globalWave = (stageInLevel - 1) * 6 + wNum;

            if (levelIdx == 1)
                return _stage1Waves[(globalWave - 1) % _stage1Waves.Length];
            return BuildStage2PlusWave(globalWave, levelIdx);
        }

        public EnemyState SpawnEscort(int kind, Vec2 pos, float warpTime, Vec2 lookAt)
        {
            return SpawnEnemy(kind, pos, new Vec2(0f, 0f), (lookAt - pos).ToAngle(), warpTime, 0f, 0f, 0, CurrentWave, "escort", 1, 0f, bossSummon: true);
        }

        public EnemyState SpawnEnemy(
            int kind,
            Vec2 pos,
            Vec2 vel,
            float angle,
            float warpTime,
            float edgeWarnTime,
            float entryTime,
            int entryEdge,
            int waveNum,
            string waveTheme,
            int slot,
            float aiDelay,
            bool bossSummon = false)
        {
            if (_items.Count >= EffectiveMaxCount) return null;
            var spec = GetArchetype(kind);

            float thrustRatio = spec.Thrust / 350f;
            float maxSpd = spec.MaxSpeed;
            if (vel.LengthSquared > maxSpd * maxSpd && vel.LengthSquared > 0f)
                vel = vel.Normalized * maxSpd;

            var e = new EnemyState
            {
                Id = _nextEnemyId++,
                Kind = kind,
                Position = pos,
                PrevPosition = pos,
                Velocity = vel,
                Angle = MathUtil.PositiveMod(angle, MathUtil.Tau),
                Radius = spec.Radius,
                Mass = MathF.Max(0.1f, spec.Mass),
                CombatPower = spec.CombatPower,
                MaxHp = spec.MaxHp,
                Hp = spec.MaxHp,
                MaxSpeed = maxSpd,
                Thrust = spec.Thrust,
                TurnSpeed = spec.TurnSpeed,
                Brake = spec.Brake,
                DriftThreshold = 50f * thrustRatio,
                DriftDeceleration = 100f * thrustRatio,
                WaveNumber = waveNum,
                WaveTheme = waveTheme,
                Slot = slot == 0 ? 1 : slot,
                AiDelay = aiDelay,
                EntryEdge = entryEdge,
                BossSummon = bossSummon
            };

            if (warpTime > 0f)
            {
                e.Phase = "warping";
                e.PhaseRemaining = warpTime;
                e.WarpDuration = warpTime;
                e.Velocity = Vec2.Zero;
            }
            else if (edgeWarnTime > 0f)
            {
                e.Phase = "edge_warning";
                e.PhaseRemaining = edgeWarnTime;
                e.EdgeWarningDuration = edgeWarnTime;
                e.EntryDuration = entryTime > 0f ? entryTime : 0.75f;
                e.Velocity = Vec2.Zero;
            }
            else if (entryTime > 0f)
            {
                e.Phase = "entering";
                e.PhaseRemaining = entryTime;
            }
            else
            {
                e.Phase = "patrol";
                e.PhaseRemaining = float.PositiveInfinity;
            }

            _items.Add(e);
            return e;
        }

        public void SpawnWave(ShipState ship, Xoshiro128StarStar rng, int? waveOverride = null, ArenaBounds arena = null, SimEventBuffer events = null)
        {
            int nextWave = waveOverride ?? (CurrentWave + 1);
            WaveBlueprint bp = GetWaveBlueprint(StageNumber, nextWave);
            bool isBossWave = (BossWave > 0 && nextWave == BossWave) || (bp?.IsBoss ?? false);

            if (isBossWave)
            {
                CurrentWave = nextWave;
                if (TotalWaves > 0) SquadsRemaining = Math.Max(0, TotalWaves - CurrentWave);
                WaveTimer = WaveInterval;
                BossWaveSpawned = true;
                int bossIdx = Math.Max(1, (StageNumber + 2) / 3);
                string bId = !string.IsNullOrEmpty(BossId) ? BossId : BossSystem.ResolveId(bossIdx);
                Bosses.Spawn(bId, StageNumber, arena ?? new ArenaBounds(ArenaWidth / ArenaBounds.BaseWidth), rng, null, events);
                return;
            }

            int primaryEdge = rng != null ? rng.RangeInt(1, 5) : 1;
            if (bp != null)
            {
                for (int i = 0; i < bp.Triggers.Count; i++)
                {
                    var tr = bp.Triggers[i];
                    _waveTriggers.Add(new ActiveTriggerRuntime
                    {
                        Kind = tr.Kind,
                        WaveNumber = tr.WaveNumber ?? nextWave,
                        Threshold = Math.Max(1, tr.Threshold),
                        MaxTriggers = Math.Max(1, tr.MaxTriggers),
                        Batches = tr.Batches,
                        PrimaryEdge = primaryEdge
                    });
                }

                for (int i = 0; i < bp.Batches.Count; i++)
                {
                    var b = bp.Batches[i];
                    if (b.Delay <= 0f)
                        SpawnBatch(ship, b.Spawns, nextWave, bp.Name, primaryEdge, rng);
                    else
                        EnqueueBatch(b.Delay, b.Spawns, nextWave, bp.Name, primaryEdge);
                }
            }

            CurrentWave = nextWave;
            if (TotalWaves > 0) SquadsRemaining = Math.Max(0, TotalWaves - CurrentWave);
            WaveTimer = bp?.Interval ?? WaveInterval;
        }

        public void Update(
            float dt,
            ShipState ship,
            float aimAngle,
            CompanionSystem companions,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            if (dt <= 0f) return;
            if (arena != null) SetArenaSize(arena.Width, arena.Height);

            UpdateDeathEffects(dt);

            _obtuseCooldown = MathF.Max(0f, _obtuseCooldown - dt);
            _spinnerCooldown = MathF.Max(0f, _spinnerCooldown - dt);
            _wrapGrace = MathF.Max(0f, _wrapGrace - dt);

            if (ship != null)
            {
                if (_lastWrapEvents < 0) _lastWrapEvents = ship.WrapEvents;
                else if (ship.WrapEvents > _lastWrapEvents)
                {
                    _lastWrapEvents = ship.WrapEvents;
                    _wrapGrace = MathF.Max(_wrapGrace, WrapGraceDuration);
                }
            }

            for (int i = 0; i < _items.Count; i++)
            {
                if (_items[i].HitFlash > 0f)
                    _items[i].HitFlash = MathF.Max(0f, _items[i].HitFlash - dt);
            }

            Gladiator?.BeginEvasionBatch(ship);

            ArenaBounds simArena = arena ?? new ArenaBounds(ArenaWidth / ArenaBounds.BaseWidth);

            // Step hostile shots
            Fire.Update(dt, ship, this, Gladiator, companions, simArena, rng, events);

            // Enemy separation & motion/AI step
            ComputeSeparation();
            AdvanceEnemies(dt, ship, aimAngle, companions, simArena, rng, events);

            // Step boss
            Bosses.Update(dt, ship, companions, Gladiator, simArena, rng, events);

            // Wave spawning progression
            if (WaveMode && SpawnRate > 0f)
            {
                UpdatePendingSpawns(dt, ship, rng);
                if (CurrentWave < TotalWaves)
                {
                    int nextWave = CurrentWave + 1;
                    bool isNextBoss = BossWave > 0 && nextWave == BossWave;
                    bool hasPending = HasPendingWaveSpawns;
                    bool shouldSpawn = false;

                    if (CurrentWave == 0)
                    {
                        WaveTimer -= dt;
                        if (WaveTimer <= 0f) shouldSpawn = true;
                    }
                    else if (isNextBoss)
                    {
                        if (_items.Count == 0 && !hasPending) shouldSpawn = true;
                    }
                    else if (_items.Count == 0 && !hasPending)
                    {
                        shouldSpawn = true;
                    }
                    else
                    {
                        WaveTimer -= dt;
                        if (WaveTimer <= 0f && !hasPending && _items.Count < WaveOverlapThreshold)
                            shouldSpawn = true;
                    }

                    if (shouldSpawn)
                    {
                        if (isNextBoss || _items.Count < EffectiveMaxCount)
                            SpawnWave(ship, rng, nextWave, arena, events);
                        else
                            WaveTimer = 0f;
                    }
                }
            }

            Gladiator?.EndEvasionBatch(ship, events);
        }

        public void SpawnCustomBurst(Vec2 pos, float maxRadius, float r, float g, float b, int particleCount = 18, float duration = 0.36f)
        {
            _deathBursts.Add(new DeathBurstEffect
            {
                Position = pos,
                MaxRadius = maxRadius,
                Age = 0f,
                Duration = duration,
                R = r, G = g, B = b
            });

            for (int i = 0; i < particleCount; i++)
            {
                float a = (i / (float)particleCount) * MathUtil.Tau;
                float spd = 95f + (i % 5) * 42f;
                bool isShard = (i % 3) == 0;
                _deathParticles.Add(new DeathParticleEffect
                {
                    Position = pos,
                    Velocity = new Vec2(MathF.Cos(a) * spd, MathF.Sin(a) * spd),
                    Drag = 2.2f,
                    Age = 0f,
                    Lifetime = 0.42f + (i % 4) * 0.1f,
                    Size = isShard ? 4.5f : 3.0f,
                    IsShard = isShard,
                    Angle = a,
                    Spin = ((i % 2 == 0) ? 1f : -1f) * 8f,
                    R = r, G = g, B = b
                });
            }
        }

        // ---------------------------------------------------------------------
        // ITargetQuery Implementation (covers Regular Enemies + Bosses + Shots)
        // ---------------------------------------------------------------------

        public bool TryFindNearestTarget(Vec2 origin, float maxRange, int excludeTargetId, out int targetId, out Vec2 targetPos)
        {
            float maxSq = maxRange * maxRange;
            float bestSq = float.PositiveInfinity;
            targetId = 0;
            targetPos = Vec2.Zero;

            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (IsIntangible(e) || e.Id == excludeTargetId) continue;
                float dSq = (e.Position - origin).LengthSquared;
                if (dSq <= maxSq && dSq < bestSq)
                {
                    bestSq = dSq;
                    targetId = e.Id;
                    targetPos = e.Position;
                }
            }

            if (Bosses.TryFindNearestCollider(origin, maxRange, excludeTargetId, out int bId, out Vec2 bPos))
            {
                float bSq = (bPos - origin).LengthSquared;
                if (bSq < bestSq)
                {
                    targetId = bId;
                    targetPos = bPos;
                }
            }

            return targetId != 0;
        }

        public bool TryFindForwardConeTarget(
            Vec2 origin,
            float aimAngle,
            float coneHalfAngleRad,
            float maxRange,
            Vec2 cursorWorld,
            float cursorPriorityRadius,
            out int targetId,
            out Vec2 targetPos)
        {
            float maxSq = maxRange * maxRange;
            float bestSq = float.PositiveInfinity;
            int foundId = 0;
            Vec2 foundPos = Vec2.Zero;

            void Consider(int id, Vec2 pos)
            {
                Vec2 d = pos - origin;
                float dSq = d.LengthSquared;
                if (dSq > maxSq) return;
                float angDiff = MathF.Abs(MathUtil.ShortestAngleDiff(aimAngle, d.ToAngle()));
                if (angDiff <= coneHalfAngleRad && dSq < bestSq)
                {
                    bestSq = dSq;
                    foundId = id;
                    foundPos = pos;
                }
            }

            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (!IsIntangible(e)) Consider(e.Id, e.Position);
            }

            if (Bosses.HasActiveBoss)
            {
                var cols = Bosses.Active.GetColliders();
                for (int i = 0; i < cols.Count; i++)
                    if (cols[i].Hittable) Consider(cols[i].IntId, cols[i].Position);
            }

            targetId = foundId;
            targetPos = foundPos;
            return targetId != 0;
        }

        public bool TryGetTargetPosition(int targetId, out Vec2 pos, out bool alive)
        {
            for (int i = 0; i < _items.Count; i++)
            {
                if (_items[i].Id == targetId)
                {
                    pos = _items[i].Position;
                    alive = !_items[i].Dead;
                    return true;
                }
            }
            return Bosses.TryGetColliderPosition(targetId, out pos, out alive);
        }

        public bool TryFindSegmentHit(Vec2 start, Vec2 end, int excludeTargetId, out TargetHitInfo hit)
        {
            hit = default;
            Vec2 seg = end - start;
            float bestT = float.PositiveInfinity;

            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (IsIntangible(e) || e.Id == excludeTargetId) continue;
                Vec2 rx = start - e.PrevPosition;
                Vec2 relV = seg - (e.Position - e.PrevPosition);
                if (Collision2D.CircleEntry(rx, relV, e.Radius, out float thit) && thit < bestT)
                {
                    bestT = thit;
                    hit = new TargetHitInfo
                    {
                        TargetId = e.Id,
                        HitPosition = start + seg * thit,
                        T = thit,
                        IsBoss = false
                    };
                }
            }

            if (Bosses.TryFindSegmentHit(start, end, excludeTargetId, out TargetHitInfo bossHit) && bossHit.T < bestT)
            {
                hit = bossHit;
                bestT = bossHit.T;
            }

            return bestT <= 1f;
        }

        public void FindSegmentHitsAll(Vec2 start, Vec2 end, HashSet<int> alreadyHit, List<TargetHitInfo> results)
        {
            Vec2 seg = end - start;
            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (IsIntangible(e)) continue;
                if (alreadyHit != null && alreadyHit.Contains(e.Id)) continue;
                Vec2 rx = start - e.PrevPosition;
                Vec2 relV = seg - (e.Position - e.PrevPosition);
                if (Collision2D.CircleEntry(rx, relV, e.Radius, out float thit))
                {
                    results.Add(new TargetHitInfo
                    {
                        TargetId = e.Id,
                        HitPosition = start + seg * thit,
                        T = thit,
                        IsBoss = false
                    });
                }
            }

            Bosses.FindSegmentHitsAll(start, end, alreadyHit, results);
            results.Sort((a, b) => a.T.CompareTo(b.T));
        }

        public void DamageTarget(int targetId, float damage, Vec2 hitPos)
        {
            if (targetId >= 1_000_000)
            {
                Bosses.DamageByColliderIntId(targetId, damage, hitPos);
                return;
            }

            for (int i = _items.Count - 1; i >= 0; i--)
            {
                if (_items[i].Id == targetId)
                {
                    DamageAtIndex(i, damage);
                    return;
                }
            }
        }

        public bool HitArea(Vec2 center, float radius, float damage)
        {
            bool any = false;
            for (int i = _items.Count - 1; i >= 0; i--)
            {
                var e = _items[i];
                if (IsIntangible(e)) continue;
                float r = radius + e.Radius;
                if ((e.Position - center).LengthSquared <= r * r)
                {
                    DamageAtIndex(i, damage);
                    any = true;
                }
            }
            if (Bosses.HitArea(center, radius, damage))
                any = true;
            return any;
        }

        public void ApplyEmp(int targetId, float duration)
        {
            if (duration <= 0f) return;
            for (int i = 0; i < _items.Count; i++)
            {
                if (_items[i].Id == targetId && !IsIntangible(_items[i]))
                {
                    ApplyEmpInternal(_items[i], duration);
                    return;
                }
            }
        }

        public bool ApplyEmpArea(Vec2 center, float radius, float duration)
        {
            if (duration <= 0f) return false;
            bool any = false;
            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (IsIntangible(e)) continue;
                float r = radius + e.Radius;
                if ((e.Position - center).LengthSquared <= r * r)
                {
                    ApplyEmpInternal(e, duration);
                    any = true;
                }
            }
            if (Bosses.ApplyEmpArea(center, radius, duration))
                any = true;
            return any;
        }

        public void ApplySlowArea(Vec2 center, float radius, float speedMult, float duration)
        {
            float mult = MathUtil.Clamp(speedMult, 0.05f, 1.0f);
            float dur = MathF.Max(0.05f, duration);
            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (IsIntangible(e)) continue;
                float r = radius + e.Radius;
                if ((e.Position - center).LengthSquared <= r * r)
                {
                    e.SlowTimer = MathF.Max(e.SlowTimer, dur);
                    e.SlowMult = e.SlowMult < 1f ? MathF.Min(e.SlowMult, mult) : mult;
                }
            }
        }

        public void FindShotSegmentHits(Vec2 start, Vec2 end, float radiusBonus, HashSet<int> alreadyHitShots, List<ShotHitInfo> results)
            => Fire.FindShotSegmentHits(start, end, radiusBonus, alreadyHitShots, results);

        public bool TryFindNearestEnemyShot(Vec2 origin, float maxRadius, out int shotId, out Vec2 shotPos)
            => Fire.TryFindNearestEnemyShot(origin, maxRadius, out shotId, out shotPos);

        public void DamageShot(int shotId, float damage, Vec2 hitPos)
            => Fire.DamageShot(shotId, damage, hitPos);

        public void DamageShotsArea(Vec2 center, float radius, float damage)
            => Fire.DamageShotsArea(center, radius, damage);

        public void ApplyShotSlowArea(Vec2 center, float radius, float speedMult, float duration)
            => Fire.ApplySlowArea(center, radius, speedMult, duration);

        // ---------------------------------------------------------------------
        // Internal Combat, AI, Collision & Wave Spawning
        // ---------------------------------------------------------------------

        private bool DamageAtIndex(int index, float amount, SimEventBuffer events = null)
        {
            var e = _items[index];
            e.Hp -= MathF.Max(0f, amount);
            if (e.Hp <= 0f)
            {
                DestroyAtIndex(index, suppressTriggers: false, events);
                return true;
            }
            e.HitFlash = 0.09f;
            return false;
        }

        private void DestroyAtIndex(int index, bool suppressTriggers, SimEventBuffer events)
        {
            var e = _items[index];
            e.Dead = true;
            e.HasTelegraph = false;
            e.Diving = false;
            Fire.CancelBurstsForEnemy(e.Id);

            GetDeathColor(e.Kind, out float r, out float g, out float b);
            SpawnCustomBurst(e.Position, e.Radius * 2.3f, r, g, b, e.Kind == 3 ? 28 : 16, 0.28f);

            _items.RemoveAt(index);
            Kills++;
            Gladiator?.RecordDestroy(e.CombatPower, ShipConstants.CombatPower, e.Position, events);
            events?.Emit(SimEventType.EnemyKilled, e.Position, e.Kind);

            if (!suppressTriggers)
                HandleEnemyKilled(e);
        }

        private void ApplyEmpInternal(EnemyState e, float duration)
        {
            e.EmpTimer = MathF.Max(e.EmpTimer, duration);
            e.HasTelegraph = false;
            e.Diving = false;
            e.Aimed = false;
            Fire.CancelBurstsForEnemy(e.Id);
            e.AiState = e.Kind switch
            {
                KindWedge => "orbit",
                KindEquilateral => "reposition",
                KindObtuse => "advance",
                _ => "drift"
            };
            e.AiTimer = 0.9f;
        }

        private bool CanStartAttack(EnemyState e)
        {
            if (_wrapGrace > 0f || e == null) return false;
            if (e.Kind == KindWedge) return CountActiveDives() < MaxConcurrentDives;
            if (e.Kind == KindEquilateral) return CountActiveLasers() < MaxConcurrentLasers;
            if (e.Kind == KindObtuse) return _obtuseCooldown <= 0f;
            if (e.Kind == KindSpinner) return _spinnerCooldown <= 0f;
            return true;
        }

        private void NotifyAttackStarted(EnemyState e)
        {
            if (e.Kind == KindObtuse) _obtuseCooldown = MathF.Max(_obtuseCooldown, ObtuseAttackGap);
            else if (e.Kind == KindSpinner) _spinnerCooldown = MathF.Max(_spinnerCooldown, SpinnerAttackGap);
        }

        private int CountActiveLasers()
        {
            int n = 0;
            for (int i = 0; i < _items.Count; i++)
                if (_items[i].Kind == KindEquilateral && !_items[i].Dead && (_items[i].AiState == "track" || _items[i].AiState == "lock"))
                    n++;
            return n;
        }

        private int CountActiveDives()
        {
            int n = 0;
            for (int i = 0; i < _items.Count; i++)
                if (_items[i].Kind == KindWedge && !_items[i].Dead && (_items[i].AiState == "telegraph" || _items[i].AiState == "dive"))
                    n++;
            return n;
        }

        private int CountActiveByKind(int kind)
        {
            int n = 0;
            for (int i = 0; i < _items.Count; i++)
                if (_items[i].Kind == kind && !_items[i].Dead) n++;
            return n;
        }

        private void ComputeSeparation()
        {
            for (int i = 0; i < _items.Count; i++)
                _items[i].Separation = Vec2.Zero;

            for (int i = 0; i < _items.Count; i++)
            {
                var a = _items[i];
                if (IsIntangible(a)) continue;
                for (int j = i + 1; j < _items.Count; j++)
                {
                    var b = _items[j];
                    if (IsIntangible(b)) continue;
                    Vec2 d = a.Position - b.Position;
                    float minDist = a.Radius + b.Radius + 24f;
                    float dSq = d.LengthSquared;
                    if (dSq > 1e-4f && dSq < minDist * minDist)
                    {
                        float dist = MathF.Sqrt(dSq);
                        float str = (minDist - dist) / minDist;
                        Vec2 push = (d / dist) * (str * 110f);
                        a.Separation += push;
                        b.Separation -= push;
                    }
                }
            }
        }

        private void AdvanceEnemies(
            float dt,
            ShipState ship,
            float aimAngle,
            CompanionSystem companions,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            for (int i = _items.Count - 1; i >= 0; i--)
            {
                var e = _items[i];
                e.PrevPosition = e.Position;
                e.Elapsed += dt;
                e.CollisionCooldown = MathF.Max(0f, e.CollisionCooldown - dt);

                if (e.Phase == "warping")
                {
                    e.PhaseRemaining -= dt;
                    if (e.PhaseRemaining <= 0f)
                        e.Phase = "patrol";
                    continue;
                }

                if (e.Phase == "edge_warning")
                {
                    e.PhaseRemaining -= dt;
                    if (e.PhaseRemaining <= 0f)
                    {
                        e.Phase = "entering";
                        e.PhaseRemaining = e.EntryDuration;
                        e.Velocity = Vec2.FromAngle(e.Angle) * FlybyEntrySpeed;
                    }
                    continue;
                }

                if (e.Phase == "entering")
                {
                    e.PhaseRemaining -= dt;
                    e.Position += e.Velocity * dt;
                    if (e.PhaseRemaining <= 0f)
                        e.Phase = "patrol";
                    continue;
                }

                // Integrate push velocity
                if (e.PushVelocity.LengthSquared > 0f)
                {
                    float decay = MathF.Exp(-ShipConstants.PushDecay * dt);
                    Vec2 nextPush = e.PushVelocity * decay;
                    if (nextPush.LengthSquared < 4f) nextPush = Vec2.Zero;
                    e.Position += (e.PushVelocity + nextPush) * (0.5f * dt);
                    e.PushVelocity = nextPush;
                }

                if (e.EmpTimer > 0f)
                {
                    e.EmpTimer = MathF.Max(0f, e.EmpTimer - dt);
                    Pilot(e, dt, Vec2.Zero, e.Angle, false);
                }
                else
                {
                    float moveDt = dt;
                    if (e.SlowTimer > 0f)
                    {
                        moveDt = dt * e.SlowMult;
                        e.SlowTimer = MathF.Max(0f, e.SlowTimer - dt);
                        if (e.SlowTimer <= 1e-6f) { e.SlowTimer = 0f; e.SlowMult = 1f; }
                    }

                    Vec2 targetPos = companions != null
                        ? companions.GetAggroPosition(ship, e.Position)
                        : (ship?.Position ?? new Vec2(arena.Width * 0.5f, arena.Height * 0.5f));
                    RunPatrolAi(e, moveDt, ship, targetPos, rng, events);
                }

                // Keep patrol inside bounds softly
                float bMargin = e.Radius + 16f;
                e.Position = new Vec2(
                    MathUtil.Clamp(e.Position.X, bMargin, arena.Width - bMargin),
                    MathUtil.Clamp(e.Position.Y, bMargin, arena.Height - bMargin));

                // Check player-enemy contact damage
                if (CheckPlayerContact(e, i, ship, dt, arena, events))
                    continue;
            }

            // Separation resolution between player & enemies
            if (ship != null && !ship.IsDestroyed && _items.Count > 0)
            {
                _contactedScratch.Clear();
                for (int iter = 0; iter < 4; iter++)
                {
                    if (!ResolvePlayerOverlap(ship, arena)) break;
                }
            }
        }

        private void RunPatrolAi(EnemyState e, float dt, ShipState ship, Vec2 targetPos, Xoshiro128StarStar rng, SimEventBuffer events)
        {
            if (e.AiState == null)
            {
                e.AiState = e.Kind switch
                {
                    KindWedge => "orbit",
                    KindEquilateral => "reposition",
                    KindObtuse => "advance",
                    _ => "drift"
                };
                e.AiTimer = 0.85f + (rng?.NextFloat() ?? 0.3f) * 0.7f + e.AiDelay;
                e.OrbitRadius = 230f + (rng?.NextFloat() ?? 0.4f) * 50f;
                e.PreferredDist = 285f + (rng?.NextFloat() ?? 0.4f) * 110f;
                e.StrafeDir = e.Slot;
                e.Anchor = e.Position;
            }

            float aimToTarget = (targetPos - e.Position).ToAngle();
            e.AiTimer -= dt;

            if (e.Kind == KindWedge)
            {
                e.Diving = e.AiState == "dive";
                if (e.AiState == "salvo_telegraph")
                {
                    e.HasTelegraph = true;
                    e.Telegraph = new EnemyTelegraph
                    {
                        Kind = "salvo",
                        Progress = MathUtil.Clamp(1f - e.AiTimer / 0.40f, 0f, 1f),
                        Angle = aimToTarget
                    };
                    OrbitTarget(e, dt, targetPos, 0.52f);
                    if (e.AiTimer <= 0f)
                    {
                        Fire.Shoot(e.Id, e.Kind, e.Position, e.Radius, e.Angle, ship, aimToTarget, events: events);
                        e.HasTelegraph = false;
                        e.AiState = "orbit";
                        e.AiTimer = 1.15f + (rng?.NextFloat() ?? 0.3f) * 0.55f;
                    }
                }
                else if (e.AiState == "telegraph")
                {
                    Vec2 lead = targetPos + (ship?.Velocity ?? Vec2.Zero) * 0.20f - e.Position;
                    if (lead.LengthSquared > 1e-4f) e.DiveDir = lead.Normalized;
                    e.HasTelegraph = true;
                    e.Telegraph = new EnemyTelegraph
                    {
                        Kind = "dive",
                        Progress = MathUtil.Clamp(1f - e.AiTimer / 0.45f, 0f, 1f),
                        Direction = e.DiveDir,
                        Angle = e.DiveDir.ToAngle()
                    };
                    FlyTo(e, dt, e.Position + e.DiveDir * 220f, e.MaxSpeed * 0.22f, Vec2.Zero);
                    if (e.AiTimer <= 0f)
                    {
                        e.AiState = "dive";
                        e.AiTimer = 0.56f;
                    }
                }
                else if (e.AiState == "dive")
                {
                    e.HasTelegraph = false;
                    float diveSpd = e.MaxSpeed * 1.45f;
                    e.Velocity += (e.DiveDir * diveSpd - e.Velocity) * MathF.Min(1f, dt * 11f);
                    e.Position += e.Velocity * dt;
                    e.Angle = SmoothAngle(e.Angle, e.DiveDir.ToAngle(), 14f, dt);
                    if (e.AiTimer <= 0f)
                    {
                        e.AiState = "recover";
                        e.AiTimer = 0.72f;
                    }
                }
                else if (e.AiState == "recover")
                {
                    e.HasTelegraph = false;
                    OrbitTarget(e, dt, targetPos, 0.48f);
                    if (e.AiTimer <= 0f)
                    {
                        e.AiState = "orbit";
                        e.AiTimer = 1.3f + (rng?.NextFloat() ?? 0.3f) * 0.5f;
                    }
                }
                else
                {
                    e.HasTelegraph = false;
                    OrbitTarget(e, dt, targetPos, 0.52f);
                    if (e.AiTimer <= 0f && CanStartAttack(e))
                    {
                        bool doDive = e.LastPattern != "dive" && (rng?.NextFloat() ?? 0.5f) < 0.45f;
                        e.LastPattern = doDive ? "dive" : "salvo";
                        if (doDive)
                        {
                            e.DiveDir = (targetPos - e.Position).LengthSquared > 1e-4f
                                ? (targetPos - e.Position).Normalized
                                : Vec2.FromAngle(e.Angle);
                            e.AiState = "telegraph";
                            e.AiTimer = 0.45f;
                        }
                        else
                        {
                            e.AiState = "salvo_telegraph";
                            e.AiTimer = 0.40f;
                        }
                    }
                }
            }
            else if (e.Kind == KindEquilateral)
            {
                if (e.AiState == "reposition")
                {
                    e.HasTelegraph = false;
                    Vec2 away = (e.Position - targetPos);
                    float baseA = away.LengthSquared > 1e-4f ? away.ToAngle() : e.Angle;
                    float targetA = baseA + e.StrafeDir * 0.61f;
                    Vec2 tx = new Vec2(
                        MathUtil.Clamp(targetPos.X + MathF.Cos(targetA) * e.PreferredDist, 80f, ArenaWidth - 80f),
                        MathUtil.Clamp(targetPos.Y + MathF.Sin(targetA) * e.PreferredDist, 80f, ArenaHeight - 80f));
                    FlyTo(e, dt, tx, e.MaxSpeed * 0.62f, e.Separation);
                    if (e.AiTimer <= 0f && CanStartAttack(e))
                    {
                        e.AiState = "track";
                        e.AiTimer = 0.65f;
                        e.LockGrace = 0.35f;
                    }
                }
                else if (e.AiState == "track")
                {
                    Pilot(e, dt, Vec2.Zero, aimToTarget, true);
                    e.HasTelegraph = true;
                    e.Telegraph = new EnemyTelegraph
                    {
                        Kind = "laser_track",
                        Progress = MathUtil.Clamp(1f - e.AiTimer / 0.65f, 0f, 1f),
                        Angle = e.Angle
                    };
                    if (e.AiTimer <= 0f)
                    {
                        float err = MathF.Abs(MathUtil.ShortestAngleDiff(e.Angle, aimToTarget));
                        if (err <= 0.18f || e.LockGrace <= 0f)
                        {
                            e.LockAngle = e.Angle;
                            e.AiState = "lock";
                            e.AiTimer = 0.25f;
                        }
                        else e.LockGrace -= dt;
                    }
                }
                else if (e.AiState == "lock")
                {
                    Pilot(e, dt, Vec2.Zero, e.LockAngle, true);
                    e.HasTelegraph = true;
                    e.Telegraph = new EnemyTelegraph
                    {
                        Kind = "laser_lock",
                        Progress = MathUtil.Clamp(1f - e.AiTimer / 0.25f, 0f, 1f),
                        Angle = e.LockAngle,
                        Locked = true
                    };
                    if (e.AiTimer <= 0f)
                    {
                        Fire.Shoot(e.Id, e.Kind, e.Position, e.Radius, e.Angle, ship, e.LockAngle, events: events);
                        e.PushVelocity -= Vec2.FromAngle(e.LockAngle) * 95f;
                        e.HasTelegraph = false;
                        e.AiState = "recoil";
                        e.AiTimer = 0.30f;
                    }
                }
                else
                {
                    e.HasTelegraph = false;
                    Pilot(e, dt, Vec2.Zero, e.LockAngle, false);
                    if (e.AiTimer <= 0f)
                    {
                        if ((rng?.NextFloat() ?? 0f) < 0.5f) e.StrafeDir = -e.StrafeDir;
                        e.AiState = "reposition";
                        e.AiTimer = 1.2f + (rng?.NextFloat() ?? 0.3f) * 0.8f;
                    }
                }
            }
            else if (e.Kind == KindObtuse)
            {
                Vec2 away = (e.Position - targetPos);
                float baseA = away.LengthSquared > 1e-4f ? away.ToAngle() : e.Angle;
                float tA = baseA + e.StrafeDir * 0.49f;
                Vec2 vantage = new Vec2(
                    MathUtil.Clamp((targetPos.X + MathF.Cos(tA) * 285f) * 0.70f + ArenaWidth * 0.15f, 80f, ArenaWidth - 80f),
                    MathUtil.Clamp((targetPos.Y + MathF.Sin(tA) * 285f) * 0.70f + ArenaHeight * 0.15f, 80f, ArenaHeight - 80f));

                if (e.AiState == "advance")
                {
                    e.HasTelegraph = false;
                    FlyTo(e, dt, vantage, e.MaxSpeed * 0.58f, e.Separation);
                    if (e.AiTimer <= 0f && CanStartAttack(e))
                    {
                        NotifyAttackStarted(e);
                        e.AiState = "telegraph";
                        e.AiTimer = 0.38f;
                    }
                }
                else if (e.AiState == "telegraph")
                {
                    FlyTo(e, dt, vantage, e.MaxSpeed * 0.34f, e.Separation);
                    e.HasTelegraph = true;
                    e.Telegraph = new EnemyTelegraph
                    {
                        Kind = "curtain",
                        Progress = MathUtil.Clamp(1f - e.AiTimer / 0.38f, 0f, 1f),
                        Angle = aimToTarget
                    };
                    if (e.AiTimer <= 0f)
                    {
                        Fire.Shoot(e.Id, e.Kind, e.Position, e.Radius, e.Angle, ship, aimToTarget, events: events);
                        e.HasTelegraph = false;
                        e.AiState = "firing";
                        e.AiTimer = 1.1f;
                    }
                }
                else
                {
                    e.HasTelegraph = false;
                    FlyTo(e, dt, vantage, e.MaxSpeed * 0.40f, e.Separation);
                    if (e.AiTimer <= 0f)
                    {
                        if ((rng?.NextFloat() ?? 0f) < 0.4f) e.StrafeDir = -e.StrafeDir;
                        e.AiState = "advance";
                        e.AiTimer = 1.55f + (rng?.NextFloat() ?? 0.3f) * 0.65f;
                    }
                }
            }
            else // SPINNER
            {
                if (e.AiState == "drift")
                {
                    e.HasTelegraph = false;
                    FlyTo(e, dt, e.Anchor, e.MaxSpeed * 0.62f, e.Separation);
                    if (e.AiTimer <= 0f && CanStartAttack(e))
                    {
                        NotifyAttackStarted(e);
                        e.AttackIndex++;
                        e.NextPattern = (e.AttackIndex % 2 == 1) ? "spiral" : "ring";
                        e.TelegraphDuration = e.NextPattern == "spiral" ? 0.45f : 0.50f;
                        e.AiState = "telegraph";
                        e.AiTimer = e.TelegraphDuration;
                    }
                }
                else if (e.AiState == "telegraph")
                {
                    Pilot(e, dt, Vec2.Zero, e.Angle + e.StrafeDir * 0.45f, false);
                    e.HasTelegraph = true;
                    e.Telegraph = new EnemyTelegraph
                    {
                        Kind = e.NextPattern,
                        Progress = MathUtil.Clamp(1f - e.AiTimer / MathF.Max(0.1f, e.TelegraphDuration), 0f, 1f),
                        Angle = e.Angle
                    };
                    if (e.AiTimer <= 0f)
                    {
                        Fire.Shoot(e.Id, e.Kind, e.Position, e.Radius, e.Angle, ship, e.Angle, pattern: e.NextPattern, events: events);
                        e.HasTelegraph = false;
                        e.AiState = "firing";
                        e.AiTimer = 1.05f;
                    }
                }
                else
                {
                    e.HasTelegraph = false;
                    Pilot(e, dt, Vec2.Zero, e.Angle + e.StrafeDir * 0.45f, false);
                    if (e.AiTimer <= 0f)
                    {
                        e.AiState = "drift";
                        e.AiTimer = 1.35f + (rng?.NextFloat() ?? 0.3f) * 0.65f;
                    }
                }
            }
        }

        private void OrbitTarget(EnemyState e, float dt, Vec2 targetPos, float speedMult)
        {
            Vec2 away = e.Position - targetPos;
            float baseBearing = away.LengthSquared > 1e-4f ? away.ToAngle() : e.Angle;
            float orbitA = baseBearing + e.StrafeDir * 0.73f;
            Vec2 tx = new Vec2(
                MathUtil.Clamp(targetPos.X + MathF.Cos(orbitA) * e.OrbitRadius, 60f, ArenaWidth - 60f),
                MathUtil.Clamp(targetPos.Y + MathF.Sin(orbitA) * e.OrbitRadius, 60f, ArenaHeight - 60f));
            FlyTo(e, dt, tx, e.MaxSpeed * speedMult, e.Separation);
        }

        private static void FlyTo(EnemyState e, float dt, Vec2 target, float maxSpd, Vec2 steer)
        {
            Vec2 d = target - e.Position;
            float dist = d.Length;
            Vec2 desired = (dist > 4f ? (d / dist) * MathF.Min(maxSpd, dist * 1.8f) : Vec2.Zero) + steer;
            float desiredAngle = desired.LengthSquared > 1e-4f ? desired.ToAngle() : e.Angle;
            Pilot(e, dt, desired, desiredAngle, false);
        }

        private static void Pilot(EnemyState e, float dt, Vec2 desiredVel, float desiredAngle, bool brake)
        {
            float diff = MathUtil.ShortestAngleDiff(e.Angle, desiredAngle);
            float maxTurn = e.TurnSpeed * dt;
            e.Angle = MathUtil.PositiveMod(e.Angle + MathUtil.Clamp(diff, -maxTurn, maxTurn), MathUtil.Tau);

            if (brake)
            {
                e.Velocity *= MathF.Exp(-e.Brake * dt);
            }
            else if (desiredVel.LengthSquared > 1e-4f)
            {
                Vec2 dv = desiredVel - e.Velocity;
                float dvLen = dv.Length;
                float accel = e.Thrust * dt;
                if (dvLen > accel && dvLen > 0f)
                    e.Velocity += (dv / dvLen) * accel;
                else
                    e.Velocity = desiredVel;
                if (e.Velocity.LengthSquared > e.MaxSpeed * e.MaxSpeed)
                    e.Velocity = e.Velocity.Normalized * e.MaxSpeed;
            }
            e.Position += e.Velocity * dt;
        }

        private static float SmoothAngle(float cur, float target, float rate, float dt)
        {
            float diff = MathUtil.ShortestAngleDiff(cur, target);
            float lim = rate * dt;
            return MathUtil.PositiveMod(cur + MathUtil.Clamp(diff, -lim, lim), MathUtil.Tau);
        }

        private bool CheckPlayerContact(EnemyState e, int enemyIdx, ShipState ship, float dt, ArenaBounds arena, SimEventBuffer events)
        {
            if (ship == null || ship.IsDestroyed || IsIntangible(e) || ship.IsInvulnerable)
            {
                e.ContactRadius = 0f;
                e.NearMiss = default;
                return false;
            }

            float radius = e.ContactRadius > 0f ? e.ContactRadius : (ship.HitRadius + e.Radius);
            Vec2 shipVel = ship.WorldVelocity + ship.ExternalPushVelocity;
            Vec2 rx = e.PrevPosition - ship.PrevPosition;
            Vec2 relV = (e.Position - e.PrevPosition) - (arena.WrappedDelta(ship.PrevPosition, ship.Position));
            rx = arena.WrappedDelta(Vec2.Zero, rx);

            bool collided = e.ContactRadius > 0f;
            bool hasHit = Collision2D.CircleEntry(rx, relV, radius, out float tHit);
            if (hasHit)
            {
                collided = true;
                if (!ship.HasShield && !ship.IsInvulnerable && e.CollisionCooldown <= 0f)
                {
                    Vec2 contactRel = rx + relV * tHit;
                    Vec2 knock = -contactRel;
                    Vec2 n = knock.LengthSquared > 1e-6f ? knock.Normalized : new Vec2(1f, 0f);
                    ComputeCollisionDamage(ship, e, shipVel, e.Velocity + e.PushVelocity, n, out int playerDmg, out int enemyDmg);
                    if (playerDmg > 0 || enemyDmg > 0)
                    {
                        e.CollisionCooldown = CollisionCooldown;
                        bool destroyed = enemyDmg > 0 && DamageAtIndex(enemyIdx, enemyDmg, events);
                        if (playerDmg > 0)
                        {
                            float knockMult = destroyed ? CollisionRamKillKnockMult : 1f;
                            ShipPhysics.TakeDamage(ship, playerDmg, n, knockMult, events);
                            Gladiator?.SyncPlayerDamage(ship);
                        }
                        if (destroyed) return true;
                    }
                }
            }

            Vec2 endRel = rx + relV;
            float endDist = endRel.Length;
            e.ContactRadius = (!ship.IsInvulnerable && endDist <= radius) ? radius : 0f;

            if (Gladiator != null && !ship.IsDestroyed)
            {
                float minDist = Collision2D.ClosestDistance(rx, relV, out _);
                float relSpd = dt > 1e-6f ? (relV.Length / dt) : 0f;
                Gladiator.TrackNearMiss(ref e.NearMiss, minDist, endDist, radius, relSpd, ScoreCategory.Aerobatics, collided, e.Position, events);
            }
            return false;
        }

        public static void ComputeCollisionDamage(
            ShipState ship,
            EnemyState enemy,
            Vec2 shipVel,
            Vec2 enemyVel,
            Vec2 n,
            out int playerDamage,
            out int enemyDamage)
        {
            playerDamage = 0;
            enemyDamage = 0;
            if (n.LengthSquared < 1e-6f) return;
            n = n.Normalized;

            float closing = MathF.Max(0f, -Vec2.Dot(shipVel - enemyVel, n));
            if (closing < CollisionMinSpeed) return;

            float speedFactor = MathF.Min(
                CollisionMaxSpeedFactor,
                MathF.Pow((closing - CollisionMinSpeed) / CollisionRefSpeed, CollisionSpeedExponent));

            float playerIn = MathF.Max(0f, -Vec2.Dot(shipVel, n));
            float enemyIn = MathF.Max(0f, Vec2.Dot(enemyVel, n));
            float pMass = MathF.Max(ShipConstants.MinMass, ship?.Mass ?? ShipConstants.DefaultMass);
            float eMass = MathF.Max(0.1f, enemy?.Mass ?? 1f);

            float pPlayer = pMass * (CollisionMomentumBaseSpeed + playerIn);
            float pEnemy = eMass * (CollisionMomentumBaseSpeed + enemyIn);
            float pSum = pPlayer + pEnemy;
            float ratioToEnemy = pSum > 0f ? (2f * pPlayer / pSum) : 1f;
            float ratioToPlayer = pSum > 0f ? (2f * pEnemy / pSum) : 1f;

            float rawEnemy = CollisionEnemyDamageScale * speedFactor * MathF.Sqrt(pMass / CollisionRefMass) * ratioToEnemy;
            float rawPlayer = CollisionPlayerDamageScale * speedFactor * MathF.Sqrt(eMass / CollisionRefMass) * ratioToPlayer;
            enemyDamage = rawEnemy > 0f ? Math.Max(1, (int)MathF.Floor(rawEnemy + 0.5f)) : 0;
            playerDamage = rawPlayer > 0f ? Math.Max(1, (int)MathF.Floor(rawPlayer + 0.5f)) : 0;
        }

        private bool ResolvePlayerOverlap(ShipState ship, ArenaBounds arena)
        {
            float shipR = ship.HitRadius;
            float invShip = 1f / MathF.Max(0.1f, ship.Mass);
            bool moved = false;

            for (int i = 0; i < _items.Count; i++)
            {
                var e = _items[i];
                if (IsIntangible(e)) continue;
                float minDist = shipR + e.Radius;
                Vec2 d = arena.WrappedDelta(e.Position, ship.Position);
                float dSq = d.LengthSquared;
                if (dSq >= minDist * minDist) continue;

                float dist = MathF.Sqrt(dSq);
                Vec2 n = dist > 1e-6f ? (d / dist) : new Vec2(1f, 0f);
                float overlap = minDist - dist;
                float invE = 1f / MathF.Max(0.1f, e.Mass);
                float invSum = invShip + invE;
                float shareS = invShip / invSum;
                float shareE = invE / invSum;

                ship.DisplaceWrapped(n * (overlap * shareS), arena.Width, arena.Height);
                e.Position -= n * (overlap * shareE);

                if (_contactedScratch.Add(i))
                {
                    Vec2 sNoKnock = ship.Velocity + ship.WrapVelocity + ship.ExternalPushVelocity;
                    Vec2 sFull = sNoKnock + ship.KnockbackVelocity;
                    Vec2 eVel = e.Velocity + e.PushVelocity;
                    float relNoKnock = Vec2.Dot(sNoKnock - eVel, n);
                    float relFull = Vec2.Dot(sFull - eVel, n);
                    float targetSep = MathF.Min(260f, 110f + MathF.Max(0f, -relNoKnock) * 0.30f);

                    float eImpulse = MathF.Max(110f * shareE, (targetSep - relNoKnock) * shareE);
                    e.PushVelocity -= n * eImpulse;
                    if (e.PushVelocity.LengthSquared > 240f * 240f)
                        e.PushVelocity = e.PushVelocity.Normalized * 240f;

                    if (relFull < targetSep)
                        ship.AddPush(n * ((targetSep - relFull) * shareS), 260f);
                }
                moved = true;
            }
            return moved;
        }

        private void HandleEnemyKilled(EnemyState killed)
        {
            for (int i = _waveTriggers.Count - 1; i >= 0; i--)
            {
                var tr = _waveTriggers[i];
                if (tr.Triggered >= tr.MaxTriggers) continue;
                bool kindOk = !tr.Kind.HasValue || tr.Kind.Value == killed.Kind;
                bool waveOk = !tr.WaveNumber.HasValue || killed.WaveNumber == tr.WaveNumber.Value;
                if (!kindOk || !waveOk) continue;

                tr.Count++;
                if (tr.Count >= tr.Threshold)
                {
                    tr.Count = 0;
                    tr.Triggered++;
                    if (tr.Batches != null)
                    {
                        for (int b = 0; b < tr.Batches.Count; b++)
                            EnqueueBatch(tr.Batches[b].Delay, tr.Batches[b].Spawns, tr.WaveNumber ?? CurrentWave, "trigger", tr.PrimaryEdge);
                    }
                    if (tr.Triggered >= tr.MaxTriggers)
                        _waveTriggers.RemoveAt(i);
                }
            }
        }

        private void EnqueueBatch(float delay, List<EnemySpawnSpec> spawns, int waveNum, string waveTheme, int primaryEdge)
        {
            if (spawns == null || spawns.Count == 0) return;
            var pb = new PendingBatchRuntime
            {
                Delay = MathF.Max(0f, delay),
                WaveNumber = waveNum,
                WaveTheme = waveTheme,
                PrimaryEdge = primaryEdge
            };
            pb.Spawns.AddRange(spawns);
            _pendingSpawns.Add(pb);
        }

        private void UpdatePendingSpawns(float dt, ShipState ship, Xoshiro128StarStar rng)
        {
            if (_pendingSpawns.Count == 0) return;

            if (_items.Count == 0 && !Bosses.HasActiveBoss)
            {
                float minDelay = float.PositiveInfinity;
                for (int i = 0; i < _pendingSpawns.Count; i++)
                    if (_pendingSpawns[i].Delay < minDelay) minDelay = _pendingSpawns[i].Delay;
                if (minDelay > 0f && !float.IsInfinity(minDelay))
                {
                    for (int i = 0; i < _pendingSpawns.Count; i++)
                        _pendingSpawns[i].Delay = MathF.Max(0f, _pendingSpawns[i].Delay - minDelay);
                }
            }

            for (int i = _pendingSpawns.Count - 1; i >= 0; i--)
            {
                var p = _pendingSpawns[i];
                p.Delay = MathF.Max(0f, p.Delay - dt);
                if (p.Delay <= 0f)
                {
                    SpawnBatch(ship, p.Spawns, p.WaveNumber, p.WaveTheme, p.PrimaryEdge, rng);
                    _pendingSpawns.RemoveAt(i);
                }
            }
        }

        private void SpawnBatch(ShipState ship, List<EnemySpawnSpec> specs, int waveNum, string theme, int primaryEdge, Xoshiro128StarStar rng)
        {
            if (specs == null || specs.Count == 0) return;
            _occupiedScratch.Clear();
            for (int i = 0; i < _items.Count; i++)
                _occupiedScratch.Add(_items[i].Position);

            for (int i = 0; i < specs.Count; i++)
            {
                if (_items.Count >= EffectiveMaxCount) break;
                var sp = specs[i];
                if (sp.Kind == KindWedge && CountActiveByKind(KindWedge) >= MaxActiveWedges) continue;

                if (sp.IsEdge)
                {
                    int edge = ResolveEdge(sp.Edge, primaryEdge, rng);
                    ComputeEdgeStagingPose(edge, sp.T, sp.Speed, sp.Extra, out Vec2 pos, out float angle, out float entryTime);
                    SpawnEnemy(sp.Kind, pos, Vec2.Zero, angle, 0f, EdgeWarningDuration, entryTime, edge, waveNum, theme, sp.Slot, sp.AiDelay);
                }
                else
                {
                    Vec2 warpPos = FindSafeWarpPoint(ship, sp.Rx, sp.Ry, rng);
                    _occupiedScratch.Add(warpPos);
                    float lookAngle = ship != null ? (ship.Position - warpPos).ToAngle() : 0f;
                    SpawnEnemy(sp.Kind, warpPos, Vec2.Zero, lookAngle, WarpDuration, 0f, 0f, 0, waveNum, theme, sp.Slot, sp.AiDelay);
                }
            }
        }

        private void ComputeEdgeStagingPose(int edge, float tAlong, float speed, float extraDist, out Vec2 pos, out float angle, out float entryTime)
        {
            float margin = 44f + extraDist;
            float t = MathUtil.Clamp(tAlong, 0.14f, 0.86f);
            float spd = MathF.Max(60f, speed);
            if (edge == 1) // left
            {
                pos = new Vec2(-margin, t * ArenaHeight);
                angle = 0f;
            }
            else if (edge == 2) // right
            {
                pos = new Vec2(ArenaWidth + margin, t * ArenaHeight);
                angle = MathUtil.Pi;
            }
            else if (edge == 3) // top (+Y)
            {
                pos = new Vec2(t * ArenaWidth, ArenaHeight + margin);
                angle = 3f * MathUtil.Pi * 0.5f;
            }
            else // bottom (-Y)
            {
                pos = new Vec2(t * ArenaWidth, -margin);
                angle = MathUtil.Pi * 0.5f;
            }
            entryTime = (margin + 56f) / spd;
        }

        private Vec2 FindSafeWarpPoint(ShipState ship, float? rx, float? ry, Xoshiro128StarStar rng)
        {
            const float margin = 95f;
            float minX = margin, maxX = MathF.Max(margin + 10f, ArenaWidth - margin);
            float minY = margin, maxY = MathF.Max(margin + 10f, ArenaHeight - margin);
            Vec2 sPos = ship?.Position ?? new Vec2(ArenaWidth * 0.5f, ArenaHeight * 0.5f);

            bool IsClear(Vec2 p)
            {
                if ((p - sPos).LengthSquared < 280f * 280f) return false;
                for (int i = 0; i < _occupiedScratch.Count; i++)
                    if ((p - _occupiedScratch[i]).LengthSquared < 90f * 90f) return false;
                return true;
            }

            if (rx.HasValue && ry.HasValue)
            {
                var c = new Vec2(MathUtil.Clamp(ArenaWidth * rx.Value, minX, maxX), MathUtil.Clamp(ArenaHeight * (1f - ry.Value), minY, maxY));
                if (IsClear(c)) return c;
            }

            float baseA = (new Vec2(ArenaWidth * 0.5f, ArenaHeight * 0.5f) - sPos).ToAngle() + ((rng?.NextFloat() ?? 0.5f) - 0.5f) * 0.7f;
            for (int attempt = 0; attempt < 12; attempt++)
            {
                float a = baseA + attempt * (MathUtil.Tau / 12f);
                float dist = 310f + (attempt % 3) * 35f;
                var candidate = new Vec2(
                    MathUtil.Clamp(sPos.X + MathF.Cos(a) * dist, minX, maxX),
                    MathUtil.Clamp(sPos.Y + MathF.Sin(a) * dist, minY, maxY));
                if (IsClear(candidate)) return candidate;
            }
            return new Vec2(MathUtil.Clamp(ArenaWidth - sPos.X, minX, maxX), MathUtil.Clamp(ArenaHeight - sPos.Y, minY, maxY));
        }

        private static int ResolveEdge(string edgeName, int primaryEdge, Xoshiro128StarStar rng)
        {
            return edgeName switch
            {
                "left" => 1,
                "right" => 2,
                "top" => 3,
                "bottom" => 4,
                "opposite" => primaryEdge switch { 1 => 2, 2 => 1, 3 => 4, _ => 3 },
                "random" => rng != null ? rng.RangeInt(1, 5) : 1,
                _ => primaryEdge > 0 ? primaryEdge : 1
            };
        }

        private void UpdateDeathEffects(float dt)
        {
            for (int i = _deathBursts.Count - 1; i >= 0; i--)
            {
                var b = _deathBursts[i];
                b.Age += dt;
                if (b.Age >= b.Duration)
                {
                    _deathBursts[i] = _deathBursts[_deathBursts.Count - 1];
                    _deathBursts.RemoveAt(_deathBursts.Count - 1);
                }
                else _deathBursts[i] = b;
            }

            for (int i = _deathParticles.Count - 1; i >= 0; i--)
            {
                var p = _deathParticles[i];
                p.Age += dt;
                if (p.Age >= p.Lifetime)
                {
                    _deathParticles[i] = _deathParticles[_deathParticles.Count - 1];
                    _deathParticles.RemoveAt(_deathParticles.Count - 1);
                }
                else
                {
                    float damp = MathF.Exp(-p.Drag * dt);
                    p.Velocity *= damp;
                    p.Position += p.Velocity * dt;
                    p.Angle += p.Spin * dt;
                    _deathParticles[i] = p;
                }
            }
        }

        public static void GetDeathColor(int kind, out float r, out float g, out float b)
        {
            switch (kind)
            {
                case KindWedge: r = 1.0f; g = 0.588f; b = 0.471f; break;
                case KindEquilateral: r = 1.0f; g = 0.24f; b = 0.62f; break;
                case KindObtuse: r = 1.0f; g = 0.78f; b = 0.28f; break;
                default: r = 0.76f; g = 0.45f; b = 1.0f; break;
            }
        }

        private void InitArchetypes(EnemyTypeDatabase db)
        {
            _specs[0] = FromDb(db, "WEDGE", 1, 16f, 1.0f, 94f, 3.0f, 285f, 5.0f, 500f, 55f, 110f, 32f, 40f, 100f,
                new[] { 0f, 15f, 10f, -10f, 0f, -5f, -10f, -10f });
            _specs[1] = FromDb(db, "EQUILATERAL", 2, 24f, 1.8f, 78f, 3.5f, 255f, 2.5f, 320f, 120f, 185f, 40f, 70f, 200f,
                new[] { 0f, 24f, -20.78461f, -12f, 20.78461f, -12f });
            _specs[2] = FromDb(db, "OBTUSE", 3, 28f, 3.0f, 62f, 2.5f, 218f, 4.0f, 200f, 195f, 290f, 48f, 100f, 500f,
                new[] { 0f, 12f, -26f, -10f, 26f, -10f });
            _specs[3] = FromDb(db, "SPINNER", 4, 22f, 2.0f, 0f, 2.8f, 180f, 3.0f, 160f, 170f, 280f, 40f, 85f, 350f,
                new[] { 0f, 22f, 16f, 6f, 22f, 0f, 16f, -6f, 0f, -22f, -16f, -6f, -22f, 0f, -16f, 6f });
        }

        private static EnemyArchetypeSpec FromDb(
            EnemyTypeDatabase db, string name, int kind, float r, float mass, float evade, float turn,
            float thrust, float brake, float maxSpd, float pMin, float pMax, float arr, float power, float hp, float[] verts)
        {
            EnemyTypeDef def = db?.Get(name);
            return new EnemyArchetypeSpec
            {
                Kind = kind,
                Name = def?.Name ?? name,
                Radius = def != null && def.Radius > 0f ? def.Radius : r,
                Mass = def != null && def.Mass > 0f ? def.Mass : mass,
                EvadeSpeed = def?.EvadeSpeed ?? evade,
                TurnSpeed = def != null && def.TurnSpeed > 0f ? def.TurnSpeed : turn,
                Thrust = def != null && def.Thrust > 0f ? def.Thrust : thrust,
                Brake = def != null && def.Brake > 0f ? def.Brake : brake,
                MaxSpeed = def != null && def.MaxSpeed > 0f ? def.MaxSpeed : maxSpd,
                PatrolMin = def != null && def.PatrolMin > 0f ? def.PatrolMin : pMin,
                PatrolMax = def != null && def.PatrolMax > 0f ? def.PatrolMax : pMax,
                ArrivalRadius = def != null && def.ArrivalRadius > 0f ? def.ArrivalRadius : arr,
                CombatPower = def != null && def.CombatPower > 0f ? def.CombatPower : power,
                MaxHp = def != null && def.MaxHp > 0f ? def.MaxHp : hp,
                Vertices = (def?.Vertices != null && def.Vertices.Length >= 6) ? def.Vertices : verts
            };
        }

        private void BuildStage1Blueprints()
        {
            static EnemySpawnSpec Warp(int k, float rx, float ry, int slot = 1, float delay = 0f) =>
                new EnemySpawnSpec { Kind = k, IsEdge = false, Rx = rx, Ry = ry, Slot = slot, AiDelay = delay };

            static EnemySpawnSpec Edge(int k, string edge, float t, float spd, float extra = 0f, int slot = 1, float delay = 0f) =>
                new EnemySpawnSpec { Kind = k, IsEdge = true, Edge = edge, T = t, Speed = spd, Extra = extra, Slot = slot, AiDelay = delay };

            for (int w = 0; w < 18; w++)
            {
                int waveNum = w + 1;
                if (waveNum == 18)
                {
                    _stage1Waves[w] = new WaveBlueprint { Name = "boss_wave", IsBoss = true };
                }
                else if (waveNum <= 2)
                {
                    _stage1Waves[w] = new WaveBlueprint
                    {
                        Name = $"s1_w{waveNum:00}_equilateral_intro",
                        Interval = 14f,
                        Batches =
                        {
                            new WaveBatchSpec { Delay = 0f, Spawns = { Warp(KindEquilateral, 0.28f, 0.30f, -1, 0.15f), Warp(KindEquilateral, 0.72f, 0.68f, 1, 0.45f) } },
                            new WaveBatchSpec { Delay = 3.2f, Spawns = { Warp(KindEquilateral, 0.50f, 0.24f, 1, 0.25f) } }
                        }
                    };
                }
                else if (waveNum <= 5)
                {
                    _stage1Waves[w] = new WaveBlueprint
                    {
                        Name = $"s1_w{waveNum:00}_wedge_harass",
                        Interval = 15f,
                        Batches =
                        {
                            new WaveBatchSpec { Delay = 0f, Spawns = { Warp(KindEquilateral, 0.32f, 0.30f, -1, 0.15f), Warp(KindEquilateral, 0.68f, 0.70f, 1, 0.45f) } },
                            new WaveBatchSpec { Delay = 2.0f, Spawns = { Edge(KindWedge, "primary", 0.30f, 275f, 0f, -1, 0.10f), Edge(KindWedge, "primary", 0.52f, 280f, 28f, 1, 0.30f), Edge(KindWedge, "primary", 0.74f, 275f, 56f, -1, 0.50f) } },
                            new WaveBatchSpec { Delay = 4.4f, Spawns = { Edge(KindWedge, "opposite", 0.36f, 280f, 0f, 1, 0.15f), Edge(KindWedge, "opposite", 0.64f, 280f, 28f, -1, 0.40f) } }
                        }
                    };
                }
                else if (waveNum <= 11)
                {
                    _stage1Waves[w] = new WaveBlueprint
                    {
                        Name = $"s1_w{waveNum:00}_obtuse_vanguard",
                        Interval = 17f,
                        Batches =
                        {
                            new WaveBatchSpec { Delay = 0f, Spawns = { Warp(KindObtuse, 0.50f, 0.34f, 1, 0.10f), Warp(KindEquilateral, 0.26f, 0.66f, -1, 0.35f), Warp(KindEquilateral, 0.74f, 0.66f, 1, 0.60f) } },
                            new WaveBatchSpec { Delay = 3.0f, Spawns = { Edge(KindWedge, "primary", 0.34f, 280f, 0f, -1, 0.10f), Edge(KindWedge, "opposite", 0.66f, 280f, 0f, 1, 0.35f) } }
                        },
                        Triggers =
                        {
                            new WaveKillTriggerSpec
                            {
                                Kind = KindObtuse, Threshold = 1, MaxTriggers = 1,
                                Batches = { new WaveBatchSpec { Delay = 0.25f, Spawns = { Edge(KindWedge, "left", 0.35f, 285f, 0f, -1), Edge(KindWedge, "right", 0.65f, 285f, 0f, 1) } } }
                            }
                        }
                    };
                }
                else
                {
                    _stage1Waves[w] = new WaveBlueprint
                    {
                        Name = $"s1_w{waveNum:00}_spinner_assault",
                        Interval = 18f,
                        Batches =
                        {
                            new WaveBatchSpec { Delay = 0f, Spawns = { Warp(KindSpinner, 0.50f, 0.36f, 1, 0.10f), Warp(KindEquilateral, 0.26f, 0.68f, -1, 0.35f), Warp(KindEquilateral, 0.74f, 0.68f, 1, 0.60f) } },
                            new WaveBatchSpec { Delay = 2.8f, Spawns = { Warp(KindObtuse, 0.72f, 0.66f, 1, 0.20f), Edge(KindWedge, "left", 0.30f, 285f, 0f, -1), Edge(KindWedge, "right", 0.70f, 285f, 0f, 1) } }
                        }
                    };
                }
            }
        }

        private static WaveBlueprint BuildStage2PlusWave(int globalWave, int levelIdx)
        {
            if (globalWave >= 18) return new WaveBlueprint { Name = "boss_wave", IsBoss = true };
            return new WaveBlueprint
            {
                Name = $"l{levelIdx}_w{globalWave:00}_escalated",
                Interval = 16f,
                Batches =
                {
                    new WaveBatchSpec
                    {
                        Delay = 0f,
                        Spawns =
                        {
                            new EnemySpawnSpec { Kind = globalWave >= 6 ? KindObtuse : KindEquilateral, IsEdge = false, Rx = 0.28f, Ry = 0.34f, Slot = -1, AiDelay = 0.1f },
                            new EnemySpawnSpec { Kind = globalWave >= 8 ? KindSpinner : KindEquilateral, IsEdge = false, Rx = 0.72f, Ry = 0.34f, Slot = 1, AiDelay = 0.3f },
                            new EnemySpawnSpec { Kind = KindWedge, IsEdge = true, Edge = "primary", T = 0.35f, Speed = 290f, Slot = -1 },
                            new EnemySpawnSpec { Kind = KindWedge, IsEdge = true, Edge = "opposite", T = 0.65f, Speed = 290f, Slot = 1 }
                        }
                    }
                }
            };
        }
    }
}
