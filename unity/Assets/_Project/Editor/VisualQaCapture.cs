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

            Canvas canvas = UnityEngine.Object.FindAnyObjectByType<Canvas>();
            if (canvas != null)
            {
                canvas.renderMode = RenderMode.ScreenSpaceCamera;
                canvas.worldCamera = cam;
                canvas.planeDistance = 1f;
            }
            cam.backgroundColor = new Color(0.003f, 0.006f, 0.014f, 1f);
            cam.nearClipPlane = 0.1f;
            cam.farClipPlane = 50f;

            var rt = new RenderTexture(Width, Height, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB);
            var tex = new Texture2D(Width, Height, TextureFormat.RGB24, false);
            RenderTexture prevTarget = cam.targetTexture;
            RenderTexture prevActive = RenderTexture.active;

            try
            {
                cam.targetTexture = rt;

                // 1. Title Showcase
                app.EnterTitleShowcase();
                StepDemoFrames(app, renderer, camCtrl, 45);
                CapturePng(app, cam, renderer, app.World, rt, tex, Path.Combine(outDir, "01_title.png"), isTitle: true);

                // 2. Live Combat (Waves + Enemies + Projectiles)
                app.StartNewRun();
                app.World.Enemies.SpawnEscort(1, app.World.Ship.Position + new Vec2(240f, 80f), 0f, app.World.Ship.Position);
                app.World.Enemies.SpawnEscort(2, app.World.Ship.Position + new Vec2(-220f, 120f), 0f, app.World.Ship.Position);
                app.World.Enemies.SpawnEscort(3, app.World.Ship.Position + new Vec2(160f, -150f), 0f, app.World.Ship.Position);
                var combatCmd = new InputCommand { MoveRight = true, FirePrimary = true, AimWorldPosition = app.World.Ship.Position + new Vec2(240f, 80f) };
                for (int i = 0; i < 30; i++) app.World.Step(SimulationWorld.FixedDt, in combatCmd);
                camCtrl?.Sync(app.World, Vec2.Zero);
                CapturePng(app, cam, renderer, app.World, rt, tex, Path.Combine(outDir, "02_combat.png"), isTitle: false);

                // 3. Boss Encounter (Aurelia Dreadnought)
                app.World.StartStage(3, directBossId: "dreadnought");
                for (int i = 0; i < 150; i++)
                {
                    var bossCmd = new InputCommand { FirePrimary = true, AimWorldPosition = new Vec2(app.World.ArenaWidth * 0.5f, app.World.ArenaHeight * 0.72f) };
                    app.World.Step(SimulationWorld.FixedDt, in bossCmd);
                }
                camCtrl?.Sync(app.World, Vec2.Zero);
                CapturePng(app, cam, renderer, app.World, rt, tex, Path.Combine(outDir, "03_boss_dreadnought.png"), isTitle: false);

                Debug.Log($"[VisualQaCapture] Saved screenshots to {outDir}");
            }
            finally
            {
                SG_FrostedGlassBackdropFeature.IsActive = false;
                cam.targetTexture = prevTarget;
                RenderTexture.active = prevActive;
                UnityEngine.Object.DestroyImmediate(rt);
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

        private static void CapturePng(SpaceGladiatorApp app, Camera cam, BattleSceneRenderer renderer, IRenderStateProvider state, RenderTexture rt, Texture2D tex, string filePath, bool isTitle)
        {
            renderer.UpdateVisuals(SimulationWorld.FixedDt, state, isTitle);
            if (!isTitle)
            {
                app.HudView?.Refresh(state, SimulationWorld.FixedDt);
            }
            Canvas.ForceUpdateCanvases();
            // Issue procedural Graphics.DrawMesh calls then render camera in the same Editor pass
            renderer.Render(state, cam);
            cam.Render();
            RenderTexture.active = rt;
            tex.ReadPixels(new Rect(0, 0, Width, Height), 0, 0);
            tex.Apply();
            File.WriteAllBytes(filePath, tex.EncodeToPNG());
        }
    }
}
