using System;
using System.Collections.Generic;
using System.IO;
using NUnit.Framework;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Replay;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class M2LoopAndFullReplayTests
    {
        private GameDatabase _db;

        [OneTimeSetUp]
        public void SetUp()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            _db = GameDatabase.LoadFromDirectory(dataDir);
        }

        [Test]
        public void InRunRigSocketing_UpdatesStatsAndCompareRigCandidateDoesNotMutate()
        {
            LoadoutInventory inv = LoadoutInventory.CreateStarter(_db, "striker");
            RigDef chosenRig = null;
            string matchingSlotId = null;

            for (int i = 0; i < inv.Slots.Count && chosenRig == null; i++)
            {
                HardpointSlotState slot = inv.Slots[i];
                if (slot.Module?.Def == null || slot.Module.MaxSockets <= 0) continue;
                for (int r = 0; r < _db.Rigs.Items.Count; r++)
                {
                    RigDef cand = _db.Rigs.Items[r];
                    if (RigDatabase.IsCompatible(cand, slot.Module.Def))
                    {
                        chosenRig = cand;
                        matchingSlotId = slot.Id;
                        break;
                    }
                }
            }

            Assert.IsNotNull(chosenRig, "Starter inventory should have a socketable slot.");
            string beforeJson = inv.SerializeLoadout();
            LoadoutDeltaReport delta = LoadoutComparisonService.CompareRigCandidate(_db, inv, matchingSlotId, 0, chosenRig);
            Assert.IsNotNull(delta.Candidate);
            Assert.AreEqual(beforeJson, inv.SerializeLoadout());

            var world = new SimulationWorld(seed: 777UL);
            world.Initialize(_db, inv, startStage1: true);
            world.SyncInventoryBuild(resetVitals: true);

            Assert.IsTrue(world.TrySocketRigInRun(matchingSlotId, 0, chosenRig.Id));
            Assert.IsNotNull(world.Inventory.GetSlot(matchingSlotId).Module.Sockets[0]);
            Assert.IsTrue(world.TryUnsocketRigInRun(matchingSlotId, 0));
            Assert.IsNull(world.Inventory.GetSlot(matchingSlotId).Module.Sockets[0]);
        }

        [Test]
        public void StageSummaryPause_HoldsUntilConfirmedThenOpensWarpGates()
        {
            var world = new SimulationWorld(seed: 4242UL)
            {
                PauseAtStageSummaryOnClear = true
            };
            world.Initialize(_db, LoadoutInventory.CreateStarter(_db, "striker"), startStage1: true);
            world.SyncInventoryBuild(resetVitals: true);

            // Exhaust all waves and enemies so Stage.Update naturally clears & enters StageSummary pause
            world.Enemies.CurrentWave = world.Enemies.TotalWaves;
            world.Enemies.ClearNonBossEnemiesOnBossDeath();
            world.Enemies.ResetWaveSchedule();
            var noInput = new InputCommand();
            for (int i = 0; i < 200 && !world.AwaitingStageSummaryConfirm; i++)
            {
                world.Step(SimulationWorld.FixedDt, in noInput);
            }

            Assert.IsTrue(world.AwaitingStageSummaryConfirm, "World should pause at StageSummary before opening warp gates.");
            Assert.IsFalse(world.Transition.GatesActive);

            world.ConfirmStageSummaryToWarp();
            Assert.IsFalse(world.AwaitingStageSummaryConfirm);
            Assert.IsTrue(world.Transition.GatesActive);
        }

        [Test]
        public void ReplayRecorderAndInterpolator_PreserveBossCollidersAndHudState()
        {
            var world = new SimulationWorld(seed: 888UL);
            world.Initialize(_db, LoadoutInventory.CreateStarter(_db, "striker"), startStage1: false);
            world.StartStage(3, directBossId: "dreadnought");

            var recorder = new ReplayRecorder();
            recorder.BeginRecording();

            var input = new InputCommand { FirePrimary = true, AimWorldPosition = new Vec2(world.ArenaWidth * 0.5f, world.ArenaHeight * 0.7f) };
            for (int i = 0; i < 40; i++)
            {
                world.Step(SimulationWorld.FixedDt, in input);
                recorder.SampleStep(SimulationWorld.FixedDt, world);
            }

            Assert.Greater(recorder.CurrentRecording.Frames.Count, 10);
            Assert.IsNotNull(recorder.CurrentRecording.Frames[0].Boss);

            var interp = new SnapshotInterpolator();
            interp.Load(recorder.CurrentRecording, autoPlay: true);
            interp.Seek(recorder.CurrentRecording.EndTime * 0.5f);

            Assert.IsTrue(interp.Bosses.HasActiveBoss);
            Assert.AreEqual("dreadnought", interp.Bosses.Active.Id);
            Assert.GreaterOrEqual(interp.Bosses.Active.GetColliders().Count, 4);
            Assert.AreEqual(4, interp.Bosses.Active.GetHudState().Parts.Count);
        }

        [Test]
        public void SelectHighlightWindow_ComputesExact6SecClipAnd05xSlowMoRoundtrip()
        {
            var points = new List<ReplayPointEvent>
            {
                new ReplayPointEvent { Time = 2.0f, Points = 10, BasePoints = 10 },
                new ReplayPointEvent { Time = 8.4f, Points = 40, BasePoints = 40 },
                new ReplayPointEvent { Time = 8.6f, Points = 80, BasePoints = 40, Fever = true },
                new ReplayPointEvent { Time = 14.0f, Points = 10, BasePoints = 10 },
            };

            ReplayHighlightClip clip = ReplayRecorder.SelectHighlightWindow(points, 0f, 18f);
            Assert.IsNotNull(clip);
            Assert.AreEqual(6.0f, clip.ClipDuration, 1e-4f);
            Assert.GreaterOrEqual(clip.PeakRate, ReplayRecording.MinPeakRate);
            Assert.LessOrEqual(clip.ClipStart, clip.PeakTime);
            Assert.GreaterOrEqual(clip.ClipEnd, clip.PeakTime);
            Assert.Greater(clip.PlaybackDuration, clip.ClipDuration + 0.5f);

            // Check mid-hold speed == 0.5x
            float midPb = clip.SlowPlaybackStart + clip.RampPlayback + clip.HoldPlayback * 0.5f;
            ReplayRecorder.MapPlaybackTime(clip, midPb, out float midSrc, out float midSpeed);
            Assert.AreEqual(0.5f, midSpeed, 1e-4f);
            Assert.AreEqual(0.675f, ReplayRecorder.SlowMoPitchScale(midSpeed), 1e-4f);

            // Roundtrip MapPlaybackTime -> MapSourceTime across entire playback duration
            for (int i = 0; i <= 20; i++)
            {
                float pb = clip.PlaybackDuration * (i / 20f);
                ReplayRecorder.MapPlaybackTime(clip, pb, out float src, out _);
                ReplayRecorder.MapSourceTime(clip, src, out float pbBack, out _);
                Assert.AreEqual(pb, pbBack, 2e-3f, $"Inverse mismatch at step {i} (pb={pb}, src={src})");
            }
        }
    }
}
