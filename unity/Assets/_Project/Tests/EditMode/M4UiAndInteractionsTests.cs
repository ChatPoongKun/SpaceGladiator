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
using UnityEngine.EventSystems;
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

        [Test]
        public void ArmoryAndInventoryView_ScrollAndHoverAutoScrollMatchLove2D()
        {
            var loc = new LocalizationService(_db.Localization, "en");
            var inv = LoadoutInventory.CreateStarter(_db, "striker");
            var tech = new TechTreeService(_db, 10);
            var view = new ArmoryAndInventoryView(_canvasGo.transform, loc);
            view.SetVisible(true);
            view.BeginSession(inv);
            view.OpenPickerForComparePreview(_db, inv, tech, "primary_weapon_1");

            Assert.Greater(view.CatalogMaxScroll, 0f, "Primary weapon catalog must be scrollable.");
            var pickerContent = view.Root.transform.Find("LeftAssemblyPanel/PickerTree/ScrollViewport/PickerContent")?.GetComponent<RectTransform>();
            Assert.IsNotNull(pickerContent);
            Assert.AreEqual(1f, pickerContent.pivot.y, 0.001f, "PickerContent pivot.y must be 1 for top-aligned scrolling.");
            Assert.AreEqual(0f, pickerContent.anchoredPosition.y, 0.001f);

            // Dispatch a wheel scroll event on a child Cand_* card and verify it bubbles through UiPointerHooks
            // and normalizes InputSystem's default 6.0 delta-per-tick to exact 44px per notch.
            Assert.Greater(pickerContent.childCount, 4);
            GameObject firstCard = pickerContent.GetChild(0).gameObject;
            var scrollEv = new PointerEventData(EventSystem.current) { scrollDelta = new Vector2(0f, -6f) };
            ExecuteEvents.ExecuteHierarchy(firstCard, scrollEv, ExecuteEvents.scrollHandler);

            Assert.AreEqual(44f, view.CatalogScroll, 0.01f, "One wheel tick down must scroll catalog by 44px.");
            Assert.AreEqual(44f, pickerContent.anchoredPosition.y, 0.01f);
            Assert.Greater(view.WheelScrollCooldown, 0f, "Wheel scroll must activate auto-scroll cooldown.");

            // Hovering a bottom-clipped card while cooldown is active must NOT auto-scroll yet.
            GameObject fifthCard = pickerContent.GetChild(4).gameObject;
            var fifthHooks = fifthCard.GetComponent<UiPointerHooks>();
            Assert.IsNotNull(fifthHooks);
            float card4Top = 4f * 52f; // 208
            float card4H = 48f;        // bot = 256 > 242 viewport height (clipped by 14px at scroll=0)
            // Reset scroll to 0 and keep cooldown active
            view.HandleCatalogWheelScroll(1f); // scrolls back to 0 and sets cooldown = 0.14s
            Assert.AreEqual(0f, view.CatalogScroll, 0.01f);
            Assert.Greater(view.WheelScrollCooldown, 0f);

            fifthHooks.PointerEntered?.Invoke();
            Assert.AreEqual(0f, view.CatalogScrollTarget, 0.01f, "Auto-scroll must pause during wheel cooldown.");
            // Hover must NOT destroy existing card GameObjects
            Assert.IsTrue(fifthCard != null, "Hovering a catalog card must not destroy and recreate card GameObjects.");

            // After cooldown expires, hovering bottom-clipped card targets minimal scroll distance (14px) and smoothly converges
            view.TickScroll(0.2f);
            Assert.AreEqual(14f, view.CatalogScrollTarget, 0.5f, "Hovering bottom-clipped card must target minimal scroll distance.");
            for (int i = 0; i < 15; i++) view.TickScroll(0.03f);
            Assert.AreEqual(14f, view.CatalogScroll, 0.5f, "Catalog scroll must converge to reveal bottom-clipped card.");

            // Hovering top-clipped card while scrolled down targets minimal upward scroll (0)
            view.ClearHoveredListItem("part:" + fifthCard.name.Substring("Cand_".Length));
            view.SetHoveredListItem(isCatalog: true, "part:" + firstCard.name.Substring("Cand_".Length), 0f, 48f);
            Assert.AreEqual(0f, view.CatalogScrollTarget, 0.5f, "Hovering top-clipped card must target minimal upward scroll.");
            Assert.Greater(card4Top + card4H, 242f);

            // Overview ASSEMBLY scroll on a 9-slot chassis (juggernaut)
            var jugInv = LoadoutInventory.CreateStarter(_db, "juggernaut");
            view.BeginSession(jugInv);
            view.Refresh(_db, jugInv, tech);

            Assert.Greater(view.SlotMaxScroll, 0f, "9-slot chassis overview must be scrollable.");
            var asmContent = view.Root.transform.Find("LeftAssemblyPanel/AssemblyTree/AssemblyContent")?.GetComponent<RectTransform>();
            Assert.IsNotNull(asmContent);
            Assert.AreEqual(1f, asmContent.pivot.y, 0.001f, "AssemblyContent pivot.y must be 1 for top-aligned scrolling.");

            Transform firstSlot = null;
            for (int i = 0; i < asmContent.childCount; i++)
            {
                if (asmContent.GetChild(i).name.StartsWith("Slot_", StringComparison.Ordinal))
                {
                    firstSlot = asmContent.GetChild(i);
                    break;
                }
            }
            Assert.IsNotNull(firstSlot);
            var asmScrollEv = new PointerEventData(EventSystem.current) { scrollDelta = new Vector2(0f, -6f) };
            ExecuteEvents.ExecuteHierarchy(firstSlot.gameObject, asmScrollEv, ExecuteEvents.scrollHandler);
            Assert.AreEqual(44f, view.SlotScroll, 0.01f, "One wheel tick down on overview slot must bubble and scroll by 44px.");
            Assert.AreEqual(44f, asmContent.anchoredPosition.y, 0.01f);
        }

        [Test]
        public void InRunInventoryView_RigScrollAndBubblingMatchLove2D()
        {
            var loc = new LocalizationService(_db.Localization, "en");
            var inv = LoadoutInventory.CreateStarter(_db, "striker");
            foreach (var rigDef in _db.Rigs.Items)
            {
                inv.AddRig(rigDef.Id, rigDef.Rarity);
            }
            var world = new SimulationWorld(seed: 888UL);
            world.Initialize(_db, inv, startStage1: true);

            var view = new InRunInventoryView(_canvasGo.transform, loc);
            view.SetVisible(true);
            view.Refresh(world);

            Assert.Greater(view.RigMaxScroll, 0f, "Full rig list must be scrollable.");
            var rigContent = view.Root.transform.Find("RigsParent/RigContent")?.GetComponent<RectTransform>();
            Assert.IsNotNull(rigContent);
            Assert.AreEqual(1f, rigContent.pivot.y, 0.001f, "RigContent pivot.y must be 1 for top-aligned scrolling.");
            Assert.AreEqual(0f, rigContent.anchoredPosition.y, 0.001f);

            // Scrolling on a child RigCard_* must bubble and scroll by exact 52px per tick
            GameObject rigCard = rigContent.GetChild(0).gameObject;
            var ev1 = new PointerEventData(EventSystem.current) { scrollDelta = new Vector2(0f, -6f) };
            ExecuteEvents.ExecuteHierarchy(rigCard, ev1, ExecuteEvents.scrollHandler);
            Assert.AreEqual(52f, view.RigScroll, 0.01f, "One wheel tick down on RigCard must scroll by 52px.");
            Assert.AreEqual(52f, rigContent.anchoredPosition.y, 0.01f);

            // Scrolling on a hardpoint Slot_* outside the rig tray must ALSO scroll rig tray (matches inventory_ui.lua)
            Transform slotObj = view.Root.transform.Find("SlotsParent")?.GetChild(0);
            Assert.IsNotNull(slotObj);
            var ev2 = new PointerEventData(EventSystem.current) { scrollDelta = new Vector2(0f, -6f) };
            ExecuteEvents.ExecuteHierarchy(slotObj.gameObject, ev2, ExecuteEvents.scrollHandler);
            Assert.AreEqual(104f, view.RigScroll, 0.01f, "Wheel scroll anywhere on inventory screen must scroll rig tray by 52px.");
            Assert.AreEqual(104f, rigContent.anchoredPosition.y, 0.01f);

            // Clicking compatible filter button must reset rig scroll to 0
            Button compatBtn = view.Root.transform.Find("BtnFilterCompat")?.GetComponent<Button>();
            Assert.IsNotNull(compatBtn);
            compatBtn.onClick.Invoke();
            Assert.AreEqual(0f, view.RigScroll, 0.01f, "Switching rig filter must reset rig scroll to 0.");
        }
    }
}
