using System;
using SpaceGladiator.Core;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    public struct WeaponConfig
    {
        public string Id;
        public float Damage;
        public int ShotCount;
        public float FireInterval;
        public float SpreadDeg;
        public float AngleInaccuracy;
        public float ProjectileSpeed;
        public float ProjectileRange;
        public float BaseBatteryCost;
        public float ProjectileRadius;

        public static WeaponConfig CreateDefaultSpreadTurret()
        {
            return new WeaponConfig
            {
                Id = "spread turret",
                Damage = 50f,
                ShotCount = 3,
                FireInterval = 0.18f,
                SpreadDeg = 5f,
                AngleInaccuracy = 0.03f,
                ProjectileSpeed = 900f,
                ProjectileRange = 600f,
                BaseBatteryCost = 0f,
                ProjectileRadius = 3.5f
            };
        }

        public static WeaponConfig FromModule(ModuleDef def)
        {
            if (def == null) return CreateDefaultSpreadTurret();

            return new WeaponConfig
            {
                Id = def.Id,
                Damage = (float)(def.Damage ?? 50.0),
                ShotCount = Math.Max(1, def.ShotCount ?? 1),
                FireInterval = MathF.Max(0.02f, (float)(def.FireInterval ?? 0.18)),
                SpreadDeg = def.TryGetNumericStat("spreadDeg", out double sd) ? (float)sd : 0f,
                AngleInaccuracy = def.TryGetNumericStat("angleInaccuracy", out double ai) ? (float)ai : 0f,
                ProjectileSpeed = MathF.Max(50f, (float)(def.ProjectileSpeed ?? 900.0)),
                ProjectileRange = MathF.Max(50f, (float)(def.ProjectileRange ?? 600.0)),
                BaseBatteryCost = MathF.Max(0f, (float)(def.BaseBatteryCost ?? 0.0)),
                ProjectileRadius = 3.5f
            };
        }
    }

    /// <summary>
    /// Phase 1 basic primary turret: smooth aiming, deterministic spread bolts, velocity inheritance,
    /// and battery consumption matching src/combat/turret.lua.
    /// </summary>
    public sealed class TurretState
    {
        public const float DefaultTurnSpeed = MathUtil.Tau;
        public const float MuzzleLength = 22f;
        public const float InaccuracyRefDeg = 90f;
        public const float LowBatteryFlashDuration = 0.42f;

        public float Angle;
        public float TurnSpeed = DefaultTurnSpeed;
        public float Cooldown;
        public float LowBatteryFlashTimer;
        public int ShotsFired;
        public int NextProjectileId;

        public TurretState(float initialAngle = MathUtil.Pi * 0.5f)
        {
            Angle = MathUtil.PositiveMod(initialAngle, MathUtil.Tau);
        }

        public void Reset(float initialAngle = MathUtil.Pi * 0.5f)
        {
            Angle = MathUtil.PositiveMod(initialAngle, MathUtil.Tau);
            Cooldown = 0f;
            LowBatteryFlashTimer = 0f;
            ShotsFired = 0;
            NextProjectileId = 0;
        }

        public void Update(
            float dt,
            ShipState ship,
            Vec2 aimWorldPos,
            bool firePrimary,
            in WeaponConfig weapon,
            ProjectilePool pool,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            if (dt <= 0f) return;

            LowBatteryFlashTimer = MathF.Max(0f, LowBatteryFlashTimer - dt);
            if (Cooldown > 0f)
            {
                Cooldown = MathF.Max(0f, Cooldown - dt);
                if (Cooldown <= 1e-9f) Cooldown = 0f;
            }

            if (ship.IsDestroyed)
            {
                LowBatteryFlashTimer = 0f;
                return;
            }

            Vec2 aimDelta = aimWorldPos - ship.Position;
            if (aimDelta.X != 0f || aimDelta.Y != 0f)
            {
                float targetAngle = MathUtil.PositiveMod(aimDelta.ToAngle(), MathUtil.Tau);
                float delta = MathUtil.ShortestAngleDiff(Angle, targetAngle);
                float limit = TurnSpeed * dt;
                Angle = MathUtil.PositiveMod(Angle + MathUtil.Clamp(delta, -limit, limit), MathUtil.Tau);
            }

            if (!firePrimary || Cooldown > 0f)
                return;

            if (!ship.SpendBattery(weapon.BaseBatteryCost))
            {
                LowBatteryFlashTimer = LowBatteryFlashDuration;
                Cooldown = MathF.Max(0.08f, weapon.FireInterval * 0.5f);
                events?.Emit(SimEventType.WeaponLowBattery, ship.Position);
                return;
            }

            FireSpreadBolts(ship, in weapon, pool, arena, rng, events);
            Cooldown = MathF.Max(0.02f, weapon.FireInterval);
            ShotsFired++;
        }

        private void FireSpreadBolts(
            ShipState ship,
            in WeaponConfig weapon,
            ProjectilePool pool,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            Vec2 muzzleDir = Vec2.FromAngle(Angle);
            Vec2 muzzlePos = arena.Wrap(ship.Position + muzzleDir * MuzzleLength);
            Vec2 shipWorldVel = ship.WorldVelocity;

            int total = Math.Max(1, weapon.ShotCount);
            float stepRad = weapon.SpreadDeg * (MathUtil.Pi / 180f);
            float maxJitterRad = weapon.AngleInaccuracy > 0f
                ? weapon.AngleInaccuracy * InaccuracyRefDeg * (MathUtil.Pi / 180f)
                : 0f;

            float lifetime = weapon.ProjectileSpeed > 0f
                ? weapon.ProjectileRange / weapon.ProjectileSpeed
                : 0.6667f;

            for (int i = 0; i < total; i++)
            {
                float spreadOffset = ComputeSpreadOffset(i, total, stepRad);
                float jitter = maxJitterRad > 0f && rng != null
                    ? (rng.NextFloat() * 2f - 1f) * maxJitterRad
                    : 0f;
                float shotAngle = MathUtil.PositiveMod(Angle + spreadOffset + jitter, MathUtil.Tau);
                Vec2 vel = Vec2.FromAngle(shotAngle) * weapon.ProjectileSpeed + shipWorldVel;

                pool.Spawn(new ProjectileState
                {
                    Id = ++NextProjectileId,
                    Position = muzzlePos,
                    PrevPosition = muzzlePos,
                    Velocity = vel,
                    Angle = shotAngle,
                    Age = 0f,
                    Lifetime = lifetime,
                    Distance = 0f,
                    Speed = vel.Length,
                    Damage = weapon.Damage,
                    Radius = weapon.ProjectileRadius > 0f ? weapon.ProjectileRadius : 3.5f
                });
            }

            events?.Emit(SimEventType.ProjectileFired, muzzlePos, total);
        }

        private static float ComputeSpreadOffset(int index, int total, float stepRad)
        {
            if (total <= 1 || stepRad <= 0f) return 0f;
            float half = (total - 1) * 0.5f;
            return (index - half) * stepRad;
        }
    }
}
