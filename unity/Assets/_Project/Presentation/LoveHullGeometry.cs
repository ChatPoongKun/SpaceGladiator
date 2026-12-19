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
            // Render outer glow halos on alpha pass BEFORE opaque plate fill so SG_BatchAdditive never washes out dark crimson armor.
            batcher.AddTransformedOutlineLove(center, rotRad, verts, 6.8f * bloom, new Color(glow.r, glow.g, glow.b, 0.14f), additive: false, z: z + 0.004f, scale: scale);
            batcher.AddTransformedOutlineLove(center, rotRad, verts, 3.4f * bloom, new Color(glow.r, glow.g, glow.b, 0.28f), additive: false, z: z + 0.002f, scale: scale);
            batcher.AddTransformedFilledPolyLove(center, rotRad, verts, fill, additive: false, z: z, scale: scale);
            batcher.AddTransformedOutlineLove(center, rotRad, verts, 1.35f, new Color(rim.r, rim.g, rim.b, 0.96f), additive: false, z: z - 0.002f, scale: scale);
        }

        public static void DrawConduit(DynamicGeometryBatcher batcher, Vector2 center, float rotRad, float x0, float y0, float x1, float y1, Color glowCol, Color coreCol, float width, float z)
        {
            batcher.AddTransformedLocalLineLove(center, rotRad, x0, y0, x1, y1, width * 2.4f, new Color(glowCol.r, glowCol.g, glowCol.b, 0.30f), additive: true, z: z);
            batcher.AddTransformedLocalLineLove(center, rotRad, x0, y0, x1, y1, width, glowCol, additive: true, z: z - 0.001f);
            batcher.AddTransformedLocalLineLove(center, rotRad, x0, y0, x1, y1, width * 0.42f, coreCol, additive: true, z: z - 0.002f);
        }

        public static void DrawSeraphShip(DynamicGeometryBatcher batcher, Vector2 center, float rotRad, float blinkAlpha, bool overdrive, float scale = 1f, float z = -0.10f)
        {
            Color glowCol = overdrive ? new Color(1.0f, 0.30f, 0.22f, blinkAlpha) : new Color(0.220f, 0.863f, 1.0f, blinkAlpha);
            Color coreFill = overdrive ? new Color(1.0f, 0.88f, 0.86f, blinkAlpha) : new Color(0.929f, 0.980f, 1.0f, blinkAlpha);
            Color wingFill = overdrive ? new Color(1.0f, 0.72f, 0.68f, blinkAlpha) : new Color(0.839f, 0.965f, 1.0f, blinkAlpha);

            // Soft sky-cyan outer silhouette bloom (Gaussian radial + wide edge pass)
            batcher.AddSoftRadialHalo(center, 36f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.38f * blinkAlpha), 24, true, z + 0.04f);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 8.0f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.14f * blinkAlpha), true, z + 0.02f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, 7.0f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.14f * blinkAlpha), true, z + 0.02f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, 7.0f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.14f * blinkAlpha), true, z + 0.02f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 3.8f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.30f * blinkAlpha), true, z + 0.01f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, 3.4f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.30f * blinkAlpha), true, z + 0.01f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, 3.4f * scale, new Color(glowCol.r, glowCol.g, glowCol.b, 0.30f * blinkAlpha), true, z + 0.01f, scale);

            // Luminous solid ice-white center spear + pale-cyan delta wings
            foreach (var part in SeraphCenterFills)
            {
                batcher.AddTransformedFilledPolyLove(center, rotRad, part, coreFill, false, z, scale);
            }
            batcher.AddTransformedFilledPolyLove(center, rotRad, SeraphWingLeft, wingFill, false, z, scale);
            batcher.AddTransformedFilledPolyLove(center, rotRad, SeraphWingRight, wingFill, false, z, scale);

            // Crisp white rim outline
            Color rim = new Color(1f, 1f, 1f, 0.88f * blinkAlpha);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphCenterOutline, 1.0f * scale, rim, false, z - 0.005f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingLeft, 1.0f * scale, rim, false, z - 0.005f, scale);
            batcher.AddTransformedOutlineLove(center, rotRad, SeraphWingRight, 1.0f * scale, rim, false, z - 0.005f, scale);
        }
    }
}
