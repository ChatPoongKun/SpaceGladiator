using System;
using System.Globalization;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Shared unit conversion and display formatting helper matching src/core/units.lua 1:1.
    /// </summary>
    public static class UnitsFormatter
    {
        public const float PxPerKm = 10f;
        public const float KmPerPx = 1f / PxPerKm;
        public const string DistanceUnit = "km";
        public const string SpeedUnit = "km/s";
        public const string HudSpeedUnit = "KM/S";
        public const string EnergyUnit = "GJ";
        public const string EnergyRateUnit = "GJ/s";

        public static float PxToKm(float px) => px * KmPerPx;
        public static float PxPerSecToKmPerSec(float pxPerSec) => pxPerSec * KmPerPx;

        public static string FormatNumber(float val, int? decimals = null)
        {
            float n = MathF.Abs(val) < 1e-6f ? 0f : val;
            if (decimals.HasValue && decimals.Value >= 0)
            {
                if (decimals.Value == 0)
                    return ((long)MathF.Floor(n + 0.5f)).ToString(CultureInfo.InvariantCulture);
                return n.ToString("F" + decimals.Value, CultureInfo.InvariantCulture);
            }
            float rounded = MathF.Floor(n + 0.5f);
            if (MathF.Abs(n - rounded) < 1e-6f)
                return ((long)rounded).ToString(CultureInfo.InvariantCulture);
            return n.ToString("F1", CultureInfo.InvariantCulture);
        }

        public static string FormatKm(float px, int? decimals = null)
            => FormatNumber(PxToKm(px), decimals) + " " + DistanceUnit;

        public static string FormatKmPerSec(float pxPerSec, int? decimals = null)
            => FormatNumber(PxPerSecToKmPerSec(pxPerSec), decimals) + " " + SpeedUnit;

        public static float? TurnSpeedToFlipMs(float turnSpeed)
        {
            if (turnSpeed <= 0f) return null;
            return (MathF.PI / turnSpeed) * 1000f;
        }

        public static float? BrakeToDecel90Ms(float brake)
        {
            if (brake <= 0f) return null;
            return (MathF.Log(10f) / brake) * 1000f;
        }

        public static string FormatMs(float? ms)
        {
            if (!ms.HasValue || ms.Value <= 0f || float.IsNaN(ms.Value) || float.IsInfinity(ms.Value))
                return "--";
            return $"{(long)MathF.Floor(ms.Value + 0.5f)}ms";
        }

        public static string FormatTurnRate(float turnSpeed, bool signed = false)
        {
            float v = MathF.Abs(turnSpeed) < 1e-6f ? 0f : turnSpeed;
            string prefix = signed && v > 0f ? "+" : "";
            return prefix + FormatNumber(v, 1) + " rad/s";
        }

        public static string FormatBrakeRate(float brake, bool signed = false)
        {
            float pct = brake * 100f;
            if (MathF.Abs(pct) < 1e-6f) pct = 0f;
            string prefix = signed && pct > 0f ? "+" : "";
            return prefix + FormatNumber(pct) + " %/s";
        }

        public static string FormatWithCommas(float val, int? decimals = null)
        {
            float n = MathF.Abs(val) < 1e-6f ? 0f : val;
            bool neg = n < 0f;
            float absN = MathF.Abs(n);
            string baseStr;
            if (decimals.HasValue && decimals.Value <= 0)
            {
                baseStr = ((long)MathF.Floor(absN + 0.5f)).ToString(CultureInfo.InvariantCulture);
            }
            else if (decimals.HasValue && decimals.Value > 0)
            {
                baseStr = absN.ToString("F" + decimals.Value, CultureInfo.InvariantCulture);
            }
            else
            {
                baseStr = FormatNumber(absN);
            }

            int dot = baseStr.IndexOf('.');
            string intPart = dot >= 0 ? baseStr.Substring(0, dot) : baseStr;
            string fracPart = dot >= 0 ? baseStr.Substring(dot) : "";
            if (intPart.Length > 3 && long.TryParse(intPart, NumberStyles.Integer, CultureInfo.InvariantCulture, out long iv))
            {
                intPart = iv.ToString("#,0", CultureInfo.InvariantCulture);
            }
            return (neg ? "-" : "") + intPart + fracPart;
        }

        public static string FormatEnergyNumber(float val, int? decimals = null)
            => FormatWithCommas(val, decimals);

        public static string FormatEnergy(float val, bool signed = false, int? decimals = null, bool compact = false)
        {
            float n = MathF.Abs(val) < 1e-6f ? 0f : val;
            string prefix = signed && n > 0f ? "+" : "";
            string sep = compact ? "" : " ";
            return prefix + FormatWithCommas(n, decimals) + sep + EnergyUnit;
        }

        public static string FormatEnergyRate(float val, bool signed = false, int? decimals = null, bool compact = false)
        {
            float n = MathF.Abs(val) < 1e-6f ? 0f : val;
            string prefix = signed && n > 0f ? "+" : "";
            string sep = compact ? "" : " ";
            return prefix + FormatWithCommas(n, decimals) + sep + EnergyRateUnit;
        }

        public static string FormatTurnNote(float turnSpeed)
            => "(" + FormatMs(TurnSpeedToFlipMs(turnSpeed)) + ")";

        public static string FormatBrakeNote(float brake)
            => "(" + FormatMs(BrakeToDecel90Ms(brake)) + ")";
    }
}
