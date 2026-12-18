using System;

namespace SpaceGladiator.Core
{
    /// <summary>
    /// Fast, deterministic Xoshiro128** PRNG seeded via SplitMix32 for simulation parity and replays.
    /// </summary>
    public sealed class Xoshiro128StarStar
    {
        private uint _s0;
        private uint _s1;
        private uint _s2;
        private uint _s3;

        public Xoshiro128StarStar(ulong seed)
        {
            Reseed(seed);
        }

        public void Reseed(ulong seed)
        {
            uint state = (uint)(seed ^ (seed >> 32));
            if (state == 0) state = 0x9E3779B9u;

            _s0 = SplitMix32(ref state);
            _s1 = SplitMix32(ref state);
            _s2 = SplitMix32(ref state);
            _s3 = SplitMix32(ref state);

            if ((_s0 | _s1 | _s2 | _s3) == 0)
                _s0 = 0x6D2B79F5u;
        }

        public uint NextUInt()
        {
            uint result = RotateLeft(_s1 * 5u, 7) * 9u;
            uint t = _s1 << 9;

            _s2 ^= _s0;
            _s3 ^= _s1;
            _s1 ^= _s2;
            _s0 ^= _s3;

            _s2 ^= t;
            _s3 = RotateLeft(_s3, 11);

            return result;
        }

        /// <summary>Returns a float uniformly distributed in [0, 1).</summary>
        public float NextFloat()
        {
            return (NextUInt() >> 8) * (1f / 16777216f);
        }

        public float Range(float min, float max)
        {
            return min + (max - min) * NextFloat();
        }

        public int RangeInt(int minInclusive, int maxExclusive)
        {
            if (maxExclusive <= minInclusive) return minInclusive;
            uint span = (uint)(maxExclusive - minInclusive);
            return minInclusive + (int)(NextUInt() % span);
        }

        private static uint SplitMix32(ref uint x)
        {
            uint z = (x += 0x9E3779B9u);
            z = (z ^ (z >> 16)) * 0x85EBCA6Bu;
            z = (z ^ (z >> 13)) * 0xC2B2AE35u;
            return z ^ (z >> 16);
        }

        private static uint RotateLeft(uint x, int k) => (x << k) | (x >> (32 - k));
    }
}
