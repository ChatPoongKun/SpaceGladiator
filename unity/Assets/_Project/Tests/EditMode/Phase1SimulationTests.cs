using System;
using System.IO;
using NUnit.Framework;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Sim;
using UnityEngine;
using SimCollision = SpaceGladiator.Sim.Collision2D;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class Phase1SimulationTests
    {
        [Test]
        public void Collision2D_CircleEntryIntervalAndClosestDistance_MatchLuaBehavior()
        {
            // Direct hit approaching from x=-50 toward radius 10 at +100
            Assert.That(SimCollision.CircleEntry(new Vec2(-50f, 0f), new Vec2(100f, 0f), 10f, out float tHit), Is.True);
            Assert.That(tHit, Is.EqualTo(0.4f).Within(1e-5f));

            // Already overlapping -> t = 0
            Assert.That(SimCollision.CircleEntry(new Vec2(5f, 0f), new Vec2(10f, 0f), 10f, out float tOverlap), Is.True);
            Assert.That(tOverlap, Is.EqualTo(0f));

            // Moving away -> miss
            Assert.That(SimCollision.CircleEntry(new Vec2(-50f, 0f), new Vec2(-10f, 0f), 10f, out _), Is.False);

            // ClosestDistance from origin to segment (-10, 5) -> (+20, 0)
            float dist = SimCollision.ClosestDistance(new Vec2(-10f, 5f), new Vec2(20f, 0f), out float segT);
            Assert.That(segT, Is.EqualTo(0.5f).Within(1e-5f));
            Assert.That(dist, Is.EqualTo(5f).Within(1e-5f));

            // RectangleInterval ray through 100x100 box
            SimCollision.RectangleInterval(new Vec2(-10f, 50f), new Vec2(40f, 0f), 100f, 100f, out float near, out float far);
            Assert.That(near, Is.EqualTo(0.25f).Within(1e-5f));
            Assert.That(far, Is.EqualTo(2.75f).Within(1e-5f));
        }

        [Test]
        public void ToroidalSpatialGrid_CrossSeamQuery_FindsWrappedNeighborWithoutDuplicates()
        {
            var grid = new ToroidalSpatialGrid(1280f, 720f);
            grid.Insert(42, new Vec2(1275f, 360f), 18f);
            grid.Insert(99, new Vec2(640f, 360f), 16f);

            Span<int> hits = stackalloc int[16];
            int count = grid.Query(new Vec2(5f, 360f), 30f, hits);

            Assert.That(count, Is.EqualTo(1));
            Assert.That(hits[0], Is.EqualTo(42));
        }

        [Test]
        public void FlightControls_ResolvesDirectionalSteeringAndOppositeBraking()
        {
            var ship = new ShipState(); // Facing Up (pi/2)
            ship.TurnSpeed = 4.5f;
            ship.Thrust = 350f;
            ship.Brake = 2.5f;

            // Pressing Right from facing Up (+pi/2 -> 0) turns negative (CW)
            var turnRight = new InputCommand { MoveRight = true };
            FlightControls.ResolveFlightInput(ship, 1f / 60f, in turnRight, out float turn, out bool thrust, out bool brake);
            Assert.That(turn, Is.EqualTo(-1f).Within(1e-5f));
            Assert.That(thrust, Is.False); // 90 deg error > 55 deg threshold
            Assert.That(brake, Is.False);

            // Moving Up at 200 px/s and pressing Down triggers braking
            ship.Velocity = new Vec2(0f, 200f);
            var reverseDown = new InputCommand { MoveDown = true };
            FlightControls.ResolveFlightInput(ship, 1f / 60f, in reverseDown, out _, out thrust, out brake);
            Assert.That(brake, Is.True);
            Assert.That(thrust, Is.False);
        }

        [Test]
        public void ShipPhysics_InertiaCapNaturalCoastAndBrake_BehaveConsistently()
        {
            var arena = new ArenaBounds(1f);
            var ship = new ShipState(arena.Width, arena.Height);
            var build = ShipBuildParams.CreateDefault();
            ship.ApplyBuild(in build, resetVitals: true);

            float dt = SimulationWorld.FixedDt;
            for (int i = 0; i < 120; i++)
                ShipPhysics.Update(ship, dt, 0f, thrust: true, brake: false, boostHeld: false, arena);

            Assert.That(ship.Speed, Is.EqualTo(build.MaxSpeed).Within(0.5f));

            float coastStart = ship.Speed;
            for (int i = 0; i < 30; i++)
                ShipPhysics.Update(ship, dt, 0f, thrust: false, brake: false, boostHeld: false, arena);
            Assert.That(ship.Speed, Is.LessThan(coastStart));
            Assert.That(ship.Speed, Is.GreaterThan(0f));

            for (int i = 0; i < 120; i++)
                ShipPhysics.Update(ship, dt, 0f, thrust: false, brake: true, boostHeld: false, arena);
            Assert.That(ship.Speed, Is.EqualTo(0f));
        }

        [Test]
        public void ShipPhysics_BoostOverspeedCooldownAndLowBatteryFail_MatchLuaRules()
        {
            var arena = new ArenaBounds(1f);
            var events = new SimEventBuffer();
            var ship = new ShipState(arena.Width, arena.Height);
            var build = ShipBuildParams.CreateDefault();
            build.MaxBattery = 50f;
            build.BatteryRecharge = 0f;
            build.BoostCost = 20f;
            ship.ApplyBuild(in build, resetVitals: true);

            float dt = SimulationWorld.FixedDt;
            ShipPhysics.Update(ship, dt, 0f, thrust: true, brake: false, boostHeld: true, arena, events);
            Assert.That(ship.Boosting, Is.True);
            Assert.That(ship.BoostLevel, Is.EqualTo(1f));

            for (int i = 0; i < 40; i++)
                ShipPhysics.Update(ship, dt, 0f, thrust: false, brake: false, boostHeld: true, arena, events);

            Assert.That(ship.Boosting, Is.False);
            Assert.That(ship.BoostCooldownTimer, Is.GreaterThan(0f));
            Assert.That(ship.Speed, Is.GreaterThan(build.MaxSpeed));

            // Drain battery and attempt boost -> BoostFail
            ship.Battery = 0f;
            ship.BoostCooldownTimer = 0f;
            ship.BoostLockout = false;
            ShipPhysics.Update(ship, dt, 0f, thrust: false, brake: false, boostHeld: true, arena, events);
            Assert.That(ship.Boosting, Is.False);
            Assert.That(ship.BoostLockout, Is.True);
            Assert.That(ship.BoostFailTimer, Is.GreaterThan(0f));
        }

        [Test]
        public void ShipPhysics_PhaseShiftAndOverdriveExhaustion_WorkDeterministically()
        {
            var arena = new ArenaBounds(1f);
            var events = new SimEventBuffer();

            // Phase Shift wrapped blink across top boundary (700 + 100 -> 80)
            var phaseShip = new ShipState(arena.Width, arena.Height);
            var phaseBuild = ShipBuildParams.CreateDefault();
            phaseBuild.PhaseShiftDistance = 100f;
            phaseBuild.BoostDuration = 0.1f;
            phaseBuild.BoostCost = 20f;
            phaseShip.ApplyBuild(in phaseBuild, resetVitals: true);
            phaseShip.Position = new Vec2(640f, 700f);
            phaseShip.Angle = MathUtil.Pi * 0.5f;

            ShipPhysics.Update(phaseShip, SimulationWorld.FixedDt, 0f, false, false, true, arena, events);
            Assert.That(phaseShip.PhaseShiftActive, Is.True);
            Assert.That(phaseShip.Position.Y, Is.EqualTo(80f).Within(1e-3f));

            // Overdrive negative battery -> exhaustion
            var odShip = new ShipState(arena.Width, arena.Height);
            var odBuild = ShipBuildParams.CreateDefault();
            odBuild.MaxBattery = 5f;
            odBuild.BatteryRecharge = 0f;
            odBuild.BoostCost = 50f;
            odBuild.OverdriveMaxDuration = 0.25f;
            odShip.ApplyBuild(in odBuild, resetVitals: true);
            odShip.Battery = 1f;

            for (int i = 0; i < 20; i++)
                ShipPhysics.Update(odShip, SimulationWorld.FixedDt, 0f, false, false, true, arena, events);

            Assert.That(odShip.Battery, Is.LessThan(0f));
            Assert.That(odShip.OverdriveExhausted, Is.True);
        }

        [Test]
        public void ShipPhysics_ThreeLayerDefenseAndWraparound_OperateAsSpecified()
        {
            var arena = new ArenaBounds(1f);
            var events = new SimEventBuffer();
            var ship = new ShipState(arena.Width, arena.Height);
            var build = ShipBuildParams.CreateDefault();
            build.MaxShield = 100f;
            build.MaxArmor = 100f;
            build.MaxHull = 2;
            ship.ApplyBuild(in build, resetVitals: true);

            // 1. Shield absorbs 60
            Assert.That(ShipPhysics.TakeDamage(ship, 60f, new Vec2(0f, -1f), 1f, events), Is.EqualTo(DamageLayer.Shield));
            Assert.That(ship.Shield, Is.EqualTo(40f).Within(1e-4f));
            Assert.That(ship.IsInvulnerable, Is.False); // Shield-only hit does not grant i-frames

            // 2. Overflow into Armor -> grants i-frames
            Assert.That(ShipPhysics.TakeDamage(ship, 90f, new Vec2(0f, -1f), 1f, events), Is.EqualTo(DamageLayer.Armor));
            Assert.That(ship.Shield, Is.EqualTo(0f));
            Assert.That(ship.Armor, Is.EqualTo(50f).Within(1e-4f));
            Assert.That(ship.IsInvulnerable, Is.True);

            // 3. Clear i-frames, break Armor -> Hull -1
            ship.InvulnTimer = 0f;
            Assert.That(ShipPhysics.TakeDamage(ship, 80f, new Vec2(0f, -1f), 1f, events), Is.EqualTo(DamageLayer.Hull));
            Assert.That(ship.Armor, Is.EqualTo(0f));
            Assert.That(ship.Hull, Is.EqualTo(1));
            Assert.That(ship.IsDestroyed, Is.False);

            // 4. Final hit destroys ship
            ship.InvulnTimer = 0f;
            Assert.That(ShipPhysics.TakeDamage(ship, 10f, new Vec2(0f, -1f), 1f, events), Is.EqualTo(DamageLayer.Hull));
            Assert.That(ship.Hull, Is.EqualTo(0));
            Assert.That(ship.IsDestroyed, Is.True);

            // 5. Wraparound across top edge triggers WrapBonusSpeed & WrapEvents
            var wrapShip = new ShipState(arena.Width, arena.Height);
            wrapShip.ApplyBuild(in build, resetVitals: true);
            wrapShip.Position = new Vec2(640f, 705f);
            wrapShip.Velocity = new Vec2(0f, 220f);
            ShipPhysics.Update(wrapShip, SimulationWorld.FixedDt, 0f, thrust: true, brake: false, boostHeld: false, arena, events);
            Assert.That(wrapShip.WrapEvents, Is.EqualTo(1));
            Assert.That(wrapShip.WrapVelocity.Y, Is.GreaterThan(0f));
        }

        [Test]
        public void SimulationWorld_StarterStrikerAndSpreadTurret_AreDeterministic()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            GameDatabase db = GameDatabase.LoadFromDirectory(dataDir);
            ShipBuildParams build = ShipBuildParams.CreateStarterStriker(db);
            WeaponConfig spread = WeaponConfig.FromModule(db.Modules.Get("spread turret"));

            var worldA = new SimulationWorld(seed: 987654321UL);
            var worldB = new SimulationWorld(seed: 987654321UL);
            worldA.Initialize(in build, in spread, 1f);
            worldB.Initialize(in build, in spread, 1f);

            var input = new InputCommand
            {
                MoveUp = true,
                MoveRight = true,
                Boost = true,
                FirePrimary = true,
                AimWorldPosition = new Vec2(900f, 600f)
            };

            for (int i = 0; i < 60; i++)
            {
                worldA.Tick(in input);
                worldB.Tick(in input);
            }

            Assert.That(worldA.Turret.ShotsFired, Is.GreaterThanOrEqualTo(5));
            Assert.That(worldA.Projectiles.Count, Is.EqualTo(worldB.Projectiles.Count));
            Assert.That(worldA.Projectiles.Count, Is.GreaterThan(0));
            Assert.That(worldA.Ship.Position, Is.EqualTo(worldB.Ship.Position));
            Assert.That(worldA.Ship.Velocity, Is.EqualTo(worldB.Ship.Velocity));
            Assert.That(worldA.Ship.Battery, Is.EqualTo(worldB.Ship.Battery));
            Assert.That(worldA.ActiveProjectiles[0].Position, Is.EqualTo(worldB.ActiveProjectiles[0].Position));
            Assert.That(worldA.ActiveProjectiles[0].Velocity, Is.EqualTo(worldB.ActiveProjectiles[0].Velocity));
        }
    }
}
