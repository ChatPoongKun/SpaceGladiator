using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;

namespace SpaceGladiator.Replay
{
    /// <summary>
    /// 30Hz full-scene snapshot recorder capturing ship, enemies, bosses (parts/segments/sectors/beams/portals),
    /// projectiles, weapon VFX, death bursts, score popups, point events, and SFX cues.
    /// Includes the analytical 0.5x ramp-hold-ramp slow-motion highlight selector from src/replay/replay.lua.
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

        public void RecordPointEvent(ScoreCategory category, int awardedPoints, int basePoints, Vec2 position, bool fever)
        {
            if (!IsRecording) return;
            _recording.PointEvents.Add(new ReplayPointEvent
            {
                Time = _clock,
                Category = category,
                Points = awardedPoints,
                BasePoints = basePoints,
                Position = position,
                Fever = fever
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
                    if (ev.Type == SimEventType.EnemyKilled || ev.Type == SimEventType.GrazeEvasion || ev.Type == SimEventType.Evasion || ev.Type == SimEventType.BossDefeated)
                    {
                        int basePts = ev.Type == SimEventType.BossDefeated ? 150 : (ev.Type == SimEventType.EnemyKilled ? 20 : 15);
                        int val = Math.Max(basePts, (int)MathF.Round(MathF.Abs(ev.Value)));
                        RecordPointEvent(ev.Type == SimEventType.GrazeEvasion ? ScoreCategory.MissileDodge : ScoreCategory.Destroy, val, basePts, ev.Position, false);
                    }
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

                var bursts = world.Enemies.DeathBursts;
                int bCap = Math.Min(bursts.Count, 64);
                for (int i = 0; i < bCap; i++)
                {
                    var db = bursts[i];
                    snap.DeathBursts.Add(new ReplayDeathBurstSnap
                    {
                        Position = db.Position,
                        MaxRadius = db.MaxRadius,
                        Age = db.Age,
                        Duration = db.Duration,
                        R = db.R,
                        G = db.G,
                        B = db.B
                    });
                }
            }

            if (world.Bosses != null)
            {
                if (world.Bosses.HasActiveBoss)
                {
                    IBossEntity b = world.Bosses.Active;
                    BossHudState hud = b.GetHudState();
                    var bossSnap = new ReplayBossSnap
                    {
                        Id = b.Id,
                        Name = hud.Name,
                        Subtitle = hud.Subtitle,
                        StateLabel = hud.StateLabel,
                        Position = b.Position,
                        Hp = hud.Hp,
                        MaxHp = hud.MaxHp,
                        AccentR = b.AccentR,
                        AccentG = b.AccentG,
                        AccentB = b.AccentB,
                        Mode = hud.Mode,
                        Shielded = hud.Shielded
                    };
                    var cols = b.GetColliders();
                    for (int i = 0; i < cols.Count; i++)
                    {
                        var c = cols[i];
                        bossSnap.Colliders.Add(new ReplayBossColliderSnap
                        {
                            Id = c.Id,
                            Position = c.Position,
                            Radius = c.Radius,
                            IsCore = c.IsCore,
                            Tangible = c.Tangible,
                            Hittable = c.Hittable,
                            HitFlash = world.Bosses.GetHitFlash(c.Id),
                            Label = c.Label
                        });
                    }
                    for (int i = 0; i < hud.Parts.Count; i++)
                    {
                        var p = hud.Parts[i];
                        bossSnap.Parts.Add(new BossPartInfo
                        {
                            Id = p.Id,
                            Label = p.Label,
                            Hp = p.Hp,
                            MaxHp = p.MaxHp,
                            Destroyed = p.Destroyed
                        });
                    }
                    snap.Boss = bossSnap;
                }

                for (int i = 0; i < world.Bosses.Beams.Count; i++)
                {
                    var bb = world.Bosses.Beams[i];
                    snap.BossBeams.Add(new ReplayBossBeamSnap
                    {
                        Start = bb.Start,
                        End = bb.End,
                        Width = bb.Width,
                        State = bb.State,
                        Progress = bb.Progress,
                        R = bb.R,
                        G = bb.G,
                        B = bb.B
                    });
                }
                for (int i = 0; i < world.Bosses.Portals.Count; i++)
                {
                    var bp = world.Bosses.Portals[i];
                    snap.BossPortals.Add(new ReplayBossPortalSnap
                    {
                        Position = bp.Position,
                        Radius = bp.Radius,
                        Open = bp.Open,
                        Spin = bp.Spin,
                        R = bp.R,
                        G = bp.G,
                        B = bp.B,
                        CoreR = bp.CoreR,
                        CoreG = bp.CoreG,
                        CoreB = bp.CoreB
                    });
                }
            }

            if (world.Turret != null)
            {
                for (int i = 0; i < world.Turret.BeamSegments.Count && i < 64; i++)
                {
                    var bs = world.Turret.BeamSegments[i];
                    snap.WeaponBeams.Add(new ReplayBeamSnap
                    {
                        Origin = bs.Origin,
                        EndPoint = bs.EndPoint,
                        Age = bs.Age,
                        Lifetime = bs.Lifetime,
                        Style = bs.Style
                    });
                }
                for (int i = 0; i < world.Turret.ChainArcs.Count && i < 64; i++)
                {
                    var ca = world.Turret.ChainArcs[i];
                    snap.ChainArcs.Add(new ReplayArcSnap
                    {
                        Start = ca.Start,
                        End = ca.End,
                        Age = ca.Age,
                        Lifetime = ca.Lifetime
                    });
                }
                for (int i = 0; i < world.Turret.Explosions.Count && i < 128; i++)
                {
                    var ex = world.Turret.Explosions[i];
                    snap.Explosions.Add(new ReplayExplosionSnap
                    {
                        Position = ex.Position,
                        Radius = ex.Radius,
                        Age = ex.Age,
                        Lifetime = ex.Lifetime,
                        Style = ex.Style
                    });
                }
                for (int i = 0; i < world.Turret.SlowFields.Count && i < 16; i++)
                {
                    var sf = world.Turret.SlowFields[i];
                    snap.SlowFields.Add(new ReplaySlowFieldSnap
                    {
                        Position = sf.Position,
                        Radius = sf.Radius,
                        Duration = sf.Duration,
                        Age = sf.Age
                    });
                }
            }

            if (world.Gladiator != null)
            {
                for (int i = 0; i < world.Gladiator.Popups.Count && i < 32; i++)
                {
                    var pp = world.Gladiator.Popups[i];
                    snap.Popups.Add(new ReplayPopupSnap
                    {
                        Category = pp.Category,
                        Points = pp.Points,
                        Position = pp.Position,
                        Age = pp.Age,
                        Duration = pp.Duration,
                        Fever = pp.Fever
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

        public static float SlowMoPitchScale(float speed)
        {
            return MathUtil.Clamp(0.35f + 0.65f * speed, 0.62f, 1.0f);
        }

        /// <summary>
        /// Exact port of Lua Replay.selectHighlightWindow: finds 1.0s peak >= MIN_PEAK_RATE (30),
        /// selects highest-scoring 6.0s window around peak, and places a 0.5x slow-mo block
        /// (1.25s source -> 2.25s playback with 0.25s linear speed ramps).
        /// </summary>
        public static ReplayHighlightClip SelectHighlightWindow(IReadOnlyList<ReplayPointEvent> pointEvents, float minTime, float maxTime)
        {
            if (pointEvents == null || pointEvents.Count == 0 || maxTime <= minTime) return null;

            float GetBasePoints(in ReplayPointEvent ev) =>
                ev.BasePoints > 0 ? ev.BasePoints : (ev.Fever ? ev.Points / (float)GladiatorScoreSystem.FeverMultiplier : ev.Points);

            float SumBasePoints(float lo, float hi)
            {
                float total = 0f;
                for (int i = 0; i < pointEvents.Count; i++)
                {
                    if (pointEvents[i].Time >= lo - 1e-6f && pointEvents[i].Time <= hi + 1e-6f)
                        total += GetBasePoints(pointEvents[i]);
                }
                return total;
            }

            int SumAwardedPoints(float lo, float hi)
            {
                int total = 0;
                for (int i = 0; i < pointEvents.Count; i++)
                {
                    if (pointEvents[i].Time >= lo - 1e-6f && pointEvents[i].Time <= hi + 1e-6f)
                        total += pointEvents[i].Points;
                }
                return total;
            }

            const float step = 0.05f;
            float bestRate = 0f;
            float bestPeakTime = -1f;
            for (float t = minTime; t <= maxTime + 1e-6f; t += step)
            {
                float rate = SumBasePoints(t - 0.5f, t + 0.5f);
                if (rate > bestRate)
                {
                    bestRate = rate;
                    bestPeakTime = t;
                }
            }
            for (int i = 0; i < pointEvents.Count; i++)
            {
                float et = pointEvents[i].Time;
                if (et >= minTime && et <= maxTime)
                {
                    float rate = SumBasePoints(et - 0.5f, et + 0.5f);
                    if (rate > bestRate)
                    {
                        bestRate = rate;
                        bestPeakTime = et;
                    }
                }
            }

            if (bestPeakTime < 0f || bestRate < ReplayRecording.MinPeakRate) return null;

            float totalSpan = maxTime - minTime;
            float clipDuration = MathF.Min(ReplayRecording.HighlightClipDuration, totalSpan);
            float clipStart;
            float clipEnd;

            if (totalSpan <= ReplayRecording.HighlightClipDuration + 1e-6f)
            {
                clipStart = minTime;
                clipEnd = maxTime;
            }
            else
            {
                float minStart = MathF.Max(minTime, bestPeakTime + ReplayRecording.PeakMargin - clipDuration);
                float maxStart = MathF.Min(maxTime - clipDuration, bestPeakTime - ReplayRecording.PeakMargin);
                if (minStart > maxStart)
                {
                    clipStart = MathUtil.Clamp(bestPeakTime - clipDuration * 0.5f, minTime, maxTime - clipDuration);
                }
                else
                {
                    float bestWinScore = -1f;
                    float bestDist = float.PositiveInfinity;
                    clipStart = minStart;
                    for (float cand = minStart; cand <= maxStart + 1e-6f; cand += step)
                    {
                        float score = SumBasePoints(cand, cand + clipDuration);
                        float centerDist = MathF.Abs((cand + clipDuration * 0.5f) - bestPeakTime);
                        if (score > bestWinScore || (MathF.Abs(score - bestWinScore) < 1e-5f && centerDist < bestDist))
                        {
                            bestWinScore = score;
                            bestDist = centerDist;
                            clipStart = cand;
                        }
                    }
                }
                clipEnd = clipStart + clipDuration;
            }

            float slowSourceDur = MathF.Min(ReplayRecording.SlowMoSourceDuration, clipDuration * 0.5f);
            float slowStart = MathF.Max(clipStart + 0.2f, MathF.Min(clipEnd - slowSourceDur - 0.2f, bestPeakTime - slowSourceDur * 0.5f));
            if (slowStart < clipStart) slowStart = clipStart;
            float slowEnd = MathF.Min(clipEnd, slowStart + slowSourceDur);
            slowSourceDur = slowEnd - slowStart;

            float rampPb = MathF.Min(ReplayRecording.SlowMoRampPlayback, slowSourceDur * 0.5f);
            float holdSource = MathF.Max(0f, slowSourceDur - 1.5f * rampPb);
            float holdPb = holdSource / ReplayRecording.SlowMoSpeed;
            float slowPlaybackDur = 2f * rampPb + holdPb;

            float preDuration = slowStart - clipStart;
            float postDuration = clipEnd - slowEnd;
            float playbackDuration = preDuration + slowPlaybackDur + postDuration;

            return new ReplayHighlightClip
            {
                ClipStart = clipStart,
                ClipEnd = clipEnd,
                ClipDuration = clipDuration,
                PeakTime = bestPeakTime,
                PeakRate = bestRate,
                ClipBasePoints = SumBasePoints(clipStart, clipEnd),
                ClipPoints = SumAwardedPoints(clipStart, clipEnd),
                SlowStart = slowStart,
                SlowEnd = slowEnd,
                SlowSourceDuration = slowSourceDur,
                RampPlayback = rampPb,
                HoldPlayback = holdPb,
                SlowPlaybackStart = preDuration,
                SlowPlaybackEnd = preDuration + slowPlaybackDur,
                PlaybackDuration = playbackDuration
            };
        }

        public static void MapPlaybackTime(ReplayHighlightClip clip, float playbackTime, out float sourceTime, out float speed)
        {
            if (clip == null)
            {
                sourceTime = playbackTime;
                speed = 1f;
                return;
            }

            float pb = MathUtil.Clamp(playbackTime, 0f, clip.PlaybackDuration);
            float pre = clip.SlowPlaybackStart;
            float r = clip.RampPlayback;
            float h = clip.HoldPlayback;

            if (pb <= pre)
            {
                sourceTime = clip.ClipStart + pb;
                speed = 1f;
                return;
            }

            float u = pb - pre;
            if (u <= r && r > 0f)
            {
                speed = 1.0f - 0.5f * (u / r);
                float srcDelta = u - 0.25f * (u * u) / r;
                sourceTime = clip.SlowStart + srcDelta;
                return;
            }

            float uHold = u - r;
            float srcAfterRampDown = 0.75f * r;
            if (uHold <= h)
            {
                sourceTime = clip.SlowStart + srcAfterRampDown + uHold * 0.5f;
                speed = 0.5f;
                return;
            }

            float uUp = uHold - h;
            float srcAfterHold = srcAfterRampDown + 0.5f * h;
            if (uUp <= r && r > 0f)
            {
                speed = 0.5f + 0.5f * (uUp / r);
                float srcDelta = 0.5f * uUp + 0.25f * (uUp * uUp) / r;
                sourceTime = clip.SlowStart + srcAfterHold + srcDelta;
                return;
            }

            float uPost = uUp - r;
            sourceTime = MathF.Min(clip.ClipEnd, clip.SlowEnd + uPost);
            speed = 1f;
        }

        public static void MapSourceTime(ReplayHighlightClip clip, float sourceTime, out float playbackTime, out float speed)
        {
            if (clip == null)
            {
                playbackTime = sourceTime;
                speed = 1f;
                return;
            }

            float s = MathUtil.Clamp(sourceTime, clip.ClipStart, clip.ClipEnd);
            float pre = clip.SlowPlaybackStart;
            float r = clip.RampPlayback;
            float h = clip.HoldPlayback;

            if (s <= clip.SlowStart)
            {
                playbackTime = s - clip.ClipStart;
                speed = 1f;
                return;
            }

            float ds = s - clip.SlowStart;
            float srcRampDown = 0.75f * r;
            if (ds <= srcRampDown && r > 0f)
            {
                float disc = MathF.Max(0f, 1f - ds / r);
                float u = 2f * r * (1f - MathF.Sqrt(disc));
                playbackTime = pre + u;
                speed = 1.0f - 0.5f * (u / r);
                return;
            }

            float dsHold = ds - srcRampDown;
            float srcHold = 0.5f * h;
            if (dsHold <= srcHold)
            {
                playbackTime = pre + r + dsHold * 2.0f;
                speed = 0.5f;
                return;
            }

            float dsUp = dsHold - srcHold;
            float srcRampUp = 0.75f * r;
            if (dsUp <= srcRampUp && r > 0f)
            {
                float u = r * (-1f + MathF.Sqrt(1f + 4f * dsUp / r));
                playbackTime = pre + r + h + u;
                speed = 0.5f + 0.5f * (u / r);
                return;
            }

            playbackTime = MathF.Min(clip.PlaybackDuration, clip.SlowPlaybackEnd + (s - clip.SlowEnd));
            speed = 1f;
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
