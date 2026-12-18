using System;

namespace SpaceGladiator.Core
{
    /// <summary>
    /// Logical toroidal arena dimensions (base 1280x720, 1.2x during boss encounters)
    /// and zero-alloc wrap/ghost-offset helpers.
    /// </summary>
    public sealed class ArenaBounds
    {
        public const float BaseWidth = 1280f;
        public const float BaseHeight = 720f;
        public const float BossScale = 1.2f;

        public float Scale { get; private set; } = 1f;
        public float Width { get; private set; } = BaseWidth;
        public float Height { get; private set; } = BaseHeight;

        public ArenaBounds(float scale = 1f)
        {
            SetScale(scale);
        }

        public void SetScale(float scale)
        {
            float s = scale > 0f ? scale : 1f;
            Scale = s;
            Width = MathF.Floor(BaseWidth * s + 0.5f);
            Height = MathF.Floor(BaseHeight * s + 0.5f);
        }

        public Vec2 Wrap(Vec2 position)
        {
            return new Vec2(
                MathUtil.WrapCoord(position.X, Width),
                MathUtil.WrapCoord(position.Y, Height));
        }

        public Vec2 WrappedDelta(Vec2 from, Vec2 to)
        {
            return new Vec2(
                MathUtil.WrappedDiff(from.X, to.X, Width),
                MathUtil.WrappedDiff(from.Y, to.Y, Height));
        }

        /// <summary>
        /// Writes 1 to 4 toroidal draw offsets (starting with Vec2.Zero) when a circle
        /// overlaps arena boundaries. Requires output.Length &gt;= 4.
        /// </summary>
        public int GetBoundaryOffsets(Vec2 position, float radius, Span<Vec2> output)
        {
            if (output.Length < 4)
                throw new ArgumentException("Output span must hold at least 4 offsets.", nameof(output));

            Vec2 wrapped = Wrap(position);
            float r = MathF.Max(0f, radius);

            float ox = 0f;
            if (wrapped.X - r < 0f) ox = Width;
            else if (wrapped.X + r > Width) ox = -Width;

            float oy = 0f;
            if (wrapped.Y - r < 0f) oy = Height;
            else if (wrapped.Y + r > Height) oy = -Height;

            int count = 0;
            output[count++] = Vec2.Zero;
            if (ox != 0f) output[count++] = new Vec2(ox, 0f);
            if (oy != 0f) output[count++] = new Vec2(0f, oy);
            if (ox != 0f && oy != 0f) output[count++] = new Vec2(ox, oy);
            return count;
        }
    }
}
