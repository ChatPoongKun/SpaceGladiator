using UnityEngine;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Exact 1:1 hull polygon geometry extracted from LÖVE2D sources:
    /// src/combat/ship_render.lua, src/combat/enemies_render.lua, and src/combat/bosses/dreadnought.lua.
    /// All coordinates use LÖVE2D local space (nose pointing -Y); DynamicGeometryBatcher.*Love helpers flip Y to +Y.
    /// </summary>
    public static class LoveHullGeometry
    {
        // --- Player Striker (SERAPH) ---
        public static readonly float[] SeraphCenterOutline =
        {
            0f, -24.5f, 3.4f, -22.5f, 7.6f, -3.5f, 4.6f, 4.5f, 4.2f, 16.5f, 1.8f, 17.5f,
            0f, 15.2f, -1.8f, 17.5f, -4.2f, 16.5f, -4.6f, 4.5f, -7.6f, -3.5f, -3.4f, -22.5f
        };

        public static readonly float[][] SeraphCenterFills =
        {
            new[] { 0f, -24.5f, 3.4f, -22.5f, 7.6f, -3.5f, 4.6f, 4.5f, -4.6f, 4.5f, -7.6f, -3.5f, -3.4f, -22.5f },
            new[] { -4.6f, 4.5f, 4.6f, 4.5f, 4.2f, 15.2f, -4.2f, 15.2f },
            new[] { 0f, 15.2f, 4.2f, 15.2f, 4.2f, 16.5f, 1.8f, 17.5f },
            new[] { -4.2f, 15.2f, 0f, 15.2f, -1.8f, 17.5f, -4.2f, 16.5f }
        };

        public static readonly float[] SeraphWingRight = { 9.8f, -1.8f, 22.5f, 11.8f, 20.2f, 15.5f, 7.0f, 13.0f, 6.4f, 5.2f };
        public static readonly float[] SeraphWingLeft = { -9.8f, -1.8f, -6.4f, 5.2f, -7.0f, 13.0f, -20.2f, 15.5f, -22.5f, 11.8f };

        // --- Enemy Kind 1: SPEAR (concave spearhead) ---
        private const float S = 0.28f;
        public static readonly float[] SpearBacking =
        {
            0f, -73f * S, 24f * S, 4f * S, 37f * S, 39f * S, 15f * S, 29f * S, 0f, 14f * S, -15f * S, 29f * S, -37f * S, 39f * S, -24f * S, 4f * S
        };
        public static readonly float[] SpearNoseFill = { 0f, -68f * S, 18f * S, 12f * S, -18f * S, 12f * S };
        public static readonly float[] SpearWingLeftFill = { -18f * S, 12f * S, -33.5f * S, 36f * S, -15f * S, 26.5f * S, 0f, 11.5f * S };
        public static readonly float[] SpearWingRightFill = { 18f * S, 12f * S, 0f, 11.5f * S, 15f * S, 26.5f * S, 33.5f * S, 36f * S };

        // --- Enemy Kind 2: BOLTTHROWER (serrated orchid-pink pincer-jaws) ---
        public static readonly float[] BoltJawRightRail = { 4.4f, -23.5f, 7.4f, -19.8f, 8.4f, 6.0f, 4.4f, 9.0f };
        public static readonly float[] BoltJawLeftRail = { -4.4f, -23.5f, -4.4f, 9.0f, -8.4f, 6.0f, -7.4f, -19.8f };
        public static readonly float[][] BoltJawRightTeeth =
        {
            new[] { 4.6f, -22.2f, 4.6f, -18.0f, 2.6f, -19.0f, 2.6f, -21.2f },
            new[] { 4.6f, -15.6f, 4.6f, -11.4f, 2.4f, -12.4f, 2.4f, -14.6f },
            new[] { 4.6f, -9.0f, 4.6f, -4.8f, 2.4f, -5.8f, 2.4f, -8.0f },
            new[] { 4.6f, -2.4f, 4.6f, 1.8f, 2.4f, 0.8f, 2.4f, -1.4f }
        };
        public static readonly float[][] BoltJawLeftTeeth =
        {
            new[] { -4.6f, -22.2f, -2.6f, -21.2f, -2.6f, -19.0f, -4.6f, -18.0f },
            new[] { -4.6f, -15.6f, -2.4f, -14.6f, -2.4f, -12.4f, -4.6f, -11.4f },
            new[] { -4.6f, -9.0f, -2.4f, -8.0f, -2.4f, -5.8f, -4.6f, -4.8f },
            new[] { -4.6f, -2.4f, -2.4f, -1.4f, -2.4f, 0.8f, -4.6f, 1.8f }
        };
        public static readonly float[] BoltJawRightOutline =
        {
            4.4f, -23.5f, 7.4f, -19.8f, 8.4f, 6.0f, 4.4f, 9.0f,
            4.4f, 1.8f, 2.4f, 0.8f, 2.4f, -1.4f, 4.4f, -2.4f,
            4.4f, -4.8f, 2.4f, -5.8f, 2.4f, -8.0f, 4.4f, -9.0f,
            4.4f, -11.4f, 2.4f, -12.4f, 2.4f, -14.6f, 4.4f, -15.6f,
            4.4f, -18.0f, 2.6f, -19.0f, 2.6f, -21.2f, 4.4f, -22.2f
        };
        public static readonly float[] BoltJawLeftOutline =
        {
            -4.4f, -23.5f, -4.4f, -22.2f, -2.6f, -21.2f, -2.6f, -19.0f,
            -4.4f, -18.0f, -4.4f, -15.6f, -2.4f, -14.6f, -2.4f, -12.4f,
            -4.4f, -11.4f, -4.4f, -9.0f, -2.4f, -8.0f, -2.4f, -5.8f,
            -4.4f, -4.8f, -4.4f, -2.4f, -2.4f, -1.4f, -2.4f, 0.8f,
            -4.4f, 1.8f, -4.4f, 9.0f, -8.4f, 6.0f, -7.4f, -19.8f
        };
        public static readonly float[] BoltTailRight = { 9.6f, 3.8f, 19.0f, 15.6f, 14.0f, 22.0f, 7.0f, 17.8f, 5.2f, 10.6f };
        public static readonly float[] BoltTailLeft = { -9.6f, 3.8f, -5.2f, 10.6f, -7.0f, 17.8f, -14.0f, 22.0f, -19.0f, 15.6f };
        public static readonly float[] BoltBridge = { -2.8f, 11.0f, 2.8f, 11.0f, 4.6f, 19.6f, -4.6f, 19.6f };

        // --- Enemy Kind 3: RAZOR SPECTRE (crimson lance) ---
        public static readonly float[] ObtuseCoreOutline = { 0f, -7.4f, 9.2f, -0.6f, 8.4f, 4.2f, 3.8f, 9.0f, 0f, 6.6f, -3.8f, 9.0f, -8.4f, 4.2f, -9.2f, -0.6f };
        public static readonly float[][] ObtuseCoreFills =
        {
            new[] { 0f, -7.4f, 9.2f, -0.6f, 8.4f, 4.2f, 6.1f, 6.6f, -6.1f, 6.6f, -8.4f, 4.2f, -9.2f, -0.6f },
            new[] { 0f, 6.6f, 6.1f, 6.6f, 3.8f, 9.0f },
            new[] { -6.1f, 6.6f, 0f, 6.6f, -3.8f, 9.0f }
        };
        public static readonly float[] ObtuseCowlRightOutline = { 1.5f, -12.5f, 7.2f, -10.8f, 33.5f, 4.8f, 24.2f, 9.6f, 11.8f, 5.8f, 11.4f, -1.0f, 1.5f, -9.4f };
        public static readonly float[][] ObtuseCowlRightFills =
        {
            new[] { 1.5f, -12.5f, 7.2f, -10.8f, 20.35f, -3.0f, 11.4f, -1.0f, 1.5f, -9.4f },
            new[] { 20.35f, -3.0f, 33.5f, 4.8f, 24.2f, 9.6f, 11.8f, 5.8f, 11.4f, -1.0f }
        };
        public static readonly float[] ObtuseCowlLeftOutline = { -1.5f, -12.5f, -1.5f, -9.4f, -11.4f, -1.0f, -11.8f, 5.8f, -24.2f, 9.6f, -33.5f, 4.8f, -7.2f, -10.8f };
        public static readonly float[][] ObtuseCowlLeftFills =
        {
            new[] { -1.5f, -12.5f, -1.5f, -9.4f, -11.4f, -1.0f, -20.35f, -3.0f, -7.2f, -10.8f },
            new[] { -20.35f, -3.0f, -11.4f, -1.0f, -11.8f, 5.8f, -24.2f, 9.6f, -33.5f, 4.8f }
        };

        // --- Boss: AURELIA DREADNOUGHT ---
        public readonly struct NovaPlate
        {
            public readonly Color Fill;
            public readonly Color Glow;
            public readonly Color Rim;
            public readonly float Bloom;
            public readonly float[] Verts;

            public NovaPlate(Color fill, Color glow, Color rim, float bloom, float[] verts)
            {
                Fill = fill;
                Glow = glow;
                Rim = rim;
                Bloom = bloom;
                Verts = verts;
            }
        }

        public static readonly float[][] DreadUnderframePolys =
        {
            new[] { -36f, -184f, 36f, -184f, 58f, 152f, -58f, 152f },
            new[] { -48f, -88f, -164f, 10f, -150f, 76f, -44f, 68f },
            new[] { 48f, -88f, 44f, 68f, 150f, 76f, 164f, 10f },
            new[] { -58f, 60f, -100f, 112f, -74f, 180f, -24f, 168f },
            new[] { 58f, 60f, 24f, 168f, 74f, 180f, 100f, 112f }
        };

        public static readonly NovaPlate[] DreadHullPlates =
        {
            new NovaPlate(new Color(0.21f, 0.07f, 0.10f), new Color(1.0f, 0.37f, 0.17f), new Color(0.81f, 0.48f, 0.37f), 0.85f,
                new[] { -62f, 20f, -56f, 68f, -146f, 76f, -154f, 32f }),
            new NovaPlate(new Color(0.27f, 0.09f, 0.13f), new Color(1.0f, 0.43f, 0.19f), new Color(0.95f, 0.65f, 0.51f), 0.85f,
                new[] { 62f, 20f, 154f, 32f, 146f, 76f, 56f, 68f }),
            new NovaPlate(new Color(0.33f, 0.11f, 0.13f), new Color(1.0f, 0.42f, 0.17f), new Color(0.92f, 0.64f, 0.50f), 0.95f,
                new[] { -60f, -60f, -58f, 12f, -144f, 24f, -170f, -4f }),
            new NovaPlate(new Color(0.41f, 0.14f, 0.15f), new Color(1.0f, 0.48f, 0.20f), new Color(1.0f, 0.76f, 0.62f), 0.95f,
                new[] { 60f, -60f, 170f, -4f, 144f, 24f, 58f, 12f }),
            new NovaPlate(new Color(0.46f, 0.16f, 0.15f), new Color(1.0f, 0.48f, 0.16f), new Color(1.0f, 0.78f, 0.60f), 0.95f,
                new[] { -54f, -118f, -48f, -68f, -106f, -42f, -120f, -64f }),
            new NovaPlate(new Color(0.55f, 0.20f, 0.17f), new Color(1.0f, 0.55f, 0.22f), new Color(1.0f, 0.85f, 0.71f), 0.95f,
                new[] { 54f, -118f, 120f, -64f, 106f, -42f, 48f, -68f }),
            new NovaPlate(new Color(0.26f, 0.09f, 0.11f), new Color(1.0f, 0.42f, 0.17f), new Color(0.87f, 0.54f, 0.42f), 0.90f,
                new[] { -54f, 78f, -32f, 166f, -72f, 178f, -100f, 114f }),
            new NovaPlate(new Color(0.32f, 0.11f, 0.14f), new Color(1.0f, 0.47f, 0.19f), new Color(0.96f, 0.67f, 0.53f), 0.90f,
                new[] { 54f, 78f, 100f, 114f, 72f, 178f, 32f, 166f }),
            new NovaPlate(new Color(0.39f, 0.15f, 0.16f), new Color(1.0f, 0.52f, 0.22f), new Color(1.0f, 0.78f, 0.62f), 0.90f,
                new[] { -26f, 134f, 26f, 134f, 18f, 180f, -18f, 180f }),
            new NovaPlate(new Color(0.49f, 0.19f, 0.16f), new Color(1.0f, 0.53f, 0.22f), new Color(1.0f, 0.83f, 0.67f), 0.95f,
                new[] { -48f, 34f, -26f, 42f, -28f, 128f, -54f, 118f }),
            new NovaPlate(new Color(0.58f, 0.23f, 0.18f), new Color(1.0f, 0.59f, 0.25f), new Color(1.0f, 0.89f, 0.76f), 0.95f,
                new[] { 48f, 34f, 54f, 118f, 28f, 128f, 26f, 42f }),
            new NovaPlate(new Color(0.61f, 0.27f, 0.18f), new Color(1.0f, 0.60f, 0.26f), new Color(1.0f, 0.88f, 0.74f), 1.00f,
                new[] { -18f, -134f, -14f, -52f, -52f, -46f, -54f, -104f }),
            new NovaPlate(new Color(0.71f, 0.32f, 0.20f), new Color(1.0f, 0.66f, 0.30f), new Color(1.0f, 0.93f, 0.83f), 1.00f,
                new[] { 18f, -134f, 54f, -104f, 52f, -46f, 14f, -52f }),
            new NovaPlate(new Color(0.72f, 0.35f, 0.22f), new Color(1.0f, 0.68f, 0.17f), new Color(1.0f, 0.92f, 0.82f), 1.05f,
                new[] { -16f, -214f, -10f, -142f, -38f, -112f, -46f, -150f }),
            new NovaPlate(new Color(0.81f, 0.42f, 0.26f), new Color(1.0f, 0.75f, 0.27f), new Color(1.0f, 0.96f, 0.88f), 1.05f,
                new[] { 16f, -214f, 46f, -150f, 38f, -112f, 10f, -142f })
        };

        public static void DrawNovaPlate(DynamicGeometryBatcher batcher, Vector2 center, float rotRad, float[] verts, Color fill, Color glow, Color rim, float bloom, float z, float scale = 1f)
        {
            // Render 3-pass additive neon outline bloom on SG_BatchAdditiveBehind BEFORE opaque dark plate fill.
            batcher.AddTransformedOutlineLove(center, rotRad, verts, 7.0f * bloom, new Color(glow.r, glow.g, glow.b, 0.11f), additive: true, z: z + 0.006f, scale: scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, verts, 3.4f * bloom, new Color(glow.r, glow.g, glow.b, 0.22f), additive: true, z: z + 0.004f, scale: scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, verts, 1.6f * bloom, new Color(glow.r, glow.g, glow.b, 0.38f), additive: true, z: z + 0.002f, scale: scale, behind: true);
            batcher.AddTransformedFilledPolyLove(center, rotRad, verts, fill, additive: false, z: z, scale: scale);
            batcher.AddTransformedOutlineLove(center, rotRad, verts, 1.15f, new Color(rim.r, rim.g, rim.b, 0.96f), additive: false, z: z - 0.002f, scale: scale);
        }

        public static void DrawPolygonCore(DynamicGeometryBatcher batcher, Vector2 center, float radius, int sides, float rotRad, Color glowCol, Color coreCol, float pulse, float z)
        {
            int n = Mathf.Max(3, sides);
            batcher.AddSoftRadialHalo(center, radius * 1.75f * pulse, new Color(glowCol.r, glowCol.g, glowCol.b, 0.34f * pulse), 18, true, z + 0.004f, behind: true);
            batcher.AddSoftRadialHalo(center, radius * 1.18f * pulse, new Color(glowCol.r, glowCol.g, glowCol.b, 0.48f * pulse), 16, true, z + 0.002f, behind: true);
            float[] outer = new float[n * 2];
            float[] inner = new float[n * 2];
            float innerRot = -rotRad * 1.35f;
            float rIn = radius * 0.44f * pulse;
            for (int i = 0; i < n; i++)
            {
                float a = rotRad + i * (Mathf.PI * 2f / n);
                outer[i * 2] = Mathf.Cos(a) * radius;
                outer[i * 2 + 1] = Mathf.Sin(a) * radius;
                float ai = innerRot + i * (Mathf.PI * 2f / n);
                inner[i * 2] = Mathf.Cos(ai) * rIn;
                inner[i * 2 + 1] = Mathf.Sin(ai) * rIn;
            }
            batcher.AddTransformedFilledPolyLove(center, 0f, outer, new Color(glowCol.r, glowCol.g, glowCol.b, 0.58f), additive: true, z: z);
            batcher.AddTransformedOutlineLove(center, 0f, outer, 1.5f, new Color(coreCol.r, coreCol.g, coreCol.b, 0.96f), additive: false, z: z - 0.002f);
            batcher.AddTransformedFilledPolyLove(center, 0f, inner, new Color(1f, 0.98f, 0.96f, 0.96f), additive: true, z: z - 0.004f);
        }

        public static void DrawBreachCrater(DynamicGeometryBatcher batcher, Vector2 center, float radius, float time, float z)
        {
            const int segs = 12;
            float[] pit = new float[segs * 2];
            for (int i = 0; i < segs; i++)
            {
                float a = i * (Mathf.PI * 2f / segs);
                float jagged = (i % 2 == 0) ? 0.72f : 0.54f;
                pit[i * 2] = Mathf.Cos(a) * radius * jagged;
                pit[i * 2 + 1] = Mathf.Sin(a) * radius * jagged;
            }
            batcher.AddTransformedFilledPolyLove(center, 0f, pit, new Color(0.05f, 0.02f, 0.04f, 0.96f), false, z);
            batcher.AddTransformedOutlineLove(center, 0f, pit, 1.6f, new Color(0.46f, 0.16f, 0.12f, 0.78f), false, z - 0.002f);
            uint seedBase = (uint)Mathf.Abs((int)(time * 18f)) * 97u + 13u;
            for (int k = 0; k < 2; k++)
            {
                float a0 = time * (2.6f + k * 1.4f) + k * 3.1f;
                Vector2 s = center + new Vector2(Mathf.Cos(a0), Mathf.Sin(a0)) * (radius * 0.18f);
                Vector2 e = center + new Vector2(Mathf.Cos(a0 + 1.8f), Mathf.Sin(a0 + 1.8f)) * (radius * 0.66f);
                batcher.AddJaggedArc(s, e, 4, radius * 0.18f, seedBase + (uint)(k * 31), 1.3f, new Color(1.0f, 0.76f, 0.34f, 0.78f), true, z - 0.004f);
            }
        }

        public static void DrawConduit(DynamicGeometryBatcher batcher, Vector2 center, float rotRad, float x0, float y0, float x1, float y1, Color glowCol, Color coreCol, float width, float z)
        {
            batcher.AddTransformedLocalLineLove(center, rotRad, x0, y0, x1, y1, width * 2.4f, new Color(glowCol.r, glowCol.g, glowCol.b, 0.30f), additive: true, z: z);
            batcher.AddTransformedLocalLineLove(center, rotRad, x0, y0, x1, y1, width, glowCol, additive: true, z: z - 0.001f);
            batcher.AddTransformedLocalLineLove(center, rotRad, x0, y0, x1, y1, width * 0.42f, coreCol, additive: true, z: z - 0.002f);
        }

        public static void DrawSeraphShip(DynamicGeometryBatcher batcher, Vector2 center, float rotRad, float blinkAlpha, bool overdrive, float scale = 1f, float z = -0.10f, float blinkFlash = 0f, float odMix = -1f, float pulse = 1f)
        {
            float mix = odMix >= 0f ? odMix : (overdrive ? 0.72f : 0f);
            Color baseGlow = new Color(0.220f, 0.863f, 1.0f, 1f);
            Color odRed = new Color(1.0f, 0.16f, 0.14f, 1f);
            Color glowCol = Color.Lerp(baseGlow, odRed, mix);
            Color coreFill = Color.Lerp(Color.Lerp(new Color(0.929f, 0.980f, 1.0f, 1f), new Color(1.0f, 0.78f, 0.74f, 1f), mix), Color.white, blinkFlash);
            Color wingFill = Color.Lerp(Color.Lerp(new Color(0.839f, 0.965f, 1.0f, 1f), new Color(1.0f, 0.60f, 0.56f, 1f), mix), Color.white, blinkFlash);
            coreFill.a = blinkAlpha;
            wingFill.a = blinkAlpha;

            // Pass 1: Multi-pass contour-following sky-cyan bloom BEHIND solid hull plates
            float bloomA = Mathf.Min(1f, 0.96f * (0.92f + 0.08f * pulse) + 0.32f * blinkFlash) * blinkAlpha;
            batcher.AddSoftRadialHalo(center, 38f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.44f * bloomA), 28, true, z + 0.04f, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 11.0f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.14f * bloomA), true, z + 0.03f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, 9.5f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.14f * bloomA), true, z + 0.03f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, 9.5f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.14f * bloomA), true, z + 0.03f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 5.8f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.28f * bloomA), true, z + 0.02f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, 5.0f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.28f * bloomA), true, z + 0.02f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, 5.0f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.28f * bloomA), true, z + 0.02f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 2.6f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.50f * bloomA), true, z + 0.01f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, 2.2f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.50f * bloomA), true, z + 0.01f, scale, behind: true);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, 2.2f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.50f * bloomA), true, z + 0.01f, scale, behind: true);

            // Pass 2: Crisp luminous solid ice-white center spear + pale-cyan delta wings
            foreach (var part in SeraphCenterFills)
            {
                batcher.AddTransformedFilledPolyLove(center, rotRad, part, coreFill, false, z, scale);
            }
            batcher.AddTransformedFilledPolyLove(center, rotRad, SeraphWingLeft, wingFill, false, z, scale);
            batcher.AddTransformedFilledPolyLove(center, rotRad, SeraphWingRight, wingFill, false, z, scale);

            // Pass 3: Crisp white edge highlight
            Color rim = new Color(1f, 1f, 1f, 0.78f * blinkAlpha);
            float rimW = (0.85f + blinkFlash * 0.5f) * scale;
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, rimW, rim, false, z - 0.005f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, rimW, rim, false, z - 0.005f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, rimW, rim, false, z - 0.005f, scale);
        }

        public static void DrawSeraphGhost(DynamicGeometryBatcher batcher, Vector2 center, float rotRad, Color tint, float alpha, float scale = 1f, float z = -0.10f)
        {
            Color fill = new Color(tint.r, tint.g, tint.b, alpha * 0.36f);
            Color rim = new Color(tint.r, tint.g, tint.b, alpha * 0.85f);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 5.2f * scale, new Color(tint.r, tint.g, tint.b, alpha * 0.22f), true, z + 0.02f, scale, behind: true);
            foreach (var part in SeraphCenterFills)
                batcher.AddTransformedFilledPolyLove(center, rotRad, part, fill, false, z, scale);
            batcher.AddTransformedFilledPolyLove(center, rotRad, SeraphWingLeft, fill, false, z, scale);
            batcher.AddTransformedFilledPolyLove(center, rotRad, SeraphWingRight, fill, false, z, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 1.1f * scale, rim, true, z - 0.005f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, 1.1f * scale, rim, true, z - 0.005f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, 1.1f * scale, rim, true, z - 0.005f, scale);
        }
    }
}
