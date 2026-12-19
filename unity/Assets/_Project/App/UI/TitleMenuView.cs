using System;
using System.Collections.Generic;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// 1:1 optical port of src/ui/title_screen.lua verified against love_01_title.png:
    /// DriftMenu.ttf two-tier tracked logo ("SPACE" 28pt/18px, "GLADIATOR" 72pt/10px) with real
    /// per-glyph positioning + 8-pass additive halo bloom, 64-dot orbital crown, 120-dot rotating
    /// left orbital quadrant, 4.8s horizon shimmer glint sweep, exact left structural frame coords,
    /// 7-vertex beveled active plate, and pure bottom-right 4-dot rail matching love_01_title.png.
    /// </summary>
    public sealed class TitleMenuView
    {
        public const string GameVersion = "v0.1.0";
        private const float MenuLeft = 62f;
        private const float MenuTop = 424f;
        private const float MenuWidth = 314f;
        private const float RowH = 35f;
        private const float RowGap = 4f;
        private const float TriW = 22f;
        private const float BevelStep = 5f;
        private const float BevelShelf = 22f;
        private const float BevelTopTip = 2.5f;
        private const float ShimmerPeriod = 4.8f;
        private const float ShimmerDuration = 0.85f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly VectorCanvasGraphic _alphaGfx;
        private readonly VectorCanvasGraphic _addGfx;
        private readonly RectTransform _parallaxLayer;
        private readonly List<Text> _topGlyphs = new List<Text>(8);
        private readonly List<Text> _heroCoreGlyphs = new List<Text>(12);
        private readonly List<Text> _heroShadowGlyphs = new List<Text>(12);
        private readonly List<Text> _heroGlowGlyphs = new List<Text>(48);
        private readonly Text _versionText;
        private readonly Button _chassisBtn;
        private readonly Button _replayBtn;
        private readonly Text[] _menuLabels = new Text[5];
        private readonly Button[] _menuButtons = new Button[5];

        private int _focusedIndex;
        private float _animTime;
        private float _indicatorY = MenuTop;
        private float _selectPulse;

        public event Action PlayClicked;
        public event Action ArmoryClicked;
        public event Action TechTreeClicked;
        public event Action SettingsClicked;
        public event Action ReplayClicked;
        public event Action ExitClicked;
        public event Action CycleChassisClicked;
        public event Action<string> SfxRequested;

        public TitleMenuView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "TitleMenuRoot", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            _parallaxLayer = UiTheme.CreatePanel(rootRt, "TitleParallaxLayer", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            _alphaGfx = UiTheme.CreateVectorLayer(_parallaxLayer, "TitleVectorAlpha", additive: false);
            _addGfx = UiTheme.CreateVectorLayer(_parallaxLayer, "TitleVectorAdditive", additive: true);
            _alphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _addGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // DriftMenu.ttf per-glyph tracked hero logo matching title_screen.lua (y=112 & y=152)
            Font logoFont = UiTheme.TitleLogoFont;
            BuildTrackedLogo(_parallaxLayer, "SPACE", logoFont, 28, 18f, 640f, 128f,
                new Color(0.86f, 0.95f, 1f, 0.96f), ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f),
                _topGlyphs, _heroShadowGlyphs, _heroGlowGlyphs, multiHalo: false);
            BuildTrackedLogo(_parallaxLayer, "GLADIATOR", logoFont, 72, 10f, 640f, 188f,
                ThemeTokens.IceWhite, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.22f),
                _heroCoreGlyphs, _heroShadowGlyphs, _heroGlowGlyphs, multiHalo: true);

            // Minimal bottom-left tracked version readout aligned with left frame baseY=674
            _versionText = CreateVirtText(_parallaxLayer, "VersionText", "v 0 . 1 . 0", 11, ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.72f),
                104f, 684f, 96f, 20f, TextAnchor.MiddleLeft);

            // Keep BtnChassis & BtnReplay objects created for contract compatibility, hidden visually to match love_01_title.png
            _chassisBtn = CreateVirtButton(_parallaxLayer, "BtnChassis", "", Color.clear, 960f, 646f, 260f, 22f, 11, TextAnchor.MiddleRight);
            _chassisBtn.onClick.AddListener(() => CycleChassisClicked?.Invoke());
            _chassisBtn.gameObject.SetActive(false);

            _replayBtn = CreateVirtButton(_parallaxLayer, "BtnReplay", "LAST REPLAY", Color.clear, 1076f, 616f, 144f, 24f, 10, TextAnchor.MiddleCenter);
            var replayCg = _replayBtn.gameObject.AddComponent<CanvasGroup>();
            replayCg.alpha = 0f;
            replayCg.blocksRaycasts = false;
            _replayBtn.onClick.AddListener(() => ReplayClicked?.Invoke());

            string[] rowNames = { "BtnPlay", "BtnArmory", "BtnTechTree", "BtnSettings", "BtnExit" };
            Action[] callbacks =
            {
                () => PlayClicked?.Invoke(),
                () => ArmoryClicked?.Invoke(),
                () => TechTreeClicked?.Invoke(),
                () => SettingsClicked?.Invoke(),
                () => ExitClicked?.Invoke()
            };

            for (int i = 0; i < 5; i++)
            {
                float y = MenuTop + i * (RowH + RowGap);
                int idx = i;
                Button btn = CreateVirtButton(_parallaxLayer, rowNames[i], "", new Color(0f, 0f, 0f, 0.005f),
                    MenuLeft, y, MenuWidth, RowH, 16, TextAnchor.MiddleLeft);
                var nav = btn.navigation;
                nav.mode = Navigation.Mode.None;
                btn.navigation = nav;
                btn.onClick.AddListener(() =>
                {
                    if (_focusedIndex != idx) _selectPulse = 1f;
                    _focusedIndex = idx;
                    SfxRequested?.Invoke("ui_click");
                    callbacks[idx]();
                });

                var hooks = UiTheme.AttachHooks(btn.gameObject);
                hooks.PointerEntered += () =>
                {
                    if (_focusedIndex != idx)
                    {
                        _focusedIndex = idx;
                        _selectPulse = 0.65f;
                        SfxRequested?.Invoke("ui_hover");
                        DrawVectorChrome();
                    }
                };

                Text txt = btn.GetComponentInChildren<Text>();
                var trt = txt.rectTransform;
                trt.offsetMin = new Vector2(70f, 0f);
                trt.offsetMax = new Vector2(-18f, 0f);
                _menuButtons[i] = btn;
                _menuLabels[i] = txt;
            }

            ApplyLocalizedTexts();
            DrawVectorChrome();
        }

        private static void BuildTrackedLogo(
            Transform parent, string word, Font font, int fontSize, float tracking,
            float cx, float cy, Color coreCol, Color glowCol,
            List<Text> coreOut, List<Text> shadowOut, List<Text> glowOut, bool multiHalo)
        {
            float[] widths = new float[word.Length];
            float totalW = 0f;
            float charEst = fontSize * 0.62f;
            for (int i = 0; i < word.Length; i++)
            {
                float w = MeasureCharWidth(font, word[i], fontSize, charEst);
                widths[i] = w;
                totalW += w + (i < word.Length - 1 ? tracking : 0f);
            }

            float cursor = cx - totalW * 0.5f;
            float boxH = fontSize * 1.35f;
            for (int i = 0; i < word.Length; i++)
            {
                float cw = widths[i];
                float gx = cursor + cw * 0.5f;
                string s = word[i].ToString();

                var sh = CreateLogoGlyph(parent, $"{word}_Sh_{i}", s, font, fontSize, ThemeTokens.WithAlpha(ThemeTokens.BgDeep, multiHalo ? 0.85f : 0.78f), gx, cy + (multiHalo ? 4f : 2f), cw + 12f, boxH);
                shadowOut.Add(sh);

                if (multiHalo)
                {
                    float[] off = { -2.4f, 2.4f, -1.1f, 1.1f };
                    for (int k = 0; k < off.Length; k++)
                    {
                        glowOut.Add(CreateLogoGlyph(parent, $"{word}_GlH_{i}_{k}", s, font, fontSize, glowCol, gx + off[k], cy, cw + 12f, boxH));
                        glowOut.Add(CreateLogoGlyph(parent, $"{word}_GlV_{i}_{k}", s, font, fontSize, glowCol, gx, cy + off[k], cw + 12f, boxH));
                    }
                }
                else
                {
                    glowOut.Add(CreateLogoGlyph(parent, $"{word}_Gl_{i}", s, font, fontSize, glowCol, gx, cy, cw + 12f, boxH));
                }

                coreOut.Add(CreateLogoGlyph(parent, $"{word}_Core_{i}", s, font, fontSize, coreCol, gx, cy, cw + 12f, boxH));
                cursor += cw + tracking;
            }
        }

        private static float MeasureCharWidth(Font font, char ch, int fontSize, float fallback)
        {
            if (font != null && font.GetCharacterInfo(ch, out CharacterInfo info, fontSize))
                return MathF.Max(fontSize * 0.25f, info.advance);
            return fallback;
        }

        private static Text CreateLogoGlyph(Transform parent, string name, string ch, Font font, int size, Color col, float vx, float vy, float w, float h)
        {
            Text t = CreateVirtText(parent, name, ch, size, col, vx, vy, w, h, TextAnchor.MiddleCenter);
            if (font != null) t.font = font;
            return t;
        }

        public void SetFocusedIndex(int index)
        {
            _focusedIndex = Mathf.Clamp(index, 0, 4);
            _indicatorY = MenuTop + _focusedIndex * (RowH + RowGap);
            _selectPulse = 0.65f;
            DrawVectorChrome();
        }

        public void TickInput()
        {
            if (!Root.activeSelf) return;
            Keyboard kb = Keyboard.current;
            if (kb == null) return;

            if (kb.upArrowKey.wasPressedThisFrame || kb.wKey.wasPressedThisFrame)
            {
                _focusedIndex = (_focusedIndex + 4) % 5;
                _selectPulse = 0.65f;
                SfxRequested?.Invoke("ui_hover");
                DrawVectorChrome();
            }
            else if (kb.downArrowKey.wasPressedThisFrame || kb.sKey.wasPressedThisFrame)
            {
                _focusedIndex = (_focusedIndex + 1) % 5;
                _selectPulse = 0.65f;
                SfxRequested?.Invoke("ui_hover");
                DrawVectorChrome();
            }
            else if (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame || kb.spaceKey.wasPressedThisFrame)
            {
                SfxRequested?.Invoke("ui_click");
                switch (_focusedIndex)
                {
                    case 0: PlayClicked?.Invoke(); break;
                    case 1: ArmoryClicked?.Invoke(); break;
                    case 2: TechTreeClicked?.Invoke(); break;
                    case 3: SettingsClicked?.Invoke(); break;
                    case 4: ExitClicked?.Invoke(); break;
                }
            }
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (visible) ApplyLocalizedTexts();
        }

        public void Refresh(SaveProfileData profile, string chassisDisplayName, bool hasReplay, float realDt = 0f, Vector2 normMouse = default)
        {
            float dt = MathF.Max(0f, realDt);
            _animTime += dt;
            float targetY = MenuTop + _focusedIndex * (RowH + RowGap);
            _indicatorY = dt > 0f ? ThemeTokens.ExpLerp(_indicatorY, targetY, 16f, dt) : targetY;
            _selectPulse = dt > 0f ? ThemeTokens.ExpLerp(_selectPulse, 0f, 6f, dt) : 0f;

            if (_parallaxLayer != null)
            {
                _parallaxLayer.anchoredPosition = new Vector2(
                    Mathf.Clamp(normMouse.x, -1f, 1f) * -2.6f,
                    Mathf.Clamp(normMouse.y, -1f, 1f) * 2.0f);
            }

            if (_replayBtn != null) _replayBtn.interactable = hasReplay;

            ApplyLocalizedTexts();
            DrawVectorChrome();
        }

        public void ApplyLocalizedTexts()
        {
            if (_loc == null)
            {
                SetMenuText(0, "LAUNCH"); SetMenuText(1, "ARMORY"); SetMenuText(2, "ANOMALY"); SetMenuText(3, "SETTINGS"); SetMenuText(4, "EXIT");
                return;
            }
            SetMenuText(0, _loc.Get("menu.title.play", _loc.Pick("LAUNCH", "출격")));
            SetMenuText(1, _loc.Get("menu.title.armory", _loc.Pick("ARMORY", "아머리")));
            SetMenuText(2, _loc.Get("menu.title.anomaly", _loc.Pick("ANOMALY", "어나멀리")));
            SetMenuText(3, _loc.Get("menu.title.settings", _loc.Pick("SETTINGS", "설정")));
            SetMenuText(4, _loc.Get("menu.title.exit", _loc.Pick("EXIT", "게임 종료")));
            UiTheme.ApplyLocaleFont(_loc, _versionText);
            UiTheme.ApplyLocaleFont(_loc, _menuLabels);
        }

        private void SetMenuText(int index, string text)
        {
            if (_menuLabels[index] != null) _menuLabels[index].text = text;
        }

        private void DrawVectorChrome()
        {
            _alphaGfx.ClearGeometry();
            _addGfx.ClearGeometry();

            float breathe = 0.88f + 0.12f * MathF.Sin(_animTime * 2.1f);
            float pulse = _selectPulse;

            // 1. Readability scrims (leftScrim 819px, topVignette 130px, bottomVignette 128px, elliptical titleHalo 486x138)
            _alphaGfx.AddGradientQuadH(0f, 0f, 819f, 720f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.78f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f));
            _alphaGfx.AddGradientQuadV(0f, 0f, 1280f, 130f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.48f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f));
            _alphaGfx.AddGradientQuadV(0f, 592f, 1280f, 128f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.82f));
            _alphaGfx.AddSoftEllipse(640f, 194f, 486f, 138f, ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.48f), 40);

            // 2. 64-dot orbital crown arc above logo
            float cx = 640f;
            float crownCy = 355f, crownR = 270f;
            float cMin = -116f * Mathf.Deg2Rad, cMax = -64f * Mathf.Deg2Rad, cSpan = cMax - cMin;
            float cStep = cSpan / 54f, cDrift = (_animTime * 0.06f) % (cStep * 10f);
            for (int i = -10; i < 64; i++)
            {
                float ang = cMin + i * cStep + cDrift;
                if (ang < cMin || ang > cMax) continue;
                float ef = Mathf.SmoothStep(0f, 1f, Mathf.Clamp01((ang - cMin) / (cSpan * 0.18f))) * (1f - Mathf.SmoothStep(0f, 1f, Mathf.Clamp01((ang - (cMax - cSpan * 0.18f)) / (cSpan * 0.18f))));
                bool maj = (i % 10) == 0;
                _alphaGfx.AddFilledCircle(cx + MathF.Cos(ang) * crownR, crownCy + MathF.Sin(ang) * crownR, maj ? 1.2f : 0.85f, 6,
                    ThemeTokens.WithAlpha(maj ? ThemeTokens.IceBright : ThemeTokens.RailLine, (maj ? 0.36f : 0.18f) * ef));
            }

            // 3. Upper "SPACE" symmetrical chamfered telemetry wings & inward micro-triangles
            float wingY = 128f, halfSpace = 128f;
            float lx0 = cx - halfSpace - 12f, lx1 = lx0 - 64f, lx2 = lx1 - 8f;
            float rx0 = cx + halfSpace + 12f, rx1 = rx0 + 64f, rx2 = rx1 + 8f;
            float wy2 = wingY + 8f;

            _alphaGfx.AddTriangle(cx - halfSpace - 6f, wingY - 4f, cx - halfSpace, wingY, cx - halfSpace - 6f, wingY + 4f,
                ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.88f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.88f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.88f));
            _alphaGfx.AddTriangle(cx + halfSpace + 6f, wingY - 4f, cx + halfSpace, wingY, cx + halfSpace + 6f, wingY + 4f,
                ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.88f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.88f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.88f));
            _addGfx.AddSoftEllipse(cx - halfSpace - 3f, wingY, 9f, 7f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.44f), 14);
            _addGfx.AddSoftEllipse(cx + halfSpace + 3f, wingY, 9f, 7f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.44f), 14);

            Color rail = ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.34f);
            _alphaGfx.AddLine(lx0, wingY, lx1, wingY, 1f, rail); _alphaGfx.AddLine(lx1, wingY, lx2, wy2, 1f, rail);
            _alphaGfx.AddLine(rx0, wingY, rx1, wingY, 1f, rail); _alphaGfx.AddLine(rx1, wingY, rx2, wy2, 1f, rail);
            _alphaGfx.AddGradientQuadH(lx2 - 52f, wy2 - 0.5f, 52f, 1f, Color.clear, rail);
            _alphaGfx.AddGradientQuadH(rx2, wy2 - 0.5f, 52f, 1f, rail, Color.clear);
            _alphaGfx.AddFilledCircle(lx0, wingY, 1.4f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));
            _alphaGfx.AddFilledCircle(rx0, wingY, 1.4f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));

            // 4. Chamfered telemetry horizon rule at y=252 + anamorphic flare + 4.8s periodic shimmer glint
            float ruleY = 252f, ruleW = 540f, centerHalf = ruleW * 0.27f, halfW = ruleW * 0.5f, shoulderY = ruleY - 6f;
            float lStepX = cx - centerHalf, lOutX = lStepX - 8f, lEndX = cx - halfW;
            float rStepX = cx + centerHalf, rOutX = rStepX + 8f, rEndX = cx + halfW;

            _alphaGfx.AddLine(lStepX, ruleY, lOutX, shoulderY, 1f, rail);
            _alphaGfx.AddLine(lOutX, shoulderY, lEndX + 42f, shoulderY, 1f, rail);
            _alphaGfx.AddLine(rStepX, ruleY, rOutX, shoulderY, 1f, rail);
            _alphaGfx.AddLine(rOutX, shoulderY, rEndX - 42f, shoulderY, 1f, rail);
            _alphaGfx.AddGradientQuadH(lEndX, shoulderY - 0.5f, 48f, 1f, Color.clear, rail);
            _alphaGfx.AddGradientQuadH(rEndX - 48f, shoulderY - 0.5f, 48f, 1f, rail, Color.clear);

            Color accentBar = new Color(0.36f, 0.48f, 0.60f, 0.34f);
            for (int i = 0; i < 3; i++)
            {
                float lx = lOutX - 18f - i * 8.5f, rx = rOutX + 18f + i * 8.5f, sy = shoulderY + 4f;
                _alphaGfx.AddQuadColors(lx, sy, lx - 4.5f, sy, lx - 10f, sy + 5.5f, lx - 5.5f, sy + 5.5f, accentBar, accentBar, accentBar, accentBar);
                _alphaGfx.AddQuadColors(rx, sy, rx + 4.5f, sy, rx + 10f, sy + 5.5f, rx + 5.5f, sy + 5.5f, accentBar, accentBar, accentBar, accentBar);
            }
            _addGfx.AddFeatheredBeamH(cx - ruleW * 0.59f, ruleY, ruleW * 1.18f, 17f, 0.5f, ThemeTokens.IceDeep, 0.60f * breathe);
            _addGfx.AddFeatheredBeamH(cx - ruleW * 0.51f, ruleY, ruleW * 1.02f, 5.5f, 0.5f, ThemeTokens.IceGlow, 0.78f * breathe);
            _addGfx.AddFeatheredBeamH(cx - ruleW * 0.47f, ruleY, ruleW * 0.94f, 1.4f, 0.5f, ThemeTokens.IceWhite, 0.94f);
            _addGfx.AddAnamorphicFlare(cx, ruleY, 26f, 14f, 0.58f * breathe, 8f, 4.5f, 0.94f, 92f, 3.6f, 0.42f, 3.2f, 20f, 0.56f, ThemeTokens.IceGlow);
            _alphaGfx.AddFilledCircle(lStepX, ruleY, 1.5f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));
            _alphaGfx.AddFilledCircle(rStepX, ruleY, 1.5f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));

            float shPhase = (_animTime % ShimmerPeriod) / ShimmerDuration;
            if (shPhase >= 0f && shPhase <= 1f)
            {
                float swP = 1f - MathF.Pow(1f - shPhase, 3f);
                float gx = (cx - centerHalf) + (centerHalf * 2f) * swP;
                float sf = MathF.Sin(shPhase * MathF.PI);
                _addGfx.AddFeatheredBeamH(gx - 60f, ruleY, 120f, 3f, 0.5f, ThemeTokens.IceWhite, 0.82f * sf);
                _addGfx.AddSoftEllipse(gx, ruleY, 6f, 3.5f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.75f * sf), 12);
            }

            // 5. Rotating 120-dot left orbital quadrant ((60, 484), R=166)
            const float arcCx = MenuLeft - 2f, arcCy = MenuTop + 60f, arcR = 166f;
            float rot = _animTime * 0.16f;
            for (int i = 0; i < 120; i++)
            {
                float ang = ((i / 120f) * MathF.PI * 2f + rot + MathF.PI) % (MathF.PI * 2f) - MathF.PI;
                if (ang < -MathF.PI * 0.50f || ang > MathF.PI * 0.45f) continue;
                float ef = Mathf.SmoothStep(0f, 1f, Mathf.Clamp01((ang + MathF.PI * 0.50f) / (MathF.PI * 0.08f))) *
                           (1f - Mathf.SmoothStep(0f, 1f, Mathf.Clamp01((ang - MathF.PI * 0.34f) / (MathF.PI * 0.11f))));
                float cs = MathF.Cos(ang), sn = MathF.Sin(ang);
                if (i % 30 == 0)
                    _alphaGfx.AddLine(arcCx + cs * (arcR - 3.5f), arcCy + sn * (arcR - 3.5f), arcCx + cs * (arcR + 1.5f), arcCy + sn * (arcR + 1.5f), 1f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.36f * ef));
                bool maj = (i % 10) == 0;
                _alphaGfx.AddFilledCircle(arcCx + cs * arcR, arcCy + sn * arcR, maj ? 1.35f : 0.9f, 6,
                    ThemeTokens.WithAlpha(maj ? ThemeTokens.IceBright : ThemeTokens.RailLine, (maj ? 0.48f : 0.24f) * ef));
            }
            _alphaGfx.AddFilledCircle(MenuLeft, arcCy - arcR, 1.35f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.55f));

            // 6. Exact Left Structural Frame (outerX=24, farX=14, shelfY=662, baseY=674, splitX=192)
            const float farX = MenuLeft - 48f;   // 14
            const float outerX = MenuLeft - 38f; // 24
            const float spineX = MenuLeft;       // 62
            const float shelfY = 720f - 58f;     // 662
            const float nodeY = shelfY - 16f;    // 646
            const float baseY = shelfY + 12f;    // 674
            const float splitX = spineX + 130f;  // 192
            Color spineCol = ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.30f);

            _alphaGfx.AddLine(farX, 0f, farX, 720f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.11f));
            _alphaGfx.AddLine(outerX, 0f, outerX, MenuTop - 120f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.22f));
            _alphaGfx.AddLine(outerX, MenuTop - 120f, spineX, MenuTop - 82f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.22f));
            _alphaGfx.AddGradientQuadV(spineX - 0.5f, 103f, 1f, MenuTop - 103f, Color.clear, spineCol);
            _alphaGfx.AddLine(spineX, MenuTop, spineX, shelfY, 1f, spineCol);
            _alphaGfx.AddLine(outerX, nodeY - 38f, spineX, nodeY, 1f, spineCol);
            _alphaGfx.AddLine(spineX, nodeY, spineX + 16f, shelfY, 1f, spineCol);
            _addGfx.AddAnamorphicFlare(spineX, nodeY, 7f, 7f, 0.58f, 3f, 3f, 0.78f, 0f, 0f, 0f, 0f, 0f, 0f, ThemeTokens.IceGlow);
            _alphaGfx.AddFilledCircle(spineX, nodeY, 2f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));

            _alphaGfx.AddLine(spineX + 16f, shelfY, splitX, shelfY, 1f, spineCol);
            _alphaGfx.AddGradientQuadH(splitX, shelfY - 0.5f, 270f, 1f, spineCol, Color.clear);
            _alphaGfx.AddLine(splitX, shelfY, splitX + 12f, baseY, 1f, spineCol);
            _alphaGfx.AddLine(splitX + 12f, baseY, 1146f, baseY, 1f, spineCol);
            _alphaGfx.AddLine(1146f, baseY, 1154f, baseY - 8f, 1f, spineCol);
            _alphaGfx.AddLine(1154f, baseY - 8f, 1280f, baseY - 8f, 1f, spineCol);
            _alphaGfx.AddFilledCircle(splitX, shelfY, 1.4f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.86f));

            for (int i = 0; i < 3; i++)
            {
                float bx = spineX + 82f + i * 14f, by = baseY + 5f;
                _alphaGfx.AddQuadColors(bx, by, bx + 7.5f, by, bx + 17f, by + 9.5f, bx + 9.5f, by + 9.5f,
                    new Color(0.36f, 0.48f, 0.60f, 0.38f), new Color(0.36f, 0.48f, 0.60f, 0.38f),
                    new Color(0.36f, 0.48f, 0.60f, 0.38f), new Color(0.36f, 0.48f, 0.60f, 0.38f));
            }
            float[] dotXs = { 1192f, 1212f, 1232f, 1252f };
            _addGfx.AddSoftEllipse(dotXs[0], baseY + 9f, 5f, 5f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f), 10);
            _alphaGfx.AddFilledCircle(dotXs[0], baseY + 9f, 2f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.62f));
            for (int i = 1; i < 4; i++) _alphaGfx.AddFilledCircle(dotXs[i], baseY + 9f, 1.3f, 8, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.24f));

            // 7. Top divider above row 1 + row dividers damped near active plate + spine pip halos
            float topDivY = MenuTop - RowGap * 0.5f;
            float topDamp = (_focusedIndex == 0) ? 0.25f : 1f;
            _alphaGfx.AddGradientQuadH(spineX + 1f, topDivY, MenuWidth - 22f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.32f * topDamp), Color.clear);
            _addGfx.AddSoftEllipse(spineX, topDivY, 4.5f, 4.5f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f * topDamp), 10);
            _alphaGfx.AddFilledCircle(spineX, topDivY, 1.25f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.80f));

            for (int i = 0; i < 5; i++)
            {
                float divY = MenuTop + (i + 1) * RowH + i * RowGap + RowGap * 0.5f;
                float scale = i == 4 ? 0.62f : 1.0f;
                float damp = (i == _focusedIndex || i + 1 == _focusedIndex) ? 0.28f : 1f;
                _alphaGfx.AddGradientQuadH(spineX + 1f, divY, (MenuWidth - 22f) * scale, 1f,
                    ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.32f * damp), Color.clear);
                if (i < 4)
                {
                    _addGfx.AddSoftEllipse(spineX, divY, 4.5f, 4.5f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.32f * damp), 10);
                    _alphaGfx.AddFilledCircle(spineX, divY, 1.25f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.80f));
                }
            }

            // 8. 7-vertex stepped-notch beveled active plate + 4-pass glow + starburst + 460px plume
            {
                float bx = spineX, by = _indicatorY, bw = MenuWidth, bh = RowH;
                float slash = bh - (BevelTopTip + BevelStep);
                float xBevelBottom = bx + bw - slash;
                float xNotchRight = xBevelBottom - BevelShelf;
                float xNotchLeft = xNotchRight - BevelStep;
                float yShelf = by + bh - BevelStep;
                Vector2[] platePoly =
                {
                    new Vector2(bx, by), new Vector2(bx + bw, by), new Vector2(bx + bw, by + BevelTopTip),
                    new Vector2(xBevelBottom, yShelf), new Vector2(xNotchRight, yShelf), new Vector2(xNotchLeft, by + bh), new Vector2(bx, by + bh)
                };
                _alphaGfx.AddPolygonFilled(platePoly, new Color(0.032f, 0.068f, 0.122f, 0.86f));
                _addGfx.AddGradientQuadH(bx, by, 90f, bh, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.22f), Color.clear);
                _addGfx.AddPolygonOutline(platePoly, 5.5f, ThemeTokens.WithAlpha(ThemeTokens.IceDeep, 0.28f * breathe + 0.18f * pulse));
                _addGfx.AddPolygonOutline(platePoly, 2.6f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.44f * breathe + 0.24f * pulse));
                _alphaGfx.AddPolygonOutline(platePoly, 1.3f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.94f));
                _addGfx.AddLine(bx, by, bx + bw, by, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.65f));
                _addGfx.AddLine(bx + bw, by + BevelTopTip, xBevelBottom, yShelf, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.56f));
                _alphaGfx.AddTriangle(bx, by, bx + TriW, by + bh * 0.5f, bx, by + bh,
                    ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.98f), new Color(0.58f, 0.78f, 0.94f, 0.88f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.98f));
                _addGfx.AddAnamorphicFlare(bx, by + bh * 0.5f, 36f, 42f, 0.46f * breathe + 0.18f * pulse, 7.5f, 9.5f, 0.92f, 38f, 3.8f, 0.58f, 4.8f, 62f, 0.80f, ThemeTokens.IceGlow);

                float tipX = bx + bw, tipY = by + 1.5f;
                _addGfx.AddFeatheredBeamH(tipX - 92f, tipY, 460f, 23f, 0.20f, ThemeTokens.IceDeep, 0.80f * breathe + 0.22f * pulse);
                _addGfx.AddFeatheredBeamH(tipX - 80f, tipY, 400f, 9f, 0.20f, ThemeTokens.IceGlow, 0.86f * breathe + 0.20f * pulse);
                _addGfx.AddFeatheredBeamH(tipX - 68f, tipY, 340f, 2.3f, 0.20f, ThemeTokens.IceWhite, 0.95f);
                _addGfx.AddAnamorphicFlare(tipX, tipY, 26f, 18f, 0.62f * breathe, 7.5f, 6f, 0.94f, 48f, 3f, 0.55f, 4f, 24f, 0.64f, ThemeTokens.IceGlow);
            }

            // 9. Bent-tick icons + label colors
            for (int i = 0; i < 5; i++)
            {
                bool active = i == _focusedIndex;
                float y = MenuTop + i * (RowH + RowGap), cy = y + RowH * 0.5f, ix = spineX + 36f;
                Color ic = active ? ThemeTokens.IceWhite : ThemeTokens.WithAlpha(ThemeTokens.IdleIcon, 0.72f);
                _alphaGfx.AddLine(ix, cy - 4.5f, ix + 3.5f, cy - 4.5f, active ? 1.8f : 1.3f, ic);
                _alphaGfx.AddLine(ix + 3.5f, cy - 4.5f, ix + 11.5f, cy + 4.5f, active ? 1.8f : 1.3f, ic);
                _alphaGfx.AddLine(ix + 11.5f, cy + 4.5f, ix + 20f, cy + 4.5f, active ? 1.8f : 1.3f, ic);
                if (_menuLabels[i] != null)
                    _menuLabels[i].color = active ? ThemeTokens.IceWhite : ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.74f);
            }

            _alphaGfx.Commit();
            _addGfx.Commit();
        }

        private static Text CreateVirtText(Transform parent, string name, string content, int fontSize, Color col, float vx, float vy, float w, float h, TextAnchor align)
        {
            return UiTheme.CreateText(parent, name, content, fontSize, col, align,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2((vx - 640f) - w * 0.5f, (360f - vy) - h * 0.5f),
                new Vector2((vx - 640f) + w * 0.5f, (360f - vy) + h * 0.5f));
        }

        private static Button CreateVirtButton(Transform parent, string name, string label, Color bg, float vx, float vy, float w, float h, int fontSize, TextAnchor align)
        {
            Button btn = UiTheme.CreateButton(parent, name, label, bg,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2(vx - 640f, (360f - vy) - h),
                new Vector2((vx - 640f) + w, 360f - vy), fontSize);
            Text txt = btn.GetComponentInChildren<Text>();
            if (txt != null) txt.alignment = align;
            return btn;
        }
    }
}
