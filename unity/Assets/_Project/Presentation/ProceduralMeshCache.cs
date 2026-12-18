using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Cached procedural 2D Mesh builder for player chassis silhouettes, enemy archetypes,
    /// boss hull parts, projectiles, rings, and unit quads.
    /// Oriented with nose pointing along +Y (matching angle - Pi/2 rotation from +X polar).
    /// </summary>
    public sealed class ProceduralMeshCache : IDisposable
    {
        public readonly struct RawMeshData
        {
            public readonly Vector3[] Verts;
            public readonly int[] Tris;
            public RawMeshData(Vector3[] verts, int[] tris) { Verts = verts; Tris = tris; }
        }

        private readonly Dictionary<string, Mesh> _chassisMeshes = new Dictionary<string, Mesh>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<int, Mesh> _enemyMeshes = new Dictionary<int, Mesh>();
        private readonly Dictionary<int, float[]> _enemyRotatedVerts = new Dictionary<int, float[]>();
        private readonly Dictionary<Mesh, RawMeshData> _rawMeshes = new Dictionary<Mesh, RawMeshData>();
        private Mesh _quadMesh;
        private Mesh _shieldRingMesh;
        private Mesh _filledCircleMesh;
        private Mesh _flameMesh;
        private Mesh _projectileMesh;
        private Mesh _rocketMesh;
        private Mesh _droneMesh;
        private Mesh _hexMesh;
        private Mesh _dreadnoughtHullMesh;
        private bool _disposed;

        public Mesh QuadMesh => _quadMesh ??= BuildQuadMesh();
        public Mesh ShieldRingMesh => _shieldRingMesh ??= BuildRingMesh(40, 0.90f, 1.04f, "SG_ShieldRing");
        public Mesh FilledCircleMesh => _filledCircleMesh ??= BuildRegularPolygonMesh(32, 1f, "SG_FilledCircle");
        public Mesh FlameMesh => _flameMesh ??= BuildFlameMesh();
        public Mesh ProjectileMesh => _projectileMesh ??= BuildProjectileMesh();
        public Mesh RocketMesh => _rocketMesh ??= BuildRocketMesh();
        public Mesh DroneMesh => _droneMesh ??= BuildDroneMesh();
        public Mesh HexMesh => _hexMesh ??= BuildRegularPolygonMesh(6, 1f, "SG_Hex");
        public Mesh DreadnoughtHullMesh => _dreadnoughtHullMesh ??= BuildDreadnoughtHullMesh();

        public Mesh GetChassisMesh(string chassisId)
        {
            string key = string.IsNullOrEmpty(chassisId) ? "striker" : chassisId;
            if (_chassisMeshes.TryGetValue(key, out Mesh existing) && existing != null)
            {
                return existing;
            }

            float[] verts = GetChassisVertices(key);
            Mesh mesh = BuildPolygonMesh(verts, $"SG_Chassis_{key}");
            _chassisMeshes[key] = mesh;
            return mesh;
        }

        public RawMeshData GetRawMeshData(Mesh mesh)
        {
            if (mesh == null) return default;
            if (_rawMeshes.TryGetValue(mesh, out RawMeshData cached)) return cached;
            var data = new RawMeshData(mesh.vertices, mesh.triangles);
            _rawMeshes[mesh] = data;
            return data;
        }

        public float[] GetChassisOutlineVertices(string chassisId)
        {
            return GetChassisVertices(string.IsNullOrEmpty(chassisId) ? "striker" : chassisId);
        }

        public float[] GetEnemyOutlineVertices(int kind, EnemySystem enemies = null)
        {
            if (_enemyRotatedVerts.TryGetValue(kind, out var cached)) return cached;
            GetEnemyMesh(kind, enemies);
            return _enemyRotatedVerts.TryGetValue(kind, out cached) ? cached : null;
        }

        public Mesh GetEnemyMesh(int kind, EnemySystem enemies = null)
        {
            if (_enemyMeshes.TryGetValue(kind, out Mesh existing) && existing != null)
            {
                return existing;
            }

            EnemyArchetypeSpec spec = enemies?.GetArchetype(kind);
            Mesh mesh;
            if (spec != null && spec.Vertices != null && spec.Vertices.Length >= 6)
            {
                // Archetype vertices are centered around origin with nose pointing +X; rotate -90 deg to +Y nose.
                float[] rotVerts = new float[spec.Vertices.Length];
                for (int i = 0; i + 1 < spec.Vertices.Length; i += 2)
                {
                    float x = spec.Vertices[i];
                    float y = spec.Vertices[i + 1];
                    rotVerts[i] = -y;
                    rotVerts[i + 1] = x;
                }
                _enemyRotatedVerts[kind] = rotVerts;
                mesh = BuildPolygonMesh(rotVerts, $"SG_Enemy_{kind}");
            }
            else
            {
                int sides = kind switch { 1 => 3, 2 => 3, 3 => 4, 4 => 5, _ => 3 };
                float[] fallback = new float[sides * 2];
                for (int i = 0; i < sides; i++)
                {
                    float a = MathUtil.Pi * 0.5f + i * (MathUtil.Pi * 2f / sides);
                    fallback[i * 2] = MathF.Cos(a) * 16f;
                    fallback[i * 2 + 1] = MathF.Sin(a) * 16f;
                }
                _enemyRotatedVerts[kind] = fallback;
                mesh = BuildPolygonMesh(fallback, $"SG_EnemyFallback_{kind}");
            }

            _enemyMeshes[kind] = mesh;
            return mesh;
        }

        private static float[] GetChassisVertices(string chassisId)
        {
            float r = ShipConstants.Radius;
            switch (chassisId.ToLowerInvariant())
            {
                case "vanguard":
                    return new[]
                    {
                        0f, r * 1.15f,
                        -r * 0.90f, r * 0.10f,
                        -r * 0.72f, -r * 0.85f,
                        0f, -r * 0.55f,
                        r * 0.72f, -r * 0.85f,
                        r * 0.90f, r * 0.10f
                    };
                case "interceptor":
                    return new[]
                    {
                        0f, r * 1.32f,
                        -r * 0.65f, -r * 0.95f,
                        -r * 0.18f, -r * 0.48f,
                        0f, -r * 0.65f,
                        r * 0.18f, -r * 0.48f,
                        r * 0.65f, -r * 0.95f
                    };
                case "bastion":
                    return new[]
                    {
                        0f, r * 1.05f,
                        -r * 0.95f, r * 0.35f,
                        -r * 0.85f, -r * 0.85f,
                        r * 0.85f, -r * 0.85f,
                        r * 0.95f, r * 0.35f
                    };
                default: // striker
                    return new[]
                    {
                        0f, r * 1.22f,
                        -r * 0.78f, -r * 0.84f,
                        0f, -r * 0.36f,
                        r * 0.78f, -r * 0.84f
                    };
            }
        }

        private static Mesh BuildQuadMesh()
        {
            Mesh m = new Mesh { name = "SG_Quad" };
            m.SetVertices(new[]
            {
                new Vector3(-0.5f, -0.5f, 0f),
                new Vector3(0.5f, -0.5f, 0f),
                new Vector3(0.5f, 0.5f, 0f),
                new Vector3(-0.5f, 0.5f, 0f),
            });
            m.SetUVs(0, new[]
            {
                new Vector2(0f, 0f),
                new Vector2(1f, 0f),
                new Vector2(1f, 1f),
                new Vector2(0f, 1f),
            });
            m.SetTriangles(new[] { 0, 1, 2, 0, 2, 3 }, 0);
            m.RecalculateBounds();
            return m;
        }

        private static Mesh BuildFlameMesh()
        {
            float r = ShipConstants.Radius;
            return BuildPolygonMesh(new[]
            {
                -r * 0.28f, -r * 0.42f,
                0f, -r * 1.38f,
                r * 0.28f, -r * 0.42f
            }, "SG_Flame");
        }

        private static Mesh BuildProjectileMesh()
        {
            return BuildPolygonMesh(new[]
            {
                0f, 7.2f,
                -2.6f, -4.4f,
                0f, -2.5f,
                2.6f, -4.4f
            }, "SG_Projectile");
        }

        private static Mesh BuildRocketMesh()
        {
            return BuildPolygonMesh(new[]
            {
                0f, 10.5f,
                -4.0f, 1.5f,
                -4.5f, -7.2f,
                0f, -4.8f,
                4.5f, -7.2f,
                4.0f, 1.5f
            }, "SG_Rocket");
        }

        private static Mesh BuildDroneMesh()
        {
            return BuildPolygonMesh(new[]
            {
                0f, 10f,
                -7.5f, -4.5f,
                0f, -1.8f,
                7.5f, -4.5f
            }, "SG_Drone");
        }

        private static Mesh BuildDreadnoughtHullMesh()
        {
            return BuildPolygonMesh(new[]
            {
                0f, 64f,
                -48f, 20f,
                -56f, -40f,
                -24f, -64f,
                24f, -64f,
                56f, -40f,
                48f, 20f
            }, "SG_DreadnoughtHull");
        }

        public static Mesh BuildRegularPolygonMesh(int sides, float radius, string meshName)
        {
            int count = Math.Max(3, sides);
            float[] coords = new float[count * 2];
            for (int i = 0; i < count; i++)
            {
                float a = MathUtil.Pi * 0.5f + i * (MathUtil.Pi * 2f / count);
                coords[i * 2] = MathF.Cos(a) * radius;
                coords[i * 2 + 1] = MathF.Sin(a) * radius;
            }
            return BuildPolygonMesh(coords, meshName);
        }

        public static Mesh BuildRingMesh(int segments, float innerRatio, float outerRatio, string meshName)
        {
            int segs = Math.Max(8, segments);
            Vector3[] verts = new Vector3[segs * 2];
            int[] tris = new int[segs * 6];
            for (int i = 0; i < segs; i++)
            {
                float a = i * (MathUtil.Pi * 2f / segs);
                float c = MathF.Cos(a);
                float s = MathF.Sin(a);
                verts[i * 2] = new Vector3(c * innerRatio, s * innerRatio, 0f);
                verts[i * 2 + 1] = new Vector3(c * outerRatio, s * outerRatio, 0f);

                int next = (i + 1) % segs;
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

            Mesh m = new Mesh { name = meshName };
            m.SetVertices(verts);
            m.SetTriangles(tris, 0);
            m.RecalculateBounds();
            return m;
        }

        /// <summary>
        /// Ear-clipping triangulation of a simple 2D polygon defined by flat [x0, y0, x1, y1, ...] pairs.
        /// Falls back to a centroid fan if ear clipping encounters degenerate vertices.
        /// </summary>
        public static Mesh BuildPolygonMesh(float[] xyPairs, string meshName)
        {
            int n = xyPairs != null ? xyPairs.Length / 2 : 0;
            Mesh m = new Mesh { name = meshName };
            if (n < 3)
            {
                m.SetVertices(new[] { Vector3.zero, Vector3.up, Vector3.right });
                m.SetTriangles(new[] { 0, 1, 2 }, 0);
                m.RecalculateBounds();
                return m;
            }

            List<Vector2> pts = new List<Vector2>(n);
            for (int i = 0; i < n; i++)
            {
                pts.Add(new Vector2(xyPairs[i * 2], xyPairs[i * 2 + 1]));
            }

            // Ensure counter-clockwise winding
            float signedArea2 = 0f;
            for (int i = 0; i < n; i++)
            {
                Vector2 a = pts[i];
                Vector2 b = pts[(i + 1) % n];
                signedArea2 += a.x * b.y - b.x * a.y;
            }
            if (signedArea2 < 0f)
            {
                pts.Reverse();
            }

            List<int> indices = new List<int>(n);
            for (int i = 0; i < n; i++) indices.Add(i);

            List<int> tris = new List<int>((n - 2) * 3);
            int guard = 0;
            while (indices.Count > 3 && guard < n * n * 2)
            {
                guard++;
                bool clipped = false;
                for (int i = 0; i < indices.Count; i++)
                {
                    int prevIdx = indices[(i + indices.Count - 1) % indices.Count];
                    int curIdx = indices[i];
                    int nextIdx = indices[(i + 1) % indices.Count];

                    Vector2 a = pts[prevIdx];
                    Vector2 b = pts[curIdx];
                    Vector2 c = pts[nextIdx];
                    if (Cross(b - a, c - b) <= 1e-6f) continue;

                    bool containsAny = false;
                    for (int k = 0; k < indices.Count; k++)
                    {
                        int pIdx = indices[k];
                        if (pIdx == prevIdx || pIdx == curIdx || pIdx == nextIdx) continue;
                        if (PointInTriangle(pts[pIdx], a, b, c))
                        {
                            containsAny = true;
                            break;
                        }
                    }
                    if (containsAny) continue;

                    tris.Add(prevIdx);
                    tris.Add(curIdx);
                    tris.Add(nextIdx);
                    indices.RemoveAt(i);
                    clipped = true;
                    break;
                }

                if (!clipped)
                {
                    break;
                }
            }

            if (indices.Count == 3)
            {
                tris.Add(indices[0]);
                tris.Add(indices[1]);
                tris.Add(indices[2]);
            }
            else if (tris.Count == 0)
            {
                for (int i = 1; i + 1 < n; i++)
                {
                    tris.Add(0);
                    tris.Add(i);
                    tris.Add(i + 1);
                }
            }

            Vector3[] verts3 = new Vector3[n];
            for (int i = 0; i < n; i++)
            {
                verts3[i] = new Vector3(pts[i].x, pts[i].y, 0f);
            }

            m.SetVertices(verts3);
            m.SetTriangles(tris, 0);
            m.RecalculateBounds();
            return m;
        }

        private static float Cross(Vector2 a, Vector2 b) => a.x * b.y - a.y * b.x;

        private static bool PointInTriangle(Vector2 p, Vector2 a, Vector2 b, Vector2 c)
        {
            float c1 = Cross(b - a, p - a);
            float c2 = Cross(c - b, p - b);
            float c3 = Cross(a - c, p - c);
            return c1 >= -1e-5f && c2 >= -1e-5f && c3 >= -1e-5f;
        }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;

            _rawMeshes.Clear();
            foreach (Mesh m in _chassisMeshes.Values) DestroySafe(m);
            _chassisMeshes.Clear();
            foreach (Mesh m in _enemyMeshes.Values) DestroySafe(m);
            _enemyMeshes.Clear();

            DestroySafe(ref _quadMesh);
            DestroySafe(ref _shieldRingMesh);
            DestroySafe(ref _filledCircleMesh);
            DestroySafe(ref _flameMesh);
            DestroySafe(ref _projectileMesh);
            DestroySafe(ref _rocketMesh);
            DestroySafe(ref _droneMesh);
            DestroySafe(ref _hexMesh);
            DestroySafe(ref _dreadnoughtHullMesh);
        }

        private static void DestroySafe(Mesh mesh)
        {
            if (mesh != null) UnityEngine.Object.DestroyImmediate(mesh);
        }

        private static void DestroySafe(ref Mesh mesh)
        {
            if (mesh != null)
            {
                UnityEngine.Object.DestroyImmediate(mesh);
                mesh = null;
            }
        }
    }
}
