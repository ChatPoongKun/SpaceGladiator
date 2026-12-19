using System;

namespace SpaceGladiator.App
{
    public enum GameScreenState
    {
        Title,
        Combat,
        Paused,
        Armory,
        StageClear,
        StageSummary,
        InRunInventory,
        WarpSelect,
        Warping,
        GameOver,
        TechTree,
        Settings,
        Replay
    }

    /// <summary>
    /// Deterministic screen & run state machine for Space Gladiator.
    /// </summary>
    public sealed class GameStateMachine
    {
        public GameScreenState Current { get; private set; } = GameScreenState.Title;
        public GameScreenState Previous { get; private set; } = GameScreenState.Title;

        public bool IsSimulationRunning =>
            Current == GameScreenState.Title ||
            Current == GameScreenState.Combat ||
            Current == GameScreenState.StageClear ||
            Current == GameScreenState.WarpSelect ||
            Current == GameScreenState.Warping;

        public event Action<GameScreenState, GameScreenState> StateChanged;

        public bool TransitionTo(GameScreenState next)
        {
            if (next == Current) return false;
            GameScreenState prev = Current;
            Previous = prev;
            Current = next;
            StateChanged?.Invoke(prev, next);
            return true;
        }
    }
}
