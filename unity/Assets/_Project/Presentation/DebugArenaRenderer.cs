using System;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Phase 1 procedural mesh debug renderer consuming IRenderStateProvider.
    /// Renders arena borders, player ship + shield + boost flame + turret with toroidal boundary copies,
    /// active projectiles, and compact telemetry HUD.
    /// </summary>
    public sealed class DebugArenaRenderer : MonoBehaviour
    {
        private Material _unlitMat;
        private MaterialPropertyBlock _mpb;
        private Mesh _shipMesh;
        private Mesh _flameMesh;
        private Mesh _shieldRingMesh;
        private Mesh _quadMesh;
        private Mesh _projectileMesh;
        private IRenderStateProvider _state;

        private static readonly int ColorPropId = Shader.PropertyToID("_Color");
        private static readonly int BaseColorPropId = Shader.PropertyToID("_BaseColor");

        private void OnEnable()
        {
            EnsureResources();
        }

        private void OnDisable()
        {
            DestroyMesh(ref _shipMesh);
            DestroyMesh(ref _flameMesh);
            DestroyMesh(ref _shieldRingMesh);
            DestroyMesh(ref _quadMesh);
            DestroyMesh(ref _projectileMesh);
            if (_unlitMat != null)
            {
                DestroyImmediate(_unlitMat);
                _unlitMat = null;
            }
        }

        public void Render(IRenderStateProvider state)
        {
            _state = state;
            if (state == null) return;
            EnsureResources();
            if (_unlitMat == null) return;

            DrawArenaBounds(state);
            DrawWarpGates(state);
            DrawSlowFields(state);
            DrawEnemies(state);
            DrawBoss(state);
            DrawWeaponEffects(state);
            DrawCompanions(state);
            DrawEnemyShots(state);
            DrawProjectiles(state);
            DrawPlayer(state);
        }

        private void DrawArenaBounds(IRenderStateProvider state)
        {
            float w = state.ArenaWidth;
            float h = state.ArenaHeight;
            bool isBossScale = state.ArenaScale > 1.01f;
            Color borderColor = isBossScale ? new Color(0.32f, 0.78f, 0.90f, 0.45f) : new Color(0.24f, 0.46f, 0.68f, 0.30f);
            float lineW = isBossScale ? 2.0f : 1.2f;

            DrawLineSegment(new Vector2(0f, 0f), new Vector2(w, 0f), lineW, borderColor, 0f);
            DrawLineSegment(new Vector2(w, 0f), new Vector2(w, h), lineW, borderColor, 0f);
            DrawLineSegment(new Vector2(w, h), new Vector2(0f, h), lineW, borderColor, 0f);
            DrawLineSegment(new Vector2(0f, h), new Vector2(0f, 0f), lineW, borderColor, 0f);

            float bracket = 28f;
            Color cornerColor = isBossScale ? new Color(1.0f, 0.62f, 0.28f, 0.75f) : new Color(0.40f, 0.85f, 1.0f, 0.55f);
            float cw = 2.4f;
            DrawLineSegment(new Vector2(0f, bracket), new Vector2(0f, 0f), cw, cornerColor, -0.01f);
            DrawLineSegment(new Vector2(0f, 0f), new Vector2(bracket, 0f), cw, cornerColor, -0.01f);
            DrawLineSegment(new Vector2(w - bracket, 0f), new Vector2(w, 0f), cw, cornerColor, -0.01f);
            DrawLineSegment(new Vector2(w, 0f), new Vector2(w, bracket), cw, cornerColor, -0.01f);
            DrawLineSegment(new Vector2(0f, h - bracket), new Vector2(0f, h), cw, cornerColor, -0.01f);
            DrawLineSegment(new Vector2(0f, h), new Vector2(bracket, h), cw, cornerColor, -0.01f);
            DrawLineSegment(new Vector2(w - bracket, h), new Vector2(w, h), cw, cornerColor, -0.01f);
            DrawLineSegment(new Vector2(w, h), new Vector2(w, h - bracket), cw, cornerColor, -0.01f);
        }

        private void DrawPlayer(IRenderStateProvider state)
        {
            ShipState ship = state.Ship;
            if (ship == null) return;

            if (ship.IsDestroyed)
            {
                float alpha = MathF.Max(0f, 1f - ship.DestructionAge / ShipConstants.DestructionDuration);
                if (alpha > 0.01f)
                {
                    float r = ShipConstants.Radius * (1f + ship.DestructionAge * 2.5f);
                    DrawMeshAt(_shieldRingMesh, new Vector3(ship.Position.X, ship.Position.Y, -0.2f), 0f, r, new Color(1f, 0.45f, 0.25f, alpha));
                }
                return;
            }

            float blinkAlpha = 1f;
            if (ship.IsInvulnerable)
            {
                float elapsed = MathF.Max(0f, ship.InvulnDuration - ship.InvulnTimer);
                int cycle = (int)MathF.Floor((elapsed + 1e-6f) / ShipConstants.InvulnBlinkInterval) % 2;
                blinkAlpha = cycle == 0 ? 1f : 0.25f;
            }

            // Convert CCW polar angle (0 = +X, pi/2 = +Y) to mesh Z-rotation around +Y-nose
            float shipRotDeg = (ship.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
            float turretRotDeg = state.Turret != null ? (state.Turret.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg : shipRotDeg;

            Span<Vec2> offsets = stackalloc Vec2[4];
            int count = state.Arena.GetBoundaryOffsets(ship.Position, ship.HitRadius + 16f, offsets);

            Color hullColor = ship.OverdriveActive
                ? new Color(1f, 0.48f, 0.25f, blinkAlpha)
                : new Color(0.86f, 0.95f, 1f, blinkAlpha);

            for (int i = 0; i < count; i++)
            {
                Vec2 p = ship.Position + offsets[i];

                if (ship.Accelerating || ship.BoostLevel > 0f)
                {
                    float flameScale = ship.BoostLevel > 0f ? 1.65f : 1.0f;
                    Color flameCol = ship.BoostLevel > 0f
                        ? new Color(0.32f, 0.85f, 1f, 0.90f * blinkAlpha)
                        : new Color(1f, 0.65f, 0.25f, 0.85f * blinkAlpha);
                    DrawMeshAt(_flameMesh, new Vector3(p.X, p.Y, -0.05f), shipRotDeg, flameScale, flameCol);
                }

                DrawMeshAt(_shipMesh, new Vector3(p.X, p.Y, -0.1f), shipRotDeg, 1f, hullColor);

                if (ship.HasShield)
                {
                    float shieldFrac = ship.MaxShield > 0f ? MathUtil.Clamp(ship.Shield / ship.MaxShield, 0f, 1f) : 0f;
                    Color shieldCol = new Color(0.28f, 0.78f, 1f, (0.28f + 0.40f * shieldFrac) * blinkAlpha);
                    DrawMeshAt(_shieldRingMesh, new Vector3(p.X, p.Y, -0.08f), 0f, ship.HitRadius, shieldCol);
                }

                if (ship.DirectionalBarrierActive)
                {
                    float r = ship.HitRadius + 10f;
                    int segs = 6;
                    float a0 = ship.DirectionalBarrierAngle - ship.DirectionalBarrierHalfAngleRad;
                    float a1 = ship.DirectionalBarrierAngle + ship.DirectionalBarrierHalfAngleRad;
                    Color barCol = new Color(0.35f, 0.92f, 1f, 0.9f * blinkAlpha);
                    for (int s = 0; s < segs; s++)
                    {
                        float t0 = a0 + (a1 - a0) * (s / (float)segs);
                        float t1 = a0 + (a1 - a0) * ((s + 1) / (float)segs);
                        Vector2 p0 = new Vector2(p.X + MathF.Cos(t0) * r, p.Y + MathF.Sin(t0) * r);
                        Vector2 p1 = new Vector2(p.X + MathF.Cos(t1) * r, p.Y + MathF.Sin(t1) * r);
                        DrawLineSegment(p0, p1, 3.6f, barCol, -0.14f);
                    }
                }

                if (state.Turret != null)
                {
                    Vec2 aimDir = Vec2.FromAngle(state.Turret.Angle);
                    Vec2 muzzle = p + aimDir * TurretState.MuzzleLength;
                    Color barrelCol = state.Turret.LowBatteryFlashTimer > 0f
                        ? new Color(1f, 0.30f, 0.30f, blinkAlpha)
                        : new Color(0.45f, 0.92f, 1f, 0.95f * blinkAlpha);
                    DrawLineSegment(new Vector2(p.X, p.Y), new Vector2(muzzle.X, muzzle.Y), 3.2f, barrelCol, -0.15f);

                    if (i == 0)
                    {
                        Vec2 aimEnd = muzzle + aimDir * 140f;
                        DrawLineSegment(new Vector2(muzzle.X, muzzle.Y), new Vector2(aimEnd.X, aimEnd.Y), 1.0f, new Color(0.45f, 0.92f, 1f, 0.22f), -0.04f);
                    }
                }
            }
        }

        private void DrawWarpGates(IRenderStateProvider state)
        {
            var tr = state.Transition;
            if (tr == null || !tr.GatesActive) return;
            for (int i = 0; i < tr.Gates.Count; i++)
            {
                var g = tr.Gates[i];
                Color c = new Color(g.Reward.R, g.Reward.G, g.Reward.B, 0.9f);
                bool horiz = g.Edge == "top" || g.Edge == "bottom";
                float hw = g.Width * 0.5f;
                Vector2 a = horiz ? new Vector2(g.Position.X - hw, g.Position.Y) : new Vector2(g.Position.X, g.Position.Y - hw);
                Vector2 b = horiz ? new Vector2(g.Position.X + hw, g.Position.Y) : new Vector2(g.Position.X, g.Position.Y + hw);
                DrawLineSegment(a, b, 5.5f, c, -0.09f);
            }
        }

        private void DrawEnemies(IRenderStateProvider state)
        {
            var enemies = state.Enemies;
            if (enemies == null) return;
            var items = enemies.Items;
            for (int i = 0; i < items.Count; i++)
            {
                var e = items[i];
                if (e.Dead) continue;
                EnemySystem.GetDeathColor(e.Kind, out float r, out float g, out float b);
                Color col = e.HitFlash > 0f ? Color.white : new Color(r, g, b, e.Phase == "warping" ? 0.35f : 0.92f);

                if (e.Phase == "warping")
                {
                    DrawMeshAt(_shieldRingMesh, new Vector3(e.Position.X, e.Position.Y, -0.08f), 0f, e.Radius * 1.4f, col);
                    continue;
                }

                float rotDeg = (e.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                float scale = e.Radius / ShipConstants.Radius;
                DrawMeshAt(_shipMesh, new Vector3(e.Position.X, e.Position.Y, -0.10f), rotDeg, scale, col);

                if (e.HasTelegraph)
                {
                    Vec2 d = Vec2.FromAngle(e.Telegraph.Angle);
                    Vector2 p0 = new Vector2(e.Position.X, e.Position.Y);
                    Vector2 p1 = p0 + new Vector2(d.X, d.Y) * (120f + 180f * e.Telegraph.Progress);
                    DrawLineSegment(p0, p1, e.Telegraph.Locked ? 2.5f : 1.2f, new Color(1f, 0.3f, 0.45f, 0.65f), -0.06f);
                }
            }

            var bursts = enemies.DeathBursts;
            for (int i = 0; i < bursts.Count; i++)
            {
                var db = bursts[i];
                float t = db.Duration > 0f ? MathUtil.Clamp(db.Age / db.Duration, 0f, 1f) : 0f;
                DrawMeshAt(_shieldRingMesh, new Vector3(db.Position.X, db.Position.Y, -0.09f), 0f, db.MaxRadius * (0.35f + 0.65f * t), new Color(db.R, db.G, db.B, 0.85f * (1f - t)));
            }
        }

        private void DrawBoss(IRenderStateProvider state)
        {
            var bosses = state.Bosses;
            if (bosses == null) return;

            for (int i = 0; i < bosses.Portals.Count; i++)
            {
                var p = bosses.Portals[i];
                DrawMeshAt(_shieldRingMesh, new Vector3(p.Position.X, p.Position.Y, -0.07f), 0f, p.Radius, new Color(p.R, p.G, p.B, 0.8f));
            }

            for (int i = 0; i < bosses.Beams.Count; i++)
            {
                var b = bosses.Beams[i];
                bool active = b.State == "active";
                Color c = new Color(b.R, b.G, b.B, active ? 0.9f : 0.45f);
                DrawLineSegment(new Vector2(b.Start.X, b.Start.Y), new Vector2(b.End.X, b.End.Y), active ? b.Width * 0.65f : 2.2f, c, -0.13f);
            }

            if (bosses.HasActiveBoss)
            {
                var cols = bosses.Active.GetColliders();
                for (int i = 0; i < cols.Count; i++)
                {
                    var c = cols[i];
                    if (!c.Hittable && !c.Tangible) continue;
                    bool flashed = bosses.GetHitFlash(c.Id) > 0f;
                    Color col = flashed
                        ? Color.white
                        : (c.IsCore
                            ? new Color(bosses.Active.AccentR, bosses.Active.AccentG, bosses.Active.AccentB, 0.95f)
                            : new Color(0.85f, 0.45f, 0.35f, 0.78f));
                    DrawMeshAt(_shieldRingMesh, new Vector3(c.Position.X, c.Position.Y, -0.11f), 0f, c.Radius, col);
                }
            }
        }

        private void DrawEnemyShots(IRenderStateProvider state)
        {
            var ef = state.EnemyFire;
            if (ef == null) return;
            var shots = ef.ActiveShots;
            for (int i = 0; i < shots.Length; i++)
            {
                ref readonly var s = ref shots[i];
                var p = s.Profile;
                Color col = s.Harmless
                    ? new Color(0.55f, 0.65f, 0.75f, 0.45f)
                    : new Color(p?.R ?? 1f, p?.G ?? 0.45f, p?.B ?? 0.23f, 0.95f);
                float rotDeg = (s.Velocity.ToAngle() - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                DrawMeshAt(_projectileMesh, new Vector3(s.Position.X, s.Position.Y, -0.11f), rotDeg, s.Profile?.IsOrb == true ? 1.25f : 1.0f, col);
            }
        }

        private void DrawSlowFields(IRenderStateProvider state)
        {
            var turret = state.Turret;
            if (turret == null) return;
            var fields = turret.SlowFields;
            for (int i = 0; i < fields.Count; i++)
            {
                var sf = fields[i];
                float fade = sf.Duration > 0f ? MathUtil.Clamp(1f - (sf.Age / sf.Duration), 0.1f, 1f) : 1f;
                Color c = new Color(0.30f, 0.75f, 1f, 0.25f * fade);
                DrawMeshAt(_shieldRingMesh, new Vector3(sf.Position.X, sf.Position.Y, -0.03f), 0f, sf.Radius, c);
            }
        }

        private void DrawWeaponEffects(IRenderStateProvider state)
        {
            var turret = state.Turret;
            if (turret != null)
            {
                var beams = turret.BeamSegments;
                for (int i = 0; i < beams.Count; i++)
                {
                    var b = beams[i];
                    float alpha = b.Lifetime > 0f ? MathUtil.Clamp(1f - (b.Age / b.Lifetime), 0f, 1f) : 1f;
                    bool isPlasma = b.Style == "plasma";
                    Color c = isPlasma ? new Color(1f, 0.45f, 0.85f, alpha) : new Color(0.42f, 0.96f, 1f, alpha);
                    DrawLineSegment(new Vector2(b.Origin.X, b.Origin.Y), new Vector2(b.EndPoint.X, b.EndPoint.Y), isPlasma ? 5.5f : 3.0f, c, -0.14f);
                }

                var arcs = turret.ChainArcs;
                for (int i = 0; i < arcs.Count; i++)
                {
                    var a = arcs[i];
                    float alpha = a.Lifetime > 0f ? MathUtil.Clamp(1f - (a.Age / a.Lifetime), 0f, 1f) : 1f;
                    DrawLineSegment(new Vector2(a.Start.X, a.Start.Y), new Vector2(a.End.X, a.End.Y), 2.5f, new Color(0.55f, 0.95f, 1f, alpha), -0.14f);
                }

                var exps = turret.Explosions;
                for (int i = 0; i < exps.Count; i++)
                {
                    var ex = exps[i];
                    float t = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    float r = ex.Radius * (0.4f + 0.6f * t);
                    DrawMeshAt(_shieldRingMesh, new Vector3(ex.Position.X, ex.Position.Y, -0.11f), 0f, r, new Color(1f, 0.62f, 0.25f, 0.8f * (1f - t)));
                }
            }

            var comp = state.Companions;
            if (comp != null)
            {
                var beams = comp.InterceptBeams;
                for (int i = 0; i < beams.Count; i++)
                {
                    var b = beams[i];
                    float alpha = b.Lifetime > 0f ? MathUtil.Clamp(1f - (b.Age / b.Lifetime), 0f, 1f) : 1f;
                    DrawLineSegment(new Vector2(b.Start.X, b.Start.Y), new Vector2(b.End.X, b.End.Y), 2.0f, new Color(0.35f, 1f, 0.72f, alpha), -0.14f);
                }

                var exps = comp.Explosions;
                for (int i = 0; i < exps.Count; i++)
                {
                    var ex = exps[i];
                    float t = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    DrawMeshAt(_shieldRingMesh, new Vector3(ex.Position.X, ex.Position.Y, -0.11f), 0f, ex.Radius * (0.5f + 0.5f * t), new Color(0.45f, 0.95f, 0.78f, 0.75f * (1f - t)));
                }
            }
        }

        private void DrawCompanions(IRenderStateProvider state)
        {
            var comp = state.Companions;
            if (comp == null) return;

            var drones = comp.Drones;
            for (int i = 0; i < drones.Count; i++)
            {
                var d = drones[i];
                if (d.Dead) continue;
                float rotDeg = (d.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                Color col = d.Role == "defense" ? new Color(0.32f, 1f, 0.70f, 0.95f) : new Color(1f, 0.78f, 0.28f, 0.95f);
                DrawMeshAt(_shipMesh, new Vector3(d.Position.X, d.Position.Y, -0.11f), rotDeg, 0.42f, col);
            }

            var decoys = comp.Decoys;
            for (int i = 0; i < decoys.Count; i++)
            {
                var dec = decoys[i];
                if (dec.IsDestroyed) continue;
                float rotDeg = (dec.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                Color col = new Color(0.35f, 0.90f, 1f, 0.48f);
                DrawMeshAt(_shipMesh, new Vector3(dec.Position.X, dec.Position.Y, -0.09f), rotDeg, 1f, col);
                DrawMeshAt(_shieldRingMesh, new Vector3(dec.Position.X, dec.Position.Y, -0.07f), 0f, dec.Radius * 1.15f, new Color(0.35f, 0.90f, 1f, 0.30f));
            }
        }

        private void DrawProjectiles(IRenderStateProvider state)
        {
            var projectiles = state.ActiveProjectiles;
            Span<Vec2> offsets = stackalloc Vec2[4];
            Color projColor = new Color(0.35f, 0.92f, 1.0f, 0.95f);
            Color rocketColor = new Color(1.0f, 0.65f, 0.25f, 0.95f);
            Color mineArmedColor = new Color(1.0f, 0.32f, 0.32f, 0.95f);
            Color mineArmingColor = new Color(0.85f, 0.78f, 0.32f, 0.85f);

            for (int i = 0; i < projectiles.Length; i++)
            {
                ref readonly ProjectileState pr = ref projectiles[i];
                float rotDeg = ((pr.Homing && pr.LaunchPhase > 0 ? pr.FacingAngle : pr.Angle) - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                int count = state.Arena.GetBoundaryOffsets(pr.Position, pr.Radius + 6f, offsets);
                for (int k = 0; k < count; k++)
                {
                    Vec2 p = pr.Position + offsets[k];
                    if (pr.FireMode == WeaponFireMode.Mine)
                    {
                        bool armed = pr.Age >= pr.MineArmDelay;
                        Color mc = armed ? mineArmedColor : mineArmingColor;
                        float a = pr.MineSpinAngle;
                        Vector2 d1 = new Vector2(MathF.Cos(a), MathF.Sin(a)) * pr.Radius;
                        Vector2 d2 = new Vector2(-MathF.Sin(a), MathF.Cos(a)) * pr.Radius;
                        Vector2 c = new Vector2(p.X, p.Y);
                        DrawLineSegment(c - d1, c + d1, 2.5f, mc, -0.12f);
                        DrawLineSegment(c - d2, c + d2, 2.5f, mc, -0.12f);
                    }
                    else if (pr.FireMode == WeaponFireMode.Rocket)
                    {
                        DrawMeshAt(_projectileMesh, new Vector3(p.X, p.Y, -0.12f), rotDeg, 1.45f, rocketColor);
                    }
                    else
                    {
                        float s = pr.Style == "railgun" ? 1.85f : 1.0f;
                        DrawMeshAt(_projectileMesh, new Vector3(p.X, p.Y, -0.12f), rotDeg, s, projColor);
                    }
                }
            }
        }

        private void DrawLineSegment(Vector2 a, Vector2 b, float thickness, Color color, float z)
        {
            Vector2 delta = b - a;
            float len = delta.magnitude;
            if (len <= 1e-4f) return;

            Vector2 mid = (a + b) * 0.5f;
            float angleDeg = Mathf.Atan2(delta.y, delta.x) * Mathf.Rad2Deg;
            Matrix4x4 matrix = Matrix4x4.TRS(
                new Vector3(mid.x, mid.y, z),
                Quaternion.Euler(0f, 0f, angleDeg),
                new Vector3(len, thickness, 1f));

            _mpb.SetColor(ColorPropId, color);
            _mpb.SetColor(BaseColorPropId, color);
            Graphics.DrawMesh(_quadMesh, matrix, _unlitMat, 0, null, 0, _mpb);
        }

        private void DrawMeshAt(Mesh mesh, Vector3 pos, float zDeg, float scale, Color color)
        {
            Matrix4x4 matrix = Matrix4x4.TRS(
                pos,
                Quaternion.Euler(0f, 0f, zDeg),
                new Vector3(scale, scale, 1f));

            _mpb.SetColor(ColorPropId, color);
            _mpb.SetColor(BaseColorPropId, color);
            Graphics.DrawMesh(mesh, matrix, _unlitMat, 0, null, 0, _mpb);
        }

        private void OnGUI()
        {
            if (_state?.Ship == null) return;
            ShipState s = _state.Ship;

            GUIStyle boxStyle = GUI.skin.box;
            boxStyle.alignment = TextAnchor.UpperLeft;
            boxStyle.fontSize = 13;

            string status = s.IsDestroyed ? "DESTROYED" : (s.OverdriveActive ? "OVERDRIVE" : (s.Boosting ? "BOOST" : "NOMINAL"));
            int droneCount = _state.Companions?.Drones.Count ?? 0;
            int decoyCount = _state.Companions?.Decoys.Count ?? 0;
            float chargePct = (_state.Turret?.ActiveChargeRatio ?? 0f) * 100f;
            int ammoCur = _state.Turret?.ActiveAmmoCount ?? 0;
            int ammoMax = _state.Turret?.ActiveAmmoMax ?? 0;
            string ammoStr = ammoMax > 0 ? $" | Ammo: {ammoCur}/{ammoMax}" : string.Empty;
            string chargeStr = chargePct > 1f ? $" | Charge: {chargePct:0}%" : string.Empty;

            string feverStr = (_state.Gladiator?.FeverActive ?? false) ? "  |  FEVER x2!" : string.Empty;
            string bossStr = (_state.Bosses?.HasActiveBoss ?? false)
                ? $"\nBOSS: {_state.Bosses.Active.GetHudState().Name}  ({(_state.Bosses.Active.GetHudState().Hp):0}/{(_state.Bosses.Active.GetHudState().MaxHp):0})  [{_state.Bosses.Active.GetHudState().StateLabel}]"
                : string.Empty;

            string text =
                $"SPACE GLADIATOR [Phase 3 Combat & Bosses]  |  Stage: {_state.Stage?.Level ?? 1}-{(((_state.Stage?.Number ?? 1) - 1) % 3) + 1}  Wave: {_state.Enemies?.CurrentWave ?? 0}/{_state.Stage?.TotalWaves ?? 6}  |  Score: {_state.Gladiator?.Total ?? 0}{feverStr}\n" +
                $"Status: {status}   Speed: {Units.FormatKmPerSec(s.Speed)}   Enemies: {_state.Enemies?.Items.Count ?? 0}   E.Shots: {(_state.EnemyFire != null ? _state.EnemyFire.ShotCount : 0)}   Drones: {droneCount}\n" +
                $"Shield: {s.Shield:0}/{s.MaxShield:0}   Armor: {s.Armor:0}/{s.MaxArmor:0}   Hull: {s.Hull}/{s.MaxHull}   Battery: {Units.FormatEnergy(s.Battery)} / {Units.FormatEnergy(s.MaxBattery)}\n" +
                $"Shots: {_state.Turret?.ShotsFired ?? 0}   Active Proj: {_state.ActiveProjectiles.Length}{ammoStr}{chargeStr}{bossStr}\n" +
                $"WASD Move | Space Boost | LMB/RMB Fire | 1-6 Presets | F1 Wave | F2-F4 Bosses | F5 ClearStage | R Reset";

            GUI.Box(new Rect(14f, 14f, 750f, bossStr.Length > 0 ? 126f : 108f), text);
        }

        private void EnsureResources()
        {
            if (_mpb == null) _mpb = new MaterialPropertyBlock();

            if (_unlitMat == null)
            {
                Shader shader = Shader.Find("Universal Render Pipeline/2D/Sprite-Unlit-Default")
                    ?? Shader.Find("Sprites/Default")
                    ?? Shader.Find("Unlit/Color");
                if (shader != null)
                {
                    _unlitMat = new Material(shader) { hideFlags = HideFlags.HideAndDontSave };
                }
            }

            if (_shipMesh == null) _shipMesh = BuildShipChevronMesh();
            if (_flameMesh == null) _flameMesh = BuildFlameMesh();
            if (_shieldRingMesh == null) _shieldRingMesh = BuildRingMesh(1f, 0.94f, 40);
            if (_quadMesh == null) _quadMesh = BuildUnitQuadMesh();
            if (_projectileMesh == null) _projectileMesh = BuildProjectileMesh();
        }

        private static Mesh BuildShipChevronMesh()
        {
            var mesh = new Mesh { name = "SG_DebugShip", hideFlags = HideFlags.HideAndDontSave };
            mesh.vertices = new[]
            {
                new Vector3(0f, 22f, 0f),
                new Vector3(16f, -15f, 0f),
                new Vector3(0f, -8f, 0f),
                new Vector3(-16f, -15f, 0f)
            };
            mesh.triangles = new[] { 0, 1, 2, 0, 2, 3 };
            mesh.RecalculateBounds();
            return mesh;
        }

        private static Mesh BuildFlameMesh()
        {
            var mesh = new Mesh { name = "SG_DebugFlame", hideFlags = HideFlags.HideAndDontSave };
            mesh.vertices = new[]
            {
                new Vector3(-6f, -11f, 0f),
                new Vector3(6f, -11f, 0f),
                new Vector3(0f, -26f, 0f)
            };
            mesh.triangles = new[] { 0, 1, 2 };
            mesh.RecalculateBounds();
            return mesh;
        }

        private static Mesh BuildProjectileMesh()
        {
            var mesh = new Mesh { name = "SG_DebugProjectile", hideFlags = HideFlags.HideAndDontSave };
            mesh.vertices = new[]
            {
                new Vector3(0f, 8f, 0f),
                new Vector3(2.8f, -5f, 0f),
                new Vector3(-2.8f, -5f, 0f)
            };
            mesh.triangles = new[] { 0, 1, 2 };
            mesh.RecalculateBounds();
            return mesh;
        }

        private static Mesh BuildUnitQuadMesh()
        {
            var mesh = new Mesh { name = "SG_DebugQuad", hideFlags = HideFlags.HideAndDontSave };
            mesh.vertices = new[]
            {
                new Vector3(-0.5f, -0.5f, 0f),
                new Vector3(0.5f, -0.5f, 0f),
                new Vector3(0.5f, 0.5f, 0f),
                new Vector3(-0.5f, 0.5f, 0f)
            };
            mesh.triangles = new[] { 0, 2, 1, 0, 3, 2 };
            mesh.RecalculateBounds();
            return mesh;
        }

        private static Mesh BuildRingMesh(float outerR, float innerR, int segments)
        {
            var mesh = new Mesh { name = "SG_DebugRing", hideFlags = HideFlags.HideAndDontSave };
            var verts = new Vector3[segments * 2];
            var tris = new int[segments * 6];
            for (int i = 0; i < segments; i++)
            {
                float a = (i / (float)segments) * MathUtil.Tau;
                float c = MathF.Cos(a);
                float s = MathF.Sin(a);
                verts[i * 2] = new Vector3(c * innerR, s * innerR, 0f);
                verts[i * 2 + 1] = new Vector3(c * outerR, s * outerR, 0f);

                int next = (i + 1) % segments;
                int v0 = i * 2;
                int v1 = i * 2 + 1;
                int v2 = next * 2 + 1;
                int v3 = next * 2;
                int t = i * 6;
                tris[t] = v0;
                tris[t + 1] = v1;
                tris[t + 2] = v2;
                tris[t + 3] = v0;
                tris[t + 4] = v2;
                tris[t + 5] = v3;
            }
            mesh.vertices = verts;
            mesh.triangles = tris;
            mesh.RecalculateBounds();
            return mesh;
        }

        private static void DestroyMesh(ref Mesh mesh)
        {
            if (mesh != null)
            {
                DestroyImmediate(mesh);
                mesh = null;
            }
        }
    }
}
