using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    public enum ParticleKind : byte
    {
        SoftGlow = 0,
        SparkStreak = 1,
        ShockRing = 2,
        SmokePuff = 3,
        DebrisPoly = 4
    }

    /// <summary>
    /// High-density zero-GC combat & ambient particle engine (2048 pooled particles).
    /// Produces continuous thruster embers, boost shock cones, muzzle flashes, directional spark showers,
    /// shield plasma ripples, multi-stage explosions with tumbling debris, graze sparks, fever embers,
    /// warp streaks, and ambient hangar cosmic dust motes.
    /// </summary>
    public sealed class CombatParticleSystem : IDisposable
    {
        public const int MaxParticles = 2048;

        private struct Particle
        {
            public bool Active;
            public ParticleKind Kind;
            public bool Additive;
            public Vector2 Pos;
            public Vector2 Vel;
            public float Drag;
            public float Angle;
            public float Spin;
            public float Age;
            public float Life;
            public float SizeStart;
            public float SizeEnd;
            public float LengthScale;
            public Color ColorStart;
            public Color ColorEnd;
            public float Z;
        }

        private readonly Particle[] _pool = new Particle[MaxParticles];
        private readonly List<Vector3> _addVerts = new List<Vector3>(MaxParticles * 4);
        private readonly List<Vector2> _addUvs = new List<Vector2>(MaxParticles * 4);
        private readonly List<Color32> _addCols = new List<Color32>(MaxParticles * 4);
        private readonly List<int> _addTris = new List<int>(MaxParticles * 6);
        private readonly List<Vector3> _alphaVerts = new List<Vector3>(512 * 4);
        private readonly List<Vector2> _alphaUvs = new List<Vector2>(512 * 4);
        private readonly List<Color32> _alphaCols = new List<Color32>(512 * 4);
        private readonly List<int> _alphaTris = new List<int>(512 * 6);

        private Mesh _addMesh;
        private Mesh _alphaMesh;
        private Material _addMat;
        private Material _alphaMat;
        private int _cursor;
        private int _activeCount;
        private uint _rng = 0x9E3779B9u;
        private float _thrusterEmitAccum;
        private float _ambientEmitAccum;
        private float _feverEmitAccum;

        public int ActiveCount => _activeCount;

        public void EnsureResources()
        {
            if (_addMesh != null) return;
            _addMesh = new Mesh { name = "SG_ParticlesAdd", indexFormat = UnityEngine.Rendering.IndexFormat.UInt32 };
            _addMesh.MarkDynamic();
            _alphaMesh = new Mesh { name = "SG_ParticlesAlpha", indexFormat = UnityEngine.Rendering.IndexFormat.UInt32 };
            _alphaMesh.MarkDynamic();

            Shader s = Shader.Find("SpaceGladiator/ParticleGlow") ?? Shader.Find("SpaceGladiator/VectorUnlit");
            if (s != null)
            {
                _addMat = new Material(s);
                _addMat.SetFloat("_SrcBlend", (float)UnityEngine.Rendering.BlendMode.SrcAlpha);
                _addMat.SetFloat("_DstBlend", (float)UnityEngine.Rendering.BlendMode.One);

                _alphaMat = new Material(s);
                _alphaMat.SetFloat("_SrcBlend", (float)UnityEngine.Rendering.BlendMode.SrcAlpha);
                _alphaMat.SetFloat("_DstBlend", (float)UnityEngine.Rendering.BlendMode.OneMinusSrcAlpha);
            }
        }

        public void Clear()
        {
            Array.Clear(_pool, 0, _pool.Length);
            _activeCount = 0;
            _cursor = 0;
        }

        private float Rand01()
        {
            uint x = _rng;
            x ^= x << 13;
            x ^= x >> 17;
            x ^= x << 5;
            _rng = x;
            return (x & 0x00FFFFFFu) / 16777216f;
        }

        private float RandRange(float min, float max) => min + (max - min) * Rand01();

        public void Emit(
            ParticleKind kind,
            Vector2 pos,
            Vector2 vel,
            float life,
            float sizeStart,
            float sizeEnd,
            Color colorStart,
            Color colorEnd,
            bool additive = true,
            float drag = 1.6f,
            float angle = 0f,
            float spin = 0f,
            float lengthScale = 3.2f,
            float z = -0.14f)
        {
            int idx = _cursor;
            for (int step = 0; step < MaxParticles; step++)
            {
                if (!_pool[idx].Active) break;
                idx = (idx + 1) % MaxParticles;
            }
            _cursor = (idx + 1) % MaxParticles;

            if (!_pool[idx].Active) _activeCount++;
            _pool[idx] = new Particle
            {
                Active = true,
                Kind = kind,
                Additive = additive,
                Pos = pos,
                Vel = vel,
                Drag = drag,
                Angle = angle,
                Spin = spin,
                Age = 0f,
                Life = MathF.Max(0.02f, life),
                SizeStart = sizeStart,
                SizeEnd = sizeEnd,
                LengthScale = lengthScale,
                ColorStart = colorStart,
                ColorEnd = colorEnd,
                Z = z
            };
        }

        public void Update(float dt)
        {
            if (dt <= 0f) return;
            int alive = 0;
            for (int i = 0; i < MaxParticles; i++)
            {
                ref Particle p = ref _pool[i];
                if (!p.Active) continue;
                p.Age += dt;
                if (p.Age >= p.Life)
                {
                    p.Active = false;
                    continue;
                }
                alive++;
                float damping = MathF.Exp(-p.Drag * dt);
                p.Vel *= damping;
                p.Pos += p.Vel * dt;
                p.Angle += p.Spin * dt;
            }
            _activeCount = alive;
        }

        public void EmitShipThrusters(ShipState ship, float dt)
        {
            if (ship == null || ship.IsDestroyed) return;
            bool active = ship.Accelerating || ship.Boosting || ship.Speed > 45f;
            float rate = ship.Boosting ? 120f : (ship.Accelerating ? 58f : 18f);
            if (!active) return;

            _thrusterEmitAccum += dt * rate;
            float backAngle = ship.Angle + MathUtil.Pi;
            Vector2 fwd = new Vector2(MathF.Cos(ship.Angle), MathF.Sin(ship.Angle));
            Vector2 right = new Vector2(-fwd.y, fwd.x);
            Vector2 tailBase = new Vector2(ship.Position.X, ship.Position.Y) - fwd * (ShipConstants.Radius * 0.92f);

            while (_thrusterEmitAccum >= 1f)
            {
                _thrusterEmitAccum -= 1f;
                float side = (Rand01() - 0.5f) * (ship.Boosting ? 14f : 8f);
                float spread = RandRange(-0.28f, 0.28f);
                float speed = ship.Boosting ? RandRange(190f, 390f) : RandRange(75f, 195f);
                Vector2 dir = new Vector2(MathF.Cos(backAngle + spread), MathF.Sin(backAngle + spread));
                Vector2 pos = tailBase + right * side;

                if (ship.Boosting)
                {
                    Emit(ParticleKind.SparkStreak, pos, dir * speed, RandRange(0.18f, 0.36f),
                        RandRange(3.2f, 5.5f), 0.4f,
                        new Color(0.95f, 1.00f, 1.00f, 0.95f),
                        new Color(0.24f, 0.72f, 1.00f, 0.0f),
                        additive: true, drag: 2.2f, angle: backAngle + spread, lengthScale: 4.8f, z: -0.07f);
                    if (Rand01() < 0.35f)
                    {
                        Emit(ParticleKind.SoftGlow, pos, dir * (speed * 0.45f), RandRange(0.20f, 0.38f),
                            RandRange(12f, 20f), 28f,
                            new Color(0.32f, 0.84f, 1.00f, 0.42f),
                            new Color(0.08f, 0.34f, 0.80f, 0.0f),
                            additive: true, drag: 2.6f, z: -0.06f);
                    }
                }
                else
                {
                    Emit(ParticleKind.SoftGlow, pos, dir * speed, RandRange(0.14f, 0.30f),
                        RandRange(5.5f, 9.5f), 1.5f,
                        new Color(0.82f, 0.96f, 1.00f, 0.72f),
                        new Color(0.22f, 0.62f, 1.00f, 0.0f),
                        additive: true, drag: 3.1f, z: -0.06f);
                }
            }
        }

        public void EmitAmbientDust(Vector2 camCenter, float viewW, float viewH, float dt, bool feverActive = false)
        {
            _ambientEmitAccum += dt * 14f;
            while (_ambientEmitAccum >= 1f)
            {
                _ambientEmitAccum -= 1f;
                Vector2 p = camCenter + new Vector2(RandRange(-viewW * 0.52f, viewW * 0.52f), RandRange(-viewH * 0.52f, viewH * 0.52f));
                Vector2 v = new Vector2(RandRange(-16f, 16f), RandRange(-10f, 14f));
                Color c = feverActive
                    ? new Color(1.00f, 0.82f, 0.40f, 0.36f)
                    : new Color(0.58f, 0.84f, 1.00f, 0.28f);
                Emit(ParticleKind.SoftGlow, p, v, RandRange(2.8f, 5.2f),
                    RandRange(2.8f, 6.2f), RandRange(1.2f, 3.0f),
                    c, new Color(c.r, c.g, c.b, 0f), additive: true, drag: 0.05f, z: 1.5f);
            }
        }

        public void EmitFeverAura(ShipState ship, float dt)
        {
            if (ship == null || ship.IsDestroyed) return;
            _feverEmitAccum += dt * 42f;
            while (_feverEmitAccum >= 1f)
            {
                _feverEmitAccum -= 1f;
                float a = RandRange(0f, MathUtil.Pi * 2f);
                float r = RandRange(18f, 36f);
                Vector2 p = new Vector2(ship.Position.X + MathF.Cos(a) * r, ship.Position.Y + MathF.Sin(a) * r);
                Vector2 tang = new Vector2(-MathF.Sin(a), MathF.Cos(a)) * RandRange(35f, 80f);
                Emit(ParticleKind.SoftGlow, p, tang, RandRange(0.28f, 0.52f),
                    RandRange(4f, 7f), 1.0f,
                    new Color(1.00f, 0.86f, 0.44f, 0.78f),
                    new Color(1.00f, 0.42f, 0.14f, 0f), additive: true, drag: 1.2f, z: -0.05f);
            }
        }

        public void ProcessEvents(ReadOnlySpan<SimEvent> events, ShipState ship)
        {
            for (int i = 0; i < events.Length; i++)
            {
                SimEvent ev = events[i];
                Vector2 pos = new Vector2(ev.Position.X, ev.Position.Y);
                switch (ev.Type)
                {
                    case SimEventType.ProjectileFired:
                        EmitMuzzleBurst(pos, new Color(0.55f, 0.92f, 1.00f, 0.92f));
                        break;
                    case SimEventType.EnemyKilled:
                        EmitExplosion(pos, 1.0f, new Color(1.00f, 0.42f, 0.72f, 1f), new Color(1.00f, 0.72f, 0.28f, 1f));
                        break;
                    case SimEventType.BossPartDestroyed:
                        EmitExplosion(pos, 2.2f, new Color(1.00f, 0.78f, 0.34f, 1f), new Color(1.00f, 0.34f, 0.18f, 1f));
                        break;
                    case SimEventType.BossDefeated:
                        EmitExplosion(pos, 3.6f, new Color(1.00f, 0.92f, 0.65f, 1f), new Color(1.00f, 0.32f, 0.16f, 1f));
                        break;
                    case SimEventType.GrazeEvasion:
                    case SimEventType.Evasion:
                        EmitSparks(pos, 6, 120f, 240f, new Color(0.56f, 0.98f, 1.00f, 0.95f), 0.22f);
                        break;
                    case SimEventType.HitShield:
                        EmitShieldImpact(pos);
                        break;
                    case SimEventType.HitArmor:
                        EmitSparks(pos, 12, 95f, 260f, new Color(1.00f, 0.80f, 0.34f, 0.95f), 0.32f);
                        break;
                    case SimEventType.HitHull:
                        EmitExplosion(pos, 1.45f, new Color(1.00f, 0.32f, 0.28f, 1f), new Color(1.00f, 0.70f, 0.22f, 1f));
                        break;
                    case SimEventType.ShipDestroyed:
                        EmitExplosion(pos, 3.2f, new Color(1.00f, 0.56f, 0.24f, 1f), new Color(0.46f, 0.86f, 1.00f, 1f));
                        break;
                    case SimEventType.BoostStart:
                        if (ship != null)
                        {
                            EmitSparks(new Vector2(ship.Position.X, ship.Position.Y), 14, 140f, 340f, new Color(0.48f, 0.92f, 1.00f, 0.95f), 0.28f);
                        }
                        break;
                    case SimEventType.BoostFail:
                        EmitSmoke(pos, 8);
                        break;
                }
            }
        }

        public void EmitMuzzleBurst(Vector2 pos, Color col)
        {
            Emit(ParticleKind.SoftGlow, pos, Vector2.zero, 0.11f, 16f, 3f,
                new Color(1f, 1f, 1f, 0.95f), new Color(col.r, col.g, col.b, 0f), additive: true, drag: 0f, z: -0.15f);
            EmitSparks(pos, 4, 90f, 210f, col, 0.14f);
        }

        public void EmitShieldImpact(Vector2 pos)
        {
            Emit(ParticleKind.ShockRing, pos, Vector2.zero, 0.28f, 10f, 44f,
                new Color(0.55f, 0.96f, 1.00f, 0.90f), new Color(0.24f, 0.68f, 1.00f, 0f), additive: true, drag: 0f, z: -0.16f);
            EmitSparks(pos, 8, 80f, 195f, new Color(0.62f, 0.96f, 1.00f, 0.95f), 0.24f);
        }

        public void EmitSparks(Vector2 pos, int count, float minSpd, float maxSpd, Color col, float life)
        {
            for (int i = 0; i < count; i++)
            {
                float a = RandRange(0f, MathUtil.Pi * 2f);
                float spd = RandRange(minSpd, maxSpd);
                Vector2 v = new Vector2(MathF.Cos(a) * spd, MathF.Sin(a) * spd);
                Emit(ParticleKind.SparkStreak, pos, v, life * RandRange(0.75f, 1.3f),
                    RandRange(2.4f, 4.2f), 0.4f,
                    new Color(1f, 1f, 1f, 1f), new Color(col.r, col.g, col.b, 0f),
                    additive: true, drag: 3.2f, angle: a, lengthScale: 4.5f, z: -0.15f);
            }
        }

        public void EmitSmoke(Vector2 pos, int count)
        {
            for (int i = 0; i < count; i++)
            {
                float a = RandRange(0f, MathUtil.Pi * 2f);
                float spd = RandRange(18f, 65f);
                Emit(ParticleKind.SmokePuff, pos, new Vector2(MathF.Cos(a) * spd, MathF.Sin(a) * spd),
                    RandRange(0.45f, 0.90f), RandRange(10f, 18f), RandRange(28f, 44f),
                    new Color(0.55f, 0.62f, 0.72f, 0.36f), new Color(0.20f, 0.24f, 0.30f, 0f),
                    additive: false, drag: 1.8f, z: -0.11f);
            }
        }

        public void EmitExplosion(Vector2 pos, float scale, Color primary, Color secondary)
        {
            // Core flash
            Emit(ParticleKind.SoftGlow, pos, Vector2.zero, 0.22f * MathF.Sqrt(scale),
                32f * scale, 6f * scale,
                new Color(1f, 1f, 1f, 1f), new Color(primary.r, primary.g, primary.b, 0f),
                additive: true, drag: 0f, z: -0.18f);

            // Inner + outer expanding shockwave rings
            Emit(ParticleKind.ShockRing, pos, Vector2.zero, 0.36f * MathF.Sqrt(scale),
                12f * scale, 68f * scale,
                new Color(1f, 0.96f, 0.88f, 0.92f), new Color(primary.r, primary.g, primary.b, 0f),
                additive: true, drag: 0f, z: -0.17f);
            Emit(ParticleKind.ShockRing, pos, Vector2.zero, 0.52f * MathF.Sqrt(scale),
                18f * scale, 96f * scale,
                new Color(secondary.r, secondary.g, secondary.b, 0.75f), new Color(secondary.r, secondary.g, secondary.b, 0f),
                additive: true, drag: 0f, z: -0.16f);

            // Directional spark shower
            int sparks = Math.Clamp((int)(18 * scale), 12, 64);
            EmitSparks(pos, sparks, 90f * MathF.Sqrt(scale), 340f * MathF.Sqrt(scale), secondary, 0.42f * MathF.Sqrt(scale));

            // Tumbling armor debris polygons
            int debris = Math.Clamp((int)(6 * scale), 4, 18);
            for (int i = 0; i < debris; i++)
            {
                float a = RandRange(0f, MathUtil.Pi * 2f);
                float spd = RandRange(55f, 190f) * MathF.Sqrt(scale);
                Emit(ParticleKind.DebrisPoly, pos, new Vector2(MathF.Cos(a) * spd, MathF.Sin(a) * spd),
                    RandRange(0.45f, 0.95f) * MathF.Sqrt(scale),
                    RandRange(4.5f, 8.5f) * MathF.Sqrt(scale), 1.5f,
                    new Color(primary.r, primary.g, primary.b, 0.95f),
                    new Color(0.25f, 0.14f, 0.18f, 0f),
                    additive: false, drag: 1.5f, angle: a, spin: RandRange(-10f, 10f), z: -0.13f);
            }

            // Lingering glowing dust clouds
            int puffs = Math.Clamp((int)(5 * scale), 3, 14);
            for (int i = 0; i < puffs; i++)
            {
                float a = RandRange(0f, MathUtil.Pi * 2f);
                float spd = RandRange(20f, 85f) * MathF.Sqrt(scale);
                Emit(ParticleKind.SmokePuff, pos, new Vector2(MathF.Cos(a) * spd, MathF.Sin(a) * spd),
                    RandRange(0.45f, 0.85f) * MathF.Sqrt(scale),
                    16f * scale, 42f * scale,
                    new Color(primary.r * 0.65f, primary.g * 0.55f, primary.b * 0.55f, 0.34f),
                    new Color(0.12f, 0.08f, 0.12f, 0f),
                    additive: false, drag: 2.0f, z: -0.12f);
            }
        }

        public void BuildAndAssign(
            MeshFilter addFilter, MeshRenderer addRenderer,
            MeshFilter alphaFilter, MeshRenderer alphaRenderer,
            DynamicGeometryBatcher ringBatcher)
        {
            EnsureResources();
            _addVerts.Clear(); _addUvs.Clear(); _addCols.Clear(); _addTris.Clear();
            _alphaVerts.Clear(); _alphaUvs.Clear(); _alphaCols.Clear(); _alphaTris.Clear();

            for (int i = 0; i < MaxParticles; i++)
            {
                ref readonly Particle p = ref _pool[i];
                if (!p.Active) continue;

                float u = MathUtil.Clamp(p.Age / p.Life, 0f, 1f);
                float size = Mathf.Lerp(p.SizeStart, p.SizeEnd, 1f - (1f - u) * (1f - u));
                Color c = Color.Lerp(p.ColorStart, p.ColorEnd, u);
                if (c.a <= 0.005f || size <= 0.1f) continue;

                if (p.Kind == ParticleKind.ShockRing)
                {
                    if (ringBatcher != null)
                    {
                        ringBatcher.AddRing(p.Pos, size, Mathf.Max(0.8f, 2.2f * (1f - u)), 28, new Color(c.r, c.g, c.b, c.a * 0.48f), additive: true, z: p.Z);
                    }
                    continue;
                }

                if (p.Kind == ParticleKind.DebrisPoly)
                {
                    if (ringBatcher != null)
                    {
                        float cs = MathF.Cos(p.Angle);
                        float sn = MathF.Sin(p.Angle);
                        Vector2 d0 = new Vector2(cs * size, sn * size);
                        Vector2 d1 = new Vector2(-sn * size * 0.55f, cs * size * 0.55f);
                        ringBatcher.AddLine(p.Pos - d0, p.Pos + d0, size * 0.7f, c, additive: false, z: p.Z);
                        ringBatcher.AddLine(p.Pos - d1, p.Pos + d1, size * 0.5f, new Color(1f, 1f, 1f, c.a * 0.55f), additive: true, z: p.Z - 0.005f);
                    }
                    continue;
                }

                var verts = p.Additive ? _addVerts : _alphaVerts;
                var uvs = p.Additive ? _addUvs : _alphaUvs;
                var cols = p.Additive ? _addCols : _alphaCols;
                var tris = p.Additive ? _addTris : _alphaTris;

                int baseIdx = verts.Count;
                Color32 c32 = c;

                if (p.Kind == ParticleKind.SparkStreak)
                {
                    float speed = p.Vel.magnitude;
                    float ang = speed > 10f ? MathF.Atan2(p.Vel.y, p.Vel.x) : p.Angle;
                    float halfLen = Mathf.Max(size * 1.4f, size * p.LengthScale + speed * 0.022f);
                    float halfW = size * 0.85f;
                    Vector2 fwd = new Vector2(MathF.Cos(ang), MathF.Sin(ang));
                    Vector2 right = new Vector2(-fwd.y, fwd.x);

                    Vector2 p0 = p.Pos - fwd * halfLen - right * halfW;
                    Vector2 p1 = p.Pos + fwd * halfLen - right * halfW;
                    Vector2 p2 = p.Pos + fwd * halfLen + right * halfW;
                    Vector2 p3 = p.Pos - fwd * halfLen + right * halfW;

                    verts.Add(new Vector3(p0.x, p0.y, p.Z));
                    verts.Add(new Vector3(p1.x, p1.y, p.Z));
                    verts.Add(new Vector3(p2.x, p2.y, p.Z));
                    verts.Add(new Vector3(p3.x, p3.y, p.Z));
                    // uv.x offset +2 signals tapered streak mode in SG_ParticleGlow.shader
                    uvs.Add(new Vector2(2f, 0f));
                    uvs.Add(new Vector2(3f, 0f));
                    uvs.Add(new Vector2(3f, 1f));
                    uvs.Add(new Vector2(2f, 1f));
                }
                else
                {
                    float h = size;
                    verts.Add(new Vector3(p.Pos.x - h, p.Pos.y - h, p.Z));
                    verts.Add(new Vector3(p.Pos.x + h, p.Pos.y - h, p.Z));
                    verts.Add(new Vector3(p.Pos.x + h, p.Pos.y + h, p.Z));
                    verts.Add(new Vector3(p.Pos.x - h, p.Pos.y + h, p.Z));
                    uvs.Add(new Vector2(0f, 0f));
                    uvs.Add(new Vector2(1f, 0f));
                    uvs.Add(new Vector2(1f, 1f));
                    uvs.Add(new Vector2(0f, 1f));
                }

                cols.Add(c32); cols.Add(c32); cols.Add(c32); cols.Add(c32);
                tris.Add(baseIdx); tris.Add(baseIdx + 1); tris.Add(baseIdx + 2);
                tris.Add(baseIdx); tris.Add(baseIdx + 2); tris.Add(baseIdx + 3);
            }

            UploadMesh(_addMesh, _addVerts, _addUvs, _addCols, _addTris, addFilter, addRenderer, _addMat);
            UploadMesh(_alphaMesh, _alphaVerts, _alphaUvs, _alphaCols, _alphaTris, alphaFilter, alphaRenderer, _alphaMat);
        }

        private static void UploadMesh(
            Mesh mesh, List<Vector3> verts, List<Vector2> uvs, List<Color32> cols, List<int> tris,
            MeshFilter mf, MeshRenderer mr, Material mat)
        {
            if (mf == null || mr == null || mesh == null) return;
            if (verts.Count == 0 || tris.Count == 0)
            {
                mesh.Clear(false);
                mr.enabled = false;
                return;
            }
            mesh.Clear(false);
            mesh.SetVertices(verts);
            mesh.SetUVs(0, uvs);
            mesh.SetColors(cols);
            mesh.SetTriangles(tris, 0, true);
            mesh.RecalculateBounds();
            if (mf.sharedMesh != mesh) mf.sharedMesh = mesh;
            if (mat != null && mr.sharedMaterial != mat) mr.sharedMaterial = mat;
            mr.enabled = true;
        }

        public void Dispose()
        {
            if (_addMesh != null) UnityEngine.Object.DestroyImmediate(_addMesh);
            if (_alphaMesh != null) UnityEngine.Object.DestroyImmediate(_alphaMesh);
            if (_addMat != null) UnityEngine.Object.DestroyImmediate(_addMat);
            if (_alphaMat != null) UnityEngine.Object.DestroyImmediate(_alphaMat);
            _addMesh = _alphaMesh = null;
            _addMat = _alphaMat = null;
        }
    }
}

