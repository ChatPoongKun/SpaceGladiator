using System;
using System.Globalization;

namespace SpaceGladiator.Core
{
    /// <summary>
    /// 1:1 port of src/core/units.lua unit conversion and display formatting helpers.
    /// </summary>
    public static class Units
    {
        public const float PxPerKm = 10f;
        public const float KmPerPx = 1f / PxPerKm;
        public const string DistanceUnit = "km";
        public const string SpeedUnit = "km/s";
        public const string HudSpeedUnit = "KM/S";
        public const string EnergyUnit = "GJ";
        public const string EnergyRateUnit = "GJ/s";
        public const string HudEnergyUnit = "GJ";

        public static float PxToKm(float px) => px * KmPerPx;
        public static float PxPerSecToKmPerSec(float pxPerSec) => pxPerSec * KmPerPx;

        public static string FormatNumber(double val, int? decimals = null)
        {
            double n = double.IsNaN(val) ? 0.0 : val;
            if (Math.Abs(n) < 1e-6) n = 0.0;

            if (decimals.HasValue && decimals.Value > 0)
            {
                return n.ToString("F" + decimals.Value, CultureInfo.InvariantCulture);
            }

            double rounded = Math.Floor(n + 0.5);
            if (Math.Abs(n - rounded) < 1e-6)
            {
                return ((long)rounded).ToString(CultureInfo.InvariantCulture);
            }

            return n.ToString("F1", CultureInfo.InvariantCulture);
        }

        public static string FormatKm(float px, int? decimals = null)
        {
            return FormatNumber(PxToKm(px), decimals) + " " + DistanceUnit;
        }

        public static string FormatKmPerSec(float pxPerSec, int? decimals = null)
        {
            return FormatNumber(PxPerSecToKmPerSec(pxPerSec), decimals) + " " + SpeedUnit;
        }

        public static double? TurnSpeedToFlipMs(double turnSpeed)
        {
            if (turnSpeed <= 0.0) return null;
            return (Math.PI / turnSpeed) * 1000.0;
        }

        public static double? BrakeToDecel90Ms(double brake)
        {
            if (brake <= 0.0) return null;
            return (Math.Log(10.0) / brake) * 1000.0;
        }

        public static string FormatMs(double? ms)
        {
            if (!ms.HasValue || ms.Value <= 0.0 || double.IsNaN(ms.Value) || double.IsInfinity(ms.Value))
                return "--";
            return string.Format(CultureInfo.InvariantCulture, "{0}ms", (long)Math.Floor(ms.Value + 0.5));
        }

        public static string FormatTurnRate(double turnSpeed, bool signed = false)
        {
            double v = Math.Abs(turnSpeed) < 1e-6 ? 0.0 : turnSpeed;
            string prefix = (signed && v > 0.0) ? "+" : "";
            return prefix + FormatNumber(v, 1) + " rad/s";
        }

        public static string FormatBrakeRate(double brake, bool signed = false)
        {
            double pct = brake * 100.0;
            if (Math.Abs(pct) < 1e-6) pct = 0.0;
            string prefix = (signed && pct > 0.0) ? "+" : "";
            return prefix + FormatNumber(pct) + " %/s";
        }

        public static string FormatWithCommas(double val, int? decimals = null)
        {
            double n = double.IsNaN(val) ? 0.0 : val;
            if (Math.Abs(n) < 1e-6) n = 0.0;

            bool neg = n < 0.0;
            double absN = Math.Abs(n);

            string baseStr;
            if (decimals.HasValue && decimals.Value <= 0)
            {
                baseStr = ((long)Math.Floor(absN + 0.5)).ToString(CultureInfo.InvariantCulture);
            }
            else if (decimals.HasValue && decimals.Value > 0)
            {
                baseStr = absN.ToString("F" + decimals.Value, CultureInfo.InvariantCulture);
            }
            else
            {
                baseStr = FormatNumber(absN);
            }

            int dotIdx = baseStr.IndexOf('.');
            string intPart = dotIdx >= 0 ? baseStr.Substring(0, dotIdx) : baseStr;
            string fracPart = dotIdx >= 0 ? baseStr.Substring(dotIdx) : "";

            if (long.TryParse(intPart, NumberStyles.Integer, CultureInfo.InvariantCulture, out long intVal))
            {
                intPart = intVal.ToString("#,##0", CultureInfo.InvariantCulture);
            }

            return (neg ? "-" : "") + intPart + fracPart;
        }

        public static string FormatEnergyNumber(double val, int? decimals = null)
        {
            return FormatWithCommas(val, decimals);
        }

        public static string FormatEnergy(double val, bool signed = false, bool compact = false, int? decimals = null)
        {
            double n = double.IsNaN(val) ? 0.0 : val;
            if (Math.Abs(n) < 1e-6) n = 0.0;
            string prefix = (signed && n > 0.0) ? "+" : "";
            string sep = compact ? "" : " ";
            return prefix + FormatWithCommas(n, decimals) + sep + EnergyUnit;
        }

        public static string FormatEnergyRate(double val, bool signed = false, bool compact = false, int? decimals = null)
        {
            double n = double.IsNaN(val) ? 0.0 : val;
            if (Math.Abs(n) < 1e-6) n = 0.0;
            string prefix = (signed && n > 0.0) ? "+" : "";
            string sep = compact ? "" : " ";
            return prefix + FormatWithCommas(n, decimals) + sep + EnergyRateUnit;
        }

        public static string FormatTurnNote(double turnSpeed)
        {
            return "(" + FormatMs(TurnSpeedToFlipMs(turnSpeed)) + ")";
        }

        public static string FormatBrakeNote(double brake)
        {
            return "(" + FormatMs(BrakeToDecel90Ms(brake)) + ")";
        }
    }
}
