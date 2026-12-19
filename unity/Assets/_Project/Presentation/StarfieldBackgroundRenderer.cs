using System;
using SpaceGladiator.Core;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Renders the 3-layer parallax starfield (120/70/36 stars, parallax 0.10/0.28/0.60)
    /// and the stage nebula background quad driven by SG_StageBackground shader.
    /// Faithfully ports src/visual/starfield.lua and src/visual/stage_background.lua.
    /// </summary>
    public sealed class StarfieldBackgroundRenderer : IDisposable
    {
        public struct StarEntry
        {
            public float U;
            public float V;
            public float Phase;
            public float Speed;
            public float RadiusScale;
        }

        private struct LayerSpec
        {
            public int Count;
            public float Parallax;
            public float Size;
            public Color Color;
            public StarEntry[] Stars;
        }

        private const float BackgroundOverscan = 1.24f;
        private const float BoostZoomOut = 0.095f;
        private const float BackgroundParallax = 0.09f;
        private const float BackgroundSmoothing = 5.0f;

        private static readonly int TimeSecId = Shader.PropertyToID("_TimeSec");
        private static readonly int AspectId = Shader.PropertyToID("_Aspect");
        private static readonly int Mask1Id = Shader.PropertyToID("_Mask1");
        private static readonly int Mask2Id = Shader.PropertyToID("_Mask2");
        private static readonly int AmpId = Shader.PropertyToID("_Amp");
        private static readonly int ShimmerId = Shader.PropertyToID("_Shimmer");
        private static readonly int SwirlId = Shader.PropertyToID("_Swirl");
        private static readonly int ColorId = Shader.PropertyToID("_Color");
        private static readonly int MainTexId = Shader.PropertyToID("_MainTex");

        private readonly LayerSpec[] _layers;
        private readonly Texture2D[] _levelTextures = new Texture2D[3];
        private Texture2D _titleTexture;
        private Material _backgroundMat;
        private Mesh _quadMesh;
        private float _time;
        private float _u;
        private float _v;
        private float _velX;
        private float _velY;
        private int _currentLevel = 1;
        private bool _titleActive;
        private bool _initialized;

        public int TotalStarCount
        {
            get
            {
                int total = 0;
                for (int i = 0; i < _layers.Length; i++) total += _layers[i].Stars.Length;
                return total;
            }
        }

        public StarfieldBackgroundRenderer(uint seed = 0x5A7F1E1Du)
        {
            _layers = new[]
            {
                new LayerSpec { Count = 120, Parallax = 0.10f, Size = 0.60f, Color = new Color(0.48f, 0.68f, 0.92f, 0.45f) },
                new LayerSpec { Count = 70,  Parallax = 0.28f, Size = 0.95f, Color = new Color(0.73f, 0.66f, 0.96f, 0.65f) },
                new LayerSpec { Count = 36,  Parallax = 0.60f, Size = 1.40f, Color = new Color(0.70f, 0.92f, 1.00f, 0.90f) },
            };

            var rng = new Xoshiro128StarStar(seed);
            for (int i = 0; i < _layers.Length; i++)
            {
                int count = _layers[i].Count;
                _layers[i].Stars = new StarEntry[count];
                for (int k = 0; k < count; k++)
                {
                    _layers[i].Stars[k] = new StarEntry
                    {
                        U = rng.NextFloat(),
                        V = rng.NextFloat(),
                        Phase = rng.Range(0f, MathUtil.Pi * 2f),
                        Speed = rng.Range(0.7f, 2.2f),
                        RadiusScale = rng.Range(0.75f, 1.35f)
                    };
                }
            }
        }

        public void SetMode(int levelNumber, bool isTitle, bool resetOffset = false)
        {
            _currentLevel = Math.Max(1, levelNumber);
            _titleActive = isTitle;
            if (resetOffset)
            {
                _u = 0f;
                _v = 0f;
                _velX = 0f;
                _velY = 0f;
            }
        }

        public void Update(float dt, float vx, float vy, float arenaW, float arenaH, bool boostActive = false)
        {
            float clampedDt = Math.Max(0f, dt);
            _time += clampedDt;

            float blend = 1f - MathF.Exp(-BackgroundSmoothing * clampedDt);
            _velX += (vx - _velX) * blend;
            _velY += (vy - _velY) * blend;

            float du = -_velX * BackgroundParallax * clampedDt / MathF.Max(1f, arenaW);
            float dv = -_velY * BackgroundParallax * clampedDt / MathF.Max(1f, arenaH);
            _u = AdvanceBounded(_u, du);
            _v = AdvanceBounded(_v, dv);

            for (int l = 0; l < _layers.Length; l++)
            {
                ref LayerSpec layer = ref _layers[l];
                float boostMul = boostActive ? 1350f : 0f;
                float driftX = (-120f - vx * 2.8f - (vx > 0f ? boostMul : 0f)) * layer.Parallax * clampedDt;
                float driftY = (290f - vy * 2.8f) * layer.Parallax * clampedDt;
                float dxNorm = driftX / MathF.Max(1f, arenaW);
                float dyNorm = driftY / MathF.Max(1f, arenaH);
                for (int i = 0; i < layer.Stars.Length; i++)
                {
                    ref StarEntry star = ref layer.Stars[i];
                    star.U = Wrap01(star.U + dxNorm);
                    star.V = Wrap01(star.V + dyNorm);
                    star.Phase += star.Speed * clampedDt;
                }
            }
        }

        public void Render(
            DynamicGeometryBatcher batcher,
            Vector2 cameraCenter,
            float viewWidth,
            float viewHeight,
            float shipVx,
            float shipVy,
            float warpSpeedFactor = 0f,
            bool boostActive = false)
        {
            RenderInternal(null, null, null, batcher, cameraCenter, viewWidth, viewHeight, shipVx, shipVy, warpSpeedFactor, boostActive);
        }

        public void RenderToObject(
            Transform bgTransform,
            MeshFilter bgFilter,
            MeshRenderer bgRenderer,
            DynamicGeometryBatcher batcher,
            Vector2 cameraCenter,
            float viewWidth,
            float viewHeight,
            float shipVx,
            float shipVy,
            float warpSpeedFactor = 0f,
            bool boostActive = false)
        {
            RenderInternal(bgTransform, bgFilter, bgRenderer, batcher, cameraCenter, viewWidth, viewHeight, shipVx, shipVy, warpSpeedFactor, boostActive);
        }

        private void RenderInternal(
            Transform bgTransform,
            MeshFilter bgFilter,
            MeshRenderer bgRenderer,
            DynamicGeometryBatcher batcher,
            Vector2 cameraCenter,
            float viewWidth,
            float viewHeight,
            float shipVx,
            float shipVy,
            float warpSpeedFactor,
            bool boostActive)
        {
            EnsureMaterials();
            DrawBackgroundQuad(bgTransform, bgFilter, bgRenderer, cameraCenter, viewWidth, viewHeight, boostActive, warpSpeedFactor);
            if (batcher == null) return;

            Vector2 origin = cameraCenter - new Vector2(viewWidth * 0.5f, viewHeight * 0.5f);
            float boostStreak = boostActive ? 1.0f : 0f;
            float speedMag = Mathf.Sqrt(shipVx * shipVx + shipVy * shipVy);
            Vector2 velDir = speedMag > 1e-3f ? new Vector2(-shipVx / speedMag, -shipVy / speedMag) : Vector2.down;

            for (int l = 0; l < _layers.Length; l++)
            {
                ref LayerSpec layer = ref _layers[l];
                float streakLen = Mathf.Min(18f + 120f * boostStreak, layer.Parallax * (speedMag * 0.025f * (1f + 3.4f * boostStreak) + warpSpeedFactor * 42f));

                for (int i = 0; i < layer.Stars.Length; i++)
                {
                    ref readonly StarEntry star = ref layer.Stars[i];
                    Vector2 pos = new Vector2(origin.x + star.U * viewWidth, origin.y + star.V * viewHeight);
                    float twinkle = 0.65f + 0.35f * Mathf.Sin(star.Phase);
                    Color col = new Color(layer.Color.r, layer.Color.g, layer.Color.b, layer.Color.a * twinkle);
                    float r = layer.Size * star.RadiusScale;

                    if (streakLen > 1.8f)
                    {
                        Color trailCol = new Color(col.r, col.g, col.b, col.a * (0.28f + 0.48f * boostStreak));
                        batcher.AddLine(pos, pos + velDir * streakLen, Mathf.Max(0.75f, r * 0.85f), trailCol, additive: true, z: 4.6f, behind: true);
                    }
                    batcher.AddFilledCircle(pos, r, 8, col, additive: false, z: 4.5f);
                }
            }
        }

        private void DrawBackgroundQuad(Transform bgTransform, MeshFilter bgFilter, MeshRenderer bgRenderer, Vector2 cameraCenter, float viewWidth, float viewHeight, bool boostActive, float warpFactor)
        {
            if (_backgroundMat == null || _quadMesh == null) return;

            int idx = ((_currentLevel - 1) % 3 + 3) % 3;
            Texture2D tex = _titleActive ? (_titleTexture ?? _levelTextures[idx]) : _levelTextures[idx];
            if (tex == null) return;

            float overscan = _titleActive ? 1.0f : (BackgroundOverscan - (boostActive ? BoostZoomOut : 0f));
            float quadW = Mathf.Max(viewWidth, viewHeight * (tex.width / Mathf.Max(1f, (float)tex.height))) * overscan;
            float quadH = quadW * (tex.height / Mathf.Max(1f, (float)tex.width));

            float maxShiftX = Mathf.Max(0f, (quadW - viewWidth) * 0.5f);
            float maxShiftY = Mathf.Max(0f, (quadH - viewHeight) * 0.5f);
            Vector2 shake = warpFactor > 0.01f
                ? new Vector2(Mathf.Sin(_time * 43f), Mathf.Cos(_time * 37f)) * (8f * warpFactor)
                : Vector2.zero;

            Vector3 center = new Vector3(
                cameraCenter.x + _u * maxShiftX + shake.x,
                cameraCenter.y + _v * maxShiftY + shake.y,
                6.0f);

            _backgroundMat.SetTexture(MainTexId, tex);
            _backgroundMat.SetFloat(TimeSecId, _time);
            _backgroundMat.SetVector(AspectId, new Vector4(tex.width / Mathf.Max(1f, (float)tex.height), 1f, 0f, 0f));

            ApplyLevelUniforms(idx + 1, _titleActive);
            float alpha = _titleActive ? 0.50f : 0.40f;
            Color tint = _titleActive ? new Color(1.00f, 1.00f, 1.00f, alpha) : new Color(0.88f, 0.90f, 0.94f, alpha);
            _backgroundMat.SetColor(ColorId, tint);

            if (bgTransform != null && bgFilter != null && bgRenderer != null)
            {
                bgTransform.position = center;
                bgTransform.rotation = Quaternion.identity;
                bgTransform.localScale = new Vector3(quadW, quadH, 1f);
                if (bgFilter.sharedMesh != _quadMesh) bgFilter.sharedMesh = _quadMesh;
                if (bgRenderer.sharedMaterial != _backgroundMat) bgRenderer.sharedMaterial = _backgroundMat;
                bgRenderer.enabled = true;
            }
            else
            {
                Matrix4x4 trs = Matrix4x4.TRS(center, Quaternion.identity, new Vector3(quadW, quadH, 1f));
                Graphics.DrawMesh(_quadMesh, trs, _backgroundMat, 0);
            }
        }

        private void ApplyLevelUniforms(int level, bool isTitle)
        {
            if (isTitle)
            {
                _backgroundMat.SetVector(Mask1Id, new Vector4(0.67f, 0.36f, 0.18f, 0f));
                _backgroundMat.SetVector(Mask2Id, new Vector4(0.86f, 0.17f, 0.10f, 0f));
                _backgroundMat.SetFloat(AmpId, 0.0032f);
                _backgroundMat.SetFloat(ShimmerId, 0.10f);
                _backgroundMat.SetFloat(SwirlId, 0f);
                return;
            }

            switch (level)
            {
                case 3:
                    _backgroundMat.SetVector(Mask1Id, new Vector4(0.27f, 0.56f, 0.08f, 0f));
                    _backgroundMat.SetVector(Mask2Id, Vector4.zero);
                    _backgroundMat.SetFloat(AmpId, 0.0024f);
                    _backgroundMat.SetFloat(ShimmerId, 0.09f);
                    _backgroundMat.SetFloat(SwirlId, 0.0035f);
                    break;
                case 2:
                    _backgroundMat.SetVector(Mask1Id, Vector4.zero);
                    _backgroundMat.SetVector(Mask2Id, Vector4.zero);
                    _backgroundMat.SetFloat(AmpId, 0.0028f);
                    _backgroundMat.SetFloat(ShimmerId, 0.08f);
                    _backgroundMat.SetFloat(SwirlId, 0f);
                    break;
                default:
                    _backgroundMat.SetVector(Mask1Id, new Vector4(0.17f, 0.78f, 0.11f, 0f));
                    _backgroundMat.SetVector(Mask2Id, Vector4.zero);
                    _backgroundMat.SetFloat(AmpId, 0.0022f);
                    _backgroundMat.SetFloat(ShimmerId, 0.06f);
                    _backgroundMat.SetFloat(SwirlId, 0f);
                    break;
            }
        }

        private void EnsureMaterials()
        {
            if (_initialized) return;
            _initialized = true;

            Shader shader = Shader.Find("SpaceGladiator/StageBackground")
                            ?? Shader.Find("Universal Render Pipeline/Unlit")
                            ?? Shader.Find("Unlit/Texture");
            if (shader != null)
            {
                _backgroundMat = new Material(shader);
            }

            _quadMesh = new Mesh { name = "SG_BgQuad" };
            _quadMesh.SetVertices(new[]
            {
                new Vector3(-0.5f, -0.5f, 0f),
                new Vector3(0.5f, -0.5f, 0f),
                new Vector3(0.5f, 0.5f, 0f),
                new Vector3(-0.5f, 0.5f, 0f),
            });
            _quadMesh.SetUVs(0, new[]
            {
                new Vector2(0f, 0f),
                new Vector2(1f, 0f),
                new Vector2(1f, 1f),
                new Vector2(0f, 1f),
            });
            _quadMesh.SetTriangles(new[] { 0, 1, 2, 0, 2, 3 }, 0);
            _quadMesh.SetColors(new[] { Color.white, Color.white, Color.white, Color.white });
            _quadMesh.RecalculateBounds();

            _levelTextures[0] = Resources.Load<Texture2D>("Backgrounds/level_1");
            _levelTextures[1] = Resources.Load<Texture2D>("Backgrounds/level_2");
            _levelTextures[2] = Resources.Load<Texture2D>("Backgrounds/level_3");
            _titleTexture = Resources.Load<Texture2D>("Backgrounds/GameTitle");
        }

        private static float AdvanceBounded(float u, float du)
        {
            if (MathF.Abs(du) <= 1e-8f) return u;
            if (u * du >= 0f)
            {
                float s = du > 0f ? 1f : -1f;
                float dist = MathF.Max(0f, 1f - s * u);
                return MathUtil.Clamp(s * (1f - dist * MathF.Exp(-MathF.Abs(du))), -1f, 1f);
            }
            if (MathF.Abs(du) <= MathF.Abs(u))
            {
                return MathUtil.Clamp(u + du, -1f, 1f);
            }
            float remaining = u + du;
            float sign = remaining > 0f ? 1f : -1f;
            return MathUtil.Clamp(sign * (1f - MathF.Exp(-MathF.Abs(remaining))), -1f, 1f);
        }

        private static float Wrap01(float v)
        {
            v %= 1f;
            if (v < 0f) v += 1f;
            return v;
        }

        public void Dispose()
        {
            if (_backgroundMat != null)
            {
                UnityEngine.Object.DestroyImmediate(_backgroundMat);
                _backgroundMat = null;
            }
            if (_quadMesh != null)
            {
                UnityEngine.Object.DestroyImmediate(_quadMesh);
                _quadMesh = null;
            }
        }
    }
}
