using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Autonomous AI flight & weapons controller for the live Title screen attract demo.
    /// Pilots the ship smoothly in orbit around nearby threats, triggers defensive boosts,
    /// and tracks/fires at predicted enemy positions.
    /// Ports src/ui/title_demo.lua.
    /// </summary>
    public sealed class TitleDemoAI
    {
        private float _patrolPhase = 0.6f;
        private float _boostCooldown = 1.5f;
        private float _boostHoldTimer;
        private float _spawnTimer = 1.2f;
        private readonly Xoshiro128StarStar _rng = new Xoshiro128StarStar(0x7171EDE0u);

        public void Reset()
        {
            _patrolPhase = 0.6f;
            _boostCooldown = 1.5f;
            _boostHoldTimer = 0f;
            _spawnTimer = 1.2f;
        }

        public void MaintainShowcaseVitalsAndEnemies(SimulationWorld world, float dt)
        {
            if (world?.Ship == null) return;
            ShipState ship = world.Ship;

            if (ship.Hull < ship.MaxHull)
            {
                ship.RestoreVitals(hullDelta: ship.MaxHull - ship.Hull);
            }
            if (ship.MaxArmor > 0f && ship.Armor < MathF.Max(120f, ship.MaxArmor * 0.35f))
            {
                ship.Armor = MathF.Max(ship.Armor, MathF.Max(120f, ship.MaxArmor * 0.35f));
            }
            if (world.Enemies != null && world.Enemies.Items.Count == 0)
            {
                ship.RestoreVitals(shieldDelta: 180f * dt);
                ship.Armor = MathF.Min(ship.MaxArmor, ship.Armor + 120f * dt);
            }

            if (world.Enemies != null)
            {
                _spawnTimer -= dt;
                if (_spawnTimer <= 0f)
                {
                    if (world.Enemies.Items.Count < 3)
                    {
                        int kind = _rng.NextFloat() < 0.68f ? 1 : 2;
                        float x = world.ArenaWidth * (0.55f + _rng.NextFloat() * 0.38f);
                        float y = world.ArenaHeight * (0.15f + _rng.NextFloat() * 0.70f);
                        world.Enemies.SpawnEscort(kind, new Vec2(x, y), 0.4f, ship.Position);
                    }
                    _spawnTimer = 3.6f + _rng.NextFloat() * 2.0f;
                }
            }
        }

        public InputCommand EvaluateInput(SimulationWorld world, float dt)
        {
            var input = new InputCommand();
            if (world?.Ship == null) return input;

            ShipState ship = world.Ship;
            _patrolPhase += dt * 0.44f;
            _boostCooldown = MathF.Max(0f, _boostCooldown - dt);
            _boostHoldTimer = MathF.Max(0f, _boostHoldTimer - dt);

            EnemyState nearest = FindNearestEnemy(world, ship.Position, out float nearestDist);

            Vec2 goal;
            if (nearest != null)
            {
                Vec2 away = (ship.Position - nearest.Position);
                float awayAngle = away.LengthSquared > 1e-4f ? away.ToAngle() : 0f;
                float orbitAngle = awayAngle + 0.85f;
                float orbitDist = 230f;
                goal = new Vec2(
                    MathUtil.Clamp(nearest.Position.X + MathF.Cos(orbitAngle) * orbitDist, world.ArenaWidth * 0.30f, world.ArenaWidth - 110f),
                    MathUtil.Clamp(nearest.Position.Y + MathF.Sin(orbitAngle) * orbitDist, 100f, world.ArenaHeight - 100f));
            }
            else
            {
                goal = new Vec2(
                    world.ArenaWidth * 0.64f + MathF.Cos(_patrolPhase) * 260f,
                    world.ArenaHeight * 0.52f + MathF.Sin(_patrolPhase * 2f) * 155f);
            }

            Vec2 toGoal = goal - ship.Position;
            float desiredMoveAngle = toGoal.LengthSquared > 1e-4f ? toGoal.ToAngle() : ship.Angle;
            Vec2 moveVec = Vec2.FromAngle(desiredMoveAngle);
            input.MoveUp = moveVec.Y > 0.25f;
            input.MoveDown = moveVec.Y < -0.25f;
            input.MoveRight = moveVec.X > 0.25f;
            input.MoveLeft = moveVec.X < -0.25f;

            if (nearest != null && nearestDist < 175f && _boostCooldown <= 0f && !ship.Boosting && ship.Battery >= ship.MaxBattery * 0.35f)
            {
                _boostHoldTimer = MathF.Min(ship.BoostDuration > 0f ? ship.BoostDuration : 0.4f, 0.35f);
                _boostCooldown = 2.6f;
            }
            input.Boost = _boostHoldTimer > 0f;

            if (nearest != null && world.Turret != null)
            {
                Vec2 predicted = nearest.Position + nearest.Velocity * 0.14f;
                input.AimWorldPosition = predicted;
                float desiredTurret = (predicted - ship.Position).ToAngle();
                float err = MathF.Abs(MathUtil.ShortestAngleDiff(world.Turret.Angle, desiredTurret));
                bool fire = err <= (18f * MathUtil.Pi / 180f);
                input.FirePrimary = fire;
                input.FireSecondary = fire && nearestDist < 420f;
            }
            else
            {
                input.AimWorldPosition = ship.Position + Vec2.FromAngle(ship.Angle) * 320f;
                input.FirePrimary = false;
                input.FireSecondary = false;
            }

            return input;
        }

        private static EnemyState FindNearestEnemy(SimulationWorld world, Vec2 shipPos, out float dist)
        {
            dist = float.PositiveInfinity;
            EnemyState best = null;
            if (world.Enemies == null) return null;

            float bestSq = float.PositiveInfinity;
            var items = world.Enemies.Items;
            for (int i = 0; i < items.Count; i++)
            {
                EnemyState e = items[i];
                if (e.Dead) continue;
                float dSq = world.Arena.WrappedDelta(shipPos, e.Position).LengthSquared;
                if (dSq < bestSq)
                {
                    bestSq = dSq;
                    best = e;
                }
            }
            if (best != null) dist = MathF.Sqrt(bestSq);
            return best;
        }
    }
}
