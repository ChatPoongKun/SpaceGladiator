using System;
using SpaceGladiator.Core;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// LÖVE2D src/ui/title_screen.lua parity view:
    /// panel-less left atmospheric scrim, centered shimmering SPACE GLADIATOR header,
    /// 45-degree beveled glacier-ice active menu plates, subtle parallax, and chassis switcher.
    /// </summary>
    public sealed class TitleMenuView
    {
        private const float MenuLeft = 62f;
        private const float MenuTop = 424f;
        private const float MenuWidth = 314f;
        private const float RowH = 35f;
        private const float RowGap = 4f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly VectorCanvasGraphic _alphaGfx;
        private readonly VectorCanvasGraphic _addGfx;
        private readonly RectTransform _parallaxLayer;
        private readonly Text _heroTitle;
        private readonly Text _heroSub;
        private readonly Text _profileSummary;
        private readonly Text _chassisLabel;
        private readonly Button _replayBtn;
        private readonly Text[] _menuLabels = new Text[6];
        private readonly Button[] _menuButtons = new Button[6];

        private int _focusedIndex;
        private float _animTime;

        public event Action PlayClicked;
        public event Action ArmoryClicked;
        public event Action TechTreeClicked;
        public event Action SettingsClicked;
        public event Action ReplayClicked;
        public event Action ExitClicked;
        public event Action CycleChassisClicked;

        public TitleMenuView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "TitleMenuRoot", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            _parallaxLayer = UiTheme.CreatePanel(rootRt, "TitleParallaxLayer", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            _alphaGfx = UiTheme.CreateVectorLayer(_parallaxLayer, "TitleVectorAlpha", additive: false);
            _addGfx = UiTheme.CreateVectorLayer(_parallaxLayer, "TitleVectorAdditive", additive: true);

            // Top centered hero title (keeps cosmic ship showcase open in center-right)
            _heroTitle = CreateVirtText(_parallaxLayer, "HeroTitle", "SPACE GLADIATOR", 46, ThemeTokens.IceWhite,
                640f, 82f, 760f, 64f, TextAnchor.MiddleCenter);
            _heroSub = CreateVirtText(_parallaxLayer, "HeroSub", "ORBITAL VECTOR ARENA", 13, ThemeTokens.IceBright,
                640f, 126f, 520f, 22f, TextAnchor.MiddleCenter);

            // Chassis & profile status above left beveled menu stack
            _profileSummary = CreateVirtText(_parallaxLayer, "ProfileStats", "GP 0  ·  STAGE 1  ·  HIGH 0", 12, ThemeTokens.WarningBright,
                MenuLeft + MenuWidth * 0.5f, MenuTop - 52f, MenuWidth + 40f, 20f, TextAnchor.MiddleLeft);

            var chassisBtn = CreateVirtButton(_parallaxLayer, "BtnChassis", "CHASSIS : STRIKER", new Color(0.04f, 0.08f, 0.14f, 0.72f),
                MenuLeft, MenuTop - 36f, 240f, 26f, 12, TextAnchor.MiddleLeft);
            _chassisLabel = chassisBtn.GetComponentInChildren<Text>();
            chassisBtn.onClick.AddListener(() => CycleChassisClicked?.Invoke());

            // 6 LÖVE2D-proportioned transparent hit buttons aligned over the vector beveled glacier plates
            string[] rowNames = { "BtnPlay", "BtnArmory", "BtnTechTree", "BtnSettings", "BtnReplay", "BtnExit" };
            Action[] callbacks =
            {
                () => PlayClicked?.Invoke(),
                () => ArmoryClicked?.Invoke(),
                () => TechTreeClicked?.Invoke(),
                () => SettingsClicked?.Invoke(),
                () => ReplayClicked?.Invoke(),
                () => ExitClicked?.Invoke()
            };

            for (int i = 0; i < 6; i++)
            {
                float y = MenuTop + i * (RowH + RowGap);
                int idx = i;
                Button btn = CreateVirtButton(_parallaxLayer, rowNames[i], "", new Color(0f, 0f, 0f, 0.01f),
                    MenuLeft, y, MenuWidth, RowH, 15, TextAnchor.MiddleLeft);
                var nav = btn.navigation;
                nav.mode = Navigation.Mode.None;
                btn.navigation = nav;
                btn.onClick.AddListener(() =>
                {
                    _focusedIndex = idx;
                    callbacks[idx]();
                });

                Text txt = btn.GetComponentInChildren<Text>();
                var trt = txt.rectTransform;
                trt.offsetMin = new Vector2(28f, 0f);
                trt.offsetMax = new Vector2(-18f, 0f);
                _menuButtons[i] = btn;
                _menuLabels[i] = txt;
            }
            _replayBtn = _menuButtons[4];

            ApplyLocalizedTexts();
            DrawVectorChrome(hasReplay: false, normMouse: Vector2.zero);
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (visible)
            {
                ApplyLocalizedTexts();
            }
        }

        public void Refresh(SaveProfileData profile, string chassisDisplayName, bool hasReplay, float realDt = 0f, Vector2 normMouse = default)
        {
            _animTime += MathF.Max(0f, realDt);
            if (_parallaxLayer != null)
            {
                Vector2 shift = new Vector2(
                    Mathf.Clamp(normMouse.x, -1f, 1f) * -6f,
                    Mathf.Clamp(normMouse.y, -1f, 1f) * 4f);
                _parallaxLayer.anchoredPosition = Vector2.Lerp(_parallaxLayer.anchoredPosition, shift, 0.2f);
            }

            if (profile != null)
            {
                string gpLbl = _loc != null ? _loc.Pick("GP", "GP") : "GP";
                string stLbl = _loc != null ? _loc.Pick("BEST STAGE", "최고 스테이지") : "BEST STAGE";
                string hiLbl = _loc != null ? _loc.Pick("HIGH", "최고 점수") : "HIGH";
                _profileSummary.text = $"{gpLbl} {profile.GladiatorPoints}   ·   {stLbl} {profile.BestStage}   ·   {hiLbl} {profile.HighScore:N0}";
            }
            _chassisLabel.text = _loc != null
                ? $"{_loc.Pick("CHASSIS", "기체")} : {chassisDisplayName}"
                : $"CHASSIS : {chassisDisplayName}";
            _replayBtn.interactable = hasReplay;

            ApplyLocalizedTexts();
            DrawVectorChrome(hasReplay, normMouse);
        }

        public void ApplyLocalizedTexts()
        {
            if (_loc == null)
            {
                SetMenuText(0, "LAUNCH");
                SetMenuText(1, "ARMORY");
                SetMenuText(2, "TECH TREE");
                SetMenuText(3, "SETTINGS");
                SetMenuText(4, "LAST REPLAY");
                SetMenuText(5, "EXIT");
                return;
            }

            _heroSub.text = _loc.Pick("AUTONOMOUS ARENA COMBAT SIMULATION", "자율 궤도 아레나 전투 시뮬레이션");
            SetMenuText(0, _loc.Get("menu.title.play", _loc.Pick("LAUNCH", "출격")));
            SetMenuText(1, _loc.Get("menu.title.armory", _loc.Pick("ARMORY", "무기고")));
            SetMenuText(2, _loc.Get("menu.title.techTree", _loc.Pick("TECH TREE", "테크 트리")));
            SetMenuText(3, _loc.Get("menu.title.settings", _loc.Pick("SETTINGS", "설정")));
            SetMenuText(4, _loc.Get("menu.title.replay", _loc.Pick("LAST REPLAY", "최근 리플레이")));
            SetMenuText(5, _loc.Get("menu.title.exit", _loc.Pick("EXIT", "종료")));
            UiTheme.ApplyLocaleFont(_loc, _heroTitle, _heroSub, _profileSummary, _chassisLabel);
            UiTheme.ApplyLocaleFont(_loc, _menuLabels);
        }

        private void SetMenuText(int index, string text)
        {
            if (_menuLabels[index] != null) _menuLabels[index].text = text;
        }

        private void DrawVectorChrome(bool hasReplay, Vector2 normMouse)
        {
            _alphaGfx.ClearGeometry();
            _addGfx.ClearGeometry();

            // 1. Subtle panel-less left gradient scrim (keeps cosmic canvas showcase wide open)
            _alphaGfx.AddGradientQuadH(0f, 0f, 430f, 720f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.72f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f));

            // 2. Top shimmering hero rule + center starburst accents (1280x720 virtual coords)
            float shimmer = 0.72f + 0.28f * MathF.Sin(_animTime * 2.4f);
            _addGfx.AddGradientQuadH(260f, 114f, 380f, 1.8f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0f), ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.72f * shimmer));
            _addGfx.AddGradientQuadH(640f, 114f, 380f, 1.8f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.72f * shimmer), ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0f));
            _addGfx.AddSoftRadial(640f, 114f, 22f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.36f * shimmer), 14);
            _addGfx.AddSoftRadial(640f, 78f, 180f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.10f * shimmer), 24);

            // 3. Chassis selector hairline box
            _alphaGfx.AddRectOutline(MenuLeft, MenuTop - 36f, 240f, 26f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.48f));

            // 4. 6 beveled glacier-ice menu plates matching title_screen.lua prism geometry
            for (int i = 0; i < 6; i++)
            {
                float x = MenuLeft;
                float y = MenuTop + i * (RowH + RowGap);
                bool active = i == _focusedIndex;
                bool enabled = i != 4 || hasReplay;
                float bevel = RowH - 9f; // 45-deg cut at bottom-right

                if (active)
                {
                    Color cL = ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.32f);
                    Color cR = ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.14f);
                    _alphaGfx.AddQuadColors(x, y, x + MenuWidth, y, x + MenuWidth - bevel, y + RowH, x, y + RowH, cL, cR, cR, cL);
                    _addGfx.AddQuad(x, y, 4f, RowH, ThemeTokens.IceWhite);
                    _addGfx.AddLine(x, y, x + MenuWidth, y, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.86f));
                    _addGfx.AddLine(x + MenuWidth, y, x + MenuWidth - bevel, y + RowH, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.80f));
                    _addGfx.AddLine(x + MenuWidth - bevel, y + RowH, x, y + RowH, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.65f));
                    _addGfx.AddDiamond(x + 15f, y + RowH * 0.5f, 4.2f, ThemeTokens.IceWhite);
                    _addGfx.AddSoftRadial(x + 15f, y + RowH * 0.5f, 16f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f), 12);
                    _menuLabels[i].color = ThemeTokens.IceWhite;
                }
                else
                {
                    Color cPlate = ThemeTokens.WithAlpha(ThemeTokens.PlateLeft, enabled ? 0.56f : 0.28f);
                    _alphaGfx.AddQuadColors(x, y, x + MenuWidth, y, x + MenuWidth - bevel, y + RowH, x, y + RowH,
                        cPlate, ThemeTokens.WithAlpha(ThemeTokens.PlateDark, 0.25f), ThemeTokens.WithAlpha(ThemeTokens.PlateDark, 0.25f), cPlate);
                    _alphaGfx.AddLine(x, y + RowH, x + MenuWidth - bevel, y + RowH, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, enabled ? 0.30f : 0.14f));
                    _alphaGfx.AddHollowDiamond(x + 15f, y + RowH * 0.5f, 3.2f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.IdleText, enabled ? 0.60f : 0.28f));
                    _menuLabels[i].color = enabled ? ThemeTokens.IdleText : ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.35f);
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
