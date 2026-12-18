using System;

namespace SpaceGladiator.Core
{
    /// <summary>
    /// Pre-allocated fixed-capacity circular buffer for zero-allocation snapshot and trail history.
    /// </summary>
    public sealed class RingBuffer<T>
    {
        private readonly T[] _buffer;
        private int _head;

        public int Capacity => _buffer.Length;
        public int Count { get; private set; }

        public RingBuffer(int capacity)
        {
            if (capacity <= 0)
                throw new ArgumentOutOfRangeException(nameof(capacity), "Capacity must be positive.");
            _buffer = new T[capacity];
        }

        public void Push(in T item)
        {
            _buffer[_head] = item;
            _head = (_head + 1) % _buffer.Length;
            if (Count < _buffer.Length)
                Count++;
        }

        /// <summary>Accesses an element by age from oldest (0) to newest (Count - 1).</summary>
        public T this[int ageFromOldest]
        {
            get
            {
                if ((uint)ageFromOldest >= (uint)Count)
                    throw new ArgumentOutOfRangeException(nameof(ageFromOldest));
                int oldestIndex = (_head - Count + _buffer.Length) % _buffer.Length;
                int index = (oldestIndex + ageFromOldest) % _buffer.Length;
                return _buffer[index];
            }
        }

        /// <summary>Accesses an element by offset from newest (0 = latest, 1 = previous).</summary>
        public T GetNewest(int offsetFromNewest = 0)
        {
            if ((uint)offsetFromNewest >= (uint)Count)
                throw new ArgumentOutOfRangeException(nameof(offsetFromNewest));
            int index = (_head - 1 - offsetFromNewest + _buffer.Length) % _buffer.Length;
            return _buffer[index];
        }

        public void Clear()
        {
            Array.Clear(_buffer, 0, _buffer.Length);
            _head = 0;
            Count = 0;
        }
    }
}
