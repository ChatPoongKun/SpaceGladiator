using System;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Full production URP 2D vector renderer consuming IRenderStateProvider.
    /// Combines StarfieldBackgroundRenderer, ProceduralMeshCache, DynamicGeometryBatcher,
    /// and CombatFeedbackController to render arenas, toroidal wrapped copies, player chassis/widgets,
    /// all weapon VFX (beams, jagged arcs, slow fields, explosions), drones/decoys, 4 enemy types,
    /// all 3 multi-part bosses, enemy shots, warp gates, stage-clear shutters, and hyperspace streaks.
    /// </summary>
    public sealed class BattleSceneRenderer : MonoBehaviour
    {
        private static readonly int ColorPropId = Shader.PropertyToID("_Color");
        private static readonly int SrcBlendPropId = Shader.PropertyToID("_SrcBlend");
        private static readonly int DstBlendPropId = Shader.PropertyToID("_DstBlend");
        private static readonly int GlobalSimTimePropId = Shader.PropertyToID("_SG_SimTime");

        private Material _alphaMeshMat;
        private Material _additiveMeshMat;
        private MaterialPropertyBlock _mpb;
        private ProceduralMeshCache _meshCache;
        private DynamicGeometryBatcher _batcher;
        private StarfieldBackgroundRenderer _starfield;
        private CombatFeedbackController _feedback;
        private bool _resourcesReady;

        public StarfieldBackgroundRenderer Starfield => _starfield;
        public CombatFeedbackController Feedback => _feedback;

        private void OnEnable()
        {
            EnsureResources();
        }

        private void OnDisable()
        {
            DisposeResources();
        }

        public void EnsureResources()
        {
            if (_resourcesReady) return;
            _resourcesReady = true;

            _mpb = new MaterialPropertyBlock();
            _meshCache = new ProceduralMeshCache();
            _batcher = new DynamicGeometryBatcher();
            _starfield = new StarfieldBackgroundRenderer();
            _feedback = new CombatFeedbackController();

            Shader vectorShader = Shader.Find("SpaceGladiator/VectorUnlit")
                                  ?? Shader.Find("Universal Render Pipeline/Unlit")
                                  ?? Shader.Find("Sprites/Default");
            if (vectorShader != null)
            {
                _alphaMeshMat = new Material(vectorShader);
                _alphaMeshMat.SetFloat(SrcBlendPropId, (float)UnityEngine.Rendering.BlendMode.SrcAlpha);
                _alphaMeshMat.SetFloat(DstBlendPropId, (float)UnityEngine.Rendering.BlendMode.OneMinusSrcAlpha);

                _additiveMeshMat = new Material(vectorShader);
                _additiveMeshMat.SetFloat(SrcBlendPropId, (float)UnityEngine.Rendering.BlendMode.SrcAlpha);
                _additiveMeshMat.SetFloat(DstBlendPropId, (float)UnityEngine.Rendering.BlendMode.One);
            }
        }

        private void DisposeResources()
        {
            if (!_resourcesReady) return;
            _resourcesReady = false;

            _meshCache?.Dispose();
            _meshCache = null;
            _batcher?.Dispose();
            _batcher = null;
            _starfield?.Dispose();
            _starfield = null;

            if (_alphaMeshMat != null) DestroyImmediate(_alphaMeshMat);
            _alphaMeshMat = null;
            if (_additiveMeshMat != null) DestroyImmediate(_additiveMeshMat);
            _additiveMeshMat = null;
        }

        public void UpdateVisuals(float realDt, IRenderStateProvider state, bool isTitleScreen = false)
        {
            if (state == null) return;
            EnsureResources();

            int level = state.Stage != null ? state.Stage.Level : 1;
            _starfield.SetMode(level, isTitleScreen);

            float vx = state.Ship != null ? state.Ship.Velocity.X : 0f;
            float vy = state.Ship != null ? state.Ship.Velocity.Y : 0f;
            bool boosting = state.Ship != null && (state.Ship.Boosting || state.Ship.BoostLevel > 0f);
            _starfield.Update(realDt, vx, vy, state.ArenaWidth, state.ArenaHeight, boosting);
        }

        public void Render(IRenderStateProvider state, Camera targetCamera = null)
        {
            if (state == null) return;
            EnsureResources();
            if (_alphaMeshMat == null || _additiveMeshMat == null) return;

            Shader.SetGlobalFloat(GlobalSimTimePropId, state.ElapsedTime);
            _batcher.BeginFrame();

            Camera cam = targetCamera != null ? targetCamera : Camera.main;
            Vector2 camCenter = new Vector2(state.CameraCenter.X, state.CameraCenter.Y);
            float viewH = cam != null && cam.orthographic ? cam.orthographicSize * 2f : state.ArenaHeight;
            float aspect = cam != null && cam.aspect > 0.01f ? cam.aspect : (16f / 9f);
            float viewW = viewH * aspect;

            float shipVx = state.Ship != null ? state.Ship.Velocity.X : 0f;
            float shipVy = state.Ship != null ? state.Ship.Velocity.Y : 0f;
            float warpFactor = state.Transition != null ? state.Transition.WarpSpeedFactorValue : 0f;
            bool boosting = state.Ship != null && (state.Ship.Boosting || state.Ship.BoostLevel > 0f);

            _starfield.Render(_batcher, camCenter, viewW, viewH, shipVx, shipVy, warpFactor, boosting);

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
            DrawTransitionEffects(state, camCenter, viewW, viewH);

            _batcher.Flush(_alphaMeshMat, _additiveMeshMat, gameObject.layer);
        }

        private void DrawArenaBounds(IRenderStateProvider state)
        {
            float w = state.ArenaWidth;
            float h = state.ArenaHeight;
            bool boss = state.ArenaScale > 1.01f;
            Color borderCol = boss ? new Color(0.32f, 0.78f, 0.92f, 0.45f) : new Color(0.24f, 0.48f, 0.72f, 0.32f);
            float lineW = boss ? 2.2f : 1.3f;

            _batcher.AddLine(new Vector2(0f, 0f), new Vector2(w, 0f), lineW, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(w, 0f), new Vector2(w, h), lineW, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(w, h), new Vector2(0f, h), lineW, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(0f, h), new Vector2(0f, 0f), lineW, borderCol, false, 0.1f);

            float br = 30f;
            Color cornerCol = boss ? new Color(1.0f, 0.62f, 0.28f, 0.75f) : new Color(0.40f, 0.86f, 1.0f, 0.60f);
            _batcher.AddLine(new Vector2(0f, br), Vector2.zero, 2.4f, cornerCol, true, 0.08f);
            _batcher.AddLine(Vector2.zero, new Vector2(br, 0f), 2.4f, cornerCol, true, 0.08f);
            _batcher.AddLine(new Vector2(w - br, 0f), new Vector2(w, 0f), 2.4f, cornerCol, true, 0.08f);
            _batcher.AddLine(new Vector2(w, 0f), new Vector2(w, br), 2.4f, cornerCol, true, 0.08f);
            _batcher.AddLine(new Vector2(0f, h - br), new Vector2(0f, h), 2.4f, cornerCol, true, 0.08f);
            _batcher.AddLine(new Vector2(0f, h), new Vector2(br, h), 2.4f, cornerCol, true, 0.08f);
            _batcher.AddLine(new Vector2(w - br, h), new Vector2(w, h), 2.4f, cornerCol, true, 0.08f);
            _batcher.AddLine(new Vector2(w, h), new Vector2(w, h - br), 2.4f, cornerCol, true, 0.08f);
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
                    float r = ShipConstants.Radius * (1f + ship.DestructionAge * 2.8f);
                    _batcher.AddRing(ToV2(ship.Position), r, 4.5f, 36, new Color(1f, 0.45f, 0.25f, alpha), true, -0.20f);
                }
                return;
            }

            float blinkAlpha = 1f;
            if (ship.IsInvulnerable)
            {
                float elapsed = MathF.Max(0f, ship.InvulnDuration - ship.InvulnTimer);
                int cycle = (int)MathF.Floor((elapsed + 1e-6f) / ShipConstants.InvulnBlinkInterval) % 2;
                blinkAlpha = cycle == 0 ? 1f : 0.26f;
            }

            if (ship.PhaseShiftActive)
            {
                blinkAlpha *= 0.48f;
            }

            Mesh chassisMesh = _meshCache.GetChassisMesh(ship.ChassisId);
            float shipRotDeg = (ship.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;

            Span<Vec2> offsets = stackalloc Vec2[4];
            int count = state.Arena.GetBoundaryOffsets(ship.Position, ship.HitRadius + 24f, offsets);

            Color hullCol = ship.OverdriveActive
                ? new Color(1f, 0.48f, 0.25f, blinkAlpha)
                : (_feedback.HullFlashAlpha > 0.05f
                    ? Color.Lerp(new Color(0.86f, 0.95f, 1f, blinkAlpha), new Color(1f, 0.25f, 0.25f, blinkAlpha), _feedback.HullFlashAlpha * 1.5f)
                    : new Color(0.86f, 0.95f, 1f, blinkAlpha));

            for (int i = 0; i < count; i++)
            {
                Vec2 p = ship.Position + offsets[i];
                Vector2 pv = ToV2(p);

                if (ship.Accelerating || ship.BoostLevel > 0f)
                {
                    float flameScale = ship.BoostLevel > 0f ? 1.70f : 1.0f;
                    Color flameCol = ship.BoostLevel > 0f
                        ? new Color(0.32f, 0.85f, 1f, 0.90f * blinkAlpha)
                        : new Color(1f, 0.65f, 0.25f, 0.85f * blinkAlpha);
                    DrawMeshAt(_meshCache.FlameMesh, new Vector3(p.X, p.Y, -0.05f), shipRotDeg, flameScale, flameCol, true);
                }

                DrawMeshAt(chassisMesh, new Vector3(p.X, p.Y, -0.10f), shipRotDeg, 1f, hullCol, false);

                if (ship.HasShield)
                {
                    float shieldFrac = ship.MaxShield > 0f ? MathUtil.Clamp(ship.Shield / ship.MaxShield, 0f, 1f) : 0f;
                    Color shieldCol = _feedback.LowShieldWarning
                        ? new Color(1f, 0.32f, 0.32f, (0.35f + 0.30f * Mathf.Sin(state.ElapsedTime * 16f)) * blinkAlpha)
                        : new Color(0.28f, 0.78f, 1f, (0.28f + 0.42f * shieldFrac) * blinkAlpha);
                    _batcher.AddRing(pv, ship.HitRadius, 2.2f, 36, shieldCol, true, -0.08f);
                }
                else if (_feedback.LowArmorWarning)
                {
                    Color warnCol = new Color(1f, 0.48f, 0.18f, (0.30f + 0.25f * Mathf.Sin(state.ElapsedTime * 12f)) * blinkAlpha);
                    _batcher.AddRing(pv, ship.HitRadius + 3f, 2.0f, 28, warnCol, true, -0.08f);
                }

                if (ship.DirectionalBarrierActive)
                {
                    float r = ship.HitRadius + 10f;
                    float a0 = ship.DirectionalBarrierAngle - ship.DirectionalBarrierHalfAngleRad;
                    float a1 = ship.DirectionalBarrierAngle + ship.DirectionalBarrierHalfAngleRad;
                    _batcher.AddArc(pv, r, a0, a1, 3.8f, 12, new Color(0.35f, 0.92f, 1f, 0.92f * blinkAlpha), true, -0.14f);
                }

                if (state.Turret != null)
                {
                    Vec2 aimDir = Vec2.FromAngle(state.Turret.Angle);
                    Vec2 muzzle = p + aimDir * TurretState.MuzzleLength;
                    Color barrelCol = state.Turret.LowBatteryFlashTimer > 0f
                        ? new Color(1f, 0.30f, 0.30f, blinkAlpha)
                        : new Color(0.45f, 0.92f, 1f, 0.95f * blinkAlpha);
                    _batcher.AddLine(pv, ToV2(muzzle), 3.2f, barrelCol, true, -0.15f);

                    if (i == 0)
                    {
                        Vec2 aimEnd = muzzle + aimDir * 150f;
                        _batcher.AddLine(ToV2(muzzle), ToV2(aimEnd), 1.0f, new Color(0.45f, 0.92f, 1f, 0.20f), true, -0.04f);
                    }
                }
            }
        }

        private void DrawWarpGates(IRenderStateProvider state)
        {
            StageTransitionState tr = state.Transition;
            if (tr == null || !tr.GatesActive) return;

            for (int i = 0; i < tr.Gates.Count; i++)
            {
                var g = tr.Gates[i];
                Color c = new Color(g.Reward.R, g.Reward.G, g.Reward.B, 0.92f);
                bool horiz = g.Edge == "top" || g.Edge == "bottom";
                float hw = g.Width * 0.5f;
                Vector2 a = horiz ? new Vector2(g.Position.X - hw, g.Position.Y) : new Vector2(g.Position.X, g.Position.Y - hw);
                Vector2 b = horiz ? new Vector2(g.Position.X + hw, g.Position.Y) : new Vector2(g.Position.X, g.Position.Y + hw);
                _batcher.AddLine(a, b, 6.0f, c, true, -0.09f);
                _batcher.AddLine(a, b, 2.0f, Color.white, true, -0.10f);
            }
        }

        private void DrawSlowFields(IRenderStateProvider state)
        {
            TurretState turret = state.Turret;
            if (turret == null) return;
            for (int i = 0; i < turret.SlowFields.Count; i++)
            {
                var sf = turret.SlowFields[i];
                float fade = sf.Duration > 0f ? MathUtil.Clamp(1f - (sf.Age / sf.Duration), 0.1f, 1f) : 1f;
                Color fill = new Color(0.24f, 0.68f, 1f, 0.10f * fade);
                Color ring = new Color(0.35f, 0.85f, 1f, 0.48f * fade);
                _batcher.AddFilledCircle(ToV2(sf.Position), sf.Radius, 28, fill, false, -0.02f);
                _batcher.AddRing(ToV2(sf.Position), sf.Radius, 2.0f, 32, ring, true, -0.03f);
            }
        }

        private void DrawEnemies(IRenderStateProvider state)
        {
            EnemySystem enemies = state.Enemies;
            if (enemies == null) return;

            var items = enemies.Items;
            for (int i = 0; i < items.Count; i++)
            {
                EnemyState e = items[i];
                if (e.Dead) continue;

                EnemySystem.GetDeathColor(e.Kind, out float r, out float g, out float b);
                Color col = e.HitFlash > 0f ? Color.white : new Color(r, g, b, e.Phase == "warping" ? 0.35f : 0.94f);

                if (e.Phase == "warping")
                {
                    _batcher.AddRing(ToV2(e.Position), e.Radius * 1.45f, 2.5f, 24, col, true, -0.08f);
                    continue;
                }

                Mesh enemyMesh = _meshCache.GetEnemyMesh(e.Kind, enemies);
                float rotDeg = (e.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                DrawMeshAt(enemyMesh, new Vector3(e.Position.X, e.Position.Y, -0.10f), rotDeg, 1f, col, false);

                if (e.HasTelegraph)
                {
                    Vec2 d = Vec2.FromAngle(e.Telegraph.Angle);
                    Vector2 p0 = ToV2(e.Position);
                    Vector2 p1 = p0 + new Vector2(d.X, d.Y) * (120f + 190f * e.Telegraph.Progress);
                    Color telCol = e.Telegraph.Locked
                        ? new Color(1f, 0.25f, 0.38f, 0.85f)
                        : new Color(1f, 0.45f, 0.35f, 0.45f);
                    _batcher.AddLine(p0, p1, e.Telegraph.Locked ? 2.6f : 1.3f, telCol, true, -0.06f);
                }
            }

            var bursts = enemies.DeathBursts;
            for (int i = 0; i < bursts.Count; i++)
            {
                var db = bursts[i];
                float t = db.Duration > 0f ? MathUtil.Clamp(db.Age / db.Duration, 0f, 1f) : 0f;
                float radius = db.MaxRadius * (0.35f + 0.65f * t);
                _batcher.AddRing(ToV2(db.Position), radius, 3.2f * (1f - t * 0.6f), 28, new Color(db.R, db.G, db.B, 0.88f * (1f - t)), true, -0.09f);
            }

            var particles = enemies.DeathParticles;
            for (int i = 0; i < particles.Count; i++)
            {
                var dp = particles[i];
                float t = dp.Lifetime > 0f ? MathUtil.Clamp(dp.Age / dp.Lifetime, 0f, 1f) : 0f;
                Color pc = new Color(dp.R, dp.G, dp.B, 0.90f * (1f - t));
                if (dp.IsShard)
                {
                    Vector2 p = ToV2(dp.Position);
                    Vector2 dir = new Vector2(MathF.Cos(dp.Angle), MathF.Sin(dp.Angle)) * dp.Size;
                    _batcher.AddLine(p - dir, p + dir, 2.0f, pc, true, -0.09f);
                }
                else
                {
                    _batcher.AddFilledCircle(ToV2(dp.Position), dp.Size * 0.65f, 8, pc, true, -0.09f);
                }
            }
        }

        private void DrawBoss(IRenderStateProvider state)
        {
            BossSystem bosses = state.Bosses;
            if (bosses == null) return;

            for (int i = 0; i < bosses.Portals.Count; i++)
            {
                var p = bosses.Portals[i];
                Vector2 pos = ToV2(p.Position);
                _batcher.AddRing(pos, p.Radius * p.Open, 4.0f, 32, new Color(p.R, p.G, p.B, 0.88f), true, -0.07f);
                _batcher.AddFilledCircle(pos, p.Radius * 0.45f * p.Open, 20, new Color(p.CoreR, p.CoreG, p.CoreB, 0.55f), true, -0.06f);
            }

            for (int i = 0; i < bosses.Beams.Count; i++)
            {
                var b = bosses.Beams[i];
                bool active = b.State == "active";
                Color c = new Color(b.R, b.G, b.B, active ? 0.90f : 0.40f);
                Vector2 s = ToV2(b.Start);
                Vector2 e = ToV2(b.End);
                _batcher.AddLine(s, e, active ? b.Width * 0.68f : 2.2f, c, true, -0.13f);
                if (active)
                {
                    _batcher.AddLine(s, e, b.Width * 0.25f, new Color(1f, 1f, 1f, 0.85f), true, -0.14f);
                }
            }

            if (!bosses.HasActiveBoss) return;
            IBossEntity activeBoss = bosses.Active;

            if (activeBoss is BossDreadnought dread)
            {
                float hullRot = (dread.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                bool coreFlash = bosses.GetHitFlash("core") > 0f;
                Color hullCol = coreFlash ? Color.white : new Color(0.24f, 0.28f, 0.36f, 0.95f);
                DrawMeshAt(_meshCache.DreadnoughtHullMesh, new Vector3(dread.Position.X, dread.Position.Y, -0.10f), hullRot, 1f, hullCol, false);

                Color coreCol = coreFlash ? Color.white : new Color(dread.AccentR, dread.AccentG, dread.AccentB, 0.95f);
                DrawMeshAt(_meshCache.HexMesh, new Vector3(dread.Position.X, dread.Position.Y, -0.11f), hullRot, dread.CoreRadius, coreCol, true);

                for (int i = 0; i < dread.Parts.Count; i++)
                {
                    var part = dread.Parts[i];
                    if (part.Destroyed) continue;
                    bool flash = bosses.GetHitFlash(part.Id) > 0f;
                    Color pc = flash ? Color.white : new Color(0.95f, 0.52f, 0.26f, 0.92f);
                    _batcher.AddFilledCircle(ToV2(part.Position), part.Radius * 0.72f, 14, new Color(pc.r, pc.g, pc.b, 0.35f), false, -0.11f);
                    _batcher.AddRing(ToV2(part.Position), part.Radius, 3.0f, 20, pc, true, -0.11f);
                }
            }
            else if (activeBoss is BossOuroboros worm)
            {
                Vector2? prevSeg = null;
                for (int i = worm.Segments.Count - 1; i >= 0; i--)
                {
                    var seg = worm.Segments[i];
                    if (!seg.Visible) { prevSeg = null; continue; }
                    Vector2 pos = ToV2(seg.Position);
                    if (prevSeg.HasValue)
                    {
                        _batcher.AddLine(pos, prevSeg.Value, seg.Radius * 0.55f, new Color(0.45f, 0.22f, 0.72f, 0.55f), false, -0.10f);
                    }
                    prevSeg = pos;

                    bool flash = bosses.GetHitFlash(seg.Index == 0 ? "head" : $"node_{seg.NodeIndex}") > 0f;
                    Color sc = flash
                        ? Color.white
                        : (seg.Index == 0
                            ? new Color(0.88f, 0.45f, 1.0f, 0.96f)
                            : (seg.IsNode && !seg.NodeBroken
                                ? new Color(0.35f, 0.95f, 1f, 0.96f)
                                : new Color(0.62f, 0.32f, 0.90f, 0.85f)));
                    _batcher.AddRing(pos, seg.Radius, seg.IsNode ? 3.5f : 2.2f, 20, sc, true, -0.11f);
                    _batcher.AddFilledCircle(pos, seg.Radius * 0.45f, 14, new Color(sc.r, sc.g, sc.b, 0.30f), false, -0.10f);
                }
            }
            else if (activeBoss is BossCitadel citadel)
            {
                bool coreFlash = bosses.GetHitFlash("core") > 0f;
                Color coreCol = coreFlash ? Color.white : new Color(citadel.AccentR, citadel.AccentG, citadel.AccentB, 0.95f);
                _batcher.AddRing(ToV2(citadel.CorePosition), citadel.CoreRadius, 4.0f, 24, coreCol, true, -0.12f);
                DrawMeshAt(_meshCache.HexMesh, new Vector3(citadel.CorePosition.X, citadel.CorePosition.Y, -0.11f), state.ElapsedTime * 45f, citadel.CoreRadius * 0.65f, coreCol, true);

                for (int i = 0; i < citadel.Sectors.Count; i++)
                {
                    var sec = citadel.Sectors[i];
                    bool overloaded = sec.OverloadTimer > 0f;
                    Color sc = overloaded ? new Color(1f, 0.42f, 0.35f, 0.85f) : new Color(0.28f, 0.92f, 0.78f, 0.90f);
                    _batcher.AddRing(ToV2(sec.Position), 38f, 3.2f, 18, sc, true, -0.11f);
                    _batcher.AddLine(ToV2(citadel.CorePosition), ToV2(sec.Position), 1.6f, new Color(sc.r, sc.g, sc.b, 0.28f), true, -0.09f);
                }
            }
            else
            {
                var cols = activeBoss.GetColliders();
                for (int i = 0; i < cols.Count; i++)
                {
                    var c = cols[i];
                    if (!c.Hittable && !c.Tangible) continue;
                    Color col = bosses.GetHitFlash(c.Id) > 0f
                        ? Color.white
                        : new Color(activeBoss.AccentR, activeBoss.AccentG, activeBoss.AccentB, 0.9f);
                    _batcher.AddRing(ToV2(c.Position), c.Radius, 3.0f, 24, col, true, -0.11f);
                }
            }
        }

        private void DrawWeaponEffects(IRenderStateProvider state)
        {
            TurretState turret = state.Turret;
            if (turret != null)
            {
                for (int i = 0; i < turret.BeamSegments.Count; i++)
                {
                    var b = turret.BeamSegments[i];
                    float alpha = b.Lifetime > 0f ? MathUtil.Clamp(1f - (b.Age / b.Lifetime), 0f, 1f) : 1f;
                    bool isPlasma = b.Style == "plasma";
                    Color c = isPlasma ? new Color(1f, 0.45f, 0.85f, alpha) : new Color(0.42f, 0.96f, 1f, alpha);
                    _batcher.AddLine(ToV2(b.Origin), ToV2(b.EndPoint), isPlasma ? 5.8f : 3.2f, c, true, -0.14f);
                    _batcher.AddLine(ToV2(b.Origin), ToV2(b.EndPoint), 1.5f, new Color(1f, 1f, 1f, alpha * 0.85f), true, -0.15f);
                }

                for (int i = 0; i < turret.ChainArcs.Count; i++)
                {
                    var a = turret.ChainArcs[i];
                    float alpha = a.Lifetime > 0f ? MathUtil.Clamp(1f - (a.Age / a.Lifetime), 0f, 1f) : 1f;
                    _batcher.AddJaggedArc(ToV2(a.Start), ToV2(a.End), 6, 11f, (uint)(i * 7919 + state.TickCount), 2.4f, new Color(0.45f, 0.95f, 1f, alpha), true, -0.14f);
                }

                for (int i = 0; i < turret.Explosions.Count; i++)
                {
                    var ex = turret.Explosions[i];
                    float t = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    float r = ex.Radius * (0.4f + 0.6f * t);
                    _batcher.AddRing(ToV2(ex.Position), r, 3.6f * (1f - t * 0.5f), 28, new Color(1f, 0.62f, 0.25f, 0.85f * (1f - t)), true, -0.11f);
                }
            }

            CompanionSystem comp = state.Companions;
            if (comp != null)
            {
                for (int i = 0; i < comp.InterceptBeams.Count; i++)
                {
                    var b = comp.InterceptBeams[i];
                    float alpha = b.Lifetime > 0f ? MathUtil.Clamp(1f - (b.Age / b.Lifetime), 0f, 1f) : 1f;
                    _batcher.AddLine(ToV2(b.Start), ToV2(b.End), 2.2f, new Color(0.35f, 1f, 0.72f, alpha), true, -0.14f);
                }

                for (int i = 0; i < comp.Explosions.Count; i++)
                {
                    var ex = comp.Explosions[i];
                    float t = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    _batcher.AddRing(ToV2(ex.Position), ex.Radius * (0.5f + 0.5f * t), 2.8f, 24, new Color(0.45f, 0.95f, 0.78f, 0.78f * (1f - t)), true, -0.11f);
                }
            }
        }

        private void DrawCompanions(IRenderStateProvider state)
        {
            CompanionSystem comp = state.Companions;
            if (comp == null) return;

            for (int i = 0; i < comp.Drones.Count; i++)
            {
                var d = comp.Drones[i];
                if (d.Dead) continue;
                float rotDeg = (d.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                Color col = d.Role == "defense" ? new Color(0.32f, 1f, 0.70f, 0.95f) : new Color(1f, 0.78f, 0.28f, 0.95f);
                DrawMeshAt(_meshCache.DroneMesh, new Vector3(d.Position.X, d.Position.Y, -0.11f), rotDeg, 1f, col, false);
            }

            Mesh playerMesh = _meshCache.GetChassisMesh(state.Ship?.ChassisId ?? "striker");
            for (int i = 0; i < comp.Decoys.Count; i++)
            {
                var dec = comp.Decoys[i];
                if (dec.IsDestroyed) continue;
                float rotDeg = (dec.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                Color col = new Color(0.35f, 0.90f, 1f, 0.45f);
                DrawMeshAt(playerMesh, new Vector3(dec.Position.X, dec.Position.Y, -0.09f), rotDeg, 1f, col, true);
                _batcher.AddRing(ToV2(dec.Position), dec.Radius * 1.15f, 1.8f, 24, new Color(0.35f, 0.90f, 1f, 0.35f), true, -0.07f);
            }
        }

        private void DrawEnemyShots(IRenderStateProvider state)
        {
            EnemyFireSystem ef = state.EnemyFire;
            if (ef == null) return;
            var shots = ef.ActiveShots;
            for (int i = 0; i < shots.Length; i++)
            {
                ref readonly var s = ref shots[i];
                var p = s.Profile;
                Color col = s.Harmless
                    ? new Color(0.55f, 0.65f, 0.75f, 0.45f)
                    : new Color(p?.R ?? 1f, p?.G ?? 0.45f, p?.B ?? 0.23f, 0.95f);
                if (p != null && p.IsOrb)
                {
                    _batcher.AddFilledCircle(ToV2(s.Position), Math.Max(4f, p.Radius), 12, col, true, -0.11f);
                }
                else
                {
                    float rotDeg = (s.Velocity.ToAngle() - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                    DrawMeshAt(_meshCache.ProjectileMesh, new Vector3(s.Position.X, s.Position.Y, -0.11f), rotDeg, 1.05f, col, true);
                }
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
                        Vector2 c = ToV2(p);
                        _batcher.AddLine(c - d1, c + d1, 2.5f, mc, true, -0.12f);
                        _batcher.AddLine(c - d2, c + d2, 2.5f, mc, true, -0.12f);
                    }
                    else if (pr.FireMode == WeaponFireMode.Rocket)
                    {
                        DrawMeshAt(_meshCache.RocketMesh, new Vector3(p.X, p.Y, -0.12f), rotDeg, 1.0f, rocketColor, true);
                    }
                    else
                    {
                        float s = pr.Style == "railgun" ? 1.85f : 1.0f;
                        DrawMeshAt(_meshCache.ProjectileMesh, new Vector3(p.X, p.Y, -0.12f), rotDeg, s, projColor, true);
                    }
                }
            }
        }

        private void DrawTransitionEffects(IRenderStateProvider state, Vector2 camCenter, float viewW, float viewH)
        {
            StageTransitionState tr = state.Transition;
            if (tr == null) return;

            for (int i = 0; i < tr.Streaks.Count; i++)
            {
                var st = tr.Streaks[i];
                Vector2 pos = new Vector2(
                    camCenter.x + (st.Nx - 0.5f) * viewW,
                    camCenter.y + (st.Ny - 0.5f) * viewH);
                Vector2 tail = pos - ToV2(tr.WarpDir) * st.Length;
                float alpha = MathUtil.Clamp(0.35f + 0.55f * st.Depth, 0.1f, 0.9f);
                _batcher.AddLine(pos, tail, MathF.Max(1.2f, st.Thickness), new Color(0.72f, 0.94f, 1f, alpha), true, -0.16f);
            }

            float closure = tr.ClearCloseProgress;
            if (closure > 0.005f)
            {
                float halfW = viewW * 0.55f;
                float halfH = viewH * 0.55f * closure;
                Color shutterCol = new Color(0.03f, 0.05f, 0.09f, 0.96f);
                Color seamCol = new Color(0.32f, 0.78f, 1f, 0.75f);

                _batcher.AddQuad(
                    new Vector2(camCenter.x - halfW, camCenter.y + viewH * 0.5f - halfH),
                    new Vector2(camCenter.x + halfW, camCenter.y + viewH * 0.52f),
                    shutterCol, false, -0.25f);
                _batcher.AddQuad(
                    new Vector2(camCenter.x - halfW, camCenter.y - viewH * 0.52f),
                    new Vector2(camCenter.x + halfW, camCenter.y - viewH * 0.5f + halfH),
                    shutterCol, false, -0.25f);

                _batcher.AddLine(
                    new Vector2(camCenter.x - halfW, camCenter.y + viewH * 0.5f - halfH),
                    new Vector2(camCenter.x + halfW, camCenter.y + viewH * 0.5f - halfH),
                    2.5f, seamCol, true, -0.26f);
                _batcher.AddLine(
                    new Vector2(camCenter.x - halfW, camCenter.y - viewH * 0.5f + halfH),
                    new Vector2(camCenter.x + halfW, camCenter.y - viewH * 0.5f + halfH),
                    2.5f, seamCol, true, -0.26f);
            }

            if (_feedback != null && _feedback.HullFlashAlpha > 0.01f)
            {
                _batcher.AddQuad(
                    camCenter - new Vector2(viewW * 0.55f, viewH * 0.55f),
                    camCenter + new Vector2(viewW * 0.55f, viewH * 0.55f),
                    new Color(1f, 0.14f, 0.14f, _feedback.HullFlashAlpha),
                    false, -0.30f);
            }
        }

        private void DrawMeshAt(Mesh mesh, Vector3 pos, float zDeg, float scale, Color color, bool additive)
        {
            if (mesh == null) return;
            Matrix4x4 matrix = Matrix4x4.TRS(pos, Quaternion.Euler(0f, 0f, zDeg), new Vector3(scale, scale, 1f));
            _mpb.SetColor(ColorPropId, color);
            Graphics.DrawMesh(mesh, matrix, additive ? _additiveMeshMat : _alphaMeshMat, gameObject.layer, null, 0, _mpb);
        }

        private static Vector2 ToV2(Vec2 v) => new Vector2(v.X, v.Y);
    }
}
