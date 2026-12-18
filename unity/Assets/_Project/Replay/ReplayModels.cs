using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;

namespace SpaceGladiator.Replay
{
    public struct ReplayShipSnap
    {
        public bool Exists;
        public string ChassisId;
        public Vec2 Position;
        public Vec2 Velocity;
        public float Angle;
        public float TurretAngle;
        public float HitRadius;
        public float Shield;
        public float MaxShield;
        public float Armor;
        public float MaxArmor;
        public int Hull;
        public int MaxHull;
        public float Battery;
        public float MaxBattery;
        public bool Boosting;
        public float BoostLevel;
        public bool OverdriveActive;
        public bool PhaseShiftActive;
        public bool IsDestroyed;
    }

    public struct ReplayEnemySnap
    {
        public int Id;
        public int Kind;
        public Vec2 Position;
        public float Angle;
        public float Radius;
        public string Phase;
        public float HitFlash;
    }

    public struct ReplayProjectileSnap
    {
        public int Id;
        public Vec2 Position;
        public float Angle;
        public float FacingAngle;
        public float Radius;
        public WeaponFireMode FireMode;
        public string Style;
        public bool Homing;
        public int LaunchPhase;
        public float MineSpinAngle;
        public float Age;
        public float MineArmDelay;
    }

    public struct ReplayEnemyShotSnap
    {
        public int Id;
        public Vec2 Position;
        public Vec2 Velocity;
        public string ProfileId;
        public bool Harmless;
    }

    public struct ReplaySfxCue
    {
        public float Time;
        public string CueName;
        public float PitchScale;
    }

    public sealed class ReplayFrameSnapshot
    {
        public float Time;
        public float ArenaScale;
        public int StageNumber;
        public int StageLevel;
        public int TotalWaves;
        public int CurrentWave;
        public int Kills;
        public int CombatScore;
        public int TotalPoints;
        public bool FeverActive;
        public Vec2 CameraCenter;
        public float CameraZoomScale;
        public ReplayShipSnap Ship;
        public readonly List<ReplayEnemySnap> Enemies = new List<ReplayEnemySnap>(64);
        public readonly List<ReplayProjectileSnap> Projectiles = new List<ReplayProjectileSnap>(128);
        public readonly List<ReplayEnemyShotSnap> EnemyShots = new List<ReplayEnemyShotSnap>(128);
    }

    public sealed class ReplayHighlightWindow
    {
        public float ClipStart;
        public float ClipEnd;
        public float PeakTime;
        public float PeakScoreRate;
        public float TotalExcitement;
    }

    public sealed class ReplayRecording
    {
        public const int SampleHz = 30;
        public const float SampleDt = 1f / SampleHz;
        public const int MaxStageSeconds = 120;
        public const int MaxFrames = SampleHz * MaxStageSeconds;
        public const float HighlightClipDuration = 6.0f;
        public const float SlowMoSpeed = 0.5f;

        public readonly List<ReplayFrameSnapshot> Frames = new List<ReplayFrameSnapshot>(256);
        public readonly List<ReplaySfxCue> SfxCues = new List<ReplaySfxCue>(512);
        public readonly List<(float time, float weight)> ExcitementEvents = new List<(float, float)>(256);

        public float StartTime => Frames.Count > 0 ? Frames[0].Time : 0f;
        public float EndTime => Frames.Count > 0 ? Frames[Frames.Count - 1].Time : 0f;
        public float Duration => MathF.Max(0f, EndTime - StartTime);
    }
}
