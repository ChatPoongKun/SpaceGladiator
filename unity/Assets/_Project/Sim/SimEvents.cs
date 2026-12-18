using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public enum SimEventType
    {
        BoostStart,
        BoostStop,
        BoostFail,
        PhaseShift,
        ShipWrap,
        HitShield,
        HitArmor,
        HitHull,
        ShipDestroyed,
        ProjectileFired,
        WeaponLowBattery,
        Evasion,
        EnemyKilled,
        EnemyFired,
        BossSpawned,
        BossPartDestroyed,
        BossDefeated,
        StageCleared,
        FeverStart,
        FeverEnd,
        GrazeEvasion,
        WarpStart,
        WarpArrive
    }

    public readonly struct SimEvent
    {
        public readonly SimEventType Type;
        public readonly Vec2 Position;
        public readonly float Value;

        public SimEvent(SimEventType type, Vec2 position, float value = 0f)
        {
            Type = type;
            Position = position;
            Value = value;
        }
    }

    /// <summary>
    /// Pre-allocated per-tick event queue emitted by SG.Sim and consumed by SG.Presentation / tests.
    /// </summary>
    public sealed class SimEventBuffer
    {
        private readonly SimEvent[] _events;
        public int Count { get; private set; }

        public SimEventBuffer(int capacity = 256)
        {
            _events = new SimEvent[capacity];
        }

        public ReadOnlySpan<SimEvent> Events => new ReadOnlySpan<SimEvent>(_events, 0, Count);

        public void Emit(SimEventType type, Vec2 position, float value = 0f)
        {
            if (Count >= _events.Length) return;
            _events[Count++] = new SimEvent(type, position, value);
        }

        public void Clear()
        {
            Count = 0;
        }
    }
}
