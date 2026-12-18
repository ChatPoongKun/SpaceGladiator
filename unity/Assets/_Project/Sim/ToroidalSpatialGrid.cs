using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Zero-allocation 64px uniform spatial hash grid with toroidal cell wrapping.
    /// </summary>
    public sealed class ToroidalSpatialGrid
    {
        public const float DefaultCellSize = 64f;

        private readonly float _cellSize;
        private int _cols;
        private int _rows;
        private int[] _cellHeads;
        private readonly int[] _nodeEntityIds;
        private readonly int[] _nodeNext;
        private int _nodeCount;

        public ToroidalSpatialGrid(float arenaWidth = ArenaBounds.BaseWidth, float arenaHeight = ArenaBounds.BaseHeight, float cellSize = DefaultCellSize, int maxNodes = 4096)
        {
            _cellSize = cellSize > 0f ? cellSize : DefaultCellSize;
            _nodeEntityIds = new int[maxNodes];
            _nodeNext = new int[maxNodes];
            Resize(arenaWidth, arenaHeight);
        }

        public void Resize(float arenaWidth, float arenaHeight)
        {
            _cols = Math.Max(1, (int)MathF.Ceiling(arenaWidth / _cellSize));
            _rows = Math.Max(1, (int)MathF.Ceiling(arenaHeight / _cellSize));
            int totalCells = _cols * _rows;
            if (_cellHeads == null || _cellHeads.Length < totalCells)
            {
                _cellHeads = new int[totalCells];
            }
            Clear();
        }

        public void Clear()
        {
            int totalCells = _cols * _rows;
            Array.Fill(_cellHeads, -1, 0, totalCells);
            _nodeCount = 0;
        }

        public void Insert(int entityId, Vec2 position, float radius)
        {
            float r = MathF.Max(0f, radius);
            int minCx = (int)MathF.Floor((position.X - r) / _cellSize);
            int maxCx = (int)MathF.Floor((position.X + r) / _cellSize);
            int minCy = (int)MathF.Floor((position.Y - r) / _cellSize);
            int maxCy = (int)MathF.Floor((position.Y + r) / _cellSize);

            // Clamp span to avoid wrapping over the entire grid multiple times for oversized queries.
            if (maxCx - minCx >= _cols) { minCx = 0; maxCx = _cols - 1; }
            if (maxCy - minCy >= _rows) { minCy = 0; maxCy = _rows - 1; }

            for (int cy = minCy; cy <= maxCy; cy++)
            {
                int wy = WrapCell(cy, _rows);
                int rowOffset = wy * _cols;
                for (int cx = minCx; cx <= maxCx; cx++)
                {
                    if (_nodeCount >= _nodeEntityIds.Length)
                        return;

                    int wx = WrapCell(cx, _cols);
                    int cellIdx = rowOffset + wx;
                    int nodeIdx = _nodeCount++;
                    _nodeEntityIds[nodeIdx] = entityId;
                    _nodeNext[nodeIdx] = _cellHeads[cellIdx];
                    _cellHeads[cellIdx] = nodeIdx;
                }
            }
        }

        public int Query(Vec2 center, float radius, Span<int> results)
        {
            if (results.Length == 0) return 0;

            float r = MathF.Max(0f, radius);
            int minCx = (int)MathF.Floor((center.X - r) / _cellSize);
            int maxCx = (int)MathF.Floor((center.X + r) / _cellSize);
            int minCy = (int)MathF.Floor((center.Y - r) / _cellSize);
            int maxCy = (int)MathF.Floor((center.Y + r) / _cellSize);

            if (maxCx - minCx >= _cols) { minCx = 0; maxCx = _cols - 1; }
            if (maxCy - minCy >= _rows) { minCy = 0; maxCy = _rows - 1; }

            int count = 0;
            for (int cy = minCy; cy <= maxCy; cy++)
            {
                int wy = WrapCell(cy, _rows);
                int rowOffset = wy * _cols;
                for (int cx = minCx; cx <= maxCx; cx++)
                {
                    int wx = WrapCell(cx, _cols);
                    int nodeIdx = _cellHeads[rowOffset + wx];
                    while (nodeIdx >= 0)
                    {
                        int id = _nodeEntityIds[nodeIdx];
                        if (!Contains(results, count, id))
                        {
                            results[count++] = id;
                            if (count >= results.Length)
                                return count;
                        }
                        nodeIdx = _nodeNext[nodeIdx];
                    }
                }
            }

            return count;
        }

        private static bool Contains(ReadOnlySpan<int> span, int length, int value)
        {
            for (int i = 0; i < length; i++)
            {
                if (span[i] == value)
                    return true;
            }
            return false;
        }

        private static int WrapCell(int index, int size)
        {
            int m = index % size;
            return m < 0 ? m + size : m;
        }
    }
}
