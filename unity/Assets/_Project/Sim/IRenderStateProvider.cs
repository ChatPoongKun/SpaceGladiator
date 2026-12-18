using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Unified read-only render state contract consumed by SG.Presentation for live combat,
    /// title AI demo, and 30Hz interpolated replay playback.
    /// </summary>
    public interface IRenderStateProvider
    {
        float ArenaWidth { get; }
        float ArenaHeight { get; }
        float ArenaScale { get; }
        float ElapsedTime { get; }
        Vec2 CameraCenter { get; }
    }
}
