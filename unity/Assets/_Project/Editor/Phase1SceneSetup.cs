using System.IO;
using SpaceGladiator.App;
using SpaceGladiator.Presentation;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace SpaceGladiator.Editor
{
    /// <summary>
    /// Creates and registers the Phase 1 playable ArenaPrototype scene.
    /// </summary>
    public static class Phase1SceneSetup
    {
        public const string ScenePath = "Assets/_Project/Scenes/ArenaPrototype.unity";

        [MenuItem("Space Gladiator/Create Phase 1 Arena Scene")]
        public static void CreateSceneBatch()
        {
            string dir = Path.GetDirectoryName(Path.Combine(Directory.GetCurrentDirectory(), ScenePath));
            if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir))
                Directory.CreateDirectory(dir);

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            var camGo = new GameObject("Main Camera") { tag = "MainCamera" };
            var cam = camGo.AddComponent<Camera>();
            cam.orthographic = true;
            cam.orthographicSize = 360f;
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.008f, 0.012f, 0.025f, 1f);
            cam.nearClipPlane = -50f;
            cam.farClipPlane = 50f;
            camGo.transform.position = new Vector3(640f, 360f, -10f);
            var camController = camGo.AddComponent<ArenaCameraController>();

            var rootGo = new GameObject("GameRoot");
            var renderer = rootGo.AddComponent<DebugArenaRenderer>();
            var bootstrap = rootGo.AddComponent<ArenaBootstrap>();

            var so = new SerializedObject(bootstrap);
            so.FindProperty("cameraController").objectReferenceValue = camController;
            so.FindProperty("arenaRenderer").objectReferenceValue = renderer;
            so.ApplyModifiedPropertiesWithoutUndo();

            EditorSceneManager.SaveScene(scene, ScenePath);
            RegisterSceneInBuildSettings(ScenePath);
            AssetDatabase.Refresh();
            Debug.Log($"[SG.Editor] Created Phase 1 scene at '{ScenePath}'.");
        }

        private static void RegisterSceneInBuildSettings(string scenePath)
        {
            var existing = EditorBuildSettings.scenes;
            foreach (var s in existing)
            {
                if (s.path == scenePath) return;
            }

            var updated = new EditorBuildSettingsScene[existing.Length + 1];
            updated[0] = new EditorBuildSettingsScene(scenePath, true);
            for (int i = 0; i < existing.Length; i++)
                updated[i + 1] = existing[i];
            EditorBuildSettings.scenes = updated;
        }
    }
}
