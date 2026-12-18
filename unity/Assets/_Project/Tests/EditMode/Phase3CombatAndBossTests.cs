using System;
using System.IO;
using NUnit.Framework;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class Phase3CombatAndBossTests
    {
        private GameDatabase _db;

        [OneTimeSetUp]
        public void SetUp()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            _db = GameDatabase.LoadFromDirectory(dataDir);
            Assert.That(_db, Is.Not.Null);
        }

        [Test]
        public void EnemySystem_SpawnsArchetypesRunsAiAndHandlesEmpSlowAndAreaDamage()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            var world = new SimulationWorld(seed: 31415UL);
            world.Initialize(_db, inv, null, 1f, startStage1: false);
            world.StartStage(1);

            // Wave 1 should spawn immediately at timer=0
            world.Tick(new InputCommand { AimWorldPosition = new Vec2(640f, 700f) });
            Assert.That(world.Enemies.CurrentWave, Is.EqualTo(1));
            Assert.That(world.Enemies.Items.Count, Is.GreaterThanOrEqualTo(2));

            // Advance 1.2s so warping finishes and AI enters patrol
            for (int i = 0; i < 72; i++)
                world.Tick(new InputCommand { AimWorldPosition = new Vec2(640f, 700f) });

            var first = world.Enemies.Items[0];
            Assert.That(first.Phase, Is.EqualTo("patrol"));

            // Apply EMP & Slow
            world.Enemies.ApplyEmp(first.Id, 1.5f);
            Assert.That(first.EmpTimer, Is.GreaterThan(1.0f));
            world.Enemies.ApplySlowArea(first.Position, 100f, 0.3f, 2.0f);
            Assert.That(first.SlowTimer, Is.GreaterThan(1.0f));

            // Area damage kills weak enemy & awards Gladiator destroy score
            int killsBefore = world.Enemies.Kills;
            world.Enemies.HitArea(first.Position, 40f, 5000f);
            Assert.That(world.Enemies.Kills, Is.EqualTo(killsBefore + 1));
            Assert.That(world.Gladiator.Total, Is.GreaterThan(0));
        }

        [Test]
        public void EnemyFireSystem_SpawnsShotsInteractsWithDefenseDroneAndExpiresHarmlessly()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            var world = new SimulationWorld(seed: 4242UL);
            world.Initialize(_db, inv, null, 1f, startStage1: false);

            var e = world.Enemies.SpawnEnemy(
                EnemySystem.KindEquilateral,
                new Vec2(640f, 680f),
                Vec2.Zero,
                -MathUtil.Pi * 0.5f,
                0f, 0f, 0f, 0, 1, "test", 1, 0f);
            Assert.That(e, Is.Not.Null);

            bool burstQueued = world.EnemyFire.Shoot(e.Id, e.Kind, e.Position, e.Radius, e.Angle, world.Ship);
            Assert.That(burstQueued, Is.True);
            Assert.That(world.EnemyFire.ShotCount, Is.EqualTo(1));

            // Step 10 ticks so queued rail burst shots spawn
            for (int i = 0; i < 10; i++)
                world.Tick(new InputCommand { AimWorldPosition = new Vec2(640f, 600f) });
            Assert.That(world.EnemyFire.ShotCount, Is.EqualTo(EnemyFireSystem.RailCount));

            // Defense shot interception reduces HP / destroys shot
            int shotsBefore = world.EnemyFire.ShotCount;
            int targetShotId = world.EnemyFire.ActiveShots[0].Id;
            Vec2 targetShotPos = world.EnemyFire.ActiveShots[0].Position;
            Assert.That(world.Enemies.TryFindNearestEnemyShot(targetShotPos, 50f, out int foundId, out _), Is.True);
            Assert.That(foundId, Is.EqualTo(targetShotId));
            world.Enemies.DamageShot(targetShotId, 10f, targetShotPos);
            Assert.That(world.EnemyFire.ShotCount, Is.EqualTo(shotsBefore - 1));

            // Stage clear harmless expiry clears remaining shots cleanly
            world.EnemyFire.BeginHarmlessExpiry();
            Assert.That(world.EnemyFire.ActiveShots[0].Harmless, Is.True);
            for (int i = 0; i < 90; i++)
                world.EnemyFire.UpdateHarmless(SimulationWorld.FixedDt);
            Assert.That(world.EnemyFire.ShotCount, Is.EqualTo(0));
        }

        [Test]
        public void GladiatorScoreSystem_FeverTriggersAwardsDoubleAndSettlesAccuracy()
        {
            var gladiator = new GladiatorScoreSystem();
            var ship = new ShipState();
            ship.ApplyBuild(ShipBuildParams.CreateDefault(), resetVitals: true);

            // Award >= 30 raw score inside FeverWindow (1.0s)
            int pts1 = gladiator.Award(ScoreCategory.Destroy, 15, "DESTROY", new Vec2(100f, 100f));
            Assert.That(pts1, Is.EqualTo(15));
            Assert.That(gladiator.FeverActive, Is.False);

            int pts2 = gladiator.Award(ScoreCategory.Destroy, 20, "DESTROY", new Vec2(120f, 120f));
            Assert.That(pts2, Is.EqualTo(20));
            Assert.That(gladiator.FeverActive, Is.True);

            // Next award while Fever is active gives 2x points
            int feverAward = gladiator.Award(ScoreCategory.Destroy, 10, "DESTROY", new Vec2(140f, 140f));
            Assert.That(feverAward, Is.EqualTo(20));

            // Advance past min duration (5.0s) -> ends fever & starts 5s cooldown
            for (int i = 0; i < 360; i++)
                gladiator.Update(SimulationWorld.FixedDt, ship);
            Assert.That(gladiator.FeverActive, Is.False);
            Assert.That(gladiator.FeverCooldown, Is.GreaterThan(0f));

            // Stage settlement with 50% accuracy -> 0.5 + 0.5 = 1.0x
            var report = gladiator.SettleStage(1, "ALL HOSTILES CLEARED", true, 100, 50, 1.5f);
            Assert.That(report.Accuracy, Is.EqualTo(0.5f).Within(1e-4f));
            Assert.That(report.TotalMultiplier, Is.EqualTo(1.5f).Within(1e-4f));
            Assert.That(report.FinalPoints, Is.GreaterThan(0));
        }

        [Test]
        public void BossSystem_DreadnoughtOuroborosAndCitadel_RoutePartDamageAndDefeatCleanly()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            var world = new SimulationWorld(seed: 5555UL);

            // 1. Dreadnought: Aegis protects core (0.30x) until destroyed
            world.Initialize(_db, inv, null, 1f, startStage1: false);
            world.StartStage(3, "dreadnought");
            Assert.That(world.ArenaScale, Is.EqualTo(ArenaBounds.BossScale).Within(1e-3f));
            Assert.That(world.Bosses.HasActiveBoss, Is.True);
            var dread = (BossDreadnought)world.Bosses.Active;

            // Advance enter phase (2.0s) so boss becomes tangible & hittable inside arena
            for (int i = 0; i < 130; i++)
                world.Tick(new InputCommand { AimWorldPosition = new Vec2(640f, 360f) });
            Assert.That(dread.IsAegisAlive(), Is.True);
            Assert.That(dread.CoreDamageMult(), Is.EqualTo(0.30f).Within(1e-4f));

            // Destroy Ventral Aegis part -> Core mult jumps to 1.0
            BossCollider aegisCol = null;
            foreach (var c in dread.GetColliders())
                if (c.Id == "dreadnought_ventral_aegis") { aegisCol = c; break; }
            Assert.That(aegisCol, Is.Not.Null);
            world.Bosses.ApplyDamage(aegisCol, 2500f, aegisCol.Position);
            Assert.That(dread.IsAegisAlive(), Is.False);
            Assert.That(dread.CoreDamageMult(), Is.EqualTo(1.0f).Within(1e-4f));

            // Kill Core -> transitions to death sequence and settles after 1.35s
            BossCollider coreCol = dread.GetColliders()[0];
            world.Bosses.ApplyDamage(coreCol, 20000f, coreCol.Position);
            Assert.That(dread.Dead, Is.True);
            for (int i = 0; i < 90; i++)
                world.Bosses.Update(SimulationWorld.FixedDt, world.Ship, world.Companions, world.Gladiator, world.Arena, world.Rng, world.Events);
            Assert.That(world.Bosses.IsDefeatedAndSettled, Is.True);

            // 2. Ouroboros: segments + path + rift lunge + defeat
            world.StartStage(6, "ouroboros");
            var ouro = (BossOuroboros)world.Bosses.Active;
            Assert.That(ouro.Segments.Count, Is.EqualTo(BossOuroboros.SegmentCount));
            for (int i = 0; i < 180; i++)
                world.Tick(new InputCommand { AimWorldPosition = ouro.Position });
            world.Bosses.ApplyDamage(ouro.GetColliders()[0], 50000f, ouro.Position);
            Assert.That(ouro.Dead, Is.True);

            // 3. Citadel: spoke beams + split transition + overload + defeat
            world.StartStage(9, "citadel");
            var cit = (BossCitadel)world.Bosses.Active;
            Assert.That(cit.Mode, Is.EqualTo("citadel"));
            // Tick ~15s to observe spoke beam & transition into splitting/split mode
            bool sawSplit = false;
            for (int i = 0; i < 900; i++)
            {
                world.Tick(new InputCommand { AimWorldPosition = cit.CorePosition });
                if (cit.Mode == "split") { sawSplit = true; break; }
            }
            Assert.That(sawSplit, Is.True);
            world.Bosses.ApplyDamage(cit.GetColliders()[0], 50000f, cit.CorePosition);
            Assert.That(cit.Dead, Is.True);
        }

        [Test]
        public void StageProgression_StageClearShuttersAndWarpGateTrigger_TransitionCleanly()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            var world = new SimulationWorld(seed: 8888UL);
            world.Initialize(_db, inv, null, 1f, startStage1: false);
            world.Stage.Initialize(1, totalWavesOverride: 1);
            world.StageProgressionActive = true;
            world.Stage.ConfigureEnemies(world.Enemies, world.Arena, world.Rng);

            // Spawn and wipe Wave 1
            for (int i = 0; i < 15; i++)
                world.Tick(new InputCommand());
            Assert.That(world.Enemies.CurrentWave, Is.EqualTo(1));

            // Clear all active enemies & queued spawns to finish Wave 1
            world.Enemies.ResetWaveSchedule();
            world.Enemies.ClearNonBossEnemiesOnBossDeath();

            // Tick past stage clear banner + shutter close (2.0s)
            for (int i = 0; i < 130; i++)
                world.Tick(new InputCommand());

            Assert.That(world.Stage.Cleared, Is.True);
            Assert.That(world.Transition.GatesActive, Is.True);
            Assert.That(world.Transition.Gates.Count, Is.EqualTo(StageTransitionState.GateCount));

            // Let gate shutters open past readyDelay (0.25s), then fly ship through first gate
            for (int i = 0; i < 20; i++)
                world.Tick(new InputCommand());

            WarpGateState gate = world.Transition.Gates[0];
            world.Ship.Position = gate.Position - gate.OutwardDir * 35f;
            world.Ship.PrevPosition = world.Ship.Position;
            world.Ship.Velocity = gate.OutwardDir * 180f;
            world.Ship.Angle = gate.Angle;

            for (int i = 0; i < 30; i++)
            {
                world.Tick(new InputCommand());
                if (world.Transition.WarpActive) break;
            }
            Assert.That(world.Transition.WarpActive, Is.True);

            // Advance through warp duration (2.4s + align) -> arrives on Stage 2!
            for (int i = 0; i < 200; i++)
                world.Tick(new InputCommand());

            Assert.That(world.Transition.WarpActive, Is.False);
            Assert.That(world.Stage.Number, Is.EqualTo(2));
        }
    }
}
