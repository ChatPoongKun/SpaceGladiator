using System.IO;
using NUnit.Framework;
using SpaceGladiator.App;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class M1RenderingAndLocalizationTests
    {
        [Test]
        public void CustomUniversal2DAndUiShadersCompile()
        {
            string[] shaderNames =
            {
                "SpaceGladiator/VectorUnlit",
                "SpaceGladiator/StageBackground",
                "SpaceGladiator/ShieldArcCloud",
                "SpaceGladiator/FrostedGlass",
                "SpaceGladiator/VectorUI",
                "SpaceGladiator/GaussianBlur",
                "SpaceGladiator/RadialGlow"
            };

            foreach (string name in shaderNames)
            {
                Shader s = Shader.Find(name);
                Assert.IsNotNull(s, $"Shader '{name}' must exist.");
                Assert.IsTrue(s.isSupported, $"Shader '{name}' must compile without unsupported errors.");
            }
        }

        [Test]
        public void ViewportLetterboxAndDisplaySettings_WorkForMultiAspectAndSerialization()
        {
            Rect r169 = ViewportLetterboxController.ComputeNormalizedRect(1920, 1080);
            Assert.AreEqual(0f, r169.x, 1e-3f);
            Assert.AreEqual(1f, r169.width, 1e-3f);

            Rect r219 = ViewportLetterboxController.ComputeNormalizedRect(2560, 1080);
            Assert.Greater(r219.x, 0.1f);
            Assert.Less(r219.width, 0.8f);

            Rect r43 = ViewportLetterboxController.ComputeNormalizedRect(1024, 768);
            Assert.Greater(r43.y, 0.1f);
            Assert.Less(r43.height, 0.8f);

            var ds = new DisplaySettingsState();
            ds.SetMode(DisplayWindowMode.Windowed);
            ds.SetResolution(1600, 900);
            string serialized = ds.Serialize();

            var loaded = new DisplaySettingsState();
            Assert.IsTrue(loaded.TryParseAndApply(serialized));
            Assert.AreEqual(DisplayWindowMode.Windowed, loaded.Mode);
            Assert.AreEqual(1600, loaded.SelectedWidth);
            Assert.AreEqual(900, loaded.SelectedHeight);
            Assert.AreEqual("16:9", DisplaySettingsState.FormatAspect(1920, 1080));
            Assert.AreEqual(12, DisplaySettingsState.GetPresetResolutions().Count);
        }

        [Test]
        public void VectorCanvasGraphic_PopulatesTopLeftVirtualCoordinatesCleanly()
        {
            var go = new GameObject("TestVectorGraphic", typeof(RectTransform), typeof(CanvasRenderer), typeof(VectorCanvasGraphic));
            try
            {
                var rt = go.GetComponent<RectTransform>();
                rt.sizeDelta = new Vector2(1280f, 720f);
                var vg = go.GetComponent<VectorCanvasGraphic>();
                vg.SetAdditive(true);
                vg.ClearGeometry();

                vg.AddGradientQuadH(62f, 424f, 314f, 35f, ThemeTokens.PlateLeft, ThemeTokens.PlateDark);
                vg.AddArc(640f, 612f, 72f, 0f, Mathf.PI, 5f, 16, ThemeTokens.IceGlow);
                vg.AddDiamond(100f, 100f, 4f, ThemeTokens.IceWhite);

                Assert.Greater(vg.VertexCount, 30);
                Assert.Greater(vg.TriangleCount, 20);
                Vector2 topLeft = vg.ToLocal(0f, 0f);
                Assert.AreEqual(-640f, topLeft.x, 1e-2f);
                Assert.AreEqual(360f, topLeft.y, 1e-2f);
            }
            finally
            {
                Object.DestroyImmediate(go);
            }
        }

        [Test]
        public void LocalizationService_SwitchesKoreanEnglishAndFonts()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            GameDatabase db = GameDatabase.LoadFromDirectory(dataDir);

            var loc = new LocalizationService(db.Localization, "ko");
            string koTitle = loc.Get("menu.title.launch", "MISSING");
            loc.SetLanguage("en");
            string enTitle = loc.Get("menu.title.launch", "MISSING");

            Assert.AreNotEqual("MISSING", koTitle);
            Assert.AreNotEqual("MISSING", enTitle);
            Assert.AreNotEqual(koTitle, enTitle);

            Assert.IsNotNull(loc.LoadActiveUnityFont());
            loc.CycleFont();
            Assert.AreEqual(LocalizationService.FontDrift, loc.FontId);
            Assert.IsNotNull(loc.LoadActiveUnityFont());
        }
    }
}
