using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// 3-level x 3-stage x 6-wave progression manager (18 waves per level).
    /// Stages 3, 6, 9... summon Dreadnought / Ouroboros / Citadel on wave 6.
    /// Matching src/progression/stage.lua 1:1.
    /// </summary>
    public sealed class StageManager
    {
        public const int DefaultLevel = 1;
        public const int WavesPerStage = 6;
        public const int StagesPerLevel = 3;
        public const int BossWaveDefault = 6;
        public const float DefaultWaveInterval = 16.0f;
        public const int BossInterval = StagesPerLevel;

        public int Number { get; private set; } = 1;
        public int Level { get; private set; } = 1;
        public float Duration { get; private set; } = float.PositiveInfinity;
        public float Elapsed { get; private set; }
        public int TotalWaves { get; private set; } = WavesPerStage;
        public int BossWave { get; private set; }
        public float WaveInterval { get; private set; } = DefaultWaveInterval;
        public float InitialWaveDelay { get; private set; }
        public int TotalSquads { get; private set; } = WavesPerStage;
        public bool IsBossOnly { get; private set; }
        public string BossId { get; private set; }
        public bool Cleared { get; private set; }
        public string ClearReason { get; private set; }
        public string FeaturedRewardId { get; private set; }
        public float ScoreMultiplier { get; private set; } = 1.0f;

        public bool HasBossEncounter => IsBossOnly || BossWave > 0;

        public void SetReplayState(int number, int level, int totalWaves, bool cleared)
        {
            Number = Math.Max(1, number);
            Level = Math.Max(1, level);
            TotalWaves = Math.Max(1, totalWaves);
            Cleared = cleared;
        }

        public static bool IsBossStageNumber(int stageNumber)
        {
            int num = Math.Max(1, stageNumber);
            return num >= BossInterval && (num % BossInterval) == 0;
        }

        public static int LevelForStage(int stageNumber)
        {
            int num = Math.Max(1, stageNumber);
            int levelIdx = (num - 1) / StagesPerLevel;
            return (levelIdx % 3) + 1;
        }

        public static string BossIdForStage(int stageNumber)
        {
            int num = Math.Max(1, stageNumber);
            int bossIdx = Math.Max(1, (num + BossInterval - 1) / BossInterval);
            return BossSystem.ResolveId(bossIdx);
        }

        public void Initialize(
            int stageNumber,
            string directBossId = null,
            int? totalWavesOverride = null,
            float duration = float.PositiveInfinity,
            string featuredRewardId = null)
        {
            Number = Math.Max(1, stageNumber);
            IsBossOnly = !string.IsNullOrEmpty(directBossId);
            TotalWaves = totalWavesOverride ?? (IsBossOnly ? 0 : WavesPerStage);

            bool hasBossWave = !IsBossOnly && IsBossStageNumber(Number) && TotalWaves > 0;
            BossWave = IsBossOnly ? 0 : (hasBossWave ? Math.Min(BossWaveDefault, TotalWaves) : 0);
            BossId = (IsBossOnly || hasBossWave) ? (directBossId ?? BossIdForStage(Number)) : null;
            Level = LevelForStage(Number);
            Duration = duration;
            Elapsed = 0f;
            WaveInterval = DefaultWaveInterval;
            InitialWaveDelay = 0f;
            TotalSquads = TotalWaves;
            Cleared = false;
            ClearReason = null;
            FeaturedRewardId = featuredRewardId;
            ScoreMultiplier = (featuredRewardId == "coin_jackpot" || IsBossOnly || BossWave > 0) ? 1.5f : 1.0f;
        }

        public void ConfigureEnemies(EnemySystem enemies, ArenaBounds arena, Xoshiro128StarStar rng, SimEventBuffer events = null)
        {
            if (enemies == null) return;
            enemies.WaveMode = !IsBossOnly;
            enemies.SpawnRate = 0.25f;
            enemies.TotalWaves = TotalWaves;
            enemies.BossWave = BossWave;
            enemies.BossId = BossId;
            enemies.BossWaveSpawned = false;
            enemies.CurrentWave = 0;
            enemies.WaveInterval = WaveInterval;
            enemies.WaveTimer = InitialWaveDelay;
            enemies.SquadsRemaining = TotalSquads;
            enemies.StageNumber = Number;
            enemies.StageLevel = Level;
            enemies.IsBossStage = IsBossOnly;
            enemies.ResetWaveSchedule();

            if (IsBossOnly && !string.IsNullOrEmpty(BossId))
                enemies.Bosses.Spawn(BossId, Number, arena, rng, null, events);
            else
                enemies.Bosses.Clear();
        }

        public bool Update(float dt, EnemySystem enemies, SimEventBuffer events = null)
        {
            if (Cleared || dt <= 0f) return false;
            Elapsed += dt;

            if (IsBossOnly)
            {
                int activeCount = enemies?.Items.Count ?? 0;
                if (activeCount == 0 && (enemies == null || enemies.Bosses.IsDefeatedAndSettled))
                {
                    Cleared = true;
                    ClearReason = "BOSS DEFEATED";
                    events?.Emit(SimEventType.StageCleared, default, Number);
                    return true;
                }
                return false;
            }

            int count = enemies?.Items.Count ?? 0;
            bool hasPending = enemies?.HasPendingWaveSpawns ?? false;
            bool hasBossWave = BossWave > 0;
            bool bossSpawned = enemies?.BossWaveSpawned ?? false;
            bool bossSettled = enemies == null || enemies.Bosses.IsDefeatedAndSettled;
            bool timeUp = !float.IsInfinity(Duration) && Elapsed >= Duration;

            if (timeUp && enemies != null)
            {
                enemies.SquadsRemaining = 0;
                if (enemies.WaveMode) enemies.CurrentWave = enemies.TotalWaves;
                enemies.ResetWaveSchedule();
            }

            if (count > 0 || hasPending || !bossSettled)
                return false;

            bool wavesDone = enemies != null && (
                (enemies.WaveMode && enemies.CurrentWave >= enemies.TotalWaves) ||
                (!enemies.WaveMode && enemies.SquadsRemaining == 0));

            if (hasBossWave && !bossSpawned && !timeUp)
                return false;

            if (wavesDone && !timeUp)
            {
                Cleared = true;
                ClearReason = hasBossWave ? "BOSS DEFEATED" : "ALL HOSTILES CLEARED";
                events?.Emit(SimEventType.StageCleared, default, Number);
                return true;
            }

            if (timeUp)
            {
                Cleared = true;
                ClearReason = "STAGE TIME COMPLETE";
                events?.Emit(SimEventType.StageCleared, default, Number);
                return true;
            }

            return false;
        }
    }
}
