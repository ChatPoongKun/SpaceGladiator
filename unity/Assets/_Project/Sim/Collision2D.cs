using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Continuous circle-entry, ray-rectangle interval, and closest segment distance helpers
    /// matching src/core/collision.lua 1:1.
    /// </summary>
    public static class Collision2D
    {
        public static bool CircleEntry(Vec2 relPos, Vec2 relVel, float radius, out float t)
        {
            float c = relPos.X * relPos.X + relPos.Y * relPos.Y - radius * radius;
            if (c <= 0f)
            {
                t = 0f;
                return true;
            }

            float a = relVel.X * relVel.X + relVel.Y * relVel.Y;
            float b = relPos.X * relVel.X + relPos.Y * relVel.Y;
            float discriminant = b * b - a * c;
            if (a > 0f && b < 0f && discriminant >= 0f)
            {
                float root = c / (-b + MathF.Sqrt(discriminant));
                if (root <= 1f)
                {
                    t = root;
                    return true;
                }
            }

            t = 0f;
            return false;
        }

        public static void RectangleInterval(Vec2 origin, Vec2 direction, float width, float height, out float near, out float far)
        {
            AxisInterval(origin.X, direction.X, width, out float nearX, out float farX);
            AxisInterval(origin.Y, direction.Y, height, out float nearY, out float farY);
            near = MathF.Max(nearX, nearY);
            far = MathF.Min(farX, farY);
        }

        public static float ClosestDistance(Vec2 relPos, Vec2 segDelta, out float t)
        {
            float a = segDelta.X * segDelta.X + segDelta.Y * segDelta.Y;
            t = 0f;
            if (a > 0f)
            {
                t = MathUtil.Clamp(-(relPos.X * segDelta.X + relPos.Y * segDelta.Y) / a, 0f, 1f);
            }

            float cx = relPos.X + segDelta.X * t;
            float cy = relPos.Y + segDelta.Y * t;
            return MathF.Sqrt(cx * cx + cy * cy);
        }

        private static void AxisInterval(float origin, float direction, float size, out float minT, out float maxT)
        {
            if (direction == 0f)
            {
                if (origin < 0f || origin > size)
                {
                    minT = float.PositiveInfinity;
                    maxT = float.NegativeInfinity;
                    return;
                }
                minT = float.NegativeInfinity;
                maxT = float.PositiveInfinity;
                return;
            }

            float a = -origin / direction;
            float b = (size - origin) / direction;
            minT = MathF.Min(a, b);
            maxT = MathF.Max(a, b);
        }
    }
}
