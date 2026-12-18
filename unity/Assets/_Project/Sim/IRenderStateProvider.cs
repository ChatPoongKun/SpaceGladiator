using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Unified read-only render state contract consumed by SG.Presentation for live combat,
    /// title AI demo, and 30Hz interpolated replay playback.
    /// </summary>
    public interface IRenderStateProvider
    {
        ArenaBounds Arena { get; }
        ShipState Ship { get; }
        TurretState Turret { get; }
        CompanionSystem Companions { get; }
        EnemySystem Enemies { get; }
        EnemyFireSystem EnemyFire { get; }
        BossSystem Bosses { get; }
        GladiatorScoreSystem Gladiator { get; }
        StageManager Stage { get; }
        StageTransitionState Transition { get; }
        ReadOnlySpan<ProjectileState> ActiveProjectiles { get; }
        CameraRigState CameraRig { get; }
        float ArenaWidth { get; }
        float ArenaHeight { get; }
        float ArenaScale { get; }
        float ElapsedTime { get; }
        int TickCount { get; }
        Vec2 CameraCenter { get; }
    }
}
