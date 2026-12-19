using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public sealed class DreadnoughtPart
    {
        public string Id;
        public string Label;
        public float RightOffset;
        public float ForwardOffset;
        public Vec2 Position;
        public Vec2 PrevPosition;
        public float Radius;
        public float Hp;
        public float MaxHp;
        public bool Destroyed;
        public string State = "idle"; // "idle", "track", "lock", "burst", "telegraph"
        public float Timer;
        public float Cooldown;
        public float Telegraph;
        public float AimAngle;
        public int BurstLeft;
        public float BurstDelay;
    }

    /// <summary>
    /// Stage 3 Boss: AURELIA DREADNOUGHT.
    /// Features 4 destructible subsystems (Port Rail, Starboard Mortar, Dorsal Hangar, Ventral Aegis),
    /// Aegis 70% core DR shielding, Overdrive cadence scaling, and Phase 2 sweeping spinal beam.
    /// Unity +Y Up, CCW coords.
    /// </summary>
    public sealed class BossDreadnought : IBossEntity
    {
        public string Id => "dreadnought";
        public string Name => "AURELIA DREADNOUGHT";
        public string Subtitle => "SIEGE BATTLESHIP";
        public Vec2 Position { get; private set; }
        public Vec2 PrevPosition { get; private set; }
        public Vec2 Velocity { get; private set; }
        public float Angle { get; private set; }
        public float PrevAngle { get; private set; }
        public float CombatPower => 600f;
        public float DeathRadius => 210f;
        public float AccentR => 1.0f;
        public float AccentG => 0.58f;
        public float AccentB => 0.24f;
        public bool Dead { get; set; }
        public bool IsEnterPhase => _phase == "enter";
        public float EmpTimer { get; set; }

        public float CoreHp { get; private set; }
        public float CoreMaxHp { get; private set; }
        public float CoreRadius => 52f;
        public int DestroyedParts { get; private set; }
        public IReadOnlyList<DreadnoughtPart> Parts => _parts;

        private readonly Xoshiro128StarStar _rng;
        private readonly List<DreadnoughtPart> _parts = new List<DreadnoughtPart>(4);
        private readonly List<BossCollider> _colliders = new List<BossCollider>(8);

        private string _phase = "enter";
        private float _enterTime;
        private const float EnterDuration = 2.0f;
        private float _patrolTime;
        private string _spinalState = "idle";
        public string SpinalState => _spinalState;
        private float _spinalTimer = 4.5f;
        private float _spinalSweepDir = 1f;
        private const string SpinalBeamId = "dreadnought_spinal";
        private readonly float _startY;
        private ArenaBounds _lastArena;

        public BossDreadnought(float hpScale, ArenaBounds arena, Xoshiro128StarStar rng)
        {
            _lastArena = arena;
            _rng = rng ?? new Xoshiro128StarStar(111UL);
            float startX = arena.Width * 0.5f;
            _startY = arena.Height + 210f;
            Position = new Vec2(startX, _startY);
            PrevPosition = Position;
            Angle = 3f * MathUtil.Pi * 0.5f; // Facing Down (-Y)
            PrevAngle = Angle;

            CoreMaxHp = MathF.Floor(8000f * hpScale + 0.5f);
            CoreHp = CoreMaxHp;

            AddPart("port_rail", "Port Railgun", -112f, 28f, 32f, 2200f * hpScale, 3.8f, 1.6f);
            AddPart("starboard_mortar", "Starboard Mortar", 112f, 28f, 32f, 2200f * hpScale, 4.6f, 2.4f);
            AddPart("dorsal_hangar", "Dorsal Hangar", 0f, -78f, 34f, 2000f * hpScale, 8.5f, 3.2f);
            AddPart("ventral_aegis", "Ventral Aegis", 0f, 82f, 30f, 2000f * hpScale, 4.4f, 2.0f);

            RefreshColliders(true, arena);
        }

        private void AddPart(string id, string label, float right, float forward, float radius, float baseHp, float cd, float delay)
        {
            float hp = MathF.Floor(baseHp + 0.5f);
            Vec2 pos = LocalToWorld(Position, Angle, right, forward);
            _parts.Add(new DreadnoughtPart
            {
                Id = id,
                Label = label,
                RightOffset = right,
                ForwardOffset = forward,
                Position = pos,
                PrevPosition = pos,
                Radius = radius,
                Hp = hp,
                MaxHp = hp,
                Cooldown = cd,
                Timer = delay
            });
        }

        public bool IsAegisAlive()
        {
            for (int i = 0; i < _parts.Count; i++)
                if (_parts[i].Id == "ventral_aegis") return !_parts[i].Destroyed;
            return false;
        }

        public bool IsOverdrive() => DestroyedParts >= 4 || (CoreHp / MathF.Max(1f, CoreMaxHp)) <= 0.35f;

        public bool IsPhase2() => DestroyedParts >= 2 || (CoreHp / MathF.Max(1f, CoreMaxHp)) <= 0.55f;

        public float CoreDamageMult()
        {
            if (IsAegisAlive()) return 0.30f;
            if (DestroyedParts >= 4) return 1.15f;
            return 1.0f;
        }

        public IReadOnlyList<BossCollider> GetColliders() => _colliders;

        public bool ApplyDamage(BossCollider collider, float amount, Vec2 hitPos, BossSystem bosses, out bool killed)
        {
            killed = false;
            if (Dead || amount <= 0f) return false;

            if (collider.SubPartRef is DreadnoughtPart part)
            {
                if (part.Destroyed) return false;
                part.Hp -= amount;
                if (part.Hp <= 0f)
                {
                    part.Hp = 0f;
                    part.Destroyed = true;
                    part.State = "destroyed";
                    part.Telegraph = 0f;
                    part.BurstLeft = 0;
                    DestroyedParts++;
                    bosses?.EmitBurst(part.Position, 76f, 1.0f, 0.56f, 0.22f, 26, 0.42f);
                    bosses?.Enemies?.Gladiator?.RecordDestroy(150f, ShipConstants.CombatPower, part.Position);
                    CoreHp = MathF.Max(1f, CoreHp - 600f);
                    if (_lastArena != null) RefreshColliders(false, _lastArena);
                }
                return true;
            }

            float mult = collider.DamageMult > 0f ? collider.DamageMult : CoreDamageMult();
            CoreHp = MathF.Max(0f, CoreHp - amount * mult);
            if (CoreHp <= 0f)
                killed = true;
            return true;
        }

        public void Update(float dt, ShipState ship, Vec2 aggroTargetPos, BossSystem bosses, ArenaBounds arena, SimEventBuffer events)
        {
            _lastArena = arena;
            PrevPosition = Position;
            PrevAngle = Angle;

            if (_phase == "enter")
            {
                _enterTime = MathF.Min(EnterDuration, _enterTime + dt);
                float t = _enterTime / EnterDuration;
                float ease = 1f - (1f - t) * (1f - t) * (1f - t);
                float targetY = arena.Height * 0.66f;
                float nextY = _startY + (targetY - _startY) * ease;
                Velocity = new Vec2(0f, (nextY - Position.Y) / MathF.Max(1e-4f, dt));
                Position = new Vec2(arena.Width * 0.5f, nextY);
                Angle = 3f * MathUtil.Pi * 0.5f;
                if (_enterTime >= EnterDuration)
                    _phase = "patrol";
            }
            else
            {
                _patrolTime += dt;
                Vec2 center = new Vec2(arena.Width * 0.5f, arena.Height * 0.58f);
                Vec2 goal = new Vec2(
                    center.X + MathF.Sin(_patrolTime * 0.28f) * (arena.Width * 0.24f),
                    center.Y + MathF.Sin(_patrolTime * 0.56f) * (arena.Height * 0.16f));

                Vec2 d = goal - Position;
                float dist = d.Length;
                Vec2 tv = dist > 2f ? (d / dist) * MathF.Min(68f, dist * 1.4f) : Vec2.Zero;
                float blend = 1f - MathF.Exp(-3.2f * dt);
                Velocity += (tv - Velocity) * blend;
                Position += Velocity * dt;

                if (_spinalState != "firing")
                {
                    float desiredAngle = (aggroTargetPos - Position).ToAngle();
                    float diff = MathUtil.ShortestAngleDiff(Angle, desiredAngle);
                    float turnRate = _spinalState == "charge" ? 1.15f : 0.48f;
                    float limit = turnRate * dt;
                    Angle = MathUtil.PositiveMod(Angle + MathUtil.Clamp(diff, -limit, limit), MathUtil.Tau);
                }
            }

            UpdateSpinalBeam(dt, ship, aggroTargetPos, bosses);
            RefreshColliders(false, arena);
            UpdateParts(dt, ship, aggroTargetPos, bosses);
        }

        private void UpdateParts(float dt, ShipState ship, Vec2 aggroPos, BossSystem bosses)
        {
            var enemies = bosses?.Enemies;
            var fire = enemies?.Fire;
            bool shipAlive = ship != null && !ship.IsDestroyed;
            float cadenceMult = IsOverdrive() ? 0.78f : 1.0f;

            for (int i = 0; i < _parts.Count; i++)
            {
                var part = _parts[i];
                if (part.Destroyed)
                {
                    if (part.Timer > 0f)
                        part.Timer -= dt;
                    else
                    {
                        part.Timer = 0.45f;
                        bosses?.EmitBurst(part.Position, 16f, 1.0f, 0.56f, 0.20f, 3, 0.22f);
                    }
                    continue;
                }
                if (!shipAlive || _phase != "patrol") continue;

                if (part.State == "idle")
                {
                    part.Timer -= dt;
                    if (part.Timer <= 0f)
                    {
                        if (part.Id == "port_rail")
                        {
                            part.State = "track";
                            part.Timer = 0.75f;
                            part.Telegraph = 0f;
                            part.AimAngle = (aggroPos - part.Position).ToAngle();
                        }
                        else if (part.Id == "starboard_mortar")
                        {
                            part.State = "telegraph";
                            part.Timer = 0.65f;
                            part.Telegraph = 0f;
                            part.AimAngle = (aggroPos - part.Position).ToAngle();
                        }
                        else if (part.Id == "dorsal_hangar")
                        {
                            int activeMinions = enemies?.Items.Count ?? 0;
                            if (activeMinions < 4)
                            {
                                part.State = "telegraph";
                                part.Timer = 0.80f;
                                part.Telegraph = 0f;
                            }
                            else
                            {
                                part.Timer = 2.5f;
                            }
                        }
                        else if (part.Id == "ventral_aegis")
                        {
                            part.State = "telegraph";
                            part.Timer = 0.60f;
                            part.Telegraph = 0f;
                            part.AimAngle = (aggroPos - part.Position).ToAngle();
                        }
                    }
                }
                else if (part.Id == "port_rail")
                {
                    if (part.State == "track")
                    {
                        part.Timer -= dt;
                        part.AimAngle = (aggroPos - part.Position).ToAngle();
                        part.Telegraph = MathUtil.Clamp(1f - part.Timer / 0.75f, 0f, 1f) * 0.7f;
                        if (part.Timer <= 0f)
                        {
                            part.State = "lock";
                            part.Timer = 0.25f;
                        }
                    }
                    else if (part.State == "lock")
                    {
                        part.Timer -= dt;
                        part.Telegraph = 0.7f + MathUtil.Clamp(1f - part.Timer / 0.25f, 0f, 1f) * 0.3f;
                        if (part.Timer <= 0f)
                        {
                            part.State = "burst";
                            part.BurstLeft = 3;
                            part.BurstDelay = 0f;
                            part.Telegraph = 0f;
                        }
                    }
                    else if (part.State == "burst")
                    {
                        part.BurstDelay -= dt;
                        if (part.BurstDelay <= 0f && fire != null)
                        {
                            Vec2 fwd = Vec2.FromAngle(part.AimAngle);
                            Vec2 perp = new Vec2(-fwd.Y, fwd.X);
                            fire.SpawnShot(part.Position - perp * 10f, fwd * 860f, "boss_rail");
                            fire.SpawnShot(part.Position + perp * 10f, fwd * 860f, "boss_rail");
                            part.BurstLeft--;
                            part.BurstDelay = 0.14f;
                            if (part.BurstLeft <= 0)
                            {
                                part.State = "idle";
                                part.Timer = part.Cooldown * cadenceMult;
                            }
                        }
                    }
                }
                else if (part.Id == "starboard_mortar")
                {
                    part.Timer -= dt;
                    part.AimAngle = (aggroPos - part.Position).ToAngle();
                    part.Telegraph = MathUtil.Clamp(1f - part.Timer / 0.65f, 0f, 1f);
                    if (part.Timer <= 0f)
                    {
                        if (fire != null)
                        {
                            for (int k = -2; k <= 2; k++)
                            {
                                float a = part.AimAngle + (k * 16f) * (MathUtil.Pi / 180f);
                                fire.SpawnShot(part.Position, Vec2.FromAngle(a) * 270f, "boss_plasma");
                            }
                            fire.SpawnShot(part.Position, Vec2.FromAngle(part.AimAngle - 26f * (MathUtil.Pi / 180f)) * 120f,
                                "boss_mine", lifetimeOverride: 2.4f, explodeOnExpireToPlasma: true);
                            fire.SpawnShot(part.Position, Vec2.FromAngle(part.AimAngle + 26f * (MathUtil.Pi / 180f)) * 120f,
                                "boss_mine", lifetimeOverride: 2.4f, explodeOnExpireToPlasma: true);
                        }
                        part.Telegraph = 0f;
                        part.State = "idle";
                        part.Timer = part.Cooldown * cadenceMult;
                    }
                }
                else if (part.Id == "dorsal_hangar")
                {
                    part.Timer -= dt;
                    part.Telegraph = MathUtil.Clamp(1f - part.Timer / 0.80f, 0f, 1f);
                    if (part.Timer <= 0f)
                    {
                        if (enemies != null && enemies.Items.Count < 4)
                        {
                            int kind = (_rng.NextFloat() < 0.35f && enemies.Items.Count <= 2) ? 2 : 1;
                            int count = (kind == 1 && enemies.Items.Count <= 2) ? 2 : 1;
                            for (int sIdx = 0; sIdx < count; sIdx++)
                            {
                                float rightOff = sIdx == 0 ? -38f : 38f;
                                Vec2 sp = LocalToWorld(Position, Angle, rightOff, -118f);
                                sp = new Vec2(
                                    MathUtil.Clamp(sp.X, 70f, enemies.ArenaWidth - 70f),
                                    MathUtil.Clamp(sp.Y, 70f, enemies.ArenaHeight - 70f));
                                enemies.SpawnEscort(kind, sp, warpTime: 0.65f, aggroPos);
                            }
                        }
                        part.Telegraph = 0f;
                        part.State = "idle";
                        part.Timer = part.Cooldown * cadenceMult;
                    }
                }
                else if (part.Id == "ventral_aegis")
                {
                    part.Timer -= dt;
                    part.AimAngle = (aggroPos - part.Position).ToAngle();
                    part.Telegraph = MathUtil.Clamp(1f - part.Timer / 0.60f, 0f, 1f);
                    if (part.Timer <= 0f)
                    {
                        if (fire != null)
                        {
                            for (int k = -3; k <= 3; k++)
                            {
                                float a = part.AimAngle + (k * 12f) * (MathUtil.Pi / 180f);
                                fire.SpawnShot(part.Position, Vec2.FromAngle(a) * 255f, "boss_plasma");
                            }
                        }
                        part.Telegraph = 0f;
                        part.State = "idle";
                        part.Timer = part.Cooldown * cadenceMult;
                    }
                }
            }
        }

        private void UpdateSpinalBeam(float dt, ShipState ship, Vec2 aggroPos, BossSystem bosses)
        {
            if (bosses == null) return;
            if (!IsPhase2() || ship == null || ship.IsDestroyed || _phase != "patrol")
            {
                ClearSpinalBeam(bosses);
                return;
            }

            bool overdrive = IsOverdrive();
            if (_spinalState == "idle")
            {
                ClearSpinalBeam(bosses);
                _spinalTimer -= dt;
                if (_spinalTimer <= 0f)
                {
                    _spinalState = "charge";
                    _spinalTimer = 1.25f;
                    float aim = (aggroPos - Position).ToAngle();
                    _spinalSweepDir = MathUtil.ShortestAngleDiff(Angle, aim) >= 0f ? 1f : -1f;
                }
            }
            else if (_spinalState == "charge")
            {
                _spinalTimer -= dt;
                float progress = MathUtil.Clamp(1f - _spinalTimer / 1.25f, 0f, 1f);
                SetSpinalBeam(bosses, "telegraph", progress);
                if (_spinalTimer <= 0f)
                {
                    _spinalState = "firing";
                    _spinalTimer = 2.4f;
                    SetSpinalBeam(bosses, "active", 1f);
                }
            }
            else if (_spinalState == "firing")
            {
                _spinalTimer -= dt;
                float sweepRate = overdrive ? 0.78f : 0.55f;
                Angle = MathUtil.PositiveMod(Angle + _spinalSweepDir * sweepRate * dt, MathUtil.Tau);
                SetSpinalBeam(bosses, "active", 1f);
                if (_spinalTimer <= 0f)
                {
                    _spinalState = "idle";
                    _spinalTimer = overdrive ? 5.2f : 7.0f;
                    ClearSpinalBeam(bosses);
                }
            }
        }

        private void SetSpinalBeam(BossSystem bosses, string state, float progress)
        {
            Vec2 start = LocalToWorld(Position, Angle, 0f, 206f);
            Vec2 fwd = Vec2.FromAngle(Angle);
            Vec2 end = start + fwd * 1900f;

            BossBeamState target = null;
            for (int i = 0; i < bosses.Beams.Count; i++)
            {
                if (bosses.Beams[i].Id == SpinalBeamId) { target = bosses.Beams[i]; break; }
            }
            if (target == null)
            {
                target = new BossBeamState
                {
                    Id = SpinalBeamId,
                    Width = 34f,
                    Damage = 180f,
                    R = 1.0f, G = 0.74f, B = 0.22f
                };
                bosses.Beams.Add(target);
            }
            target.Start = start;
            target.End = end;
            target.State = state;
            target.Progress = progress;
        }

        private static void ClearSpinalBeam(BossSystem bosses)
        {
            for (int i = bosses.Beams.Count - 1; i >= 0; i--)
            {
                if (bosses.Beams[i].Id == SpinalBeamId)
                    bosses.Beams.RemoveAt(i);
            }
        }

        private void RefreshColliders(bool resetPrev, ArenaBounds arena)
        {
            _colliders.Clear();
            float coreMult = CoreDamageMult();
            bool intangible = Position.Y > arena.Height + 150f;

            void Push(string id, float right, float forward, float radius, float mult, bool isCore, string label, DreadnoughtPart part = null)
            {
                Vec2 wx = LocalToWorld(Position, Angle, right, forward);
                Vec2 px = resetPrev ? wx : LocalToWorld(PrevPosition, PrevAngle, right, forward);
                _colliders.Add(new BossCollider
                {
                    IntId = BossSystem.ComputeStableColliderIntId(id),
                    Id = id,
                    Position = wx,
                    PrevPosition = px,
                    Velocity = Velocity,
                    Radius = radius,
                    Mass = 50f,
                    Tangible = !intangible,
                    Hittable = !intangible,
                    DamageMult = mult,
                    IsCore = isCore,
                    HasSubPart = part != null,
                    SubPartDestroyed = part?.Destroyed ?? false,
                    SubPartRef = part,
                    Label = label
                });
            }

            Push("dreadnought_core", 0f, 0f, CoreRadius, coreMult, true, "Core");
            Push("dreadnought_prow", 0f, 145f, 36f, MathF.Min(coreMult, 0.65f), false, "Prow Armor");
            Push("dreadnought_stern", 0f, -145f, 42f, MathF.Min(coreMult, 0.65f), false, "Stern Armor");

            for (int i = 0; i < _parts.Count; i++)
            {
                var p = _parts[i];
                Vec2 wx = LocalToWorld(Position, Angle, p.RightOffset, p.ForwardOffset);
                p.PrevPosition = resetPrev ? wx : p.Position;
                p.Position = wx;
                if (!p.Destroyed)
                    Push("dreadnought_" + p.Id, p.RightOffset, p.ForwardOffset, p.Radius, 1.0f, false, p.Label, p);
            }
        }

        private static Vec2 LocalToWorld(Vec2 center, float headingAngle, float right, float forward)
        {
            Vec2 fwd = Vec2.FromAngle(headingAngle);
            Vec2 rgt = new Vec2(fwd.Y, -fwd.X);
            return center + rgt * right + fwd * forward;
        }

        public BossHudState GetHudState()
        {
            var hud = new BossHudState
            {
                Id = Id,
                Name = Name,
                Subtitle = Subtitle,
                StateLabel = IsOverdrive() ? "OVERDRIVE" : (IsAegisAlive() ? "AEGIS UP" : "CORE EXPOSED"),
                R = AccentR, G = AccentG, B = AccentB,
                Hp = CoreHp,
                MaxHp = CoreMaxHp,
                PhaseMarkers = new[] { 0.55f, 0.35f },
                GimmickType = "parts",
                Overdrive = IsOverdrive(),
                Shielded = IsAegisAlive(),
                CoreDamageMult = CoreDamageMult()
            };
            for (int i = 0; i < _parts.Count; i++)
            {
                hud.Parts.Add(new BossPartInfo
                {
                    Id = _parts[i].Id,
                    Label = _parts[i].Label,
                    Hp = _parts[i].Hp,
                    MaxHp = _parts[i].MaxHp,
                    Destroyed = _parts[i].Destroyed
                });
            }
            return hud;
        }
    }
}
