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
        private static readonly int HdrScalePropId = Shader.PropertyToID("_HdrScale");
        private static readonly int SrcBlendPropId = Shader.PropertyToID("_SrcBlend");
        private static readonly int DstBlendPropId = Shader.PropertyToID("_DstBlend");
        private static readonly int GlobalSimTimePropId = Shader.PropertyToID("_SG_SimTime");

        private Material _alphaMeshMat;
        private Material _additiveBehindMat;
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
        private MeshFilter _additiveBehindFilter;
        private MeshRenderer _additiveBehindRenderer;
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
                _alphaMeshMat.SetFloat(HdrScalePropId, 1.0f);

                _additiveBehindMat = new Material(vectorShader);
                _additiveBehindMat.SetFloat(SrcBlendPropId, (float)UnityEngine.Rendering.BlendMode.SrcAlpha);
                _additiveBehindMat.SetFloat(DstBlendPropId, (float)UnityEngine.Rendering.BlendMode.One);
                _additiveBehindMat.SetFloat(HdrScalePropId, 1.45f);

                _additiveMeshMat = new Material(vectorShader);
                _additiveMeshMat.SetFloat(SrcBlendPropId, (float)UnityEngine.Rendering.BlendMode.SrcAlpha);
                _additiveMeshMat.SetFloat(DstBlendPropId, (float)UnityEngine.Rendering.BlendMode.One);
                _additiveMeshMat.SetFloat(HdrScalePropId, 1.55f);
            }

            CreatePassRenderer("SG_BgQuad", -100, null, out _bgQuadTransform, out _bgQuadFilter, out _bgQuadRenderer);
            CreatePassRenderer("SG_BatchAdditiveBehind", -1, _additiveBehindMat, out _, out _additiveBehindFilter, out _additiveBehindRenderer);
            CreatePassRenderer("SG_BatchAlpha", 0, _alphaMeshMat, out _, out _alphaFilter, out _alphaRenderer);
            CreatePassRenderer("SG_BatchAdditive", 1, _additiveMeshMat, out _, out _additiveFilter, out _additiveRenderer);
            CreatePassRenderer("SG_ParticlesAlpha", 2, null, out _, out _partAlphaFilter, out _partAlphaRenderer);
            CreatePassRenderer("SG_ParticlesAdd", 3, null, out _, out _partAddFilter, out _partAddRenderer);
            if (_additiveBehindFilter != null) _additiveBehindFilter.transform.localPosition = new Vector3(0f, 0f, 0.02f);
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
            if (_additiveBehindMat != null) DestroyImmediate(_additiveBehindMat);
            _additiveBehindMat = null;
            if (_additiveMeshMat != null) DestroyImmediate(_additiveMeshMat);
            _additiveMeshMat = null;

            DestroyPassChild(ref _bgQuadRenderer);
            DestroyPassChild(ref _additiveBehindRenderer);
            DestroyPassChild(ref _alphaRenderer);
            DestroyPassChild(ref _additiveRenderer);
            DestroyPassChild(ref _partAlphaRenderer);
            DestroyPassChild(ref _partAddRenderer);
            _bgQuadFilter = null;
            _additiveBehindFilter = null;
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
                DrawFeverWorld(state);
                DrawWeaponEffects(state);
                DrawCompanions(state);
                DrawEnemyShots(state);
                DrawProjectiles(state);
                DrawPlayer(state);
                DrawTransitionEffects(state, camCenter, viewW, viewH);
            }

            _particles?.BuildAndAssign(_partAddFilter, _partAddRenderer, _partAlphaFilter, _partAlphaRenderer, _batcher);

            _batcher.UploadToMeshes(out Mesh additiveBehindMesh, out Mesh alphaMesh, out Mesh additiveMesh);
            if (_additiveBehindFilter != null && _additiveBehindRenderer != null)
            {
                _additiveBehindFilter.sharedMesh = additiveBehindMesh;
                _additiveBehindRenderer.enabled = additiveBehindMesh != null;
                if (_additiveBehindRenderer.sharedMaterial != _additiveBehindMat) _additiveBehindRenderer.sharedMaterial = _additiveBehindMat;
            }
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
            // Strict LÖVE2D parity (src/core/arena.lua:26-43): NO arena border or corner brackets on normal 1.0x stages.
            if (state.ArenaScale <= 1.01f) return;

            float w = state.ArenaWidth;
            float h = state.ArenaHeight;
            float boostLv = state.Ship != null ? state.Ship.BoostLevel : 0f;
            float feverAura = state.Gladiator != null ? state.Gladiator.FeverAura : 0f;
            float pulse = 0.22f + 0.12f * MathF.Max(boostLv, feverAura);
            Color borderCol = new Color(0.32f, 0.78f, 0.90f, pulse * 0.65f);
            Color cornerCol = new Color(1.0f, 0.62f, 0.28f, pulse * 1.15f);

            _batcher.AddLine(new Vector2(0.5f, 0.5f), new Vector2(w - 0.5f, 0.5f), 1.2f, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(w - 0.5f, 0.5f), new Vector2(w - 0.5f, h - 0.5f), 1.2f, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(w - 0.5f, h - 0.5f), new Vector2(0.5f, h - 0.5f), 1.2f, borderCol, false, 0.1f);
            _batcher.AddLine(new Vector2(0.5f, h - 0.5f), new Vector2(0.5f, 0.5f), 1.2f, borderCol, false, 0.1f);

            const float br = 28f;
            _batcher.AddLine(new Vector2(0.5f, br), new Vector2(0.5f, 0.5f), 2.0f, cornerCol, false, 0.08f);
            _batcher.AddLine(new Vector2(0.5f, 0.5f), new Vector2(br, 0.5f), 2.0f, cornerCol, false, 0.08f);
            _batcher.AddLine(new Vector2(w - br, 0.5f), new Vector2(w - 0.5f, 0.5f), 2.0f, cornerCol, false, 0.08f);
            _batcher.AddLine(new Vector2(w - 0.5f, 0.5f), new Vector2(w - 0.5f, br), 2.0f, cornerCol, false, 0.08f);
            _batcher.AddLine(new Vector2(0.5f, h - br), new Vector2(0.5f, h - 0.5f), 2.0f, cornerCol, false, 0.08f);
            _batcher.AddLine(new Vector2(0.5f, h - 0.5f), new Vector2(br, h - 0.5f), 2.0f, cornerCol, false, 0.08f);
            _batcher.AddLine(new Vector2(w - br, h - 0.5f), new Vector2(w - 0.5f, h - 0.5f), 2.0f, cornerCol, false, 0.08f);
            _batcher.AddLine(new Vector2(w - 0.5f, h - 0.5f), new Vector2(w - 0.5f, h - br), 2.0f, cornerCol, false, 0.08f);
        }

        private static readonly float[] ShieldRingStops = { 0.00f, 0.34f, 0.68f, 0.90f, 1.00f, 1.08f };
        private static readonly Color[] ShieldRingColors =
        {
            new Color(0.14f, 0.54f, 1.00f, 0.00f),
            new Color(0.20f, 0.66f, 1.00f, 0.07f),
            new Color(0.34f, 0.78f, 1.00f, 0.22f),
            new Color(0.54f, 0.90f, 1.00f, 0.56f),
            new Color(0.78f, 0.96f, 1.00f, 0.88f),
            new Color(0.78f, 0.96f, 1.00f, 0.00f)
        };
        private static readonly float[] BarrierStops = { 0.00f, 0.28f, 0.56f, 0.80f, 0.94f, 1.00f, 1.06f };
        private static readonly Color[] BarrierColors =
        {
            new Color(0.14f, 0.62f, 1.00f, 0.00f),
            new Color(0.18f, 0.70f, 1.00f, 0.09f),
            new Color(0.28f, 0.82f, 1.00f, 0.24f),
            new Color(0.46f, 0.92f, 1.00f, 0.48f),
            new Color(0.72f, 0.97f, 1.00f, 0.80f),
            new Color(0.98f, 1.00f, 1.00f, 0.98f),
            new Color(0.45f, 0.92f, 1.00f, 0.00f)
        };

        private void DrawPlayer(IRenderStateProvider state)
        {
            ShipState ship = state.Ship;
            if (ship == null) return;
            float t = state.ElapsedTime;

            if (ship.IsDestroyed)
            {
                float alpha = MathF.Max(0f, 1f - ship.DestructionAge / ShipConstants.DestructionDuration);
                if (alpha > 0.01f)
                {
                    Vector2 dp = ToV2(ship.Position);
                    float r = ShipConstants.Radius * (1f + ship.DestructionAge * 2.8f);
                    _batcher.AddSoftRadialHalo(dp, r * 1.45f, new Color(1f, 0.45f, 0.20f, alpha * 0.65f), 24, true, -0.20f, behind: true);
                    _batcher.AddSoftRadialHalo(dp, r * 0.68f, new Color(1f, 0.92f, 0.80f, alpha * 0.85f), 16, true, -0.205f);
                    _batcher.AddRing(dp, r, 4.5f, 36, new Color(1f, 0.55f, 0.25f, alpha), true, -0.21f);
                    for (int ray = 0; ray < 12; ray++)
                    {
                        float a = ray * (MathUtil.Tau / 12f) + ship.DestructionAge * 0.6f;
                        Vector2 dir = new Vector2(MathF.Cos(a), MathF.Sin(a));
                        float r0 = r * 0.25f;
                        float r1 = r * (ray % 2 == 0 ? 1.55f : 1.05f);
                        _batcher.AddFeatheredTaperQuad(dp + dir * r0, dp + dir * r1, 3.2f * alpha, 0.2f,
                            new Color(1f, 0.86f, 0.56f, alpha * 0.85f), new Color(1f, 0.42f, 0.16f, 0f), true, -0.215f);
                    }
                }
                return;
            }

            float blinkAlpha = 1f;
            float blinkFlash = 0f;
            if (ship.IsInvulnerable)
            {
                float elapsed = MathF.Max(0f, ship.InvulnDuration - ship.InvulnTimer);
                int cycle = (int)MathF.Floor((elapsed + 1e-6f) / ShipConstants.InvulnBlinkInterval) % 2;
                blinkAlpha = cycle == 0 ? 1f : 0.22f;
                blinkFlash = cycle == 0 ? 0.85f : 0f;
            }

            float shipRotRad = ship.Angle - MathUtil.Pi * 0.5f;
            float odMix = 0f;
            if (ship.OverdriveActive)
            {
                float s = MathF.Sin(t * 28f);
                odMix = 0.30f + 0.65f * s * s;
            }
            else if (ship.OverdriveExhausted)
            {
                float s = MathF.Sin(t * 10f);
                odMix = 0.15f + 0.35f * s * s;
            }

            // Phase shift departure ghost, rift streaks, origin/arrival rings
            if (ship.PhaseShiftActive)
            {
                float p = ship.PhaseShiftDuration > 0f ? MathUtil.Clamp(ship.PhaseShiftElapsed / ship.PhaseShiftDuration, 0f, 1f) : 0.5f;
                float outAlpha = MathF.Pow(1f - p, 1.8f);
                Vector2 orig = ToV2(ship.PhaseShiftOrigin);
                Vector2 dest = ToV2(ship.Position);
                LoveHullGeometry.DrawSeraphGhost(_batcher, orig, shipRotRad, new Color(0.45f, 0.92f, 1f), outAlpha * 0.55f, 1f, -0.105f);
                _batcher.AddRing(orig, 18f + 26f * p, 2.2f, 24, new Color(0.45f, 0.92f, 1f, outAlpha * 0.72f), true, -0.11f);
                _batcher.AddRing(dest, 34f * (1f - 0.55f * p), 1.8f, 24, new Color(0.72f, 0.98f, 1f, (1f - p * 0.5f) * 0.75f), true, -0.11f);
                Vector2 d = dest - orig;
                if (d.sqrMagnitude > 1f)
                {
                    Vector2 perp = new Vector2(-d.y, d.x).normalized;
                    for (int k = -2; k <= 2; k++)
                    {
                        Vector2 off = perp * (k * 5.5f);
                        float lw = k == 0 ? 2.6f : 1.2f;
                        float la = (k == 0 ? 0.65f : 0.35f) * (1f - p * 0.7f);
                        _batcher.AddLine(orig + off, dest + off, lw, new Color(0.45f, 0.92f, 1f, la), true, -0.108f);
                    }
                }
                blinkAlpha *= MathF.Pow(p, 0.75f);
            }

            // Boost pulse ring & fail misfire cloud
            if (ship.BoostRemaining > 0f && ship.BoostRemaining > ship.BoostDuration - 0.20f)
            {
                float age = MathF.Max(0f, ship.BoostDuration - ship.BoostRemaining);
                float flash = MathUtil.Clamp(1f - age / 0.20f, 0f, 1f);
                _batcher.AddRing(ToV2(ship.BoostOrigin), 22f + age * 260f, 1.0f + flash * 2.0f, 32, new Color(0.38f, 0.83f, 1f, flash * 0.55f), true, -0.11f);
            }
            if (ship.BoostFailTimer > 0f)
            {
                float p = MathUtil.Clamp(1f - ship.BoostFailTimer / 0.44f, 0f, 1f);
                float fade = MathF.Pow(1f - p, 1.5f);
                float backAng = ship.BoostFailAngle + MathUtil.Pi;
                for (int k = 0; k < 8; k++)
                {
                    float spread = ((k - 3.5f) / 3.5f) * 0.78f;
                    Vec2 off = Vec2.FromAngle(backAng + spread) * (14f + p * 48f);
                    _batcher.AddSoftRadialHalo(ToV2(ship.BoostFailOrigin + off), 18f + p * 18f, new Color(0.28f, 0.05f, 0.04f, 0.32f * fade), 14, false, -0.115f);
                    _batcher.AddSoftRadialHalo(ToV2(ship.BoostFailOrigin + off), 14f + p * 14f, new Color(1.0f, 0.24f, 0.14f, 0.38f * fade), 12, true, -0.112f, behind: true);
                }
                Vector2 fp = ToV2(ship.Position);
                _batcher.AddRing(fp, ship.HitRadius + 4f, 4.5f, 28, new Color(1f, 0.18f, 0.14f, 0.34f * fade), true, -0.12f);
                _batcher.AddRing(fp, ship.HitRadius + 4f, 1.8f, 28, new Color(1f, 0.62f, 0.28f, 0.85f * fade), true, -0.122f);
            }

            Span<Vec2> offsets = stackalloc Vec2[4];
            int count = state.Arena.GetBoundaryOffsets(ship.Position, ship.HitRadius + 28f, offsets);
            float pulse = 0.92f + 0.08f * MathF.Sin(t * 4.5f);

            for (int i = 0; i < count; i++)
            {
                Vec2 p = ship.Position + offsets[i];
                Vector2 pv = ToV2(p);

                // 1. Feathered aim laser line BEHIND ship hull (matching turret_render.lua:872-992)
                if (i == 0 && state.Turret != null)
                {
                    bool lowBat = state.Turret.LowBatteryFlashTimer > 0f;
                    float redMix = lowBat ? MathUtil.Clamp(state.Turret.LowBatteryFlashTimer / 0.25f, 0f, 1f) : 0f;
                    float widthBoost = 1f + 0.25f * redMix;
                    float alphaBoost = 1f + 0.30f * redMix;
                    float aimLen = state.Arena.Width * 0.30f;
                    Vec2 aimDir = Vec2.FromAngle(state.Turret.Angle);
                    Vector2 aimEnd = ToV2(p + aimDir * aimLen);
                    float aimPulse = 0.88f + 0.12f * MathF.Sin(t * 6f);

                    Color outerBase = Color.Lerp(new Color(0.18f, 0.78f, 1.0f), new Color(1.0f, 0.22f, 0.22f), redMix);
                    Color innerBase = Color.Lerp(new Color(0.45f, 0.92f, 1.0f), new Color(1.0f, 0.42f, 0.34f), redMix);
                    Color coreBase = Color.Lerp(new Color(0.78f, 0.97f, 1.0f), new Color(1.0f, 0.84f, 0.80f), redMix);

                    const int aimSegs = 12;
                    for (int s = 0; s < aimSegs; s++)
                    {
                        float u0 = s / (float)aimSegs;
                        float u1 = (s + 1) / (float)aimSegs;
                        Vector2 q0 = Vector2.Lerp(pv, aimEnd, u0);
                        Vector2 q1 = Vector2.Lerp(pv, aimEnd, u1);
                        float fade0 = MathF.Pow(1f - u0, 1.45f);
                        float fade1 = MathF.Pow(1f - u1, 1.45f);
                        float tw0 = 1f - 0.35f * u0;
                        float tw1 = 1f - 0.35f * u1;

                        _batcher.AddFeatheredTaperQuad(q0, q1, 7.5f * widthBoost * tw0, 7.5f * widthBoost * tw1,
                            new Color(outerBase.r, outerBase.g, outerBase.b, 0.20f * aimPulse * alphaBoost * fade0 * blinkAlpha),
                            new Color(outerBase.r, outerBase.g, outerBase.b, 0.20f * aimPulse * alphaBoost * fade1 * blinkAlpha),
                            additive: true, z: -0.048f, behind: true);
                        _batcher.AddFeatheredTaperQuad(q0, q1, 3.0f * widthBoost * tw0, 3.0f * widthBoost * tw1,
                            new Color(innerBase.r, innerBase.g, innerBase.b, 0.30f * aimPulse * alphaBoost * fade0 * blinkAlpha),
                            new Color(innerBase.r, innerBase.g, innerBase.b, 0.30f * aimPulse * alphaBoost * fade1 * blinkAlpha),
                            additive: true, z: -0.045f, behind: true);
                        _batcher.AddFeatheredTaperQuad(q0, q1, 1.35f * widthBoost * (1f - 0.45f * u0), 1.35f * widthBoost * (1f - 0.45f * u1),
                            new Color(coreBase.r, coreBase.g, coreBase.b, 0.50f * alphaBoost * MathF.Pow(1f - u0, 1.35f) * blinkAlpha),
                            new Color(coreBase.r, coreBase.g, coreBase.b, 0.50f * alphaBoost * MathF.Pow(1f - u1, 1.35f) * blinkAlpha),
                            additive: false, z: -0.042f);
                    }
                }

                // 2. Thruster plumes (NO flame when idle — exact LÖVE2D parity!)
                bool isBoosting = ship.BoostLevel > 0.01f;
                if (isBoosting)
                {
                    float boost = ship.BoostLevel;
                    float trail = (86f + 14f * MathF.Sin(t * 96f)) * boost;
                    bool fireBurn = ship.BoostFlame != null && ship.BoostFlame.Damage > 0f;
                    Color bOuter = fireBurn ? new Color(1.0f, 0.36f, 0.12f, 0.62f * blinkAlpha) : new Color(0.14f, 0.57f, 1.0f, 0.24f * boost * blinkAlpha);
                    Color bMid = fireBurn ? new Color(1.0f, 0.78f, 0.26f, 0.88f * blinkAlpha) : new Color(0.24f, 0.84f, 1.0f, 0.78f * blinkAlpha);
                    Color bCore = new Color(0.96f, 1.0f, 1.0f, 0.96f * blinkAlpha);

                    Vector2 haloPos = _batcher.TransformLovePoint(pv, shipRotRad, 0f, 22f + trail * 0.22f);
                    _batcher.AddSoftRadialHalo(haloPos, 28f + trail * 0.28f, new Color(bOuter.r, bOuter.g, bOuter.b, 0.42f * blinkAlpha), 16, true, -0.055f, behind: true);
                    foreach (float nx in new[] { -3.0f, 3.0f })
                    {
                        _batcher.AddTransformedFilledPolyLove(pv, shipRotRad, new[] { nx - 3.6f, 16.8f, nx, 16.8f + trail, nx + 3.6f, 16.8f }, bMid, true, -0.058f, 1f, behind: true);
                        _batcher.AddTransformedFilledPolyLove(pv, shipRotRad, new[] { nx - 1.8f, 16.8f, nx, 16.8f + trail * 0.58f, nx + 1.8f, 16.8f }, bCore, true, -0.060f, 1f, behind: true);
                    }
                    // Twin wingtip slipstream lines
                    foreach (float side in new[] { -1f, 1f })
                    {
                        _batcher.AddTransformedLocalLineLove(pv, shipRotRad, side * 10f, 18f, side * 11f, 25f + 0.66f * trail,
                            1.6f, new Color(0.48f, 0.90f, 1.0f, 0.65f * boost * blinkAlpha), true, -0.056f, 1f, behind: true);
                    }
                }
                else if (ship.Accelerating)
                {
                    float flame = 23f + 5f * MathF.Sin(t * 57f) + 3f * MathF.Sin(t * 31f);
                    Vector2 glowPos = _batcher.TransformLovePoint(pv, shipRotRad, 0f, 22f + flame * 0.25f);
                    _batcher.AddSoftRadialHalo(glowPos, flame * 0.72f + 7f, new Color(0.18f, 0.74f, 1.0f, 0.18f * blinkAlpha), 14, true, -0.055f, behind: true);
                    foreach (float nx in new[] { -3.0f, 3.0f })
                    {
                        _batcher.AddTransformedFilledPolyLove(pv, shipRotRad, new[] { nx - 2.6f, 16.8f, nx, 16.8f + flame, nx + 2.6f, 16.8f }, new Color(0.16f, 0.62f, 1.0f, 0.78f * blinkAlpha), true, -0.057f, 1f, behind: true);
                        _batcher.AddTransformedFilledPolyLove(pv, shipRotRad, new[] { nx - 1.7f, 16.8f, nx, 16.8f + flame * 0.68f, nx + 1.7f, 16.8f }, new Color(0.48f, 0.96f, 1.0f, 0.92f * blinkAlpha), true, -0.058f, 1f, behind: true);
                        _batcher.AddTransformedFilledPolyLove(pv, shipRotRad, new[] { nx - 1.0f, 16.8f, nx, 16.8f + flame * 0.42f, nx + 1.0f, 16.8f }, new Color(0.96f, 1.0f, 1.0f, 1.0f * blinkAlpha), true, -0.060f, 1f, behind: true);
                    }
                }

                // 3. Exact 1:1 luminous solid SERAPH ship (contour bloom behind, crisp plates on alpha pass)
                LoveHullGeometry.DrawSeraphShip(_batcher, pv, shipRotRad, blinkAlpha, ship.OverdriveActive, 1f, -0.10f, blinkFlash, odMix, pulse);

                if (odMix > 0.05f)
                {
                    float ringW = ship.OverdriveActive ? 3.0f : 1.8f;
                    float ringA = (ship.OverdriveActive ? 0.75f : 0.45f) * odMix * blinkAlpha;
                    _batcher.AddRing(pv, ship.HitRadius + 5f, ringW, 32, new Color(1f, 0.18f, 0.16f, ringA), true, -0.105f);
                }

                // 4. Exact 6-stop inward-fading shield rim gradient + specular highlight (NO center fill covering ship!)
                if (ship.HasShield)
                {
                    float inwardDepth = MathF.Min(9.5f, ship.HitRadius * 0.32f);
                    float rIn = ship.HitRadius - inwardDepth;
                    float rOut = ship.HitRadius + inwardDepth * 0.08f;
                    Color[] cols = new Color[ShieldRingColors.Length];
                    for (int s = 0; s < ShieldRingColors.Length; s++)
                    {
                        cols[s] = new Color(ShieldRingColors[s].r, ShieldRingColors[s].g, ShieldRingColors[s].b, ShieldRingColors[s].a * blinkAlpha);
                    }
                    _batcher.AddRingGradient(pv, rIn, rOut, 48, ShieldRingStops, cols, additive: true, z: -0.08f);
                    _batcher.AddArc(pv, ship.HitRadius, ship.Angle - MathUtil.Pi * 0.25f, ship.Angle + MathUtil.Pi * 0.25f,
                        1.2f, 14, new Color(0.85f, 0.98f, 1.0f, 0.42f * blinkAlpha), true, -0.085f);
                }

                // 5. Kinetic Barrier (7-stop radial depth gradient with smoothstep tip fade)
                if (ship.DirectionalBarrierActive)
                {
                    float r = ship.HitRadius + 18f;
                    float a0 = ship.DirectionalBarrierAngle - ship.DirectionalBarrierHalfAngleRad;
                    float a1 = ship.DirectionalBarrierAngle + ship.DirectionalBarrierHalfAngleRad;
                    Color[] bCols = new Color[BarrierColors.Length];
                    for (int s = 0; s < BarrierColors.Length; s++)
                    {
                        bCols[s] = new Color(BarrierColors[s].r, BarrierColors[s].g, BarrierColors[s].b, BarrierColors[s].a * blinkAlpha);
                    }
                    _batcher.AddArcGradient(pv, r - 18f, r + 1.1f, a0, a1, 28, BarrierStops, bCols, additive: true, z: -0.13f);
                }

                // 6. Subtle momentum vector needle + dot, evade ring, braking arc
                if (i == 0 && ship.Speed > 25f)
                {
                    float spdFrac = ship.MaxSpeed > 0f ? MathUtil.Clamp(ship.Speed / ship.MaxSpeed, 0f, 1.4f) : 0f;
                    Vector2 vDir = ToV2(ship.Velocity.Normalized);
                    Vector2 mStart = pv + vDir * 29f;
                    Vector2 mEnd = pv + vDir * (36f + 30f * spdFrac);
                    Color mCol = new Color(0.40f, 0.85f, 0.92f, 0.23f * blinkAlpha);
                    _batcher.AddLine(mStart, mEnd, 1.2f, mCol, false, -0.05f);
                    _batcher.AddFilledCircle(mEnd, 2.8f, 8, mCol, false, -0.05f);
                }
                if (ship.EvadeFlashTimer > 0f)
                {
                    float ef = MathUtil.Clamp(ship.EvadeFlashTimer / 0.20f, 0f, 1f);
                    _batcher.AddRing(pv, ship.HitRadius + 6f + (1f - ef) * 14f, 2.2f, 28, new Color(0.45f, 0.95f, 1f, ef * 0.82f), true, -0.14f);
                }
                if (ship.Braking && ship.Speed > 20f)
                {
                    float bAng = ship.Velocity.ToAngle() + MathUtil.Pi;
                    _batcher.AddArc(pv, ship.HitRadius + 7f, bAng - 0.72f, bAng + 0.72f, 4.5f, 16, new Color(1.0f, 0.68f, 0.24f, 0.30f * blinkAlpha), true, -0.12f);
                    _batcher.AddArc(pv, ship.HitRadius + 7f, bAng - 0.72f, bAng + 0.72f, 2.2f, 16, new Color(1.0f, 0.88f, 0.52f, 0.80f * blinkAlpha), true, -0.125f);
                }

                // 7. Railgun charge arc + glow + full-charge dot
                if (i == 0 && state.Turret != null && state.Turret.ActiveChargeRatio > 0.01f)
                {
                    float cr = MathUtil.Clamp(state.Turret.ActiveChargeRatio, 0f, 1f);
                    float span = MathUtil.Pi * 1.15f * cr;
                    Vector2 orbPos = _batcher.TransformLovePoint(pv, shipRotRad, 0f, -6f);
                    _batcher.AddSoftRadialHalo(orbPos, (11f + 8f * cr) * 0.85f, new Color(0.32f, 0.88f, 1f, 0.55f * cr), 12, true, -0.14f);
                    Color cc = Color.Lerp(new Color(0.28f, 0.86f, 1f, 0.85f), new Color(1f, 0.95f, 0.65f, 0.98f), cr);
                    _batcher.AddArc(pv, 17f, state.Turret.Angle - span * 0.5f, state.Turret.Angle + span * 0.5f, 2.4f, 20, cc, true, -0.145f);
                    if (cr >= 0.98f)
                    {
                        Vector2 tipDot = _batcher.TransformLovePoint(pv, shipRotRad, 0f, -14f);
                        _batcher.AddFilledCircle(tipDot, 3.2f, 8, Color.white, true, -0.15f);
                    }
                }
            }
        }

        private void DrawWarpGates(IRenderStateProvider state)
        {
            StageTransitionState tr = state.Transition;
            if (tr == null || !tr.GatesActive) return;
            float t = state.ElapsedTime;
            float fade = MathUtil.Clamp(tr.GatesAge / 0.35f, 0f, 1f);
            float fInv = 1f - fade;
            fade = 1f - fInv * fInv * fInv;
            Vec2 shipPos = state.Ship != null ? state.Ship.Position : new Vec2(state.ArenaWidth * 0.5f, state.ArenaHeight * 0.5f);

            for (int i = 0; i < tr.Gates.Count; i++)
            {
                var g = tr.Gates[i];
                float dist = (shipPos - g.Position).Length;
                float near = MathUtil.Clamp(1f - dist / 200f, 0f, 1f);
                float pulse = 0.72f + 0.28f * MathF.Sin(t * 5.2f + g.Index * 1.9f);
                Color c = new Color(g.Reward.R, g.Reward.G, g.Reward.B, 1f);

                bool horiz = g.Edge == "top" || g.Edge == "bottom";
                float hw = g.Width * 0.5f;
                Vector2 a = horiz ? new Vector2(g.Position.X - hw, g.Position.Y) : new Vector2(g.Position.X, g.Position.Y - hw);
                Vector2 b = horiz ? new Vector2(g.Position.X + hw, g.Position.Y) : new Vector2(g.Position.X, g.Position.Y + hw);
                Vector2 outDir = new Vector2(g.OutwardDir.X, g.OutwardDir.Y);
                Vector2 inDir = -outDir;
                Vector2 mid = (a + b) * 0.5f;

                // Inward glowing aperture strip
                float glowDepth = 22f + 12f * near;
                Color glowEdge = new Color(c.r, c.g, c.b, (0.24f + 0.18f * near) * pulse * fade);
                Color glowZero = new Color(c.r, c.g, c.b, 0f);
                _batcher.AddFilledGradientPoly(new[] { a, b, b + inDir * glowDepth, a + inDir * glowDepth },
                    new[] { glowEdge, glowEdge, glowZero, glowZero }, true, -0.075f, behind: true);

                // Boundary beam + 72% white core beam + end pylons
                _batcher.AddSoftRadialHalo(mid, g.Width * 0.58f, new Color(c.r, c.g, c.b, (0.22f + 0.12f * near) * fade), 20, true, -0.08f, behind: true);
                _batcher.AddLine(a, b, 4f + 2f * near, new Color(c.r, c.g, c.b, (0.85f + 0.15f * near) * fade), true, -0.09f);
                Vector2 ca = Vector2.Lerp(mid, a, 0.72f);
                Vector2 cb = Vector2.Lerp(mid, b, 0.72f);
                _batcher.AddLine(ca, cb, 1.8f, new Color(1f, 1f, 1f, 0.85f * pulse * fade), true, -0.095f);
                _batcher.AddFilledCircle(a, 5f, 10, new Color(c.r, c.g, c.b, 0.95f * fade), false, -0.10f);
                _batcher.AddFilledCircle(b, 5f, 10, new Color(c.r, c.g, c.b, 0.95f * fade), false, -0.10f);

                // 3 animated directional chevrons moving outward toward boundary
                Vector2 tangent = (b - a).normalized;
                for (int k = 0; k < 3; k++)
                {
                    float phase = (t * 1.9f + k * 0.33f) % 1f;
                    float distIn = (1f - phase) * 46f + 8f;
                    float caAlpha = MathF.Sin(phase * MathUtil.Pi) * (0.78f + 0.22f * near) * fade;
                    Vector2 tip = mid + inDir * (distIn - 6f);
                    Vector2 wingL = mid + inDir * (distIn + 6f) - tangent * 12f;
                    Vector2 wingR = mid + inDir * (distIn + 6f) + tangent * 12f;
                    Color cc = new Color(c.r, c.g, c.b, caAlpha);
                    _batcher.AddLine(wingL, tip, 2.2f, cc, true, -0.098f);
                    _batcher.AddLine(tip, wingR, 2.2f, cc, true, -0.098f);
                }
            }
        }

        private void DrawFeverWorld(IRenderStateProvider state)
        {
            GladiatorScoreSystem glad = state.Gladiator;
            if (glad == null) return;
            float t = state.ElapsedTime;

            // Ignition bursts (gold outer ring + magenta inner ring + 12 rotating rays)
            for (int i = 0; i < glad.FeverBursts.Count; i++)
            {
                var b = glad.FeverBursts[i];
                float p = b.Duration > 0f ? MathUtil.Clamp(b.Age / b.Duration, 0f, 1f) : 1f;
                float fade = 1f - p;
                float inv = 1f - p;
                float outerR = 24f + 210f * (1f - inv * inv);
                float innerR = 14f + 135f * p;
                Vector2 bp = ToV2(b.Position);
                _batcher.AddFilledCircle(bp, innerR * 0.65f, 20, new Color(1.0f, 0.78f, 0.25f, 0.16f * fade), true, -0.075f, behind: true);
                _batcher.AddRing(bp, outerR, 3.2f * fade + 0.8f, 32, new Color(1.0f, 0.84f, 0.34f, 0.85f * fade), true, -0.08f);
                _batcher.AddRing(bp, innerR, 2.0f * fade + 0.5f, 24, new Color(1.0f, 0.34f, 0.64f, 0.80f * fade), true, -0.082f);
                for (int r = 0; r < 12; r++)
                {
                    float a = t * 0.9f + r * (MathUtil.Tau / 12f);
                    Vector2 dir = new Vector2(MathF.Cos(a), MathF.Sin(a));
                    float r2 = outerR * (r % 2 == 0 ? 1.06f : 0.88f);
                    _batcher.AddLine(bp + dir * (innerR * 0.72f), bp + dir * r2, 1.8f, new Color(1.0f, 0.94f, 0.62f, 0.75f * fade), true, -0.084f);
                }
            }

            // Gold / magenta diamond sparks
            for (int i = 0; i < glad.FeverSparks.Count; i++)
            {
                var sp = glad.FeverSparks[i];
                float p = sp.Duration > 0f ? MathUtil.Clamp(sp.Age / sp.Duration, 0f, 1f) : 1f;
                float fade = 1f - p;
                float s = sp.Size;
                Color sc = sp.Gold ? new Color(1.0f, 0.88f, 0.38f, fade) : new Color(1.0f, 0.42f, 0.72f, fade);
                _batcher.AddTransformedFilledPolyLove(ToV2(sp.Position), t * 3f + i, new[] { 0f, -s * 1.4f, s, 0f, 0f, s * 1.4f, -s, 0f }, sc, true, -0.086f);
            }

            // Rotating golden & magenta arcs orbiting the ship during Fever
            if (glad.FeverAura > 0.005f && state.Ship != null && !state.Ship.IsDestroyed)
            {
                float aura = glad.FeverAura;
                float pulse = 0.82f + 0.18f * MathF.Sin(t * 10f);
                float baseR = state.Ship.HitRadius + 9f + MathF.Sin(t * 10f) * 2.5f;
                Vector2 sp = ToV2(state.Ship.Position);
                _batcher.AddSoftRadialHalo(sp, baseR + 12f, new Color(1.0f, 0.72f, 0.22f, 0.16f * aura * pulse), 20, true, -0.07f, behind: true);
                for (int k = 0; k < 4; k++)
                {
                    float a0 = t * 3.4f + k * (MathUtil.Tau / 4f);
                    _batcher.AddArc(sp, baseR, a0, a0 + 0.95f, 2.0f, 12, new Color(1.0f, 0.86f, 0.34f, 0.82f * aura), true, -0.088f);
                }
                for (int k = 0; k < 3; k++)
                {
                    float a0 = -t * 2.6f + k * (MathUtil.Tau / 3f);
                    _batcher.AddArc(sp, baseR + 6f, a0, a0 + 1.1f, 1.4f, 12, new Color(1.0f, 0.38f, 0.68f, 0.68f * aura), true, -0.089f);
                }
            }
        }

        private void DrawSlowFields(IRenderStateProvider state)
        {
            TurretState turret = state.Turret;
            if (turret == null) return;
            float t = state.ElapsedTime;
            const int segs = 72;
            var pts1 = new Vector2[segs];
            var pts2 = new Vector2[segs];

            for (int i = 0; i < turret.SlowFields.Count; i++)
            {
                var sf = turret.SlowFields[i];
                float fade = sf.Duration > 0f ? MathUtil.Clamp(1f - (sf.Age / sf.Duration), 0.1f, 1f) : 1f;
                Vector2 center = ToV2(sf.Position);
                _batcher.AddFilledCircle(center, sf.Radius, 40, new Color(0.36f, 0.26f, 0.94f, 0.09f * fade), true, -0.02f, behind: true);
                float surgeAngle = t * 2.4f + i * 1.7f;

                for (int k = 0; k < segs; k++)
                {
                    float a = k * (MathUtil.Tau / segs);
                    float w1 = MathF.Sin(a * 5f + t * 5.2f) * 3.2f
                             + MathF.Sin(a * 9f - t * 8.4f) * 1.8f
                             + MathF.Sin(a * 14f + t * 11.5f) * 0.9f;
                    float crest = MathF.Max(0f, MathF.Cos(a - surgeAngle));
                    float r1 = sf.Radius + w1 + crest * crest * 4.5f;
                    pts1[k] = center + new Vector2(MathF.Cos(a) * r1, MathF.Sin(a) * r1);

                    float w2 = MathF.Sin(a * 7f - t * 6.8f) * 2.8f + MathF.Cos(a * 12f + t * 9.5f) * 1.4f;
                    float r2 = sf.Radius + w2;
                    pts2[k] = center + new Vector2(MathF.Cos(a) * r2, MathF.Sin(a) * r2);
                }

                _batcher.AddPolyline(pts1, 14.0f, new Color(0.34f, 0.56f, 1.0f, 0.13f * fade), true, true, -0.024f, behind: true);
                _batcher.AddPolyline(pts1, 6.5f, new Color(0.56f, 0.58f, 1.0f, 0.34f * fade), true, true, -0.026f);
                _batcher.AddPolyline(pts2, 2.6f, new Color(0.46f, 0.86f, 1.0f, 0.55f * fade), true, true, -0.028f);
                _batcher.AddPolyline(pts1, 1.7f, new Color(0.90f, 0.96f, 1.0f, 0.86f * fade), true, true, -0.030f);
            }
        }

        private void DrawEnemies(IRenderStateProvider state)
        {
            EnemySystem enemies = state.Enemies;
            if (enemies == null) return;
            float t = state.ElapsedTime;

            var items = enemies.Items;
            for (int i = 0; i < items.Count; i++)
            {
                EnemyState e = items[i];
                if (e.Dead) continue;

                EnemySystem.GetDeathColor(e.Kind, out float r, out float g, out float b);
                Color palCol = new Color(r, g, b, 1f);
                Vector2 ep = ToV2(e.Position);
                float rotRad = e.Angle - MathUtil.Pi * 0.5f;

                if (e.Phase == "edge_warning")
                {
                    float px = MathUtil.Clamp(e.Position.X, 22f, state.ArenaWidth - 22f);
                    float py = MathUtil.Clamp(e.Position.Y, 22f, state.ArenaHeight - 22f);
                    Vector2 wp = new Vector2(px, py);
                    Vector2 inDir = new Vector2(MathF.Cos(e.Angle), MathF.Sin(e.Angle));
                    float warnPulse = 0.55f + 0.45f * MathF.Sin(t * 14f);
                    for (int d = 0; d < 4; d++)
                    {
                        float d0 = 14f + d * 15f;
                        _batcher.AddLine(wp + inDir * d0, wp + inDir * (d0 + 9f), 2.0f, new Color(1.0f, 0.28f, 0.24f, 0.72f * warnPulse), true, -0.09f);
                    }
                    Vector2 perp = new Vector2(-inDir.y, inDir.x);
                    for (int c = 0; c < 2; c++)
                    {
                        Vector2 tip = wp + inDir * (14f + c * 9f);
                        _batcher.AddLine(tip - inDir * 7f + perp * 6f, tip, c == 0 ? 2.2f : 1.5f,
                            c == 0 ? new Color(1.0f, 0.34f, 0.22f, 0.88f * warnPulse) : new Color(1.0f, 0.86f, 0.52f, 0.92f * warnPulse), true, -0.095f);
                        _batcher.AddLine(tip - inDir * 7f - perp * 6f, tip, c == 0 ? 2.2f : 1.5f,
                            c == 0 ? new Color(1.0f, 0.34f, 0.22f, 0.88f * warnPulse) : new Color(1.0f, 0.86f, 0.52f, 0.92f * warnPulse), true, -0.095f);
                    }
                    continue;
                }

                if (e.Phase == "warping")
                {
                    float dur = e.WarpDuration > 0f ? e.WarpDuration : 0.65f;
                    float p = MathUtil.Clamp(1f - e.PhaseRemaining / dur, 0f, 1f);
                    float ringR = Mathf.Lerp(58f, MathF.Max(14f, e.Radius), p);
                    float rot = t * 3.8f;
                    _batcher.AddSoftRadialHalo(ep, ringR * 1.45f, new Color(r, g, b, 0.28f * (0.4f + 0.6f * p)), 20, true, -0.065f, behind: true);
                    for (int k = 0; k < 4; k++)
                    {
                        float a0 = rot + k * (MathUtil.Pi * 0.5f);
                        _batcher.AddArc(ep, ringR, a0, a0 + MathUtil.Pi * 0.34f, 1.6f + 1.4f * p, 10, new Color(r, g, b, 0.88f), true, -0.08f);
                    }
                    float dR = ringR * 0.72f;
                    float dRot = -t * 2.4f;
                    float[] diamond = { 0f, -dR, dR, 0f, 0f, dR, -dR, 0f };
                    _batcher.AddTransformedOutlineLove(ep, dRot, diamond, 1.1f, new Color(1f, 0.95f, 1f, 0.65f), true, -0.082f);
                    // Growing holographic enemy silhouette
                    float sc = 0.45f + 0.55f * p;
                    Color holoFill = new Color(r, g, b, 0.14f + 0.28f * p);
                    Color holoRim = new Color(1f, 1f, 1f, 0.38f + 0.55f * p);
                    _batcher.AddTransformedFilledPolyLove(ep, rotRad, new[] { 0f, -14f, 11f, 11f, 0f, 6f, -11f, 11f }, holoFill, true, -0.085f, sc);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, new[] { 0f, -14f, 11f, 11f, 0f, 6f, -11f, 11f }, 1.1f, holoRim, true, -0.086f, sc);
                    if (p > 0.70f)
                    {
                        float flash = (p - 0.70f) / 0.30f;
                        _batcher.AddSoftRadialHalo(ep, 4f + 14f * flash, new Color(1f, 1f, 1f, flash * 0.85f), 12, true, -0.09f);
                    }
                    continue;
                }

                bool hitFlash = e.HitFlash > 0f;
                float pulse = 0.86f + 0.14f * MathF.Sin(t * 7.2f);
                float thrustAmt = MathUtil.Clamp(e.Thrust, 0f, 1.2f);

                if (e.Kind == 1)
                {
                    // Kind 1: WEDGE (SPEAR) — behind glow, crimson backing, nose-to-tail white->peach->coral gradient, thrusters
                    if (thrustAmt > 0.05f)
                    {
                        float fLen = (12f + 10f * thrustAmt) * (0.9f + 0.1f * MathF.Sin(t * 52f));
                        _batcher.AddTransformedFilledPolyLove(ep, rotRad, new[] { -3.2f, 9f, 0f, 9f + fLen, 3.2f, 9f },
                            new Color(1.0f, 0.42f, 0.24f, 0.72f * thrustAmt), true, -0.058f, 1f, behind: true);
                        _batcher.AddTransformedLocalLineLove(ep, rotRad, -9.8f, 11f, -10.8f, 11f + fLen * 0.75f, 1.2f, new Color(1f, 0.65f, 0.42f, 0.48f * thrustAmt), true, -0.057f, 1f, behind: true);
                        _batcher.AddTransformedLocalLineLove(ep, rotRad, 9.8f, 11f, 10.8f, 11f + fLen * 0.75f, 1.2f, new Color(1f, 0.65f, 0.42f, 0.48f * thrustAmt), true, -0.057f, 1f, behind: true);
                    }
                    _batcher.AddSoftRadialHalo(ep, 28f, new Color(1.0f, 0.42f, 0.29f, 0.32f * pulse), 20, true, -0.06f, behind: true);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.SpearBacking, 5.4f, new Color(1.0f, 0.32f, 0.24f, 0.16f * pulse), true, -0.088f, 1f, behind: true);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.SpearBacking, 2.4f, new Color(1.0f, 0.56f, 0.36f, 0.32f * pulse), true, -0.089f, 1f, behind: true);
                    _batcher.AddTransformedFilledPolyLove(ep, rotRad, LoveHullGeometry.SpearBacking,
                        hitFlash ? Color.white : new Color(0.729f, 0.176f, 0.275f, 0.96f), false, -0.095f);

                    Color noseCol = hitFlash ? Color.white : new Color(1.0f, 1.0f, 1.0f, 1f);
                    Color midCol = hitFlash ? Color.white : new Color(1.0f, 0.91f, 0.82f, 1f);
                    Color tipCol = hitFlash ? Color.white : new Color(1.0f, 0.588f, 0.471f, 1f);
                    var nosePts = new[]
                    {
                        _batcher.TransformLovePoint(ep, rotRad, 0f, -68f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, 18f * 0.28f, 12f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, -18f * 0.28f, 12f * 0.28f)
                    };
                    _batcher.AddFilledGradientPoly(nosePts, new[] { noseCol, midCol, midCol }, false, -0.10f);
                    var lwPts = new[]
                    {
                        _batcher.TransformLovePoint(ep, rotRad, -18f * 0.28f, 12f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, -33.5f * 0.28f, 36f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, -15f * 0.28f, 26.5f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, 0f, 11.5f * 0.28f)
                    };
                    _batcher.AddFilledGradientPoly(lwPts, new[] { midCol, tipCol, tipCol, midCol }, false, -0.10f);
                    var rwPts = new[]
                    {
                        _batcher.TransformLovePoint(ep, rotRad, 18f * 0.28f, 12f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, 0f, 11.5f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, 15f * 0.28f, 26.5f * 0.28f),
                        _batcher.TransformLovePoint(ep, rotRad, 33.5f * 0.28f, 36f * 0.28f)
                    };
                    _batcher.AddFilledGradientPoly(rwPts, new[] { midCol, midCol, tipCol, tipCol }, false, -0.10f);
                    Vector2 orb = _batcher.TransformLovePoint(ep, rotRad, 0f, 31f * 0.28f);
                    _batcher.AddSoftRadialHalo(orb, 6.2f, new Color(1.0f, 0.44f, 0.30f, 0.78f), 12, true, -0.105f);
                    _batcher.AddFilledCircle(orb, 1.9f, 8, Color.white, true, -0.11f);
                }
                else if (e.Kind == 2)
                {
                    // Kind 2: EQUILATERAL (BOLTTHROWER) — behind orchid-pink bloom across ALL 5 plates + twin thrusters + laser charge
                    if (thrustAmt > 0.05f)
                    {
                        float fLen = (10f + 8f * thrustAmt) * (0.9f + 0.1f * MathF.Sin(t * 48f));
                        foreach (float nx in new[] { -11.5f, 11.5f })
                        {
                            _batcher.AddTransformedFilledPolyLove(ep, rotRad, new[] { nx - 2.6f, 19f, nx, 19f + fLen, nx + 2.6f, 19f },
                                new Color(1.0f, 0.294f, 0.596f, 0.68f * thrustAmt), true, -0.058f, 1f, behind: true);
                        }
                    }
                    Color bloomCol = e.HasTelegraph ? new Color(1.0f, 0.42f, 0.52f, 1f) : new Color(1.0f, 0.294f, 0.596f, 1f);
                    _batcher.AddSoftRadialHalo(ep, 36f, new Color(bloomCol.r, bloomCol.g, bloomCol.b, 0.36f * pulse), 24, true, -0.06f, behind: true);
                    foreach (var layer in new[] { (7.5f, 0.10f), (4.2f, 0.20f), (2.0f, 0.32f) })
                    {
                        Color lc = new Color(bloomCol.r, bloomCol.g, bloomCol.b, layer.Item2 * pulse);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltJawLeftOutline, layer.Item1, lc, true, -0.09f, 1f, behind: true);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltJawRightOutline, layer.Item1, lc, true, -0.09f, 1f, behind: true);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltTailLeft, layer.Item1, lc, true, -0.09f, 1f, behind: true);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltTailRight, layer.Item1, lc, true, -0.09f, 1f, behind: true);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltBridge, layer.Item1, lc, true, -0.09f, 1f, behind: true);
                    }
                    _batcher.AddTransformedLocalLineLove(ep, rotRad, 0f, -19f, 0f, 3f, 1.5f, new Color(1.0f, 0.65f, 0.92f, 0.45f * pulse), true, -0.095f);

                    Color jawCol = hitFlash ? Color.white : new Color(0.961f, 0.839f, 1.0f, 1f);
                    Color tailCol = hitFlash ? Color.white : new Color(1.0f, 0.863f, 0.961f, 1f);
                    _batcher.AddTransformedFilledPolyLove(ep, rotRad, LoveHullGeometry.BoltJawLeftRail, jawCol, false, -0.10f);
                    foreach (var tooth in LoveHullGeometry.BoltJawLeftTeeth)
                        _batcher.AddTransformedFilledPolyLove(ep, rotRad, tooth, jawCol, false, -0.10f);
                    _batcher.AddTransformedFilledPolyLove(ep, rotRad, LoveHullGeometry.BoltJawRightRail, jawCol, false, -0.10f);
                    foreach (var tooth in LoveHullGeometry.BoltJawRightTeeth)
                        _batcher.AddTransformedFilledPolyLove(ep, rotRad, tooth, jawCol, false, -0.10f);
                    _batcher.AddTransformedFilledPolyLove(ep, rotRad, LoveHullGeometry.BoltTailLeft, tailCol, false, -0.10f);
                    _batcher.AddTransformedFilledPolyLove(ep, rotRad, LoveHullGeometry.BoltTailRight, tailCol, false, -0.10f);
                    _batcher.AddTransformedFilledPolyLove(ep, rotRad, LoveHullGeometry.BoltBridge, tailCol, false, -0.10f);

                    Color rim = new Color(1.0f, 0.96f, 1.0f, 0.88f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltJawLeftOutline, 0.80f, rim, false, -0.108f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltJawRightOutline, 0.80f, rim, false, -0.108f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltTailLeft, 0.80f, rim, false, -0.108f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltTailRight, 0.80f, rim, false, -0.108f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.BoltBridge, 0.80f, rim, false, -0.108f);

                    // Boltthrower laser charge lightning inside jaws
                    if (e.HasTelegraph && (e.Telegraph.Kind == "laser_track" || e.Telegraph.Kind == "laser_lock"))
                    {
                        float cp = MathUtil.Clamp(e.Telegraph.Progress, 0f, 1f);
                        Vector2 coreOrb = _batcher.TransformLovePoint(ep, rotRad, 0f, -7f);
                        _batcher.AddSoftRadialHalo(coreOrb, 8f + 12f * cp, new Color(1.0f, 0.35f, 0.72f, 0.55f + 0.35f * cp), 14, true, -0.112f);
                        _batcher.AddFilledCircle(coreOrb, 2.2f + 2.4f * cp, 8, Color.white, true, -0.115f);
                        Vector2 railS = _batcher.TransformLovePoint(ep, rotRad, 0f, 3f);
                        Vector2 railE = _batcher.TransformLovePoint(ep, rotRad, 0f, -21f);
                        uint seed = (uint)(e.Id * 197 + (int)(t * 36f));
                        _batcher.AddJaggedArc(railS, railE, 6, 3.2f * cp + 1.0f, seed, 1.5f + cp, new Color(1.0f, 0.84f, 0.96f, 0.92f), true, -0.116f);
                        if (e.Telegraph.Locked)
                        {
                            _batcher.AddRing(railE, Mathf.Lerp(14f, 4f, cp), 1.6f, 16, new Color(1.0f, 0.45f, 0.75f, 0.88f), true, -0.118f);
                        }
                    }
                }
                else if (e.Kind == 4)
                {
                    // Kind 4: SPINNER (VIOLET GYRE) — violet bloom behind + dark amethyst octagon + 4 rotating petals
                    float spin = t * 1.6f + e.Id * 0.7f;
                    _batcher.AddSoftRadialHalo(ep, 36f, new Color(0.82f, 0.34f, 1.0f, 0.30f * pulse), 20, true, -0.06f, behind: true);
                    float[] oct = new float[16];
                    for (int s = 0; s < 8; s++)
                    {
                        float a = s * (MathUtil.Tau / 8f);
                        oct[s * 2] = MathF.Cos(a) * 14.5f;
                        oct[s * 2 + 1] = MathF.Sin(a) * 14.5f;
                    }
                    for (int k = 0; k < 4; k++)
                    {
                        float pa = spin + k * (MathUtil.Pi * 0.5f);
                        float[] petal = { 0f, -21f, 5.2f, -12.5f, 0f, -5.5f, -5.2f, -12.5f };
                        _batcher.AddTransformedOutlineLove(ep, pa, petal, 6.5f, new Color(0.82f, 0.32f, 1.0f, 0.12f * pulse), true, -0.088f, 1f, behind: true);
                        _batcher.AddTransformedOutlineLove(ep, pa, petal, 3.2f, new Color(0.92f, 0.42f, 1.0f, 0.26f * pulse), true, -0.089f, 1f, behind: true);
                    }
                    _batcher.AddTransformedFilledPolyLove(ep, -spin * 0.5f, oct, hitFlash ? Color.white : new Color(0.20f, 0.08f, 0.30f, 0.98f), false, -0.095f);
                    _batcher.AddTransformedOutlineLove(ep, -spin * 0.5f, oct, 1.15f, new Color(0.86f, 0.66f, 1.0f, 0.92f), false, -0.096f);
                    for (int k = 0; k < 4; k++)
                    {
                        float pa = spin + k * (MathUtil.Pi * 0.5f);
                        float[] petal = { 0f, -21f, 5.2f, -12.5f, 0f, -5.5f, -5.2f, -12.5f };
                        _batcher.AddTransformedFilledPolyLove(ep, pa, petal, hitFlash ? Color.white : new Color(0.86f, 0.32f, 0.92f, 0.96f), false, -0.10f);
                        _batcher.AddTransformedOutlineLove(ep, pa, petal, 0.9f, new Color(1.0f, 0.88f, 1.0f, 0.90f), false, -0.102f);
                    }
                    _batcher.AddRing(ep, 7.2f, 1.6f, 18, new Color(1.0f, 0.42f, 0.78f, 0.92f), true, -0.106f);
                    _batcher.AddFilledCircle(ep, 3.6f, 10, new Color(1.0f, 0.92f, 1.0f, 0.98f), true, -0.108f);
                }
                else
                {
                    // Kind 3: OBTUSE (RAZOR SPECTRE) — triple thrusters + 3-pass crimson behind bloom + pastel fills
                    if (thrustAmt > 0.05f)
                    {
                        float fLen = (11f + 9f * thrustAmt) * (0.9f + 0.1f * MathF.Sin(t * 50f));
                        foreach (float nx in new[] { -14f, 0f, 14f })
                        {
                            _batcher.AddTransformedFilledPolyLove(ep, rotRad, new[] { nx - 2.6f, 8.5f, nx, 8.5f + fLen, nx + 2.6f, 8.5f },
                                new Color(1.0f, 0.24f, 0.26f, 0.72f * thrustAmt), true, -0.058f, 1f, behind: true);
                        }
                    }
                    Color bloomCol = new Color(1.0f, 0.169f, 0.227f, 1f);
                    _batcher.AddSoftRadialHalo(ep, 42f, new Color(bloomCol.r, bloomCol.g, bloomCol.b, 0.36f * pulse), 24, true, -0.06f, behind: true);
                    foreach (var layer in new[] { (8.5f, 0.11f), (4.8f, 0.20f), (2.2f, 0.34f) })
                    {
                        Color lc = new Color(bloomCol.r, bloomCol.g, bloomCol.b, layer.Item2 * pulse);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.ObtuseCoreOutline, layer.Item1, lc, true, -0.088f, 1f, behind: true);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.ObtuseCowlLeftOutline, layer.Item1, lc, true, -0.088f, 1f, behind: true);
                        _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.ObtuseCowlRightOutline, layer.Item1, lc, true, -0.088f, 1f, behind: true);
                    }
                    Color coreCol = hitFlash ? Color.white : new Color(1.0f, 0.804f, 0.788f, 1f);
                    Color cowlCol = hitFlash ? Color.white : new Color(1.0f, 0.612f, 0.596f, 1f);
                    foreach (var p in LoveHullGeometry.ObtuseCoreFills)
                        _batcher.AddTransformedFilledPolyLove(ep, rotRad, p, coreCol, false, -0.10f);
                    foreach (var p in LoveHullGeometry.ObtuseCowlLeftFills)
                        _batcher.AddTransformedFilledPolyLove(ep, rotRad, p, cowlCol, false, -0.10f);
                    foreach (var p in LoveHullGeometry.ObtuseCowlRightFills)
                        _batcher.AddTransformedFilledPolyLove(ep, rotRad, p, cowlCol, false, -0.10f);
                    Color rim = new Color(1.0f, 0.910f, 0.902f, 0.90f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.ObtuseCoreOutline, 0.9f, rim, false, -0.108f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.ObtuseCowlLeftOutline, 0.9f, rim, false, -0.108f);
                    _batcher.AddTransformedOutlineLove(ep, rotRad, LoveHullGeometry.ObtuseCowlRightOutline, 0.9f, rim, false, -0.108f);
                }

                // EMP stun electric cyan ring + 3 rotating arcs
                if (e.EmpTimer > 0f)
                {
                    _batcher.AddRing(ep, e.Radius + 5f, 1.8f, 20, new Color(0.32f, 0.88f, 1.0f, 0.78f), true, -0.115f);
                    for (int k = 0; k < 3; k++)
                    {
                        float ea = t * 5.2f + k * (MathUtil.Tau / 3f);
                        _batcher.AddArc(ep, e.Radius + 8f, ea, ea + 0.85f, 1.6f, 8, new Color(0.68f, 0.96f, 1.0f, 0.92f), true, -0.118f);
                    }
                }
                if (hitFlash)
                {
                    _batcher.AddRing(ep, e.Radius + 2f, 2.0f, 18, new Color(1f, 1f, 1f, 0.85f), true, -0.116f);
                }

                // Kind-specific overhead HP bar (24 / 32 / 44px, dark frame + subtle white rim)
                if (e.MaxHp > 0f && e.Hp < e.MaxHp)
                {
                    float frac = MathUtil.Clamp(e.Hp / e.MaxHp, 0f, 1f);
                    float bw = e.Kind == 1 ? 24f : (e.Kind == 3 ? 44f : 32f);
                    float bh = 3.5f;
                    float bx = ep.x - bw * 0.5f;
                    float by = ep.y + e.Radius + 10f;
                    _batcher.AddQuad(new Vector2(bx - 1f, by - 1f), new Vector2(bx + bw + 1f, by + bh + 1f), new Color(0.03f, 0.04f, 0.08f, 0.82f), false, -0.12f);
                    _batcher.AddLine(new Vector2(bx - 1f, by + bh + 1f), new Vector2(bx + bw + 1f, by + bh + 1f), 0.7f, new Color(1f, 1f, 1f, 0.25f), false, -0.121f);
                    _batcher.AddLine(new Vector2(bx - 1f, by - 1f), new Vector2(bx + bw + 1f, by - 1f), 0.7f, new Color(1f, 1f, 1f, 0.25f), false, -0.121f);
                    Color hpCol = e.Kind == 4
                        ? new Color(0.84f, 0.42f, 1.0f, 0.96f)
                        : (e.Kind == 3
                            ? Color.Lerp(new Color(1.0f, 0.34f, 0.32f), new Color(1.0f, 0.76f, 0.40f), frac)
                            : Color.Lerp(new Color(1.0f, 0.26f, 0.24f), new Color(1.0f, 0.52f, 0.28f), frac));
                    _batcher.AddQuad(new Vector2(bx, by), new Vector2(bx + MathF.Max(2f, bw * frac), by + bh), hpCol, false, -0.122f);
                }

                // 6 distinct telegraph visuals matching src/combat/enemies_render.lua:724-794
                if (e.HasTelegraph)
                {
                    float tp = MathUtil.Clamp(e.Telegraph.Progress, 0f, 1f);
                    string tk = e.Telegraph.Kind ?? "laser_track";
                    if (tk == "laser_track" || tk == "laser_lock")
                    {
                        Vec2 d = Vec2.FromAngle(e.Telegraph.Angle);
                        Vector2 p1 = ep + new Vector2(d.X, d.Y) * 720f;
                        float cw = 3.2f + 3.6f * tp;
                        _batcher.AddFeatheredTaperQuad(ep, p1, cw, cw * 0.3f,
                            new Color(1f, 0.24f, 0.56f, e.Telegraph.Locked ? 0.58f : 0.32f), new Color(1f, 0.24f, 0.56f, 0f), true, -0.06f);
                        _batcher.AddFeatheredTaperQuad(ep, p1, 1.0f + 0.75f * tp, 0.2f,
                            new Color(1f, 0.90f, 0.96f, e.Telegraph.Locked ? 0.92f : 0.52f), new Color(1f, 0.90f, 0.96f, 0f), false, -0.062f);
                    }
                    else if (tk == "dive")
                    {
                        Vec2 d = Vec2.FromAngle(e.Telegraph.Angle);
                        Vector2 p1 = ep + new Vector2(d.X, d.Y) * 300f;
                        _batcher.AddFeatheredTaperQuad(ep, p1, 3.6f, 0.6f,
                            new Color(1f, 0.42f, 0.20f, 0.46f * (0.5f + 0.5f * tp)), new Color(1f, 0.42f, 0.20f, 0f), true, -0.06f);
                        _batcher.AddFeatheredTaperQuad(ep, p1, 1.25f, 0.2f,
                            new Color(1f, 0.88f, 0.65f, 0.72f * tp), new Color(1f, 0.88f, 0.65f, 0f), false, -0.062f);
                    }
                    else if (tk == "salvo")
                    {
                        float ar = e.Radius + 12f - 7f * tp;
                        float half = 42f * Mathf.Deg2Rad;
                        _batcher.AddArc(ep, ar, e.Telegraph.Angle - half, e.Telegraph.Angle + half, 1.8f, 14, new Color(1f, 0.78f, 0.30f, 0.78f * (0.4f + 0.6f * tp)), true, -0.065f);
                    }
                    else if (tk == "curtain")
                    {
                        float cr = Mathf.Lerp(26f, 10f, tp);
                        _batcher.AddRing(ep, cr, 1.6f, 20, new Color(1f, 0.76f, 0.28f, 0.72f * tp), true, -0.065f);
                        _batcher.AddArc(ep, cr + 7f, e.Telegraph.Angle - 0.62f, e.Telegraph.Angle + 0.62f, 1.8f, 12, new Color(1f, 0.88f, 0.50f, 0.85f * tp), true, -0.066f);
                    }
                    else if (tk == "spiral")
                    {
                        for (int k = 0; k < 4; k++)
                        {
                            float sa = e.Telegraph.Angle + t * 4.5f + k * (MathUtil.Pi * 0.5f);
                            _batcher.AddLine(ep, ep + new Vector2(MathF.Cos(sa), MathF.Sin(sa)) * 28f, 1.6f, new Color(0.84f, 0.44f, 1f, 0.78f * tp), true, -0.065f);
                        }
                    }
                    else if (tk == "ring")
                    {
                        float rr = e.Radius + 18f - 10f * tp;
                        for (int k = 0; k < 8; k++)
                        {
                            float ra = t * 2.5f + k * (MathUtil.Tau / 8f);
                            _batcher.AddArc(ep, rr, ra, ra + 0.36f, 1.8f, 4, new Color(0.88f, 0.46f, 1f, 0.82f * tp), true, -0.065f);
                        }
                    }
                }
            }

            var bursts = enemies.DeathBursts;
            for (int i = 0; i < bursts.Count; i++)
            {
                var db = bursts[i];
                float bt = db.Duration > 0f ? MathUtil.Clamp(db.Age / db.Duration, 0f, 1f) : 0f;
                float fade = 1f - bt;
                float radius = db.MaxRadius * (0.28f + 0.72f * bt);
                Vector2 bp = ToV2(db.Position);
                _batcher.AddSoftRadialHalo(bp, radius * 1.2f, new Color(db.R, db.G, db.B, 0.46f * fade), 22, true, -0.085f, behind: true);
                _batcher.AddFilledCircle(bp, radius * 0.72f, 18, new Color(db.R, db.G, db.B, 0.16f * fade), true, -0.086f);
                _batcher.AddFilledCircle(bp, db.MaxRadius * 0.28f * fade, 14, new Color(1f, 0.94f, 0.82f, 0.75f * fade), true, -0.088f);
                _batcher.AddRing(bp, radius, 2.4f * fade + 0.6f, 28, new Color(1f, 0.96f, 0.92f, 0.72f * fade), true, -0.095f);
            }

            var particles = enemies.DeathParticles;
            for (int i = 0; i < particles.Count; i++)
            {
                var dp = particles[i];
                float pt = dp.Lifetime > 0f ? MathUtil.Clamp(dp.Age / dp.Lifetime, 0f, 1f) : 0f;
                float fade = 1f - pt;
                Color pc = new Color(dp.R, dp.G, dp.B, 0.92f * fade);
                Vector2 p = ToV2(dp.Position);
                if (dp.IsShard)
                {
                    float[] tri = { 0f, -dp.Size * 1.15f, dp.Size * 0.68f, dp.Size * 0.75f, -dp.Size * 0.68f, dp.Size * 0.75f };
                    _batcher.AddTransformedFilledPolyLove(p, dp.Angle, tri, new Color(dp.R, dp.G, dp.B, 0.72f * fade), false, -0.09f);
                    _batcher.AddTransformedOutlineLove(p, dp.Angle, tri, 0.9f, new Color(1f, 0.96f, 0.92f, 0.82f * fade), false, -0.091f);
                }
                else
                {
                    Vector2 tail = p - new Vector2(dp.Velocity.X, dp.Velocity.Y) * 0.032f;
                    _batcher.AddLine(tail, p, MathF.Max(1.0f, dp.Size * 0.65f), pc, true, -0.09f);
                    _batcher.AddFilledCircle(p, MathF.Max(1.0f, dp.Size * 0.42f), 6, new Color(1f, 0.98f, 0.94f, 0.92f * fade), true, -0.092f);
                }
            }
        }

        private void DrawBoss(IRenderStateProvider state)
        {
            BossSystem bosses = state.Bosses;
            if (bosses == null) return;
            float t = state.ElapsedTime;

            for (int i = 0; i < bosses.Portals.Count; i++)
            {
                var p = bosses.Portals[i];
                Vector2 pos = ToV2(p.Position);
                float pr = p.Radius * p.Open;
                _batcher.AddSoftRadialHalo(pos, pr * 1.5f, new Color(p.R, p.G, p.B, 0.36f), 24, true, -0.06f, behind: true);
                _batcher.AddFilledCircle(pos, pr * 0.78f, 20, new Color(0.04f, 0.02f, 0.08f, 0.92f), false, -0.065f);
                _batcher.AddRing(pos, pr * 0.78f, 1.5f, 20, new Color(p.CoreR, p.CoreG, p.CoreB, 0.78f), true, -0.068f);
                for (int k = 0; k < 8; k++)
                {
                    float a = t * 1.4f + k * (MathUtil.Tau / 8f);
                    float[] spike = { 0f, -pr * 1.15f, pr * 0.14f, -pr * 0.72f, -pr * 0.14f, -pr * 0.72f };
                    _batcher.AddTransformedFilledPolyLove(pos, a, spike, new Color(p.R, p.G, p.B, 0.65f), true, -0.069f);
                }
                for (int k = 0; k < 3; k++)
                {
                    float a0 = t * 2.2f + k * (MathUtil.Tau / 3f);
                    _batcher.AddArc(pos, pr, a0, a0 + 1.3f, 6.5f, 10, new Color(p.R, p.G, p.B, 0.30f), true, -0.07f);
                    _batcher.AddArc(pos, pr, a0, a0 + 1.3f, 2.8f, 10, new Color(p.R, p.G, p.B, 0.95f), true, -0.075f);
                }
                for (int k = 0; k < 4; k++)
                {
                    float a0 = -t * 3.1f + k * (MathUtil.Pi * 0.5f);
                    _batcher.AddArc(pos, pr * 0.64f, a0, a0 + 0.85f, 1.8f, 8, new Color(p.CoreR, p.CoreG, p.CoreB, 0.88f), true, -0.076f);
                }
                _batcher.AddFilledCircle(pos, MathF.Max(2.5f, pr * 0.12f), 8, Color.white, true, -0.078f);
            }

            for (int i = 0; i < bosses.Beams.Count; i++)
            {
                var b = bosses.Beams[i];
                bool active = b.State == "active";
                Vector2 s = ToV2(b.Start);
                Vector2 e = ToV2(b.End);
                if (active)
                {
                    float flicker = 0.88f + 0.12f * MathF.Sin(t * 52f);
                    _batcher.AddLine(s, e, b.Width * 1.75f * flicker, new Color(b.R, b.G, b.B, 0.24f), true, -0.125f, behind: true);
                    _batcher.AddLine(s, e, b.Width * 0.95f * flicker, new Color(b.R, b.G, b.B, 0.76f), true, -0.13f);
                    _batcher.AddLine(s, e, MathF.Max(3f, b.Width * 0.42f), new Color(1f, 0.98f, 0.94f, 0.98f), false, -0.14f);
                    _batcher.AddSoftRadialHalo(s, b.Width * 1.2f * flicker, new Color(b.R, b.G, b.B, 0.68f), 16, true, -0.135f);
                    _batcher.AddFilledCircle(s, b.Width * 0.38f, 12, Color.white, false, -0.142f);
                }
                else
                {
                    float pulse = 0.55f + 0.45f * Mathf.Sin(t * 28f);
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
                    _batcher.AddSoftRadialHalo(cp, c.Radius * 1.45f, new Color(ringCol.r, ringCol.g, ringCol.b, 0.16f), 16, true, -0.10f);
                    _batcher.AddFilledCircle(cp, c.Radius * 0.72f, 12, new Color(ringCol.r * 0.12f, ringCol.g * 0.08f, ringCol.b * 0.10f, 0.55f), false, -0.105f);
                    _batcher.AddRing(cp, c.Radius, c.IsCore ? 2.4f : 1.5f, 24, new Color(ringCol.r, ringCol.g, ringCol.b, 0.65f), true, -0.11f);
                }
            }
        }

        private void DrawDreadnoughtDetailed(IRenderStateProvider state, BossSystem bosses, BossDreadnought dread)
        {
            float t = state.ElapsedTime;
            float hullRotRad = dread.Angle - MathUtil.Pi * 0.5f;
            float pulse = 0.84f + 0.16f * MathF.Sin(t * 5.0f);
            float flicker = 1f + MathF.Sin(t * 44f) * 0.12f;
            bool phase2 = dread.DestroyedParts >= 2 || (dread.CoreHp / MathF.Max(1f, dread.CoreMaxHp)) <= 0.55f;
            bool aegisAlive = dread.Parts.Count >= 4 && !dread.Parts[3].Destroyed;
            bool coreFlash = bosses.GetHitFlash("core") > 0f;
            Vector2 center = ToV2(dread.Position);

            // Soft crimson-solar ambient aura on behind additive pass so plates stay rich and crisp
            _batcher.AddSoftRadialHalo(center, 240f, new Color(0.85f, 0.24f, 0.10f, (phase2 ? 0.30f : 0.22f) * pulse), 32, true, -0.06f, behind: true);
            bool spinalLit = dread.SpinalState == "charge" || dread.SpinalState == "fire";

            // 1. Triple roaring rear thruster plumes
            float scaleY = (phase2 ? 1.24f : 1.0f) * flicker;
            var nozzles = new[] { (-54f, 174f, 16f, 54f), (0f, 179f, 20f, 66f), (54f, 174f, 16f, 54f) };
            foreach (var nz in nozzles)
            {
                float plen = nz.Item4 * scaleY;
                Vector2 glowPos = _batcher.TransformLovePoint(center, hullRotRad, nz.Item1, nz.Item2 + plen * 0.35f);
                _batcher.AddSoftRadialHalo(glowPos, nz.Item3 * 2.6f, new Color(1.0f, 0.42f, 0.17f, 0.42f), 16, true, -0.075f);
                _batcher.AddTransformedFilledPolyLove(center, hullRotRad,
                    new[] { nz.Item1 - nz.Item3, nz.Item2, nz.Item1, nz.Item2 + plen, nz.Item1 + nz.Item3, nz.Item2 },
                    new Color(1.0f, 0.42f, 0.17f, 0.66f), true, -0.078f);
                _batcher.AddTransformedFilledPolyLove(center, hullRotRad,
                    new[] { nz.Item1 - nz.Item3 * 0.58f, nz.Item2, nz.Item1, nz.Item2 + plen * 0.66f, nz.Item1 + nz.Item3 * 0.58f, nz.Item2 },
                    new Color(1.0f, 0.80f, 0.36f, 0.90f), true, -0.080f);
                _batcher.AddTransformedFilledPolyLove(center, hullRotRad,
                    new[] { nz.Item1 - nz.Item3 * 0.26f, nz.Item2, nz.Item1, nz.Item2 + plen * 0.36f, nz.Item1 + nz.Item3 * 0.26f, nz.Item2 },
                    new Color(1.0f, 0.98f, 0.92f, 0.96f), true, -0.082f);
            }

            // 2. Dark recessed skeletal underframe
            foreach (var vp in LoveHullGeometry.DreadUnderframePolys)
            {
                _batcher.AddTransformedFilledPolyLove(center, hullRotRad, vp, new Color(0.08f, 0.04f, 0.06f, 1f), false, -0.085f);
                _batcher.AddTransformedOutlineLove(center, hullRotRad, vp, 1.1f, new Color(0.29f, 0.12f, 0.17f, 0.9f), false, -0.086f);
            }

            // 3. Internal molten energy conduits
            Color cCol = phase2 ? new Color(1.0f, 0.68f, 0.17f) : new Color(1.0f, 0.42f, 0.17f);
            Color cCore = new Color(1.0f, 0.86f, 0.66f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, -10f, -48f, -10f, -206f, cCol, cCore, 2.6f, -0.088f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, 10f, -48f, 10f, -206f, cCol, cCore, 2.6f, -0.088f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, -34f, -14f, -112f, -28f, new Color(1.0f, 0.42f, 0.17f), cCore, 2.3f, -0.088f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, 34f, -14f, 112f, -28f, new Color(1.0f, 0.42f, 0.17f), cCore, 2.3f, -0.088f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, 0f, 36f, 0f, 78f, new Color(1.0f, 0.68f, 0.17f), new Color(1.0f, 0.95f, 0.80f), 2.5f, -0.088f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, 0f, -36f, 0f, -82f, new Color(0.24f, 0.93f, 1.0f), new Color(0.91f, 1.0f, 1.0f), 2.5f, -0.088f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, -42f, 110f, -54f, 174f, new Color(1.0f, 0.42f, 0.17f), cCore, 2.3f, -0.088f);
            LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, 42f, 110f, 54f, 174f, new Color(1.0f, 0.42f, 0.17f), cCore, 2.3f, -0.088f);

            // Also put soft enemy outer halos on alpha pass behind opaque pink/crimson fills for crisp saturation
            // 4. 15 Floating Multi-Tier Armor Plates + 10 Serrated Spinal Magnetic Rail Teeth
            foreach (var pl in LoveHullGeometry.DreadHullPlates)
            {
                Color fill = coreFlash ? Color.Lerp(pl.Fill, Color.white, 0.08f) : pl.Fill;
                LoveHullGeometry.DrawNovaPlate(_batcher, center, hullRotRad, pl.Verts, fill, pl.Glow, pl.Rim, pl.Bloom, -0.095f);
            }
            if (spinalLit)
            {
                LoveHullGeometry.DrawConduit(_batcher, center, hullRotRad, 0f, -44f, 0f, -234f, new Color(1.0f, 0.82f, 0.32f), Color.white, 5.0f, -0.097f);
            }
            for (int k = 0; k < 5; k++)
            {
                float ty = -194f + k * 21f;
                float[] lt = { -17f, ty, -7f, ty + 4f, -7f, ty + 11f, -17f, ty + 13f };
                float[] rt = { 17f, ty, 17f, ty + 13f, 7f, ty + 11f, 7f, ty + 4f };
                Color toothFill = spinalLit ? new Color(1.0f, 0.94f, 0.72f, 1f) : new Color(0.85f, 0.51f, 0.33f, 1f);
                Color toothFillR = spinalLit ? new Color(1.0f, 0.96f, 0.80f, 1f) : new Color(0.92f, 0.58f, 0.38f, 1f);
                _batcher.AddTransformedFilledPolyLove(center, hullRotRad, lt, toothFill, false, -0.098f);
                _batcher.AddTransformedFilledPolyLove(center, hullRotRad, rt, toothFillR, false, -0.098f);
                _batcher.AddTransformedOutlineLove(center, hullRotRad, lt, 0.9f, new Color(1.0f, 0.88f, 0.74f, 0.92f), false, -0.099f);
                _batcher.AddTransformedOutlineLove(center, hullRotRad, rt, 0.9f, new Color(1.0f, 0.88f, 0.74f, 0.92f), false, -0.099f);
            }

            // 5. Octagonal reactor well + 4 collar plates + glowing cyan/amber core
            float[] oct = new float[16];
            for (int i = 0; i < 8; i++)
            {
                float a = (i + 0.5f) * (MathUtil.Pi * 2f / 8f);
                oct[i * 2] = MathF.Cos(a) * dread.CoreRadius;
                oct[i * 2 + 1] = MathF.Sin(a) * dread.CoreRadius;
            }
            _batcher.AddTransformedFilledPolyLove(center, hullRotRad, oct, new Color(0.055f, 0.024f, 0.043f, 1f), false, -0.105f);
            _batcher.AddTransformedOutlineLove(center, hullRotRad, oct, 1.5f, new Color(0.36f, 0.15f, 0.17f, 0.95f), false, -0.106f);

            Color collarGlow = phase2 ? new Color(1.0f, 0.42f, 0.17f) : new Color(0.24f, 0.93f, 1.0f);
            foreach (float deg in new[] { 45f, 135f, 225f, 315f })
            {
                float rad = deg * Mathf.Deg2Rad;
                float ca = MathF.Cos(rad), sa = MathF.Sin(rad);
                float tx = -sa, ty = ca;
                float[] cv =
                {
                    ca * 32f - tx * 16f, sa * 32f - ty * 16f,
                    ca * 52f - tx * 22f, sa * 52f - ty * 22f,
                    ca * 52f + tx * 22f, sa * 52f + ty * 22f,
                    ca * 32f + tx * 16f, sa * 32f + ty * 16f
                };
                LoveHullGeometry.DrawNovaPlate(_batcher, center, hullRotRad, cv, new Color(0.44f, 0.16f, 0.16f), collarGlow, new Color(1.0f, 0.85f, 0.75f), 0.78f, -0.107f);
            }
            Color coreCol = (aegisAlive && !phase2) ? new Color(0.24f, 0.93f, 1.0f) : new Color(1.0f, 0.56f, 0.24f);
            _batcher.AddRing(center, 56f, 2.4f, 32, new Color(coreCol.r, coreCol.g, coreCol.b, 0.58f * pulse), true, -0.107f);
            LoveHullGeometry.DrawPolygonCore(_batcher, center, 28f * pulse, 8, t * 0.6f, coreCol, Color.white, pulse, -0.110f);

            if (aegisAlive)
            {
                float arcStart = dread.Angle - MathUtil.Pi * 0.42f;
                float arcEnd = dread.Angle + MathUtil.Pi * 0.42f;
                _batcher.AddArc(center, dread.CoreRadius + 16f, arcStart, arcEnd, 6.0f, 18, new Color(0.24f, 0.93f, 1f, 0.28f * pulse), true, -0.114f);
                _batcher.AddArc(center, dread.CoreRadius + 16f, arcStart, arcEnd, 2.2f, 18, new Color(0.68f, 0.98f, 1f, 0.94f * pulse), true, -0.116f);
            }

            // 6. Sculpted Mechanical Hardpoints
            for (int i = 0; i < dread.Parts.Count; i++)
            {
                var part = dread.Parts[i];
                Vector2 pp = ToV2(part.Position);
                if (part.Destroyed)
                {
                    LoveHullGeometry.DrawBreachCrater(_batcher, pp, part.Radius, t + i * 1.3f, -0.11f);
                    continue;
                }
                bool flash = bosses.GetHitFlash(part.Id) > 0f;
                if (part.Telegraph > 0.02f)
                {
                    _batcher.AddSoftRadialHalo(pp, part.Radius * (0.75f + 0.5f * part.Telegraph), new Color(1.0f, 0.62f, 0.24f, 0.42f * part.Telegraph), 14, true, -0.108f, behind: true);
                }
                if (part.Id == "port_rail")
                {
                    LoveHullGeometry.DrawNovaPlate(_batcher, pp, hullRotRad, new[] { -22f, -4f, -18f, 22f, 18f, 22f, 22f, -4f, 0f, -18f },
                        flash ? Color.white : new Color(0.14f, 0.09f, 0.15f), new Color(1.0f, 0.37f, 0.23f), new Color(1.0f, 0.72f, 0.60f), 0.9f, -0.11f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, pp, hullRotRad, new[] { -14f, -36f, -6f, -36f, -5f, 4f, -15f, 4f },
                        new Color(0.25f, 0.15f, 0.22f), new Color(1.0f, 0.31f, 0.20f), new Color(1.0f, 0.82f, 0.72f), 1.0f, -0.112f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, pp, hullRotRad, new[] { 6f, -36f, 14f, -36f, 15f, 4f, 5f, 4f },
                        new Color(0.30f, 0.17f, 0.25f), new Color(1.0f, 0.31f, 0.20f), new Color(1.0f, 0.82f, 0.72f), 1.0f, -0.112f);
                    LoveHullGeometry.DrawConduit(_batcher, pp, hullRotRad, 0f, 2f, 0f, -34f, new Color(1.0f, 0.23f, 0.18f), Color.white, 2.1f + part.Telegraph, -0.115f);
                    Vector2 breech = _batcher.TransformLovePoint(pp, hullRotRad, 0f, 6f);
                    _batcher.AddFilledCircle(breech, 9f, 12, new Color(0.08f, 0.03f, 0.05f, 1f), false, -0.116f);
                    _batcher.AddRing(breech, 9f, 1.4f, 12, new Color(1.0f, 0.42f, 0.32f, 0.92f), false, -0.117f);
                    _batcher.AddFilledCircle(breech, 3.2f, 8, new Color(1.0f, 0.65f, 0.45f, 0.92f), true, -0.118f);
                    if (part.Telegraph > 0.05f)
                    {
                        Vec2 ad = Vec2.FromAngle(part.AimAngle);
                        Vector2 pEnd = pp + new Vector2(ad.X, ad.Y) * 950f;
                        _batcher.AddLine(pp, pEnd, 3.8f * part.Telegraph + 1f, new Color(1.0f, 0.20f, 0.18f, 0.34f * part.Telegraph), true, -0.119f);
                        _batcher.AddLine(pp, pEnd, 1.2f, new Color(1.0f, 0.86f, 0.78f, 0.80f * part.Telegraph), true, -0.120f);
                    }
                }
                else if (part.Id == "starboard_mortar")
                {
                    LoveHullGeometry.DrawNovaPlate(_batcher, pp, hullRotRad, new[] { -26f, -12f, 0f, -28f, 26f, -12f, 22f, 20f, -22f, 20f },
                        flash ? Color.white : new Color(0.17f, 0.09f, 0.13f), new Color(1.0f, 0.59f, 0.18f), new Color(1.0f, 0.83f, 0.64f), 0.95f, -0.11f);
                    _batcher.AddFilledCircle(pp, 17f, 16, new Color(0.07f, 0.04f, 0.07f, 1f), false, -0.112f);
                    _batcher.AddRing(pp, 17f, 1.5f, 16, new Color(1.0f, 0.55f, 0.18f, 0.95f), false, -0.113f);
                    foreach (float deg in new[] { -90f, 30f, 150f })
                    {
                        float r = deg * Mathf.Deg2Rad + t * 0.45f;
                        Vector2 mp = pp + new Vector2(MathF.Cos(r) * 9.5f, MathF.Sin(r) * 9.5f);
                        _batcher.AddFilledCircle(mp, 5.5f, 10, new Color(0.04f, 0.02f, 0.04f, 1f), false, -0.114f);
                        _batcher.AddRing(mp, 5.5f, 1.3f, 10, new Color(1.0f, 0.68f, 0.17f, 0.95f), false, -0.115f);
                        _batcher.AddFilledCircle(mp, 2.3f, 8, new Color(1.0f, 0.89f, 0.62f, 0.95f), true, -0.116f);
                    }
                }
                else if (part.Id == "dorsal_hangar")
                {
                    _batcher.AddTransformedFilledPolyLove(pp, hullRotRad, new[] { -28f, -22f, 28f, -22f, 22f, 26f, -22f, 26f }, new Color(0.05f, 0.04f, 0.07f, 1f), false, -0.11f);
                    _batcher.AddTransformedOutlineLove(pp, hullRotRad, new[] { -28f, -22f, 28f, -22f, 22f, 26f, -22f, 26f }, 1.5f, new Color(1.0f, 0.68f, 0.17f, 0.92f), false, -0.111f);
                    LoveHullGeometry.DrawConduit(_batcher, pp, hullRotRad, 0f, -18f, 0f, 22f, new Color(1.0f, 0.68f, 0.17f), new Color(1.0f, 0.96f, 0.82f), 1.9f, -0.112f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, pp, hullRotRad, new[] { -34f, -20f, -11f, -20f, -9f, 22f, -30f, 22f }, new Color(0.29f, 0.14f, 0.13f), new Color(1.0f, 0.68f, 0.17f), new Color(1.0f, 0.89f, 0.66f), 0.85f, -0.113f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, pp, hullRotRad, new[] { 11f, -20f, 34f, -20f, 30f, 22f, 9f, 22f }, new Color(0.35f, 0.17f, 0.16f), new Color(1.0f, 0.68f, 0.17f), new Color(1.0f, 0.89f, 0.66f), 0.85f, -0.113f);
                    _batcher.AddTransformedFilledPolyLove(pp, hullRotRad, new[] { 0f, -12f, 7f, 6f, 0f, 2f }, new Color(1.0f, 0.87f, 0.52f, 0.95f), true, -0.115f);
                    _batcher.AddTransformedFilledPolyLove(pp, hullRotRad, new[] { 0f, -12f, 0f, 2f, -7f, 6f }, new Color(1.0f, 0.87f, 0.52f, 0.95f), true, -0.115f);
                    if (part.Telegraph > 0.05f)
                    {
                        _batcher.AddRing(pp, part.Radius + 20f * (1f - part.Telegraph), 2.0f, 24, new Color(1.0f, 0.78f, 0.28f, 0.82f * part.Telegraph), true, -0.118f);
                    }
                }
                else if (part.Id == "ventral_aegis")
                {
                    LoveHullGeometry.DrawNovaPlate(_batcher, pp, hullRotRad, new[] { -24f, -8f, -14f, -24f, 14f, -24f, 24f, -8f, 16f, 18f, -16f, 18f },
                        flash ? Color.white : new Color(0.08f, 0.15f, 0.22f), new Color(0.24f, 0.93f, 1.0f), new Color(0.79f, 0.98f, 1.0f), 1.0f, -0.11f);
                    foreach (float deg in new[] { -135f, -90f, -45f })
                    {
                        float rad = deg * Mathf.Deg2Rad;
                        _batcher.AddTransformedLocalLineLove(pp, hullRotRad, MathF.Cos(rad) * 12f, MathF.Sin(rad) * 12f, MathF.Cos(rad) * 26f, MathF.Sin(rad) * 26f, 2.0f, new Color(0.42f, 0.95f, 1.0f, 0.88f), true, -0.113f);
                    }
                    _batcher.AddSoftRadialHalo(pp, 20f * pulse, new Color(0.24f, 0.93f, 1.0f, 0.65f), 16, true, -0.112f);
                    _batcher.AddFilledCircle(pp, 11f * pulse, 6, new Color(0.50f, 0.96f, 1.0f, 0.92f), true, -0.114f);
                    _batcher.AddFilledCircle(pp, 5f * pulse, 6, Color.white, true, -0.115f);
                }

                // Per-part curved mini-HP arc
                if (part.MaxHp > 0f && part.Hp < part.MaxHp)
                {
                    float pf = MathUtil.Clamp(part.Hp / part.MaxHp, 0f, 1f);
                    _batcher.AddArc(pp, part.Radius + 5f, MathUtil.Pi * 0.5f, MathUtil.Pi * 0.5f + MathUtil.Tau * pf, 2.6f, 20, new Color(1.0f, 0.72f, 0.34f, 0.88f), true, -0.122f);
                }
            }
        }

        private void DrawOuroborosDetailed(IRenderStateProvider state, BossSystem bosses, BossOuroboros worm)
        {
            float t = state.ElapsedTime;
            float pulse = 0.84f + 0.16f * Mathf.Sin(t * 6f);
            Color violetGlow = new Color(0.76f, 0.34f, 1.0f);
            Color violetRim = new Color(0.92f, 0.72f, 1.0f);
            Color cyanGlow = new Color(0.24f, 0.93f, 1.0f);
            Color darkFrame = new Color(0.07f, 0.03f, 0.12f, 0.98f);

            // Spine conduits ONLY between consecutive visible segments sharing the same RiftIndex
            for (int i = worm.Segments.Count - 1; i >= 1; i--)
            {
                var cur = worm.Segments[i];
                var nxt = worm.Segments[i - 1];
                if (!cur.Visible || !nxt.Visible || cur.RiftIndex != nxt.RiftIndex) continue;
                Vector2 p0 = ToV2(cur.Position);
                Vector2 p1 = ToV2(nxt.Position);
                _batcher.AddLine(p0, p1, 10f, darkFrame, false, -0.095f);
                _batcher.AddLine(p0, p1, 4.5f * pulse, new Color(0.78f, 0.30f, 1.0f, 0.38f), true, -0.096f, behind: true);
                _batcher.AddLine(p0, p1, 1.8f, new Color(0.24f, 0.93f, 1.0f, 0.88f), true, -0.098f);
            }

            // Articulated 5-plate vertebrae (tail -> neck)
            for (int i = worm.Segments.Count - 1; i >= 1; i--)
            {
                var seg = worm.Segments[i];
                if (!seg.Visible) continue;
                Vector2 pos = ToV2(seg.Position);
                float rot = seg.Angle - MathUtil.Pi * 0.5f;
                float r = seg.Radius;
                bool isTail = i == worm.Segments.Count - 1;
                bool nodeActive = seg.IsNode && !seg.NodeBroken;
                bool flash = seg.IsNode && bosses.GetHitFlash($"node_{seg.NodeIndex}") > 0f;
                Color glow = flash ? Color.white : (nodeActive ? cyanGlow : violetGlow);
                float wingW = nodeActive ? r * 1.55f : r * 1.18f;

                float[] basePent = { 0f, -r * 0.95f, r * 0.85f, -r * 0.25f, r * 0.65f, r * 0.88f, -r * 0.65f, r * 0.88f, -r * 0.85f, -r * 0.25f };
                _batcher.AddTransformedFilledPolyLove(pos, rot, basePent, darkFrame, false, -0.100f);

                if (isTail)
                {
                    LoveHullGeometry.DrawNovaPlate(_batcher, pos, rot, new[] { -r * 0.3f, -r * 0.2f, -r * 1.35f, r * 1.2f, -r * 0.4f, r * 0.65f },
                        new Color(0.22f, 0.08f, 0.30f), violetGlow, violetRim, 0.9f, -0.102f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, pos, rot, new[] { r * 0.3f, -r * 0.2f, r * 1.35f, r * 1.2f, r * 0.4f, r * 0.65f },
                        new Color(0.22f, 0.08f, 0.30f), violetGlow, violetRim, 0.9f, -0.102f);
                }
                else
                {
                    LoveHullGeometry.DrawNovaPlate(_batcher, pos, rot, new[] { -r * 0.42f, -r * 0.72f, -wingW, r * 0.12f, -r * 0.78f, r * 0.68f, -r * 0.32f, r * 0.35f },
                        flash ? Color.white : new Color(0.20f, 0.08f, 0.28f), glow, nodeActive ? Color.white : violetRim, nodeActive ? 1.0f : 0.82f, -0.102f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, pos, rot, new[] { r * 0.42f, -r * 0.72f, wingW, r * 0.12f, r * 0.78f, r * 0.68f, r * 0.32f, r * 0.35f },
                        flash ? Color.white : new Color(0.20f, 0.08f, 0.28f), glow, nodeActive ? Color.white : violetRim, nodeActive ? 1.0f : 0.82f, -0.102f);
                }

                // Dorsal chevron carapace plate
                LoveHullGeometry.DrawNovaPlate(_batcher, pos, rot, new[] { 0f, -r * 0.92f, r * 0.56f, r * 0.28f, 0f, -r * 0.05f, -r * 0.56f, r * 0.28f },
                    flash ? Color.white : new Color(0.32f, 0.13f, 0.42f), glow, violetRim, 0.78f, -0.105f);

                if (seg.IsNode)
                {
                    if (seg.NodeBroken)
                    {
                        LoveHullGeometry.DrawBreachCrater(_batcher, pos, r * 0.85f, t + i, -0.110f);
                    }
                    else
                    {
                        LoveHullGeometry.DrawPolygonCore(_batcher, pos, r * 0.48f, 4, t * 2.2f + i, cyanGlow, Color.white, pulse, -0.112f);
                        if (seg.NodeMaxHp > 0f && seg.NodeHp < seg.NodeMaxHp)
                        {
                            float nf = MathUtil.Clamp(seg.NodeHp / seg.NodeMaxHp, 0f, 1f);
                            _batcher.AddArc(pos, r + 6f, MathUtil.Pi * 0.5f, MathUtil.Pi * 0.5f + MathUtil.Tau * nf, 2.4f, 18, new Color(0.24f, 0.93f, 1.0f, 0.92f), true, -0.116f);
                        }
                    }
                }
                else
                {
                    _batcher.AddTransformedFilledPolyLove(pos, rot, new[] { 0f, -4.5f, 3.2f, 0f, 0f, 4.5f, -3.2f, 0f }, new Color(0.24f, 0.93f, 1.0f, 0.78f), true, -0.108f);
                }
            }

            // Full sculpted dragon-serpent head (segment 0)
            if (worm.Segments.Count > 0 && worm.Segments[0].Visible)
            {
                var head = worm.Segments[0];
                Vector2 hp = ToV2(head.Position);
                float hRot = head.Angle - MathUtil.Pi * 0.5f;
                bool hFlash = bosses.GetHitFlash("head") > 0f;

                _batcher.AddSoftRadialHalo(hp, 58f, new Color(0.76f, 0.34f, 1.0f, 0.34f * pulse), 24, true, -0.095f, behind: true);
                _batcher.AddTransformedFilledPolyLove(hp, hRot, new[] { 0f, -34f, 32f, -6f, 24f, 30f, -24f, 30f, -32f, -6f }, darkFrame, false, -0.104f);

                // Twin razor mandibles + 2 outer swept fang horns
                LoveHullGeometry.DrawNovaPlate(_batcher, hp, hRot, new[] { -12f, -22f, -22f, -54f, -8f, -42f, -4f, -18f },
                    hFlash ? Color.white : new Color(0.28f, 0.11f, 0.40f), violetGlow, violetRim, 0.95f, -0.106f);
                LoveHullGeometry.DrawNovaPlate(_batcher, hp, hRot, new[] { 12f, -22f, 22f, -54f, 8f, -42f, 4f, -18f },
                    hFlash ? Color.white : new Color(0.28f, 0.11f, 0.40f), violetGlow, violetRim, 0.95f, -0.106f);
                LoveHullGeometry.DrawNovaPlate(_batcher, hp, hRot, new[] { -22f, -8f, -44f, 18f, -34f, 28f, -16f, 14f },
                    hFlash ? Color.white : new Color(0.24f, 0.09f, 0.36f), violetGlow, violetRim, 0.88f, -0.106f);
                LoveHullGeometry.DrawNovaPlate(_batcher, hp, hRot, new[] { 22f, -8f, 44f, 18f, 34f, 28f, 16f, 14f },
                    hFlash ? Color.white : new Color(0.24f, 0.09f, 0.36f), violetGlow, violetRim, 0.88f, -0.106f);

                LoveHullGeometry.DrawConduit(_batcher, hp, hRot, -14f, 22f, -14f, -22f, cyanGlow, Color.white, 2.0f, -0.108f);
                LoveHullGeometry.DrawConduit(_batcher, hp, hRot, 14f, 22f, 14f, -22f, cyanGlow, Color.white, 2.0f, -0.108f);

                // 3 floating pastel-lavender dorsal crown plates
                Color crownFill = hFlash ? Color.white : new Color(0.68f, 0.48f, 0.86f, 0.98f);
                LoveHullGeometry.DrawNovaPlate(_batcher, hp, hRot, new[] { 0f, -24f, 8f, -4f, -8f, -4f }, crownFill, violetGlow, Color.white, 0.82f, -0.110f);
                LoveHullGeometry.DrawNovaPlate(_batcher, hp, hRot, new[] { -14f, 2f, -6f, 22f, -20f, 18f }, crownFill, violetGlow, Color.white, 0.78f, -0.110f);
                LoveHullGeometry.DrawNovaPlate(_batcher, hp, hRot, new[] { 14f, 2f, 20f, 18f, 6f, 22f }, crownFill, violetGlow, Color.white, 0.78f, -0.110f);

                // 4 electric cyan eyes
                foreach (float sx in new[] { -1f, 1f })
                {
                    _batcher.AddTransformedFilledPolyLove(hp, hRot, new[] { sx * 10f, -16f, sx * 18f, -12f, sx * 12f, -9f }, cyanGlow, true, -0.114f);
                    _batcher.AddTransformedFilledPolyLove(hp, hRot, new[] { sx * 14f, -6f, sx * 22f, -1f, sx * 16f, 2f }, cyanGlow, true, -0.114f);
                }

                // 6-sided maw singularity core + maw_charge flare
                Vector2 mawPos = _batcher.TransformLovePoint(hp, hRot, 0f, -26f);
                LoveHullGeometry.DrawPolygonCore(_batcher, mawPos, 11f * pulse, 6, -t * 2.4f, cyanGlow, Color.white, pulse, -0.116f);
                if (worm.State == "maw_charge")
                {
                    _batcher.AddLine(mawPos - new Vector2(24f, 0f), mawPos + new Vector2(24f, 0f), 2.4f, Color.white, true, -0.12f);
                    _batcher.AddLine(mawPos - new Vector2(0f, 24f), mawPos + new Vector2(0f, 24f), 2.4f, Color.white, true, -0.12f);
                }
            }
        }

        private void DrawCitadelDetailed(IRenderStateProvider state, BossSystem bosses, BossCitadel citadel)
        {
            float t = state.ElapsedTime;
            float pulse = 0.85f + 0.15f * Mathf.Sin(t * 6f);
            bool coreFlash = bosses.GetHitFlash("core") > 0f;
            Vector2 corePos = ToV2(citadel.CorePosition);
            Color mintGlow = new Color(0.18f, 0.95f, 0.72f);
            Color amberGlow = new Color(1.0f, 0.68f, 0.17f);
            Color coreCol = coreFlash ? Color.white : new Color(citadel.AccentR, citadel.AccentG, citadel.AccentB, 0.96f);
            Color darkHull = new Color(0.05f, 0.12f, 0.14f, 0.98f);

            bool isRingMode = citadel.Mode == "citadel";
            for (int i = 0; i < citadel.Sectors.Count; i++)
            {
                var sec = citadel.Sectors[i];
                bool overloaded = sec.OverloadTimer > 0f;
                Color sc = overloaded ? amberGlow : mintGlow;
                Color sRim = overloaded ? new Color(1.0f, 0.90f, 0.68f) : new Color(0.75f, 1.0f, 0.92f);

                if (isRingMode)
                {
                    float rMid = BossCitadel.RingRadius;
                    float aCenter = sec.Angle;
                    const float halfSpan = 41f * Mathf.Deg2Rad;
                    float a0 = aCenter - halfSpan;
                    float a1 = aCenter + halfSpan;

                    // Tier 1: Curved girder underframe + diagonal trusses
                    _batcher.AddArc(corePos, rMid, a0, a1, 40f, 14, darkHull, false, -0.095f);
                    for (int k = 0; k < 9; k++)
                    {
                        float ta = Mathf.Lerp(a0 + 0.04f, a1 - 0.04f, k / 8f);
                        float tb = Mathf.Lerp(a0 + 0.04f, a1 - 0.04f, (k + 0.5f) / 8f);
                        Vector2 pIn = corePos + new Vector2(MathF.Cos(ta), MathF.Sin(ta)) * (rMid - 18f);
                        Vector2 pOut = corePos + new Vector2(MathF.Cos(MathF.Min(a1, tb)), MathF.Sin(MathF.Min(a1, tb))) * (rMid + 18f);
                        _batcher.AddLine(pIn, pOut, 1.6f, new Color(sc.r, sc.g, sc.b, 0.25f), false, -0.096f);
                    }
                    // Tier 2: Dual energy rails
                    _batcher.AddArc(corePos, rMid - 6f, a0, a1, 4.5f, 14, new Color(sc.r, sc.g, sc.b, 0.35f), true, -0.098f, behind: true);
                    _batcher.AddArc(corePos, rMid + 6f, a0, a1, 4.5f, 14, new Color(sc.r, sc.g, sc.b, 0.35f), true, -0.098f, behind: true);
                    _batcher.AddArc(corePos, rMid - 6f, a0, a1, 1.8f, 14, sc, true, -0.099f);
                    _batcher.AddArc(corePos, rMid + 6f, a0, a1, 1.8f, 14, sc, true, -0.099f);

                    // Tier 3: 3 separated curved armor strips with additive behind bloom
                    for (int st = -1; st <= 1; st++)
                    {
                        float sa = aCenter + st * (27.5f * Mathf.Deg2Rad);
                        float sh = 12.25f * Mathf.Deg2Rad;
                        _batcher.AddArc(corePos, rMid, sa - sh, sa + sh, 28f, 6, new Color(sc.r, sc.g, sc.b, 0.16f), true, -0.100f, behind: true);
                        _batcher.AddArc(corePos, rMid, sa - sh, sa + sh, 22f, 6, new Color(0.09f, 0.22f, 0.24f, 0.96f), false, -0.102f);
                        _batcher.AddArc(corePos, rMid + 11f, sa - sh, sa + sh, 1.6f, 6, sRim, false, -0.103f);
                        _batcher.AddArc(corePos, rMid - 11f, sa - sh, sa + sh, 1.6f, 6, sRim, false, -0.103f);
                    }
                    // Tier 4a: 3 outer turret buttress hoods (-22, 0, +22)
                    foreach (float deg in new[] { -22f, 0f, 22f })
                    {
                        float ba = aCenter + deg * Mathf.Deg2Rad;
                        Vector2 bp = corePos + new Vector2(MathF.Cos(ba), MathF.Sin(ba)) * (rMid + 18f);
                        LoveHullGeometry.DrawNovaPlate(_batcher, bp, ba - MathUtil.Pi * 0.5f,
                            new[] { -12f, 6f, 0f, -10f, 12f, 6f }, darkHull, sc, sRim, 0.72f, -0.105f);
                    }
                    // Tier 4b: 2 gateway chevron pylons with beacons
                    foreach (float edgeA in new[] { a0, a1 })
                    {
                        Vector2 ep = corePos + new Vector2(MathF.Cos(edgeA), MathF.Sin(edgeA)) * rMid;
                        _batcher.AddFilledCircle(ep, 4.5f, 8, sc, true, -0.108f);
                        _batcher.AddFilledCircle(ep, 2.0f, 6, Color.white, true, -0.109f);
                    }
                    // 5 inner emitter diamonds
                    foreach (float deg in new[] { -36f, -18f, 0f, 18f, 36f })
                    {
                        float ea = aCenter + deg * Mathf.Deg2Rad;
                        Vector2 ep = corePos + new Vector2(MathF.Cos(ea), MathF.Sin(ea)) * (rMid - 20f);
                        _batcher.AddTransformedFilledPolyLove(ep, ea, new[] { 0f, -5.5f, 4f, 0f, 0f, 5.5f, -4f, 0f }, sc, true, -0.108f);
                    }
                }
                else
                {
                    // Split / Triad Prism Bastion Mode
                    Vector2 sp = ToV2(sec.Position);
                    float sRot = (corePos - sp).normalized != Vector2.zero
                        ? MathF.Atan2(corePos.y - sp.y, corePos.x - sp.x) - MathUtil.Pi * 0.5f : 0f;
                    _batcher.AddLine(corePos, sp, 3.0f, new Color(sc.r, sc.g, sc.b, 0.28f), true, -0.09f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, sp, sRot, new[] { 0f, -42f, 34f, 22f, -34f, 22f }, darkHull, sc, sRim, 0.90f, -0.104f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, sp, sRot, new[] { -16f, -24f, -38f, 26f, -14f, 16f }, new Color(0.08f, 0.22f, 0.24f), sc, sRim, 0.78f, -0.106f);
                    LoveHullGeometry.DrawNovaPlate(_batcher, sp, sRot, new[] { 16f, -24f, 38f, 26f, 14f, 16f }, new Color(0.08f, 0.22f, 0.24f), sc, sRim, 0.78f, -0.106f);
                    LoveHullGeometry.DrawPolygonCore(_batcher, sp, 14f * pulse, 6, t * 2.0f + i, sc, Color.white, pulse, -0.112f);
                }
            }

            // Central 3-petal prism core vault
            float cr = citadel.CoreRadius;
            _batcher.AddFilledCircle(corePos, cr * 0.90f, 6, new Color(0.04f, 0.09f, 0.12f, 0.98f), false, -0.110f);
            for (int k = 0; k < 3; k++)
            {
                float pa = t * 0.85f + k * (MathUtil.Tau / 3f);
                LoveHullGeometry.DrawNovaPlate(_batcher, corePos, pa,
                    new[] { -cr * 0.34f, -cr * 0.58f, 0f, -cr * 1.12f, cr * 0.34f, -cr * 0.58f },
                    new Color(0.10f, 0.26f, 0.28f), coreCol, Color.white, 0.82f, -0.112f);
            }
            LoveHullGeometry.DrawPolygonCore(_batcher, corePos, cr * 0.62f * pulse, 8, -t * 1.4f, coreCol, Color.white, pulse, -0.116f);
            _batcher.AddRing(corePos, cr * 1.28f, 1.8f, 28, new Color(coreCol.r, coreCol.g, coreCol.b, 0.52f * pulse), true, -0.118f);
        }

        private void DrawWeaponEffects(IRenderStateProvider state)
        {
            TurretState turret = state.Turret;
            float tNow = state.ElapsedTime;
            if (turret != null)
            {
                for (int i = 0; i < turret.BeamSegments.Count; i++)
                {
                    var b = turret.BeamSegments[i];
                    float alpha = b.Lifetime > 0f ? MathUtil.Clamp(1f - (b.Age / b.Lifetime), 0f, 1f) : 1f;
                    bool isPlasma = b.Style == "plasma_beam" || b.Style == "plasma";
                    bool isTesla = b.Style == "tesla_beam";
                    Vector2 orig = ToV2(b.Origin);
                    Vector2 end = ToV2(b.EndPoint);
                    Vector2 delta = end - orig;
                    float len = delta.magnitude;
                    Vector2 dir = len > 1e-3f ? delta / len : Vector2.right;
                    Vector2 perp = new Vector2(-dir.y, dir.x);

                    if (isTesla)
                    {
                        const int segs = 14;
                        Vector2[] pts = new Vector2[segs + 1];
                        pts[0] = orig;
                        pts[segs] = end;
                        for (int s = 1; s < segs; s++)
                        {
                            float u = s / (float)segs;
                            float env = MathF.Sin(u * MathUtil.Pi);
                            float jit = (MathF.Sin(u * 29f + tNow * 48f + i * 3.1f) * 0.6f + MathF.Cos(u * 53f - tNow * 62f) * 0.4f) * 11f * env;
                            pts[s] = Vector2.Lerp(orig, end, u) + perp * jit;
                        }
                        _batcher.AddPolyline(pts, 9.5f * alpha + 2.0f, new Color(0.20f, 0.72f, 1.0f, 0.24f * alpha), false, true, -0.136f, behind: true);
                        _batcher.AddPolyline(pts, 4.2f * alpha + 1.0f, new Color(0.45f, 0.90f, 1.0f, 0.62f * alpha), false, true, -0.140f);
                        _batcher.AddPolyline(pts, 1.8f, new Color(0.92f, 0.99f, 1.0f, 0.98f * alpha), false, true, -0.146f);
                    }
                    else if (isPlasma)
                    {
                        const int segs = 18;
                        Vector2[] pts = new Vector2[segs + 1];
                        for (int s = 0; s <= segs; s++)
                        {
                            float u = s / (float)segs;
                            float env = MathF.Sin(MathUtil.Clamp(u, 0f, 1f) * MathUtil.Pi);
                            float wave = MathF.Sin(u * 16f - tNow * 24f + i * 1.7f) * 4.6f * env;
                            pts[s] = Vector2.Lerp(orig, end, u) + perp * wave;
                        }
                        _batcher.AddPolyline(pts, 14.4f * alpha + 3.6f, new Color(0.94f, 0.24f, 0.78f, 0.28f * alpha), false, true, -0.136f, behind: true);
                        _batcher.AddPolyline(pts, 6.4f * alpha + 1.8f, new Color(1.0f, 0.56f, 0.92f, 0.76f * alpha), false, true, -0.142f);
                        _batcher.AddPolyline(pts, 2.7f, new Color(1.0f, 0.94f, 1.0f, 0.96f * alpha), false, true, -0.148f);
                    }
                    else
                    {
                        float shimmer = 0.88f + 0.12f * MathF.Sin(tNow * 42f + i * 2.1f);
                        _batcher.AddLine(orig, end, 14.5f * alpha * shimmer, new Color(0.20f, 0.78f, 1.0f, 0.22f * alpha), true, -0.136f, behind: true);
                        _batcher.AddLine(orig, end, 6.4f * alpha * shimmer, new Color(0.38f, 0.94f, 1.0f, 0.72f * alpha), true, -0.142f);
                        _batcher.AddLine(orig, end, 2.4f, new Color(0.96f, 1.0f, 1.0f, 0.96f * alpha), true, -0.148f);
                        // Traveling diamond energy surges
                        int surgeCount = Math.Min(6, (int)(len / 125f) + 1);
                        for (int k = 0; k < surgeCount; k++)
                        {
                            float d = ((tNow * 920f + k * 125f) % MathF.Max(125f, len));
                            if (d < len)
                            {
                                Vector2 sp = orig + dir * d;
                                _batcher.AddTransformedFilledPolyLove(sp, MathF.Atan2(dir.y, dir.x), new[] { 0f, -8f * alpha, 4f * alpha, 0f, 0f, 8f * alpha, -4f * alpha, 0f },
                                    new Color(0.84f, 0.98f, 1.0f, 0.78f * alpha), true, -0.149f);
                            }
                        }
                        // Muzzle bloom + 4-pt cross flare + impact starburst
                        _batcher.AddSoftRadialHalo(orig, 24f * alpha, new Color(0.32f, 0.92f, 1.0f, 0.56f * alpha), 14, true, -0.145f);
                        _batcher.AddLine(orig - perp * 12f * alpha, orig + perp * 12f * alpha, 1.8f, new Color(1f, 1f, 1f, 0.85f * alpha), true, -0.15f);
                        _batcher.AddRing(orig, 10f + (1f - alpha) * 14f, 1.5f, 16, new Color(0.55f, 0.96f, 1.0f, 0.65f * alpha), true, -0.146f);
                        for (int r = 0; r < 2; r++)
                        {
                            float sa = MathUtil.Pi * 0.25f + r * MathUtil.Pi * 0.5f;
                            Vector2 sdir = new Vector2(MathF.Cos(sa), MathF.Sin(sa)) * (24f * alpha);
                            _batcher.AddLine(end - sdir, end + sdir, 2.2f, new Color(0.92f, 0.99f, 1.0f, 0.88f * alpha), true, -0.15f);
                        }
                        _batcher.AddSoftRadialHalo(end, 26f * alpha, new Color(0.38f, 0.94f, 1.0f, 0.52f * alpha), 14, true, -0.145f);
                    }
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
                    float et = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    float fade = 1f - et;
                    float r = ex.Radius * (0.35f + 0.65f * et);
                    Vector2 ep = ToV2(ex.Position);
                    Color glowCol = ex.Style switch
                    {
                        "beam_impact" => new Color(0.18f, 0.82f, 1f, 1f),
                        "salvo_spark" => new Color(0.24f, 0.88f, 1f, 1f),
                        "emp_burst" => new Color(0.28f, 0.68f, 1f, 1f),
                        "stasis_burst" => new Color(0.64f, 0.40f, 1f, 1f),
                        "mine_blast" => new Color(1f, 0.46f, 0.16f, 1f),
                        "intercept" => new Color(0.45f, 1f, 0.85f, 1f),
                        "rail_impact" => new Color(0.45f, 0.95f, 1f, 1f),
                        _ => new Color(1f, 0.58f, 0.22f, 1f)
                    };
                    _batcher.AddSoftRadialHalo(ep, r * 1.15f, new Color(glowCol.r, glowCol.g, glowCol.b, 0.44f * fade), 18, true, -0.105f, behind: true);
                    _batcher.AddRing(ep, r, 2.0f * fade + 0.4f, 28, new Color(glowCol.r, glowCol.g, glowCol.b, 0.68f * fade), true, -0.11f);
                    _batcher.AddRing(ep, r * 0.66f, 1.3f * fade + 0.3f, 20, new Color(1f, 0.98f, 0.94f, 0.52f * fade), true, -0.112f);

                    if (ex.Style == "salvo_spark" || ex.Style == "mine_blast" || ex.Style == "rail_impact")
                    {
                        for (int k = 0; k < 2; k++)
                        {
                            float sa = et * 1.8f + k * MathUtil.Pi * 0.5f;
                            Vector2 sdir = new Vector2(MathF.Cos(sa), MathF.Sin(sa)) * (r * 0.95f);
                            _batcher.AddLine(ep - sdir, ep + sdir, 2.4f * fade, new Color(1f, 0.98f, 0.92f, 0.88f * fade), true, -0.115f);
                        }
                        _batcher.AddFilledCircle(ep, MathF.Max(2f, r * 0.16f * fade), 8, new Color(1f, 1f, 1f, fade), true, -0.116f);
                    }
                    else if (ex.Style == "emp_burst" || ex.Style == "stasis_burst")
                    {
                        for (int k = 0; k < 8; k++)
                        {
                            float ea = tNow * 2.2f + k * (MathUtil.Tau / 8f);
                            Vector2 d = new Vector2(MathF.Cos(ea), MathF.Sin(ea));
                            _batcher.AddLine(ep + d * (r * 0.55f), ep + d * (r * 1.05f), 1.6f, new Color(0.75f, 0.96f, 1f, 0.78f * fade), true, -0.115f);
                        }
                    }
                    else
                    {
                        _batcher.AddFilledCircle(ep, MathF.Max(1.5f, 6.5f * fade), 8, new Color(1f, 0.98f, 0.94f, 0.72f * fade), true, -0.115f);
                    }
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
                    float et = ex.Lifetime > 0f ? MathUtil.Clamp(ex.Age / ex.Lifetime, 0f, 1f) : 0f;
                    _batcher.AddRing(ToV2(ex.Position), ex.Radius * (0.5f + 0.5f * et), 2.8f, 24, new Color(0.45f, 0.95f, 0.78f, 0.80f * (1f - et)), true, -0.11f);
                }
            }
        }

        private void DrawCompanions(IRenderStateProvider state)
        {
            CompanionSystem comp = state.Companions;
            if (comp == null) return;
            float tNow = state.ElapsedTime;

            for (int i = 0; i < comp.Drones.Count; i++)
            {
                var d = comp.Drones[i];
                if (d.Dead) continue;
                Vector2 dp = ToV2(d.Position);
                float rot = d.Angle - MathUtil.Pi * 0.5f;
                Color rim = d.Role == "defense" ? new Color(0.20f, 0.92f, 0.68f, 0.96f) : new Color(0.18f, 0.68f, 0.94f, 0.96f);
                Vector2 thruster = _batcher.TransformLovePoint(dp, rot, 0f, 7f);
                _batcher.AddSoftRadialHalo(thruster, 5.2f, new Color(rim.r, rim.g, rim.b, 0.68f), 10, true, -0.104f, behind: true);
                _batcher.AddSoftRadialHalo(dp, 16f, new Color(rim.r, rim.g, rim.b, 0.22f), 12, true, -0.105f, behind: true);
                float[] hull = { 0f, -10f, 8f, 5f, 3f, 7f, -3f, 7f, -8f, 5f };
                _batcher.AddTransformedFilledPolyLove(dp, rot, hull, new Color(0.08f, 0.18f, 0.26f, 0.95f), false, -0.108f);
                _batcher.AddTransformedOutlineLove(dp, rot, hull, 1.5f, rim, false, -0.110f);
                Vector2 cockpit = _batcher.TransformLovePoint(dp, rot, 0f, -2f);
                _batcher.AddFilledCircle(cockpit, 2.2f, 8, new Color(0.75f, 0.98f, 1.0f, 0.96f), true, -0.112f);
                if (d.MaxArmor > 0f && d.Armor < d.MaxArmor - 0.5f)
                {
                    float frac = MathUtil.Clamp(d.Armor / d.MaxArmor, 0f, 1f);
                    Vector2 barL = dp + new Vector2(-9f, 14f);
                    _batcher.AddLine(barL, barL + new Vector2(18f, 0f), 3.0f, new Color(0f, 0f, 0f, 0.65f), false, -0.114f);
                    _batcher.AddLine(barL, barL + new Vector2(18f * frac, 0f), 2.2f, new Color(0.32f, 0.92f, 0.62f, 0.95f), false, -0.116f);
                }
            }

            for (int i = 0; i < comp.Decoys.Count; i++)
            {
                var dec = comp.Decoys[i];
                if (dec.IsDestroyed) continue;
                Vector2 dp = ToV2(dec.Position);
                float rot = dec.Angle - MathUtil.Pi * 0.5f;
                float flicker = 0.62f + 0.14f * MathF.Sin(tNow * 20f + dec.Id);
                float remFrac = dec.Duration > 0f ? MathUtil.Clamp(1f - dec.Age / dec.Duration, 0f, 1f) : 1f;
                _batcher.AddSoftRadialHalo(dp, dec.Radius * 1.25f, new Color(0.25f, 0.92f, 1.0f, 0.22f * flicker), 16, true, -0.085f, behind: true);
                LoveHullGeometry.DrawSeraphGhost(_batcher, dp, rot, new Color(0.25f, 0.92f, 1.0f), flicker, 1f, -0.09f);
                _batcher.AddArc(dp, dec.Radius + 6f, MathUtil.Pi * 0.5f, MathUtil.Pi * 0.5f + MathUtil.Tau * remFrac, 1.8f, 24, new Color(0.35f, 0.92f, 1.0f, 0.58f), true, -0.07f);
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
                float spd = s.Velocity.Length;
                Vector2 dir = spd > 1e-3f ? new Vector2(s.Velocity.X / spd, s.Velocity.Y / spd) : Vector2.right;
                float rot = MathF.Atan2(dir.y, dir.x) - MathUtil.Pi * 0.5f;

                if (p != null && p.IsLaser)
                {
                    float trailLen = MathF.Max(34f, p.Trail * 1.18f);
                    Vector2 tail = sp - dir * trailLen;
                    _batcher.AddFeatheredTaperQuad(sp, tail, 5.8f, 0.4f, new Color(col.r, col.g, col.b, 0.36f), new Color(col.r, col.g, col.b, 0f), true, -0.105f, behind: true);
                    _batcher.AddFeatheredTaperQuad(sp, tail + dir * 10f, 3.0f, 0.2f, new Color(1f, 0.65f, 0.92f, 0.78f), new Color(col.r, col.g, col.b, 0f), true, -0.107f);
                    _batcher.AddLine(sp, sp - dir * (trailLen * 0.6f), 1.8f, new Color(1f, 0.96f, 1f, 0.92f), true, -0.109f);
                    _batcher.AddSoftRadialHalo(sp, 8.5f, new Color(col.r, col.g, col.b, 0.42f), 12, true, -0.106f, behind: true);
                    float[] lance = { 0f, -10.5f, 4.2f, -2.5f, 3.0f, 11.5f, 0f, 5.5f, -3.0f, 11.5f, -4.2f, -2.5f };
                    _batcher.AddTransformedFilledPolyLove(sp, rot, lance, Color.white, false, -0.112f);
                    _batcher.AddTransformedOutlineLove(sp, rot, lance, 1.0f, col, false, -0.114f);
                }
                else if (p != null && p.IsOrb)
                {
                    float r = Math.Max(4.5f, p.Radius);
                    Vector2 tail = sp - dir * MathF.Max(10f, p.Trail * 0.9f);
                    _batcher.AddLine(tail, sp, r * 1.1f, new Color(col.r, col.g, col.b, 0.20f), true, -0.104f, behind: true);
                    _batcher.AddSoftRadialHalo(sp, r * 2.1f, new Color(col.r, col.g, col.b, 0.36f), 12, true, -0.105f, behind: true);
                    _batcher.AddFilledCircle(sp, r, 12, col, false, -0.11f);
                    _batcher.AddRing(sp, r, 1.0f, 14, new Color(1f, 0.94f, 0.78f, 0.85f), false, -0.112f);
                    _batcher.AddFilledCircle(sp, r * 0.56f, 8, Color.white, true, -0.115f);
                }
                else
                {
                    // Kind 1 solar-needle bullet with 3-layer tapered tail + rimmed orb head
                    float r = p != null ? MathF.Max(3.2f, p.Radius) : 3.5f;
                    float tailLen = MathF.Min(28f, p != null ? MathF.Max(14f, p.Trail) : 18f);
                    Vector2 tail = sp - dir * tailLen;
                    _batcher.AddFeatheredTaperQuad(sp, tail, 4.4f, 0.4f, new Color(col.r, col.g, col.b, 0.34f), new Color(col.r, col.g, col.b, 0f), true, -0.104f, behind: true);
                    _batcher.AddFeatheredTaperQuad(sp, tail + dir * (tailLen * 0.25f), 2.6f, 0.2f, new Color(1f, 0.76f, 0.38f, 0.72f), new Color(col.r, col.g, col.b, 0f), true, -0.106f);
                    _batcher.AddSoftRadialHalo(sp, r * 2.2f, new Color(col.r, col.g, col.b, 0.42f), 10, true, -0.105f, behind: true);
                    _batcher.AddRing(sp, r, 1.0f, 10, new Color(1f, 0.90f, 0.68f, 0.90f), false, -0.111f);
                    _batcher.AddFilledCircle(sp, r * 0.65f, 8, new Color(1f, 0.98f, 0.92f, 0.98f), false, -0.113f);
                }
            }

            // Enemy shot impacts
            var impacts = ef.Impacts;
            for (int i = 0; i < impacts.Count; i++)
            {
                var imp = impacts[i];
                float it = MathUtil.Clamp(imp.Age / 0.24f, 0f, 1f);
                float fade = 1f - it;
                float baseR = imp.Profile != null ? imp.Profile.Radius : 4f;
                Color ic = imp.Shield
                    ? new Color(0.38f, 0.88f, 1.0f, fade * 0.88f)
                    : (imp.Profile != null ? new Color(imp.Profile.R, imp.Profile.G, imp.Profile.B, fade * 0.85f) : new Color(1f, 0.65f, 0.35f, fade * 0.85f));
                _batcher.AddRing(ToV2(imp.Position), 4f + it * baseR * 4f, 1.5f, 16, ic, true, -0.12f);
            }
        }

        private void DrawProjectiles(IRenderStateProvider state)
        {
            var projectiles = state.ActiveProjectiles;
            float tNow = state.ElapsedTime;
            Color mineArmedColor = new Color(1.0f, 0.48f, 0.16f, 0.95f);
            Color mineArmingColor = new Color(0.85f, 0.78f, 0.32f, 0.85f);

            // Player projectiles never wrap across arena boundaries (matching src/combat/turret_render.lua).
            for (int i = 0; i < projectiles.Length; i++)
            {
                ref readonly ProjectileState pr = ref projectiles[i];
                float angRad = pr.Homing && pr.LaunchPhase == 1 ? pr.FacingAngle : pr.Angle;
                float rotLove = angRad - MathUtil.Pi * 0.5f;
                Vector2 dir = new Vector2(MathF.Cos(angRad), MathF.Sin(angRad));
                Vector2 pv = ToV2(pr.Position);

                if (pr.FireMode == WeaponFireMode.Mine)
                {
                    bool armed = pr.Age >= pr.MineArmDelay;
                    bool chainFlash = pr.MineChainTimer >= 0f;
                    float mp = 0.72f + 0.28f * MathF.Sin(tNow * 6f + pr.Id);
                    Color mc = chainFlash ? Color.white : (armed ? mineArmedColor : mineArmingColor);
                    if (armed)
                        _batcher.AddRing(pv, MathF.Max(14f, pr.MineTriggerRadius * (0.94f + 0.06f * MathF.Sin(tNow * 6f))), 1.1f, 24, new Color(mc.r, mc.g, mc.b, 0.28f * mp), true, -0.112f);
                    _batcher.AddSoftRadialHalo(pv, pr.Radius * 2.2f, new Color(1.0f, 0.46f, 0.16f, 0.36f * mp), 14, true, -0.114f, behind: true);
                    for (int prong = 0; prong < 6; prong++)
                    {
                        float a = pr.MineSpinAngle + prong * (MathUtil.Tau / 6f);
                        Vector2 d = new Vector2(MathF.Cos(a), MathF.Sin(a));
                        _batcher.AddLine(pv + d * (pr.Radius * 0.55f), pv + d * (pr.Radius * 1.45f), 1.3f, new Color(1.0f, 0.76f, 0.34f, 0.96f), false, -0.118f);
                    }
                    _batcher.AddFilledCircle(pv, pr.Radius * 0.72f, 10, new Color(0.18f, 0.12f, 0.10f, 0.98f), false, -0.120f);
                    _batcher.AddFilledCircle(pv, chainFlash ? pr.Radius * 0.52f : pr.Radius * 0.38f, 8, mc, true, -0.122f);
                }
                else if (pr.FireMode == WeaponFireMode.Rocket)
                {
                    if (pr.Style == "emp_orb")
                    {
                        float ep = 0.9f + 0.1f * MathF.Sin(tNow * 14f + pr.Id);
                        _batcher.AddLine(pv - dir * 16f, pv, 2.2f, new Color(0.24f, 0.58f, 1.0f, 0.45f), true, -0.114f, behind: true);
                        _batcher.AddSoftRadialHalo(pv, 15f * ep, new Color(0.24f, 0.58f, 1f, 0.48f), 14, true, -0.115f, behind: true);
                        _batcher.AddRing(pv, 9.5f * ep, 1.8f, 16, new Color(0.42f, 0.92f, 1f, 0.92f), true, -0.118f);
                        _batcher.AddFilledCircle(pv, 4.6f, 10, Color.white, false, -0.122f);
                    }
                    else if (pr.Style == "stasis_orb")
                    {
                        float sp = 0.9f + 0.1f * MathF.Sin(tNow * 12f + pr.Id);
                        _batcher.AddSoftRadialHalo(pv, 16f, new Color(0.54f, 0.34f, 1f, 0.34f), 14, true, -0.115f, behind: true);
                        _batcher.AddRing(pv, 9.5f * sp, 2.0f, 16, new Color(0.76f, 0.62f, 1f, 0.88f), true, -0.118f);
                        _batcher.AddFilledCircle(pv, 4.2f, 10, new Color(0.94f, 0.90f, 1f, 0.98f), false, -0.122f);
                    }
                    else if (pr.Style == "salvo_lance")
                    {
                        Vector2 tail = pv - dir * 32f;
                        _batcher.AddFeatheredTaperQuad(pv, tail, 4.8f, 0.5f, new Color(0.22f, 0.86f, 1.0f, 0.52f), new Color(0.14f, 0.54f, 1.0f, 0f), true, -0.114f, behind: true);
                        _batcher.AddLine(pv - dir * 18f, pv, 1.4f, Color.white, true, -0.116f);
                        _batcher.AddSoftRadialHalo(pv, 9.5f, new Color(0.28f, 0.90f, 1.0f, 0.48f), 10, true, -0.116f, behind: true);
                        float[] lance = { 0f, -9f, 3.8f, 10.5f, 0f, 5f, -3.8f, 10.5f };
                        _batcher.AddTransformedFilledPolyLove(pv, rotLove, lance, Color.white, false, -0.120f);
                        _batcher.AddTransformedOutlineLove(pv, rotLove, lance, 1.0f, new Color(0.32f, 0.92f, 1.0f, 0.92f), false, -0.122f);
                    }
                    else
                    {
                        // Homing dart (electric cyan ignited, muted grey-blue unignited)
                        bool ignited = !pr.Homing || pr.LaunchPhase != 1;
                        if (ignited)
                        {
                            Vector2 tail = pv - dir * 24f;
                            _batcher.AddFeatheredTaperQuad(pv, tail, 3.6f, 0.4f, new Color(0.22f, 0.86f, 1.0f, 0.46f), new Color(0.14f, 0.55f, 1.0f, 0f), true, -0.114f, behind: true);
                            _batcher.AddSoftRadialHalo(pv - dir * 5f, 8.5f, new Color(0.45f, 0.95f, 1.0f, 0.52f), 10, true, -0.116f, behind: true);
                            float[] dart = { 0f, -7.5f, 2.6f, 0f, 0f, 4.5f, -2.6f, 0f };
                            _batcher.AddTransformedFilledPolyLove(pv, rotLove, dart, Color.white, false, -0.120f);
                            _batcher.AddTransformedOutlineLove(pv, rotLove, dart, 0.85f, new Color(0.42f, 0.94f, 1.0f, 0.90f), false, -0.122f);
                        }
                        else
                        {
                            float[] dart = { 0f, -7.0f, 2.4f, 0f, 0f, 4.2f, -2.4f, 0f };
                            _batcher.AddTransformedFilledPolyLove(pv, rotLove, dart, new Color(0.66f, 0.74f, 0.84f, 0.92f), false, -0.120f);
                        }
                    }
                }
                else if (pr.Style == "plasma_pellet")
                {
                    _batcher.AddSoftRadialHalo(pv, pr.Radius * 2.4f, new Color(0.14f, 0.92f, 0.62f, 0.42f), 12, true, -0.114f, behind: true);
                    _batcher.AddLine(pv - dir * 9f, pv + dir * 5f, 2.6f, new Color(0.42f, 1.0f, 0.78f, 0.78f), true, -0.116f);
                    _batcher.AddFilledCircle(pv, MathF.Max(2.5f, pr.Radius * 0.72f), 10, new Color(0.92f, 1.0f, 0.96f, 0.98f), false, -0.120f);
                }
                else if (pr.Style == "tesla_bolt")
                {
                    Vector2 tail = pv - dir * 20f;
                    Vector2 perp = new Vector2(-dir.y, dir.x);
                    float j = MathF.Sin(tNow * 65f + pr.Id * 2.3f) * 3.5f;
                    Vector2 mid = Vector2.Lerp(tail, pv, 0.5f) + perp * j;
                    _batcher.AddLine(tail, pv, 6.0f, new Color(0.28f, 0.85f, 1.0f, 0.35f), true, -0.114f, behind: true);
                    _batcher.AddLine(tail, mid, 2.2f, new Color(0.86f, 0.98f, 1.0f, 0.98f), true, -0.120f);
                    _batcher.AddLine(mid, pv, 2.2f, new Color(0.86f, 0.98f, 1.0f, 0.98f), true, -0.120f);
                }
                else
                {
                    bool isRail = pr.Style == "rail_slug" || pr.Style == "railgun";
                    float cr = isRail ? MathUtil.Clamp(pr.ChargeRatio, 0f, 1f) : 0f;
                    float tailLen = isRail ? (36f + 34f * cr) : 24f;
                    float hw = isRail ? (3.2f + 2.2f * cr) : 2.3f;
                    float dLen = isRail ? (9.5f + 5.0f * cr) : 6.8f;
                    Vector2 tail = pv - dir * tailLen;

                    _batcher.AddFeatheredTaperQuad(pv, tail, isRail ? hw * 2.1f : 3.8f, 0.3f,
                        new Color(0.141f, 0.549f, 1.0f, 0.38f), new Color(0.141f, 0.549f, 1.0f, 0f), true, -0.112f, behind: true);
                    _batcher.AddFeatheredTaperQuad(pv, pv - dir * (tailLen * 0.72f), isRail ? hw * 1.15f : 2.1f, 0.2f,
                        new Color(0.220f, 0.863f, 1.0f, 0.82f), new Color(0.220f, 0.863f, 1.0f, 0f), true, -0.115f, behind: true);
                    _batcher.AddLine(pv - dir * (tailLen * 0.45f), pv, isRail ? (2.0f + 1.2f * cr) : 1.5f,
                        new Color(0.56f, 0.96f, 1.0f, 0.88f), true, -0.118f);
                    float[] diamond = { 0f, -dLen, hw, 0f, 0f, dLen * 0.65f, -hw, 0f };
                    _batcher.AddTransformedFilledPolyLove(pv, rotLove, diamond, Color.white, false, -0.120f);
                    _batcher.AddTransformedOutlineLove(pv, rotLove, diamond, 0.8f, new Color(0.56f, 0.96f, 1.0f, 0.85f), false, -0.122f);
                }
            }
        }

        private void DrawTransitionEffects(IRenderStateProvider state, Vector2 camCenter, float viewW, float viewH)
        {
            StageTransitionState tr = state.Transition;
            if (tr == null) return;

            if (tr.WarpActive)
            {
                float sf = tr.WarpSpeedFactorValue;
                float activeDur = MathF.Max(1e-4f, tr.IsEntryWarp ? StageTransitionState.EntryWarpDuration : tr.ActiveWarpDuration);
                float wp = MathUtil.Clamp((tr.WarpElapsed - tr.AlignDuration) / activeDur, 0f, 1f);
                var rcSpec = tr.SelectedGate?.Reward;
                Color rewardCol = rcSpec != null ? new Color(rcSpec.R, rcSpec.G, rcSpec.B) : new Color(0.45f, 0.92f, 1.0f);

                // Starlight tunnel edge wash
                if (sf > 0.01f)
                {
                    _batcher.AddQuad(camCenter - new Vector2(viewW * 0.55f, viewH * 0.55f),
                        camCenter + new Vector2(viewW * 0.55f, viewH * 0.55f),
                        new Color(0.32f, 0.72f, 1.0f, 0.09f * sf), true, -0.155f);
                }

                // 2-pass 3-color streaks scaled dynamically by speedFactor
                float vis = MathUtil.Clamp(sf * 1.25f, 0f, 1f);
                Vector2 dir = ToV2(tr.WarpDir);
                for (int i = 0; i < tr.Streaks.Count; i++)
                {
                    var st = tr.Streaks[i];
                    Vector2 pos = new Vector2(camCenter.x + (st.Nx - 0.5f) * viewW, camCenter.y + (st.Ny - 0.5f) * viewH);
                    float len = st.Length * (0.18f + 1.25f * sf) * st.Depth;
                    Vector2 tail = pos - dir * len;
                    Color tint = (i % 100 < 56) ? new Color(0.92f, 0.97f, 1.0f) : ((i % 100 < 82) ? new Color(0.48f, 0.86f, 1.0f) : rewardCol);
                    float a = MathUtil.Clamp((0.35f + 0.60f * st.Depth) * vis, 0f, 0.95f);
                    _batcher.AddLine(pos, tail, MathF.Max(1.8f, st.Thickness * 2.4f), new Color(tint.r, tint.g, tint.b, a * 0.22f), true, -0.16f);
                    _batcher.AddLine(pos, tail, MathF.Max(0.9f, st.Thickness), new Color(tint.r, tint.g, tint.b, a), true, -0.162f);
                }

                // Supersonic Mach-cone bow shockwave around ship nose
                if (sf > 0.08f && state.Ship != null)
                {
                    Vector2 sp = ToV2(state.Ship.Position);
                    float rot = tr.WarpAngle - MathUtil.Pi * 0.5f;
                    float coneW = 54f + 26f * sf;
                    float coneL = 66f + 34f * sf;
                    float noseY = -22f - 4f * sf;
                    const int segs = 20;
                    Vector2[] pts = new Vector2[segs + 1];
                    for (int s = 0; s <= segs; s++)
                    {
                        float u = (s / (float)segs) * 2f - 1f;
                        float lx = u * coneW;
                        float ly = noseY + MathF.Pow(MathF.Abs(u), 1.38f) * coneL;
                        pts[s] = _batcher.TransformLovePoint(sp, rot, lx, ly);
                    }
                    _batcher.AddPolyline(pts, 10.5f * sf, new Color(0.32f, 0.78f, 1.0f, 0.22f * sf), false, true, -0.165f);
                    _batcher.AddPolyline(pts, 4.2f * sf, new Color(0.68f, 0.94f, 1.0f, 0.58f * sf), false, true, -0.166f);
                    _batcher.AddPolyline(pts, 1.8f, new Color(0.96f, 0.99f, 1.0f, 0.88f * sf), false, true, -0.167f);
                }

                // Ignition & arrival additive flashes
                if (tr.WarpPhase != "align" && wp < 0.16f)
                {
                    float f = 1f - wp / 0.16f;
                    float fa = f * f * (tr.IsEntryWarp ? 0.28f : 0.42f);
                    _batcher.AddQuad(camCenter - new Vector2(viewW * 0.55f, viewH * 0.55f),
                        camCenter + new Vector2(viewW * 0.55f, viewH * 0.55f),
                        new Color(rewardCol.r, rewardCol.g, rewardCol.b, fa), true, -0.28f);
                }
                else if (wp > 0.90f)
                {
                    float fa = MathF.Sin(((wp - 0.90f) / 0.10f) * MathUtil.Pi) * 0.18f;
                    _batcher.AddQuad(camCenter - new Vector2(viewW * 0.55f, viewH * 0.55f),
                        camCenter + new Vector2(viewW * 0.55f, viewH * 0.55f),
                        new Color(0.75f, 0.95f, 1.0f, fa), true, -0.28f);
                }
            }

            // Left/Right Horizontal Blast Shutters matching src/progression/stage_transition.lua:208-267
            float closure = tr.ShutterClosure;
            if (closure > 0.005f)
            {
                float halfW = viewW * 0.5f;
                float halfH = viewH * 0.52f;
                float doorW = halfW * closure + 2f;
                float leftEdge = camCenter.x - halfW + doorW;
                float rightEdge = camCenter.x + halfW - doorW;
                float yBot = camCenter.y - halfH;
                float yTop = camCenter.y + halfH;
                float seamGlow = 0.65f + 0.35f * closure;

                Color bulkheadCol = new Color(0.022f, 0.036f, 0.064f, 0.98f);
                Color panelCol = new Color(0.050f, 0.095f, 0.150f, 0.85f);
                Color ribCol = new Color(0.28f, 0.58f, 0.74f, 0.22f);
                Color goldBevel = new Color(1.0f, 0.82f, 0.36f, 0.22f * seamGlow);
                Color goldSeam = new Color(1.0f, 0.86f, 0.44f, 0.92f * seamGlow);
                Color cyanRib = new Color(0.45f, 0.92f, 1.0f, 0.75f * seamGlow);

                // Left door + inner armor panel + horizontal ribs + leading gold/cyan seam
                _batcher.AddQuad(new Vector2(camCenter.x - halfW - 20f, yBot), new Vector2(leftEdge, yTop), bulkheadCol, false, -0.25f);
                _batcher.AddQuad(new Vector2(camCenter.x - halfW - 20f, camCenter.y - viewH * 0.36f),
                    new Vector2(leftEdge - 22f, camCenter.y + viewH * 0.36f), panelCol, false, -0.252f);
                for (float ry = yBot + 30f; ry < yTop; ry += 60f)
                {
                    _batcher.AddLine(new Vector2(camCenter.x - halfW, ry), new Vector2(leftEdge - 14f, ry), 1.0f, ribCol, false, -0.254f);
                }
                _batcher.AddQuad(new Vector2(leftEdge - 12f, yBot), new Vector2(leftEdge, yTop), goldBevel, true, -0.256f);
                _batcher.AddLine(new Vector2(leftEdge, yBot), new Vector2(leftEdge, yTop), 2.5f, goldSeam, true, -0.258f);
                _batcher.AddLine(new Vector2(leftEdge - 16f, yBot), new Vector2(leftEdge - 16f, yTop), 1.2f, cyanRib, true, -0.258f);

                // Right door + inner armor panel + horizontal ribs + leading gold/cyan seam
                _batcher.AddQuad(new Vector2(rightEdge, yBot), new Vector2(camCenter.x + halfW + 20f, yTop), bulkheadCol, false, -0.25f);
                _batcher.AddQuad(new Vector2(rightEdge + 22f, camCenter.y - viewH * 0.36f),
                    new Vector2(camCenter.x + halfW + 20f, camCenter.y + viewH * 0.36f), panelCol, false, -0.252f);
                for (float ry = yBot + 30f; ry < yTop; ry += 60f)
                {
                    _batcher.AddLine(new Vector2(rightEdge + 14f, ry), new Vector2(camCenter.x + halfW, ry), 1.0f, ribCol, false, -0.254f);
                }
                _batcher.AddQuad(new Vector2(rightEdge, yBot), new Vector2(rightEdge + 12f, yTop), goldBevel, true, -0.256f);
                _batcher.AddLine(new Vector2(rightEdge, yBot), new Vector2(rightEdge, yTop), 2.5f, goldSeam, true, -0.258f);
                _batcher.AddLine(new Vector2(rightEdge + 16f, yBot), new Vector2(rightEdge + 16f, yTop), 1.2f, cyanRib, true, -0.258f);

                // Center lock flash when closure > 0.92
                if (closure > 0.92f)
                {
                    float lockA = (closure - 0.92f) / 0.08f;
                    _batcher.AddQuad(new Vector2(camCenter.x - 3f, yBot), new Vector2(camCenter.x + 3f, yTop),
                        new Color(1.0f, 0.94f, 0.70f, lockA * 0.55f), true, -0.26f);
                }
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
