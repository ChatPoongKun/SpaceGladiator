using System;
using System.Collections.Generic;
using NUnit.Framework;
using SpaceGladiator.Core;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.Audio;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class Phase4PresentationAndAudioTests
    {
        [Test]
        public void ProceduralMeshCache_BuildsValidMeshesForChassisAndEnemies()
        {
            using var cache = new ProceduralMeshCache();

            string[] chassisIds = { "striker", "vanguard", "interceptor", "bastion" };
            foreach (string id in chassisIds)
            {
                Mesh m = cache.GetChassisMesh(id);
                Assert.IsNotNull(m, $"Chassis mesh {id} should not be null");
                Assert.GreaterOrEqual(m.vertexCount, 3, $"Chassis mesh {id} should have >= 3 verts");
                Assert.GreaterOrEqual(m.triangles.Length, 3, $"Chassis mesh {id} should have >= 1 tri");
            }

            for (int kind = 1; kind <= 4; kind++)
            {
                Mesh em = cache.GetEnemyMesh(kind);
                Assert.IsNotNull(em);
                Assert.GreaterOrEqual(em.vertexCount, 3);
                Assert.GreaterOrEqual(em.triangles.Length, 3);
            }

            Assert.Greater(cache.QuadMesh.vertexCount, 0);
            Assert.Greater(cache.ShieldRingMesh.vertexCount, 0);
            Assert.Greater(cache.DreadnoughtHullMesh.vertexCount, 0);
            Assert.Greater(cache.RocketMesh.vertexCount, 0);
        }

        [Test]
        public void DynamicGeometryBatcher_PopulatesAlphaAndAdditivePassesAndResets()
        {
            using var batcher = new DynamicGeometryBatcher();
            batcher.BeginFrame();

            batcher.AddLine(Vector2.zero, new Vector2(100f, 0f), 4f, Color.cyan, additive: false);
            batcher.AddRing(Vector2.zero, 40f, 3f, 16, Color.white, additive: true);
            batcher.AddJaggedArc(Vector2.zero, new Vector2(80f, 60f), 5, 10f, 123u, 2f, Color.cyan, additive: true);

            Assert.AreEqual(4, batcher.AlphaPass.VertexCount);
            Assert.AreEqual(2, batcher.AlphaPass.TriangleCount);
            Assert.Greater(batcher.AdditivePass.VertexCount, 32);
            Assert.Greater(batcher.AdditivePass.TriangleCount, 20);

            batcher.BeginFrame();
            Assert.AreEqual(0, batcher.AlphaPass.VertexCount);
            Assert.AreEqual(0, batcher.AdditivePass.VertexCount);
        }

        [Test]
        public void StarfieldBackgroundRenderer_Updates226StarsAndBatchesGeometry()
        {
            using var starfield = new StarfieldBackgroundRenderer(42u);
            using var batcher = new DynamicGeometryBatcher();
            Assert.AreEqual(226, starfield.TotalStarCount);

            starfield.SetMode(3, isTitle: false, resetOffset: true);
            starfield.Update(1f / 60f, 450f, -200f, 1600f, 1000f, boostActive: true);

            batcher.BeginFrame();
            starfield.Render(batcher, new Vector2(800f, 500f), 1600f, 1000f, 450f, -200f, warpSpeedFactor: 0.8f, boostActive: true);
            Assert.Greater(batcher.AdditiveBehindPass.TriangleCount + batcher.AdditivePass.TriangleCount, 0);
            Assert.Greater(batcher.AlphaPass.TriangleCount, 0);
        }

        [Test]
        public void CombatFeedback_TriggersHitstopShakeAndLowVitalAlerts()
        {
            var feedback = new CombatFeedbackController();
            var ship = new ShipState();

            feedback.ProcessEvents(new[]
            {
                new SimEvent(SimEventType.HitHull, Vec2.Zero, 10f)
            });

            Assert.IsTrue(feedback.IsHitstopped);
            Assert.AreEqual(CombatFeedbackController.HullHitstopDuration, feedback.HitstopRemaining, 1e-4f);

            feedback.Update(0.02f, ship);
            Assert.Greater(feedback.HullFlashAlpha, 0f);
            Assert.Greater(feedback.ShakeOffset.Length, 0f);

            feedback.Update(0.10f, ship);
            Assert.IsFalse(feedback.IsHitstopped);

            // Low shield triggers alert once on crossing 30%
            ship.Shield = ship.MaxShield * 0.25f;
            ship.Armor = ship.MaxArmor * 0.20f;
            feedback.Update(0.016f, ship);
            Assert.IsTrue(feedback.LowShieldWarning);
            Assert.IsTrue(feedback.ShouldPlayLowShieldAlert);
            // Low armor is suppressed while shield > 10%
            Assert.IsFalse(feedback.LowArmorWarning);

            // Shield still above 0 (5%): LÖVE2D requires shield == 0 to activate low armor alert
            ship.Shield = ship.MaxShield * 0.05f;
            feedback.Update(0.016f, ship);
            Assert.IsFalse(feedback.LowArmorWarning);

            // Deplete shield to 0: low armor alert fires
            ship.Shield = 0f;
            feedback.Update(0.016f, ship);
            Assert.IsTrue(feedback.LowArmorWarning);
            Assert.IsTrue(feedback.ShouldPlayLowArmorAlert);

            // Second frame within 3.2s cooldown does not refire sound
            feedback.Update(0.016f, ship);
            Assert.IsFalse(feedback.ShouldPlayLowArmorAlert);

            // Hysteresis: partial regen below 10% keeps warning active; >= 10% clears it
            ship.Shield = ship.MaxShield * 0.05f;
            feedback.Update(0.016f, ship);
            Assert.IsTrue(feedback.LowArmorWarning);
            ship.Shield = ship.MaxShield * 0.15f;
            feedback.Update(0.016f, ship);
            Assert.IsFalse(feedback.LowArmorWarning);
        }

        [Test]
        public void AudioSettingsState_QuantizesPerceptualGainAndRoundTripsSerialization()
        {
            var settings = new AudioSettingsState();
            settings.SetVolume(AudioChannel.Master, 0.504f);
            settings.SetVolume(AudioChannel.Bgm, 0.80f);
            settings.SetVolume(AudioChannel.Sfx, 0.25f);

            Assert.AreEqual(0.50f, settings.Master, 1e-5f);
            Assert.AreEqual(MathF.Pow(0.40f, 1.5f), settings.EffectiveBgmScale, 1e-4f);
            Assert.AreEqual(MathF.Pow(0.125f, 1.5f), settings.EffectiveSfxScale, 1e-4f);

            string serialized = settings.Serialize();
            var reloaded = new AudioSettingsState();
            Assert.IsTrue(reloaded.TryParseAndApply(serialized));
            Assert.AreEqual(settings.Master, reloaded.Master, 1e-5f);
            Assert.AreEqual(settings.Bgm, reloaded.Bgm, 1e-5f);
            Assert.AreEqual(settings.Sfx, reloaded.Sfx, 1e-5f);
        }

        [Test]
        public void ProceduralSfxLibrary_RegistersAll32CuesSynthesizesPcmAndRoutesEvents()
        {
            var settings = new AudioSettingsState();
            using var sfx = new ProceduralSfxLibrary(settings);

            Assert.AreEqual(32, sfx.Cues.Count);

            AudioClip synth = sfx.SynthesizeCueClip("laser");
            Assert.IsNotNull(synth);
            Assert.Greater(synth.samples, 100);
            float[] samples = new float[synth.samples];
            Assert.IsTrue(synth.GetData(samples, 0));
            float peak = 0f;
            for (int i = 0; i < samples.Length; i++) peak = MathF.Max(peak, MathF.Abs(samples[i]));
            Assert.Greater(peak, 0.01f);

            var playedCues = new List<string>();
            sfx.CuePlayed += (cue, _) => playedCues.Add(cue);

            var router = new AudioEventRouter(sfx);
            sfx.AdvanceClock(1.0f);
            router.RouteEvents(new[]
            {
                new SimEvent(SimEventType.ProjectileFired, Vec2.Zero, 2f),
                new SimEvent(SimEventType.EnemyKilled, Vec2.Zero, 1f),
                new SimEvent(SimEventType.FeverStart, Vec2.Zero, 1f),
            });

            CollectionAssert.AreEqual(new[] { "missile", "enemy_destroy", "fever_start" }, playedCues);
        }
    }
}
