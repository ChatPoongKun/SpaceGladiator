using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Frame input snapshot passed from Presentation/InputSystem or AI controllers into SG.Sim.
    /// </summary>
    public struct InputCommand
    {
        public bool MoveUp;
        public bool MoveDown;
        public bool MoveLeft;
        public bool MoveRight;
        public bool Boost;
        public bool FirePrimary;
        public bool FireSecondary;
        public Vec2 AimWorldPosition;
    }
}
