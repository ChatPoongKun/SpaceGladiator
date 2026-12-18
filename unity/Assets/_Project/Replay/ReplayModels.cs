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

    public struct ReplayBossColliderSnap
    {
        public string Id;
        public Vec2 Position;
        public float Radius;
        public bool IsCore;
        public bool Tangible;
        public bool Hittable;
        public float HitFlash;
        public string Label;
    }

    public sealed class ReplayBossSnap
    {
        public string Id;
        public string Name;
        public string Subtitle;
        public string StateLabel;
        public Vec2 Position;
        public float Hp;
        public float MaxHp;
        public float AccentR;
        public float AccentG;
        public float AccentB;
        public string Mode;
        public bool Shielded;
        public readonly List<ReplayBossColliderSnap> Colliders = new List<ReplayBossColliderSnap>(24);
        public readonly List<BossPartInfo> Parts = new List<BossPartInfo>(8);
    }

    public struct ReplayBossBeamSnap
    {
        public Vec2 Start;
        public Vec2 End;
        public float Width;
        public string State;
        public float Progress;
        public float R, G, B;
    }

    public struct ReplayBossPortalSnap
    {
        public Vec2 Position;
        public float Radius;
        public float Open;
        public float Spin;
        public float R, G, B;
        public float CoreR, CoreG, CoreB;
    }

    public struct ReplayBeamSnap
    {
        public Vec2 Origin;
        public Vec2 EndPoint;
        public float Age;
        public float Lifetime;
        public string Style;
    }

    public struct ReplayArcSnap
    {
        public Vec2 Start;
        public Vec2 End;
        public float Age;
        public float Lifetime;
    }

    public struct ReplayExplosionSnap
    {
        public Vec2 Position;
        public float Radius;
        public float Age;
        public float Lifetime;
        public string Style;
    }

    public struct ReplaySlowFieldSnap
    {
        public Vec2 Position;
        public float Radius;
        public float Duration;
        public float Age;
    }

    public struct ReplayDeathBurstSnap
    {
        public Vec2 Position;
        public float MaxRadius;
        public float Age;
        public float Duration;
        public float R, G, B;
    }

    public struct ReplayPopupSnap
    {
        public ScoreCategory Category;
        public int Points;
        public Vec2 Position;
        public float Age;
        public float Duration;
        public bool Fever;
    }

    public struct ReplayPointEvent
    {
        public float Time;
        public ScoreCategory Category;
        public int Points;
        public int BasePoints;
        public Vec2 Position;
        public bool Fever;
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
        public ReplayBossSnap Boss;
        public readonly List<ReplayEnemySnap> Enemies = new List<ReplayEnemySnap>(64);
        public readonly List<ReplayProjectileSnap> Projectiles = new List<ReplayProjectileSnap>(256);
        public readonly List<ReplayEnemyShotSnap> EnemyShots = new List<ReplayEnemyShotSnap>(512);
        public readonly List<ReplayBossBeamSnap> BossBeams = new List<ReplayBossBeamSnap>(12);
        public readonly List<ReplayBossPortalSnap> BossPortals = new List<ReplayBossPortalSnap>(8);
        public readonly List<ReplayBeamSnap> WeaponBeams = new List<ReplayBeamSnap>(32);
        public readonly List<ReplayArcSnap> ChainArcs = new List<ReplayArcSnap>(32);
        public readonly List<ReplayExplosionSnap> Explosions = new List<ReplayExplosionSnap>(64);
        public readonly List<ReplaySlowFieldSnap> SlowFields = new List<ReplaySlowFieldSnap>(16);
        public readonly List<ReplayDeathBurstSnap> DeathBursts = new List<ReplayDeathBurstSnap>(64);
        public readonly List<ReplayPopupSnap> Popups = new List<ReplayPopupSnap>(32);
    }

    public sealed class ReplayHighlightWindow
    {
        public float ClipStart;
        public float ClipEnd;
        public float PeakTime;
        public float PeakScoreRate;
        public float TotalExcitement;
    }

    /// <summary>
    /// Analytical slow-motion highlight clip matching src/replay/replay.lua (0.5x ramp-hold-ramp).
    /// </summary>
    public sealed class ReplayHighlightClip
    {
        public float ClipStart;
        public float ClipEnd;
        public float ClipDuration;
        public float PeakTime;
        public float PeakRate;
        public float ClipBasePoints;
        public int ClipPoints;
        public float SlowStart;
        public float SlowEnd;
        public float SlowSourceDuration;
        public float RampPlayback;
        public float HoldPlayback;
        public float SlowPlaybackStart;
        public float SlowPlaybackEnd;
        public float PlaybackDuration;
    }

    public sealed class ReplayRecording
    {
        public const int SampleHz = 30;
        public const float SampleDt = 1f / SampleHz;
        public const int MaxStageSeconds = 120;
        public const int MaxFrames = SampleHz * MaxStageSeconds;
        public const float HighlightClipDuration = 6.0f;
        public const float MinPeakRate = 30.0f;
        public const float PeakMargin = 1.0f;
        public const float SlowMoSourceDuration = 1.25f;
        public const float SlowMoRampPlayback = 0.25f;
        public const float SlowMoSpeed = 0.5f;

        public readonly List<ReplayFrameSnapshot> Frames = new List<ReplayFrameSnapshot>(256);
        public readonly List<ReplaySfxCue> SfxCues = new List<ReplaySfxCue>(512);
        public readonly List<ReplayPointEvent> PointEvents = new List<ReplayPointEvent>(256);
        public readonly List<(float time, float weight)> ExcitementEvents = new List<(float, float)>(256);

        public float StartTime => Frames.Count > 0 ? Frames[0].Time : 0f;
        public float EndTime => Frames.Count > 0 ? Frames[Frames.Count - 1].Time : 0f;
        public float Duration => MathF.Max(0f, EndTime - StartTime);
    }
}
