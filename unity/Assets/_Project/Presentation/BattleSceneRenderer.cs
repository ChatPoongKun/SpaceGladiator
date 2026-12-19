using System;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Production URP 2D multi-layer vector renderer consuming IRenderStateProvider.
    /// Renders dark armored bodies + additive neon outlines + radial glows, toroidal boundary copies,
    /// multi-pass projectiles/beams/arcs, detailed 4 enemy archetypes, all 3 multi-part bosses,
    /// warp gates, stage-clear shutters, and hyperspace streaks.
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
        private CombatParticleSystem _particles;
        private Transform _bgQuadTransform;
        private MeshFilter _bgQuadFilter;
        private MeshRenderer _bgQuadRenderer;
        private MeshFilter _alphaFilter;
        private MeshRenderer _alphaRenderer;
        private MeshFilter _additiveFilter;
        private MeshRenderer _additiveRenderer;
        private MeshFilter _partAlphaFilter;
        private MeshRenderer _partAlphaRenderer;
        private MeshFilter _partAddFilter;
        private MeshRenderer _partAddRenderer;
        private bool _resourcesReady;
        private bool _suppressWorldEntities;

        public StarfieldBackgroundRenderer Starfield => _starfield;
        public CombatFeedbackController Feedback => _feedback;
        public CombatParticleSystem Particles => _particles;
        public bool SuppressWorldEntities
        {
            get => _suppressWorldEntities;
            set => _suppressWorldEntities = value;
        }

        private void OnEnable() => EnsureResources();
        private void OnDisable() => DisposeResources();

        public void EnsureResources()
        {
            if (_resourcesReady) return;
            _resourcesReady = true;

            _mpb = new MaterialPropertyBlock();
            _meshCache = new ProceduralMeshCache();
            _batcher = new DynamicGeometryBatcher();
            _starfield = new StarfieldBackgroundRenderer();
            _feedback = new CombatFeedbackController();
            _particles = new CombatParticleSystem();
            _particles.EnsureResources();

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

            CreatePassRenderer("SG_BgQuad", -100, null, out _bgQuadTransform, out _bgQuadFilter, out _bgQuadRenderer);
            CreatePassRenderer("SG_BatchAlpha", 0, _alphaMeshMat, out _, out _alphaFilter, out _alphaRenderer);
            CreatePassRenderer("SG_BatchAdditive", 1, _additiveMeshMat, out _, out _additiveFilter, out _additiveRenderer);
            CreatePassRenderer("SG_ParticlesAlpha", 2, null, out _, out _partAlphaFilter, out _partAlphaRenderer);
            CreatePassRenderer("SG_ParticlesAdd", 3, null, out _, out _partAddFilter, out _partAddRenderer);
            if (_additiveFilter != null) _additiveFilter.transform.localPosition = new Vector3(0f, 0f, -0.02f);
        }

        private void CreatePassRenderer(string objName, int sortingOrder, Material mat, out Transform tr, out MeshFilter mf, out MeshRenderer mr)
        {
            Transform existing = transform.Find(objName);
            GameObject go = existing != null ? existing.gameObject : new GameObject(objName, typeof(MeshFilter), typeof(MeshRenderer));
            go.hideFlags = HideFlags.DontSave;
            go.layer = gameObject.layer;
            if (existing == null) go.transform.SetParent(transform, false);
            tr = go.transform;
            mf = go.GetComponent<MeshFilter>() ?? go.AddComponent<MeshFilter>();
            mr = go.GetComponent<MeshRenderer>() ?? go.AddComponent<MeshRenderer>();
            mr.sortingOrder = sortingOrder;
            if (mat != null) mr.sharedMaterial = mat;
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
            _particles?.Dispose();
            _particles = null;

            if (_alphaMeshMat != null) DestroyImmediate(_alphaMeshMat);
            _alphaMeshMat = null;
            if (_additiveMeshMat != null) DestroyImmediate(_additiveMeshMat);
            _additiveMeshMat = null;

            DestroyPassChild(ref _bgQuadRenderer);
            DestroyPassChild(ref _alphaRenderer);
            DestroyPassChild(ref _additiveRenderer);
            DestroyPassChild(ref _partAlphaRenderer);
            DestroyPassChild(ref _partAddRenderer);
            _bgQuadFilter = null;
            _alphaFilter = null;
            _additiveFilter = null;
            _partAlphaFilter = null;
            _partAddFilter = null;
            _bgQuadTransform = null;
        }

        private static void DestroyPassChild(ref MeshRenderer mr)
        {
            if (mr != null)
            {
                DestroyImmediate(mr.gameObject);
                mr = null;
            }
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

            if (_particles != null)
            {
                Vector2 camCenter = new Vector2(state.CameraCenter.X, state.CameraCenter.Y);
                bool fever = state.Gladiator != null && state.Gladiator.FeverActive;
                _particles.EmitAmbientDust(camCenter, state.ArenaWidth, state.ArenaHeight, realDt, fever);
                if (!_suppressWorldEntities)
                {
                    _particles.EmitShipThrusters(state.Ship, realDt);
                    if (fever) _particles.EmitFeverAura(state.Ship, realDt);
                }
                _particles.Update(realDt);
            }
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

            _starfield.RenderToObject(_bgQuadTransform, _bgQuadFilter, _bgQuadRenderer, _batcher, camCenter, viewW, viewH, shipVx, shipVy, warpFactor, boosting);

            if (!_suppressWorldEntities)
            {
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
            }

            _particles?.BuildAndAssign(_partAddFilter, _partAddRenderer, _partAlphaFilter, _partAlphaRenderer, _batcher);

            _batcher.UploadToMeshes(out Mesh alphaMesh, out Mesh additiveMesh);
            if (_alphaFilter != null && _alphaRenderer != null)
            {
                _alphaFilter.sharedMesh = alphaMesh;
                _alphaRenderer.enabled = alphaMesh != null;
                if (_alphaRenderer.sharedMaterial != _alphaMeshMat) _alphaRenderer.sharedMaterial = _alphaMeshMat;
            }
            if (_additiveFilter != null && _additiveRenderer != null)
            {
                _additiveFilter.sharedMesh = additiveMesh;
                _additiveRenderer.enabled = additiveMesh != null;
                if (_additiveRenderer.sharedMaterial != _additiveMeshMat) _additiveRenderer.sharedMaterial = _additiveMeshMat;
            }
        }

        private void DrawArenaBounds(IRenderStateProvider state)
        {
            float w = state.ArenaWidth;
            float h = state.ArenaHeight;
            bool boss = state.ArenaScale > 1.01f;
            Color borderCol = boss ? new Color(0.32f, 0.78f, 0.92f, 0.42f) : new Color(0.24f, 0.48f, 0.72f, 0.28f);
            float lineW = boss ? 2.0f : 1.2f;

            _batcher.AddLine(new Vector2(0f, 0f), new Vector2(w, 0f), lineW, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(w, 0f), new Vector2(w, h), lineW, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(w, h), new Vector2(0f, h), lineW, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(0f, h), new Vector2(0f, 0f), lineW, borderCol, false, 0.1f);

            float br = 30f;
            Color cornerCol = boss ? new Color(1.0f, 0.62f, 0.28f, 0.78f) : new Color(0.40f, 0.86f, 1.0f, 0.62f);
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
                    _batcher.AddSoftRadialHalo(ToV2(ship.Position), r * 1.4f, new Color(1f, 0.45f, 0.20f, alpha * 0.65f), 24, true, -0.20f);
                    _batcher.AddRing(ToV2(ship.Position), r, 4.5f, 36, new Color(1f, 0.55f, 0.25f, alpha), true, -0.21f);
                }
                return;
            }

            float blinkAlpha = 1f;
            if (ship.IsInvulnerable)
            {
                float elapsed = MathF.Max(0f, ship.InvulnDuration - ship.InvulnTimer);
                int cycle = (int)MathF.Floor((elapsed + 1e-6f) / ShipConstants.InvulnBlinkInterval) % 2;
                blinkAlpha = cycle == 0 ? 1f : 0.28f;
            }
            if (ship.PhaseShiftActive) blinkAlpha *= 0.48f;

            // Boost pulse ring & fail puff cloud
            if (ship.BoostRemaining > 0f && ship.BoostRemaining > ship.BoostDuration - 0.20f)
            {
                float age = MathF.Max(0f, ship.BoostDuration - ship.BoostRemaining);
                float flash = MathUtil.Clamp(1f - age / 0.20f, 0f, 1f);
                _batcher.AddRing(ToV2(ship.BoostOrigin), 22f + age * 260f, 1.5f + flash * 2.2f, 32, new Color(0.38f, 0.83f, 1f, flash * 0.65f), true, -0.11f);
            }
            if (ship.BoostFailTimer > 0f)
            {
                float p = MathUtil.Clamp(1f - ship.BoostFailTimer / 0.44f, 0f, 1f);
                float fade = MathF.Pow(1f - p, 1.5f);
                float backAng = ship.BoostFailAngle + MathUtil.Pi;
                for (int k = 0; k < 6; k++)
                {
                    float spread = ((k - 2.5f) / 2.5f) * 0.75f;
                    Vec2 off = Vec2.FromAngle(backAng + spread) * (18f + p * 52f);
                    _batcher.AddSoftRadialHalo(ToV2(ship.BoostFailOrigin + off), 18f + p * 18f, new Color(0.95f, 0.22f, 0.14f, 0.34f * fade), 14, true, -0.12f);
                }
            }

            Mesh chassisMesh = _meshCache.GetChassisMesh(ship.ChassisId);
            float[] outlineVerts = _meshCache.GetChassisOutlineVertices(ship.ChassisId);
            float shipRotRad = ship.Angle - MathUtil.Pi * 0.5f;
            float shipRotDeg = shipRotRad * Mathf.Rad2Deg;

            Span<Vec2> offsets = stackalloc Vec2[4];
            int count = state.Arena.GetBoundaryOffsets(ship.Position, ship.HitRadius + 28f, offsets);

            Color bodyCol = ship.OverdriveActive
                ? new Color(0.26f, 0.10f, 0.08f, 0.96f * blinkAlpha)
                : new Color(0.11f, 0.17f, 0.27f, 0.96f * blinkAlpha);
            Color rimGlowCol = ship.OverdriveActive
                ? new Color(1.0f, 0.54f, 0.24f, blinkAlpha)
                : (_feedback.HullFlashAlpha > 0.05f
                    ? new Color(1.0f, 0.32f, 0.32f, blinkAlpha)
                    : new Color(0.46f, 0.92f, 1.0f, blinkAlpha));

            for (int i = 0; i < count; i++)
            {
                Vec2 p = ship.Position + offsets[i];
                Vector2 pv = ToV2(p);

                // Subtle ice-cyan hull aura
                _batcher.AddSoftRadialHalo(pv, ShipConstants.Radius * 1.9f, new Color(rimGlowCol.r, rimGlowCol.g, rimGlowCol.b, 0.16f * blinkAlpha), 20, true, -0.04f);

                if (ship.Accelerating || ship.BoostLevel > 0f)
                {
                    float flameScale = ship.BoostLevel > 0f ? 1.75f : 1.05f;
                    Vec2 rear = p - Vec2.FromAngle(ship.Angle) * (ShipConstants.Radius * 0.85f);
                    Color flameOuter = ship.BoostLevel > 0f
                        ? new Color(0.28f, 0.84f, 1f, 0.85f * blinkAlpha)
                        : new Color(1f, 0.58f, 0.20f, 0.82f * blinkAlpha);
                    _batcher.AddSoftRadialHalo(ToV2(rear), 16f * flameScale, new Color(flameOuter.r, flameOuter.g, flameOuter.b, 0.40f * blinkAlpha), 14, true, -0.05f);
                    DrawMeshAt(_meshCache.FlameMesh, new Vector3(p.X, p.Y, -0.05f), shipRotDeg, flameScale, flameOuter, true);
                    DrawMeshAt(_meshCache.FlameMesh, new Vector3(p.X, p.Y, -0.06f), shipRotDeg, flameScale * 0.55f, new Color(1f, 0.98f, 0.90f, 0.95f * blinkAlpha), true);
                }

                // 2-tier ship body: dark plate fill + additive glow outline + crisp inner cockpit core
                DrawMeshAt(chassisMesh, new Vector3(p.X, p.Y, -0.10f), shipRotDeg, 1f, bodyCol, false);
                if (outlineVerts != null)
                {
                    _batcher.AddTransformedOutline(pv, shipRotRad, outlineVerts, 3.6f, new Color(rimGlowCol.r, rimGlowCol.g, rimGlowCol.b, 0.28f * blinkAlpha), true, -0.105f);
                    _batcher.AddTransformedOutline(pv, shipRotRad, outlineVerts, 1.5f, new Color(0.92f, 0.98f, 1f, 0.96f * blinkAlpha), true, -0.11f);
                }
                _batcher.AddFilledCircle(pv, 3.2f, 10, new Color(rimGlowCol.r, rimGlowCol.g, rimGlowCol.b, 0.95f * blinkAlpha), true, -0.12f);

                if (ship.HasShield)
                {
                    float shieldFrac = ship.MaxShield > 0f ? MathUtil.Clamp(ship.Shield / ship.MaxShield, 0f, 1f) : 0f;
                    Color shieldCol = _feedback.LowShieldWarning
                        ? new Color(1f, 0.32f, 0.32f, (0.38f + 0.32f * Mathf.Sin(state.ElapsedTime * 16f)) * blinkAlpha)
                        : new Color(0.28f, 0.80f, 1f, (0.28f + 0.44f * shieldFrac) * blinkAlpha);
                    _batcher.AddRing(pv, ship.HitRadius, 4.5f, 36, new Color(shieldCol.r, shieldCol.g, shieldCol.b, shieldCol.a * 0.26f), true, -0.07f);
                    _batcher.AddRing(pv, ship.HitRadius, 1.5f, 36, shieldCol, true, -0.08f);
                }
                else if (_feedback.LowArmorWarning)
                {
                    Color warnCol = new Color(1f, 0.48f, 0.18f, (0.32f + 0.25f * Mathf.Sin(state.ElapsedTime * 12f)) * blinkAlpha);
                    _batcher.AddRing(pv, ship.HitRadius + 3f, 2.2f, 28, warnCol, true, -0.08f);
                }

                if (ship.DirectionalBarrierActive)
                {
                    float r = ship.HitRadius + 10f;
                    float a0 = ship.DirectionalBarrierAngle - ship.DirectionalBarrierHalfAngleRad;
                    float a1 = ship.DirectionalBarrierAngle + ship.DirectionalBarrierHalfAngleRad;
                    _batcher.AddArc(pv, r, a0, a1, 7.0f, 14, new Color(0.22f, 0.82f, 1f, 0.28f * blinkAlpha), true, -0.13f);
                    _batcher.AddArc(pv, r, a0, a1, 2.6f, 14, new Color(0.84f, 0.98f, 1f, 0.95f * blinkAlpha), true, -0.14f);
                }

                if (state.Turret != null)
                {
                    Vec2 aimDir = Vec2.FromAngle(state.Turret.Angle);
                    Vec2 muzzle = p + aimDir * TurretState.MuzzleLength;
                    Color barrelCol = state.Turret.LowBatteryFlashTimer > 0f
                        ? new Color(1f, 0.30f, 0.30f, blinkAlpha)
                        : new Color(0.56f, 0.95f, 1f, 0.96f * blinkAlpha);
                    _batcher.AddRing(pv, 6.2f, 1.6f, 14, new Color(barrelCol.r, barrelCol.g, barrelCol.b, 0.65f * blinkAlpha), true, -0.14f);
                    _batcher.AddLine(pv, ToV2(muzzle), 5.0f, new Color(barrelCol.r, barrelCol.g, barrelCol.b, 0.25f * blinkAlpha), true, -0.145f);
                    _batcher.AddLine(pv, ToV2(muzzle), 2.1f, barrelCol, true, -0.15f);

                    if (i == 0)
                    {
                        Vec2 aimMid = muzzle + aimDir * 70f;
                        Vec2 aimEnd = muzzle + aimDir * 175f;
                        _batcher.AddLine(ToV2(muzzle), ToV2(aimMid), 1.2f, new Color(0.45f, 0.92f, 1f, 0.24f), true, -0.04f);
                        _batcher.AddLine(ToV2(aimMid), ToV2(aimEnd), 0.9f, new Color(0.45f, 0.92f, 1f, 0.08f), true, -0.04f);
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
                _batcher.AddSoftRadialHalo((a + b) * 0.5f, g.Width * 0.55f, new Color(c.r, c.g, c.b, 0.22f), 20, true, -0.08f);
                _batcher.AddLine(a, b, 11.0f, new Color(c.r, c.g, c.b, 0.32f), true, -0.09f);
                _batcher.AddLine(a, b, 5.0f, c, true, -0.095f);
                _batcher.AddLine(a, b, 1.8f, Color.white, true, -0.10f);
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
                Color fill = new Color(0.18f, 0.58f, 0.95f, 0.12f * fade);
                Color ring = new Color(0.35f, 0.85f, 1f, 0.56f * fade);
                _batcher.AddFilledCircle(ToV2(sf.Position), sf.Radius, 28, fill, false, -0.02f);
                _batcher.AddRing(ToV2(sf.Position), sf.Radius, 4.0f, 32, new Color(ring.r, ring.g, ring.b, ring.a * 0.32f), true, -0.025f);
                _batcher.AddRing(ToV2(sf.Position), sf.Radius, 1.6f, 32, ring, true, -0.03f);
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
                Color accent = e.HitFlash > 0f ? Color.white : new Color(r, g, b, 0.96f);

                if (e.Phase == "warping")
                {
                    _batcher.AddSoftRadialHalo(ToV2(e.Position), e.Radius * 1.6f, new Color(r, g, b, 0.28f), 16, true, -0.07f);
                    _batcher.AddRing(ToV2(e.Position), e.Radius * 1.45f, 2.5f, 24, new Color(r, g, b, 0.65f), true, -0.08f);
                    continue;
                }

                Mesh enemyMesh = _meshCache.GetEnemyMesh(e.Kind, enemies);
                float[] verts = _meshCache.GetEnemyOutlineVertices(e.Kind, enemies);
                float rotRad = e.Angle - MathUtil.Pi * 0.5f;
                float rotDeg = rotRad * Mathf.Rad2Deg;
                Vector2 ep = ToV2(e.Position);

                Color bodyFill = e.HitFlash > 0f
                    ? new Color(1f, 0.92f, 0.88f, 0.96f)
                    : new Color(r * 0.20f, g * 0.16f, b * 0.22f, 0.96f);
                _batcher.AddSoftRadialHalo(ep, e.Radius * 1.45f, new Color(r, g, b, 0.16f), 14, true, -0.06f);
                DrawMeshAt(enemyMesh, new Vector3(e.Position.X, e.Position.Y, -0.10f), rotDeg, 1f, bodyFill, false);
                if (verts != null)
                {
                    _batcher.AddTransformedOutline(ep, rotRad, verts, 3.8f, new Color(accent.r, accent.g, accent.b, 0.30f), true, -0.105f);
                    _batcher.AddTransformedOutline(ep, rotRad, verts, 1.5f, accent, true, -0.11f);
                }
                _batcher.AddFilledCircle(ep, MathF.Max(2.2f, e.Radius * 0.20f), 8, new Color(1f, 0.95f, 0.90f, 0.90f), true, -0.12f);

                if (e.HasTelegraph)
                {
                    Vec2 d = Vec2.FromAngle(e.Telegraph.Angle);
                    float totalLen = 135f + 220f * e.Telegraph.Progress;
                    Vector2 p0 = ep;
                    Vector2 pMid = p0 + new Vector2(d.X, d.Y) * (totalLen * 0.55f);
                    Vector2 p1 = p0 + new Vector2(d.X, d.Y) * totalLen;
                    Color telCol = e.Telegraph.Locked
                        ? new Color(1f, 0.25f, 0.42f, 0.90f)
                        : new Color(1f, 0.48f, 0.34f, 0.52f);
                    _batcher.AddLine(p0, pMid, e.Telegraph.Locked ? 4.4f : 2.2f, new Color(telCol.r, telCol.g, telCol.b, telCol.a * 0.45f), true, -0.06f);
                    _batcher.AddLine(p0, pMid, e.Telegraph.Locked ? 1.8f : 1.0f, telCol, true, -0.065f);
                    _batcher.AddLine(pMid, p1, 1.1f, new Color(telCol.r, telCol.g, telCol.b, telCol.a * 0.22f), true, -0.06f);
                }
            }

            var bursts = enemies.DeathBursts;
            for (int i = 0; i < bursts.Count; i++)
            {
                var db = bursts[i];
                float t = db.Duration > 0f ? MathUtil.Clamp(db.Age / db.Duration, 0f, 1f) : 0f;
                float radius = db.MaxRadius * (0.35f + 0.65f * t);
                Vector2 bp = ToV2(db.Position);
                _batcher.AddSoftRadialHalo(bp, radius * 0.9f, new Color(db.R, db.G, db.B, 0.32f * (1f - t)), 16, true, -0.085f);
                _batcher.AddRing(bp, radius, 5.2f * (1f - t * 0.5f), 28, new Color(db.R, db.G, db.B, 0.40f * (1f - t)), true, -0.09f);
                _batcher.AddRing(bp, radius, 2.0f * (1f - t * 0.4f), 28, new Color(1f, 0.96f, 0.92f, 0.92f * (1f - t)), true, -0.095f);
            }

            var particles = enemies.DeathParticles;
            for (int i = 0; i < particles.Count; i++)
            {
                var dp = particles[i];
                float t = dp.Lifetime > 0f ? MathUtil.Clamp(dp.Age / dp.Lifetime, 0f, 1f) : 0f;
                Color pc = new Color(dp.R, dp.G, dp.B, 0.92f * (1f - t));
                if (dp.IsShard)
                {
                    Vector2 p = ToV2(dp.Position);
                    Vector2 dir = new Vector2(MathF.Cos(dp.Angle), MathF.Sin(dp.Angle)) * dp.Size;
                    _batcher.AddLine(p - dir, p + dir, 2.4f, pc, true, -0.09f);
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
                _batcher.AddSoftRadialHalo(pos, p.Radius * 1.45f * p.Open, new Color(p.R, p.G, p.B, 0.35f), 24, true, -0.06f);
                _batcher.AddRing(pos, p.Radius * p.Open, 6.0f, 32, new Color(p.R, p.G, p.B, 0.42f), true, -0.07f);
                _batcher.AddRing(pos, p.Radius * p.Open, 2.2f, 32, new Color(p.R, p.G, p.B, 0.95f), true, -0.075f);
                _batcher.AddFilledCircle(pos, p.Radius * 0.45f * p.Open, 20, new Color(p.CoreR, p.CoreG, p.CoreB, 0.52f), true, -0.065f);
            }

            for (int i = 0; i < bosses.Beams.Count; i++)
            {
                var b = bosses.Beams[i];
                bool active = b.State == "active";
                Vector2 s = ToV2(b.Start);
                Vector2 e = ToV2(b.End);
                if (active)
                {
                    _batcher.AddLine(s, e, b.Width * 1.7f, new Color(b.R, b.G, b.B, 0.22f), true, -0.125f);
                    _batcher.AddLine(s, e, b.Width * 0.95f, new Color(b.R, b.G, b.B, 0.72f), true, -0.13f);
                    _batcher.AddLine(s, e, MathF.Max(3f, b.Width * 0.38f), new Color(1f, 0.98f, 0.92f, 0.98f), true, -0.14f);
                    _batcher.AddSoftRadialHalo(s, b.Width * 1.1f, new Color(b.R, b.G, b.B, 0.65f), 16, true, -0.135f);
                }
                else
                {
                    float pulse = 0.55f + 0.45f * Mathf.Sin(state.ElapsedTime * 28f);
                    _batcher.AddLine(s, e, MathF.Max(2f, b.Width * (0.20f + 0.28f * b.Progress)), new Color(b.R, b.G, b.B, 0.36f * pulse), true, -0.13f);
                    _batcher.AddLine(s, e, 1.2f, new Color(1f, 0.95f, 0.86f, 0.75f * pulse), true, -0.135f);
                }
            }

            if (!bosses.HasActiveBoss) return;
            IBossEntity activeBoss = bosses.Active;

            if (activeBoss is BossDreadnought dread)
            {
                DrawDreadnoughtDetailed(state, bosses, dread);
            }
            else if (activeBoss is BossOuroboros worm)
            {
                DrawOuroborosDetailed(state, bosses, worm);
            }
            else if (activeBoss is BossCitadel citadel)
            {
                DrawCitadelDetailed(state, bosses, citadel);
            }
            else
            {
                // Fallback & ReplayBossProxy multi-layer collider rendering
                var cols = activeBoss.GetColliders();
                Color acc = new Color(activeBoss.AccentR, activeBoss.AccentG, activeBoss.AccentB, 1f);
                for (int i = 0; i < cols.Count; i++)
                {
                    var c = cols[i];
                    if (!c.Hittable && !c.Tangible) continue;
                    bool flash = bosses.GetHitFlash(c.Id) > 0f;
                    Vector2 cp = ToV2(c.Position);
                    Color ringCol = flash ? Color.white : acc;
                    _batcher.AddSoftRadialHalo(cp, c.Radius * 1.45f, new Color(ringCol.r, ringCol.g, ringCol.b, 0.22f), 16, true, -0.10f);
                    _batcher.AddFilledCircle(cp, c.Radius * 0.82f, 16, new Color(ringCol.r * 0.16f, ringCol.g * 0.12f, ringCol.b * 0.18f, 0.92f), false, -0.105f);
                    _batcher.AddRing(cp, c.Radius, c.IsCore ? 3.8f : 2.6f, 24, ringCol, true, -0.11f);
                }
            }
        }

        private void DrawDreadnoughtDetailed(IRenderStateProvider state, BossSystem bosses, BossDreadnought dread)
        {
            float hullRotRad = dread.Angle - MathUtil.Pi * 0.5f;
            float hullRotDeg = hullRotRad * Mathf.Rad2Deg;
            float pulse = 0.85f + 0.15f * Mathf.Sin(state.ElapsedTime * 6f);
            bool coreFlash = bosses.GetHitFlash("core") > 0f;
            Vector2 center = ToV2(dread.Position);

            // Outer dark dreadnought hull chassis + glowing perimeter trim
            Color hullCol = coreFlash ? Color.white : new Color(0.11f, 0.08f, 0.14f, 0.98f);
            DrawMeshAt(_meshCache.DreadnoughtHullMesh, new Vector3(dread.Position.X, dread.Position.Y, -0.10f), hullRotDeg, 1.35f, hullCol, false);

            Color rimCol = coreFlash ? Color.white : new Color(1.0f, 0.56f, 0.24f, 0.92f);
            _batcher.AddSoftRadialHalo(center, 115f, new Color(rimCol.r, rimCol.g, rimCol.b, 0.18f), 24, true, -0.09f);
            float[] hullContour = { 0f, 86f, -64f, 27f, -75f, -54f, -32f, -86f, 32f, -86f, 75f, -54f, 64f, 27f };
            _batcher.AddTransformedOutline(center, hullRotRad, hullContour, 4.5f, new Color(rimCol.r, rimCol.g, rimCol.b, 0.30f), true, -0.102f);
            _batcher.AddTransformedOutline(center, hullRotRad, hullContour, 1.8f, new Color(1f, 0.85f, 0.72f, 0.92f), true, -0.106f);

            // Central reactor well & octagon core
            _batcher.AddFilledCircle(center, dread.CoreRadius * 0.92f, 8, new Color(0.055f, 0.024f, 0.043f, 1f), false, -0.108f);
            bool aegisUp = dread.Parts.Count >= 4 && !dread.Parts[3].Destroyed;
            Color coreGlow = coreFlash ? Color.white : (aegisUp ? new Color(0.24f, 0.93f, 1.0f, 0.95f) : new Color(1.0f, 0.56f, 0.24f, 0.96f));
            _batcher.AddSoftRadialHalo(center, dread.CoreRadius * 1.3f, new Color(coreGlow.r, coreGlow.g, coreGlow.b, 0.35f * pulse), 18, true, -0.109f);
            _batcher.AddRing(center, dread.CoreRadius, 3.2f, 16, coreGlow, true, -0.11f);
            _batcher.AddFilledCircle(center, dread.CoreRadius * 0.45f * pulse, 8, Color.white, true, -0.115f);

            if (aegisUp)
            {
                float arcStart = dread.Angle - MathUtil.Pi * 0.45f;
                float arcEnd = dread.Angle + MathUtil.Pi * 0.45f;
                _batcher.AddArc(center, dread.CoreRadius + 18f, arcStart, arcEnd, 7.0f, 18, new Color(0.24f, 0.93f, 1f, 0.28f * pulse), true, -0.118f);
                _batcher.AddArc(center, dread.CoreRadius + 18f, arcStart, arcEnd, 2.2f, 18, new Color(0.70f, 0.98f, 1f, 0.95f * pulse), true, -0.12f);
            }

            // 4 Sculpted hardpoint subsystems
            for (int i = 0; i < dread.Parts.Count; i++)
            {
                var part = dread.Parts[i];
                Vector2 pp = ToV2(part.Position);
                if (part.Destroyed)
                {
                    _batcher.AddRing(pp, part.Radius * 0.65f, 2.2f, 12, new Color(0.32f, 0.14f, 0.12f, 0.65f), false, -0.11f);
                    continue;
                }

                bool flash = bosses.GetHitFlash(part.Id) > 0f;
                Color pGlow = part.Id == "ventral_aegis"
                    ? new Color(0.24f, 0.93f, 1.0f, 0.95f)
                    : (part.Id == "dorsal_hangar" ? new Color(1.0f, 0.68f, 0.18f, 0.95f) : new Color(1.0f, 0.37f, 0.22f, 0.95f));
                if (flash) pGlow = Color.white;

                _batcher.AddLine(center, pp, 2.2f, new Color(pGlow.r, pGlow.g, pGlow.b, 0.25f), true, -0.105f);
                _batcher.AddSoftRadialHalo(pp, part.Radius * (1.25f + part.Telegraph * 0.4f), new Color(pGlow.r, pGlow.g, pGlow.b, 0.24f + 0.28f * part.Telegraph), 14, true, -0.108f);
                _batcher.AddFilledCircle(pp, part.Radius * 0.86f, 8, new Color(0.14f, 0.09f, 0.14f, 0.96f), false, -0.11f);
                _batcher.AddRing(pp, part.Radius * 0.88f, 2.6f, 8, pGlow, true, -0.115f);
                _batcher.AddFilledCircle(pp, 4.2f, 8, Color.white, true, -0.12f);
            }
        }

        private void DrawOuroborosDetailed(IRenderStateProvider state, BossSystem bosses, BossOuroboros worm)
        {
            float pulse = 0.84f + 0.16f * Mathf.Sin(state.ElapsedTime * 6f);
            Vector2? prevSeg = null;
            for (int i = worm.Segments.Count - 1; i >= 0; i--)
            {
                var seg = worm.Segments[i];
                if (!seg.Visible) { prevSeg = null; continue; }
                Vector2 pos = ToV2(seg.Position);
                if (prevSeg.HasValue)
                {
                    _batcher.AddLine(pos, prevSeg.Value, 10f, new Color(0.09f, 0.04f, 0.16f, 0.92f), false, -0.10f);
                    _batcher.AddLine(pos, prevSeg.Value, 4.5f * pulse, new Color(0.78f, 0.30f, 1.0f, 0.40f), true, -0.102f);
                    _batcher.AddLine(pos, prevSeg.Value, 1.8f, new Color(0.24f, 0.93f, 1.0f, 0.88f), true, -0.104f);
                }
                prevSeg = pos;

                bool flash = bosses.GetHitFlash(seg.Index == 0 ? "head" : $"node_{seg.NodeIndex}") > 0f;
                bool nodeActive = seg.IsNode && !seg.NodeBroken;
                Color glowCol = flash ? Color.white : (nodeActive ? new Color(0.24f, 0.93f, 1.0f, 0.98f) : new Color(0.72f, 0.36f, 1.0f, 0.92f));
                _batcher.AddSoftRadialHalo(pos, seg.Radius * (nodeActive ? 1.7f : 1.25f), new Color(glowCol.r, glowCol.g, glowCol.b, nodeActive ? 0.30f * pulse : 0.16f), 14, true, -0.106f);
                _batcher.AddFilledCircle(pos, seg.Radius * 0.85f, 6, new Color(0.067f, 0.031f, 0.114f, 0.98f), false, -0.108f);
                _batcher.AddRing(pos, seg.Radius * 0.92f, nodeActive ? 3.2f : 2.0f, 6, glowCol, true, -0.11f);
                if (seg.Index == 0 || nodeActive)
                {
                    _batcher.AddFilledCircle(pos, seg.Radius * 0.34f, 8, Color.white, true, -0.115f);
                }
            }
        }

        private void DrawCitadelDetailed(IRenderStateProvider state, BossSystem bosses, BossCitadel citadel)
        {
            float pulse = 0.85f + 0.15f * Mathf.Sin(state.ElapsedTime * 6f);
            bool coreFlash = bosses.GetHitFlash("core") > 0f;
            Vector2 corePos = ToV2(citadel.CorePosition);
            Color coreCol = coreFlash ? Color.white : new Color(citadel.AccentR, citadel.AccentG, citadel.AccentB, 0.96f);

            _batcher.AddSoftRadialHalo(corePos, citadel.CoreRadius * 1.9f, new Color(coreCol.r, coreCol.g, coreCol.b, 0.34f * pulse), 20, true, -0.11f);
            _batcher.AddFilledCircle(corePos, citadel.CoreRadius * 0.85f, 6, new Color(0.05f, 0.11f, 0.13f, 0.98f), false, -0.112f);
            _batcher.AddRing(corePos, citadel.CoreRadius, 3.8f, 24, coreCol, true, -0.116f);
            _batcher.AddRing(corePos, citadel.CoreRadius * 0.65f, 2.0f, 6, Color.white, true, -0.12f);

            for (int i = 0; i < citadel.Sectors.Count; i++)
            {
                var sec = citadel.Sectors[i];
                bool overloaded = sec.OverloadTimer > 0f;
                Vector2 sp = ToV2(sec.Position);
                Color sc = overloaded ? new Color(1.0f, 0.68f, 0.17f, 0.95f) : new Color(0.18f, 0.95f, 0.72f, 0.94f);
                _batcher.AddLine(corePos, sp, 3.2f, new Color(sc.r, sc.g, sc.b, 0.25f), true, -0.09f);
                _batcher.AddSoftRadialHalo(sp, 56f, new Color(sc.r, sc.g, sc.b, 0.24f), 16, true, -0.105f);
                _batcher.AddFilledCircle(sp, 36f, 8, new Color(0.07f, 0.17f, 0.18f, 0.96f), false, -0.108f);
                _batcher.AddRing(sp, 38f, 3.4f, 18, sc, true, -0.112f);
                _batcher.AddRing(sp, 22f, 1.6f, 12, new Color(0.75f, 1f, 0.92f, 0.85f), true, -0.115f);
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
                    Color c = isPlasma ? new Color(1f, 0.45f, 0.85f, alpha) : new Color(0.32f, 0.94f, 1f, alpha);
                    _batcher.AddLine(ToV2(b.Origin), ToV2(b.EndPoint), isPlasma ? 10.5f : 6.2f, new Color(c.r, c.g, c.b, alpha * 0.28f), true, -0.138f);
                    _batcher.AddLine(ToV2(b.Origin), ToV2(b.EndPoint), isPlasma ? 5.2f : 3.0f, c, true, -0.142f);
                    _batcher.AddLine(ToV2(b.Origin), ToV2(b.EndPoint), 1.6f, new Color(1f, 1f, 1f, alpha * 0.92f), true, -0.15f);
                }

                for (int i = 0; i < turret.ChainArcs.Count; i++)
                {
                    var a = turret.ChainArcs[i];
                    float alpha = a.Lifetime > 0f ? MathUtil.Clamp(1f - (a.Age / a.Lifetime), 0f, 1f) : 1f;
                    uint seed = (uint)(i * 7919 + state.TickCount);
                    _batcher.AddJaggedArc(ToV2(a.Start), ToV2(a.End), 6, 12f, seed, 5.2f, new Color(0.24f, 0.85f, 1f, alpha * 0.35f), true, -0.138f);
                    _batcher.AddJaggedArc(ToV2(a.Start), ToV2(a.End), 6, 12f, seed, 1.8f, new Color(0.88f, 0.98f, 1f, alpha * 0.95f), true, -0.145f);
                }

                for (int i = 0; i < turret.Explosions.Count; i++)
                {
                    var ex = turret.Explosions[i];
                    float t = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    float r = ex.Radius * (0.4f + 0.6f * t);
                    Vector2 ep = ToV2(ex.Position);
                    _batcher.AddSoftRadialHalo(ep, r * 1.15f, new Color(1f, 0.62f, 0.25f, 0.42f * (1f - t)), 18, true, -0.105f);
                    _batcher.AddRing(ep, r, 4.0f * (1f - t * 0.5f), 28, new Color(1f, 0.68f, 0.28f, 0.90f * (1f - t)), true, -0.11f);
                }
            }

            CompanionSystem comp = state.Companions;
            if (comp != null)
            {
                for (int i = 0; i < comp.InterceptBeams.Count; i++)
                {
                    var b = comp.InterceptBeams[i];
                    float alpha = b.Lifetime > 0f ? MathUtil.Clamp(1f - (b.Age / b.Lifetime), 0f, 1f) : 1f;
                    _batcher.AddLine(ToV2(b.Start), ToV2(b.End), 4.2f, new Color(0.35f, 1f, 0.72f, alpha * 0.35f), true, -0.135f);
                    _batcher.AddLine(ToV2(b.Start), ToV2(b.End), 1.8f, new Color(0.75f, 1f, 0.88f, alpha), true, -0.14f);
                }

                for (int i = 0; i < comp.Explosions.Count; i++)
                {
                    var ex = comp.Explosions[i];
                    float t = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    _batcher.AddRing(ToV2(ex.Position), ex.Radius * (0.5f + 0.5f * t), 2.8f, 24, new Color(0.45f, 0.95f, 0.78f, 0.80f * (1f - t)), true, -0.11f);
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
                _batcher.AddSoftRadialHalo(ToV2(d.Position), 16f, new Color(col.r, col.g, col.b, 0.22f), 12, true, -0.105f);
                DrawMeshAt(_meshCache.DroneMesh, new Vector3(d.Position.X, d.Position.Y, -0.11f), rotDeg, 1f, col, false);
            }

            Mesh playerMesh = _meshCache.GetChassisMesh(state.Ship?.ChassisId ?? "striker");
            for (int i = 0; i < comp.Decoys.Count; i++)
            {
                var dec = comp.Decoys[i];
                if (dec.IsDestroyed) continue;
                float rotDeg = (dec.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                DrawMeshAt(playerMesh, new Vector3(dec.Position.X, dec.Position.Y, -0.09f), rotDeg, 1f, new Color(0.35f, 0.90f, 1f, 0.45f), true);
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
                Vector2 sp = ToV2(s.Position);
                if (p != null && p.IsOrb)
                {
                    float r = Math.Max(4.5f, p.Radius);
                    _batcher.AddSoftRadialHalo(sp, r * 2.2f, new Color(col.r, col.g, col.b, 0.35f), 12, true, -0.105f);
                    _batcher.AddFilledCircle(sp, r, 12, col, true, -0.11f);
                    _batcher.AddFilledCircle(sp, r * 0.45f, 8, Color.white, true, -0.115f);
                }
                else
                {
                    float rotDeg = (s.Velocity.ToAngle() - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                    _batcher.AddSoftRadialHalo(sp, 10f, new Color(col.r, col.g, col.b, 0.26f), 10, true, -0.105f);
                    DrawMeshAt(_meshCache.ProjectileMesh, new Vector3(s.Position.X, s.Position.Y, -0.11f), rotDeg, 1.05f, col, true);
                }
            }
        }

        private void DrawProjectiles(IRenderStateProvider state)
        {
            var projectiles = state.ActiveProjectiles;
            Span<Vec2> offsets = stackalloc Vec2[4];
            Color projHalo = new Color(0.141f, 0.549f, 1.0f, 0.38f);
            Color projMid = new Color(0.220f, 0.863f, 1.0f, 0.88f);
            Color projCore = new Color(0.933f, 0.984f, 1.0f, 0.96f);
            Color rocketColor = new Color(1.0f, 0.65f, 0.25f, 0.96f);
            Color mineArmedColor = new Color(1.0f, 0.32f, 0.32f, 0.95f);
            Color mineArmingColor = new Color(0.85f, 0.78f, 0.32f, 0.85f);

            for (int i = 0; i < projectiles.Length; i++)
            {
                ref readonly ProjectileState pr = ref projectiles[i];
                float angRad = pr.Homing && pr.LaunchPhase > 0 ? pr.FacingAngle : pr.Angle;
                float rotDeg = (angRad - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                Vector2 dir = new Vector2(MathF.Cos(angRad), MathF.Sin(angRad));
                int count = state.Arena.GetBoundaryOffsets(pr.Position, pr.Radius + 16f, offsets);

                for (int k = 0; k < count; k++)
                {
                    Vec2 p = pr.Position + offsets[k];
                    Vector2 pv = ToV2(p);
                    if (pr.FireMode == WeaponFireMode.Mine)
                    {
                        bool armed = pr.Age >= pr.MineArmDelay;
                        Color mc = armed ? mineArmedColor : mineArmingColor;
                        float a = pr.MineSpinAngle;
                        Vector2 d1 = new Vector2(MathF.Cos(a), MathF.Sin(a)) * pr.Radius;
                        Vector2 d2 = new Vector2(-MathF.Sin(a), MathF.Cos(a)) * pr.Radius;
                        _batcher.AddSoftRadialHalo(pv, pr.Radius * 1.4f, new Color(mc.r, mc.g, mc.b, 0.25f), 12, true, -0.115f);
                        _batcher.AddLine(pv - d1, pv + d1, 2.5f, mc, true, -0.12f);
                        _batcher.AddLine(pv - d2, pv + d2, 2.5f, mc, true, -0.12f);
                    }
                    else if (pr.FireMode == WeaponFireMode.Rocket)
                    {
                        Vector2 tail = pv - dir * 24f;
                        _batcher.AddLine(tail, pv, 5.2f, new Color(1f, 0.45f, 0.16f, 0.36f), true, -0.115f);
                        _batcher.AddSoftRadialHalo(pv, 12f, new Color(1f, 0.68f, 0.26f, 0.42f), 10, true, -0.116f);
                        DrawMeshAt(_meshCache.RocketMesh, new Vector3(p.X, p.Y, -0.12f), rotDeg, 1.0f, rocketColor, true);
                    }
                    else
                    {
                        float tailLen = pr.Style == "railgun" ? 46f : 26f;
                        float widthMult = pr.Style == "railgun" ? 1.75f : 1.0f;
                        Vector2 tail = pv - dir * tailLen;
                        _batcher.AddLine(tail, pv, 5.2f * widthMult, projHalo, true, -0.112f);
                        _batcher.AddLine(tail + dir * (tailLen * 0.25f), pv, 2.4f * widthMult, projMid, true, -0.115f);
                        _batcher.AddLine(pv - dir * (tailLen * 0.45f), pv, 1.1f * widthMult, projCore, true, -0.118f);
                        _batcher.AddSoftRadialHalo(pv, 9.5f * widthMult, new Color(0.22f, 0.86f, 1.0f, 0.34f), 10, true, -0.116f);
                        DrawMeshAt(_meshCache.ProjectileMesh, new Vector3(p.X, p.Y, -0.12f), rotDeg, widthMult, projCore, true);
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
                Vector2 pos = new Vector2(camCenter.x + (st.Nx - 0.5f) * viewW, camCenter.y + (st.Ny - 0.5f) * viewH);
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
            var raw = _meshCache.GetRawMeshData(mesh);
            _batcher.AddTransformedTriMesh(raw.Verts, raw.Tris, new Vector2(pos.x, pos.y), zDeg, scale, color, additive, pos.z);
        }

        private static Vector2 ToV2(Vec2 v) => new Vector2(v.X, v.Y);
    }
}
