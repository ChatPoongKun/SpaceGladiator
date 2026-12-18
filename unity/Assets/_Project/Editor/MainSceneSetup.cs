using System.Collections.Generic;
using SpaceGladiator.App;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.Rendering;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem.UI;
using UnityEngine.Rendering.Universal;
using UnityEngine.SceneManagement;
using UnityEngine.UI;

namespace SpaceGladiator.Editor
{
    public static class MainSceneSetup
    {
        public const string MainScenePath = "Assets/_Project/Scenes/MainGame.unity";

        [MenuItem("Space Gladiator/Setup Main Game Scene")]
        public static void CreateMainScene()
        {
            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            // Main Orthographic Camera
            var camGo = new GameObject("Main Camera");
            camGo.tag = "MainCamera";
            var cam = camGo.AddComponent<Camera>();
            cam.orthographic = true;
            cam.orthographicSize = 360f;
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.003f, 0.006f, 0.014f, 1f);
            cam.nearClipPlane = 0.1f;
            cam.farClipPlane = 50f;
            cam.allowHDR = true;
            cam.transform.position = new Vector3(640f, 360f, -10f);
            camGo.AddComponent<AudioListener>();
            camGo.AddComponent<ViewportLetterboxController>();
            var camCtrl = camGo.AddComponent<ArenaCameraController>();
            EnsureFrostedGlassRendererFeature();

            // Root Canvas (ScreenSpaceCamera so URP Render Graph blur & VisualQaCapture both include crisp vector UI)
            var canvasGo = new GameObject("MainCanvas");
            var canvas = canvasGo.AddComponent<Canvas>();
            canvas.renderMode = RenderMode.ScreenSpaceCamera;
            canvas.worldCamera = cam;
            canvas.planeDistance = 1f;
            var scaler = canvasGo.AddComponent<CanvasScaler>();
            scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            scaler.referenceResolution = new Vector2(1280f, 720f);
            scaler.matchWidthOrHeight = 0.5f;
            canvasGo.AddComponent<GraphicRaycaster>();

            // EventSystem (Input System)
            var eventGo = new GameObject("EventSystem");
            eventGo.AddComponent<EventSystem>();
            eventGo.AddComponent<InputSystemUIInputModule>();

            // Application Root
            var appGo = new GameObject("SpaceGladiatorApp");
            var renderer = appGo.AddComponent<BattleSceneRenderer>();
            var app = appGo.AddComponent<SpaceGladiatorApp>();

            SerializedObject so = new SerializedObject(app);
            so.FindProperty("cameraController").objectReferenceValue = camCtrl;
            so.FindProperty("sceneRenderer").objectReferenceValue = renderer;
            so.FindProperty("canvasRoot").objectReferenceValue = canvasGo.transform;
            so.ApplyModifiedPropertiesWithoutUndo();

            EditorSceneManager.SaveScene(scene, MainScenePath);

            // Register MainGame.unity as Build Scene #0
            var existing = EditorBuildSettings.scenes;
            var updated = new EditorBuildSettingsScene[existing.Length + 1];
            updated[0] = new EditorBuildSettingsScene(MainScenePath, true);
            int writeIdx = 1;
            for (int i = 0; i < existing.Length; i++)
            {
                if (existing[i].path == MainScenePath) continue;
                if (writeIdx < updated.Length) updated[writeIdx++] = existing[i];
            }
            System.Array.Resize(ref updated, writeIdx);
            EditorBuildSettings.scenes = updated;

            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            Debug.Log($"[SpaceGladiator] Created and registered {MainScenePath}");
        }

        public static void EnsureFrostedGlassRendererFeature()
        {
            const string rendererPath = "Assets/Settings/Renderer2D.asset";
            var rendererData = AssetDatabase.LoadAssetAtPath<ScriptableRendererData>(rendererPath);
            if (rendererData == null) return;

            for (int i = 0; i < rendererData.rendererFeatures.Count; i++)
            {
                if (rendererData.rendererFeatures[i] is SG_FrostedGlassBackdropFeature)
                {
                    return;
                }
            }

            var feature = ScriptableObject.CreateInstance<SG_FrostedGlassBackdropFeature>();
            feature.name = "SG_FrostedGlassBackdropFeature";
            feature.Create();
            AssetDatabase.AddObjectToAsset(feature, rendererData);
            rendererData.rendererFeatures.Add(feature);
            rendererData.SetDirty();
            EditorUtility.SetDirty(rendererData);
            AssetDatabase.SaveAssets();
        }
    }
}
