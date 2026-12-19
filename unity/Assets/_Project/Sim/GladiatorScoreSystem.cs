using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public enum ScoreCategory
    {
        Destroy,
        MissileDodge,
        Aerobatics
    }

    public struct ScoreCategoryStat
    {
        public int Score;
        public int Points;
        public int Count;
    }

    public struct ScorePopup
    {
        public ScoreCategory Category;
        public int Points;
        public Vec2 Position;
        public float Age;
        public float Duration;
        public bool Fever;
    }

    public struct FeverBurstEffect
    {
        public Vec2 Position;
        public float Age;
        public float Duration;
    }

    public struct FeverSparkEffect
    {
        public Vec2 Position;
        public Vec2 Velocity;
        public float Age;
        public float Duration;
        public float Size;
        public bool Gold;
    }

    public struct NearMissTracker
    {
        public bool Active;
        public bool Collided;
        public float MinClearance;
        public float RelativeSpeed;
        public Vec2 Position;
        public int Epoch;
    }

    public sealed class StageSettlementReport
    {
        public int StageNumber;
        public string ClearReason;
        public bool Completed;
        public int CombatScore;
        public int BasePoints;
        public int FeverBonus;
        public ScoreCategoryStat Destroy;
        public ScoreCategoryStat MissileDodge;
        public ScoreCategoryStat Aerobatics;
        public float? Accuracy;
        public bool AccuracyNoShots;
        public float AccuracyMultiplier;
        public float StageMultiplier;
        public float TotalMultiplier;
        public int BonusPoints;
        public int FinalPoints;
        public int RunSettledTotal;
    }

    /// <summary>
    /// Gladiator combat scoring, near-miss aerobatics/bullet graze detection,
    /// Fever 2x overdrive loop, and stage settlement matching src/combat/gladiator.lua.
    /// </summary>
    public sealed class GladiatorScoreSystem
    {
        public const int KillBase = 10;
        public const int EvasionBase = 10;
        public const float MissileMargin = 45f;
        public const float AerobaticsMargin = 35f;
        public const float ExitHysteresis = 10f;
        public const float MinRelativeSpeed = 150f;
        public const float ReferenceSpeed = 300f;
        public const float NoticeDuration = 1.6f;
        public const float PopupDuration = 1.05f;
        public const float PopupRise = 26f;
        public const float HitLockoutDuration = 0.3f;
        public const float MissileSettleDuration = 0.2f;
        public const float FeverWindow = 1.0f;
        public const int FeverThreshold = 30;
        public const float FeverMinDuration = 5.0f;
        public const float FeverSustainRate = 50f;
        public const float FeverCooldownDuration = 5.0f;
        public const int FeverMultiplier = 2;
        public const float FeverFlashDuration = 0.75f;
        public const float BaseConversionRate = 1.0f;
        public const float AccuracyBaseMultiplier = 0.5f;

        private struct RecentGain
        {
            public float Time;
            public int Points;
        }

        private struct MissileSituation
        {
            public bool Active;
            public float MinClearance;
            public float RelativeSpeed;
            public Vec2 Position;
            public int Epoch;
            public float QuietTime;
            public string Label;
        }

        private struct PendingEvasion
        {
            public ScoreCategory Category;
            public float Clearance;
            public float RelativeSpeed;
            public Vec2 Position;
            public string Label;
        }

        public int Total { get; private set; }
        public int CombatScore { get; private set; }
        public int SettledPoints { get; private set; }
        public float ConversionRate { get; set; } = BaseConversionRate;
        public float ScoreMultiplier { get; set; } = 1.0f;
        public int EvasionCount { get; private set; }

        public ScoreCategoryStat DestroyStats;
        public ScoreCategoryStat MissileDodgeStats;
        public ScoreCategoryStat AerobaticsStats;

        // Per-stage accumulators
        public int StageNumber { get; private set; } = 1;
        public int StageCombatScore { get; private set; }
        public int StageBasePoints { get; private set; }
        public int StageFeverBonus { get; private set; }
        public ScoreCategoryStat StageDestroyStats;
        public ScoreCategoryStat StageMissileDodgeStats;
        public ScoreCategoryStat StageAerobaticsStats;
        public bool StageSettled { get; private set; }

        // Fever state
        public bool FeverActive { get; private set; }
        public float FeverDuration { get; private set; }
        public int FeverPoints { get; private set; }
        public float FeverCooldown { get; private set; }
        public float FeverTotalTime { get; private set; }
        public float FeverMaxDuration { get; private set; }
        public float FeverFlash { get; private set; }
        public float FeverAura { get; private set; }
        public float Elapsed { get; private set; }
        public float EvasionLockout { get; private set; }
        public int DamageEpoch { get; private set; }

        public void SetReplayState(int combatScore, int totalPoints, bool feverActive)
        {
            CombatScore = combatScore;
            Total = totalPoints;
            FeverActive = feverActive;
        }
        public string LastEventLabel { get; private set; }
        public int LastEventPoints { get; private set; }
        public float LastEventAge { get; private set; }
        public bool LastEventFever { get; private set; }

        public StageSettlementReport LastSettlement { get; private set; }
        public IReadOnlyList<StageSettlementReport> StageHistory => _stageHistory;
        public IReadOnlyList<ScorePopup> Popups => _popups;
        public List<ScorePopup> GetMutablePopupsForReplay() => _popups;
        public IReadOnlyList<FeverBurstEffect> FeverBursts => _feverBursts;
        public IReadOnlyList<FeverSparkEffect> FeverSparks => _feverSparks;

        private readonly List<StageSettlementReport> _stageHistory = new List<StageSettlementReport>(16);
        private readonly List<ScorePopup> _popups = new List<ScorePopup>(32);
        private readonly List<RecentGain> _recentGains = new List<RecentGain>(32);
        private readonly List<PendingEvasion> _pendingEvasions = new List<PendingEvasion>(16);
        private readonly List<FeverBurstEffect> _feverBursts = new List<FeverBurstEffect>(8);
        private readonly List<FeverSparkEffect> _feverSparks = new List<FeverSparkEffect>(128);

        private int? _lastDamageCount;
        private MissileSituation _missileSituation;
        private bool _batchActive;
        private int _batchEpoch;
        private float _sparkAccumulator;
        private int _sparkSeed;

        public void ResetRun()
        {
            Total = 0;
            CombatScore = 0;
            SettledPoints = 0;
            ConversionRate = BaseConversionRate;
            ScoreMultiplier = 1.0f;
            EvasionCount = 0;

            DestroyStats = default;
            MissileDodgeStats = default;
            AerobaticsStats = default;

            DamageEpoch = 0;
            _lastDamageCount = null;
            EvasionLockout = 0f;
            _missileSituation = default;
            _pendingEvasions.Clear();
            _batchActive = false;
            Elapsed = 0f;
            _popups.Clear();
            _stageHistory.Clear();
            LastSettlement = null;
            LastEventLabel = null;
            LastEventPoints = 0;
            LastEventAge = 0f;
            ClearFever();
            BeginStage(1);
        }

        public void BeginStage(int stageNumber)
        {
            StageNumber = Math.Max(1, stageNumber);
            StageCombatScore = 0;
            StageBasePoints = 0;
            StageFeverBonus = 0;
            StageDestroyStats = default;
            StageMissileDodgeStats = default;
            StageAerobaticsStats = default;
            StageSettled = false;
        }

        public static int ComputeKillPoints(float enemyPower, float playerPower)
        {
            if (enemyPower <= 0f || playerPower <= 0f) return 0;
            return Math.Max(1, (int)MathF.Floor(KillBase * (enemyPower / playerPower) + 0.5f));
        }

        public static int ComputeEvasionPoints(float clearance, float margin, float relativeSpeed)
        {
            if (margin <= 0f || clearance < 0f || clearance > margin) return 0;
            float closeness = MathUtil.Clamp(1f - clearance / margin, 0f, 1f);
            float speedRatio = MathF.Max(0f, relativeSpeed / ReferenceSpeed);
            float mult = 1f + closeness * 0.8f + speedRatio * 0.4f + closeness * speedRatio * 0.8f;
            return Math.Max(EvasionBase, (int)MathF.Floor(EvasionBase * mult + 0.5f));
        }

        public float FeverAverageRate()
        {
            if (!FeverActive || FeverDuration <= 0f) return 0f;
            return FeverPoints / FeverDuration;
        }

        public int RecentPoints()
        {
            PruneRecentGains();
            int sum = 0;
            for (int i = 0; i < _recentGains.Count; i++)
                sum += _recentGains[i].Points;
            return sum;
        }

        public void StartFever(Vec2 position, SimEventBuffer events = null)
        {
            FeverActive = true;
            FeverDuration = 0f;
            FeverPoints = 0;
            _recentGains.Clear();
            FeverFlash = 1f;
            _feverBursts.Add(new FeverBurstEffect
            {
                Position = position,
                Age = 0f,
                Duration = 0.85f
            });
            for (int i = 0; i < 18; i++)
            {
                float angle = (i / 18f) * MathUtil.Tau + (i % 2) * 0.14f;
                float speed = 120f + (i % 3) * 75f;
                _feverSparks.Add(new FeverSparkEffect
                {
                    Position = position,
                    Velocity = new Vec2(MathF.Cos(angle) * speed, MathF.Sin(angle) * speed),
                    Age = 0f,
                    Duration = 0.45f + (i % 3) * 0.14f,
                    Size = 2.5f + (i % 2) * 1.5f,
                    Gold = (i % 3) != 0
                });
            }
            events?.Emit(SimEventType.FeverStart, position);
        }

        public void EndFever(SimEventBuffer events = null, Vec2 pos = default)
        {
            if (!FeverActive) return;
            FeverMaxDuration = MathF.Max(FeverMaxDuration, FeverDuration);
            FeverActive = false;
            FeverDuration = 0f;
            FeverPoints = 0;
            FeverCooldown = FeverCooldownDuration;
            _recentGains.Clear();
            events?.Emit(SimEventType.FeverEnd, pos);
        }

        public void ClearFever()
        {
            if (FeverActive)
                FeverMaxDuration = MathF.Max(FeverMaxDuration, FeverDuration);
            FeverActive = false;
            FeverDuration = 0f;
            FeverPoints = 0;
            FeverCooldown = 0f;
            _recentGains.Clear();
            FeverFlash = 0f;
            FeverAura = 0f;
            _feverBursts.Clear();
            _feverSparks.Clear();
            _sparkAccumulator = 0f;
        }

        public int Award(ScoreCategory category, int rawScore, string label, Vec2 pos, SimEventBuffer events = null)
        {
            if (rawScore <= 0) return 0;

            bool isFever = FeverActive;
            int converted = MathF.Abs(ConversionRate - 1f) > 1e-5f
                ? Math.Max(1, (int)MathF.Floor(rawScore * ConversionRate + 0.5f))
                : rawScore;
            int scaled = MathF.Abs(ScoreMultiplier - 1f) > 1e-5f
                ? Math.Max(1, (int)MathF.Floor(converted * ScoreMultiplier + 0.5f))
                : converted;
            int awarded = isFever ? (scaled * FeverMultiplier) : scaled;

            AddStat(ref DestroyStats, ref MissileDodgeStats, ref AerobaticsStats, category, rawScore, awarded);
            AddStat(ref StageDestroyStats, ref StageMissileDodgeStats, ref StageAerobaticsStats, category, rawScore, awarded);

            CombatScore += rawScore;
            Total += awarded;
            StageCombatScore += rawScore;
            StageBasePoints += awarded;
            if (isFever)
                StageFeverBonus += Math.Max(0, awarded - scaled);

            LastEventLabel = label;
            LastEventPoints = awarded;
            LastEventAge = 0f;
            LastEventFever = isFever;

            SpawnPopup(category, awarded, pos, isFever);

            if (PendingAwakeningTriggers < 4)
                PendingAwakeningTriggers++;

            if (isFever)
            {
                FeverPoints += awarded;
            }
            else if (FeverCooldown <= 0f)
            {
                _recentGains.Add(new RecentGain { Time = Elapsed, Points = rawScore });
                if (RecentPoints() >= FeverThreshold)
                    StartFever(pos, events);
            }

            return awarded;
        }

        public int RecordDestroy(float enemyPower, float playerPower, Vec2 pos, SimEventBuffer events = null)
        {
            int pts = ComputeKillPoints(enemyPower, playerPower);
            return Award(ScoreCategory.Destroy, pts, "DESTROY", pos, events);
        }

        public int RecordMissileDodge(float clearance, float relativeSpeed, Vec2 pos, string label = "MISSILE DODGE", SimEventBuffer events = null)
        {
            if (relativeSpeed < MinRelativeSpeed) return 0;
            int pts = ComputeEvasionPoints(clearance, MissileMargin, relativeSpeed);
            int awarded = Award(ScoreCategory.MissileDodge, pts, label, pos, events);
            if (awarded > 0)
            {
                EvasionCount++;
                events?.Emit(SimEventType.GrazeEvasion, pos, awarded);
            }
            return awarded;
        }

        public int RecordAerobatics(float clearance, float relativeSpeed, Vec2 pos, SimEventBuffer events = null)
        {
            if (relativeSpeed < MinRelativeSpeed) return 0;
            int pts = ComputeEvasionPoints(clearance, AerobaticsMargin, relativeSpeed);
            int awarded = Award(ScoreCategory.Aerobatics, pts, "AEROBATICS", pos, events);
            if (awarded > 0)
            {
                EvasionCount++;
                events?.Emit(SimEventType.GrazeEvasion, pos, awarded);
            }
            return awarded;
        }

        public void SyncPlayerDamage(ShipState ship)
        {
            if (ship == null) return;
            int count = ship.DamageCount;
            if (!_lastDamageCount.HasValue)
            {
                _lastDamageCount = count;
            }
            else if (count > _lastDamageCount.Value)
            {
                _lastDamageCount = count;
                OnPlayerDamaged();
            }
        }

        public void OnPlayerDamaged()
        {
            DamageEpoch++;
            EvasionLockout = MathF.Max(EvasionLockout, HitLockoutDuration);
            _missileSituation = default;
            _pendingEvasions.Clear();
        }

        public bool ObserveMissileThreat(float clearance, float relativeSpeed, Vec2 pos, string label = "MISSILE DODGE")
        {
            if (EvasionLockout > 0f)
            {
                _missileSituation = default;
                return false;
            }
            if (clearance <= 0f || clearance > MissileMargin)
                return false;

            if (relativeSpeed < MinRelativeSpeed)
            {
                if (_missileSituation.Active)
                    _missileSituation.QuietTime = 0f;
                return true;
            }

            if (!_missileSituation.Active || _missileSituation.Epoch != DamageEpoch)
            {
                _missileSituation = new MissileSituation
                {
                    Active = true,
                    MinClearance = clearance,
                    RelativeSpeed = relativeSpeed,
                    Position = pos,
                    Epoch = DamageEpoch,
                    QuietTime = 0f,
                    Label = label ?? "MISSILE DODGE"
                };
            }
            else
            {
                _missileSituation.QuietTime = 0f;
                if (label == "MISSILE DODGE")
                    _missileSituation.Label = "MISSILE DODGE";
                if (clearance < _missileSituation.MinClearance ||
                    (MathF.Abs(clearance - _missileSituation.MinClearance) < 1e-6f && relativeSpeed > _missileSituation.RelativeSpeed))
                {
                    _missileSituation.MinClearance = clearance;
                    _missileSituation.RelativeSpeed = relativeSpeed;
                    _missileSituation.Position = pos;
                }
            }
            return true;
        }

        public int AdvanceMissileSituation(float dt, ShipState ship, bool threatened, SimEventBuffer events = null)
        {
            SyncPlayerDamage(ship);
            if (!_missileSituation.Active) return 0;

            if ((ship != null && ship.IsDestroyed) || _missileSituation.Epoch != DamageEpoch || EvasionLockout > 0f)
            {
                _missileSituation = default;
                return 0;
            }

            if (threatened)
            {
                _missileSituation.QuietTime = 0f;
                return 0;
            }

            _missileSituation.QuietTime += MathF.Max(0f, dt);
            if (_missileSituation.QuietTime < MissileSettleDuration)
                return 0;

            var settled = _missileSituation;
            _missileSituation = default;

            if (_batchActive)
            {
                _pendingEvasions.Add(new PendingEvasion
                {
                    Category = ScoreCategory.MissileDodge,
                    Clearance = settled.MinClearance,
                    RelativeSpeed = settled.RelativeSpeed,
                    Position = settled.Position,
                    Label = settled.Label
                });
                return 0;
            }

            return RecordMissileDodge(settled.MinClearance, settled.RelativeSpeed, settled.Position, settled.Label, events);
        }

        public void BeginEvasionBatch(ShipState ship)
        {
            SyncPlayerDamage(ship);
            _pendingEvasions.Clear();
            _batchActive = true;
            _batchEpoch = DamageEpoch;
        }

        public void EndEvasionBatch(ShipState ship, SimEventBuffer events = null)
        {
            SyncPlayerDamage(ship);
            _batchActive = false;
            if (_pendingEvasions.Count == 0) return;

            if ((ship != null && ship.IsDestroyed) || DamageEpoch != _batchEpoch || EvasionLockout > 0f)
            {
                _pendingEvasions.Clear();
                return;
            }

            for (int i = 0; i < _pendingEvasions.Count; i++)
            {
                var item = _pendingEvasions[i];
                if (item.Category == ScoreCategory.MissileDodge)
                    RecordMissileDodge(item.Clearance, item.RelativeSpeed, item.Position, item.Label, events);
                else
                    RecordAerobatics(item.Clearance, item.RelativeSpeed, item.Position, events);
            }
            _pendingEvasions.Clear();
        }

        public int TrackNearMiss(
            ref NearMissTracker tracker,
            float minDistance,
            float endDistance,
            float hitRadius,
            float relativeSpeed,
            ScoreCategory category,
            bool collided,
            Vec2 pos,
            SimEventBuffer events = null)
        {
            float margin = category == ScoreCategory.MissileDodge ? MissileMargin : AerobaticsMargin;
            float exitDistance = hitRadius + margin + ExitHysteresis;

            if (collided || minDistance <= hitRadius + 1e-6f || EvasionLockout > 0f)
            {
                tracker = endDistance > exitDistance
                    ? default
                    : new NearMissTracker { Active = true, Collided = true };
                return 0;
            }

            if (tracker.Active && (tracker.Collided || tracker.Epoch != DamageEpoch))
            {
                tracker = endDistance > exitDistance
                    ? default
                    : new NearMissTracker { Active = true, Collided = true };
                return 0;
            }

            float clearance = minDistance - hitRadius;
            if (clearance > 0f && clearance <= margin)
            {
                if (!tracker.Active)
                {
                    tracker = new NearMissTracker
                    {
                        Active = true,
                        Collided = false,
                        MinClearance = clearance,
                        RelativeSpeed = relativeSpeed,
                        Position = pos,
                        Epoch = DamageEpoch
                    };
                }
                else if (clearance < tracker.MinClearance ||
                         (MathF.Abs(clearance - tracker.MinClearance) < 1e-6f && relativeSpeed > tracker.RelativeSpeed))
                {
                    tracker.MinClearance = clearance;
                    tracker.RelativeSpeed = relativeSpeed;
                    tracker.Position = pos;
                }
            }

            if (tracker.Active && endDistance > exitDistance)
                return FinishNearMiss(ref tracker, category, pos, events);

            return 0;
        }

        public int FinishNearMiss(ref NearMissTracker tracker, ScoreCategory category, Vec2 fallbackPos, SimEventBuffer events = null)
        {
            if (!tracker.Active) return 0;
            var nm = tracker;
            tracker = default;

            if (nm.Collided || nm.Epoch != DamageEpoch || EvasionLockout > 0f)
                return 0;

            Vec2 p = nm.Position.LengthSquared > 0f ? nm.Position : fallbackPos;
            if (_batchActive)
            {
                _pendingEvasions.Add(new PendingEvasion
                {
                    Category = category,
                    Clearance = nm.MinClearance,
                    RelativeSpeed = nm.RelativeSpeed,
                    Position = p
                });
                return 0;
            }

            return category == ScoreCategory.MissileDodge
                ? RecordMissileDodge(nm.MinClearance, nm.RelativeSpeed, p, "MISSILE DODGE", events)
                : RecordAerobatics(nm.MinClearance, nm.RelativeSpeed, p, events);
        }

        public void Update(float dt, ShipState ship, SimEventBuffer events = null)
        {
            if (dt <= 0f) return;
            Elapsed += dt;

            if (EvasionLockout > 0f)
                EvasionLockout = MathF.Max(0f, EvasionLockout - dt);

            if (FeverActive)
            {
                if (ship != null && ship.IsDestroyed)
                {
                    EndFever(events, ship.Position);
                }
                else
                {
                    float endDuration = MathF.Max(FeverMinDuration, FeverPoints / FeverSustainRate);
                    if (FeverDuration + dt <= endDuration + 1e-6f)
                    {
                        FeverDuration += dt;
                        FeverTotalTime += dt;
                        FeverMaxDuration = MathF.Max(FeverMaxDuration, FeverDuration);
                    }
                    else
                    {
                        float activeStep = MathF.Max(0f, endDuration - FeverDuration);
                        float leftover = dt - activeStep;
                        FeverDuration += activeStep;
                        FeverTotalTime += activeStep;
                        FeverMaxDuration = MathF.Max(FeverMaxDuration, FeverDuration);
                        EndFever(events, ship?.Position ?? Vec2.Zero);
                        FeverCooldown = MathF.Max(0f, FeverCooldown - leftover);
                    }
                }
            }
            else if (FeverCooldown > 0f)
            {
                FeverCooldown = MathF.Max(0f, FeverCooldown - dt);
            }

            PruneRecentGains();

            if (FeverFlash > 0f)
                FeverFlash = MathF.Max(0f, FeverFlash - dt / FeverFlashDuration);

            float targetAura = FeverActive ? 1f : 0f;
            float auraRate = FeverActive ? 6f : 3f;
            FeverAura += (targetAura - FeverAura) * MathF.Min(1f, dt * auraRate);
            if (!FeverActive && FeverAura < 0.005f) FeverAura = 0f;

            if (FeverActive && ship != null && !ship.IsDestroyed)
            {
                _sparkAccumulator += dt * 36f;
                while (_sparkAccumulator >= 1f)
                {
                    _sparkAccumulator -= 1f;
                    _sparkSeed++;
                    float angle = (_sparkSeed * 2.399963f) % MathUtil.Tau;
                    float radius = ship.HitRadius * (0.75f + (_sparkSeed % 4) * 0.12f);
                    Vec2 spPos = ship.Position + new Vec2(MathF.Cos(angle) * radius, MathF.Sin(angle) * radius);
                    Vec2 spVel = -ship.Velocity * 0.35f + new Vec2(MathF.Cos(angle) * 55f, MathF.Sin(angle) * 55f);
                    _feverSparks.Add(new FeverSparkEffect
                    {
                        Position = spPos,
                        Velocity = spVel,
                        Age = 0f,
                        Duration = 0.34f + (_sparkSeed % 3) * 0.08f,
                        Size = 2.0f + (_sparkSeed % 2),
                        Gold = (_sparkSeed % 3) != 0
                    });
                }
            }
            else
            {
                _sparkAccumulator = 0f;
            }

            UpdateVisualEffects(dt);
        }

        public int PendingAwakeningTriggers { get; private set; }

        public int ConsumePendingAwakeningTriggers()
        {
            int n = PendingAwakeningTriggers;
            PendingAwakeningTriggers = 0;
            return n;
        }

        public void UpdateVisualEffects(float dt)
        {
            if (FeverFlash > 0f) FeverFlash = MathF.Max(0f, FeverFlash - dt * 2.5f);
            float auraTarget = FeverActive ? 1f : 0f;
            FeverAura += (auraTarget - FeverAura) * MathF.Min(1f, dt * 8f);
            for (int i = _feverBursts.Count - 1; i >= 0; i--)
            {
                var b = _feverBursts[i];
                b.Age += dt;
                if (b.Age >= b.Duration)
                    _feverBursts.RemoveAt(i);
                else
                    _feverBursts[i] = b;
            }

            for (int i = _feverSparks.Count - 1; i >= 0; i--)
            {
                var s = _feverSparks[i];
                s.Age += dt;
                s.Position += s.Velocity * dt;
                float damp = MathF.Max(0f, 1f - dt * 2.4f);
                s.Velocity *= damp;
                if (s.Age >= s.Duration)
                    _feverSparks.RemoveAt(i);
                else
                    _feverSparks[i] = s;
            }

            if (LastEventLabel != null)
            {
                LastEventAge += dt;
                if (LastEventAge >= NoticeDuration)
                    LastEventLabel = null;
            }

            for (int i = _popups.Count - 1; i >= 0; i--)
            {
                var p = _popups[i];
                p.Age += dt;
                if (p.Age >= p.Duration)
                    _popups.RemoveAt(i);
                else
                    _popups[i] = p;
            }
        }

        public StageSettlementReport SettleStage(
            int stageNumber,
            string clearReason,
            bool completed,
            int shotsFired,
            int shotsHit,
            float stageMultiplier = 1f,
            int bonusPoints = 0)
        {
            if (StageSettled && LastSettlement != null)
                return LastSettlement;

            bool noShots = shotsFired <= 0;
            float? acc = noShots ? (float?)null : MathUtil.Clamp(shotsHit / (float)shotsFired, 0f, 1f);
            float accMult = acc.HasValue ? (AccuracyBaseMultiplier + acc.Value) : 1.0f;
            float totalMult = MathF.Max(0f, accMult * MathF.Max(0f, stageMultiplier));

            int scaled = StageBasePoints > 0 ? Math.Max(0, (int)MathF.Floor(StageBasePoints * totalMult + 0.5f)) : 0;
            int finalPoints = Math.Max(0, scaled + bonusPoints);

            StageSettled = true;
            SettledPoints += finalPoints;

            var report = new StageSettlementReport
            {
                StageNumber = stageNumber > 0 ? stageNumber : StageNumber,
                ClearReason = clearReason,
                Completed = completed,
                CombatScore = StageCombatScore,
                BasePoints = StageBasePoints,
                FeverBonus = StageFeverBonus,
                Destroy = StageDestroyStats,
                MissileDodge = StageMissileDodgeStats,
                Aerobatics = StageAerobaticsStats,
                Accuracy = acc,
                AccuracyNoShots = noShots,
                AccuracyMultiplier = accMult,
                StageMultiplier = stageMultiplier,
                TotalMultiplier = totalMult,
                BonusPoints = bonusPoints,
                FinalPoints = finalPoints,
                RunSettledTotal = SettledPoints
            };

            _stageHistory.Add(report);
            LastSettlement = report;
            return report;
        }

        private void SpawnPopup(ScoreCategory category, int points, Vec2 pos, bool fever)
        {
            float py = pos.Y;
            for (int i = 0; i < _popups.Count; i++)
            {
                var ex = _popups[i];
                if (ex.Age < 0.45f && MathF.Abs(ex.Position.X - pos.X) < 42f && MathF.Abs(ex.Position.Y - py) < 22f)
                    py = ex.Position.Y + 22f; // Unity +Y Up rise
            }
            _popups.Add(new ScorePopup
            {
                Category = category,
                Points = points,
                Position = new Vec2(pos.X, py),
                Age = 0f,
                Duration = PopupDuration,
                Fever = fever
            });
        }

        private void PruneRecentGains()
        {
            float cutoff = Elapsed - FeverWindow - 1e-6f;
            int write = 0;
            for (int i = 0; i < _recentGains.Count; i++)
            {
                if (_recentGains[i].Time >= cutoff)
                    _recentGains[write++] = _recentGains[i];
            }
            if (write < _recentGains.Count)
                _recentGains.RemoveRange(write, _recentGains.Count - write);
        }

        private static void AddStat(
            ref ScoreCategoryStat destroy,
            ref ScoreCategoryStat dodge,
            ref ScoreCategoryStat aero,
            ScoreCategory category,
            int raw,
            int pts)
        {
            switch (category)
            {
                case ScoreCategory.Destroy:
                    destroy.Score += raw;
                    destroy.Points += pts;
                    destroy.Count++;
                    break;
                case ScoreCategory.MissileDodge:
                    dodge.Score += raw;
                    dodge.Points += pts;
                    dodge.Count++;
                    break;
                default:
                    aero.Score += raw;
                    aero.Points += pts;
                    aero.Count++;
                    break;
            }
        }
    }
}
