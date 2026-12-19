using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public struct BeamSegmentEffect
    {
        public int ChannelId;
        public Vec2 Origin;
        public Vec2 Direction;
        public Vec2 EndPoint;
        public float Age;
        public float Lifetime;
        public bool Sustained;
        public string Style;
    }

    public sealed class ActiveBeamChannel
    {
        public int Id;
        public float Elapsed;
        public float Duration;
        public float TickInterval;
        public float TickTimer;
        public int TicksFired;
        public int MaxTicks;
        public float? FixedAngle;
        public bool FollowShooterAngle;
        public bool IsCompanion;
        public int DecoyId;
        public Vec2 OriginOverride;
        public WeaponConfig Config;
        public float Damage;
        public float AreaMult;
        public int Bounces;
    }

    public struct WeaponGaugeEntry
    {
        public string Key;
        public bool IsCharges; // true = ammo / drone bay charges; false = cooldown
        public int Charges;
        public int MaxCharges;
        public float Progress; // 0..1 fill
        public bool Ready;
        public bool Full;
    }

    public struct ChainArcEffect
    {
        public Vec2 Start;
        public Vec2 End;
        public float Age;
        public float Lifetime;
    }

    public struct SlowFieldEffect
    {
        public Vec2 Position;
        public float Radius;
        public float Duration;
        public float SpeedMult;
        public float Age;
    }

    public struct ExplosionEffect
    {
        public Vec2 Position;
        public float Radius;
        public float Age;
        public float Lifetime;
        public string Style;
    }

    public struct InterceptBeamEffect
    {
        public Vec2 Start;
        public Vec2 End;
        public float Age;
        public float Lifetime;
    }

    public struct BurstQueueItem
    {
        public float Delay;
        public float? FixedAngle;
        public Vec2 TargetWorld;
        public WeaponConfig Config;
        public int BurstIndex;
        public bool IsCompanion;
        public int DecoyId;
        public float DamageMultOverride;
        public string WeaponKey;
    }
}
