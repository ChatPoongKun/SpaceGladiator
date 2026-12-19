using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public sealed class OuroborosSegment
    {
        public int Index;
        public Vec2 Position;
        public Vec2 PrevPosition;
        public float Angle;
        public float Radius;
        public int RiftIndex = 1;
        public bool Visible = true;
        public bool IsNode;
        public int NodeIndex;
        public float NodeHp;
        public float NodeMaxHp;
        public bool NodeBroken;
        public string Label;
    }

    /// <summary>
    /// Stage 6 Boss: OUROBOROS RIFT-SERPENT.
    /// 20-segment path-following serpent with 3 destructible energy nodes,
    /// coil side-volleys, maw railgun+ring barrage, and dimensional rift ambush portals.
    /// </summary>
    public sealed class BossOuroboros : IBossEntity
    {
        public const int SegmentCount = 14;
        public const float SegmentSpacing = 52f;
        private static readonly int[] NodeSegments = { 3, 7, 11 };

        private struct PathSample
        {
            public Vec2 Position;
            public float Angle;
            public int RiftIndex;
        }

        public string Id => "ouroboros";
        public string Name => "OUROBOROS RIFT-SERPENT";
        public string Subtitle => "DIMENSIONAL LEVIATHAN";
        public Vec2 Position { get; private set; }
        public Vec2 PrevPosition { get; private set; }
        public Vec2 Velocity { get; private set; }
        public float Angle { get; private set; }
        public float CombatPower => 650f;
        public float DeathRadius => 190f;
        public float AccentR => 0.76f;
        public float AccentG => 0.38f;
        public float AccentB => 1.0f;
        public bool Dead { get; set; }
        public bool IsEnterPhase => _state == "enter";
        public string State => _state;
        public float EmpTimer { get; set; }

        public float Hp { get; private set; }
        public float MaxHp { get; private set; }
        public float HeadRadius => 38f;
        public bool HiddenInRift { get; private set; }
        public IReadOnlyList<OuroborosSegment> Segments => _segments;

        private readonly Xoshiro128StarStar _rng;
        private readonly List<PathSample> _path = new List<PathSample>(400);
        private readonly List<OuroborosSegment> _segments = new List<OuroborosSegment>(SegmentCount);
        private readonly List<OuroborosSegment> _nodes = new List<OuroborosSegment>(3);
        private readonly List<BossCollider> _colliders = new List<BossCollider>(SegmentCount + 2);

        private int _currentRiftIndex = 1;
        private string _state = "enter";
        private float _stateTimer = 1.6f;
        private int _attackCycle;
        private float _coilWaveTimer = 0.7f;
        private int _coilSegParity;
        private int _barrageVolleys;
        private float _barrageDelay;
        private float _riftSwallowDist;
        private float _lungeTargetAngle;
        private float _lungeWakeTimer;

        private BossPortalState _exitPortal;
        private BossPortalState _entryPortal;
        private List<BossPortalState> _ambushPortals;

        public BossOuroboros(float hpScale, ArenaBounds arena, Xoshiro128StarStar rng)
        {
            _rng = rng ?? new Xoshiro128StarStar(222UL);
            MaxHp = MathF.Floor(13500f * hpScale + 0.5f);
            Hp = MaxHp;
            float nodeMaxHp = MathF.Floor(1200f * hpScale + 0.5f);

            float startX = -110f;
            float startY = arena.Height * 0.64f;
            Position = new Vec2(startX, startY);
            PrevPosition = Position;
            Angle = 0f; // Facing right (+X)
            Velocity = new Vec2(280f, 0f);

            for (int i = 18; i >= 0; i--)
            {
                _path.Add(new PathSample
                {
                    Position = new Vec2(startX - i * 48f, startY),
                    Angle = Angle,
                    RiftIndex = 1
                });
            }

            for (int i = 1; i <= SegmentCount; i++)
            {
                float frac = (i - 1) / MathF.Max(1f, SegmentCount - 1);
                float r = i == SegmentCount ? 16f : (34f - frac * 14f);
                int nodeIdx = FindNodeIndex(i);
                var seg = new OuroborosSegment
                {
                    Index = i,
                    Position = new Vec2(startX - i * SegmentSpacing, startY),
                    PrevPosition = new Vec2(startX - i * SegmentSpacing, startY),
                    Angle = Angle,
                    Radius = r,
                    RiftIndex = 1,
                    Visible = true,
                    IsNode = nodeIdx > 0,
                    NodeIndex = nodeIdx,
                    NodeHp = nodeIdx > 0 ? nodeMaxHp : 0f,
                    NodeMaxHp = nodeIdx > 0 ? nodeMaxHp : 0f,
                    Label = nodeIdx > 0 ? $"Rift Node {nodeIdx}" : null
                };
                _segments.Add(seg);
                if (seg.IsNode) _nodes.Add(seg);
            }

            UpdateSegmentChain(true);
            RefreshColliders(true);
        }

        private static int FindNodeIndex(int segOneBased)
        {
            for (int i = 0; i < NodeSegments.Length; i++)
                if (NodeSegments[i] == segOneBased) return i + 1;
            return 0;
        }

        public bool IsPhase2() => (Hp / MathF.Max(1f, MaxHp)) <= 0.60f;

        public IReadOnlyList<BossCollider> GetColliders() => _colliders;

        public bool ApplyDamage(BossCollider collider, float amount, Vec2 hitPos, BossSystem bosses, out bool killed)
        {
            killed = false;
            if (Dead || amount <= 0f) return false;

            float bonus = 0f;
            if (collider.SubPartRef is OuroborosSegment seg && seg.IsNode && !seg.NodeBroken)
            {
                seg.NodeHp -= amount;
                if (seg.NodeHp <= 0f)
                {
                    seg.NodeHp = 0f;
                    seg.NodeBroken = true;
                    bonus = 400f;
                    bosses?.EmitBurst(seg.Position, 72f, 0.42f, 0.94f, 1.0f, 24, 0.40f);
                    bosses?.Enemies?.Gladiator?.RecordDestroy(140f, ShipConstants.CombatPower, seg.Position);
                    RefreshColliders(false);
                }
            }

            float mult = collider.DamageMult > 0f ? collider.DamageMult : 1.0f;
            Hp = MathF.Max(0f, Hp - (amount * mult + bonus));
            if (Hp <= 0f)
                killed = true;
            return true;
        }

        public void Update(float dt, ShipState ship, Vec2 aggroTargetPos, BossSystem bosses, ArenaBounds arena, SimEventBuffer events)
        {
            PrevPosition = Position;
            var enemies = bosses?.Enemies;
            var fire = enemies?.Fire;
            bool shipAlive = ship != null && !ship.IsDestroyed;
            bool phase2 = IsPhase2();

            if (_state == "enter")
            {
                _stateTimer -= dt;
                SteerToward(dt, new Vec2(arena.Width * 0.25f, arena.Height * 0.66f), 280f, 2.2f);
                if (_stateTimer <= 0f)
                {
                    _state = "coil";
                    _stateTimer = 5.2f;
                    _coilWaveTimer = 0.75f;
                }
            }
            else if (_state == "coil")
            {
                _stateTimer -= dt;
                float t = 5.2f - _stateTimer;
                Vec2 goal = new Vec2(
                    arena.Width * 0.5f + MathF.Sin(t * 1.15f) * (arena.Width * 0.36f),
                    arena.Height * 0.5f + MathF.Cos(t * 0.85f) * (arena.Height * 0.30f));
                SteerToward(dt, goal, phase2 ? 315f : 285f, 2.3f);

                _coilWaveTimer -= dt;
                if (_coilWaveTimer <= 0f && fire != null && shipAlive)
                {
                    _coilWaveTimer = phase2 ? 0.62f : 0.78f;
                    _coilSegParity = 1 - _coilSegParity;
                    for (int i = 1; i < SegmentCount - 1; i += 2)
                    {
                        int idx = i + _coilSegParity;
                        if (idx >= _segments.Count) continue;
                        var seg = _segments[idx];
                        if (!seg.Visible) continue;
                        Vec2 fwd = Vec2.FromAngle(seg.Angle);
                        Vec2 perp = new Vec2(-fwd.Y, fwd.X);
                        float side = ((i + 1) % 4 == 0) ? 1f : -1f;
                        fire.SpawnShot(seg.Position, perp * (side * 215f), "boss_void");
                    }
                }

                if (_stateTimer <= 0f)
                {
                    _attackCycle++;
                    if (_attackCycle % 2 == 1)
                    {
                        _state = "maw_charge";
                        _stateTimer = 0.70f;
                        _barrageVolleys = 3;
                    }
                    else
                    {
                        BeginRiftLunge(aggroTargetPos, bosses, arena);
                    }
                }
            }
            else if (_state == "maw_charge")
            {
                _stateTimer -= dt;
                SteerToward(dt, aggroTargetPos, 115f, 2.5f);
                if (_stateTimer <= 0f)
                {
                    _state = "maw_fire";
                    _barrageDelay = 0f;
                }
            }
            else if (_state == "maw_fire")
            {
                SteerToward(dt, aggroTargetPos, 115f, 1.8f);
                _barrageDelay -= dt;
                if (_barrageDelay <= 0f)
                {
                    if (fire != null && shipAlive)
                    {
                        float aim = (aggroTargetPos - Position).ToAngle();
                        for (int k = -2; k <= 2; k++)
                        {
                            float a = aim + (k * 15f) * (MathUtil.Pi / 180f);
                            fire.SpawnShot(Position, Vec2.FromAngle(a) * 265f, "boss_void");
                        }
                        fire.SpawnShot(Position, Vec2.FromAngle(aim) * 720f, "boss_rail");
                        for (int ni = 0; ni < _nodes.Count; ni++)
                        {
                            var node = _nodes[ni];
                            if (!node.Visible || node.NodeBroken) continue;
                            for (int arm = 0; arm < 4; arm++)
                            {
                                float a = node.Angle + arm * (MathUtil.Tau * 0.25f) + _barrageVolleys * 0.35f;
                                fire.SpawnShot(node.Position, Vec2.FromAngle(a) * 195f, "boss_void");
                            }
                        }
                    }

                    _barrageVolleys--;
                    _barrageDelay = 0.65f;
                    if (_barrageVolleys <= 0)
                    {
                        if (phase2)
                        {
                            BeginAmbush(bosses, arena);
                        }
                        else
                        {
                            _state = "coil";
                            _stateTimer = 4.6f;
                        }
                    }
                }
            }
            else if (_state == "lunge_prep")
            {
                _stateTimer -= dt;
                if (_exitPortal != null)
                    SteerToward(dt, _exitPortal.Position, 340f, 4.0f);

                float p = MathUtil.Clamp(1f - _stateTimer / 0.95f, 0f, 1f);
                if (_entryPortal != null)
                {
                    Vec2 fwd = Vec2.FromAngle(_lungeTargetAngle);
                    SetWarningLine(bosses, "ouroboros_lunge", _entryPortal.Position, _entryPortal.Position + fwd * 1500f, p);
                }

                if (_stateTimer <= 0f && _entryPortal != null)
                {
                    ClearWarningLines(bosses);
                    TeleportThroughRift(_entryPortal.Position, _lungeTargetAngle);
                    _state = "lunge_dash";
                    _stateTimer = 1.65f;
                    _lungeWakeTimer = 0.08f;
                }
            }
            else if (_state == "lunge_dash")
            {
                _stateTimer -= dt;
                const float spd = 560f;
                Vec2 fwd = Vec2.FromAngle(Angle);
                Velocity = fwd * spd;
                Position += Velocity * dt;
                PushPathSample(Position, Angle, _currentRiftIndex, false);

                _lungeWakeTimer -= dt;
                if (_lungeWakeTimer <= 0f && fire != null && shipAlive)
                {
                    _lungeWakeTimer = 0.14f;
                    Vec2 perp = new Vec2(-fwd.Y, fwd.X);
                    fire.SpawnShot(Position, perp * 195f, "boss_void");
                    fire.SpawnShot(Position, -perp * 195f, "boss_void");
                }

                bool outBounds = Position.X < 70f || Position.X > arena.Width - 70f ||
                                 Position.Y < 70f || Position.Y > arena.Height - 70f;
                if (_stateTimer <= 0f || (_stateTimer < 1.15f && outBounds))
                {
                    _exitPortal = null;
                    _entryPortal = null;
                    SyncPortals(bosses);
                    _state = "coil";
                    _stateTimer = 4.6f;
                }
            }
            else if (_state == "ambush_swallow")
            {
                _stateTimer -= dt;
                _riftSwallowDist += 680f * dt;
                if (_stateTimer <= 0f)
                {
                    _exitPortal = null;
                    SetupAmbushPortals(aggroTargetPos, bosses, arena);
                    _state = "ambush_telegraph";
                    _stateTimer = 1.10f;
                }
            }
            else if (_state == "ambush_telegraph")
            {
                _stateTimer -= dt;
                float p = MathUtil.Clamp(1f - _stateTimer / 1.10f, 0f, 1f);
                if (_entryPortal != null)
                {
                    Vec2 fwd = Vec2.FromAngle(_lungeTargetAngle);
                    SetWarningLine(bosses, "ouroboros_ambush", _entryPortal.Position, _entryPortal.Position + fwd * 1500f, p);
                }
                if (_stateTimer <= 0f)
                {
                    ClearWarningLines(bosses);
                    if (fire != null && _ambushPortals != null)
                    {
                        for (int pi = 0; pi < _ambushPortals.Count; pi++)
                        {
                            var dp = _ambushPortals[pi];
                            for (int k = 0; k < 8; k++)
                            {
                                float a = (k / 8f) * MathUtil.Tau;
                                fire.SpawnShot(dp.Position, Vec2.FromAngle(a) * 235f, "boss_void");
                            }
                            bosses?.EmitBurst(dp.Position, 58f, 0.78f, 0.36f, 1.0f, 12, 0.30f);
                        }
                    }

                    HiddenInRift = false;
                    _riftSwallowDist = 0f;
                    if (_entryPortal != null)
                        TeleportThroughRift(_entryPortal.Position, _lungeTargetAngle);
                    _ambushPortals = null;
                    _state = "lunge_dash";
                    _stateTimer = 1.45f;
                    _lungeWakeTimer = 0.08f;
                }
            }

            SyncPortals(bosses);
            UpdateSegmentChain(false);
            RefreshColliders(false);
        }

        private void SteerToward(float dt, Vec2 target, float speed, float turnRate)
        {
            float desired = (target - Position).ToAngle();
            float diff = MathUtil.ShortestAngleDiff(Angle, desired);
            float limit = turnRate * dt;
            Angle = MathUtil.PositiveMod(Angle + MathUtil.Clamp(diff, -limit, limit), MathUtil.Tau);
            Velocity = Vec2.FromAngle(Angle) * speed;
            Position += Velocity * dt;
            PushPathSample(Position, Angle, _currentRiftIndex, false);
        }

        private void BeginRiftLunge(Vec2 aggroPos, BossSystem bosses, ArenaBounds arena)
        {
            Vec2 fwd = Vec2.FromAngle(Angle);
            Vec2 ex = new Vec2(
                MathUtil.Clamp(Position.X + fwd.X * 180f, 95f, arena.Width - 95f),
                MathUtil.Clamp(Position.Y + fwd.Y * 180f, 95f, arena.Height - 95f));
            var (entryPos, aimAngle) = ChooseEdgeEntryNearTarget(aggroPos, arena);

            _exitPortal = new BossPortalState { Position = ex, Radius = 48f, Spin = 3.6f, R = 0.76f, G = 0.34f, B = 1f, CoreR = 0.44f, CoreG = 0.94f, CoreB = 1f };
            _entryPortal = new BossPortalState { Position = entryPos, Radius = 50f, Spin = -3.8f, R = 0.42f, G = 0.94f, B = 1f, CoreR = 0.92f, CoreG = 0.98f, CoreB = 1f };
            _lungeTargetAngle = aimAngle;
            _state = "lunge_prep";
            _stateTimer = 0.95f;
            SyncPortals(bosses);
        }

        private void BeginAmbush(BossSystem bosses, ArenaBounds arena)
        {
            Vec2 fwd = Vec2.FromAngle(Angle);
            Vec2 ex = new Vec2(
                MathUtil.Clamp(Position.X + fwd.X * 40f, 95f, arena.Width - 95f),
                MathUtil.Clamp(Position.Y + fwd.Y * 40f, 95f, arena.Height - 95f));
            PushPathSample(ex, Angle, _currentRiftIndex, true);
            HiddenInRift = true;
            _riftSwallowDist = 0f;
            _exitPortal = new BossPortalState { Position = ex, Radius = 52f, Spin = 4.2f, R = 0.76f, G = 0.34f, B = 1f, CoreR = 0.95f, CoreG = 0.68f, CoreB = 1f };
            _entryPortal = null;
            _ambushPortals = null;
            _state = "ambush_swallow";
            _stateTimer = 0.85f;
            SyncPortals(bosses);
        }

        private void SetupAmbushPortals(Vec2 aggroPos, BossSystem bosses, ArenaBounds arena)
        {
            var (entryPos, aimAngle) = ChooseEdgeEntryNearTarget(aggroPos, arena);
            _entryPortal = new BossPortalState { Position = entryPos, Radius = 54f, Spin = -4.5f, R = 0.38f, G = 0.96f, B = 1f, CoreR = 0.94f, CoreG = 1f, CoreB = 1f };
            _lungeTargetAngle = aimAngle;
            _ambushPortals = new List<BossPortalState>(2);
            for (int k = 0; k < 2; k++)
            {
                float a = (k == 0 ? 2.1f : -2.1f) + _rng.NextFloat() * 0.6f;
                Vec2 dp = new Vec2(
                    MathUtil.Clamp(aggroPos.X + MathF.Cos(a) * 280f, 110f, arena.Width - 110f),
                    MathUtil.Clamp(aggroPos.Y + MathF.Sin(a) * 240f, 110f, arena.Height - 110f));
                _ambushPortals.Add(new BossPortalState
                {
                    Position = dp, Radius = 46f, Spin = 3.2f, R = 0.86f, G = 0.30f, B = 0.96f, CoreR = 0.72f, CoreG = 0.42f, CoreB = 0.98f
                });
            }
            SyncPortals(bosses);
        }

        private (Vec2 Pos, float AimAngle) ChooseEdgeEntryNearTarget(Vec2 target, ArenaBounds arena)
        {
            const float margin = 105f;
            int edge = _rng.RangeInt(0, 4);
            float ex, ey;
            if (edge == 0)
            {
                ex = margin;
                ey = MathUtil.Clamp(target.Y + (_rng.NextFloat() - 0.5f) * 260f, 120f, arena.Height - 120f);
            }
            else if (edge == 1)
            {
                ex = arena.Width - margin;
                ey = MathUtil.Clamp(target.Y + (_rng.NextFloat() - 0.5f) * 260f, 120f, arena.Height - 120f);
            }
            else if (edge == 2)
            {
                ex = MathUtil.Clamp(target.X + (_rng.NextFloat() - 0.5f) * 320f, 140f, arena.Width - 140f);
                ey = margin;
            }
            else
            {
                ex = MathUtil.Clamp(target.X + (_rng.NextFloat() - 0.5f) * 320f, 140f, arena.Width - 140f);
                ey = arena.Height - margin;
            }
            var pos = new Vec2(ex, ey);
            return (pos, (target - pos).ToAngle());
        }

        private void TeleportThroughRift(Vec2 pos, float newAngle)
        {
            _currentRiftIndex++;
            Position = pos;
            PrevPosition = pos;
            Angle = MathUtil.PositiveMod(newAngle, MathUtil.Tau);
            PushPathSample(pos, Angle, _currentRiftIndex, true);
        }

        private void PushPathSample(Vec2 pos, float angle, int riftIndex, bool force)
        {
            int n = _path.Count;
            if (!force && n > 0 && _path[n - 1].RiftIndex == riftIndex)
            {
                if ((pos - _path[n - 1].Position).LengthSquared < 36f)
                    return;
            }
            _path.Add(new PathSample { Position = pos, Angle = angle, RiftIndex = riftIndex });
            if (_path.Count > 360)
                _path.RemoveRange(0, _path.Count - 241);
        }

        private void UpdateSegmentChain(bool resetPrev)
        {
            float swallow = HiddenInRift ? _riftSwallowDist : 0f;
            int pIdx = _path.Count - 1;
            float accDist = 0f;

            for (int segIdx = 0; segIdx < _segments.Count; segIdx++)
            {
                var seg = _segments[segIdx];
                if (!resetPrev) seg.PrevPosition = seg.Position;

                float targetDist = (segIdx + 1) * SegmentSpacing;
                if (HiddenInRift && targetDist < swallow)
                {
                    seg.Visible = false;
                    continue;
                }

                float pathTarget = targetDist - swallow;
                bool placed = false;
                while (pIdx > 0)
                {
                    var pb = _path[pIdx];
                    var pa = _path[pIdx - 1];
                    if (pb.RiftIndex != pa.RiftIndex)
                    {
                        if (pathTarget <= accDist + 1e-6f)
                        {
                            seg.Position = pb.Position;
                            seg.Angle = pb.Angle;
                            seg.RiftIndex = pb.RiftIndex;
                            seg.Visible = !HiddenInRift || seg.RiftIndex < _currentRiftIndex;
                            placed = true;
                            break;
                        }
                        pIdx--;
                    }
                    else
                    {
                        Vec2 d = pa.Position - pb.Position;
                        float stepLen = d.Length;
                        if (accDist + stepLen >= pathTarget)
                        {
                            float frac = stepLen > 1e-6f ? (pathTarget - accDist) / stepLen : 0f;
                            seg.Position = pb.Position + d * frac;
                            seg.Angle = MathUtil.PositiveMod(pb.Angle + MathUtil.ShortestAngleDiff(pb.Angle, pa.Angle) * frac, MathUtil.Tau);
                            seg.RiftIndex = pb.RiftIndex;
                            seg.Visible = !HiddenInRift || seg.RiftIndex < _currentRiftIndex;
                            placed = true;
                            break;
                        }
                        accDist += stepLen;
                        pIdx--;
                    }
                }

                if (!placed && _path.Count > 0)
                {
                    var tail = _path[0];
                    seg.Position = tail.Position;
                    seg.Angle = tail.Angle;
                    seg.RiftIndex = tail.RiftIndex;
                    seg.Visible = !HiddenInRift || seg.RiftIndex < _currentRiftIndex;
                }

                if (resetPrev) seg.PrevPosition = seg.Position;
            }
        }

        private void SyncPortals(BossSystem bosses)
        {
            if (bosses == null) return;
            bosses.Portals.Clear();
            if (_exitPortal != null) bosses.Portals.Add(_exitPortal);
            if (_entryPortal != null) bosses.Portals.Add(_entryPortal);
            if (_ambushPortals != null)
                bosses.Portals.AddRange(_ambushPortals);
        }

        private static void SetWarningLine(BossSystem bosses, string id, Vec2 start, Vec2 end, float progress)
        {
            if (bosses == null) return;
            BossBeamState found = null;
            for (int i = 0; i < bosses.Beams.Count; i++)
            {
                if (bosses.Beams[i].Id == id) { found = bosses.Beams[i]; break; }
            }
            if (found == null)
            {
                found = new BossBeamState { Id = id, Width = 26f, Damage = 0f, R = 0.42f, G = 0.94f, B = 1.0f };
                bosses.Beams.Add(found);
            }
            found.Start = start;
            found.End = end;
            found.State = "telegraph";
            found.Progress = progress;
        }

        private static void ClearWarningLines(BossSystem bosses)
        {
            if (bosses == null) return;
            for (int i = bosses.Beams.Count - 1; i >= 0; i--)
            {
                if (bosses.Beams[i].Id == "ouroboros_lunge" || bosses.Beams[i].Id == "ouroboros_ambush")
                    bosses.Beams.RemoveAt(i);
            }
        }

        private void RefreshColliders(bool resetPrev)
        {
            _colliders.Clear();
            if (!HiddenInRift)
            {
                _colliders.Add(new BossCollider
                {
                    IntId = BossSystem.ComputeStableColliderIntId("ouroboros_head"),
                    Id = "ouroboros_head",
                    Position = Position,
                    PrevPosition = resetPrev ? Position : PrevPosition,
                    Velocity = Velocity,
                    Radius = HeadRadius,
                    Mass = 45f,
                    Tangible = true,
                    Hittable = true,
                    DamageMult = 1.15f,
                    IsCore = true,
                    Label = "Serpent Head"
                });
            }

            for (int i = 0; i < _segments.Count; i++)
            {
                var seg = _segments[i];
                if (!seg.Visible) continue;
                bool activeNode = seg.IsNode && !seg.NodeBroken;
                string colId = "ouroboros_seg_" + seg.Index;
                _colliders.Add(new BossCollider
                {
                    IntId = BossSystem.ComputeStableColliderIntId(colId),
                    Id = colId,
                    Position = seg.Position,
                    PrevPosition = seg.PrevPosition,
                    Velocity = Velocity * 0.6f,
                    Radius = seg.Radius,
                    Mass = 45f * 0.7f,
                    Tangible = true,
                    Hittable = true,
                    DamageMult = activeNode ? 1.35f : 0.85f,
                    HasSubPart = false,
                    SubPartDestroyed = seg.NodeBroken,
                    SubPartRef = seg,
                    TrackNearMiss = activeNode || (seg.Index % 3 == 0),
                    Label = activeNode ? seg.Label : null
                });
            }
        }

        public BossHudState GetHudState()
        {
            var hud = new BossHudState
            {
                Id = Id,
                Name = Name,
                Subtitle = Subtitle,
                StateLabel = _state == "lunge_prep" || _state == "lunge_dash" ? "RIFT LUNGE"
                    : (_state == "ambush_telegraph" || _state == "ambush_swallow" ? "RIFT AMBUSH"
                    : (_state == "maw_charge" || _state == "maw_fire" ? "MAW BARRAGE"
                    : (IsPhase2() ? "PHASE 2" : "PHASE 1"))),
                R = AccentR, G = AccentG, B = AccentB,
                Hp = Hp,
                MaxHp = MaxHp,
                PhaseMarkers = new[] { 0.60f },
                GimmickType = "nodes"
            };
            for (int i = 0; i < _nodes.Count; i++)
            {
                hud.Parts.Add(new BossPartInfo
                {
                    Id = "node_" + _nodes[i].NodeIndex,
                    Label = _nodes[i].Label,
                    Hp = _nodes[i].NodeHp,
                    MaxHp = _nodes[i].NodeMaxHp,
                    Destroyed = _nodes[i].NodeBroken
                });
            }
            return hud;
        }
    }
}
