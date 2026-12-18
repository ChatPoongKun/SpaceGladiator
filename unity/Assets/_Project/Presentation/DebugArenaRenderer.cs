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

        private void DrawProjectiles(IRenderStateProvider state)
        {
            var projectiles = state.ActiveProjectiles;
            Span<Vec2> offsets = stackalloc Vec2[4];
            Color projColor = new Color(0.35f, 0.92f, 1.0f, 0.95f);

            for (int i = 0; i < projectiles.Length; i++)
            {
                ref readonly ProjectileState pr = ref projectiles[i];
                float rotDeg = (pr.Angle - MathUtil.Pi * 0.5f) * Mathf.Rad2Deg;
                int count = state.Arena.GetBoundaryOffsets(pr.Position, pr.Radius + 6f, offsets);
                for (int k = 0; k < count; k++)
                {
                    Vec2 p = pr.Position + offsets[k];
                    DrawMeshAt(_projectileMesh, new Vector3(p.X, p.Y, -0.12f), rotDeg, 1f, projColor);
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
            string text =
                $"SPACE GLADIATOR [Phase 1 Debug Arena]  |  Tick: {_state.TickCount}  |  Arena: {_state.ArenaWidth:0}x{_state.ArenaHeight:0} ({_state.ArenaScale:0.0}x)\n" +
                $"Status: {status}   Speed: {Units.FormatKmPerSec(s.Speed)}   Wraps: {s.WrapEvents}\n" +
                $"Shield: {s.Shield:0}/{s.MaxShield:0}   Armor: {s.Armor:0}/{s.MaxArmor:0}   Hull: {s.Hull}/{s.MaxHull}   Battery: {Units.FormatEnergy(s.Battery)} / {Units.FormatEnergy(s.MaxBattery)}\n" +
                $"Turret Shots: {_state.Turret?.ShotsFired ?? 0}   Active Projectiles: {_state.ActiveProjectiles.Length}\n" +
                $"Controls: WASD Move | Space Boost | Mouse Aim + LMB Fire | T Test Hit (150 dmg) | B Boss Scale | R Reset";

            GUI.Box(new Rect(14f, 14f, 650f, 102f), text);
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
