using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    public enum DisplayWindowMode
    {
        Windowed = 0,
        Borderless = 1,
        Fullscreen = 2
    }

    public readonly struct ResolutionPreset
    {
        public readonly int Width;
        public readonly int Height;
        public readonly string Aspect;

        public ResolutionPreset(int width, int height, string aspect)
        {
            Width = width;
            Height = height;
            Aspect = aspect;
        }

        public override string ToString() => $"{Width}x{Height} ({Aspect})";
    }

    /// <summary>
    /// Resolution-independent 16:9 (1280x720) display mode & resolution settings
    /// matching src/core/display.lua.
    /// </summary>
    public sealed class DisplaySettingsState
    {
        public const int VirtualWidth = 1280;
        public const int VirtualHeight = 720;
        public const int MinWindowWidth = 800;
        public const int MinWindowHeight = 450;
        public const string SettingsFileName = "display_settings.txt";

        public DisplayWindowMode Mode { get; private set; } = DisplayWindowMode.Borderless;
        public int SelectedWidth { get; private set; } = VirtualWidth;
        public int SelectedHeight { get; private set; } = VirtualHeight;

        public event Action Changed;

        public static IReadOnlyList<ResolutionPreset> GetPresetResolutions()
        {
            return new[]
            {
                new ResolutionPreset(800, 600, "4:3"),
                new ResolutionPreset(1024, 768, "4:3"),
                new ResolutionPreset(1280, 720, "16:9"),
                new ResolutionPreset(1280, 800, "16:10"),
                new ResolutionPreset(1366, 768, "16:9"),
                new ResolutionPreset(1600, 900, "16:9"),
                new ResolutionPreset(1920, 1080, "16:9"),
                new ResolutionPreset(1920, 1200, "16:10"),
                new ResolutionPreset(2560, 1080, "21:9"),
                new ResolutionPreset(2560, 1440, "16:9"),
                new ResolutionPreset(3440, 1440, "21:9"),
                new ResolutionPreset(3840, 2160, "16:9")
            };
        }

        public void SetMode(DisplayWindowMode mode)
        {
            if (Mode == mode) return;
            Mode = mode;
            Changed?.Invoke();
        }

        public void CycleMode(int dir = 1)
        {
            int count = 3;
            int next = (((int)Mode + (dir < 0 ? -1 : 1)) % count + count) % count;
            SetMode((DisplayWindowMode)next);
        }

        public void SetResolution(int width, int height)
        {
            int w = Math.Max(MinWindowWidth, width);
            int h = Math.Max(MinWindowHeight, height);
            if (SelectedWidth == w && SelectedHeight == h) return;
            SelectedWidth = w;
            SelectedHeight = h;
            Changed?.Invoke();
        }

        public void CycleResolution(int dir = 1)
        {
            IReadOnlyList<ResolutionPreset> presets = GetPresetResolutions();
            int curIdx = 2; // 1280x720 default
            for (int i = 0; i < presets.Count; i++)
            {
                if (presets[i].Width == SelectedWidth && presets[i].Height == SelectedHeight)
                {
                    curIdx = i;
                    break;
                }
            }
            int nextIdx = ((curIdx + (dir < 0 ? -1 : 1)) % presets.Count + presets.Count) % presets.Count;
            SetResolution(presets[nextIdx].Width, presets[nextIdx].Height);
        }

        public void ApplyToScreen()
        {
            FullScreenMode fsm = Mode switch
            {
                DisplayWindowMode.Fullscreen => FullScreenMode.ExclusiveFullScreen,
                DisplayWindowMode.Borderless => FullScreenMode.FullScreenWindow,
                _ => FullScreenMode.Windowed
            };

            if (Mode == DisplayWindowMode.Borderless)
            {
                Resolution native = Screen.currentResolution;
                int w = native.width > 0 ? native.width : SelectedWidth;
                int h = native.height > 0 ? native.height : SelectedHeight;
                Screen.SetResolution(w, h, fsm);
            }
            else
            {
                Screen.SetResolution(SelectedWidth, SelectedHeight, fsm);
            }
        }

        public static string FormatAspect(int w, int h)
        {
            if (w <= 0 || h <= 0) return "16:9";
            float ratio = w / (float)h;
            if (MathF.Abs(ratio - 16f / 9f) < 0.02f) return "16:9";
            if (MathF.Abs(ratio - 16f / 10f) < 0.02f) return "16:10";
            if (MathF.Abs(ratio - 4f / 3f) < 0.02f) return "4:3";
            if (MathF.Abs(ratio - 21f / 9f) < 0.06f) return "21:9";
            if (MathF.Abs(ratio - 32f / 9f) < 0.06f) return "32:9";
            int d = Gcd(w, h);
            return $"{w / d}:{h / d}";
        }

        public string Serialize()
        {
            string modeStr = Mode.ToString().ToLowerInvariant();
            return $"mode={modeStr}\nwidth={SelectedWidth}\nheight={SelectedHeight}\n";
        }

        public bool TryParseAndApply(string content)
        {
            if (string.IsNullOrWhiteSpace(content)) return false;
            bool foundAny = false;
            DisplayWindowMode nextMode = Mode;
            int nextW = SelectedWidth;
            int nextH = SelectedHeight;

            string[] lines = content.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            for (int i = 0; i < lines.Length; i++)
            {
                int eq = lines[i].IndexOf('=');
                if (eq <= 0) continue;
                string k = lines[i].Substring(0, eq).Trim().ToLowerInvariant();
                string v = lines[i].Substring(eq + 1).Trim();
                if (k == "mode")
                {
                    if (string.Equals(v, "windowed", StringComparison.OrdinalIgnoreCase)) { nextMode = DisplayWindowMode.Windowed; foundAny = true; }
                    else if (string.Equals(v, "borderless", StringComparison.OrdinalIgnoreCase)) { nextMode = DisplayWindowMode.Borderless; foundAny = true; }
                    else if (string.Equals(v, "fullscreen", StringComparison.OrdinalIgnoreCase)) { nextMode = DisplayWindowMode.Fullscreen; foundAny = true; }
                }
                else if (k == "width" && int.TryParse(v, NumberStyles.Integer, CultureInfo.InvariantCulture, out int pw))
                {
                    nextW = Math.Max(MinWindowWidth, pw);
                    foundAny = true;
                }
                else if (k == "height" && int.TryParse(v, NumberStyles.Integer, CultureInfo.InvariantCulture, out int ph))
                {
                    nextH = Math.Max(MinWindowHeight, ph);
                    foundAny = true;
                }
            }

            if (!foundAny) return false;
            Mode = nextMode;
            SelectedWidth = nextW;
            SelectedHeight = nextH;
            Changed?.Invoke();
            return true;
        }

        public bool SaveToFile(string path = null)
        {
            string target = string.IsNullOrEmpty(path) ? Path.Combine(Application.persistentDataPath, SettingsFileName) : path;
            try
            {
                string dir = Path.GetDirectoryName(target);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                File.WriteAllText(target, Serialize());
                return true;
            }
            catch { return false; }
        }

        public bool LoadFromFile(string path = null)
        {
            string target = string.IsNullOrEmpty(path) ? Path.Combine(Application.persistentDataPath, SettingsFileName) : path;
            try
            {
                if (!File.Exists(target)) return false;
                return TryParseAndApply(File.ReadAllText(target));
            }
            catch { return false; }
        }

        private static int Gcd(int a, int b)
        {
            a = Math.Abs(a);
            b = Math.Abs(b);
            while (b != 0)
            {
                int t = a % b;
                a = b;
                b = t;
            }
            return Math.Max(1, a);
        }
    }

    /// <summary>
    /// Enforces a centered 16:9 viewport rect on the attached Camera so non-16:9 windows
    /// receive crisp black pillarbox/letterbox bars matching Display.viewportRect().
    /// </summary>
    [RequireComponent(typeof(Camera))]
    public sealed class ViewportLetterboxController : MonoBehaviour
    {
        public const float TargetAspect = 16f / 9f;
        private Camera _cam;
        private Camera _clearCam;
        private int _lastW = -1;
        private int _lastH = -1;

        public Rect CurrentViewportRect { get; private set; } = new Rect(0f, 0f, 1f, 1f);

        private void Awake()
        {
            _cam = GetComponent<Camera>();
            UpdateViewport();
        }

        private void LateUpdate()
        {
            if (Screen.width != _lastW || Screen.height != _lastH)
            {
                UpdateViewport();
            }
        }

        public void UpdateViewport()
        {
            if (_cam == null) _cam = GetComponent<Camera>();
            _lastW = Screen.width;
            _lastH = Screen.height;
            if (_lastW <= 0 || _lastH <= 0) return;

            CurrentViewportRect = ComputeNormalizedRect(_lastW, _lastH);
            if (_cam != null)
            {
                _cam.rect = CurrentViewportRect;
            }

            bool hasBars = CurrentViewportRect.width < 0.999f || CurrentViewportRect.height < 0.999f;
            if (hasBars)
            {
                if (_clearCam == null)
                {
                    var go = new GameObject("SG_LetterboxClearCam");
                    go.transform.SetParent(transform, false);
                    _clearCam = go.AddComponent<Camera>();
                    _clearCam.cullingMask = 0;
                    _clearCam.clearFlags = CameraClearFlags.SolidColor;
                    _clearCam.backgroundColor = Color.black;
                    _clearCam.depth = -100f;
                    _clearCam.allowHDR = false;
                    _clearCam.allowMSAA = false;
                }
                _clearCam.enabled = true;
            }
            else if (_clearCam != null)
            {
                _clearCam.enabled = false;
            }
        }

        public static Rect ComputeNormalizedRect(int screenW, int screenH)
        {
            if (screenW <= 0 || screenH <= 0) return new Rect(0f, 0f, 1f, 1f);
            float windowAspect = screenW / (float)screenH;
            if (MathF.Abs(windowAspect - TargetAspect) < 0.002f)
            {
                return new Rect(0f, 0f, 1f, 1f);
            }
            if (windowAspect > TargetAspect)
            {
                float w = TargetAspect / windowAspect;
                return new Rect((1f - w) * 0.5f, 0f, w, 1f);
            }
            float h = windowAspect / TargetAspect;
            return new Rect(0f, (1f - h) * 0.5f, 1f, h);
        }
    }
}
