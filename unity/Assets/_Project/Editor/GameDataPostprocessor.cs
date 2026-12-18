using System;
using System.IO;
using SpaceGladiator.Data;
using UnityEditor;
using UnityEngine;

namespace SpaceGladiator.Editor
{
    /// <summary>
    /// Validates exported JSON SSOT catalogs whenever Assets/Resources/Data/*.json changes.
    /// </summary>
    public sealed class GameDataPostprocessor : AssetPostprocessor
    {
        private const string DataFolderPrefix = "Assets/Resources/Data/";

        private static void OnPostprocessAllAssets(
            string[] importedAssets,
            string[] deletedAssets,
            string[] movedAssets,
            string[] movedFromAssetPaths)
        {
            if (!ContainsDataJson(importedAssets) && !ContainsDataJson(movedAssets))
                return;

            ValidateFromMenu(logSuccess: true);
        }

        [MenuItem("Space Gladiator/Validate Game Data")]
        public static void ValidateMenuCommand()
        {
            ValidateFromMenu(logSuccess: true);
        }

        public static bool ValidateFromMenu(bool logSuccess)
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            if (!Directory.Exists(dataDir))
            {
                Debug.LogWarning($"[SG.Data] Directory not found: {dataDir}");
                return false;
            }

            try
            {
                GameDatabase db = GameDatabase.LoadFromDirectory(dataDir);
                ValidationResult result = GameDataValidator.Validate(db);

                foreach (string warning in result.Warnings)
                    Debug.LogWarning($"[SG.Data] {warning}");

                if (!result.IsValid)
                {
                    foreach (string error in result.Errors)
                        Debug.LogError($"[SG.Data] Validation error: {error}");
                    return false;
                }

                if (logSuccess)
                {
                    Debug.Log(
                        $"[SG.Data] Validation passed: {db.Chassis.Items.Count} chassis, " +
                        $"{db.Modules.Items.Count} modules, {db.Rigs.Items.Count} rigs, " +
                        $"{db.TechTrees.Trees.Count} tech trees, {db.EnemyTypes.Items.Count} enemy types.");
                }
                return true;
            }
            catch (Exception ex)
            {
                Debug.LogError($"[SG.Data] Failed to load or validate data: {ex.Message}");
                return false;
            }
        }

        private static bool ContainsDataJson(string[] paths)
        {
            if (paths == null) return false;
            foreach (string path in paths)
            {
                if (path.StartsWith(DataFolderPrefix, StringComparison.OrdinalIgnoreCase) &&
                    path.EndsWith(".json", StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }
            return false;
        }
    }
}
