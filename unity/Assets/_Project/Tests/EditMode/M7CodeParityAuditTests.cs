using System;
using System.Collections.Generic;
using NUnit.Framework;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class M7CodeParityAuditTests
    {
        private static GameDatabase LoadDb()
        {
            return GameDatabase.LoadFromJson(
                Resources.Load<TextAsset>("Data/rarity").text,
                Resources.Load<TextAsset>("Data/chassis").text,
                Resources.Load<TextAsset>("Data/modules").text,
                Resources.Load<TextAsset>("Data/rigs").text,
                Resources.Load<TextAsset>("Data/tech_trees").text,
                Resources.Load<TextAsset>("Data/i18n").text,
                Resources.Load<TextAsset>("Data/enemy_types").text);
        }

        [Test]
        public void PlayerProjectileAndMissile_NeverWrapAcrossArenaBoundaries()
        {
            var arena = new ArenaBounds(1f);
            var pool = new ProjectilePool();
            pool.Spawn(new ProjectileState
            {
                Id = 1,
                Position = new Vec2(arena.Width - 5f, 360f),
                StartPosition = new Vec2(arena.Width - 5f, 360f),
                PrevPosition = new Vec2(arena.Width - 5f, 360f),
                Velocity = new Vec2(600f, 0f),
                Angle = 0f,
                Age = 0f,
                Lifetime = 2f,
                BaseLifetime = 2f,
                Speed = 600f,
                Damage = 50f,
                Radius = 4f,
                FireMode = WeaponFireMode.Projectile
            });
            pool.Spawn(new ProjectileState
            {
                Id = 2,
                Position = new Vec2(arena.Width - 4f, 200f),
                StartPosition = new Vec2(1200f, 200f),
                PrevPosition = new Vec2(arena.Width - 4f, 200f),
                Velocity = new Vec2(500f, 0f),
                Angle = 0f,
                Age = 0f,
                Lifetime = 2f,
                BaseLifetime = 2f,
                Speed = 500f,
                Damage = 80f,
                Radius = 5f,
                FireMode = WeaponFireMode.Rocket,
                LinearFlight = true
            });

            pool.StepAll(0.1f, arena);

            Assert.AreEqual(2, pool.Count);
            Assert.Greater(pool.Active[0].Position.X, arena.Width, "Bullet must fly out past boundary without wrapping.");
            Assert.Greater(pool.Active[1].Position.X, arena.Width, "Rocket must fly out past boundary without wrapping.");
        }

        [Test]
        public void SpaceMineChainDetonation_ZeroStepDoesNotLoopAndDetonates()
        {
            var arena = new ArenaBounds(1f);
            var ship = new ShipState(arena.Width, arena.Height);
            var turret = new TurretState();
            var pool = new ProjectilePool();
            pool.Spawn(new ProjectileState
            {
                Id = 10,
                Position = new Vec2(500f, 360f),
                StartPosition = new Vec2(500f, 360f),
                PrevPosition = new Vec2(500f, 360f),
                Velocity = Vec2.Zero,
                Age = 0.5f,
                Lifetime = 5f,
                BaseLifetime = 5f,
                Damage = 100f,
                Radius = 7f,
                FireMode = WeaponFireMode.Mine,
                MineArmDelay = 0.1f,
                MineChainTimer = 0f, // triggers step == 0f
                BlastRadius = 90f,
                MineTriggerRadius = 26f
            });

            var empty = new WeaponConfig[0];
            turret.Update(1f / 60f, ship, new Vec2(600f, 360f), false, false, empty, empty, pool, null, null, arena, new Xoshiro128StarStar(1), null);
            Assert.AreEqual(0, pool.Count, "Chain mine with timer 0 must detonate immediately without infinite loop.");
        }

        [Test]
        public void TeslaChainLightning_CompletesAllThreeBouncesAcrossFourEnemies()
        {
            var enemies = new EnemySystem();
            var e1 = enemies.SpawnEnemy(1, new Vec2(200f, 300f), Vec2.Zero, 0f, 0f, 0f, 0f, 0, 1, "t", 1, 0f);
            var e2 = enemies.SpawnEnemy(1, new Vec2(300f, 300f), Vec2.Zero, 0f, 0f, 0f, 0f, 0, 1, "t", 1, 0f);
            var e3 = enemies.SpawnEnemy(1, new Vec2(400f, 300f), Vec2.Zero, 0f, 0f, 0f, 0f, 0, 1, "t", 1, 0f);
            var e4 = enemies.SpawnEnemy(1, new Vec2(500f, 300f), Vec2.Zero, 0f, 0f, 0f, 0f, 0, 1, "t", 1, 0f);

            var turret = new TurretState();
            int chained = turret.TriggerChainLightning(enemies, e1.Position, e1.Id, new ChainSpec { Count = 3, Radius = 180f, DamageMult = 0.7f }, 20f);

            Assert.AreEqual(3, chained, "Tesla chain must complete all 3 hops.");
            Assert.Less(e2.Hp, e2.MaxHp);
            Assert.Less(e3.Hp, e3.MaxHp);
            Assert.Less(e4.Hp, e4.MaxHp);
        }

        [Test]
        public void LaserEmitter_NullRangeReachesAcrossViewportBeyond600Px()
        {
            GameDatabase db = LoadDb();
            var inv = LoadoutInventory.CreateStarter(db, "striker");
            ModuleDef laserDef = db.Modules.Get("laser emitter");
            Assert.IsNotNull(laserDef);
            var mod = new ModuleInstance(1, laserDef);
            var wCfg = ModuleEffectsPipeline.BuildWeaponConfig(db.Modules, laserDef, mod, inv.Slots[0].Def, 0f, 0f, default);
            Assert.AreEqual(0f, wCfg.ProjectileRange, 0.01f, "Laser emitter with null projectileRange must stay 0 for viewport ray clip.");

            var arena = new ArenaBounds(1f);
            var ship = new ShipState(arena.Width, arena.Height);
            ship.Position = new Vec2(100f, 360f);
            var turret = new TurretState(0f);
            Assert.IsTrue(turret.FireWeapon(ship, new Vec2(1200f, 360f), wCfg, null, null, null, null, arena, new Xoshiro128StarStar(1), null, free: true));
            Assert.Greater(turret.BeamSegments.Count, 0);
            Assert.Greater(turret.BeamSegments[0].EndPoint.X - turret.BeamSegments[0].Origin.X, 900f, "Laser beam must extend past 600px.");
        }

        [Test]
        public void RigDoubleCountingFixed_PhaseLeapAndRegenBrake()
        {
            GameDatabase db = LoadDb();
            var inv = LoadoutInventory.CreateStarter(db, "striker");

            // Check rig_phase_leap on regular thruster (expected 100px, NOT 200px)
            var thrusterSlot = inv.GetSlot("thruster_1");
            Assert.IsNotNull(thrusterSlot?.Module);
            if (thrusterSlot.Module.MaxSockets >= 1)
            {
                var rLeap = inv.CreateRig("rig_phase_leap");
                Assert.IsTrue(inv.EquipRig(thrusterSlot.Module, 0, rLeap, out _));
                var b = StatCalculator.ComputeBuild(db, inv, default, null);
                Assert.AreEqual(100f, b.PhaseShiftDistance, 0.5f, "rig_phase_leap on base thruster must NOT double-count.");
            }

            // Check rig_regen_brake on regular generator (expected 0.10, NOT 0.20)
            var genSlot = inv.GetSlot("generator_1");
            Assert.IsNotNull(genSlot?.Module);
            if (genSlot.Module.MaxSockets >= 1)
            {
                var rBrake = inv.CreateRig("rig_regen_brake");
                Assert.IsTrue(inv.EquipRig(genSlot.Module, 0, rBrake, out _));
                var b = StatCalculator.ComputeBuild(db, inv, default, null);
                Assert.AreEqual(0.10f, b.DecelEnergyGain, 0.005f, "rig_regen_brake on base generator must NOT double-count.");
            }
        }

        [Test]
        public void BossOuroboros_Has14SegmentsAndSingleHitAoeDamage()
        {
            var arena = new ArenaBounds(1.2f);
            var enemies = new EnemySystem();
            enemies.SetArenaSize(arena.Width, arena.Height);
            var boss = (BossOuroboros)enemies.Bosses.Spawn("ouroboros", 6, arena, new Xoshiro128StarStar(1));
            Assert.AreEqual(14, BossOuroboros.SegmentCount);
            Assert.AreEqual(52f, BossOuroboros.SegmentSpacing, 0.01f);

            var ship = new ShipState(arena.Width, arena.Height);
            for (int i = 0; i < 180 && boss.IsEnterPhase; i++)
                enemies.Bosses.Update(1f / 60f, ship, null, null, arena, null, null);

            float hpBefore = boss.Hp;
            bool hit = enemies.Bosses.HitArea(boss.Position, 500f, 100f);
            Assert.IsTrue(hit);
            float dmgDealt = hpBefore - boss.Hp;
            // Must apply damage ONCE (100 * 1.35 node mult = 135 max), NOT 2x-4x stacked!
            Assert.LessOrEqual(dmgDealt, 140f, "Ouroboros AOE must hit shared HP pool only once.");
        }

        [Test]
        public void KineticBarrier_InterceptsFrontArcOnlyAtOuterRadius()
        {
            var arena = new ArenaBounds(1f);
            var ship = new ShipState(arena.Width, arena.Height);
            ship.Position = new Vec2(640f, 360f);
            ship.PrevPosition = ship.Position;
            ship.DirectionalBarrierActive = true;
            ship.DirectionalBarrierAngle = 0f; // facing +X
            ship.DirectionalBarrierHalfAngleRad = 35f * (MathUtil.Pi / 180f);
            ship.DirectionalBarrierDamageReduction = 0.8f;

            Assert.IsTrue(ship.TryGetKineticBarrierGeom(out float br, out _, out _));
            Assert.AreEqual(ship.HitRadius + 18f, br, 0.01f);
            Assert.IsTrue(ship.IsPointInKineticBarrierArc(new Vec2(br, 0f)));
            Assert.IsFalse(ship.IsPointInKineticBarrierArc(new Vec2(-br, 0f)));

            // Rear shot hits hull/armor directly, NOT barrier
            ship.Shield = 0f;
            var fire = new EnemyFireSystem();
            fire.SpawnShot(new Vec2(640f - ship.HitRadius - 3f, 360f), new Vec2(400f, 0f), "bullet");
            float armorBefore = ship.Armor;
            fire.Update(1f / 60f, ship, null, null, null, arena, new Xoshiro128StarStar(1), null);
            Assert.Less(ship.Armor, armorBefore, "Rear shot must bypass front barrier and damage armor.");
            Assert.Greater(fire.Impacts.Count, 0);
            Assert.IsFalse(fire.Impacts[0].Shield, "Rear shot must not trigger barrier/shield impact.");

            // Front-arc shot IS intercepted at outer barrier radius with reduced damage
            fire.Clear();
            ship.InvulnTimer = 0f;
            ship.Position = new Vec2(640f, 360f);
            ship.PrevPosition = ship.Position;
            ship.Velocity = Vec2.Zero;
            ship.KnockbackVelocity = Vec2.Zero;
            Assert.IsTrue(ship.TryGetKineticBarrierGeom(out float brNoShield, out _, out _));
            float armorBeforeFront = ship.Armor;
            fire.SpawnShot(new Vec2(640f + brNoShield + 2f, 360f), new Vec2(-400f, 0f), "bullet");
            fire.Update(1f / 60f, ship, null, null, null, arena, new Xoshiro128StarStar(1), null);
            Assert.Greater(fire.Impacts.Count, 0);
            Assert.IsTrue(fire.Impacts[0].Shield, "Front-arc shot must be intercepted by kinetic barrier.");
            Assert.Less(armorBeforeFront - ship.Armor, armorBefore - armorBeforeFront, "Barrier must reduce incoming damage.");
        }

        [Test]
        public void SimulationWorld_PreservesMultiTickEventsAndScoreMultiplierAppliedOnce()
        {
            GameDatabase db = LoadDb();
            var world = new SimulationWorld(seed: 12345UL);
            world.Initialize(db, LoadoutInventory.CreateStarter(db, "striker"));
            world.StartStage(3, directBossId: "dreadnought");
            Assert.AreEqual(1f, world.Gladiator.ScoreMultiplier, 0.001f, "Combat ScoreMultiplier must stay 1.0 during combat.");

            // Trigger 2 ticks in one Step — events emitted inside Tick 1 must survive Tick 2
            var cmd = new InputCommand { FirePrimary = true, AimWorldPosition = world.Ship.Position + new Vec2(200f, 0f) };
            int ticks = world.Step(SimulationWorld.FixedDt * 2.1f, in cmd);
            Assert.AreEqual(2, ticks);
            Assert.Greater(world.Events.Events.Length, 0, "Events from multi-tick Step must be preserved.");
        }

        [Test]
        public void TechTreeService_DoesNotGrantUpgradeStatsFromModuleUnlockNodes()
        {
            GameDatabase db = LoadDb();
            var svc = new TechTreeService(db, 999);
            var tree = db.TechTrees.Get("striker");
            var unlocked = new HashSet<string>();
            foreach (var n in tree.Nodes)
            {
                if (string.Equals(n.NodeType, "module", StringComparison.OrdinalIgnoreCase))
                {
                    unlocked.Add(n.Id);
                }
            }
            svc.ImportUnlockedMap(new Dictionary<string, List<string>> { ["striker"] = new List<string>(unlocked) });
            var bonus = svc.ComputeBonuses("striker");
            Assert.AreEqual(0f, bonus.MaxShieldFlat, 0.001f, "Module unlock nodes must not grant MaxShieldFlat.");
            Assert.AreEqual(0f, bonus.WeightReductionPct, 0.001f, "Module unlock nodes must not grant WeightReductionPct.");
        }
    }
}
