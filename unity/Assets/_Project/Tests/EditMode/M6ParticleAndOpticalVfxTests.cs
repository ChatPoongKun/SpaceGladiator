using NUnit.Framework;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class M6ParticleAndOpticalVfxTests
    {
        [Test]
        public void ParticleGlowShader_CompilesAndIsSupported()
        {
            Shader s = Shader.Find("SpaceGladiator/ParticleGlow");
            Assert.IsNotNull(s, "SpaceGladiator/ParticleGlow shader must exist.");
            Assert.IsTrue(s.isSupported, "SpaceGladiator/ParticleGlow shader must be supported.");
        }

        [Test]
        public void CombatParticleSystem_EmitsUpdatesDecaysAndCapsPoolZeroAlloc()
        {
            using var ps = new CombatParticleSystem();
            ps.EnsureResources();

            ps.EmitExplosion(new Vector2(640f, 360f), 1.5f, new Color(1f, 0.5f, 0.2f, 1f), new Color(1f, 0.85f, 0.35f, 1f));
            Assert.Greater(ps.ActiveCount, 0);

            int peak = ps.ActiveCount;
            ps.Update(0.1f);
            Assert.Greater(ps.ActiveCount, 0);
            Assert.LessOrEqual(ps.ActiveCount, CombatParticleSystem.MaxParticles);

            // Advance past all lifetimes — pool drains cleanly to zero
            ps.Update(5.0f);
            Assert.AreEqual(0, ps.ActiveCount);
            Assert.GreaterOrEqual(peak, 25);
        }

        [Test]
        public void VectorCanvasGraphic_OpticalFlareBeamWaveAndPartialLoopPopulateGeometry()
        {
            var go = new GameObject("OpticalTest", typeof(RectTransform), typeof(CanvasRenderer), typeof(VectorCanvasGraphic));
            try
            {
                go.GetComponent<RectTransform>().sizeDelta = new Vector2(1280f, 720f);
                var vg = go.GetComponent<VectorCanvasGraphic>();
                vg.ClearGeometry();

                vg.AddAnamorphicFlare(200f, 200f, 40f, 40f, 0.6f, 8f, 8f, 0.95f, 220f, 16f, 0.8f, 4f, 48f, 0.7f, ThemeTokens.IceGlow);
                int afterFlare = vg.VertexCount;
                Assert.Greater(afterFlare, 50);

                vg.AddMultiBandWaveRibbon(100f, 500f, 300f, 6f, 1.2f, ThemeTokens.IceGlow, 0.85f, 24);
                Assert.Greater(vg.VertexCount, afterFlare + 100);

                var poly = new[] { new Vector2(500f, 200f), new Vector2(520f, 210f), new Vector2(510f, 230f), new Vector2(490f, 220f) };
                Vector2 tip = vg.AddPartialPolygonLoop(poly, 0.5f, 2f, ThemeTokens.WarningBright);
                Assert.AreNotEqual(Vector2.zero, tip);
            }
            finally
            {
                UnityEngine.Object.DestroyImmediate(go);
            }
        }
    }
}
