using System.Collections.Generic;
using SpaceGladiator.App;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.Rendering;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem.UI;
using UnityEngine.Rendering;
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

            // Main Orthographic Camera (renders world + 2D HUD canvas on Default layer, excludes UI layer 5)
            int uiLayer = LayerMask.NameToLayer("UI");
            if (uiLayer < 0) uiLayer = 5;
            int uiMask = 1 << uiLayer;

            var camGo = new GameObject("Main Camera");
            camGo.tag = "MainCamera";
            var cam = camGo.AddComponent<Camera>();
            cam.orthographic = true;
            cam.orthographicSize = 360f;
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.003f, 0.006f, 0.014f, 1f);
            cam.nearClipPlane = 0.1f;
            cam.farClipPlane = 50f;
            cam.cullingMask = ~uiMask;
            cam.allowHDR = true;
            cam.transform.position = new Vector3(640f, 360f, -10f);
            camGo.AddComponent<AudioListener>();
            camGo.AddComponent<ViewportLetterboxController>();
            var camCtrl = camGo.AddComponent<ArenaCameraController>();
            EnsureFrostedGlassRendererFeature();

            // URP Overlay Perspective Camera for 3D-tilted Frosted Glass UI on UI layer
            var perspCamGo = new GameObject("PerspectiveUICamera");
            var perspCam = perspCamGo.AddComponent<Camera>();
            perspCam.orthographic = false;
            perspCam.fieldOfView = 35f;
            perspCam.nearClipPlane = 0.5f;
            perspCam.farClipPlane = 200f;
            perspCam.cullingMask = uiMask;
            perspCamGo.transform.position = new Vector3(0f, 0f, -20f);
            var perspData = perspCam.GetUniversalAdditionalCameraData();
            perspData.renderType = CameraRenderType.Overlay;
            var mainCamData = cam.GetUniversalAdditionalCameraData();
            mainCamData.renderPostProcessing = true;
            if (!mainCamData.cameraStack.Contains(perspCam))
            {
                mainCamData.cameraStack.Add(perspCam);
            }
            EnsureGlobalBloomVolume();

            // Root 2D Canvas (ScreenSpaceCamera on Default layer 0)
            var canvasGo = new GameObject("MainCanvas");
            canvasGo.layer = 0;
            var canvas = canvasGo.AddComponent<Canvas>();
            canvas.renderMode = RenderMode.ScreenSpaceCamera;
            canvas.worldCamera = cam;
            canvas.planeDistance = 1f;
            var scaler = canvasGo.AddComponent<CanvasScaler>();
            scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            scaler.referenceResolution = new Vector2(1280f, 720f);
            scaler.matchWidthOrHeight = 0.5f;
            canvasGo.AddComponent<GraphicRaycaster>();

            // Perspective 3D UI Canvas (ScreenSpaceCamera on UI layer 5)
            var perspCanvasGo = new GameObject("PerspectiveCanvas");
            perspCanvasGo.layer = uiLayer;
            var perspCanvas = perspCanvasGo.AddComponent<Canvas>();
            perspCanvas.renderMode = RenderMode.ScreenSpaceCamera;
            perspCanvas.worldCamera = perspCam;
            perspCanvas.planeDistance = 10f;
            var pScaler = perspCanvasGo.AddComponent<CanvasScaler>();
            pScaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            pScaler.referenceResolution = new Vector2(1280f, 720f);
            pScaler.matchWidthOrHeight = 0.5f;
            perspCanvasGo.AddComponent<GraphicRaycaster>();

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

        public static void EnsureGlobalBloomVolume()
        {
            var vol = Object.FindAnyObjectByType<Volume>();
            if (vol == null)
            {
                var volGo = new GameObject("GlobalPostProcessVolume");
                vol = volGo.AddComponent<Volume>();
            }
            vol.isGlobal = true;
            vol.priority = 1f;

            const string profilePath = "Assets/_Project/Scenes/MainGameBloomProfile.asset";
            var profile = AssetDatabase.LoadAssetAtPath<VolumeProfile>(profilePath);
            bool needsRebuild = profile == null || profile.components == null || profile.components.Count == 0;
            if (!needsRebuild)
            {
                foreach (var c in profile.components)
                {
                    if (c == null) { needsRebuild = true; break; }
                }
                if (!profile.TryGet<Bloom>(out _)) needsRebuild = true;
            }

            if (needsRebuild)
            {
                if (profile != null)
                {
                    AssetDatabase.DeleteAsset(profilePath);
                }
                profile = ScriptableObject.CreateInstance<VolumeProfile>();
                profile.name = "MainGameBloomProfile";
                AssetDatabase.CreateAsset(profile, profilePath);

                var bloom = profile.Add<Bloom>(true);
                bloom.name = "Bloom";
                bloom.threshold.Override(0.95f);
                bloom.intensity.Override(0.36f);
                bloom.scatter.Override(0.60f);
                bloom.highQualityFiltering.Override(true);
                AssetDatabase.AddObjectToAsset(bloom, profile);
                EditorUtility.SetDirty(bloom);
                EditorUtility.SetDirty(profile);
                AssetDatabase.SaveAssets();
            }

            vol.sharedProfile = profile;
            EditorUtility.SetDirty(vol);
        }
    }
}
