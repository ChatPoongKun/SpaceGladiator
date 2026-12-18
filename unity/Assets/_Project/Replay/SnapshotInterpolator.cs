using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;

namespace SpaceGladiator.Replay
{
    /// <summary>
    /// Implements IRenderStateProvider by smoothly interpolating between adjacent 30Hz snapshots
    /// using toroidal wrap-aware deltas (preventing cross-arena teleports at boundary seams),
    /// variable playback speed, and synchronized SFX cue triggering.
    /// </summary>
    public sealed class SnapshotInterpolator : IRenderStateProvider
    {
        private ReplayRecording _recording;
        private float _playbackTime;
        private int _nextCueIdx;
        private float _playbackSpeed = 1.0f;
        private bool _playing;

        private readonly Dictionary<int, ReplayEnemySnap> _enemyLookup = new Dictionary<int, ReplayEnemySnap>(64);
        private readonly Dictionary<int, ReplayProjectileSnap> _projLookup = new Dictionary<int, ReplayProjectileSnap>(128);
        private readonly Dictionary<int, ReplayEnemyShotSnap> _shotLookup = new Dictionary<int, ReplayEnemyShotSnap>(256);
        private readonly EnemyShotState[] _shotBuffer = new EnemyShotState[EnemyFireSystem.MaxShots];
        private readonly List<ReplaySfxCue> _pendingCues = new List<ReplaySfxCue>(16);

        public ArenaBounds Arena { get; } = new ArenaBounds(1f);
        public ShipState Ship { get; } = new ShipState();
        public TurretState Turret { get; } = new TurretState(MathUtil.Pi * 0.5f);
        public CompanionSystem Companions { get; } = new CompanionSystem();
        public EnemySystem Enemies { get; }
        public EnemyFireSystem EnemyFire => Enemies.Fire;
        public BossSystem Bosses => Enemies.Bosses;
        public GladiatorScoreSystem Gladiator { get; } = new GladiatorScoreSystem();
        public StageManager Stage { get; } = new StageManager();
        public StageTransitionState Transition { get; } = new StageTransitionState();
        public ProjectilePool Projectiles { get; } = new ProjectilePool();
        public CameraRigState CameraRig { get; } = new CameraRigState();

        public ReadOnlySpan<ProjectileState> ActiveProjectiles => Projectiles.Active;
        public float ArenaWidth => Arena.Width;
        public float ArenaHeight => Arena.Height;
        public float ArenaScale => Arena.Scale;
        public float ElapsedTime => _playbackTime;
        public int TickCount => (int)MathF.Floor(_playbackTime * 60f);
        public Vec2 CameraCenter => CameraRig.Position;

        public ReplayRecording Recording => _recording;
        public float PlaybackTime => _playbackTime;
        public float PlaybackSpeed
        {
            get => _playbackSpeed;
            set => _playbackSpeed = MathUtil.Clamp(value, 0.25f, 4.0f);
        }
        public bool IsPlaying => _playing;

        public SnapshotInterpolator()
        {
            Enemies = new EnemySystem(Gladiator);
        }

        public void Load(ReplayRecording recording, bool autoPlay = true)
        {
            _recording = recording;
            _playbackTime = recording?.StartTime ?? 0f;
            _nextCueIdx = 0;
            _playing = autoPlay && recording != null && recording.Frames.Count > 0;
            EvaluateAt(_playbackTime);
        }

        public void SetPlaying(bool playing) => _playing = playing;

        public void Seek(float targetTime)
        {
            if (_recording == null || _recording.Frames.Count == 0) return;
            _playbackTime = MathUtil.Clamp(targetTime, _recording.StartTime, _recording.EndTime);
            _nextCueIdx = FindCueIndexAfter(_playbackTime);
            _pendingCues.Clear();
            EvaluateAt(_playbackTime);
        }

        public void StepPlayback(float dt)
        {
            if (!_playing || _recording == null || _recording.Frames.Count == 0) return;

            float prevTime = _playbackTime;
            _playbackTime += MathF.Max(0f, dt) * _playbackSpeed;

            while (_nextCueIdx < _recording.SfxCues.Count && _recording.SfxCues[_nextCueIdx].Time <= _playbackTime)
            {
                var cue = _recording.SfxCues[_nextCueIdx];
                if (cue.Time >= prevTime - 0.05f)
                {
                    _pendingCues.Add(cue);
                }
                _nextCueIdx++;
            }

            if (_playbackTime >= _recording.EndTime)
            {
                _playbackTime = _recording.StartTime;
                _nextCueIdx = 0;
            }

            EvaluateAt(_playbackTime);
        }

        public void PopTriggeredSfxCues(List<ReplaySfxCue> output)
        {
            if (output == null || _pendingCues.Count == 0) return;
            output.AddRange(_pendingCues);
            _pendingCues.Clear();
        }

        public void EvaluateAt(float time)
        {
            if (_recording == null || _recording.Frames.Count == 0) return;

            SampleFrame(_recording.Frames, time, out ReplayFrameSnapshot f0, out ReplayFrameSnapshot f1, out float alpha);
            Arena.SetScale(f0.ArenaScale > 0f ? f0.ArenaScale : 1f);

            CameraRig.Position = LerpWrapped(f0.CameraCenter, f1.CameraCenter, alpha, Arena);
            CameraRig.ZoomScale = MathUtil.Lerp(f0.CameraZoomScale, f1.CameraZoomScale, alpha);
            Stage.SetReplayState(f0.StageNumber, f0.StageLevel, f0.TotalWaves, cleared: false);
            Gladiator.SetReplayState(f0.CombatScore, f0.TotalPoints, f0.FeverActive);

            ApplyShip(f0.Ship, f1.Ship, alpha);
            ApplyEnemies(f0.Enemies, f1.Enemies, alpha, f0.CurrentWave, f0.Kills);
            ApplyProjectiles(f0.Projectiles, f1.Projectiles, alpha);
            ApplyEnemyShots(f0.EnemyShots, f1.EnemyShots, alpha);
        }

        private void ApplyShip(in ReplayShipSnap s0, in ReplayShipSnap s1, float alpha)
        {
            if (!s0.Exists) return;
            Ship.ChassisId = s0.ChassisId;
            Ship.Position = s1.Exists ? LerpWrapped(s0.Position, s1.Position, alpha, Arena) : s0.Position;
            Ship.Velocity = s1.Exists ? LerpVec(s0.Velocity, s1.Velocity, alpha) : s0.Velocity;
            Ship.Angle = s1.Exists ? LerpAngle(s0.Angle, s1.Angle, alpha) : s0.Angle;
            Turret.Reset(s1.Exists ? LerpAngle(s0.TurretAngle, s1.TurretAngle, alpha) : s0.TurretAngle);

            Ship.MaxShield = s0.MaxShield;
            Ship.Shield = s1.Exists ? MathUtil.Lerp(s0.Shield, s1.Shield, alpha) : s0.Shield;
            Ship.MaxArmor = s0.MaxArmor;
            Ship.Armor = s1.Exists ? MathUtil.Lerp(s0.Armor, s1.Armor, alpha) : s0.Armor;
            Ship.MaxHull = Math.Max(1, s0.MaxHull);
            Ship.Hull = s0.IsDestroyed ? 0 : s0.Hull;
            Ship.MaxBattery = s0.MaxBattery;
            Ship.Battery = s1.Exists ? MathUtil.Lerp(s0.Battery, s1.Battery, alpha) : s0.Battery;
            Ship.Boosting = s0.Boosting;
            Ship.BoostLevel = s1.Exists ? MathUtil.Lerp(s0.BoostLevel, s1.BoostLevel, alpha) : s0.BoostLevel;
            Ship.OverdriveActive = s0.OverdriveActive;
            Ship.PhaseShiftActive = s0.PhaseShiftActive;
        }

        private void ApplyEnemies(List<ReplayEnemySnap> list0, List<ReplayEnemySnap> list1, float alpha, int wave, int kills)
        {
            _enemyLookup.Clear();
            for (int i = 0; i < list1.Count; i++) _enemyLookup[list1[i].Id] = list1[i];

            var targetList = Enemies.GetMutableItemsListForReplay();
            targetList.Clear();
            for (int i = 0; i < list0.Count; i++)
            {
                var e0 = list0[i];
                bool hasNext = _enemyLookup.TryGetValue(e0.Id, out var e1);
                targetList.Add(new EnemyState
                {
                    Id = e0.Id,
                    Kind = e0.Kind,
                    Position = hasNext ? LerpWrapped(e0.Position, e1.Position, alpha, Arena) : e0.Position,
                    Angle = hasNext ? LerpAngle(e0.Angle, e1.Angle, alpha) : e0.Angle,
                    Radius = e0.Radius,
                    Phase = e0.Phase,
                    HitFlash = e0.HitFlash,
                    Dead = false
                });
            }
            Enemies.SetReplayState(wave, kills);
        }

        private void ApplyProjectiles(List<ReplayProjectileSnap> list0, List<ReplayProjectileSnap> list1, float alpha)
        {
            _projLookup.Clear();
            for (int i = 0; i < list1.Count; i++) _projLookup[list1[i].Id] = list1[i];

            Projectiles.Clear();
            for (int i = 0; i < list0.Count; i++)
            {
                var p0 = list0[i];
                bool hasNext = _projLookup.TryGetValue(p0.Id, out var p1);
                Projectiles.Spawn(new ProjectileState
                {
                    Id = p0.Id,
                    Position = hasNext ? LerpWrapped(p0.Position, p1.Position, alpha, Arena) : p0.Position,
                    Angle = hasNext ? LerpAngle(p0.Angle, p1.Angle, alpha) : p0.Angle,
                    FacingAngle = hasNext ? LerpAngle(p0.FacingAngle, p1.FacingAngle, alpha) : p0.FacingAngle,
                    Radius = p0.Radius,
                    FireMode = p0.FireMode,
                    Style = p0.Style,
                    Homing = p0.Homing,
                    LaunchPhase = p0.LaunchPhase,
                    MineSpinAngle = hasNext ? MathUtil.Lerp(p0.MineSpinAngle, p1.MineSpinAngle, alpha) : p0.MineSpinAngle,
                    Age = p0.Age,
                    MineArmDelay = p0.MineArmDelay
                });
            }
        }

        private void ApplyEnemyShots(List<ReplayEnemyShotSnap> list0, List<ReplayEnemyShotSnap> list1, float alpha)
        {
            _shotLookup.Clear();
            for (int i = 0; i < list1.Count; i++) _shotLookup[list1[i].Id] = list1[i];

            int count = Math.Min(list0.Count, EnemyFireSystem.MaxShots);
            for (int i = 0; i < count; i++)
            {
                var s0 = list0[i];
                bool hasNext = _shotLookup.TryGetValue(s0.Id, out var s1);
                _shotBuffer[i] = new EnemyShotState
                {
                    Id = s0.Id,
                    Position = hasNext ? LerpWrapped(s0.Position, s1.Position, alpha, Arena) : s0.Position,
                    Velocity = s0.Velocity,
                    Harmless = s0.Harmless,
                    Profile = EnemyFire.GetProfile(s0.ProfileId)
                };
            }
            EnemyFire.SetReplayShots(new ReadOnlySpan<EnemyShotState>(_shotBuffer, 0, count));
        }

        private int FindCueIndexAfter(float t)
        {
            if (_recording == null) return 0;
            for (int i = 0; i < _recording.SfxCues.Count; i++)
            {
                if (_recording.SfxCues[i].Time >= t) return i;
            }
            return _recording.SfxCues.Count;
        }

        private static void SampleFrame(List<ReplayFrameSnapshot> frames, float time, out ReplayFrameSnapshot f0, out ReplayFrameSnapshot f1, out float alpha)
        {
            int n = frames.Count;
            if (n == 1 || time <= frames[0].Time)
            {
                f0 = frames[0];
                f1 = frames[0];
                alpha = 0f;
                return;
            }
            if (time >= frames[n - 1].Time)
            {
                f0 = frames[n - 1];
                f1 = frames[n - 1];
                alpha = 0f;
                return;
            }

            int lo = 0, hi = n - 1;
            while (hi - lo > 1)
            {
                int mid = (lo + hi) >> 1;
                if (frames[mid].Time <= time) lo = mid;
                else hi = mid;
            }

            f0 = frames[lo];
            f1 = frames[hi];
            float span = f1.Time - f0.Time;
            alpha = span > 1e-6f ? MathUtil.Clamp((time - f0.Time) / span, 0f, 1f) : 0f;
        }

        public static Vec2 LerpWrapped(Vec2 a, Vec2 b, float t, ArenaBounds arena)
        {
            Vec2 delta = arena.WrappedDelta(a, b);
            return arena.Wrap(a + delta * t);
        }

        public static Vec2 LerpVec(Vec2 a, Vec2 b, float t) => a + (b - a) * t;

        public static float LerpAngle(float a, float b, float t)
        {
            float diff = MathUtil.ShortestAngleDiff(a, b);
            return a + diff * t;
        }
    }
}
