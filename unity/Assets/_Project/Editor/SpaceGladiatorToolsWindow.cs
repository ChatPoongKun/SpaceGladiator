using System.IO;
using SpaceGladiator.Data;
using UnityEditor;
using UnityEngine;
using UnityEngine.UIElements;

namespace SpaceGladiator.Editor
{
    public sealed class SpaceGladiatorToolsWindow : EditorWindow
    {
        private Label _statusLabel;

        [MenuItem("Space Gladiator/Tools Window")]
        public static void OpenWindow()
        {
            var win = GetWindow<SpaceGladiatorToolsWindow>("Space Gladiator Tools");
            win.minSize = new Vector2(360f, 260f);
        }

        private void CreateGUI()
        {
            var root = rootVisualElement;
            root.style.paddingLeft = 12;
            root.style.paddingRight = 12;
            root.style.paddingTop = 12;

            root.Add(new Label("Space Gladiator — Unity 6 Migration Tools")
            {
                style = { unityFontStyleAndWeight = FontStyle.Bold, fontSize = 15, marginBottom = 8 }
            });

            _statusLabel = new Label("Click 'Validate JSON Data' to inspect catalogs.")
            {
                style = { whiteSpace = WhiteSpace.Normal, marginBottom = 10 }
            };
            root.Add(_statusLabel);

            root.Add(new Button(ValidateCatalogs) { text = "Validate JSON Data", style = { height = 28, marginBottom = 6 } });
            root.Add(new Button(MainSceneSetup.CreateMainScene) { text = "Rebuild MainGame.unity", style = { height = 28, marginBottom = 6 } });
            root.Add(new Button(ResetLocalProfile) { text = "Delete Local Save Profile", style = { height = 28 } });
        }

        private void ValidateCatalogs()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            GameDatabase db = GameDatabase.LoadFromDirectory(dataDir);
            ValidationResult res = GameDataValidator.Validate(db);
            _statusLabel.text = $"Valid: {res.IsValid} | Errors: {res.Errors.Count} | Warnings: {res.Warnings.Count}\n" +
                                $"Chassis: {db.Chassis.Items.Count}, Modules: {db.Modules.Items.Count}, " +
                                $"Rigs: {db.Rigs.Items.Count}, TechTrees: {db.TechTrees.Trees.Count}";
        }

        private void ResetLocalProfile()
        {
            string path = Path.Combine(Application.persistentDataPath, "space_gladiator_profile.json");
            if (File.Exists(path)) File.Delete(path);
            _statusLabel.text = $"Deleted local save profile (if present) at:\n{path}";
        }
    }
}
