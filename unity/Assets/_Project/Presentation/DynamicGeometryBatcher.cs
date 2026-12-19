using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Pre-allocated two-pass dynamic geometry batcher (Alpha + Additive) writing into reusable
    /// Unity Mesh buffers for vector lines, rings, jagged arcs, filled polygons, and glow layers.
    /// Avoids per-frame managed heap allocations once warmed up.
    /// </summary>
    public sealed class DynamicGeometryBatcher : IDisposable
    {
        public sealed class BatchPass : IDisposable
        {
            internal readonly List<Vector3> Vertices;
            internal readonly List<Color32> Colors;
            internal readonly List<int> Indices;
            internal readonly Mesh Mesh;

            public int VertexCount => Vertices.Count;
            public int TriangleCount => Indices.Count / 3;

            public BatchPass(string name, int initialVertexCapacity = 2048)
            {
                Vertices = new List<Vector3>(initialVertexCapacity);
                Colors = new List<Color32>(initialVertexCapacity);
                Indices = new List<int>(initialVertexCapacity * 2);
                Mesh = new Mesh
                {
                    name = name,
                    indexFormat = IndexFormat.UInt32
                };
                Mesh.MarkDynamic();
            }

            public void Clear()
            {
                Vertices.Clear();
                Colors.Clear();
                Indices.Clear();
            }

            public void UploadAndDraw(Material mat, int layer, float zOffset)
            {
                if (UploadToMesh() == null || mat == null) return;
                Graphics.DrawMesh(Mesh, Matrix4x4.Translate(new Vector3(0f, 0f, zOffset)), mat, layer);
            }

            public Mesh UploadToMesh()
            {
                if (Vertices.Count == 0 || Indices.Count == 0)
                {
                    Mesh.Clear(false);
                    return null;
                }
                Mesh.Clear(false);
                Mesh.SetVertices(Vertices);
                Mesh.SetColors(Colors);
                Mesh.SetTriangles(Indices, 0, true);
                Mesh.RecalculateBounds();
                return Mesh;
            }

            public void Dispose()
            {
                if (Mesh != null) UnityEngine.Object.DestroyImmediate(Mesh);
            }
        }

        private readonly BatchPass _additiveBehindPass = new BatchPass("SG_BatchAdditiveBehind", 2048);
        private readonly BatchPass _alphaPass = new BatchPass("SG_BatchAlpha", 4096);
        private readonly BatchPass _additivePass = new BatchPass("SG_BatchAdditive", 2048);
        private readonly List<Vector2> _scratchPoly = new List<Vector2>(64);
        private bool _disposed;

        public BatchPass AdditiveBehindPass => _additiveBehindPass;
        public BatchPass AlphaPass => _alphaPass;
        public BatchPass AdditivePass => _additivePass;

        private BatchPass SelectPass(bool additive, bool behind)
        {
            if (!additive) return _alphaPass;
            return behind ? _additiveBehindPass : _additivePass;
        }

        public void BeginFrame()
        {
            _additiveBehindPass.Clear();
            _alphaPass.Clear();
            _additivePass.Clear();
        }

        public void AddLine(Vector2 a, Vector2 b, float thickness, Color color, bool additive = false, float z = 0f, bool behind = false)
        {
            Vector2 d = b - a;
            float lenSq = d.sqrMagnitude;
            if (lenSq <= 1e-8f || thickness <= 0f) return;

            float invLen = 1f / Mathf.Sqrt(lenSq);
            Vector2 perp = new Vector2(-d.y * invLen, d.x * invLen) * (thickness * 0.5f);

            BatchPass pass = SelectPass(additive, behind);
            Color32 c32 = color;
            int baseIdx = pass.Vertices.Count;

            pass.Vertices.Add(new Vector3(a.x - perp.x, a.y - perp.y, z));
            pass.Vertices.Add(new Vector3(b.x - perp.x, b.y - perp.y, z));
            pass.Vertices.Add(new Vector3(b.x + perp.x, b.y + perp.y, z));
            pass.Vertices.Add(new Vector3(a.x + perp.x, a.y + perp.y, z));

            pass.Colors.Add(c32);
            pass.Colors.Add(c32);
            pass.Colors.Add(c32);
            pass.Colors.Add(c32);

            pass.Indices.Add(baseIdx);
            pass.Indices.Add(baseIdx + 1);
            pass.Indices.Add(baseIdx + 2);
            pass.Indices.Add(baseIdx);
            pass.Indices.Add(baseIdx + 2);
            pass.Indices.Add(baseIdx + 3);
        }

        public void AddPolyline(IReadOnlyList<Vector2> points, float thickness, Color color, bool closed = false, bool additive = false, float z = 0f, bool behind = false)
        {
            if (points == null || points.Count < 2) return;
            for (int i = 0; i < points.Count - 1; i++)
            {
                AddLine(points[i], points[i + 1], thickness, color, additive, z, behind);
            }
            if (closed && points.Count > 2)
            {
                AddLine(points[points.Count - 1], points[0], thickness, color, additive, z, behind);
            }
        }

        public void AddJaggedArc(Vector2 start, Vector2 end, int segments, float jitterAmp, uint seed, float thickness, Color color, bool additive = true, float z = -0.14f)
        {
            Vector2 delta = end - start;
            float len = delta.magnitude;
            if (len <= 1e-4f) return;

            int segs = Mathf.Max(2, segments);
            Vector2 dir = delta / len;
            Vector2 perp = new Vector2(-dir.y, dir.x);
            Vector2 prev = start;
            uint state = seed == 0u ? 1u : seed;

            for (int i = 1; i <= segs; i++)
            {
                float t = i / (float)segs;
                Vector2 pt = Vector2.Lerp(start, end, t);
                if (i < segs)
                {
                    state = state * 1664525u + 1013904223u;
                    float n = ((state >> 16) & 0xFFFF) / 32767.5f - 1f;
                    pt += perp * (n * jitterAmp);
                }
                AddLine(prev, pt, thickness, color, additive, z);
                prev = pt;
            }
        }

        public void AddRing(Vector2 center, float radius, float thickness, int segments, Color color, bool additive = false, float z = -0.08f, bool behind = false)
        {
            if (radius <= 0f || thickness <= 0f) return;
            int segs = Mathf.Max(8, segments);
            float half = thickness * 0.5f;
            float rIn = Mathf.Max(0.01f, radius - half);
            float rOut = radius + half;

            BatchPass pass = SelectPass(additive, behind);
            Color32 c32 = color;
            int baseIdx = pass.Vertices.Count;

            for (int i = 0; i < segs; i++)
            {
                float a = i * (Mathf.PI * 2f / segs);
                float c = Mathf.Cos(a);
                float s = Mathf.Sin(a);
                pass.Vertices.Add(new Vector3(center.x + c * rIn, center.y + s * rIn, z));
                pass.Vertices.Add(new Vector3(center.x + c * rOut, center.y + s * rOut, z));
                pass.Colors.Add(c32);
                pass.Colors.Add(c32);
            }

            for (int i = 0; i < segs; i++)
            {
                int next = (i + 1) % segs;
                int v0 = baseIdx + i * 2;
                int v1 = v0 + 1;
                int v2 = baseIdx + next * 2 + 1;
                int v3 = baseIdx + next * 2;
                pass.Indices.Add(v0);
                pass.Indices.Add(v1);
                pass.Indices.Add(v2);
                pass.Indices.Add(v0);
                pass.Indices.Add(v2);
                pass.Indices.Add(v3);
            }
        }

        public void AddArc(Vector2 center, float radius, float startRad, float endRad, float thickness, int segments, Color color, bool additive = false, float z = -0.10f, bool behind = false)
        {
            if (radius <= 0f || Mathf.Abs(endRad - startRad) <= 1e-4f) return;
            int segs = Mathf.Max(2, segments);
            float half = thickness * 0.5f;
            float rIn = Mathf.Max(0.01f, radius - half);
            float rOut = radius + half;

            BatchPass pass = SelectPass(additive, behind);
            Color32 c32 = color;
            int baseIdx = pass.Vertices.Count;

            for (int i = 0; i <= segs; i++)
            {
                float a = Mathf.Lerp(startRad, endRad, i / (float)segs);
                float c = Mathf.Cos(a);
                float s = Mathf.Sin(a);
                pass.Vertices.Add(new Vector3(center.x + c * rIn, center.y + s * rIn, z));
                pass.Vertices.Add(new Vector3(center.x + c * rOut, center.y + s * rOut, z));
                pass.Colors.Add(c32);
                pass.Colors.Add(c32);
            }

            for (int i = 0; i < segs; i++)
            {
                int v0 = baseIdx + i * 2;
                int v1 = v0 + 1;
                int v2 = v0 + 3;
                int v3 = v0 + 2;
                pass.Indices.Add(v0);
                pass.Indices.Add(v1);
                pass.Indices.Add(v2);
                pass.Indices.Add(v0);
                pass.Indices.Add(v2);
                pass.Indices.Add(v3);
            }
        }

        public void AddFilledCircle(Vector2 center, float radius, int segments, Color color, bool additive = false, float z = -0.05f, bool behind = false)
        {
            if (radius <= 0f) return;
            int segs = Mathf.Max(6, segments);
            _scratchPoly.Clear();
            for (int i = 0; i < segs; i++)
            {
                float a = i * (Mathf.PI * 2f / segs);
                _scratchPoly.Add(new Vector2(center.x + Mathf.Cos(a) * radius, center.y + Mathf.Sin(a) * radius));
            }
            AddFilledConvexPolygon(_scratchPoly, color, additive, z, behind);
        }

        public void AddFilledConvexPolygon(IReadOnlyList<Vector2> pts, Color color, bool additive = false, float z = -0.05f, bool behind = false)
        {
            if (pts == null || pts.Count < 3) return;
            BatchPass pass = SelectPass(additive, behind);
            Color32 c32 = color;
            int baseIdx = pass.Vertices.Count;

            for (int i = 0; i < pts.Count; i++)
            {
                pass.Vertices.Add(new Vector3(pts[i].x, pts[i].y, z));
                pass.Colors.Add(c32);
            }
            for (int i = 1; i < pts.Count - 1; i++)
            {
                pass.Indices.Add(baseIdx);
                pass.Indices.Add(baseIdx + i);
                pass.Indices.Add(baseIdx + i + 1);
            }
        }

        public void AddQuad(Vector2 min, Vector2 max, Color color, bool additive = false, float z = 0f)
        {
            BatchPass pass = additive ? _additivePass : _alphaPass;
            Color32 c32 = color;
            int baseIdx = pass.Vertices.Count;

            pass.Vertices.Add(new Vector3(min.x, min.y, z));
            pass.Vertices.Add(new Vector3(max.x, min.y, z));
            pass.Vertices.Add(new Vector3(max.x, max.y, z));
            pass.Vertices.Add(new Vector3(min.x, max.y, z));
            pass.Colors.Add(c32);
            pass.Colors.Add(c32);
            pass.Colors.Add(c32);
            pass.Colors.Add(c32);

            pass.Indices.Add(baseIdx);
            pass.Indices.Add(baseIdx + 1);
            pass.Indices.Add(baseIdx + 2);
            pass.Indices.Add(baseIdx);
            pass.Indices.Add(baseIdx + 2);
            pass.Indices.Add(baseIdx + 3);
        }

        public void AddTransformedOutline(Vector2 center, float rotRad, float[] localXyPairs, float thickness, Color color, bool additive = false, float z = -0.10f)
        {
            if (localXyPairs == null || localXyPairs.Length < 4) return;
            float c = Mathf.Cos(rotRad);
            float s = Mathf.Sin(rotRad);
            int n = localXyPairs.Length / 2;
            for (int i = 0; i < n; i++)
            {
                int next = (i + 1) % n;
                float lx0 = localXyPairs[i * 2];
                float ly0 = localXyPairs[i * 2 + 1];
                float lx1 = localXyPairs[next * 2];
                float ly1 = localXyPairs[next * 2 + 1];
                Vector2 p0 = new Vector2(center.x + lx0 * c - ly0 * s, center.y + lx0 * s + ly0 * c);
                Vector2 p1 = new Vector2(center.x + lx1 * c - ly1 * s, center.y + lx1 * s + ly1 * c);
                AddLine(p0, p1, thickness, color, additive, z);
            }
        }

        public void AddTransformedFilledPolyLove(Vector2 center, float rotRad, float[] loveXyPairs, Color color, bool additive = false, float z = -0.10f, float scale = 1f, bool behind = false)
        {
            if (loveXyPairs == null || loveXyPairs.Length < 6) return;
            float c = Mathf.Cos(rotRad);
            float s = Mathf.Sin(rotRad);
            int n = loveXyPairs.Length / 2;
            _scratchPoly.Clear();
            for (int i = 0; i < n; i++)
            {
                float lx = loveXyPairs[i * 2] * scale;
                float ly = -loveXyPairs[i * 2 + 1] * scale; // LÖVE2D nose is -Y, Unity local nose is +Y
                _scratchPoly.Add(new Vector2(center.x + lx * c - ly * s, center.y + lx * s + ly * c));
            }
            AddFilledConvexPolygon(_scratchPoly, color, additive, z, behind);
        }

        public void AddTransformedOutlineLove(Vector2 center, float rotRad, float[] loveXyPairs, float thickness, Color color, bool additive = false, float z = -0.10f, float scale = 1f, bool behind = false)
        {
            if (loveXyPairs == null || loveXyPairs.Length < 4) return;
            float c = Mathf.Cos(rotRad);
            float s = Mathf.Sin(rotRad);
            int n = loveXyPairs.Length / 2;
            for (int i = 0; i < n; i++)
            {
                int next = (i + 1) % n;
                float lx0 = loveXyPairs[i * 2] * scale;
                float ly0 = -loveXyPairs[i * 2 + 1] * scale;
                float lx1 = loveXyPairs[next * 2] * scale;
                float ly1 = -loveXyPairs[next * 2 + 1] * scale;
                Vector2 p0 = new Vector2(center.x + lx0 * c - ly0 * s, center.y + lx0 * s + ly0 * c);
                Vector2 p1 = new Vector2(center.x + lx1 * c - ly1 * s, center.y + lx1 * s + ly1 * c);
                AddLine(p0, p1, thickness, color, additive, z, behind);
            }
        }

        public void AddTransformedLocalLineLove(Vector2 center, float rotRad, float lx0, float ly0, float lx1, float ly1, float thickness, Color color, bool additive = false, float z = -0.10f, float scale = 1f, bool behind = false)
        {
            float c = Mathf.Cos(rotRad);
            float s = Mathf.Sin(rotRad);
            float ax = lx0 * scale, ay = -ly0 * scale;
            float bx = lx1 * scale, by = -ly1 * scale;
            AddLine(
                new Vector2(center.x + ax * c - ay * s, center.y + ax * s + ay * c),
                new Vector2(center.x + bx * c - by * s, center.y + bx * s + by * c),
                thickness, color, additive, z, behind);
        }

        public Vector2 TransformLovePoint(Vector2 center, float rotRad, float lx, float ly, float scale = 1f)
        {
            float c = Mathf.Cos(rotRad);
            float s = Mathf.Sin(rotRad);
            float ax = lx * scale, ay = -ly * scale;
            return new Vector2(center.x + ax * c - ay * s, center.y + ax * s + ay * c);
        }

        public void AddSoftRadialHalo(Vector2 center, float radius, Color centerColor, int segments = 24, bool additive = true, float z = -0.06f, bool behind = false)
        {
            if (radius <= 0f || centerColor.a <= 0.002f) return;
            int segs = Mathf.Max(8, segments);
            BatchPass pass = SelectPass(additive, behind);
            // 6-ring smooth exponential Gaussian radial falloff matching LÖVE2D bloom sprites with zero Mach banding.
            float[] radii = { 0.18f, 0.36f, 0.56f, 0.76f, 0.90f, 1.00f };
            float[] alphas = { 0.88f, 0.62f, 0.36f, 0.16f, 0.05f, 0.00f };
            int centerIdx = pass.Vertices.Count;
            pass.Vertices.Add(new Vector3(center.x, center.y, z));
            pass.Colors.Add((Color32)centerColor);

            int[] ringStarts = new int[radii.Length];
            for (int rIdx = 0; rIdx < radii.Length; rIdx++)
            {
                ringStarts[rIdx] = pass.Vertices.Count;
                float rf = radii[rIdx];
                Color32 rc = new Color(centerColor.r, centerColor.g, centerColor.b, centerColor.a * alphas[rIdx]);
                for (int i = 0; i < segs; i++)
                {
                    float a = i * (Mathf.PI * 2f / segs);
                    pass.Vertices.Add(new Vector3(center.x + Mathf.Cos(a) * radius * rf, center.y + Mathf.Sin(a) * radius * rf, z));
                    pass.Colors.Add(rc);
                }
            }

            for (int i = 0; i < segs; i++)
            {
                int next = (i + 1) % segs;
                pass.Indices.Add(centerIdx);
                pass.Indices.Add(ringStarts[0] + i);
                pass.Indices.Add(ringStarts[0] + next);
            }
            for (int rIdx = 0; rIdx < radii.Length - 1; rIdx++)
            {
                int r0 = ringStarts[rIdx];
                int r1 = ringStarts[rIdx + 1];
                for (int i = 0; i < segs; i++)
                {
                    int next = (i + 1) % segs;
                    pass.Indices.Add(r0 + i);
                    pass.Indices.Add(r1 + i);
                    pass.Indices.Add(r1 + next);
                    pass.Indices.Add(r0 + i);
                    pass.Indices.Add(r1 + next);
                    pass.Indices.Add(r0 + next);
                }
            }
        }

        public void AddTransformedTriMesh(Vector3[] localVerts, int[] localTris, Vector2 pos, float rotDeg, float scale, Color color, bool additive = false, float z = -0.10f)
        {
            if (localVerts == null || localTris == null || localVerts.Length == 0 || localTris.Length == 0) return;

            BatchPass pass = additive ? _additivePass : _alphaPass;
            int baseIdx = pass.Vertices.Count;
            float rad = rotDeg * Mathf.Deg2Rad;
            float c = Mathf.Cos(rad);
            float s = Mathf.Sin(rad);
            Color32 c32 = color;

            for (int i = 0; i < localVerts.Length; i++)
            {
                Vector3 v = localVerts[i];
                float wx = (v.x * c - v.y * s) * scale + pos.x;
                float wy = (v.x * s + v.y * c) * scale + pos.y;
                pass.Vertices.Add(new Vector3(wx, wy, z));
                pass.Colors.Add(c32);
            }
            for (int i = 0; i < localTris.Length; i++)
            {
                pass.Indices.Add(baseIdx + localTris[i]);
            }
        }

        public void AddRingGradient(Vector2 center, float rInner, float rOuter, int segments, float[] stopFracs, Color[] stopColors, bool additive = true, float z = -0.06f, bool behind = false)
        {
            if (stopFracs == null || stopColors == null || stopFracs.Length < 2 || stopFracs.Length != stopColors.Length) return;
            int segs = Mathf.Max(8, segments);
            int rings = stopFracs.Length;
            BatchPass pass = SelectPass(additive, behind);
            int baseIdx = pass.Vertices.Count;

            for (int r = 0; r < rings; r++)
            {
                float rad = Mathf.Lerp(rInner, rOuter, stopFracs[r]);
                Color32 c32 = stopColors[r];
                for (int i = 0; i < segs; i++)
                {
                    float a = i * (Mathf.PI * 2f / segs);
                    pass.Vertices.Add(new Vector3(center.x + Mathf.Cos(a) * rad, center.y + Mathf.Sin(a) * rad, z));
                    pass.Colors.Add(c32);
                }
            }
            for (int r = 0; r < rings - 1; r++)
            {
                int r0 = baseIdx + r * segs;
                int r1 = r0 + segs;
                for (int i = 0; i < segs; i++)
                {
                    int next = (i + 1) % segs;
                    pass.Indices.Add(r0 + i);
                    pass.Indices.Add(r1 + i);
                    pass.Indices.Add(r1 + next);
                    pass.Indices.Add(r0 + i);
                    pass.Indices.Add(r1 + next);
                    pass.Indices.Add(r0 + next);
                }
            }
        }

        public void AddArcGradient(Vector2 center, float rInner, float rOuter, float startRad, float endRad, int segments, float[] stopFracs, Color[] stopColors, bool additive = true, float z = -0.06f, bool behind = false)
        {
            if (stopFracs == null || stopColors == null || stopFracs.Length < 2 || stopFracs.Length != stopColors.Length) return;
            int segs = Mathf.Max(4, segments);
            int rings = stopFracs.Length;
            BatchPass pass = SelectPass(additive, behind);
            int baseIdx = pass.Vertices.Count;

            for (int i = 0; i <= segs; i++)
            {
                float u = i / (float)segs;
                float a = Mathf.Lerp(startRad, endRad, u);
                float edge = Mathf.Min(u, 1f - u);
                float tipFade = edge >= 0.14f ? 1f : (edge / 0.14f);
                tipFade = tipFade * tipFade * (3f - 2f * tipFade);
                float ca = Mathf.Cos(a);
                float sa = Mathf.Sin(a);
                for (int r = 0; r < rings; r++)
                {
                    float rad = Mathf.Lerp(rInner, rOuter, stopFracs[r]);
                    Color sc = stopColors[r];
                    sc.a *= tipFade;
                    pass.Vertices.Add(new Vector3(center.x + ca * rad, center.y + sa * rad, z));
                    pass.Colors.Add((Color32)sc);
                }
            }
            for (int i = 0; i < segs; i++)
            {
                int col0 = baseIdx + i * rings;
                int col1 = col0 + rings;
                for (int r = 0; r < rings - 1; r++)
                {
                    pass.Indices.Add(col0 + r);
                    pass.Indices.Add(col1 + r);
                    pass.Indices.Add(col1 + r + 1);
                    pass.Indices.Add(col0 + r);
                    pass.Indices.Add(col1 + r + 1);
                    pass.Indices.Add(col0 + r + 1);
                }
            }
        }

        public void AddFeatheredTaperQuad(Vector2 start, Vector2 end, float halfWidthStart, float halfWidthEnd, Color startColor, Color endColor, bool additive = true, float z = -0.06f, bool behind = false)
        {
            Vector2 delta = end - start;
            float lenSq = delta.sqrMagnitude;
            if (lenSq <= 1e-6f) return;
            float invLen = 1f / Mathf.Sqrt(lenSq);
            Vector2 perp = new Vector2(-delta.y * invLen, delta.x * invLen);
            BatchPass pass = SelectPass(additive, behind);
            int baseIdx = pass.Vertices.Count;

            Color32 sEdge = new Color(startColor.r, startColor.g, startColor.b, 0f);
            Color32 eEdge = new Color(endColor.r, endColor.g, endColor.b, 0f);
            Color32 sMid = startColor;
            Color32 eMid = endColor;

            pass.Vertices.Add(new Vector3(start.x - perp.x * halfWidthStart, start.y - perp.y * halfWidthStart, z));
            pass.Vertices.Add(new Vector3(start.x, start.y, z));
            pass.Vertices.Add(new Vector3(start.x + perp.x * halfWidthStart, start.y + perp.y * halfWidthStart, z));
            pass.Vertices.Add(new Vector3(end.x - perp.x * halfWidthEnd, end.y - perp.y * halfWidthEnd, z));
            pass.Vertices.Add(new Vector3(end.x, end.y, z));
            pass.Vertices.Add(new Vector3(end.x + perp.x * halfWidthEnd, end.y + perp.y * halfWidthEnd, z));

            pass.Colors.Add(sEdge); pass.Colors.Add(sMid); pass.Colors.Add(sEdge);
            pass.Colors.Add(eEdge); pass.Colors.Add(eMid); pass.Colors.Add(eEdge);

            pass.Indices.Add(baseIdx + 0); pass.Indices.Add(baseIdx + 3); pass.Indices.Add(baseIdx + 4);
            pass.Indices.Add(baseIdx + 0); pass.Indices.Add(baseIdx + 4); pass.Indices.Add(baseIdx + 1);
            pass.Indices.Add(baseIdx + 1); pass.Indices.Add(baseIdx + 4); pass.Indices.Add(baseIdx + 5);
            pass.Indices.Add(baseIdx + 1); pass.Indices.Add(baseIdx + 5); pass.Indices.Add(baseIdx + 2);
        }

        public void AddTaperedQuadLove(Vector2 center, float rotRad, float lyStart, float lyEnd, float halfWidthStart, float halfWidthEnd, Color startColor, Color endColor, bool additive = true, float z = -0.08f, float scale = 1f, bool behind = false)
        {
            Vector2 pStart = TransformLovePoint(center, rotRad, 0f, lyStart, scale);
            Vector2 pEnd = TransformLovePoint(center, rotRad, 0f, lyEnd, scale);
            AddFeatheredTaperQuad(pStart, pEnd, halfWidthStart * scale, halfWidthEnd * scale, startColor, endColor, additive, z, behind);
        }

        public void AddFilledGradientPoly(IReadOnlyList<Vector2> pts, IReadOnlyList<Color> colors, bool additive = false, float z = -0.05f, bool behind = false)
        {
            if (pts == null || colors == null || pts.Count < 3 || pts.Count != colors.Count) return;
            BatchPass pass = SelectPass(additive, behind);
            int baseIdx = pass.Vertices.Count;
            for (int i = 0; i < pts.Count; i++)
            {
                pass.Vertices.Add(new Vector3(pts[i].x, pts[i].y, z));
                pass.Colors.Add((Color32)colors[i]);
            }
            for (int i = 1; i < pts.Count - 1; i++)
            {
                pass.Indices.Add(baseIdx);
                pass.Indices.Add(baseIdx + i);
                pass.Indices.Add(baseIdx + i + 1);
            }
        }

        public void Flush(Material alphaMat, Material additiveMat, int layer = 0)
        {
            _additiveBehindPass.UploadAndDraw(additiveMat, layer, 0.02f);
            _alphaPass.UploadAndDraw(alphaMat, layer, 0f);
            _additivePass.UploadAndDraw(additiveMat, layer, -0.02f);
        }

        public void UploadToMeshes(out Mesh alphaMesh, out Mesh additiveMesh)
        {
            alphaMesh = _alphaPass.UploadToMesh();
            additiveMesh = _additivePass.UploadToMesh();
        }

        public void UploadToMeshes(out Mesh additiveBehindMesh, out Mesh alphaMesh, out Mesh additiveMesh)
        {
            additiveBehindMesh = _additiveBehindPass.UploadToMesh();
            alphaMesh = _alphaPass.UploadToMesh();
            additiveMesh = _additivePass.UploadToMesh();
        }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;
            _additiveBehindPass.Dispose();
            _alphaPass.Dispose();
            _additivePass.Dispose();
        }
    }
}
