using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public struct ProjectileState
    {
        public int Id;
        public Vec2 Position;
        public Vec2 PrevPosition;
        public Vec2 Velocity;
        public float Angle;
        public float Age;
        public float Lifetime;
        public float Distance;
        public float Speed;
        public float Damage;
        public float Radius;
    }

    /// <summary>
    /// Pre-allocated fixed-capacity projectile array with swap-remove updates and toroidal wrapping.
    /// </summary>
    public sealed class ProjectilePool
    {
        public const int DefaultCapacity = 512;

        private readonly ProjectileState[] _items;
        public int Count { get; private set; }
        public int Capacity => _items.Length;

        public ProjectilePool(int capacity = DefaultCapacity)
        {
            _items = new ProjectileState[capacity > 0 ? capacity : DefaultCapacity];
        }

        public ReadOnlySpan<ProjectileState> Active => new ReadOnlySpan<ProjectileState>(_items, 0, Count);

        public void Clear()
        {
            Count = 0;
        }

        public bool Spawn(in ProjectileState state)
        {
            if (Count >= _items.Length)
                return false;

            _items[Count++] = state;
            return true;
        }

        public void StepAll(float dt, ArenaBounds arena)
        {
            if (dt <= 0f) return;

            for (int i = Count - 1; i >= 0; i--)
            {
                ref ProjectileState p = ref _items[i];
                p.Age += dt;
                if (p.Age >= p.Lifetime)
                {
                    _items[i] = _items[--Count];
                    continue;
                }

                p.PrevPosition = p.Position;
                Vec2 step = p.Velocity * dt;
                p.Position = arena.Wrap(p.Position + step);
                p.Distance += step.Length;
            }
        }
    }
}
