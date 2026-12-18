using System;
using UnityEngine;

namespace SpaceGladiator.Presentation.UI
{
    /// <summary>
    /// Exact UI color tokens, glacier-ice menu palette, and easing curves
    /// ported from src/ui/theme.lua.
    /// </summary>
    public static class ThemeTokens
    {
        public static Color WithAlpha(Color c, float alpha) => new Color(c.r, c.g, c.b, Mathf.Clamp01(alpha));
        public static Color Brighten(Color c, float whiteMix, float alpha = 1f) =>
            new Color(
                c.r + (1f - c.r) * whiteMix,
                c.g + (1f - c.g) * whiteMix,
                c.b + (1f - c.b) * whiteMix,
                Mathf.Clamp01(alpha));

        // Core theme colors (Theme.colors)
        public static readonly Color BgDeep = new Color(0.012f, 0.021f, 0.045f, 1f);
        public static readonly Color BgOverlay = new Color(0.010f, 0.018f, 0.040f, 1f);
        public static readonly Color PanelBg = new Color(0.035f, 0.061f, 0.100f, 1f);
        public static readonly Color PanelBorder = new Color(0.23f, 0.40f, 0.47f, 1f);
        public static readonly Color PanelBorderGlow = new Color(0.36f, 0.86f, 0.82f, 1f);

        public static readonly Color Accent = new Color(0.36f, 0.86f, 0.82f, 1f);
        public static readonly Color AccentBright = new Color(0.56f, 0.97f, 0.94f, 1f);
        public static readonly Color AccentSoft = new Color(0.18f, 0.56f, 0.64f, 1f);
        public static readonly Color AccentCool = new Color(0.42f, 0.74f, 0.96f, 1f);

        public static readonly Color TextHero = new Color(0.95f, 0.99f, 1.00f, 1f);
        public static readonly Color TextPrimary = new Color(0.88f, 0.95f, 0.98f, 1f);
        public static readonly Color TextHeading = new Color(0.85f, 0.94f, 0.97f, 1f);
        public static readonly Color TextSecondary = new Color(0.66f, 0.78f, 0.83f, 1f);
        public static readonly Color TextMuted = new Color(0.56f, 0.70f, 0.78f, 1f);
        public static readonly Color RowText = new Color(0.70f, 0.80f, 0.85f, 1f);

        public static readonly Color HeadingBg = new Color(0.065f, 0.150f, 0.190f, 1f);
        public static readonly Color HeadingText = new Color(0.55f, 0.91f, 0.89f, 1f);

        public static readonly Color ButtonBg = new Color(0.066f, 0.130f, 0.180f, 1f);
        public static readonly Color ButtonBorder = new Color(0.25f, 0.43f, 0.49f, 1f);
        public static readonly Color ButtonSelectedBg = new Color(0.12f, 0.32f, 0.34f, 1f);
        public static readonly Color ButtonValue = new Color(0.58f, 0.80f, 0.86f, 1f);
        public static readonly Color ButtonSelectedValue = new Color(0.46f, 0.95f, 0.90f, 1f);

        public static readonly Color Danger = new Color(0.88f, 0.26f, 0.28f, 1f);
        public static readonly Color DangerBright = new Color(1.00f, 0.44f, 0.42f, 1f);
        public static readonly Color DangerBg = new Color(0.16f, 0.045f, 0.060f, 1f);
        public static readonly Color DangerSelectedBg = new Color(0.34f, 0.085f, 0.105f, 1f);
        public static readonly Color DangerBorder = new Color(0.62f, 0.21f, 0.24f, 1f);
        public static readonly Color DangerText = new Color(0.96f, 0.66f, 0.66f, 1f);

        public static readonly Color Warning = new Color(1.00f, 0.56f, 0.16f, 1f);
        public static readonly Color WarningBright = new Color(1.00f, 0.72f, 0.34f, 1f);
        public static readonly Color WarningBg = new Color(0.17f, 0.075f, 0.018f, 1f);
        public static readonly Color WarningText = new Color(1.00f, 0.86f, 0.66f, 1f);

        // Glacier ice menu palette (Theme.menuPalette)
        public static readonly Color IceWhite = new Color(0.94f, 0.99f, 1.00f, 1f);
        public static readonly Color IceBright = new Color(0.74f, 0.90f, 1.00f, 1f);
        public static readonly Color IceGlow = new Color(0.36f, 0.74f, 1.00f, 1f);
        public static readonly Color IceDeep = new Color(0.16f, 0.44f, 0.76f, 1f);
        public static readonly Color PlateDark = new Color(0.028f, 0.050f, 0.088f, 1f);
        public static readonly Color PlateLeft = new Color(0.095f, 0.205f, 0.330f, 1f);
        public static readonly Color RailLine = new Color(0.56f, 0.72f, 0.86f, 1f);
        public static readonly Color IdleText = new Color(0.60f, 0.70f, 0.80f, 1f);
        public static readonly Color IdleIcon = new Color(0.54f, 0.66f, 0.78f, 1f);

        public static float ExpLerp(float current, float target, float speed, float dt)
        {
            if (dt <= 0f) return current;
            float factor = 1f - MathF.Exp(-speed * dt);
            return current + (target - current) * factor;
        }

        public static float EaseOutCubic(float t)
        {
            float u = Mathf.Clamp01(t);
            float inv = 1f - u;
            return 1f - inv * inv * inv;
        }

        public static float EaseOutQuart(float t)
        {
            float u = Mathf.Clamp01(t);
            float inv = 1f - u;
            return 1f - inv * inv * inv * inv;
        }

        public static float EaseInCubic(float t)
        {
            float u = Mathf.Clamp01(t);
            return u * u * u;
        }
    }
}
