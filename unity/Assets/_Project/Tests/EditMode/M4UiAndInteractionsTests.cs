using System;
using System.Collections.Generic;
using System.IO;
using NUnit.Framework;
using SpaceGladiator.App;
using SpaceGladiator.App.UI;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.Audio;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Replay;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class M4UiAndInteractionsTests
    {
        private GameDatabase _db;
        private GameObject _canvasGo;

        [OneTimeSetUp]
        public void OneTimeSetUp()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            _db = GameDatabase.LoadFromDirectory(dataDir);
        }

        [SetUp]
        public void SetUp()
        {
            _canvasGo = new GameObject("TestCanvas", typeof(RectTransform), typeof(Canvas), typeof(CanvasScaler));
            _canvasGo.GetComponent<RectTransform>().sizeDelta = new Vector2(1280f, 720f);
        }

        [TearDown]
        public void TearDown()
        {
            if (_canvasGo != null) UnityEngine.Object.DestroyImmediate(_canvasGo);
        }

        [Test]
        public void TitleMenuView_BuildsBeveledPlatesAndTogglesLocalization()
        {
            var loc = new LocalizationService(_db.Localization, "ko");
            var view = new TitleMenuView(_canvasGo.transform, loc);
            view.SetVisible(true);
            view.Refresh(new SaveProfileData { GladiatorPoints = 12, BestStage = 2, HighScore = 5500 }, "Striker MK-I", hasReplay: true, realDt: 0.25f);

            VectorCanvasGraphic[] vgs = view.Root.GetComponentsInChildren<VectorCanvasGraphic>(true);
            Assert.GreaterOrEqual(vgs.Length, 2);
            Assert.Greater(vgs[0].VertexCount, 12);

            loc.SetLanguage("en");
            view.ApplyLocalizedTexts();
            Button playBtn = view.Root.transform.Find("TitleParallaxLayer/BtnPlay")?.GetComponent<Button>();
            Button replayBtn = view.Root.transform.Find("TitleParallaxLayer/BtnReplay")?.GetComponent<Button>();
            Assert.IsNotNull(playBtn);
            Assert.IsNotNull(replayBtn);
            Assert.IsTrue(replayBtn.interactable);
        }

        [Test]
        public void ArmoryAndInventoryView_LoadsModulePngTexturesAndRefreshesAcPanels()
        {
            var loc = new LocalizationService(_db.Localization, "en");
            var inv = LoadoutInventory.CreateStarter(_db, "striker");
            var tech = new TechTreeService(_db, 10);
            var view = new ArmoryAndInventoryView(_canvasGo.transform, loc);
            view.SetVisible(true);
            view.Refresh(_db, inv, tech);

            // Real texture loading should find spread turret PNG from Resources/Items/modules/
            ModuleDef spread = _db.Modules.Get("spread turret");
            Assert.IsNotNull(spread);
            Texture2D iconTex = UiTheme.LoadItemTexture(spread.ExtraFields, "modules", spread.Id, spread.Name);
            Assert.IsNotNull(iconTex, "Module texture should load from Resources/Items/modules/ via ExtraFields[image].");

            Text specBody = view.Root.transform.Find("RightSpecPanel/SpecBody")?.GetComponent<Text>();
            Assert.IsNotNull(specBody);
            StringAssert.Contains("DPS:", specBody.text);
        }

        [Test]
        public void TechTreeView_Requires1SecHoldToUnlockAndUnassignRespecting2HopVisibility()
        {
            var loc = new LocalizationService(_db.Localization, "en");
            var tech = new TechTreeService(_db, 20);
            var view = new TechTreeView(_canvasGo.transform, loc);
            view.SetVisible(true);
            view.Refresh(_db, tech, "striker");

            TechTreeDef tree = _db.TechTrees.Get("striker");
            Assert.IsNotNull(tree);
            string unlockableId = null;
            HashSet<string> visible = tech.ComputeVisibleNodes("striker");
            foreach (var node in tree.Nodes)
            {
                if (visible.Contains(node.Id) && !tech.IsUnlocked("striker", node.Id) && tech.CanUnlock("striker", node.Id))
                {
                    unlockableId = node.Id;
                    break;
                }
            }
            Assert.IsNotNull(unlockableId);
            int initialGp = tech.GladiatorPoints;

            // Partial 0.5s hold must NOT unlock yet
            bool completedHalf = view.StepHoldForNode(unlockableId, 0.5f);
            Assert.IsFalse(completedHalf);
            Assert.IsFalse(tech.IsUnlocked("striker", unlockableId));

            // Full 1.05s hold unlocks node and spends GP
            bool completedFull = view.StepHoldForNode(unlockableId, 1.05f);
            Assert.IsTrue(completedFull);
            Assert.IsTrue(tech.IsUnlocked("striker", unlockableId));
            Assert.Less(tech.GladiatorPoints, initialGp);

            // Second 1.05s hold unassigns node and refunds GP
            bool unassigned = view.StepHoldForNode(unlockableId, 1.05f);
            Assert.IsTrue(unassigned);
            Assert.IsFalse(tech.IsUnlocked("striker", unlockableId));
            Assert.AreEqual(initialGp, tech.GladiatorPoints);
        }

        [Test]
        public void InRunInventoryView_RefreshesEquippedSlotsOwnedRigsAndDelta()
        {
            var loc = new LocalizationService(_db.Localization, "en");
            var inv = LoadoutInventory.CreateStarter(_db, "striker");
            var world = new SimulationWorld(seed: 777UL);
            world.Initialize(_db, inv, startStage1: true);

            // Add a rig directly to OwnedRigs for testing
            RigDef chosen = null;
            string slotId = null;
            foreach (var s in inv.Slots)
            {
                if (s.Module?.Def == null || s.Module.MaxSockets <= 0) continue;
                foreach (var r in _db.Rigs.Items)
                {
                    if (RigDatabase.IsCompatible(r, s.Module.Def))
                    {
                        chosen = r;
                        slotId = s.Id;
                        break;
                    }
                }
                if (chosen != null) break;
            }
            Assert.IsNotNull(chosen);
            inv.AddRig(chosen.Id, chosen.Rarity);

            var view = new InRunInventoryView(_canvasGo.transform, loc);
            view.SetVisible(true);
            view.Refresh(world);

            Assert.IsTrue(world.TrySocketRigInRun(slotId, 0, chosen.Id));
            view.Refresh(world);
            Assert.IsTrue(world.TryUnsocketRigInRun(slotId, 0));
        }

        [Test]
        public void SettingsView_ReflectsLanguageFontAndDisplaySettings()
        {
            var loc = new LocalizationService(_db.Localization, "ko");
            var display = new DisplaySettingsState();
            display.SetMode(DisplayWindowMode.Windowed);
            display.SetResolution(1920, 1080);

            var audio = new AudioSettingsState();
            string tmpSave = Path.Combine(Path.GetTempPath(), $"sg_m4_save_{Guid.NewGuid():N}.json");
            var save = new SaveProfileService(tmpSave);
            save.LoadOrCreateDefault();

            var view = new SettingsView(_canvasGo.transform, audio, save, loc, display);
            view.SetVisible(true);
            view.SyncFromState(audio, save.Data);

            Text resLabel = view.Root.transform.Find("SettingsBox/BtnResolution/Label")?.GetComponent<Text>();
            Text modeLabel = view.Root.transform.Find("SettingsBox/BtnDisplayMode/Label")?.GetComponent<Text>();
            Assert.IsNotNull(resLabel);
            StringAssert.Contains("1920x1080", resLabel.text);
            StringAssert.Contains("Windowed", modeLabel.text);
        }

        [Test]
        public void ReplayBarView_RendersOpticalRibbonAndSlowMoSpeedReadout()
        {
            var world = new SimulationWorld(seed: 1234UL);
            var inv = LoadoutInventory.CreateStarter(_db, "striker");
            world.Initialize(_db, inv, startStage1: true);
            world.StartStage(3, directBossId: "dreadnought");

            var recorder = new ReplayRecorder();
            recorder.BeginRecording();
            var cmd = new InputCommand { FirePrimary = true };
            for (int i = 0; i < 180; i++)
            {
                world.Step(SimulationWorld.FixedDt, in cmd);
                recorder.SampleStep(SimulationWorld.FixedDt, world);
            }
            recorder.StopRecording();

            var interp = new SnapshotInterpolator();
            var points = new List<ReplayPointEvent>
            {
                new ReplayPointEvent { Time = recorder.CurrentRecording.StartTime + 1.5f, Points = 200, BasePoints = 100, Fever = true }
            };
            ReplayHighlightClip clip = ReplayRecorder.SelectHighlightWindow(points, recorder.CurrentRecording.StartTime, recorder.CurrentRecording.EndTime);
            Assert.IsNotNull(clip);
            Assert.Greater(clip.HoldPlayback, 0.1f);
            interp.LoadHighlightClip(recorder.CurrentRecording, clip, autoPlay: true);
            interp.StepPlayback(clip.SlowPlaybackStart + clip.RampPlayback + clip.HoldPlayback * 0.5f);

            var view = new ReplayBarView(_canvasGo.transform, new LocalizationService(_db.Localization, "en"));
            view.SetVisible(true);
            view.Refresh(interp, new List<ReplayHighlightWindow>(), 0.05f);

            Text spdTxt = view.Root.transform.Find("BtnSpeed/Label")?.GetComponent<Text>();
            Assert.IsNotNull(spdTxt);
            StringAssert.Contains("SLOW", spdTxt.text);
            VectorCanvasGraphic[] vgs = view.Root.GetComponentsInChildren<VectorCanvasGraphic>(true);
            Assert.AreEqual(2, vgs.Length);
        }
    }
}
