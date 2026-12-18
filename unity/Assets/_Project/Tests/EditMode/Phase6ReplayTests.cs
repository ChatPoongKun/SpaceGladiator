using System.Collections.Generic;
using NUnit.Framework;
using SpaceGladiator.Core;
using SpaceGladiator.Replay;
using SpaceGladiator.Sim;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class Phase6ReplayTests
    {
        [Test]
        public void ReplayRecorder_CapturesAt30HzAndExtractsExcitementHighlights()
        {
            var world = new SimulationWorld(seed: 999UL);
            var recorder = new ReplayRecorder();
            recorder.BeginRecording();

            var input = new InputCommand { MoveRight = true, AimWorldPosition = new Vec2(900f, 360f) };
            // Advance 2.0s of simulated 60Hz ticks while sampling recorder at realDt
            for (int i = 0; i < 120; i++)
            {
                world.Step(SimulationWorld.FixedDt, in input);
                recorder.SampleStep(SimulationWorld.FixedDt, world);
                if (i == 90)
                {
                    recorder.RecordExcitementEvents(new[]
                    {
                        new SimEvent(SimEventType.BossDefeated, world.Ship.Position, 1f),
                        new SimEvent(SimEventType.FeverStart, world.Ship.Position, 1f),
                    });
                    recorder.RecordSfxCue("enemy_destroy", 1.05f);
                }
            }

            // 1 initial snapshot + ~59 30Hz ticks across 2.0s (~60 frames, ~half of 120 60Hz ticks)
            Assert.GreaterOrEqual(recorder.CurrentRecording.Frames.Count, 55);
            Assert.LessOrEqual(recorder.CurrentRecording.Frames.Count, 65);

            List<ReplayHighlightWindow> highlights = recorder.ExtractHighlights(2);
            Assert.GreaterOrEqual(highlights.Count, 1);
            Assert.Greater(highlights[0].TotalExcitement, 150f);
            Assert.LessOrEqual(highlights[0].ClipStart, 1.55f);
            Assert.GreaterOrEqual(highlights[0].ClipEnd, 1.45f);
        }

        [Test]
        public void SnapshotInterpolator_InterpolatesAcrossToroidalSeamAndEmitsSynchronizedSfx()
        {
            var rec = new ReplayRecording();
            // Frame 0 near right boundary (x = 1270), Frame 1 wrapped near left boundary (x = 10)
            // Shortest toroidal delta is +20 px, midpoint must be x = 0 (or 1280 wrapped -> 0), NOT x = 640!
            rec.Frames.Add(new ReplayFrameSnapshot
            {
                Time = 0.0f,
                ArenaScale = 1.0f,
                StageNumber = 2,
                StageLevel = 1,
                CameraCenter = new Vec2(640f, 360f),
                CameraZoomScale = 1.0f,
                Ship = new ReplayShipSnap
                {
                    Exists = true,
                    ChassisId = "striker",
                    Position = new Vec2(1270f, 360f),
                    Angle = 0f,
                    TurretAngle = 0f,
                    HitRadius = 18f,
                    MaxHull = 3,
                    Hull = 3
                }
            });
            rec.Frames.Add(new ReplayFrameSnapshot
            {
                Time = 1.0f,
                ArenaScale = 1.0f,
                StageNumber = 2,
                StageLevel = 1,
                CameraCenter = new Vec2(640f, 360f),
                CameraZoomScale = 1.0f,
                Ship = new ReplayShipSnap
                {
                    Exists = true,
                    ChassisId = "striker",
                    Position = new Vec2(10f, 360f),
                    Angle = MathUtil.Pi * 0.5f,
                    TurretAngle = MathUtil.Pi * 0.5f,
                    HitRadius = 18f,
                    MaxHull = 3,
                    Hull = 3
                }
            });
            rec.SfxCues.Add(new ReplaySfxCue { Time = 0.25f, CueName = "laser", PitchScale = 1.0f });
            rec.SfxCues.Add(new ReplaySfxCue { Time = 0.75f, CueName = "enemy_destroy", PitchScale = 0.9f });

            var interp = new SnapshotInterpolator();
            IRenderStateProvider provider = interp;
            interp.Load(rec, autoPlay: true);

            interp.Seek(0.5f);
            float midX = provider.Ship.Position.X;
            Assert.IsTrue(midX < 1f || midX > 1279f, $"Expected wrapped midpoint near seam 0/1280, got X={midX}");
            Assert.AreEqual(MathUtil.Pi * 0.25f, provider.Ship.Angle, 1e-4f);

            // Seek to start and step at 1.0x speed across 0.3s -> triggers first SFX cue only
            interp.Seek(0.0f);
            interp.StepPlayback(0.30f);
            var popped = new List<ReplaySfxCue>();
            interp.PopTriggeredSfxCues(popped);
            Assert.AreEqual(1, popped.Count);
            Assert.AreEqual("laser", popped[0].CueName);

            // Double speed over 0.25s advances 0.50s (0.30 -> 0.80) -> triggers second cue
            interp.PlaybackSpeed = 2.0f;
            interp.StepPlayback(0.25f);
            popped.Clear();
            interp.PopTriggeredSfxCues(popped);
            Assert.AreEqual(1, popped.Count);
            Assert.AreEqual("enemy_destroy", popped[0].CueName);
        }
    }
}
