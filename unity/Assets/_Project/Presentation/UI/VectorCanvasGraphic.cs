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

        private static readonly int SrcBlendProp = Shader.PropertyToID("_SrcBlend");
        private static readonly int DstBlendProp = Shader.PropertyToID("_DstBlend");

        public int VertexCount => _verts.Count;
        public int TriangleCount => _indices.Count / 3;

        public void SetAdditive(bool additive)
        {
            if (_additive == additive && _ownedMat != null) return;
            _additive = additive;
            EnsureMaterial();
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
