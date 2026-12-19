using System;
using System.IO;
using SpaceGladiator.App;
using SpaceGladiator.Core;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.Rendering;
using SpaceGladiator.Sim;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering.Universal;
using UnityEngine.SceneManagement;

namespace SpaceGladiator.Editor
{
    /// <summary>
    /// Deterministic automated Visual QA screenshot dumper.
    /// Captures 1280x720 offscreen PNGs of Title, Combat, Boss, Armory, TechTree, and Replay views
    /// into scratch/qa/ for side-by-side comparison against LOVE2D reference screenshots.
    /// </summary>
    public static class VisualQaCapture
    {
        public const int Width = 1280;
        public const int Height = 720;

        public static string OutputRoot => Path.Combine(
            @"C:\Users\sera1\.gemini\antigravity\brain\8f3983d8-867f-46e3-b000-0f08fe0e7f28\scratch",
            "qa_captures");

        [MenuItem("Space Gladiator/Capture Visual QA Screenshots")]
        public static void CaptureAllScenes()
        {
            MainSceneSetup.EnsureFrostedGlassRendererFeature();
            if (!File.Exists(Path.Combine(Application.dataPath, "_Project", "Scenes", "MainGame.unity")))
            {
                MainSceneSetup.CreateMainScene();
            }

            Scene scene = EditorSceneManager.OpenScene(MainSceneSetup.MainScenePath, OpenSceneMode.Single);
            MainSceneSetup.EnsureGlobalBloomVolume();
            EditorSceneManager.SaveScene(scene);
            var app = UnityEngine.Object.FindAnyObjectByType<SpaceGladiatorApp>();
            var camCtrl = UnityEngine.Object.FindAnyObjectByType<ArenaCameraController>();
            var renderer = UnityEngine.Object.FindAnyObjectByType<BattleSceneRenderer>();
            Camera cam = Camera.main;

            if (app == null || cam == null || renderer == null)
            {
                Debug.LogError("[VisualQaCapture] Missing SpaceGladiatorApp / Main Camera / BattleSceneRenderer in MainGame.unity");
                return;
            }

            string outDir = OutputRoot;
            Directory.CreateDirectory(outDir);

            app.InitializeApplication();
            Canvas.ForceUpdateCanvases();

            cam.backgroundColor = new Color(0.003f, 0.006f, 0.014f, 1f);
            cam.nearClipPlane = 0.1f;
            cam.farClipPlane = 50f;

            var rt = new RenderTexture(Width, Height, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB)
            {
                antiAliasing = 4
            };
            var perspRt = new RenderTexture(Width, Height, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB)
            {
                antiAliasing = 4
            };
            var tex = new Texture2D(Width, Height, TextureFormat.RGB24, false);
            RenderTexture prevTarget = cam.targetTexture;
            RenderTexture prevActive = RenderTexture.active;

            try
            {
                cam.targetTexture = rt;

                // 1. Title Showcase
                app.EnterTitleShowcase();
                StepDemoFrames(app, renderer, camCtrl, 45);
                app.TitleView?.Refresh(app.SaveService.Data, app.Inventory.Chassis?.Name ?? app.Inventory.ChassisId, hasReplay: false, realDt: 0.4f);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "01_title.png"), isTitle: true);

                // 2. Live Combat (Waves + Enemies + Projectiles + Recorder sampling for highlight replay)
                app.StartNewRun(skipEntryWarp: true);
                app.World.Enemies.SpawnEscort(1, app.World.Ship.Position + new Vec2(240f, 80f), 0f, app.World.Ship.Position);
                app.World.Enemies.SpawnEscort(2, app.World.Ship.Position + new Vec2(-220f, 120f), 0f, app.World.Ship.Position);
                app.World.Enemies.SpawnEscort(3, app.World.Ship.Position + new Vec2(160f, -150f), 0f, app.World.Ship.Position);
                var combatCmd = new InputCommand { MoveRight = true, FirePrimary = true, AimWorldPosition = app.World.Ship.Position + new Vec2(240f, 80f) };
                for (int i = 0; i < 45; i++)
                {
                    app.World.Step(SimulationWorld.FixedDt, in combatCmd);
                    renderer.Particles?.ProcessEvents(app.World.Events.Events, app.World.Ship);
                    renderer.UpdateVisuals(SimulationWorld.FixedDt, app.World, isTitleScreen: false);
                    app.Recorder?.RecordExcitementEvents(app.World.Events.Events);
                    app.Recorder?.SampleStep(SimulationWorld.FixedDt, app.World);
                }
                camCtrl?.Sync(app.World, Vec2.Zero);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "02_combat.png"), isTitle: false);

                // 3. Boss Encounter (Aurelia Dreadnought)
                app.World.StartStage(3, directBossId: "dreadnought");
                for (int i = 0; i < 150; i++)
                {
                    var bossCmd = new InputCommand { FirePrimary = true, AimWorldPosition = new Vec2(app.World.ArenaWidth * 0.5f, app.World.ArenaHeight * 0.72f) };
                    app.World.Step(SimulationWorld.FixedDt, in bossCmd);
                    renderer.Particles?.ProcessEvents(app.World.Events.Events, app.World.Ship);
                    renderer.UpdateVisuals(SimulationWorld.FixedDt, app.World, isTitleScreen: false);
                    app.Recorder?.RecordExcitementEvents(app.World.Events.Events);
                    app.Recorder?.SampleStep(SimulationWorld.FixedDt, app.World);
                }
                camCtrl?.Sync(app.World, Vec2.Zero);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "03_boss_dreadnought.png"), isTitle: false);

                // 4. AC6 3D-Tilted Frosted Glass Armory (over calm cosmic title showcase backdrop)
                app.OpenArmory();
                camCtrl?.Sync(app.World, Vec2.Zero);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "04_armory.png"), isTitle: true);

                // 4b. AC6 Armory Compare Mode (picker open + candidate selected -> compare delta bars & triangles)
                app.ArmoryView?.OpenPickerForComparePreview(app.Database, app.Inventory, app.TechTree);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "05_armory_compare.png"), isTitle: true);

                // 5. Embedded 3D-Tilted Orbital Neural Tech Tree
                app.OpenTechTree();
                camCtrl?.Sync(app.World, Vec2.Zero);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "05_tech_tree.png"), isTitle: true);

                // 6. Optical Wave Replay Bar + 0.5x Slow-Mo Highlight Clip
                app.OpenReplay();
                app.ReplayPlayer?.StepPlayback(0.95f);
                camCtrl?.Sync(app.ReplayPlayer, Vec2.Zero);
                app.ReplayBarView?.Refresh(app.ReplayPlayer, app.Recorder.ExtractHighlights(3), SimulationWorld.FixedDt);
                CapturePng(app, cam, renderer, app.ReplayPlayer, rt, perspRt, tex, Path.Combine(outDir, "06_replay_slowmo.png"), isTitle: false);

                // 6b. In-Run Rig Inventory (3-column tactical overlay matching love_07_inventory.png)
                app.StartNewRun(skipEntryWarp: true);
                if (app.Inventory != null && app.Database?.Rigs != null)
                {
                    int added = 0;
                    for (int r = 0; r < app.Database.Rigs.Items.Count && added < 6; r++)
                    {
                        var rig = app.Database.Rigs.Items[r];
                        app.Inventory.AddRig(rig.Id, rig.Rarity);
                        added++;
                    }
                }
                camCtrl?.Sync(app.World, Vec2.Zero);
                app.OpenInRunInventory();
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "07_inventory.png"), isTitle: false);

                // 6c. Frosted Glass System Settings View
                app.EnterTitleShowcase();
                camCtrl?.Sync(app.World, Vec2.Zero);
                app.OpenSettings();
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "08_settings.png"), isTitle: true);

                // 7. EN Localization Verification Pass (01_title_en & 04_armory_en)
                app.Localization?.SetLanguage("en");
                app.EnterTitleShowcase();
                StepDemoFrames(app, renderer, camCtrl, 20);
                app.TitleView?.Refresh(app.SaveService.Data, app.Inventory.Chassis?.Name ?? app.Inventory.ChassisId, hasReplay: true, realDt: 0.2f);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "01_title_en.png"), isTitle: true);

                app.ArmoryView?.ClosePicker();
                app.OpenArmory();
                camCtrl?.Sync(app.World, Vec2.Zero);
                CapturePng(app, cam, renderer, app.World, rt, perspRt, tex, Path.Combine(outDir, "04_armory_en.png"), isTitle: true);
                app.Localization?.SetLanguage("ko");

                Debug.Log($"[VisualQaCapture] Saved all screenshots to {outDir}");
            }
            finally
            {
                SG_FrostedGlassBackdropFeature.IsActive = false;
                cam.targetTexture = prevTarget;
                RenderTexture.active = prevActive;
                UnityEngine.Object.DestroyImmediate(rt);
                UnityEngine.Object.DestroyImmediate(perspRt);
                UnityEngine.Object.DestroyImmediate(tex);
            }
        }

        private static void StepDemoFrames(SpaceGladiatorApp app, BattleSceneRenderer renderer, ArenaCameraController camCtrl, int frames)
        {
            for (int i = 0; i < frames; i++)
            {
                app.DemoAI.MaintainShowcaseVitalsAndEnemies(app.World, SimulationWorld.FixedDt);
                var aiCmd = app.DemoAI.EvaluateInput(app.World, SimulationWorld.FixedDt);
                app.World.Step(SimulationWorld.FixedDt, in aiCmd);
                renderer.UpdateVisuals(SimulationWorld.FixedDt, app.World, isTitleScreen: true);
            }
            camCtrl?.Sync(app.World, Vec2.Zero);
        }

        private static void CapturePng(SpaceGladiatorApp app, Camera cam, BattleSceneRenderer renderer, IRenderStateProvider state, RenderTexture rt, RenderTexture perspRt, Texture2D tex, string filePath, bool isTitle)
        {
            renderer.UpdateVisuals(SimulationWorld.FixedDt, state, isTitle);
            if (!isTitle)
            {
                app.HudView?.Refresh(state, SimulationWorld.FixedDt);
            }
            Canvas.ForceUpdateCanvases();
            Camera perspCam = app.PerspectiveUiCamera;
            var baseData = cam.GetUniversalAdditionalCameraData();
            bool shouldOverlayPersp = SG_FrostedGlassBackdropFeature.IsActive && perspCam != null;
            bool wasInStack = shouldOverlayPersp && baseData != null && baseData.cameraStack != null && baseData.cameraStack.Contains(perspCam);

            if (wasInStack)
            {
                // Render Main Camera without PerspectiveUICamera first so _SG_FrostedBgTex is captured cleanly,
                // then composite PerspectiveUICamera ONCE into rt (zero double-render!).
                baseData.cameraStack.Remove(perspCam);
            }

            try
            {
                renderer.Render(state, cam);
                cam.Render();

                if (shouldOverlayPersp)
                {
                    var pData = perspCam.GetUniversalAdditionalCameraData();
                    CameraRenderType prevType = pData.renderType;
                    CameraClearFlags prevClear = perspCam.clearFlags;
                    Color prevBg = perspCam.backgroundColor;
                    RenderTexture prevPerspTarget = perspCam.targetTexture;
                    bool wasActive = SG_FrostedGlassBackdropFeature.IsActive;

                    try
                    {
                        SG_FrostedGlassBackdropFeature.IsActive = false;
                        pData.renderType = CameraRenderType.Base;
                        perspCam.clearFlags = CameraClearFlags.SolidColor;
                        perspCam.backgroundColor = new Color(0f, 0f, 0f, 0f);
                        perspCam.targetTexture = perspRt;
                        perspCam.Render();

                        RenderTexture.active = rt;
                        GL.PushMatrix();
                        GL.LoadPixelMatrix(0, Width, Height, 0);
                        Graphics.DrawTexture(new Rect(0, 0, Width, Height), perspRt);
                        GL.PopMatrix();
                    }
                    finally
                    {
                        SG_FrostedGlassBackdropFeature.IsActive = wasActive;
                        perspCam.targetTexture = prevPerspTarget;
                        perspCam.backgroundColor = prevBg;
                        perspCam.clearFlags = prevClear;
                        pData.renderType = prevType;
                    }
                }
            }
            finally
            {
                if (wasInStack && !baseData.cameraStack.Contains(perspCam))
                {
                    baseData.cameraStack.Add(perspCam);
                }
            }

            RenderTexture.active = rt;
            tex.ReadPixels(new Rect(0, 0, Width, Height), 0, 0);
            tex.Apply();
            File.WriteAllBytes(filePath, tex.EncodeToPNG());
        }
    }
}
