using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;

namespace SpaceGladiator.Replay
{
    /// <summary>
    /// 30Hz snapshot recorder capturing SimulationWorld frames, timed SFX cues,
    /// and combat excitement impulses to automatically extract top highlight clips.
    /// Ports src/replay/replay.lua.
    /// </summary>
    public sealed class ReplayRecorder
    {
        private ReplayRecording _recording = new ReplayRecording();
        private float _accumulator;
        private float _clock;

        public ReplayRecording CurrentRecording => _recording;
        public bool IsRecording { get; private set; }

        public void BeginRecording()
        {
            _recording = new ReplayRecording();
            _accumulator = 0f;
            _clock = 0f;
            IsRecording = true;
        }

        public void StopRecording()
        {
            IsRecording = false;
        }

        public void RecordSfxCue(string cueName, float pitchScale = 1f)
        {
            if (!IsRecording || string.IsNullOrEmpty(cueName)) return;
            _recording.SfxCues.Add(new ReplaySfxCue
            {
                Time = _clock,
                CueName = cueName,
                PitchScale = pitchScale
            });
        }

        public void RecordExcitementEvents(ReadOnlySpan<SimEvent> events)
        {
            if (!IsRecording) return;
            for (int i = 0; i < events.Length; i++)
            {
                SimEvent ev = events[i];
                float weight = ev.Type switch
                {
                    SimEventType.BossDefeated => 150f,
                    SimEventType.BossPartDestroyed => 60f,
                    SimEventType.FeverStart => 45f,
                    SimEventType.EnemyKilled => 25f,
                    SimEventType.GrazeEvasion => 15f,
                    SimEventType.Evasion => 10f,
                    SimEventType.HitHull => 20f,
                    _ => 0f
                };
                if (weight > 0f)
                {
                    _recording.ExcitementEvents.Add((_clock, weight));
                }
            }
        }

        public void SampleStep(float dt, SimulationWorld world)
        {
            if (!IsRecording || world == null || dt <= 0f) return;
            _clock += dt;

            if (_recording.Frames.Count == 0)
            {
                CaptureSnapshot(world);
                _accumulator = 0f;
                return;
            }

            _accumulator += dt;
            if (_accumulator >= ReplayRecording.SampleDt)
            {
                _accumulator -= ReplayRecording.SampleDt;
                if (_accumulator > ReplayRecording.SampleDt) _accumulator = 0f;
                CaptureSnapshot(world);
            }
        }

        public void CaptureSnapshot(SimulationWorld world)
        {
            if (world == null) return;

            var snap = new ReplayFrameSnapshot
            {
                Time = _clock,
                ArenaScale = world.ArenaScale,
                StageNumber = world.Stage?.Number ?? 1,
                StageLevel = world.Stage?.Level ?? 1,
                TotalWaves = world.Stage?.TotalWaves ?? 6,
                CurrentWave = world.Enemies?.CurrentWave ?? 1,
                Kills = world.Enemies?.Kills ?? 0,
                CombatScore = world.Gladiator?.CombatScore ?? 0,
                TotalPoints = world.Gladiator?.Total ?? 0,
                FeverActive = world.Gladiator?.FeverActive ?? false,
                CameraCenter = world.CameraCenter,
                CameraZoomScale = world.CameraRig?.ZoomScale ?? 1f
            };

            if (world.Ship != null)
            {
                ShipState s = world.Ship;
                snap.Ship = new ReplayShipSnap
                {
                    Exists = true,
                    ChassisId = s.ChassisId,
                    Position = s.Position,
                    Velocity = s.Velocity,
                    Angle = s.Angle,
                    TurretAngle = world.Turret?.Angle ?? s.Angle,
                    HitRadius = s.HitRadius,
                    Shield = s.Shield,
                    MaxShield = s.MaxShield,
                    Armor = s.Armor,
                    MaxArmor = s.MaxArmor,
                    Hull = s.Hull,
                    MaxHull = s.MaxHull,
                    Battery = s.Battery,
                    MaxBattery = s.MaxBattery,
                    Boosting = s.Boosting,
                    BoostLevel = s.BoostLevel,
                    OverdriveActive = s.OverdriveActive,
                    PhaseShiftActive = s.PhaseShiftActive,
                    IsDestroyed = s.IsDestroyed
                };
            }

            if (world.Enemies != null)
            {
                var items = world.Enemies.Items;
                int cap = Math.Min(items.Count, 64);
                for (int i = 0; i < cap; i++)
                {
                    EnemyState e = items[i];
                    if (e.Dead) continue;
                    snap.Enemies.Add(new ReplayEnemySnap
                    {
                        Id = e.Id,
                        Kind = e.Kind,
                        Position = e.Position,
                        Angle = e.Angle,
                        Radius = e.Radius,
                        Phase = e.Phase,
                        HitFlash = e.HitFlash
                    });
                }
            }

            var proj = world.ActiveProjectiles;
            int pCap = Math.Min(proj.Length, 256);
            for (int i = 0; i < pCap; i++)
            {
                ref readonly ProjectileState pr = ref proj[i];
                snap.Projectiles.Add(new ReplayProjectileSnap
                {
                    Id = pr.Id,
                    Position = pr.Position,
                    Angle = pr.Angle,
                    FacingAngle = pr.FacingAngle,
                    Radius = pr.Radius,
                    FireMode = pr.FireMode,
                    Style = pr.Style,
                    Homing = pr.Homing,
                    LaunchPhase = pr.LaunchPhase,
                    MineSpinAngle = pr.MineSpinAngle,
                    Age = pr.Age,
                    MineArmDelay = pr.MineArmDelay
                });
            }

            if (world.EnemyFire != null)
            {
                var shots = world.EnemyFire.ActiveShots;
                int sCap = Math.Min(shots.Length, 512);
                for (int i = 0; i < sCap; i++)
                {
                    ref readonly EnemyShotState es = ref shots[i];
                    snap.EnemyShots.Add(new ReplayEnemyShotSnap
                    {
                        Id = es.Id,
                        Position = es.Position,
                        Velocity = es.Velocity,
                        ProfileId = es.Profile?.Id ?? "bullet",
                        Harmless = es.Harmless
                    });
                }
            }

            if (_recording.Frames.Count >= ReplayRecording.MaxFrames)
            {
                _recording.Frames.RemoveAt(0);
            }
            _recording.Frames.Add(snap);
        }

        public List<ReplayHighlightWindow> ExtractHighlights(int maxWindows = 3)
        {
            var results = new List<ReplayHighlightWindow>();
            if (_recording.Frames.Count == 0 || _recording.ExcitementEvents.Count == 0)
            {
                if (_recording.Duration > 0.1f)
                {
                    results.Add(new ReplayHighlightWindow
                    {
                        ClipStart = _recording.StartTime,
                        ClipEnd = MathF.Min(_recording.EndTime, _recording.StartTime + ReplayRecording.HighlightClipDuration),
                        PeakTime = _recording.StartTime + _recording.Duration * 0.5f,
                        PeakScoreRate = 0f,
                        TotalExcitement = 0f
                    });
                }
                return results;
            }

            float minT = _recording.StartTime;
            float maxT = _recording.EndTime;
            float clipDur = MathF.Min(ReplayRecording.HighlightClipDuration, MathF.Max(0.5f, maxT - minT));

            var usedPeaks = new List<(float start, float end)>();
            for (int w = 0; w < maxWindows; w++)
            {
                float bestPeak = -1f;
                float bestRate = 0f;

                for (int i = 0; i < _recording.ExcitementEvents.Count; i++)
                {
                    float t = _recording.ExcitementEvents[i].time;
                    if (OverlapsAny(usedPeaks, t)) continue;
                    float rate = SumExcitement(t - 0.5f, t + 0.5f);
                    if (rate > bestRate)
                    {
                        bestRate = rate;
                        bestPeak = t;
                    }
                }

                if (bestPeak < 0f || bestRate <= 0f) break;

                float start = MathUtil.Clamp(bestPeak - clipDur * 0.5f, minT, MathF.Max(minT, maxT - clipDur));
                float end = MathF.Min(maxT, start + clipDur);
                usedPeaks.Add((start, end));

                results.Add(new ReplayHighlightWindow
                {
                    ClipStart = start,
                    ClipEnd = end,
                    PeakTime = bestPeak,
                    PeakScoreRate = bestRate,
                    TotalExcitement = SumExcitement(start, end)
                });
            }

            results.Sort((a, b) => b.TotalExcitement.CompareTo(a.TotalExcitement));
            return results;
        }

        private float SumExcitement(float lo, float hi)
        {
            float sum = 0f;
            for (int i = 0; i < _recording.ExcitementEvents.Count; i++)
            {
                var ev = _recording.ExcitementEvents[i];
                if (ev.time >= lo - 1e-5f && ev.time <= hi + 1e-5f)
                {
                    sum += ev.weight;
                }
            }
            return sum;
        }

        private static bool OverlapsAny(List<(float start, float end)> intervals, float t)
        {
            for (int i = 0; i < intervals.Count; i++)
            {
                if (t >= intervals[i].start && t <= intervals[i].end) return true;
            }
            return false;
        }
    }
}
