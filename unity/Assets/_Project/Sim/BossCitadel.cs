using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public sealed class CitadelSector
    {
        public int Index;
        public string Id;
        public string Label;
        public float BaseOffset;
        public float Angle;
        public Vec2 Position;
        public Vec2 PrevPosition;
        public Vec2 SplitStart;
        public Vec2 SplitTarget;
        public readonly Vec2[] NodePrevPositions = new Vec2[5];
        public bool HasNodePrev;
        public float OverloadDamage;
        public float OverloadMax;
        public float OverloadTimer;
        public float FireTimer;
        public float RailTimer;
    }

    /// <summary>
    /// Stage 9 Boss: TRINITY AEGIS CITADEL.
    /// Alternating rotating 3-sector orbital fortress (spokes + prism rings)
    /// and Split Bastion triangle formation (agile figure-8 core + laser tethers).
    /// </summary>
    public sealed class BossCitadel : IBossEntity
    {
        public const float RingRadius = 285f;
        private static readonly float[] NodeOffsetsRad =
        {
            -36f * (MathUtil.Pi / 180f),
            -18f * (MathUtil.Pi / 180f),
            0f,
            18f * (MathUtil.Pi / 180f),
            36f * (MathUtil.Pi / 180f)
        };

        public string Id => "citadel";
        public string Name => "TRINITY AEGIS CITADEL";
        public string Subtitle => "ORBITAL FORTRESS";
        public Vec2 Position { get; private set; }
        public Vec2 PrevPosition { get; private set; }
        public Vec2 CorePosition { get; private set; }
        public Vec2 PrevCorePosition { get; private set; }
        public float CombatPower => 700f;
        public float DeathRadius => 260f;
        public float AccentR => 0.24f;
        public float AccentG => 0.96f;
        public float AccentB => 0.78f;
        public bool Dead { get; set; }
        public bool IsEnterPhase => false;
        public float EmpTimer { get; set; }

        public float Hp { get; private set; }
        public float MaxHp { get; private set; }
        public float CoreRadius => 40f;
        public string Mode => _mode;
        public IReadOnlyList<CitadelSector> Sectors => _sectors;

        private readonly List<CitadelSector> _sectors = new List<CitadelSector>(3);
        private readonly List<BossCollider> _colliders = new List<BossCollider>(20);
        private readonly Dictionary<string, float> _beamCooldownCache = new Dictionary<string, float>(StringComparer.Ordinal);

        private float _ringAngle = MathUtil.Pi * 0.5f;
        private float _ringDir = 1f;
        private string _mode = "citadel";
        private float _modeTimer = 13.0f;
        private float _transitionProgress;
        private float _time;
        private string _spokeState = "idle";
        private float _spokeTimer = 2.0f;
        private float _corePulseTimer = 2.6f;
        private string _tetherState = "idle";
        private float _tetherTimer = 1.6f;
        private int _tetherCycle;
        private Vec2 _splitCoreStart;

        public BossCitadel(float hpScale, ArenaBounds arena, Xoshiro128StarStar rng)
        {
            MaxHp = MathF.Floor(14500f * hpScale + 0.5f);
            Hp = MaxHp;
            float overloadMax = MathF.Floor(1800f * hpScale + 0.5f);

            var center = new Vec2(arena.Width * 0.5f, arena.Height * 0.5f);
            Position = center;
            PrevPosition = center;
            CorePosition = center;
            PrevCorePosition = center;
            _splitCoreStart = center;

            for (int i = 1; i <= 3; i++)
            {
                float baseOffset = (i - 1) * (MathUtil.Tau / 3f);
                float baseA = baseOffset + _ringAngle;
                Vec2 p = center + Vec2.FromAngle(baseA) * RingRadius;
                _sectors.Add(new CitadelSector
                {
                    Index = i,
                    Id = "sector_" + i,
                    Label = $"Sector {i}",
                    BaseOffset = baseOffset,
                    Angle = baseA,
                    Position = p,
                    PrevPosition = p,
                    SplitStart = center,
                    SplitTarget = center,
                    OverloadMax = overloadMax,
                    FireTimer = 1.4f + i * 0.65f,
                    RailTimer = 3.2f + i * 0.8f
                });
            }

            RefreshColliders(true);
        }

        public bool IsPhase2() => (Hp / MathF.Max(1f, MaxHp)) <= 0.50f;

        public bool IsSectorOverloaded(CitadelSector sec) => sec != null && sec.OverloadTimer > 0f;

        public IReadOnlyList<BossCollider> GetColliders() => _colliders;

        public bool ApplyDamage(BossCollider collider, float amount, Vec2 hitPos, BossSystem bosses, out bool killed)
        {
            killed = false;
            if (Dead || amount <= 0f) return false;

            float mult = collider.DamageMult > 0f ? collider.DamageMult : 1.0f;
            if (collider.SubPartRef is CitadelSector sec && !IsSectorOverloaded(sec))
            {
                sec.OverloadDamage += amount;
                if (sec.OverloadDamage >= sec.OverloadMax)
                {
                    sec.OverloadDamage = 0f;
                    sec.OverloadTimer = 5.5f;
                    bosses?.EmitBurst(sec.Position, 74f, 1.0f, 0.72f, 0.24f, 20, 0.36f);
                    RefreshColliders(false);
                }
            }

            Hp = MathF.Max(0f, Hp - amount * mult);
            if (Hp <= 0f)
                killed = true;
            return true;
        }

        public void Update(float dt, ShipState ship, Vec2 aggroTargetPos, BossSystem bosses, ArenaBounds arena, SimEventBuffer events)
        {
            PrevPosition = Position;
            PrevCorePosition = CorePosition;
            _time += dt;

            for (int i = 0; i < _sectors.Count; i++)
            {
                var sec = _sectors[i];
                sec.PrevPosition = sec.Position;
                if (sec.OverloadTimer > 0f)
                    sec.OverloadTimer = MathF.Max(0f, sec.OverloadTimer - dt);
            }

            var fire = bosses?.Enemies?.Fire;
            bool shipAlive = ship != null && !ship.IsDestroyed;
            bool phase2 = IsPhase2();

            if (_mode == "citadel")
            {
                _modeTimer -= dt;
                Position = new Vec2(
                    arena.Width * 0.5f + MathF.Sin(_time * 0.35f) * 65f,
                    arena.Height * 0.5f + MathF.Sin(_time * 0.27f) * 42f);
                CorePosition = Position;

                float rotSpeed = (phase2 ? 0.42f : 0.28f) * _ringDir;
                _ringAngle = MathUtil.PositiveMod(_ringAngle + rotSpeed * dt, MathUtil.Tau);

                for (int i = 0; i < _sectors.Count; i++)
                {
                    var sec = _sectors[i];
                    sec.Angle = _ringAngle + sec.BaseOffset;
                    sec.Position = Position + Vec2.FromAngle(sec.Angle) * RingRadius;

                    if (!IsSectorOverloaded(sec) && shipAlive && fire != null)
                    {
                        sec.FireTimer -= dt;
                        if (sec.FireTimer <= 0f)
                        {
                            sec.FireTimer = phase2 ? 2.3f : 2.8f;
                            for (int k = -1; k <= 1; k++)
                            {
                                float a = sec.Angle + (k * 20f) * (MathUtil.Pi / 180f);
                                fire.SpawnShot(sec.Position, Vec2.FromAngle(a) * 285f, "boss_prism");
                            }
                        }
                    }
                }

                if (_spokeState == "idle")
                {
                    _spokeTimer -= dt;
                    if (_spokeTimer <= 0f)
                    {
                        _spokeState = "telegraph";
                        _spokeTimer = 1.15f;
                        UpdateSpokeBeams(bosses, "telegraph", 0f);
                    }
                }
                else if (_spokeState == "telegraph")
                {
                    _spokeTimer -= dt;
                    UpdateSpokeBeams(bosses, "telegraph", MathUtil.Clamp(1f - _spokeTimer / 1.15f, 0f, 1f));
                    if (_spokeTimer <= 0f)
                    {
                        _spokeState = "active";
                        _spokeTimer = 3.4f;
                        UpdateSpokeBeams(bosses, "active", 1f);
                    }
                }
                else
                {
                    _spokeTimer -= dt;
                    UpdateSpokeBeams(bosses, "active", 1f);
                    if (_spokeTimer <= 0f)
                    {
                        _spokeState = "idle";
                        _spokeTimer = phase2 ? 2.2f : 3.0f;
                        bosses?.Beams.Clear();
                    }
                }

                _corePulseTimer -= dt;
                if (_corePulseTimer <= 0f && fire != null && shipAlive)
                {
                    _corePulseTimer = phase2 ? 3.1f : 3.8f;
                    for (int i = 0; i < _sectors.Count; i++)
                    {
                        var sec = _sectors[i];
                        for (int k = -2; k <= 2; k++)
                        {
                            float a = sec.Angle + (k * 14f) * (MathUtil.Pi / 180f);
                            fire.SpawnShot(CorePosition, Vec2.FromAngle(a) * 225f, "boss_prism");
                        }
                    }
                }

                if (_modeTimer <= 0f)
                {
                    bosses?.Beams.Clear();
                    _spokeState = "idle";
                    _mode = "splitting";
                    _modeTimer = 1.1f;
                    _transitionProgress = 0f;
                    for (int i = 0; i < _sectors.Count; i++)
                    {
                        var sec = _sectors[i];
                        sec.SplitStart = sec.Position;
                        sec.SplitTarget = ComputeSplitSlot(sec.Index, arena);
                    }
                    bosses?.EmitBurst(CorePosition, 120f, 0.34f, 0.96f, 0.84f, 22, 0.38f);
                }
            }
            else if (_mode == "splitting")
            {
                _modeTimer -= dt;
                _transitionProgress = EaseInOutCubic(1f - _modeTimer / 1.1f);
                for (int i = 0; i < _sectors.Count; i++)
                {
                    var sec = _sectors[i];
                    sec.Position = sec.SplitStart + (sec.SplitTarget - sec.SplitStart) * _transitionProgress;
                }
                if (_modeTimer <= 0f)
                {
                    _mode = "split";
                    _modeTimer = 11.0f;
                    _tetherState = "telegraph";
                    _tetherTimer = 1.1f;
                    _tetherCycle++;
                    UpdateSplitTethers(bosses, "telegraph", 0f);
                }
            }
            else if (_mode == "split")
            {
                _modeTimer -= dt;
                float orbitRate = phase2 ? 0.34f : 0.20f;
                _ringAngle = MathUtil.PositiveMod(_ringAngle + orbitRate * _ringDir * dt, MathUtil.Tau);

                Vec2 goal = new Vec2(
                    arena.Width * 0.5f + MathF.Sin(_time * 1.15f) * 235f,
                    arena.Height * 0.5f + MathF.Sin(_time * 2.30f) * 145f);
                float blend = 1f - MathF.Exp(-4.5f * dt);
                CorePosition += (goal - CorePosition) * blend;

                float sBlend = 1f - MathF.Exp(-3.6f * dt);
                for (int i = 0; i < _sectors.Count; i++)
                {
                    var sec = _sectors[i];
                    Vec2 tx = ComputeSplitSlot(sec.Index, arena);
                    sec.Position += (tx - sec.Position) * sBlend;
                    sec.Angle = (CorePosition - sec.Position).ToAngle();

                    if (!IsSectorOverloaded(sec) && shipAlive && fire != null)
                    {
                        sec.FireTimer -= dt;
                        if (sec.FireTimer <= 0f)
                        {
                            sec.FireTimer = phase2 ? 2.0f : 2.5f;
                            float aim = (aggroTargetPos - sec.Position).ToAngle();
                            for (int k = -1; k <= 1; k++)
                            {
                                float a = aim + (k * 16f) * (MathUtil.Pi / 180f);
                                fire.SpawnShot(sec.Position, Vec2.FromAngle(a) * 330f, "boss_prism");
                            }
                        }

                        sec.RailTimer -= dt;
                        if (sec.RailTimer <= 0f)
                        {
                            sec.RailTimer = phase2 ? 3.4f : 4.5f;
                            float aim = (aggroTargetPos - sec.Position).ToAngle();
                            fire.SpawnShot(sec.Position, Vec2.FromAngle(aim) * 760f, "boss_rail");
                        }
                    }
                }

                if (_tetherState == "idle")
                {
                    _tetherTimer -= dt;
                    if (_tetherTimer <= 0f)
                    {
                        _tetherState = "telegraph";
                        _tetherTimer = 1.1f;
                        _tetherCycle++;
                        UpdateSplitTethers(bosses, "telegraph", 0f);
                    }
                }
                else if (_tetherState == "telegraph")
                {
                    _tetherTimer -= dt;
                    UpdateSplitTethers(bosses, "telegraph", MathUtil.Clamp(1f - _tetherTimer / 1.1f, 0f, 1f));
                    if (_tetherTimer <= 0f)
                    {
                        _tetherState = "active";
                        _tetherTimer = 2.6f;
                        UpdateSplitTethers(bosses, "active", 1f);
                    }
                }
                else
                {
                    _tetherTimer -= dt;
                    UpdateSplitTethers(bosses, "active", 1f);
                    if (_tetherTimer <= 0f)
                    {
                        _tetherState = "idle";
                        _tetherTimer = 1.3f;
                        bosses?.Beams.Clear();
                    }
                }

                if (_modeTimer <= 0f)
                {
                    bosses?.Beams.Clear();
                    _tetherState = "idle";
                    _mode = "combining";
                    _modeTimer = 1.1f;
                    _transitionProgress = 0f;
                    Position = new Vec2(arena.Width * 0.5f, arena.Height * 0.5f);
                    _splitCoreStart = CorePosition;
                    for (int i = 0; i < _sectors.Count; i++)
                    {
                        var sec = _sectors[i];
                        sec.SplitStart = sec.Position;
                        float a = _ringAngle + sec.BaseOffset;
                        sec.SplitTarget = Position + Vec2.FromAngle(a) * RingRadius;
                    }
                }
            }
            else if (_mode == "combining")
            {
                _modeTimer -= dt;
                _transitionProgress = EaseInOutCubic(1f - _modeTimer / 1.1f);
                CorePosition = _splitCoreStart + (Position - _splitCoreStart) * _transitionProgress;
                for (int i = 0; i < _sectors.Count; i++)
                {
                    var sec = _sectors[i];
                    sec.Position = sec.SplitStart + (sec.SplitTarget - sec.SplitStart) * _transitionProgress;
                }
                if (_modeTimer <= 0f)
                {
                    _mode = "citadel";
                    _modeTimer = 13.0f;
                    _ringDir = -_ringDir;
                    _spokeState = "idle";
                    _spokeTimer = 1.6f;
                    CorePosition = Position;
                    bosses?.EmitBurst(CorePosition, 140f, 0.34f, 0.96f, 0.84f, 20, 0.36f);
                }
            }

            RefreshColliders(false);
        }

        private Vec2 ComputeSplitSlot(int oneBasedIndex, ArenaBounds arena)
        {
            Vec2 c = new Vec2(arena.Width * 0.5f, arena.Height * 0.5f);
            float a = _ringAngle + (oneBasedIndex - 1) * (MathUtil.Tau / 3f);
            return new Vec2(
                MathUtil.Clamp(c.X + MathF.Cos(a) * (arena.Width * 0.36f), 110f, arena.Width - 110f),
                MathUtil.Clamp(c.Y + MathF.Sin(a) * (arena.Height * 0.36f), 100f, arena.Height - 100f));
        }

        private void UpdateSpokeBeams(BossSystem bosses, string state, float progress)
        {
            if (bosses == null) return;
            bosses.Beams.Clear();
            for (int i = 0; i < _sectors.Count; i++)
            {
                var sec = _sectors[i];
                if (IsSectorOverloaded(sec)) continue;
                Vec2 end = Position + Vec2.FromAngle(sec.Angle) * (RingRadius - 22f);
                bosses.Beams.Add(new BossBeamState
                {
                    Id = "citadel_spoke_" + sec.Index,
                    Start = CorePosition,
                    End = end,
                    Width = 16f,
                    Damage = 145f,
                    State = state,
                    Progress = progress,
                    R = 0.24f, G = 0.98f, B = 0.76f
                });
            }
        }

        private void UpdateSplitTethers(BossSystem bosses, string state, float progress)
        {
            if (bosses == null) return;
            _beamCooldownCache.Clear();
            for (int i = 0; i < bosses.Beams.Count; i++)
            {
                var b = bosses.Beams[i];
                if (!string.IsNullOrEmpty(b.Id))
                    _beamCooldownCache[b.Id] = b.HitCooldown;
            }
            bosses.Beams.Clear();

            bool phase2 = IsPhase2();
            int skip = (_tetherCycle % 3); // 0..2
            for (int i = 0; i < 3; i++)
            {
                if (!phase2 && i == skip) continue;
                int j = (i + 1) % 3;
                var sA = _sectors[i];
                var sB = _sectors[j];
                if (IsSectorOverloaded(sA) || IsSectorOverloaded(sB)) continue;

                string id = $"citadel_tether_{i + 1}_{j + 1}";
                _beamCooldownCache.TryGetValue(id, out float prevCd);
                bosses.Beams.Add(new BossBeamState
                {
                    Id = id,
                    Start = sA.Position,
                    End = sB.Position,
                    Width = 15f,
                    Damage = 140f,
                    State = state,
                    Progress = progress,
                    HitCooldown = prevCd,
                    R = 0.28f, G = 0.96f, B = 0.84f
                });
            }
        }

        private void RefreshColliders(bool resetPrev)
        {
            _colliders.Clear();
            _colliders.Add(new BossCollider
            {
                IntId = BossSystem.ComputeStableColliderIntId("citadel_core"),
                Id = "citadel_core",
                Position = CorePosition,
                PrevPosition = resetPrev ? CorePosition : PrevCorePosition,
                Radius = CoreRadius,
                Mass = 60f,
                Tangible = true,
                Hittable = true,
                DamageMult = 1.25f,
                IsCore = true,
                Label = "Citadel Core"
            });

            if (_mode == "citadel")
            {
                for (int si = 0; si < _sectors.Count; si++)
                {
                    var sec = _sectors[si];
                    float mult = IsSectorOverloaded(sec) ? 1.15f : 0.85f;
                    for (int ni = 0; ni < NodeOffsetsRad.Length; ni++)
                    {
                        float a = sec.Angle + NodeOffsetsRad[ni];
                        Vec2 pos = Position + Vec2.FromAngle(a) * RingRadius;
                        Vec2 prev = (resetPrev || !sec.HasNodePrev) ? pos : sec.NodePrevPositions[ni];
                        sec.NodePrevPositions[ni] = pos;
                        string colId = $"citadel_s{sec.Index}_n{ni + 1}";
                        _colliders.Add(new BossCollider
                        {
                            IntId = BossSystem.ComputeStableColliderIntId(colId),
                            Id = colId,
                            Position = pos,
                            PrevPosition = prev,
                            Radius = 24f,
                            Mass = 60f,
                            Tangible = true,
                            Hittable = true,
                            DamageMult = mult,
                            HasSubPart = false,
                            SubPartRef = sec,
                            TrackNearMiss = (ni == 0 || ni == 2 || ni == 4),
                            Label = sec.Label
                        });
                    }
                    sec.HasNodePrev = true;
                }
            }
            else
            {
                for (int si = 0; si < _sectors.Count; si++)
                {
                    var sec = _sectors[si];
                    float mult = IsSectorOverloaded(sec) ? 1.20f : 0.90f;
                    string colId = $"citadel_bastion_{sec.Index}";
                    _colliders.Add(new BossCollider
                    {
                        IntId = BossSystem.ComputeStableColliderIntId(colId),
                        Id = colId,
                        Position = sec.Position,
                        PrevPosition = resetPrev ? sec.Position : sec.PrevPosition,
                        Radius = 38f,
                        Mass = 36f,
                        Tangible = true,
                        Hittable = true,
                        DamageMult = mult,
                        HasSubPart = false,
                        SubPartRef = sec,
                        Label = sec.Label
                    });
                }
            }
        }

        private static float EaseInOutCubic(float t)
        {
            t = MathUtil.Clamp(t, 0f, 1f);
            if (t < 0.5f) return 4f * t * t * t;
            float f = -2f * t + 2f;
            return 1f - (f * f * f) * 0.5f;
        }

        public BossHudState GetHudState()
        {
            var hud = new BossHudState
            {
                Id = Id,
                Name = Name,
                Subtitle = Subtitle,
                StateLabel = _mode == "split" ? "BASTION SPLIT" : (_mode == "splitting" ? "SPLITTING" : (_mode == "combining" ? "COMBINING" : "CITADEL")),
                R = AccentR, G = AccentG, B = AccentB,
                Hp = Hp,
                MaxHp = MaxHp,
                PhaseMarkers = new[] { 0.50f },
                GimmickType = "citadel",
                Mode = _mode
            };
            for (int i = 0; i < _sectors.Count; i++)
            {
                var sec = _sectors[i];
                bool overloaded = IsSectorOverloaded(sec);
                hud.Parts.Add(new BossPartInfo
                {
                    Id = sec.Id,
                    Label = sec.Label,
                    Hp = overloaded ? 0f : (sec.OverloadMax - sec.OverloadDamage),
                    MaxHp = sec.OverloadMax,
                    Destroyed = overloaded
                });
            }
            return hud;
        }
    }
}
