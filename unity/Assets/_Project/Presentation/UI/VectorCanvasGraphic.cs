using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.Presentation.UI
{
    /// <summary>
    /// High-performance uGUI procedural vector batching MaskableGraphic supporting Alpha or Additive blending.
    /// Converts 1280x720 top-left virtual pixel coordinates (matching LOVE2D coordinates)
    /// into RectTransform local space, eliminating vertical inversion bugs when porting UI layouts.
    /// </summary>
    [RequireComponent(typeof(CanvasRenderer))]
    public sealed class VectorCanvasGraphic : MaskableGraphic
    {
        public const int MaxVerticesPerBatch = 60000;

        private struct Vert
        {
            public Vector2 Pos;
            public Vector2 Uv;
            public Color32 Col;
        }

        private readonly List<Vert> _verts = new List<Vert>(2048);
        private readonly List<int> _indices = new List<int>(4096);
        private bool _additive;
        private Material _ownedMat;
        private Material _customMat;

        private static readonly int SrcBlendProp = Shader.PropertyToID("_SrcBlend");
        private static readonly int DstBlendProp = Shader.PropertyToID("_DstBlend");

        public Vector2? VirtualSizeOverride { get; set; }
        public int VertexCount => _verts.Count;
        public int TriangleCount => _indices.Count / 3;

        public void SetAdditive(bool additive)
        {
            if (_customMat != null) return;
            if (_additive == additive && _ownedMat != null) return;
            _additive = additive;
            EnsureMaterial();
        }

        public void SetCustomMaterial(Material mat)
        {
            _customMat = mat;
            material = mat;
            SetMaterialDirty();
        }

        protected override void Awake()
        {
            base.Awake();
            raycastTarget = false;
            EnsureMaterial();
        }

        protected override void OnDestroy()
        {
            if (_ownedMat != null)
            {
                DestroyImmediate(_ownedMat);
                _ownedMat = null;
            }
            base.OnDestroy();
        }

        private void EnsureMaterial()
        {
            if (_customMat != null)
            {
                material = _customMat;
                return;
            }
            if (_ownedMat != null)
            {
                DestroyImmediate(_ownedMat);
                _ownedMat = null;
            }
            Shader s = Shader.Find("SpaceGladiator/VectorUI") ?? Shader.Find("UI/Default");
            if (s != null)
            {
                _ownedMat = new Material(s);
                if (_ownedMat.HasProperty(SrcBlendProp))
                {
                    _ownedMat.SetFloat(SrcBlendProp, (float)UnityEngine.Rendering.BlendMode.SrcAlpha);
                    _ownedMat.SetFloat(DstBlendProp, _additive
                        ? (float)UnityEngine.Rendering.BlendMode.One
                        : (float)UnityEngine.Rendering.BlendMode.OneMinusSrcAlpha);
                }
                material = _ownedMat;
            }
        }

        public void ClearGeometry()
        {
            _verts.Clear();
            _indices.Clear();
        }

        public void Commit()
        {
            SetVerticesDirty();
        }

        /// <summary>
        /// Converts 1280x720 top-left coordinates (0,0 = top-left, 1280,720 = bottom-right)
        /// into Canvas local space centered at (0,0) with +Y up.
        /// </summary>
        public Vector2 ToLocal(float vx, float vy)
        {
            if (VirtualSizeOverride.HasValue)
            {
                Vector2 vs = VirtualSizeOverride.Value;
                return new Vector2(vx - vs.x * 0.5f, vs.y * 0.5f - vy);
            }
            Rect r = rectTransform.rect;
            float w = r.width > 1f ? r.width : 1280f;
            float h = r.height > 1f ? r.height : 720f;
            return new Vector2(vx - w * 0.5f, h * 0.5f - vy);
        }

        public void AddQuad(float x0, float y0, float w, float h, Color col)
        {
            AddQuadColors(x0, y0, x0 + w, y0, x0 + w, y0 + h, x0, y0 + h, col, col, col, col);
        }

        public void AddGradientQuadH(float x0, float y0, float w, float h, Color leftCol, Color rightCol)
        {
            AddQuadColors(x0, y0, x0 + w, y0, x0 + w, y0 + h, x0, y0 + h, leftCol, rightCol, rightCol, leftCol);
        }

        public void AddGradientQuadV(float x0, float y0, float w, float h, Color topCol, Color botCol)
        {
            AddQuadColors(x0, y0, x0 + w, y0, x0 + w, y0 + h, x0, y0 + h, topCol, topCol, botCol, botCol);
        }

        public void AddQuadColors(
            float x0, float y0,
            float x1, float y1,
            float x2, float y2,
            float x3, float y3,
            Color c0, Color c1, Color c2, Color c3)
        {
            if (_verts.Count + 4 > MaxVerticesPerBatch) return;
            int baseIdx = _verts.Count;
            _verts.Add(new Vert { Pos = ToLocal(x0, y0), Uv = new Vector2(0f, 1f), Col = c0 });
            _verts.Add(new Vert { Pos = ToLocal(x1, y1), Uv = new Vector2(1f, 1f), Col = c1 });
            _verts.Add(new Vert { Pos = ToLocal(x2, y2), Uv = new Vector2(1f, 0f), Col = c2 });
            _verts.Add(new Vert { Pos = ToLocal(x3, y3), Uv = new Vector2(0f, 0f), Col = c3 });
            _indices.Add(baseIdx);
            _indices.Add(baseIdx + 1);
            _indices.Add(baseIdx + 2);
            _indices.Add(baseIdx);
            _indices.Add(baseIdx + 2);
            _indices.Add(baseIdx + 3);
        }

        public void AddTriangle(float x0, float y0, float x1, float y1, float x2, float y2, Color c0, Color c1, Color c2)
        {
            if (_verts.Count + 3 > MaxVerticesPerBatch) return;
            int baseIdx = _verts.Count;
            _verts.Add(new Vert { Pos = ToLocal(x0, y0), Uv = new Vector2(0.5f, 0.5f), Col = c0 });
            _verts.Add(new Vert { Pos = ToLocal(x1, y1), Uv = new Vector2(0.5f, 0.5f), Col = c1 });
            _verts.Add(new Vert { Pos = ToLocal(x2, y2), Uv = new Vector2(0.5f, 0.5f), Col = c2 });
            _indices.Add(baseIdx);
            _indices.Add(baseIdx + 1);
            _indices.Add(baseIdx + 2);
        }

        public void AddLine(float x0, float y0, float x1, float y1, float thickness, Color col)
        {
            float dx = x1 - x0;
            float dy = y1 - y0;
            float lenSq = dx * dx + dy * dy;
            if (lenSq <= 1e-6f || thickness <= 0f) return;
            float inv = 1f / MathF.Sqrt(lenSq);
            float nx = -dy * inv * (thickness * 0.5f);
            float ny = dx * inv * (thickness * 0.5f);
            AddQuadColors(
                x0 - nx, y0 - ny,
                x1 - nx, y1 - ny,
                x1 + nx, y1 + ny,
                x0 + nx, y0 + ny,
                col, col, col, col);
        }

        public void AddRectOutline(float x, float y, float w, float h, float thickness, Color col)
        {
            AddLine(x, y, x + w, y, thickness, col);
            AddLine(x + w, y, x + w, y + h, thickness, col);
            AddLine(x + w, y + h, x, y + h, thickness, col);
            AddLine(x, y + h, x, y, thickness, col);
        }

        public void AddPolyline(IReadOnlyList<Vector2> pts, float thickness, Color col, bool closed = false)
        {
            if (pts == null || pts.Count < 2) return;
            for (int i = 0; i < pts.Count - 1; i++)
            {
                AddLine(pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y, thickness, col);
            }
            if (closed && pts.Count > 2)
            {
                AddLine(pts[pts.Count - 1].x, pts[pts.Count - 1].y, pts[0].x, pts[0].y, thickness, col);
            }
        }

        public void AddRing(float cx, float cy, float radius, float thickness, int segments, Color col)
        {
            AddArc(cx, cy, radius, 0f, MathF.PI * 2f, thickness, segments, col);
        }

        /// <summary>
        /// Draws an arc in top-left screen coordinates where angle 0 = +X, pi/2 = +Y (down) or any standard radian range.
        /// </summary>
        public void AddArc(float cx, float cy, float radius, float startRad, float endRad, float thickness, int segments, Color col)
        {
            if (radius <= 0f || MathF.Abs(endRad - startRad) <= 1e-4f) return;
            int segs = Math.Max(2, segments);
            float half = thickness * 0.5f;
            float rIn = MathF.Max(0.25f, radius - half);
            float rOut = radius + half;
            if (_verts.Count + (segs + 1) * 2 > MaxVerticesPerBatch) return;

            int baseIdx = _verts.Count;
            Color32 c32 = col;
            for (int i = 0; i <= segs; i++)
            {
                float a = Mathf.Lerp(startRad, endRad, i / (float)segs);
                float c = MathF.Cos(a);
                float s = MathF.Sin(a);
                _verts.Add(new Vert { Pos = ToLocal(cx + c * rIn, cy + s * rIn), Uv = new Vector2(i / (float)segs, 0f), Col = c32 });
                _verts.Add(new Vert { Pos = ToLocal(cx + c * rOut, cy + s * rOut), Uv = new Vector2(i / (float)segs, 1f), Col = c32 });
            }
            for (int i = 0; i < segs; i++)
            {
                int v0 = baseIdx + i * 2;
                int v1 = v0 + 1;
                int v2 = v0 + 3;
                int v3 = v0 + 2;
                _indices.Add(v0); _indices.Add(v1); _indices.Add(v2);
                _indices.Add(v0); _indices.Add(v2); _indices.Add(v3);
            }
        }

        public void AddFilledCircle(float cx, float cy, float radius, int segments, Color col)
        {
            if (radius <= 0f) return;
            int segs = Math.Max(6, segments);
            if (_verts.Count + segs + 1 > MaxVerticesPerBatch) return;
            int baseIdx = _verts.Count;
            Color32 c32 = col;
            _verts.Add(new Vert { Pos = ToLocal(cx, cy), Uv = new Vector2(0.5f, 0.5f), Col = c32 });
            for (int i = 0; i < segs; i++)
            {
                float a = i * (MathF.PI * 2f / segs);
                _verts.Add(new Vert { Pos = ToLocal(cx + MathF.Cos(a) * radius, cy + MathF.Sin(a) * radius), Uv = new Vector2(0.5f, 0.5f), Col = c32 });
            }
            for (int i = 0; i < segs; i++)
            {
                _indices.Add(baseIdx);
                _indices.Add(baseIdx + 1 + i);
                _indices.Add(baseIdx + 1 + ((i + 1) % segs));
            }
        }

        public void AddSoftRadial(float cx, float cy, float radius, Color centerCol, int segments = 24)
        {
            if (radius <= 0f) return;
            int segs = Math.Max(8, segments);
            if (_verts.Count + segs + 1 > MaxVerticesPerBatch) return;
            int baseIdx = _verts.Count;
            Color edgeCol = new Color(centerCol.r, centerCol.g, centerCol.b, 0f);
            _verts.Add(new Vert { Pos = ToLocal(cx, cy), Uv = new Vector2(0.5f, 0.5f), Col = centerCol });
            for (int i = 0; i < segs; i++)
            {
                float a = i * (MathF.PI * 2f / segs);
                _verts.Add(new Vert { Pos = ToLocal(cx + MathF.Cos(a) * radius, cy + MathF.Sin(a) * radius), Uv = new Vector2(0.5f, 0.5f), Col = edgeCol });
            }
            for (int i = 0; i < segs; i++)
            {
                _indices.Add(baseIdx);
                _indices.Add(baseIdx + 1 + i);
                _indices.Add(baseIdx + 1 + ((i + 1) % segs));
            }
        }

        public void AddDiamond(float cx, float cy, float r, Color col)
        {
            AddQuadColors(cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy, col, col, col, col);
        }

        public void AddHollowDiamond(float cx, float cy, float r, float thickness, Color col)
        {
            AddLine(cx, cy - r, cx + r, cy, thickness, col);
            AddLine(cx + r, cy, cx, cy + r, thickness, col);
            AddLine(cx, cy + r, cx - r, cy, thickness, col);
            AddLine(cx - r, cy, cx, cy - r, thickness, col);
        }

        public void AddPolygonFilled(IReadOnlyList<Vector2> pts, Color col)
        {
            if (pts == null || pts.Count < 3) return;
            float cx = 0f, cy = 0f;
            for (int i = 0; i < pts.Count; i++) { cx += pts[i].x; cy += pts[i].y; }
            cx /= pts.Count;
            cy /= pts.Count;
            if (_verts.Count + pts.Count + 1 > MaxVerticesPerBatch) return;
            int baseIdx = _verts.Count;
            Color32 c32 = col;
            _verts.Add(new Vert { Pos = ToLocal(cx, cy), Uv = new Vector2(0.5f, 0.5f), Col = c32 });
            for (int i = 0; i < pts.Count; i++)
            {
                _verts.Add(new Vert { Pos = ToLocal(pts[i].x, pts[i].y), Uv = new Vector2(0.5f, 0.5f), Col = c32 });
            }
            for (int i = 0; i < pts.Count; i++)
            {
                _indices.Add(baseIdx);
                _indices.Add(baseIdx + 1 + i);
                _indices.Add(baseIdx + 1 + ((i + 1) % pts.Count));
            }
        }

        public void AddPolygonOutline(IReadOnlyList<Vector2> pts, float thickness, Color col)
        {
            AddPolyline(pts, thickness, col, closed: true);
        }

        /// <summary>
        /// Exact port of tech_tree_ui.lua's drawPartialClosedLoop: traces fraction [0..1]
        /// clockwise around a closed polygon starting from the topmost vertex, returning the tip.
        /// </summary>
        public Vector2 AddPartialPolygonLoop(IReadOnlyList<Vector2> pts, float frac, float thickness, Color col)
        {
            if (pts == null || pts.Count < 3 || frac <= 0.002f) return Vector2.zero;
            int n = pts.Count;
            int bestIdx = 0;
            float bestY = float.MaxValue;
            for (int i = 0; i < n; i++)
            {
                if (pts[i].y < bestY) { bestY = pts[i].y; bestIdx = i; }
            }

            float totalLen = 0f;
            for (int k = 0; k < n; k++)
            {
                Vector2 a = pts[(bestIdx + k) % n];
                Vector2 b = pts[(bestIdx + k + 1) % n];
                totalLen += Vector2.Distance(a, b);
            }
            if (totalLen <= 1e-4f) return pts[bestIdx];

            float target = totalLen * Mathf.Clamp01(frac);
            float acc = 0f;
            Vector2 tip = pts[bestIdx];
            for (int k = 0; k < n; k++)
            {
                Vector2 a = pts[(bestIdx + k) % n];
                Vector2 b = pts[(bestIdx + k + 1) % n];
                float len = Vector2.Distance(a, b);
                if (acc + len <= target + 1e-4f)
                {
                    AddLine(a.x, a.y, b.x, b.y, thickness, col);
                    tip = b;
                    acc += len;
                }
                else
                {
                    float t = len > 1e-4f ? (target - acc) / len : 0f;
                    tip = Vector2.Lerp(a, b, t);
                    AddLine(a.x, a.y, tip.x, tip.y, thickness, col);
                    break;
                }
            }
            return tip;
        }

        public void AddSoftEllipse(float cx, float cy, float rx, float ry, Color centerCol, int segments = 24)
        {
            if (rx <= 0f || ry <= 0f || centerCol.a <= 0.002f) return;
            int segs = Math.Max(8, segments);
            // 4-ring Gaussian radial falloff eliminates the hard outer Mach-band ring seen on single-ring linear fans.
            float[] radii = { 0.25f, 0.50f, 0.78f, 1.00f };
            float[] alphas = { 0.62f, 0.26f, 0.06f, 0.00f };
            int neededVerts = 1 + radii.Length * segs;
            if (_verts.Count + neededVerts > MaxVerticesPerBatch) return;

            int centerIdx = _verts.Count;
            Vector2 uv = new Vector2(0.5f, 0.5f);
            _verts.Add(new Vert { Pos = ToLocal(cx, cy), Uv = uv, Col = (Color32)centerCol });

            int[] ringStarts = new int[radii.Length];
            for (int rIdx = 0; rIdx < radii.Length; rIdx++)
            {
                ringStarts[rIdx] = _verts.Count;
                float rf = radii[rIdx];
                Color32 rc = new Color(centerCol.r, centerCol.g, centerCol.b, centerCol.a * alphas[rIdx]);
                for (int i = 0; i < segs; i++)
                {
                    float a = i * (MathF.PI * 2f / segs);
                    _verts.Add(new Vert { Pos = ToLocal(cx + MathF.Cos(a) * rx * rf, cy + MathF.Sin(a) * ry * rf), Uv = uv, Col = rc });
                }
            }

            // Innermost fan
            for (int i = 0; i < segs; i++)
            {
                int next = (i + 1) % segs;
                _indices.Add(centerIdx);
                _indices.Add(ringStarts[0] + i);
                _indices.Add(ringStarts[0] + next);
            }
            // Outer Gaussian bands
            for (int rIdx = 0; rIdx < radii.Length - 1; rIdx++)
            {
                int r0 = ringStarts[rIdx];
                int r1 = ringStarts[rIdx + 1];
                for (int i = 0; i < segs; i++)
                {
                    int next = (i + 1) % segs;
                    _indices.Add(r0 + i);
                    _indices.Add(r1 + i);
                    _indices.Add(r1 + next);
                    _indices.Add(r0 + i);
                    _indices.Add(r1 + next);
                    _indices.Add(r0 + next);
                }
            }
        }

        /// <summary>
        /// Multi-stop horizontal Gaussian optical beam matching Theme.createSoftBeam2DMesh.
        /// Center hot spot sits at xOrigin + w * peakFrac.
        /// </summary>
        public void AddFeatheredBeamH(float xOrigin, float cy, float w, float halfH, float peakFrac, Color col, float alpha)
        {
            if (w <= 1f || halfH <= 0.2f || alpha <= 0.002f) return;
            float[] xs = { 0f, peakFrac * 0.45f, peakFrac, peakFrac + (1f - peakFrac) * 0.35f, peakFrac + (1f - peakFrac) * 0.72f, 1f };
            float[] xA = { 0f, 0.38f, 1f, 0.56f, 0.16f, 0f };
            float[] ys = { -1f, -0.45f, 0f, 0.45f, 1f };
            float[] yA = { 0f, 0.36f, 1f, 0.36f, 0f };

            for (int iy = 0; iy < ys.Length - 1; iy++)
            {
                float y0 = cy + ys[iy] * halfH;
                float y1 = cy + ys[iy + 1] * halfH;
                for (int ix = 0; ix < xs.Length - 1; ix++)
                {
                    float x0 = xOrigin + xs[ix] * w;
                    float x1 = xOrigin + xs[ix + 1] * w;
                    Color c00 = new Color(col.r, col.g, col.b, alpha * xA[ix] * yA[iy]);
                    Color c10 = new Color(col.r, col.g, col.b, alpha * xA[ix + 1] * yA[iy]);
                    Color c11 = new Color(col.r, col.g, col.b, alpha * xA[ix + 1] * yA[iy + 1]);
                    Color c01 = new Color(col.r, col.g, col.b, alpha * xA[ix] * yA[iy + 1]);
                    AddQuadColors(x0, y0, x1, y0, x1, y1, x0, y1, c00, c10, c11, c01);
                }
            }
        }

        public void AddFeatheredStreakV(float cx, float yOrigin, float halfW, float h, Color col, float alpha)
        {
            if (h <= 1f || halfW <= 0.2f || alpha <= 0.002f) return;
            float[] xs = { -1f, -0.35f, 0f, 0.35f, 1f };
            float[] xA = { 0f, 0.45f, 1f, 0.45f, 0f };
            float[] ys = { 0f, 0.25f, 0.5f, 0.75f, 1f };
            float[] yA = { 0f, 0.30f, 1f, 0.30f, 0f };

            for (int iy = 0; iy < ys.Length - 1; iy++)
            {
                float y0 = yOrigin + ys[iy] * h;
                float y1 = yOrigin + ys[iy + 1] * h;
                for (int ix = 0; ix < xs.Length - 1; ix++)
                {
                    float x0 = cx + xs[ix] * halfW;
                    float x1 = cx + xs[ix + 1] * halfW;
                    Color c00 = new Color(col.r, col.g, col.b, alpha * xA[ix] * yA[iy]);
                    Color c10 = new Color(col.r, col.g, col.b, alpha * xA[ix + 1] * yA[iy]);
                    Color c11 = new Color(col.r, col.g, col.b, alpha * xA[ix + 1] * yA[iy + 1]);
                    Color c01 = new Color(col.r, col.g, col.b, alpha * xA[ix] * yA[iy + 1]);
                    AddQuadColors(x0, y0, x1, y0, x1, y1, x0, y1, c00, c10, c11, c01);
                }
            }
        }

        /// <summary>
        /// Exact port of Theme.drawMenuLightFlare: outer halo, inner halo, hot white core,
        /// plus horizontal and vertical feathered anamorphic streaks.
        /// </summary>
        public void AddAnamorphicFlare(
            float cx, float cy,
            float haloRx, float haloRy, float outerAlpha,
            float coreRx, float coreRy, float coreAlpha,
            float horizW, float horizH, float horizAlpha,
            float vertW, float vertH, float vertAlpha,
            Color glowCol)
        {
            AddSoftEllipse(cx, cy, haloRx, haloRy, new Color(glowCol.r, glowCol.g, glowCol.b, outerAlpha), 24);
            AddSoftEllipse(cx, cy, haloRx * 0.48f, haloRy * 0.56f, new Color(glowCol.r, glowCol.g, glowCol.b, outerAlpha * 1.25f), 20);
            AddSoftEllipse(cx, cy, coreRx, coreRy, new Color(0.95f, 0.99f, 1.00f, coreAlpha), 16);
            if (horizW > 1f && horizAlpha > 0.002f)
            {
                AddFeatheredBeamH(cx - horizW * 0.5f, cy, horizW, horizH * 0.5f, 0.5f, glowCol, horizAlpha);
            }
            if (vertW > 0.5f && vertAlpha > 0.002f)
            {
                AddFeatheredStreakV(cx, cy - vertH * 0.5f, vertW * 0.5f, vertH, glowCol, vertAlpha);
            }
        }

        /// <summary>
        /// Multi-band undulating Gaussian optical wave ribbon matching fever_bar.lua & replay_bar.lua.
        /// Returns the final tip position for attaching a starburst playhead flare.
        /// </summary>
        public Vector2 AddMultiBandWaveRibbon(float x0, float y0, float fillW, float halfH, float timeSec, Color col, float alpha, int segments = 48)
        {
            if (fillW <= 2f || alpha <= 0.005f) return new Vector2(x0, y0);
            float[] yFracs = { -1f, -0.50f, -0.18f, 0f, 0.18f, 0.50f, 1f };
            float[] yMults = { 0f, 0.14f, 0.62f, 1f, 0.62f, 0.14f, 0f };
            Vector2 prev = new Vector2(x0, y0);
            float prevA = 0f;
            float prevT = 1f;
            float leftFadeSpan = Mathf.Min(14f, Mathf.Max(1f, fillW * 0.25f));
            float tipStart = Mathf.Max(0f, fillW - 22f);

            for (int i = 1; i <= segments; i++)
            {
                float u = i / (float)segments;
                float dist = u * fillW;
                float startTaper = Mathf.SmoothStep(0f, 1f, Mathf.Clamp01(dist / 28f));
                float tipTaper = 1f - 0.55f * Mathf.SmoothStep(0f, 1f, tipStart < fillW ? Mathf.Clamp01((dist - tipStart) / (fillW - tipStart)) : 1f);
                float dy = startTaper * tipTaper * (MathF.Sin(dist * 0.048f - timeSec * 4.8f) * 0.95f + MathF.Sin(dist * 0.105f - timeSec * 7.8f) * 0.36f);
                float leftFade = Mathf.SmoothStep(0f, 1f, Mathf.Clamp01(dist / leftFadeSpan));
                float shimmer = 0.90f + 0.10f * MathF.Sin(dist * 0.032f - timeSec * 3.6f);
                float curA = leftFade * shimmer;
                float curT = 1f + 0.14f * (0.5f + 0.5f * MathF.Sin(dist * 0.055f - timeSec * 5.4f));
                Vector2 cur = new Vector2(x0 + dist, y0 + dy);

                for (int b = 0; b < yFracs.Length - 1; b++)
                {
                    float a00 = alpha * prevA * yMults[b];
                    float a10 = alpha * curA * yMults[b];
                    float a11 = alpha * curA * yMults[b + 1];
                    float a01 = alpha * prevA * yMults[b + 1];
                    AddQuadColors(
                        prev.x, prev.y + yFracs[b] * halfH * prevT,
                        cur.x, cur.y + yFracs[b] * halfH * curT,
                        cur.x, cur.y + yFracs[b + 1] * halfH * curT,
                        prev.x, prev.y + yFracs[b + 1] * halfH * prevT,
                        new Color(col.r, col.g, col.b, a00),
                        new Color(col.r, col.g, col.b, a10),
                        new Color(col.r, col.g, col.b, a11),
                        new Color(col.r, col.g, col.b, a01));
                }

                prev = cur;
                prevA = curA;
                prevT = curT;
            }
            return prev;
        }

        public void AddRoundedRect(float x, float y, float w, float h, float r, Color col, int cornerSegs = 4)
        {
            if (w <= 0f || h <= 0f) return;
            float rad = Mathf.Clamp(r, 0f, Mathf.Min(w, h) * 0.5f);
            if (rad <= 0.25f) { AddQuad(x, y, w, h, col); return; }
            var pts = BuildRoundedRectPoints(x, y, w, h, rad, cornerSegs);
            AddPolygonFilled(pts, col);
        }

        public void AddRoundedRectOutline(float x, float y, float w, float h, float r, float thickness, Color col, int cornerSegs = 4)
        {
            if (w <= 0f || h <= 0f) return;
            float rad = Mathf.Clamp(r, 0f, Mathf.Min(w, h) * 0.5f);
            if (rad <= 0.25f) { AddRectOutline(x, y, w, h, thickness, col); return; }
            var pts = BuildRoundedRectPoints(x, y, w, h, rad, cornerSegs);
            AddPolygonOutline(pts, thickness, col);
        }

        private static List<Vector2> BuildRoundedRectPoints(float x, float y, float w, float h, float rad, int segs)
        {
            var pts = new List<Vector2>((segs + 1) * 4);
            float[] cx = { x + w - rad, x + w - rad, x + rad, x + rad };
            float[] cy = { y + rad, y + h - rad, y + h - rad, y + rad };
            float[] a0 = { -MathF.PI * 0.5f, 0f, MathF.PI * 0.5f, MathF.PI };
            for (int c = 0; c < 4; c++)
            {
                for (int s = 0; s <= segs; s++)
                {
                    float a = a0[c] + (s / (float)segs) * (MathF.PI * 0.5f);
                    pts.Add(new Vector2(cx[c] + MathF.Cos(a) * rad, cy[c] + MathF.Sin(a) * rad));
                }
            }
            return pts;
        }

        /// <summary>
        /// Draws a curved UV-mapped arc strip directly in virtual pixels for SG_ShieldArcCloud or SG_HullSteel.
        /// </summary>
        public void AddCurvedUvArcStrip(float cx, float cy, float rIn, float rOut, float startRad, float endRad, int segments, Color col, bool pixelUvForSteel = false)
        {
            if (rOut <= rIn || MathF.Abs(endRad - startRad) <= 1e-4f) return;
            int segs = Math.Max(4, segments);
            if (_verts.Count + (segs + 1) * 2 > MaxVerticesPerBatch) return;
            int baseIdx = _verts.Count;
            Color32 c32 = col;
            float rMid = (rIn + rOut) * 0.5f;
            float halfT = (rOut - rIn) * 0.5f;
            for (int i = 0; i <= segs; i++)
            {
                float u = i / (float)segs;
                float a = Mathf.Lerp(startRad, endRad, u);
                float cs = MathF.Cos(a);
                float sn = MathF.Sin(a);
                if (pixelUvForSteel)
                {
                    float arcPx = (a - startRad) * rMid;
                    _verts.Add(new Vert { Pos = ToLocal(cx + cs * rIn, cy + sn * rIn), Uv = new Vector2(arcPx, -halfT), Col = c32 });
                    _verts.Add(new Vert { Pos = ToLocal(cx + cs * rOut, cy + sn * rOut), Uv = new Vector2(arcPx, halfT), Col = c32 });
                }
                else
                {
                    _verts.Add(new Vert { Pos = ToLocal(cx + cs * rIn, cy + sn * rIn), Uv = new Vector2(u, 0f), Col = c32 });
                    _verts.Add(new Vert { Pos = ToLocal(cx + cs * rOut, cy + sn * rOut), Uv = new Vector2(u, 1f), Col = c32 });
                }
            }
            for (int i = 0; i < segs; i++)
            {
                int v0 = baseIdx + i * 2;
                int v1 = v0 + 1;
                int v2 = v0 + 3;
                int v3 = v0 + 2;
                _indices.Add(v0); _indices.Add(v1); _indices.Add(v2);
                _indices.Add(v0); _indices.Add(v2); _indices.Add(v3);
            }
        }

        public void AddOutwardArcBloom(float cx, float cy, float rMid, float halfT, float a0, float a1, Color col, float alpha, float baseBloom = 5.5f, float outExtra = 1.8f, int segs = 12)
        {
            float[] mults = { 0.28f, 0.62f, 1.0f };
            float[] peaks = { 0.56f, 0.28f, 0.12f };
            for (int k = 0; k < mults.Length; k++)
            {
                float padIn = baseBloom * mults[k] * 0.65f;
                float padOut = baseBloom * mults[k] + outExtra * mults[k];
                float rIn = MathF.Max(0.5f, rMid - halfT - padIn);
                float rOut = rMid + halfT + padOut;
                float pA = alpha * peaks[k];
                if (_verts.Count + (segs + 1) * 3 > MaxVerticesPerBatch) return;
                int baseIdx = _verts.Count;
                Color32 cZero = new Color(col.r, col.g, col.b, 0f);
                Color32 cPeak = new Color(col.r, col.g, col.b, pA);
                for (int i = 0; i <= segs; i++)
                {
                    float u = i / (float)segs;
                    float a = Mathf.Lerp(a0, a1, u);
                    float cs = MathF.Cos(a);
                    float sn = MathF.Sin(a);
                    _verts.Add(new Vert { Pos = ToLocal(cx + cs * rIn, cy + sn * rIn), Uv = new Vector2(u, 0f), Col = cZero });
                    _verts.Add(new Vert { Pos = ToLocal(cx + cs * rMid, cy + sn * rMid), Uv = new Vector2(u, 0.5f), Col = cPeak });
                    _verts.Add(new Vert { Pos = ToLocal(cx + cs * rOut, cy + sn * rOut), Uv = new Vector2(u, 1f), Col = cZero });
                }
                for (int i = 0; i < segs; i++)
                {
                    int c0 = baseIdx + i * 3;
                    int c1 = c0 + 3;
                    _indices.Add(c0); _indices.Add(c0 + 1); _indices.Add(c1 + 1);
                    _indices.Add(c0); _indices.Add(c1 + 1); _indices.Add(c1);
                    _indices.Add(c0 + 1); _indices.Add(c0 + 2); _indices.Add(c1 + 2);
                    _indices.Add(c0 + 1); _indices.Add(c1 + 2); _indices.Add(c1 + 1);
                }
            }
        }

        public void AddRadialVignette(float cx, float cy, float radius, int segs, Color rgb, float[] stopFracs, float[] stopAlphas)
        {
            if (stopFracs == null || stopAlphas == null || stopFracs.Length < 2) return;
            int rings = stopFracs.Length;
            if (_verts.Count + rings * segs > MaxVerticesPerBatch) return;
            int baseIdx = _verts.Count;
            for (int r = 0; r < rings; r++)
            {
                float rad = radius * stopFracs[r];
                Color32 c = new Color(rgb.r, rgb.g, rgb.b, stopAlphas[r]);
                for (int i = 0; i < segs; i++)
                {
                    float a = i * (MathF.PI * 2f / segs);
                    _verts.Add(new Vert { Pos = ToLocal(cx + MathF.Cos(a) * rad, cy + MathF.Sin(a) * rad), Uv = Vector2.zero, Col = c });
                }
            }
            for (int r = 0; r < rings - 1; r++)
            {
                int r0 = baseIdx + r * segs;
                int r1 = r0 + segs;
                for (int i = 0; i < segs; i++)
                {
                    int next = (i + 1) % segs;
                    _indices.Add(r0 + i); _indices.Add(r1 + i); _indices.Add(r1 + next);
                    _indices.Add(r0 + i); _indices.Add(r1 + next); _indices.Add(r0 + next);
                }
            }
        }

        protected override void OnPopulateMesh(VertexHelper vh)
        {
            vh.Clear();
            if (_verts.Count == 0 || _indices.Count == 0) return;

            for (int i = 0; i < _verts.Count; i++)
            {
                Vert v = _verts[i];
                vh.AddVert(new Vector3(v.Pos.x, v.Pos.y, 0f), v.Col, new Vector4(v.Uv.x, v.Uv.y, 0f, 0f));
            }
            for (int i = 0; i + 2 < _indices.Count; i += 3)
            {
                vh.AddTriangle(_indices[i], _indices[i + 1], _indices[i + 2]);
            }
        }
    }
}
