using System;
using SpaceGladiator.Core;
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
    /// two-tier tracked logo ("S P A C E" / "GLADIATOR") with symmetrical chamfered telemetry wings,
    /// anamorphic horizon rule & starburst, full-height seamless left spine & bottom bar ("v0.1.0 ///"),
    /// 7-vertex stepped-notch beveled active menu plate with 4-pass additive glow, glowing triangle cursor,
    /// left starburst flare, 460px top-right optical light beam plume, and bent-tick icons.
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

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly VectorCanvasGraphic _alphaGfx;
        private readonly VectorCanvasGraphic _addGfx;
        private readonly RectTransform _parallaxLayer;
        private readonly Text _topWordmark;
        private readonly Text _heroWordmark;
        private readonly Text _heroGlow;
        private readonly Text _heroShadow;
        private readonly Text _versionText;
        private readonly Text _chassisLabel;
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

            // Two-tier centered hero wordmark matching love_01_title.png (y=112 & y=152)
            _topWordmark = CreateVirtText(_parallaxLayer, "TitleTop", "S  P  A  C  E", 20, new Color(0.86f, 0.95f, 1.00f, 0.96f),
                640f, 128f, 420f, 34f, TextAnchor.MiddleCenter);

            _heroShadow = CreateVirtText(_parallaxLayer, "HeroShadow", "G L A D I A T O R", 62, ThemeTokens.WithAlpha(ThemeTokens.BgDeep, 0.82f),
                640f, 198f, 920f, 84f, TextAnchor.MiddleCenter);
            _heroGlow = CreateVirtText(_parallaxLayer, "HeroGlow", "G L A D I A T O R", 62, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f),
                640f, 194f, 920f, 84f, TextAnchor.MiddleCenter);
            _heroWordmark = CreateVirtText(_parallaxLayer, "HeroTitle", "G L A D I A T O R", 62, ThemeTokens.IceWhite,
                640f, 194f, 920f, 84f, TextAnchor.MiddleCenter);

            // Minimal bottom-left tracked version readout
            _versionText = CreateVirtText(_parallaxLayer, "VersionText", "v 0 . 1 . 0", 11, ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.72f),
                104f, 699f, 96f, 20f, TextAnchor.MiddleLeft);

            // Subtle chassis indicator tucked cleanly above bottom-right telemetry shelf (keeps left spine pure like love_01_title.png)
            var chassisBtn = CreateVirtButton(_parallaxLayer, "BtnChassis", "", Color.clear,
                960f, 646f, 260f, 22f, 11, TextAnchor.MiddleRight);
            _chassisLabel = chassisBtn.GetComponentInChildren<Text>();
            _chassisLabel.color = ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.65f);
            chassisBtn.onClick.AddListener(() => CycleChassisClicked?.Invoke());

            // Optional Replay shortcut pill (only shown when a recording exists)
            _replayBtn = CreateVirtButton(_parallaxLayer, "BtnReplay", "LAST REPLAY", new Color(0.04f, 0.08f, 0.14f, 0.55f),
                1076f, 616f, 144f, 24f, 10, TextAnchor.MiddleCenter);
            _replayBtn.GetComponentInChildren<Text>().color = ThemeTokens.IceBright;
            _replayBtn.onClick.AddListener(() => ReplayClicked?.Invoke());
            _replayBtn.gameObject.SetActive(false);

            // 5 LÖVE2D menu rows: LAUNCH, ARMORY, ANOMALY, SETTINGS, EXIT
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
                Vector2 shift = new Vector2(
                    Mathf.Clamp(normMouse.x, -1f, 1f) * -2.6f,
                    Mathf.Clamp(normMouse.y, -1f, 1f) * 2.0f);
                _parallaxLayer.anchoredPosition = shift;
            }

            if (_chassisLabel != null)
            {
                string gp = profile != null ? $"GP {profile.GladiatorPoints}  ·  " : "";
                _chassisLabel.text = $"{gp}{(chassisDisplayName ?? "STRIKER MK-I").ToUpperInvariant()}";
            }
            if (_replayBtn != null)
            {
                _replayBtn.gameObject.SetActive(hasReplay);
                _replayBtn.interactable = hasReplay;
            }

            ApplyLocalizedTexts();
            DrawVectorChrome();
        }

        public void ApplyLocalizedTexts()
        {
            if (_loc == null)
            {
                SetMenuText(0, "LAUNCH");
                SetMenuText(1, "ARMORY");
                SetMenuText(2, "ANOMALY");
                SetMenuText(3, "SETTINGS");
                SetMenuText(4, "EXIT");
                return;
            }

            SetMenuText(0, _loc.Get("menu.title.play", _loc.Pick("LAUNCH", "출격")));
            SetMenuText(1, _loc.Get("menu.title.armory", _loc.Pick("ARMORY", "아머리")));
            SetMenuText(2, _loc.Get("menu.title.anomaly", _loc.Pick("ANOMALY", "어나멀리")));
            SetMenuText(3, _loc.Get("menu.title.settings", _loc.Pick("SETTINGS", "설정")));
            SetMenuText(4, _loc.Get("menu.title.exit", _loc.Pick("EXIT", "게임 종료")));
            UiTheme.ApplyLocaleFont(_loc, _topWordmark, _heroWordmark, _heroGlow, _heroShadow, _versionText, _chassisLabel);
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

            // 1. Atmospheric left-to-right readability scrim (keeps ringed planet & live ship bright)
            _alphaGfx.AddGradientQuadH(0f, 0f, 440f, 720f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.72f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f));
            _alphaGfx.AddGradientQuadV(0f, 0f, 1280f, 110f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.56f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f));

            // 2. Hero logo upper "SPACE" symmetrical chamfered telemetry wings & inward micro-triangles
            float cx = 640f;
            float wingY = 128f;
            float halfSpace = 94f;
            float lx0 = cx - halfSpace - 12f;
            float lx1 = lx0 - 64f;
            float lx2 = lx1 - 8f;
            float rx0 = cx + halfSpace + 12f;
            float rx1 = rx0 + 64f;
            float rx2 = rx1 + 8f;
            float wy2 = wingY + 8f;

            _alphaGfx.AddTriangle(cx - halfSpace - 6f, wingY - 4f, cx - halfSpace, wingY, cx - halfSpace - 6f, wingY + 4f,
                ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));
            _alphaGfx.AddTriangle(cx + halfSpace + 6f, wingY - 4f, cx + halfSpace, wingY, cx + halfSpace + 6f, wingY + 4f,
                ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f), ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));
            _addGfx.AddSoftEllipse(cx - halfSpace - 3f, wingY, 10f, 7f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.44f), 14);
            _addGfx.AddSoftEllipse(cx + halfSpace + 3f, wingY, 10f, 7f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.44f), 14);

            Color rail = ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.36f);
            _alphaGfx.AddLine(lx0, wingY, lx1, wingY, 1f, rail);
            _alphaGfx.AddLine(lx1, wingY, lx2, wy2, 1f, rail);
            _alphaGfx.AddLine(rx0, wingY, rx1, wingY, 1f, rail);
            _alphaGfx.AddLine(rx1, wingY, rx2, wy2, 1f, rail);
            _alphaGfx.AddGradientQuadH(lx2 - 52f, wy2 - 0.5f, 52f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f), rail);
            _alphaGfx.AddGradientQuadH(rx2, wy2 - 0.5f, 52f, 1f, rail, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f));
            _alphaGfx.AddFilledCircle(lx0, wingY, 1.5f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));
            _alphaGfx.AddFilledCircle(rx0, wingY, 1.5f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));

            // 3. Signature chamfered telemetry horizon rule at y=252 + anamorphic plume & slanted ticks
            float ruleY = 252f;
            float ruleW = 540f;
            float centerHalf = ruleW * 0.27f;
            float halfW = ruleW * 0.5f;
            float shoulderY = ruleY - 6f;
            float lStepX = cx - centerHalf;
            float lOutX = lStepX - 8f;
            float lEndX = cx - halfW;
            float rStepX = cx + centerHalf;
            float rOutX = rStepX + 8f;
            float rEndX = cx + halfW;

            _alphaGfx.AddLine(lStepX, ruleY, lOutX, shoulderY, 1f, rail);
            _alphaGfx.AddLine(lOutX, shoulderY, lEndX + 42f, shoulderY, 1f, rail);
            _alphaGfx.AddLine(rStepX, ruleY, rOutX, shoulderY, 1f, rail);
            _alphaGfx.AddLine(rOutX, shoulderY, rEndX - 42f, shoulderY, 1f, rail);
            _alphaGfx.AddGradientQuadH(lEndX, shoulderY - 0.5f, 48f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f), rail);
            _alphaGfx.AddGradientQuadH(rEndX - 48f, shoulderY - 0.5f, 48f, 1f, rail, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f));

            Color accentBar = new Color(0.36f, 0.48f, 0.60f, 0.34f);
            for (int i = 0; i < 3; i++)
            {
                float lx = lOutX - 18f - i * 8.5f;
                float rx = rOutX + 18f + i * 8.5f;
                float sy = shoulderY + 4f;
                _alphaGfx.AddQuadColors(lx, sy, lx - 4.5f, sy, lx - 10f, sy + 5.5f, lx - 5.5f, sy + 5.5f, accentBar, accentBar, accentBar, accentBar);
                _alphaGfx.AddQuadColors(rx, sy, rx + 4.5f, sy, rx + 10f, sy + 5.5f, rx + 5.5f, sy + 5.5f, accentBar, accentBar, accentBar, accentBar);
            }

            _addGfx.AddFeatheredBeamH(cx - ruleW * 0.56f, ruleY, ruleW * 1.12f, 13f, 0.5f, ThemeTokens.IceDeep, 0.50f * breathe);
            _addGfx.AddFeatheredBeamH(cx - ruleW * 0.50f, ruleY, ruleW * 1.00f, 4.2f, 0.5f, ThemeTokens.IceGlow, 0.68f * breathe);
            _addGfx.AddFeatheredBeamH(cx - ruleW * 0.46f, ruleY, ruleW * 0.92f, 1.3f, 0.5f, ThemeTokens.IceWhite, 0.92f);
            _addGfx.AddAnamorphicFlare(cx, ruleY, 24f, 13f, 0.52f * breathe, 7f, 4f, 0.92f, 88f, 3.6f, 0.42f, 2.8f, 18f, 0.52f, ThemeTokens.IceGlow);
            _alphaGfx.AddFilledCircle(lStepX, ruleY, 1.5f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));
            _alphaGfx.AddFilledCircle(rStepX, ruleY, 1.5f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));

            // 4. Seamless Left Vertical Spine + Outer Rail + Bottom Telemetry Shelf ("v0.1.0 ///")
            const float outerX = 28f;
            const float spineX = MenuLeft; // 62
            const float shelfY = 674f;
            const float baseY = 692f;
            const float nodeY = 656f;
            const float splitX = 166f;
            Color spineCol = ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.30f);

            _alphaGfx.AddLine(outerX, 65f, spineX, 118f, 1f, spineCol);
            _alphaGfx.AddGradientQuadV(spineX - 0.5f, 118f, 1f, MenuTop - 118f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f), spineCol);
            _alphaGfx.AddLine(spineX, MenuTop, spineX, shelfY, 1f, spineCol);
            _alphaGfx.AddLine(outerX, MenuTop - 88f, outerX, 622f, 1f, spineCol);
            _alphaGfx.AddLine(outerX, 622f, spineX, nodeY, 1f, spineCol);
            _alphaGfx.AddLine(spineX, nodeY, spineX + 16f, shelfY, 1f, spineCol);
            _addGfx.AddAnamorphicFlare(spineX, nodeY, 7f, 7f, 0.58f, 3f, 3f, 0.78f, 0f, 0f, 0f, 0f, 0f, 0f, ThemeTokens.IceGlow);
            _alphaGfx.AddFilledCircle(spineX, nodeY, 2f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f));

            // Bottom shelf line stepping across screen to right edge
            _alphaGfx.AddLine(spineX + 16f, shelfY, splitX, shelfY, 1f, spineCol);
            _alphaGfx.AddGradientQuadH(splitX, shelfY - 0.5f, 270f, 1f, spineCol, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f));
            _alphaGfx.AddLine(splitX, shelfY, splitX + 12f, baseY, 1f, spineCol);
            _alphaGfx.AddLine(splitX + 12f, baseY, 1140f, baseY, 1f, spineCol);
            _alphaGfx.AddLine(1140f, baseY, 1158f, shelfY, 1f, spineCol);
            _alphaGfx.AddLine(1158f, shelfY, 1280f, shelfY, 1f, spineCol);
            _alphaGfx.AddFilledCircle(splitX, shelfY, 1.4f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.86f));

            // 3 slanted bars next to v0.1.0 + 4 bottom-right status dots
            for (int i = 0; i < 3; i++)
            {
                float bx = spineX + 82f + i * 14f;
                float by = baseY + 5f;
                _alphaGfx.AddQuadColors(bx, by, bx + 7.5f, by, bx + 17f, by + 9.5f, bx + 9.5f, by + 9.5f,
                    new Color(0.36f, 0.48f, 0.60f, 0.38f), new Color(0.36f, 0.48f, 0.60f, 0.38f),
                    new Color(0.36f, 0.48f, 0.60f, 0.38f), new Color(0.36f, 0.48f, 0.60f, 0.38f));
            }
            float[] dotXs = { 1192f, 1212f, 1232f, 1252f };
            _addGfx.AddSoftEllipse(dotXs[0], baseY + 9f, 5f, 5f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f), 10);
            _alphaGfx.AddFilledCircle(dotXs[0], baseY + 9f, 2f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.62f));
            for (int i = 1; i < 4; i++) _alphaGfx.AddFilledCircle(dotXs[i], baseY + 9f, 1.3f, 8, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.24f));

            // 5. Row dividers & spine intersection pips
            for (int i = 0; i < 5; i++)
            {
                float divY = MenuTop + (i + 1) * RowH + i * RowGap + RowGap * 0.5f;
                float scale = i == 4 ? 0.62f : 1.0f;
                _alphaGfx.AddGradientQuadH(spineX + 1f, divY, (MenuWidth - 22f) * scale, 1f,
                    ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.32f), ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f));
                if (i < 4)
                {
                    _alphaGfx.AddFilledCircle(spineX, divY, 1.25f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.80f));
                }
            }

            // 6. Signature 7-vertex stepped-notch beveled active plate + 4-pass glow + starburst + 460px beam plume
            {
                float bx = spineX;
                float by = _indicatorY;
                float bw = MenuWidth;
                float bh = RowH;
                float slash = bh - (BevelTopTip + BevelStep);
                float xBevelBottom = bx + bw - slash;
                float xNotchRight = xBevelBottom - BevelShelf;
                float xNotchLeft = xNotchRight - BevelStep;
                float yShelf = by + bh - BevelStep;

                Vector2[] platePoly =
                {
                    new Vector2(bx, by),
                    new Vector2(bx + bw, by),
                    new Vector2(bx + bw, by + BevelTopTip),
                    new Vector2(xBevelBottom, yShelf),
                    new Vector2(xNotchRight, yShelf),
                    new Vector2(xNotchLeft, by + bh),
                    new Vector2(bx, by + bh)
                };

                // Dark translucent glass plate fill
                _alphaGfx.AddPolygonFilled(platePoly, new Color(0.032f, 0.068f, 0.122f, 0.86f));
                _addGfx.AddGradientQuadH(bx, by, 90f, bh, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.22f), ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0f));

                // 4-pass outer neon glow outline
                _addGfx.AddPolygonOutline(platePoly, 5.5f, ThemeTokens.WithAlpha(ThemeTokens.IceDeep, 0.28f * breathe + 0.18f * pulse));
                _addGfx.AddPolygonOutline(platePoly, 2.6f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.44f * breathe + 0.24f * pulse));
                _alphaGfx.AddPolygonOutline(platePoly, 1.3f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.94f));
                _addGfx.AddLine(bx, by, bx + bw, by, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.65f));
                _addGfx.AddLine(bx + bw, by + BevelTopTip, xBevelBottom, yShelf, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.56f));

                // Inner stepped bezel flanges & micro recess tab
                _alphaGfx.AddQuadColors(bx + 1f, by + 1f, bx + 55.5f, by + 1f, bx + 51.5f, by + 4.5f, bx + 1f, by + 4.5f,
                    ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.18f), ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.18f),
                    ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.18f), ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.18f));
                _alphaGfx.AddQuad(xNotchLeft - 24f, by + bh - 3.5f, 22f, 3f, ThemeTokens.WithAlpha(ThemeTokens.IceDeep, 0.42f));

                // Left glowing right-pointing cursor triangle
                _alphaGfx.AddTriangle(bx, by, bx + TriW, by + bh * 0.5f, bx, by + bh,
                    ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.98f),
                    new Color(0.58f, 0.78f, 0.94f, 0.88f),
                    ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.98f));

                // Left starburst flare on triangle spine
                _addGfx.AddAnamorphicFlare(bx, by + bh * 0.5f, 36f, 42f, 0.46f * breathe + 0.18f * pulse,
                    7.5f, 9.5f, 0.92f, 38f, 3.8f, 0.58f, 4.8f, 62f, 0.80f, ThemeTokens.IceGlow);

                // Top-right tip 460px horizontal optical light beam plume & anamorphic lens flare
                float tipX = bx + bw;
                float tipY = by + 1.5f;
                _addGfx.AddFeatheredBeamH(tipX - 92f, tipY, 460f, 23f, 0.20f, ThemeTokens.IceDeep, 0.80f * breathe + 0.22f * pulse);
                _addGfx.AddFeatheredBeamH(tipX - 80f, tipY, 400f, 9f, 0.20f, ThemeTokens.IceGlow, 0.86f * breathe + 0.20f * pulse);
                _addGfx.AddFeatheredBeamH(tipX - 68f, tipY, 340f, 2.3f, 0.20f, ThemeTokens.IceWhite, 0.95f);
                _addGfx.AddAnamorphicFlare(tipX, tipY, 26f, 18f, 0.62f * breathe, 7.5f, 6f, 0.94f, 48f, 3f, 0.55f, 4f, 24f, 0.64f, ThemeTokens.IceGlow);
            }

            // 7. Bent-tick icons + label colors matching title_screen.lua drawMenuTickIcon
            for (int i = 0; i < 5; i++)
            {
                bool active = i == _focusedIndex;
                float y = MenuTop + i * (RowH + RowGap);
                float cy = y + RowH * 0.5f;
                float ix = spineX + 36f;
                Color ic = active ? ThemeTokens.IceWhite : ThemeTokens.WithAlpha(ThemeTokens.IdleIcon, 0.72f);
                _alphaGfx.AddLine(ix, cy - 4.5f, ix + 3.5f, cy - 4.5f, active ? 1.8f : 1.3f, ic);
                _alphaGfx.AddLine(ix + 3.5f, cy - 4.5f, ix + 11.5f, cy + 4.5f, active ? 1.8f : 1.3f, ic);
                _alphaGfx.AddLine(ix + 11.5f, cy + 4.5f, ix + 20f, cy + 4.5f, active ? 1.8f : 1.3f, ic);
                if (_menuLabels[i] != null)
                {
                    _menuLabels[i].color = active ? ThemeTokens.IceWhite : ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.74f);
                }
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
