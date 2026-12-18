using System;
using System.IO;
using NUnit.Framework;
using SpaceGladiator.App;
using SpaceGladiator.Data;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class Phase5MetaAndFlowTests
    {
        private GameDatabase _db;

        [OneTimeSetUp]
        public void SetUp()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            _db = GameDatabase.LoadFromDirectory(dataDir);
        }

        [Test]
        public void TechTreeService_UnlocksValidatesPrereqsRefundsAndAppliesStatBonuses()
        {
            var tech = new TechTreeService(_db, initialGladiatorPoints: 10);
            Assert.IsTrue(tech.IsUnlocked("striker", "start_striker"));
            Assert.IsFalse(tech.CanUnlock("striker", "str_mod_minigun")); // Missing prerequisite str_s_weapon_power1

            Assert.IsTrue(tech.CanUnlock("striker", "str_s_weapon_power1"));
            Assert.IsTrue(tech.UnlockNode("striker", "str_s_weapon_power1"));
            Assert.AreEqual(9, tech.GladiatorPoints);

            // Dependent node cannot be skipped out from under unlocked child
            Assert.IsTrue(tech.UnlockNode("striker", "str_s_shield1"));
            Assert.AreEqual(8, tech.GladiatorPoints);

            Assert.IsTrue(tech.CanUnlock("striker", "str_mod_minigun"));
            Assert.IsTrue(tech.UnlockNode("striker", "str_mod_minigun")); // cost 3
            Assert.AreEqual(5, tech.GladiatorPoints);
            Assert.IsFalse(tech.CanUnassign("striker", "str_s_weapon_power1")); // parent of unlocked node

            var visible = tech.ComputeVisibleNodes("striker");
            Assert.IsTrue(visible.Contains("str_rig_barrel_extension")); // within 2 BFS hops

            TechBonusSummary bonuses = tech.ComputeBonuses("striker");
            Assert.Greater(bonuses.WeaponPowerPct, 0.04f);
            Assert.Greater(bonuses.MaxShieldFlat, 10f);
            Assert.IsTrue(bonuses.UnlockedItemIds.Contains("minigun"));

            LoadoutInventory starter = LoadoutInventory.CreateStarter(_db, "striker");
            ComputedBuild noTech = StatCalculator.ComputeBuild(_db, starter, default, null);
            ComputedBuild withTech = StatCalculator.ComputeBuild(_db, starter, default, bonuses);

            Assert.Greater(withTech.MaxShield, noTech.MaxShield);
            Assert.Greater(withTech.TotalDps, noTech.TotalDps);

            int refunded = tech.ResetChassis("striker");
            Assert.AreEqual(5, refunded);
            Assert.AreEqual(10, tech.GladiatorPoints);
        }

        [Test]
        public void SaveProfileService_RoundTripsAndRecoversFromCorruptJson()
        {
            string tempDir = Path.Combine(Path.GetTempPath(), "SG_TestSave_" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(tempDir);
            string filePath = Path.Combine(tempDir, "profile.json");

            try
            {
                var service = new SaveProfileService(filePath);
                SaveProfileData data = service.LoadOrCreateDefault();
                Assert.AreEqual(10, data.GladiatorPoints);

                var tech = new TechTreeService(_db, 20);
                tech.UnlockNode("striker", "str_s_shield1");
                var inv = LoadoutInventory.CreateStarter(_db, "striker");
                service.SyncFromRuntime(tech, inv);
                service.RecordRunResult(4500, 3, 4);
                Assert.IsTrue(service.SaveAtomic());

                var reloadedSvc = new SaveProfileService(filePath);
                SaveProfileData reloaded = reloadedSvc.LoadOrCreateDefault();
                Assert.AreEqual(4500, reloaded.HighScore);
                Assert.AreEqual(3, reloaded.BestStage);
                Assert.AreEqual(23, reloaded.GladiatorPoints);
                Assert.IsTrue(reloaded.UnlockedTechNodes["striker"].Contains("str_s_shield1"));

                // Corrupt JSON recovery
                File.WriteAllText(filePath, "{ INVALID JSON !!!");
                SaveProfileData fallback = reloadedSvc.LoadOrCreateDefault();
                Assert.IsNotNull(fallback);
                Assert.AreEqual(1, fallback.BestStage);
            }
            finally
            {
                if (Directory.Exists(tempDir)) Directory.Delete(tempDir, recursive: true);
            }
        }

        [Test]
        public void TitleDemoAI_SteersOrbitsAndFiresAtHostiles()
        {
            var world = new SimulationWorld(seed: 12345UL);
            var ai = new TitleDemoAI();
            world.Enemies.SpawnEscort(1, world.Ship.Position + new Core.Vec2(220f, 30f), 0f, world.Ship.Position);

            bool firedAny = false;
            for (int i = 0; i < 60; i++)
            {
                ai.MaintainShowcaseVitalsAndEnemies(world, SimulationWorld.FixedDt);
                InputCommand cmd = ai.EvaluateInput(world, SimulationWorld.FixedDt);
                if (cmd.FirePrimary) firedAny = true;
                world.Step(SimulationWorld.FixedDt, in cmd);
            }

            Assert.IsFalse(world.Ship.IsDestroyed);
            Assert.IsTrue(firedAny, "TitleDemoAI should aim and open fire on spawned hostiles.");
        }

        [Test]
        public void LoadoutComparisonService_ComputesDeltasWithoutMutatingSource()
        {
            LoadoutInventory inv = LoadoutInventory.CreateStarter(_db, "striker");
            string beforeSerialized = inv.SerializeLoadout();
            ModuleDef railgun = _db.Modules.Get("railgun");
            Assert.IsNotNull(railgun);

            string targetSlot = null;
            for (int i = 0; i < inv.Slots.Count; i++)
            {
                if (inv.Slots[i].SlotType == railgun.Category) { targetSlot = inv.Slots[i].Id; break; }
            }
            Assert.IsNotNull(targetSlot);

            LoadoutDeltaReport report = LoadoutComparisonService.CompareModuleCandidate(_db, inv, targetSlot, railgun);
            Assert.AreNotEqual(0f, report.DeltaTotalDps);
            Assert.AreEqual(beforeSerialized, inv.SerializeLoadout(), "Comparison must not mutate source inventory.");
        }

        [Test]
        public void GameStateMachine_TracksTransitionsAndSimulationRunningFlag()
        {
            var fsm = new GameStateMachine();
            Assert.AreEqual(GameScreenState.Title, fsm.Current);
            Assert.IsTrue(fsm.IsSimulationRunning);

            Assert.IsTrue(fsm.TransitionTo(GameScreenState.Combat));
            Assert.AreEqual(GameScreenState.Title, fsm.Previous);
            Assert.IsTrue(fsm.IsSimulationRunning);

            Assert.IsTrue(fsm.TransitionTo(GameScreenState.Paused));
            Assert.IsFalse(fsm.IsSimulationRunning);
            Assert.IsFalse(fsm.TransitionTo(GameScreenState.Paused));
        }
    }
}
