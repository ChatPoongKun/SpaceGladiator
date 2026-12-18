using System;

namespace SpaceGladiator.Core
{
    /// <summary>
    /// Scalar and toroidal wrapping math helpers matching Space Gladiator's Lua core semantics.
    /// </summary>
    public static class MathUtil
    {
        public const float Pi = MathF.PI;
        public const float Tau = 2f * MathF.PI;

        public static float Clamp(float value, float min, float max)
        {
            if (value < min) return min;
            if (value > max) return max;
            return value;
        }

        public static int Clamp(int value, int min, int max)
        {
            if (value < min) return min;
            if (value > max) return max;
            return value;
        }

        public static float Lerp(float a, float b, float t) => a + (b - a) * t;

        public static float Hypot(float dx, float dy) => MathF.Sqrt(dx * dx + dy * dy);

        public static float PositiveMod(float value, float period)
        {
            if (period <= 0f) return value;
            float r = value % period;
            return r < 0f ? r + period : r;
        }

        public static float ShortestAngleDiff(float fromAngle, float toAngle)
        {
            return PositiveMod(toAngle - fromAngle + Pi, Tau) - Pi;
        }

        public static float WrapCoord(float coord, float extent)
        {
            if (extent <= 0f) return coord;
            return PositiveMod(coord, extent);
        }

        public static float WrappedDelta(float delta, float extent)
        {
            if (extent <= 0f) return delta;
            float half = extent * 0.5f;
            return PositiveMod(delta + half, extent) - half;
        }

        public static float WrappedDiff(float start, float finish, float extent)
        {
            if (extent <= 0f) return finish - start;
            float half = extent * 0.5f;
            return PositiveMod(finish - start + half, extent) - half;
        }

        public static float Smoothstep(float edge0, float edge1, float x)
        {
            if (MathF.Abs(edge1 - edge0) < 1e-9f)
                return x >= edge1 ? 1f : 0f;
            float t = Clamp((x - edge0) / (edge1 - edge0), 0f, 1f);
            return t * t * (3f - 2f * t);
        }
    }
}
