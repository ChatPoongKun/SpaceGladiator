using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Directional WASD flight steering resolver matching src/core/controls.lua 1:1
    /// in Unity +Y Up, CCW angle coordinates.
    /// </summary>
    public static class FlightControls
    {
        public static readonly float ThrustAngleThresholdRad = 55f * (MathUtil.Pi / 180f);
        public static readonly float ReverseThrustAngleRad = 30f * (MathUtil.Pi / 180f);
        public const float OppositeDotThreshold = -0.4f;
        public const float MinBrakeSpeed = 15f;

        public static void ResolveFlightInput(
            in ShipState ship,
            float dt,
            in InputCommand input,
            out float turn,
            out bool thrust,
            out bool brake)
        {
            int ix = (input.MoveRight ? 1 : 0) - (input.MoveLeft ? 1 : 0);
            int iy = (input.MoveUp ? 1 : 0) - (input.MoveDown ? 1 : 0);
            if (ix == 0 && iy == 0)
            {
                turn = 0f;
                thrust = false;
                brake = false;
                return;
            }

            float inputLen = MathF.Sqrt(ix * ix + iy * iy);
            float dirX = ix / inputLen;
            float dirY = iy / inputLen;

            float targetAngle = MathUtil.PositiveMod(MathF.Atan2(dirY, dirX), MathUtil.Tau);
            float currentAngle = ship.Angle;
            float angleError = MathUtil.ShortestAngleDiff(currentAngle, targetAngle);

            float turnSpeed = ship.TurnSpeed;
            float maxStep = turnSpeed * MathF.Max(0f, dt);
            if (maxStep > 1e-9f)
            {
                turn = MathUtil.Clamp(angleError / maxStep, -1f, 1f);
            }
            else if (MathF.Abs(angleError) > 1e-6f)
            {
                turn = angleError > 0f ? 1f : -1f;
            }
            else
            {
                turn = 0f;
            }

            float postError = angleError - turn * maxStep;
            float absPostError = MathF.Abs(postError);

            float speed = ship.Velocity.Length;
            bool isOpposite = false;
            if (speed > MinBrakeSpeed)
            {
                float forwardDot = (ship.Velocity.X * dirX + ship.Velocity.Y * dirY) / speed;
                isOpposite = forwardDot < OppositeDotThreshold;
            }

            if (isOpposite)
            {
                float alignedThrust = absPostError <= ReverseThrustAngleRad
                    ? (ship.Thrust * MathF.Cos(postError))
                    : 0f;

                if (absPostError > ReverseThrustAngleRad || (ship.Brake * speed) > alignedThrust)
                {
                    brake = true;
                    thrust = false;
                }
                else
                {
                    brake = false;
                    thrust = true;
                }
            }
            else
            {
                brake = false;
                thrust = absPostError <= ThrustAngleThresholdRad;
            }
        }
    }
}
