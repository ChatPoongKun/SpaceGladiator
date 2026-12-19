using System;
using System.Collections.Generic;
using UnityEngine;

namespace SpaceGladiator.Presentation.UI
{
    /// <summary>
    /// Exact hollow vector glyphs for the 4-phase dual-spark "WAVE #N" light-traced banner
    /// matching src/ui/wave_banner.lua verbatim.
    /// </summary>
    public static class VectorGlyphs
    {
        public readonly struct GlyphDef
        {
            public readonly float Width;
            public readonly float[][] Loops;

            public GlyphDef(float width, float[][] loops)
            {
                Width = width;
                Loops = loops;
            }
        }

        private static readonly Dictionary<char, GlyphDef> Map = new Dictionary<char, GlyphDef>
        {
            [' '] = new GlyphDef(0.32f, Array.Empty<float[]>()),
            ['W'] = new GlyphDef(0.94f, new[]
            {
                new[] { 0.00f,0.00f, 0.16f,0.00f, 0.285f,0.61f, 0.40f,0.22f, 0.54f,0.22f, 0.655f,0.61f, 0.78f,0.00f, 0.94f,0.00f, 0.77f,1.00f, 0.61f,1.00f, 0.47f,0.46f, 0.33f,1.00f, 0.17f,1.00f }
            }),
            ['A'] = new GlyphDef(0.74f, new[]
            {
                new[] { 0.27f,0.00f, 0.47f,0.00f, 0.74f,1.00f, 0.555f,1.00f, 0.496f,0.74f, 0.244f,0.74f, 0.185f,1.00f, 0.00f,1.00f },
                new[] { 0.37f,0.18f, 0.46f,0.58f, 0.28f,0.58f }
            }),
            ['V'] = new GlyphDef(0.74f, new[]
            {
                new[] { 0.00f,0.00f, 0.185f,0.00f, 0.37f,0.78f, 0.555f,0.00f, 0.74f,0.00f, 0.47f,1.00f, 0.27f,1.00f }
            }),
            ['E'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.00f,0.00f, 0.60f,0.00f, 0.60f,0.16f, 0.17f,0.16f, 0.17f,0.41f, 0.52f,0.41f, 0.52f,0.57f, 0.17f,0.57f, 0.17f,0.84f, 0.60f,0.84f, 0.60f,1.00f, 0.00f,1.00f }
            }),
            ['#'] = new GlyphDef(0.68f, new[]
            {
                new[] { 0.21f,0.00f, 0.34f,0.00f, 0.302f,0.27f, 0.442f,0.27f, 0.48f,0.00f, 0.61f,0.00f, 0.572f,0.27f, 0.68f,0.27f, 0.68f,0.40f, 0.554f,0.40f, 0.526f,0.60f, 0.64f,0.60f, 0.64f,0.73f, 0.508f,0.73f, 0.47f,1.00f, 0.34f,1.00f, 0.378f,0.73f, 0.238f,0.73f, 0.20f,1.00f, 0.07f,1.00f, 0.108f,0.73f, 0.00f,0.73f, 0.00f,0.60f, 0.126f,0.60f, 0.154f,0.40f, 0.04f,0.40f, 0.04f,0.27f, 0.172f,0.27f },
                new[] { 0.284f,0.40f, 0.424f,0.40f, 0.396f,0.60f, 0.256f,0.60f }
            }),
            ['0'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.08f,0.00f, 0.52f,0.00f, 0.60f,0.08f, 0.60f,0.92f, 0.52f,1.00f, 0.08f,1.00f, 0.00f,0.92f, 0.00f,0.08f },
                new[] { 0.17f,0.16f, 0.43f,0.16f, 0.43f,0.84f, 0.17f,0.84f }
            }),
            ['1'] = new GlyphDef(0.42f, new[]
            {
                new[] { 0.04f,0.14f, 0.22f,0.00f, 0.39f,0.00f, 0.39f,1.00f, 0.22f,1.00f, 0.22f,0.22f, 0.04f,0.28f }
            }),
            ['2'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.00f,0.00f, 0.54f,0.00f, 0.60f,0.06f, 0.60f,0.48f, 0.54f,0.56f, 0.17f,0.56f, 0.17f,0.84f, 0.60f,0.84f, 0.60f,1.00f, 0.00f,1.00f, 0.00f,0.48f, 0.06f,0.41f, 0.43f,0.41f, 0.43f,0.16f, 0.00f,0.16f }
            }),
            ['3'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.00f,0.00f, 0.54f,0.00f, 0.60f,0.06f, 0.60f,0.94f, 0.54f,1.00f, 0.00f,1.00f, 0.00f,0.84f, 0.43f,0.84f, 0.43f,0.57f, 0.12f,0.57f, 0.12f,0.41f, 0.43f,0.41f, 0.43f,0.16f, 0.00f,0.16f }
            }),
            ['4'] = new GlyphDef(0.62f, new[]
            {
                new[] { 0.32f,0.00f, 0.52f,0.00f, 0.52f,0.56f, 0.62f,0.56f, 0.62f,0.72f, 0.52f,0.72f, 0.52f,1.00f, 0.35f,1.00f, 0.35f,0.72f, 0.00f,0.72f, 0.00f,0.56f },
                new[] { 0.35f,0.24f, 0.17f,0.56f, 0.35f,0.56f }
            }),
            ['5'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.00f,0.00f, 0.60f,0.00f, 0.60f,0.16f, 0.17f,0.16f, 0.17f,0.41f, 0.54f,0.41f, 0.60f,0.47f, 0.60f,0.94f, 0.54f,1.00f, 0.00f,1.00f, 0.00f,0.84f, 0.43f,0.84f, 0.43f,0.57f, 0.00f,0.57f }
            }),
            ['6'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.06f,0.00f, 0.58f,0.00f, 0.58f,0.16f, 0.17f,0.16f, 0.17f,0.42f, 0.54f,0.42f, 0.60f,0.48f, 0.60f,0.94f, 0.54f,1.00f, 0.06f,1.00f, 0.00f,0.94f, 0.00f,0.06f },
                new[] { 0.17f,0.58f, 0.43f,0.58f, 0.43f,0.84f, 0.17f,0.84f }
            }),
            ['7'] = new GlyphDef(0.58f, new[]
            {
                new[] { 0.00f,0.00f, 0.58f,0.00f, 0.58f,0.17f, 0.29f,1.00f, 0.11f,1.00f, 0.39f,0.16f, 0.00f,0.16f }
            }),
            ['8'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.06f,0.00f, 0.54f,0.00f, 0.60f,0.06f, 0.60f,0.44f, 0.53f,0.50f, 0.60f,0.56f, 0.60f,0.94f, 0.54f,1.00f, 0.06f,1.00f, 0.00f,0.94f, 0.00f,0.56f, 0.07f,0.50f, 0.00f,0.44f, 0.00f,0.06f },
                new[] { 0.17f,0.16f, 0.43f,0.16f, 0.43f,0.42f, 0.17f,0.42f },
                new[] { 0.17f,0.58f, 0.43f,0.58f, 0.43f,0.84f, 0.17f,0.84f }
            }),
            ['9'] = new GlyphDef(0.60f, new[]
            {
                new[] { 0.06f,0.00f, 0.54f,0.00f, 0.60f,0.06f, 0.60f,0.94f, 0.54f,1.00f, 0.02f,1.00f, 0.02f,0.84f, 0.43f,0.84f, 0.43f,0.58f, 0.06f,0.58f, 0.00f,0.52f, 0.00f,0.06f },
                new[] { 0.17f,0.16f, 0.43f,0.16f, 0.43f,0.42f, 0.17f,0.42f }
            }),
        };

        public static float MeasureWidth(string text, float height, float tracking)
        {
            if (string.IsNullOrEmpty(text)) return 0f;
            float w = 0f;
            for (int i = 0; i < text.Length; i++)
            {
                char ch = char.ToUpperInvariant(text[i]);
                if (!Map.TryGetValue(ch, out GlyphDef g)) continue;
                w += g.Width * height;
                if (i < text.Length - 1) w += tracking;
            }
            return w;
        }

        public static void BuildSegments(string text, float cx, float cy, float height, float tracking,
            List<(Vector2 a, Vector2 b, float d0, float d1)> segs, out float totalW, out float totalLen)
        {
            segs.Clear();
            totalW = MeasureWidth(text, height, tracking);
            totalLen = 0f;
            float curX = cx - totalW * 0.5f;
            float topY = cy - height * 0.5f;

            for (int i = 0; i < text.Length; i++)
            {
                char ch = char.ToUpperInvariant(text[i]);
                if (!Map.TryGetValue(ch, out GlyphDef g)) continue;
                for (int l = 0; l < g.Loops.Length; l++)
                {
                    float[] loop = g.Loops[l];
                    int n = loop.Length / 2;
                    for (int k = 0; k < n; k++)
                    {
                        int next = (k + 1) % n;
                        Vector2 a = new Vector2(curX + loop[k * 2] * height, topY + loop[k * 2 + 1] * height);
                        Vector2 b = new Vector2(curX + loop[next * 2] * height, topY + loop[next * 2 + 1] * height);
                        float len = Vector2.Distance(a, b);
                        if (len > 0.01f)
                        {
                            segs.Add((a, b, totalLen, totalLen + len));
                            totalLen += len;
                        }
                    }
                }
                curX += g.Width * height + tracking;
            }
        }
    }
}
