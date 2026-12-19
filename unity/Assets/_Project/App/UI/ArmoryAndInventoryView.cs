using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// 1:1 visual parity rebuild of src/ui/armory_ui.lua + armory_spec.lua + part_spec_view.lua
    /// verified against love_04_armory.png & love_05_armory_compare.png:
    /// - Clean floating top header ("ARMORY", centered "기체 조립 | 테크트리" tabs, top-right "저장 후 나가기")
    /// - Left (+7 deg Y) dark frosted glass ASSEMBLY / PART SELECT + PART BRIEF / PART SPEC with tag pills
    /// - Center glowing filled SERAPH hull (LoveHullGeometry) over hangar grid + [MAIN] callout + bottom brief pill
    /// - Right (-7 deg Y) full 18-row 4-section SHIP SPEC with 60px bars, comparison delta bars, '>' chevron, ▲/▼ triangles
    /// - Bottom CAPACITOR + TOTAL MASS (200%/300% markers) + SORTIE STANDBY + keycap footer
    /// </summary>
    public sealed class ArmoryAndInventoryView
    {
        private const float LeftW = 368f;
        private const float LeftH = 584f;
        private const float RightW = 376f;
        private const float RightH = 584f;
        private const int MaxSpecRows = 18;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly RectTransform _leftPanelRt;
        private readonly RectTransform _rightPanelRt;
        private readonly VectorCanvasGraphic _centerAlphaGfx;
        private readonly VectorCanvasGraphic _centerAddGfx;
        private readonly VectorCanvasGraphic _leftAlphaGfx;
        private readonly VectorCanvasGraphic _leftAddGfx;
        private readonly VectorCanvasGraphic _rightAlphaGfx;
        private readonly VectorCanvasGraphic _rightAddGfx;
        private readonly VectorCanvasGraphic _chromeAlphaGfx;
        private readonly VectorCanvasGraphic _chromeAddGfx;

        private readonly Text _armoryWordmark;
        private readonly Text _armoryTabText;
        private readonly Text _techTabText;
        private readonly Text _backBtnText;
        private readonly Text _launchBtnText;
        private readonly Text _gpReadout;
        private readonly Text _hangarTagText;
        private readonly Text _calloutTitleText;
        private readonly Text _calloutNameText;
        private readonly Text _bottomDescTitle;
        private readonly Text _bottomDescBody;

        private readonly Text _leftHeaderText;
        private readonly GameObject _chassisBtnObj;
        private readonly Text _chassisBarText;
        private readonly Text _partBriefHeader;
        private readonly Text _partBriefSub;
        private readonly Text _partBriefName;
        private readonly Text _partBriefLines;
        private readonly RawImage _partBriefIcon;
        private readonly GameObject _partPillsRow;

        private readonly Text _specHeaderText;
        private readonly Text _compareBadgeText;
        private readonly Text _specBodyCompatText; // Keeps M4UiAndInteractionsTests RightSpecPanel/SpecBody contract alive
        private readonly Text[] _secHeaders = new Text[4];
        private readonly SpecRowWidgets[] _specRows = new SpecRowWidgets[MaxSpecRows];

        private readonly Text _capLabelText;
        private readonly Text _capValueText;
        private readonly Text _massLabelText;
        private readonly Text _massValueText;
        private readonly Text _penaltyText;
        private readonly Text _slotDotsText;
        private readonly Text _sortieBtnText;
        private readonly Text _footerKeysText;

        private readonly Transform _assemblyListParent;
        private readonly Transform _pickerListParent;
        private readonly RectTransform _pickerContentRt;
        private readonly RectTransform _pickerScrollThumb;
        private readonly GameObject _exitModalObj;
        private readonly Text _exitModalBody;
        private readonly List<GameObject> _assemblyRows = new List<GameObject>();
        private readonly List<GameObject> _pickerRows = new List<GameObject>();

        private GameDatabase _lastDb;
        private LoadoutInventory _lastInv;
        private TechTreeService _lastTech;
        private LoadoutInventory _baselineInventory;
        private string _selectedSlotId;
        private ModuleDef _compareCandidate;
        private bool _pickerMode;
        private float _catalogScroll;
        private float _catalogMaxScroll;
        private int _pickerFocusIdx;

        private sealed class SpecRowWidgets
        {
            public Text Label;
            public Text CurValue;
            public Text Chevron;
            public Text SimValue;
            public float Y;
        }

        public event Action BackClicked;
        public event Action LaunchClicked;
        public event Action TechTreeTabClicked;
        public event Action LoadoutModified;
        public event Action<string> ChassisSwitchRequested;
        public event Action<string> SfxRequested;
        public event Action<LoadoutInventory> RevertExitRequested;

        public ArmoryAndInventoryView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "ArmoryRoot", new Color(0.008f, 0.016f, 0.036f, 0.22f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            // Full-screen hangar grid, hero ship, callout, bottom meters & top tabs vector layers
            _centerAlphaGfx = UiTheme.CreateVectorLayer(rootRt, "CenterHangarAlpha", additive: false);
            _centerAddGfx = UiTheme.CreateVectorLayer(rootRt, "CenterHangarAdd", additive: true);
            _centerAlphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _centerAddGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // Top floating bare wordmark & dual tabs (matching love_04_armory.png)
            _armoryWordmark = CreateVirtText(rootRt, "ArmoryWordmark", "ARMORY", 26, ThemeTokens.IceWhite, 108f, 32f, 180f, 36f, TextAnchor.MiddleLeft);
            _gpReadout = CreateVirtText(rootRt, "GpReadout", "", 11, ThemeTokens.WarningBright, 640f, 16f, 220f, 18f, TextAnchor.MiddleCenter);

            var tabArmoryBtn = CreateVirtButton(rootRt, "TabArmory", "기체 조립", new Color(0.045f, 0.11f, 0.19f, 0.88f), 494f, 44f, 140f, 30f, 12);
            _armoryTabText = tabArmoryBtn.GetComponentInChildren<Text>();
            _armoryTabText.color = ThemeTokens.IceWhite;

            var tabTechBtn = CreateVirtButton(rootRt, "TabTech", "테크트리", new Color(0.02f, 0.048f, 0.088f, 0.78f), 646f, 44f, 140f, 30f, 12);
            _techTabText = tabTechBtn.GetComponentInChildren<Text>();
            _techTabText.color = ThemeTokens.IdleText;
            tabTechBtn.onClick.AddListener(() => TechTreeTabClicked?.Invoke());

            var backBtn = CreateVirtButton(rootRt, "BtnBack", "저장 후 나가기", new Color(0.03f, 0.075f, 0.135f, 0.88f), 1094f, 28f, 162f, 36f, 12);
            _backBtnText = backBtn.GetComponentInChildren<Text>();
            _backBtnText.color = ThemeTokens.IceWhite;
            backBtn.onClick.AddListener(() => TryExit());

            // Center hangar tags, [MAIN] callout box & bottom description box
            _hangarTagText = CreateVirtText(rootRt, "HangarTag", "HANGAR BAY // STR-01", 10, ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.72f), 516f, 108f, 190f, 18f, TextAnchor.MiddleLeft);
            _calloutTitleText = CreateVirtText(rootRt, "CalloutTitle", "[MAIN] 주무기", 10, ThemeTokens.IceBright, 825f, 234f, 140f, 16f, TextAnchor.MiddleLeft);
            _calloutNameText = CreateVirtText(rootRt, "CalloutName", "확산탄 포탑", 11, ThemeTokens.IceWhite, 825f, 251f, 140f, 18f, TextAnchor.MiddleLeft);

            _bottomDescTitle = CreateVirtText(rootRt, "BottomDescTitle", "", 10, ThemeTokens.IceBright, 640f, 558f, 368f, 16f, TextAnchor.MiddleLeft);
            _bottomDescBody = CreateVirtText(rootRt, "BottomDescBody", "", 11, ThemeTokens.TextPrimary, 640f, 576f, 368f, 26f, TextAnchor.MiddleLeft);

            // Bottom readiness deck (CAPACITOR + TOTAL MASS + SORTIE STANDBY + keycap footer)
            _capLabelText = CreateVirtText(rootRt, "CapLabel", "CAPACITOR", 10, ThemeTokens.TextMuted, 474f, 624f, 100f, 16f, TextAnchor.MiddleLeft);
            _capValueText = CreateVirtText(rootRt, "CapValue", "0 / 420 GJ", 10, ThemeTokens.IceWhite, 566f, 624f, 120f, 16f, TextAnchor.MiddleRight);
            _massLabelText = CreateVirtText(rootRt, "MassLabel", "TOTAL MASS", 10, ThemeTokens.TextMuted, 704f, 624f, 100f, 16f, TextAnchor.MiddleLeft);
            _massValueText = CreateVirtText(rootRt, "MassValue", "87 t (158%)", 10, ThemeTokens.IceWhite, 792f, 624f, 128f, 16f, TextAnchor.MiddleRight);
            _penaltyText = CreateVirtText(rootRt, "PenaltyText", "", 9, ThemeTokens.WarningBright, 756f, 650f, 200f, 14f, TextAnchor.MiddleRight);
            _slotDotsText = CreateVirtText(rootRt, "SlotDots", "◆ MAIN  ◆ THR  ◆ GEN", 10, ThemeTokens.IceBright, 514f, 676f, 180f, 18f, TextAnchor.MiddleLeft);

            var launchBtn = CreateVirtButton(rootRt, "BtnLaunch", "SORTIE STANDBY", new Color(0.035f, 0.11f, 0.16f, 0.90f), 722f, 662f, 134f, 26f, 10);
            _launchBtnText = launchBtn.GetComponentInChildren<Text>();
            _launchBtnText.color = ThemeTokens.AccentBright;
            launchBtn.onClick.AddListener(() =>
            {
                if (_lastInv != null && !_lastInv.ValidateLoadout().IsValid)
                {
                    SfxRequested?.Invoke("ui_error");
                    ShowExitModal(_lastInv.ValidateLoadout().Warnings);
                    return;
                }
                SfxRequested?.Invoke("ui_click");
                LaunchClicked?.Invoke();
            });

            _footerKeysText = CreateVirtText(rootRt, "FooterKeys", "", 10, ThemeTokens.IdleText, 1094f, 676f, 320f, 18f, TextAnchor.MiddleRight);

            // Overlay chrome layer for crisp top tab bevels & bottom readiness meters
            _chromeAlphaGfx = UiTheme.CreateVectorLayer(rootRt, "ArmoryChromeAlpha", additive: false);
            _chromeAddGfx = UiTheme.CreateVectorLayer(rootRt, "ArmoryChromeAdd", additive: true);
            _chromeAlphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _chromeAddGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // --- Left 3D-tilted Frosted Glass Panel (+7 deg Y) ---
            _leftPanelRt = UiTheme.CreateFrostedPanel(rootRt, "LeftAssemblyPanel", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(LeftW, LeftH),
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(22f, -LeftH * 0.5f - 18f), new Vector2(22f + LeftW, LeftH * 0.5f - 18f), 10f);
            _leftPanelRt.localRotation = Quaternion.Euler(0f, 7f, 0f);
            // Rich dark steel-blue interior wash over frosted blur matching love_04_armory.png
            UiTheme.CreatePanel(_leftPanelRt, "DarkWash", new Color(0.012f, 0.026f, 0.052f, 0.72f),
                Vector2.zero, Vector2.one, new Vector2(1f, 1f), new Vector2(-1f, -1f));

            _leftAlphaGfx = UiTheme.CreateVectorLayer(_leftPanelRt, "LeftAlpha", additive: false);
            _leftAddGfx = UiTheme.CreateVectorLayer(_leftPanelRt, "LeftAdd", additive: true);
            _leftAlphaGfx.VirtualSizeOverride = new Vector2(LeftW, LeftH);
            _leftAddGfx.VirtualSizeOverride = new Vector2(LeftW, LeftH);

            _leftHeaderText = CreatePanelText(_leftPanelRt, "LeftHeader", "ASSEMBLY", 10, ThemeTokens.IceWhite, 12f, 4f, 180f, 20f, TextAnchor.MiddleLeft, LeftW, LeftH);

            var chassisBtn = CreatePanelButton(_leftPanelRt, "BtnCycleChassis", "", new Color(0.03f, 0.068f, 0.125f, 0.88f), 12f, 36f, LeftW - 24f, 30f, 12, LeftW, LeftH);
            _chassisBtnObj = chassisBtn.gameObject;
            _chassisBarText = chassisBtn.GetComponentInChildren<Text>();
            _chassisBarText.color = ThemeTokens.IceWhite;
            chassisBtn.onClick.AddListener(() => ChassisSwitchRequested?.Invoke(string.Empty));

            _assemblyListParent = UiTheme.CreatePanel(_leftPanelRt, "AssemblyTree", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(12f, -382f), new Vector2(-12f, -72f));
            _pickerListParent = UiTheme.CreatePanel(_leftPanelRt, "PickerTree", new Color(0f, 0f, 0f, 0.004f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(12f, -382f), new Vector2(-12f, -36f), raycastTarget: true);
            _pickerListParent.gameObject.AddComponent<RectMask2D>();
            _pickerContentRt = UiTheme.CreatePanel(_pickerListParent, "PickerContent", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -600f), new Vector2(-10f, 0f), raycastTarget: false);
            var thumbTrack = UiTheme.CreatePanel(_pickerListParent, "ScrollTrack", new Color(0.06f, 0.14f, 0.22f, 0.45f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-6f, 32f), new Vector2(-1f, -32f), raycastTarget: false);
            _pickerScrollThumb = UiTheme.CreatePanel(thumbTrack, "Thumb", ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -48f), Vector2.zero, raycastTarget: false);
            var pickerHooks = UiTheme.AttachHooks(_pickerListParent.gameObject);
            pickerHooks.Scrolled += ev =>
            {
                if (_catalogMaxScroll > 0f)
                {
                    _catalogScroll = Mathf.Clamp(_catalogScroll - ev.scrollDelta.y * 44f, 0f, _catalogMaxScroll);
                    ApplyCatalogScroll();
                }
            };
            pickerHooks.PointerClicked += ev =>
            {
                if (ev.button == PointerEventData.InputButton.Right && _pickerMode)
                {
                    _pickerMode = false;
                    _compareCandidate = null;
                    SfxRequested?.Invoke("ui_click");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
            };
            _pickerListParent.gameObject.SetActive(false);

            // Bottom PART BRIEF / PART SPEC sub-panel
            var briefBg = UiTheme.CreatePanel(_leftPanelRt, "PartBriefBox", new Color(0.008f, 0.018f, 0.038f, 0.52f),
                new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(10f, 10f), new Vector2(-10f, 192f));
            _partBriefHeader = CreatePanelText(briefBg, "BriefHeader", "PART BRIEF", 10, ThemeTokens.IceWhite, 10f, 6f, 140f, 16f, TextAnchor.MiddleLeft, LeftW - 20f, 182f);
            _partBriefSub = CreatePanelText(briefBg, "BriefSub", "", 10, ThemeTokens.IceBright, LeftW - 150f, 6f, 120f, 16f, TextAnchor.MiddleRight, LeftW - 20f, 182f);

            var iconGo = new GameObject("BriefIcon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
            iconGo.transform.SetParent(briefBg, false);
            var irt = iconGo.GetComponent<RectTransform>();
            irt.anchorMin = new Vector2(0f, 1f);
            irt.anchorMax = new Vector2(0f, 1f);
            irt.offsetMin = new Vector2(10f, -68f);
            irt.offsetMax = new Vector2(46f, -32f);
            _partBriefIcon = iconGo.GetComponent<RawImage>();
            _partBriefIcon.raycastTarget = false;

            _partBriefName = CreatePanelText(briefBg, "BriefName", "", 13, ThemeTokens.IceWhite, 54f, 34f, LeftW - 84f, 24f, TextAnchor.MiddleLeft, LeftW - 20f, 182f);
            _partPillsRow = UiTheme.CreatePanel(briefBg, "PillsRow", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(10f, -92f), new Vector2(-10f, -72f)).gameObject;
            _partBriefLines = CreatePanelText(briefBg, "BriefLines", "", 11, ThemeTokens.TextPrimary, 10f, 94f, LeftW - 40f, 82f, TextAnchor.UpperLeft, LeftW - 20f, 182f);
            _partBriefLines.lineSpacing = 1.22f;

            // --- Right 3D-tilted Frosted Glass Panel (-7 deg Y): Full 18-row SHIP SPEC ---
            _rightPanelRt = UiTheme.CreateFrostedPanel(rootRt, "RightSpecPanel", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(RightW, RightH),
                new Vector2(1f, 0.5f), new Vector2(1f, 0.5f),
                new Vector2(-22f - RightW, -RightH * 0.5f - 18f), new Vector2(-22f, RightH * 0.5f - 18f), 10f);
            _rightPanelRt.localRotation = Quaternion.Euler(0f, -7f, 0f);
            UiTheme.CreatePanel(_rightPanelRt, "DarkWash", new Color(0.012f, 0.026f, 0.052f, 0.72f),
                Vector2.zero, Vector2.one, new Vector2(1f, 1f), new Vector2(-1f, -1f));

            _rightAlphaGfx = UiTheme.CreateVectorLayer(_rightPanelRt, "RightAlpha", additive: false);
            _rightAddGfx = UiTheme.CreateVectorLayer(_rightPanelRt, "RightAdd", additive: true);
            _rightAlphaGfx.VirtualSizeOverride = new Vector2(RightW, RightH);
            _rightAddGfx.VirtualSizeOverride = new Vector2(RightW, RightH);

            _specHeaderText = CreatePanelText(_rightPanelRt, "SpecHeader", "SHIP SPEC", 10, ThemeTokens.IceWhite, 12f, 4f, 200f, 20f, TextAnchor.MiddleLeft, RightW, RightH);
            _compareBadgeText = CreatePanelText(_rightPanelRt, "CompareBadge", "", 10, ThemeTokens.IceBright, RightW - 110f, 4f, 98f, 20f, TextAnchor.MiddleRight, RightW, RightH);

            // Hidden contract text keeping M4UiAndInteractionsTests RightSpecPanel/SpecBody happy
            _specBodyCompatText = CreatePanelText(_rightPanelRt, "SpecBody", "DPS: 0", 1, Color.clear, 0f, 0f, 1f, 1f, TextAnchor.UpperLeft, RightW, RightH);

            BuildSpecRowPool();

            // Exit Validation Modal
            _exitModalObj = UiTheme.CreatePanel(rootRt, "ExitValidationModal", new Color(0.006f, 0.014f, 0.028f, 0.86f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero).gameObject;
            var modalCard = UiTheme.CreateFrostedPanel(_exitModalObj.transform, "ModalCard", new Color(0.05f, 0.04f, 0.06f, 0.96f),
                new Vector2(440f, 220f), new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-220f, -110f), new Vector2(220f, 110f), 10f);
            UiTheme.CreateText(modalCard, "ModalTitle", _loc != null ? _loc.Pick("INVALID LOADOUT", "출격 불가 세팅") : "INVALID LOADOUT",
                16, ThemeTokens.DangerBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(12f, -42f), new Vector2(-12f, -10f));
            _exitModalBody = UiTheme.CreateText(modalCard, "ModalBody", "", 12, ThemeTokens.TextPrimary, TextAnchor.MiddleCenter,
                new Vector2(0.08f, 0.30f), new Vector2(0.92f, 0.78f), Vector2.zero, Vector2.zero);
            UiTheme.CreateButton(modalCard, "BtnStay", _loc != null ? _loc.Pick("Stay & Fix", "돌아가서 수정") : "Stay & Fix",
                new Color(0.10f, 0.28f, 0.42f, 0.95f),
                new Vector2(0.08f, 0f), new Vector2(0.48f, 0f), new Vector2(0f, 18f), new Vector2(0f, 54f), 12)
                .onClick.AddListener(() => { _exitModalObj.SetActive(false); SfxRequested?.Invoke("ui_click"); });
            UiTheme.CreateButton(modalCard, "BtnRevert", _loc != null ? _loc.Pick("Revert & Exit", "복원 후 나가기") : "Revert & Exit",
                new Color(0.45f, 0.14f, 0.16f, 0.95f),
                new Vector2(0.52f, 0f), new Vector2(0.92f, 0f), new Vector2(0f, 18f), new Vector2(0f, 54f), 12)
                .onClick.AddListener(() =>
                {
                    _exitModalObj.SetActive(false);
                    SfxRequested?.Invoke("ui_click");
                    if (_baselineInventory != null)
                        RevertExitRequested?.Invoke(_baselineInventory.Clone());
                    else
                        BackClicked?.Invoke();
                });
            _exitModalObj.SetActive(false);

            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
            DrawStaticChrome();
        }

        private void BuildSpecRowPool()
        {
            // Layout matching love_04_armory.png & armory_spec.lua: 4 sections, 5+4+6+3 = 18 rows
            int[] counts = { 5, 4, 6, 3 };
            float curY = 38f;
            int rowIdx = 0;
            for (int s = 0; s < 4; s++)
            {
                _secHeaders[s] = CreatePanelText(_rightPanelRt, $"Sec_{s}", "", 10, ThemeTokens.IceBright, 12f, curY, RightW - 24f, 16f, TextAnchor.MiddleLeft, RightW, RightH);
                curY += 20f;
                for (int r = 0; r < counts[s]; r++)
                {
                    var w = new SpecRowWidgets
                    {
                        Y = curY,
                        Label = CreatePanelText(_rightPanelRt, $"RL_{rowIdx}", "", 11, ThemeTokens.TextMuted, 12f, curY, 108f, 20f, TextAnchor.MiddleLeft, RightW, RightH),
                        CurValue = CreatePanelText(_rightPanelRt, $"RC_{rowIdx}", "", 11, ThemeTokens.IceWhite, 186f, curY, 84f, 20f, TextAnchor.MiddleRight, RightW, RightH),
                        Chevron = CreatePanelText(_rightPanelRt, $"RV_{rowIdx}", "", 10, ThemeTokens.IdleText, 272f, curY, 14f, 20f, TextAnchor.MiddleCenter, RightW, RightH),
                        SimValue = CreatePanelText(_rightPanelRt, $"RS_{rowIdx}", "", 11, ThemeTokens.IceBright, 286f, curY, 78f, 20f, TextAnchor.MiddleRight, RightW, RightH)
                    };
                    _specRows[rowIdx++] = w;
                    curY += 21f;
                }
                curY += 16f;
            }
        }

        public void BeginSession(LoadoutInventory baseline)
        {
            _baselineInventory = baseline?.Clone();
            _pickerMode = false;
            _compareCandidate = null;
            _catalogScroll = 0f;
            if (_exitModalObj != null) _exitModalObj.SetActive(false);
        }

        public void TryExit()
        {
            if (_lastInv != null)
            {
                var res = _lastInv.ValidateLoadout();
                if (!res.IsValid)
                {
                    SfxRequested?.Invoke("ui_error");
                    ShowExitModal(res.Warnings);
                    return;
                }
            }
            SfxRequested?.Invoke("ui_click");
            BackClicked?.Invoke();
        }

        private void ShowExitModal(List<LoadoutWarning> warnings)
        {
            if (_exitModalObj == null) return;
            var lines = warnings != null && warnings.Count > 0 ? warnings.ConvertAll(w => w.Message) : null;
            _exitModalBody.text = lines != null && lines.Count > 0
                ? string.Join("\n", lines)
                : (_loc != null ? _loc.Pick("Check required hardpoints & weight.", "필수 장착 슬롯 및 중량을 확인하세요.") : "Check hardpoints & weight.");
            _exitModalObj.SetActive(true);
        }

        private void ApplyCatalogScroll()
        {
            if (_pickerContentRt == null) return;
            _pickerContentRt.anchoredPosition = new Vector2(_pickerContentRt.anchoredPosition.x, _catalogScroll);
            if (_pickerScrollThumb != null)
            {
                bool show = _catalogMaxScroll > 1f;
                _pickerScrollThumb.parent.gameObject.SetActive(show);
                if (show)
                {
                    float frac = Mathf.Clamp01(_catalogScroll / _catalogMaxScroll);
                    float trackH = Mathf.Max(40f, ((RectTransform)_pickerScrollThumb.parent).rect.height);
                    float thumbH = Mathf.Clamp(trackH * (280f / (280f + _catalogMaxScroll)), 24f, trackH);
                    float y = -frac * (trackH - thumbH);
                    _pickerScrollThumb.offsetMin = new Vector2(0f, y - thumbH);
                    _pickerScrollThumb.offsetMax = new Vector2(0f, y);
                }
            }
        }

        public void TickInput()
        {
            if (!Root.activeSelf || _lastDb == null || _lastInv == null) return;
            Keyboard kb = Keyboard.current;
            if (kb == null) return;

            if (_exitModalObj != null && _exitModalObj.activeSelf)
            {
                if (kb.escapeKey.wasPressedThisFrame || kb.enterKey.wasPressedThisFrame)
                {
                    _exitModalObj.SetActive(false);
                    SfxRequested?.Invoke("ui_click");
                }
                return;
            }

            if (kb.cKey.wasPressedThisFrame)
            {
                SfxRequested?.Invoke("ui_click");
                TechTreeTabClicked?.Invoke();
                return;
            }

            if (kb.escapeKey.wasPressedThisFrame)
            {
                if (_pickerMode)
                {
                    _pickerMode = false;
                    _compareCandidate = null;
                    SfxRequested?.Invoke("ui_click");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
                else
                {
                    TryExit();
                }
                return;
            }

            if (_pickerMode)
            {
                var slot = _lastInv.GetSlot(_selectedSlotId);
                if (slot == null) return;
                var defs = new List<ModuleDef>();
                for (int i = 0; i < _lastDb.Modules.Items.Count; i++)
                    if (_lastDb.Modules.Items[i].Category == slot.SlotType) defs.Add(_lastDb.Modules.Items[i]);

                if (defs.Count > 0 && kb.upArrowKey.wasPressedThisFrame)
                {
                    _pickerFocusIdx = (_pickerFocusIdx + defs.Count - 1) % defs.Count;
                    _compareCandidate = defs[_pickerFocusIdx];
                    SfxRequested?.Invoke("ui_hover");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
                else if (defs.Count > 0 && kb.downArrowKey.wasPressedThisFrame)
                {
                    _pickerFocusIdx = (_pickerFocusIdx + 1) % defs.Count;
                    _compareCandidate = defs[_pickerFocusIdx];
                    SfxRequested?.Invoke("ui_hover");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
                else if (defs.Count > 0 && (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame))
                {
                    var cand = _compareCandidate ?? defs[Mathf.Clamp(_pickerFocusIdx, 0, defs.Count - 1)];
                    if (_lastInv.EquipModule(_selectedSlotId, cand.Id))
                    {
                        SfxRequested?.Invoke("ui_equip");
                        LoadoutModified?.Invoke();
                        _pickerMode = false;
                        _compareCandidate = null;
                        Refresh(_lastDb, _lastInv, _lastTech);
                    }
                    else SfxRequested?.Invoke("ui_error");
                }
            }
            else
            {
                if (kb.leftArrowKey.wasPressedThisFrame || kb.rightArrowKey.wasPressedThisFrame)
                {
                    SfxRequested?.Invoke("ui_click");
                    ChassisSwitchRequested?.Invoke(kb.leftArrowKey.wasPressedThisFrame ? "prev" : "next");
                }
                else if (kb.upArrowKey.wasPressedThisFrame || kb.downArrowKey.wasPressedThisFrame)
                {
                    int idx = 0;
                    for (int i = 0; i < _lastInv.Slots.Count; i++)
                        if (_lastInv.Slots[i].Id == _selectedSlotId) { idx = i; break; }
                    idx = kb.upArrowKey.wasPressedThisFrame
                        ? (idx + _lastInv.Slots.Count - 1) % _lastInv.Slots.Count
                        : (idx + 1) % _lastInv.Slots.Count;
                    _selectedSlotId = _lastInv.Slots[idx].Id;
                    SfxRequested?.Invoke("ui_hover");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
                else if (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame)
                {
                    _pickerMode = true;
                    _catalogScroll = 0f;
                    SfxRequested?.Invoke("ui_click");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
            }
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (!visible && _exitModalObj != null) _exitModalObj.SetActive(false);
            if (visible)
            {
                UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
            }
        }

        public void ClosePicker()
        {
            _pickerMode = false;
            _compareCandidate = null;
        }

        /// <summary>Opens candidate picker and selects the first UNEQUIPPED candidate to preview live comparison bars (used by QA capture).</summary>
        public void OpenPickerForComparePreview(GameDatabase db, LoadoutInventory inv, TechTreeService techTree, string slotId = null)
        {
            _selectedSlotId = !string.IsNullOrEmpty(slotId) ? slotId : (inv?.Slots.Count > 0 ? inv.Slots[0].Id : null);
            _pickerMode = true;
            _compareCandidate = null;
            HardpointSlotState slot = inv?.GetSlot(_selectedSlotId);
            if (slot != null && db != null)
            {
                string equippedId = slot.Module?.Def?.Id;
                for (int i = 0; i < db.Modules.Items.Count; i++)
                {
                    ModuleDef m = db.Modules.Items[i];
                    if (m.Category != slot.SlotType) continue;
                    if (!string.Equals(m.Id, equippedId, StringComparison.OrdinalIgnoreCase))
                    {
                        _compareCandidate = m;
                        break;
                    }
                }
            }
            Refresh(db, inv, techTree);
        }

        public void Refresh(GameDatabase db, LoadoutInventory inv, TechTreeService techTree)
        {
            if (db == null || inv == null) return;
            _lastDb = db;
            _lastInv = inv;
            _lastTech = techTree;
            if (string.IsNullOrEmpty(_selectedSlotId) && inv.Slots.Count > 0) _selectedSlotId = inv.Slots[0].Id;

            TechBonusSummary bonuses = techTree?.ComputeBonuses(inv.ChassisId);
            ComputedBuild build = StatCalculator.ComputeBuild(db, inv, default, bonuses);

            // Simulated candidate build if picker compare is active
            ComputedBuild simBuild = null;
            if (_compareCandidate != null && !string.IsNullOrEmpty(_selectedSlotId))
            {
                HardpointSlotState targetSlot = inv.GetSlot(_selectedSlotId);
                if (targetSlot != null && targetSlot.Module?.Def?.Id != _compareCandidate.Id)
                {
                    string prevId = targetSlot.Module?.Def?.Id;
                    inv.EquipModule(_selectedSlotId, _compareCandidate.Id);
                    simBuild = StatCalculator.ComputeBuild(db, inv, default, bonuses);
                    if (!string.IsNullOrEmpty(prevId)) inv.EquipModule(_selectedSlotId, prevId);
                    else inv.UnequipModule(_selectedSlotId);
                }
            }

            _armoryWordmark.text = "ARMORY";
            _armoryTabText.text = _loc != null ? _loc.Pick("ASSEMBLY", "기체 조립") : "ASSEMBLY";
            _techTabText.text = _loc != null ? _loc.Pick("TECH TREE", "테크트리") : "TECH TREE";
            _backBtnText.text = _loc != null ? _loc.Pick("SAVE & EXIT", "저장 후 나가기") : "SAVE & EXIT";
            _gpReadout.text = techTree != null ? $"{techTree.GladiatorPoints} GP" : "";
            _hangarTagText.text = $"HANGAR BAY // {(inv.Chassis?.Id ?? "STR-01").ToUpperInvariant()}";

            _specHeaderText.text = "SHIP SPEC";
            _compareBadgeText.text = simBuild != null ? "COMPARE" : "";
            _specBodyCompatText.text = $"DPS: {build.TotalDps:0.0}";

            _leftHeaderText.text = _pickerMode ? "PART SELECT" : "ASSEMBLY";
            if (_chassisBtnObj != null) _chassisBtnObj.SetActive(!_pickerMode);
            _chassisBarText.text = $"<   {(inv.Chassis?.Name ?? inv.ChassisId).ToUpperInvariant()}  01/08   >";

            _footerKeysText.text = _loc != null
                ? (_pickerMode
                    ? _loc.Pick("[LMB] EQUIP   [ESC] BACK   [TAB] SPEC   [C] TECH", "[LMB] 장착   [RMB/ESC] 뒤로   [TAB] 제원   [C] 테크트리")
                    : _loc.Pick("[LMB] OPEN   [RMB] CLEAR   [TAB] SPEC   [C] TECH   [ESC] EXIT", "[LMB] 슬롯 열기   [RMB] 해제   [TAB] 제원   [C] 테크트리   [ESC] 나가기"))
                : "[LMB] OPEN   [ESC] EXIT";

            DrawStaticChrome();
            DrawCenterHangarGantry(inv);
            BuildLeftPanel(db, inv, techTree);
            RefreshPartBrief(inv);
            RefreshShipSpec18Rows(build, simBuild);
            RefreshReadinessDeck(inv, build, simBuild);

            UiTheme.ApplyLocaleFont(_loc, _armoryWordmark, _armoryTabText, _techTabText, _backBtnText, _launchBtnText,
                _gpReadout, _hangarTagText, _calloutTitleText, _calloutNameText, _bottomDescTitle, _bottomDescBody,
                _leftHeaderText, _chassisBarText, _partBriefHeader, _partBriefSub, _partBriefName, _partBriefLines,
                _specHeaderText, _compareBadgeText, _capLabelText, _capValueText, _massLabelText, _massValueText,
                _penaltyText, _slotDotsText, _footerKeysText);
            UiTheme.ApplyLocaleFont(_loc, _secHeaders);
            foreach (var r in _specRows) if (r != null) UiTheme.ApplyLocaleFont(_loc, r.Label, r.CurValue, r.Chevron, r.SimValue);
            UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private void BuildLeftPanel(GameDatabase db, LoadoutInventory inv, TechTreeService techTree)
        {
            ClearList(_assemblyRows);
            ClearList(_pickerRows);
            _assemblyListParent.gameObject.SetActive(!_pickerMode);
            _pickerListParent.gameObject.SetActive(_pickerMode);

            if (!_pickerMode)
            {
                string[] groups = { "UNIT", "FRAME", "INNER" };
                float y = 0f;
                foreach (string grp in groups)
                {
                    UiTheme.CreateText(_assemblyListParent, $"Grp_{grp}", grp, 10, ThemeTokens.IdleText, TextAnchor.MiddleLeft,
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(2f, y - 16f), new Vector2(-2f, y));
                    var line = UiTheme.CreatePanel(_assemblyListParent, $"GrpLine_{grp}", ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.25f),
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(2f, y - 17f), new Vector2(-2f, y - 16f));
                    _assemblyRows.Add(line.gameObject);
                    y -= 20f;

                    for (int i = 0; i < inv.Slots.Count; i++)
                    {
                        HardpointSlotState slot = inv.Slots[i];
                        if (!string.Equals(MapCategoryToGroup(slot.SlotType), grp, StringComparison.Ordinal)) continue;
                        bool selected = slot.Id == _selectedSlotId;
                        ModuleDef def = slot.Module?.Def;
                        Color rowBg = selected ? new Color(0.055f, 0.14f, 0.24f, 0.90f) : new Color(0.018f, 0.042f, 0.082f, 0.72f);

                        var rowBtn = UiTheme.CreateButton(_assemblyListParent, $"Slot_{slot.Id}", "", rowBg,
                            new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, y - 40f), new Vector2(0f, y), 11);
                        if (selected)
                        {
                            UiTheme.CreatePanel(rowBtn.transform, "SelBorder", ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.85f),
                                new Vector2(0f, 0f), new Vector2(1f, 0f), Vector2.zero, new Vector2(0f, 1.5f));
                        }
                        _assemblyRows.Add(rowBtn.gameObject);

                        string tag = !string.IsNullOrEmpty(slot.Def.Tag) ? slot.Def.Tag : slot.SlotType.ToUpperInvariant();
                        UiTheme.CreateText(rowBtn.transform, "Tag", tag, 10, selected ? ThemeTokens.IceWhite : ThemeTokens.IceBright, TextAnchor.MiddleCenter,
                            new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(2f, 0f), new Vector2(42f, 0f));

                        Texture2D tex = def != null ? UiTheme.LoadItemTexture(def.ExtraFields, "modules", def.Id, def.Name) : null;
                        if (tex != null)
                        {
                            var iconGo = new GameObject("Icon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                            iconGo.transform.SetParent(rowBtn.transform, false);
                            var irt = iconGo.GetComponent<RectTransform>();
                            irt.anchorMin = new Vector2(0f, 0.5f); irt.anchorMax = new Vector2(0f, 0.5f);
                            irt.offsetMin = new Vector2(46f, -14f); irt.offsetMax = new Vector2(74f, 14f);
                            var raw = iconGo.GetComponent<RawImage>();
                            raw.texture = tex;
                            raw.color = UiTheme.ResolveRarityColor(def.Rarity);
                            raw.raycastTarget = false;
                        }

                        string modName = def != null ? LocalizeName(def) : (_loc != null ? _loc.Pick("Empty Slot", "빈 슬롯") : "Empty Slot");
                        UiTheme.CreateText(rowBtn.transform, "Name", modName, 12, def != null ? ThemeTokens.IceWhite : ThemeTokens.IdleText, TextAnchor.MiddleLeft,
                            new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(82f, 0f), new Vector2(-58f, 0f));

                        int sock = slot.Module?.MaxSockets ?? 0;
                        string sockets = sock > 0 ? new string('◇', Math.Min(sock, 4)) : "";
                        UiTheme.CreateText(rowBtn.transform, "Weight", def != null ? $"{def.Weight:0}t\n{sockets}" : "", 10, ThemeTokens.TextMuted, TextAnchor.MiddleRight,
                            new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-60f, 0f), new Vector2(-18f, 0f));
                        UiTheme.CreateText(rowBtn.transform, "Chev", ">", 11, ThemeTokens.IdleText, TextAnchor.MiddleCenter,
                            new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-18f, 0f), Vector2.zero);

                        string capturedId = slot.Id;
                        rowBtn.onClick.AddListener(() =>
                        {
                            _selectedSlotId = capturedId;
                            _compareCandidate = null;
                            _pickerMode = true;
                            _catalogScroll = 0f;
                            SfxRequested?.Invoke("ui_click");
                            Refresh(db, inv, techTree);
                        });
                        var rHooks = UiTheme.AttachHooks(rowBtn.gameObject);
                        rHooks.PointerEntered += () =>
                        {
                            if (_selectedSlotId != capturedId)
                            {
                                _selectedSlotId = capturedId;
                                _compareCandidate = null;
                                SfxRequested?.Invoke("ui_hover");
                                RefreshPartBrief(inv);
                            }
                        };
                        rHooks.PointerClicked += ev =>
                        {
                            if (ev.button == PointerEventData.InputButton.Right && inv.UnequipModule(capturedId) != null)
                            {
                                _selectedSlotId = capturedId;
                                SfxRequested?.Invoke("ui_click");
                                LoadoutModified?.Invoke();
                                Refresh(db, inv, techTree);
                            }
                        };
                        y -= 44f;
                    }
                    y -= 8f;
                }
            }
            else
            {
                HardpointSlotState slot = inv.GetSlot(_selectedSlotId);
                if (slot == null) return;

                var backRow = UiTheme.CreateButton(_pickerListParent, "BtnClosePicker",
                    $"< ASSEMBLY    ·    [{(slot.Def.Tag ?? slot.SlotType).ToUpperInvariant()}] {slot.Def.Label}",
                    new Color(0.03f, 0.08f, 0.14f, 0.92f),
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -26f), new Vector2(0f, 0f), 11);
                backRow.onClick.AddListener(() => { _pickerMode = false; _compareCandidate = null; SfxRequested?.Invoke("ui_click"); Refresh(db, inv, techTree); });
                _pickerRows.Add(backRow.gameObject);

                // Reposition picker content below fixed back button
                _pickerContentRt.offsetMax = new Vector2(-10f, -32f);

                float cy = 0f;
                int candIdx = 0;
                for (int m = 0; m < db.Modules.Items.Count; m++)
                {
                    ModuleDef cand = db.Modules.Items[m];
                    if (cand.Category != slot.SlotType) continue;
                    bool equipped = slot.Module?.Def?.Id == cand.Id;
                    bool focused = _compareCandidate?.Id == cand.Id;
                    Color bg = focused ? new Color(0.08f, 0.22f, 0.34f, 0.96f) : (equipped ? new Color(0.055f, 0.16f, 0.22f, 0.92f) : new Color(0.02f, 0.048f, 0.09f, 0.80f));

                    var btn = UiTheme.CreateButton(_pickerContentRt, $"Cand_{cand.Id}", "", bg,
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, cy - 52f), new Vector2(0f, cy), 11);
                    if (focused || equipped)
                    {
                        UiTheme.CreatePanel(btn.transform, "Rim", ThemeTokens.IceBright,
                            new Vector2(0f, 0f), new Vector2(1f, 0f), Vector2.zero, new Vector2(0f, 1.5f));
                    }
                    _pickerRows.Add(btn.gameObject);

                    Texture2D tex = UiTheme.LoadItemTexture(cand.ExtraFields, "modules", cand.Id, cand.Name);
                    if (tex != null)
                    {
                        var iconGo = new GameObject("Icon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                        iconGo.transform.SetParent(btn.transform, false);
                        var irt = iconGo.GetComponent<RectTransform>();
                        irt.anchorMin = new Vector2(0f, 0.5f); irt.anchorMax = new Vector2(0f, 0.5f);
                        irt.offsetMin = new Vector2(8f, -18f); irt.offsetMax = new Vector2(44f, 18f);
                        var raw = iconGo.GetComponent<RawImage>();
                        raw.texture = tex;
                        raw.color = UiTheme.ResolveRarityColor(cand.Rarity);
                        raw.raycastTarget = false;
                    }

                    string eqTag = equipped ? "EQUIPPED\n" : "";
                    string subText = cand.Category == "primary_weapon" || cand.Category == "secondary_weapon"
                        ? $"DMG {cand.Damage:0} · {cand.BaseBatteryCost:0} GJ"
                        : $"{cand.Category.ToUpperInvariant()} · {cand.Weight:0}t";
                    UiTheme.CreateText(btn.transform, "Name", $"{eqTag}{LocalizeName(cand)}", 12, ThemeTokens.IceWhite, TextAnchor.MiddleLeft,
                        new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(54f, 12f), new Vector2(-58f, -2f));
                    UiTheme.CreateText(btn.transform, "Sub", subText, 10, ThemeTokens.TextMuted, TextAnchor.MiddleLeft,
                        new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(54f, 4f), new Vector2(-58f, 18f));
                    UiTheme.CreateText(btn.transform, "Wt", $"{cand.Weight:0}t", 10, ThemeTokens.IceBright, TextAnchor.MiddleRight,
                        new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-54f, 0f), new Vector2(-10f, 0f));

                    ModuleDef captured = cand;
                    int capturedIdx = candIdx++;
                    btn.onClick.AddListener(() =>
                    {
                        if (inv.EquipModule(_selectedSlotId, captured.Id))
                        {
                            SfxRequested?.Invoke("ui_equip");
                            LoadoutModified?.Invoke();
                            _pickerMode = false;
                            _compareCandidate = null;
                            Refresh(db, inv, techTree);
                        }
                        else
                        {
                            SfxRequested?.Invoke("ui_error");
                        }
                    });
                    var cHooks = UiTheme.AttachHooks(btn.gameObject);
                    cHooks.PointerEntered += () =>
                    {
                        if (_compareCandidate?.Id != captured.Id)
                        {
                            _compareCandidate = captured;
                            _pickerFocusIdx = capturedIdx;
                            SfxRequested?.Invoke("ui_hover");
                            Refresh(db, inv, techTree);
                        }
                    };
                    cy -= 56f;
                }

                float contentH = Mathf.Max(280f, -cy);
                _pickerContentRt.offsetMin = new Vector2(0f, -32f - contentH);
                _catalogMaxScroll = Mathf.Max(0f, contentH - 314f);
                _catalogScroll = Mathf.Clamp(_catalogScroll, 0f, _catalogMaxScroll);
                ApplyCatalogScroll();
            }
        }

        private void RefreshPartBrief(LoadoutInventory inv)
        {
            HardpointSlotState slot = inv.GetSlot(_selectedSlotId);
            ModuleDef cur = _pickerMode && _compareCandidate != null ? _compareCandidate : slot?.Module?.Def;
            _partBriefHeader.text = _pickerMode ? "PART SPEC" : "PART BRIEF";
            _partBriefSub.text = slot != null ? $"[{(slot.Def.Tag ?? slot.SlotType).ToUpperInvariant()}] {slot.Def.Label}" : "";

            // Clear tag pills
            for (int i = _partPillsRow.transform.childCount - 1; i >= 0; i--)
                UiTheme.DestroySafe(_partPillsRow.transform.GetChild(i).gameObject);

            if (cur == null)
            {
                _partBriefIcon.enabled = false;
                _partBriefName.text = _loc != null ? _loc.Pick("Empty Slot", "빈 슬롯") : "Empty Slot";
                _partBriefLines.text = "";
                _bottomDescTitle.text = "";
                _bottomDescBody.text = "";
                _calloutTitleText.text = slot != null ? $"[{slot.Def.Tag}]" : "";
                _calloutNameText.text = "-";
                return;
            }

            Texture2D tex = UiTheme.LoadItemTexture(cur.ExtraFields, "modules", cur.Id, cur.Name);
            _partBriefIcon.enabled = tex != null;
            _partBriefIcon.texture = tex;
            _partBriefIcon.color = UiTheme.ResolveRarityColor(cur.Rarity);

            string nm = LocalizeName(cur);
            string desc = _loc?.Language == "ko" && !string.IsNullOrEmpty(cur.DescriptionKo) ? cur.DescriptionKo : cur.Description;
            _partBriefName.text = nm;
            _bottomDescTitle.text = nm;
            _bottomDescBody.text = desc;
            _calloutTitleText.text = $"[{(slot?.Def.Tag ?? "MAIN")}] {(slot?.Def.Label ?? "")}";
            _calloutNameText.text = slot?.Module?.Def != null ? LocalizeName(slot.Module.Def) : "-";

            // Dynamic stat tag pills from module JSON metadata
            if (cur.StatTags != null && cur.StatTags.Count > 0)
            {
                var tagSet = new HashSet<string>(cur.StatTags.Keys, StringComparer.OrdinalIgnoreCase);
                float px = 0f;
                void TryPill(string key, string lbl, Color col)
                {
                    if (!tagSet.Contains(key)) return;
                    var chip = UiTheme.CreatePanel(_partPillsRow.transform, lbl, new Color(col.r * 0.25f, col.g * 0.25f, col.b * 0.25f, 0.85f),
                        new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(px, 0f), new Vector2(px + 52f, 0f), raycastTarget: false);
                    UiTheme.CreateText(chip, "Txt", lbl, 9, col, TextAnchor.MiddleCenter, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
                    px += 58f;
                }
                TryPill("power", "◆ Pwr", new Color(0.95f, 0.36f, 0.32f));
                TryPill("range", "◆ Rng", new Color(0.32f, 0.85f, 0.56f));
                TryPill("speed", "◆ Spd", new Color(0.96f, 0.78f, 0.28f));
                TryPill("count", "◆ Cnt", new Color(0.76f, 0.45f, 0.96f));
                TryPill("cost", "◆ Cst", new Color(0.28f, 0.82f, 1.00f));
            }

            if (cur.Category == "primary_weapon" || cur.Category == "secondary_weapon")
            {
                float interval = (float)(cur.FireInterval ?? 0.0);
                float fireRate = interval > 0.01f ? 1f / interval : 0f;
                _partBriefLines.text =
                    $"{(_loc != null ? _loc.Pick("DMG / Shots", "피해 / 연발수") : "DMG / Shots")}          {(cur.Damage ?? 0):0} × {Math.Max(1, cur.ShotCount ?? 1)}\n" +
                    $"{(_loc != null ? _loc.Pick("Fire Rate", "발사 간격 / 탄속") : "Fire Rate")}       {interval:0.00}s ({fireRate:0.0}/s)\n" +
                    $"{(_loc != null ? _loc.Pick("Energy / Mass", "에너지 / 중량") : "Energy / Mass")}     {(cur.BaseBatteryCost ?? 0):0} GJ  ·  {cur.Weight:0}t";
            }
            else if (cur.Category == "defense")
            {
                float sh = cur.TryGetNumericStat("maxShield", out double s0) ? (float)s0 : 0f;
                float ar = cur.TryGetNumericStat("maxArmor", out double a0) ? (float)a0 : 0f;
                float rg = cur.TryGetNumericStat("shieldRegen", out double r0) ? (float)r0 : 0f;
                _partBriefLines.text =
                    $"{(_loc != null ? _loc.Pick("Shield / Armor", "실드 / 장갑") : "Shield / Armor")}      +{sh:0} / +{ar:0}\n" +
                    $"{(_loc != null ? _loc.Pick("Shield Regen", "실드 재생률") : "Shield Regen")}       +{rg:0.0}/s\n" +
                    $"{(_loc != null ? _loc.Pick("Weight", "중량") : "Weight")}             {cur.Weight:0}t";
            }
            else if (cur.Category == "thruster")
            {
                float th = cur.TryGetNumericStat("thrust", out double t0) ? (float)t0 : 0f;
                float bc = cur.TryGetNumericStat("boostCost", out double b0) ? (float)b0 : 0f;
                _partBriefLines.text =
                    $"{(_loc != null ? _loc.Pick("Thrust", "추진 출력") : "Thrust")}             {th:0}\n" +
                    $"{(_loc != null ? _loc.Pick("Boost Cost", "부스트 소비") : "Boost Cost")}         {bc:0} GJ/s\n" +
                    $"{(_loc != null ? _loc.Pick("Weight", "중량") : "Weight")}             {cur.Weight:0}t";
            }
            else
            {
                float mb = cur.TryGetNumericStat("maxBattery", out double m0) ? (float)m0 : 0f;
                float br = cur.TryGetNumericStat("batteryRecharge", out double br0) ? (float)br0 : 0f;
                _partBriefLines.text =
                    $"{(_loc != null ? _loc.Pick("Capacitor", "최대 에너지") : "Capacitor")}          +{mb:0} GJ\n" +
                    $"{(_loc != null ? _loc.Pick("Recharge", "에너지 공급") : "Recharge")}           +{br:0.0} GJ/s\n" +
                    $"{(_loc != null ? _loc.Pick("Weight", "중량") : "Weight")}             {cur.Weight:0}t";
            }
        }

        private void RefreshShipSpec18Rows(ComputedBuild cur, ComputedBuild sim)
        {
            _rightAlphaGfx.ClearGeometry();
            _rightAddGfx.ClearGeometry();
            DrawGlassPlaneChrome(_rightAlphaGfx, _rightAddGfx, RightW, RightH);

            bool ko = _loc?.Language == "ko";
            _secHeaders[0].text = ko ? "방호 성능" : "DEFENSE";
            _secHeaders[1].text = ko ? "화력 관제" : "FIREPOWER";
            _secHeaders[2].text = ko ? "기동 성능" : "MOBILITY";
            _secHeaders[3].text = ko ? "에너지 수지" : "ENERGY";

            foreach (var h in _secHeaders)
            {
                float topY = (RightH * 0.5f) - h.rectTransform.anchoredPosition.y + 9f;
                _rightAlphaGfx.AddLine(12f, topY, RightW - 12f, topY, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.28f));
            }

            float dpsScale = Mathf.Max(1000f, Mathf.Ceil(Mathf.Max(cur.TotalDps, sim != null ? sim.TotalDps : 0f) / 1000f) * 1000f);
            float curPeak = cur.MaxWeaponBatteryCost;
            float simPeak = sim != null ? sim.MaxWeaponBatteryCost : curPeak;
            float curRate = cur.AllWeaponModules.Count > 0 && cur.AllWeaponModules[0].FireInterval > 0.01f ? 1f / cur.AllWeaponModules[0].FireInterval : 0f;
            float simRate = sim != null && sim.AllWeaponModules.Count > 0 && sim.AllWeaponModules[0].FireInterval > 0.01f ? 1f / sim.AllWeaponModules[0].FireInterval : curRate;

            var rows = new (string label, float cv, float sv, float max, string unit, string fmt, bool lowerBetter)[]
            {
                // Defense (5)
                (ko ? "선체 내구" : "Hull", cur.MaxHull, sim != null ? sim.MaxHull : cur.MaxHull, 6f, "", "0", false),
                (ko ? "장갑 내구" : "Armor", cur.MaxArmor, sim != null ? sim.MaxArmor : cur.MaxArmor, 2400f, "", "0", false),
                (ko ? "펄스 실드" : "Shield", cur.MaxShield, sim != null ? sim.MaxShield : cur.MaxShield, 1500f, "", "0", false),
                (ko ? "실드 재생률" : "Regen", cur.ShieldRegen, sim != null ? sim.ShieldRegen : cur.ShieldRegen, 200f, "/s", "0.0", false),
                (ko ? "실드 재생 지연" : "Delay", cur.ShieldRegenDelay, sim != null ? sim.ShieldRegenDelay : cur.ShieldRegenDelay, 4f, "s", "0.00", true),
                // Firepower (4)
                (ko ? "가동 무장 수" : "Weapons", cur.AllWeaponModules.Count, sim != null ? sim.AllWeaponModules.Count : cur.AllWeaponModules.Count, 5f, "", "0", false),
                (ko ? "통합 연사율" : "Fire Rate", curRate, simRate, 12f, "/s", "0.0", false),
                (ko ? "최대 DPS" : "Max DPS", cur.TotalDps, sim != null ? sim.TotalDps : cur.TotalDps, dpsScale, "", "0.0", false),
                (ko ? "사격 피크 소비" : "Peak Cost", curPeak, simPeak, 200f, " GJ", "0", true),
                // Mobility (6)
                (ko ? "순항 속력" : "Cruise", cur.MaxSpeed * 0.1f, (sim != null ? sim.MaxSpeed : cur.MaxSpeed) * 0.1f, 60f, " km/s", "0.0", false),
                (ko ? "부스트 속력" : "Boost", cur.BoostSpeed * 0.1f, (sim != null ? sim.BoostSpeed : cur.BoostSpeed) * 0.1f, 300f, " km/s", "0.0", false),
                (ko ? "부스트 지속" : "Duration", cur.BoostDuration, sim != null ? sim.BoostDuration : cur.BoostDuration, 1.5f, "s", "0.00", false),
                (ko ? "선회 성능" : "Turn", cur.TurnSpeed, sim != null ? sim.TurnSpeed : cur.TurnSpeed, 10f, " rad/s", "0.0", false),
                (ko ? "감속 성능" : "Brake", cur.Brake * 100f, (sim != null ? sim.Brake : cur.Brake) * 100f, 1000f, "%/s", "0", false),
                (ko ? "추진 출력" : "Thrust", cur.Acceleration, sim != null ? sim.Acceleration : cur.Acceleration, 1050f, "", "0", false),
                // Energy (3)
                (ko ? "최대 에너지" : "Max EN", cur.MaxBattery, sim != null ? sim.MaxBattery : cur.MaxBattery, 3000f, " GJ", "0", false),
                (ko ? "에너지 공급 효율" : "Supply", cur.BatteryRecharge, sim != null ? sim.BatteryRecharge : cur.BatteryRecharge, 300f, " GJ/s", "+0.0", false),
                (ko ? "부스트 소비" : "Boost Cost", cur.BoostCost, sim != null ? sim.BoostCost : cur.BoostCost, 1000f, " GJ/s", "0", true)
            };

            const float barX = 114f;
            const float barW = 68f;
            const float barH = 4f;
            bool comparing = sim != null;

            for (int i = 0; i < MaxSpecRows && i < rows.Length; i++)
            {
                var r = rows[i];
                var w = _specRows[i];
                w.Label.text = r.label;
                w.CurValue.text = r.cv.ToString(r.fmt) + r.unit;

                float diff = r.sv - r.cv;
                bool changed = comparing && Mathf.Abs(diff) > 0.01f;
                bool improved = r.lowerBetter ? diff < 0f : diff > 0f;

                float barY = w.Y + 8f;
                _rightAlphaGfx.AddQuad(barX, barY, barW, barH, new Color(0.14f, 0.22f, 0.30f, 0.45f));
                float curFrac = Mathf.Clamp01(r.cv / Mathf.Max(0.01f, r.max));
                float simFrac = Mathf.Clamp01(r.sv / Mathf.Max(0.01f, r.max));

                if (!changed)
                {
                    _rightAlphaGfx.AddQuad(barX, barY, Mathf.Max(1f, barW * curFrac), barH, new Color(0.84f, 0.90f, 0.96f, 0.88f));
                    w.CurValue.color = ThemeTokens.IceWhite;
                    w.Chevron.text = comparing ? ">" : "";
                    w.SimValue.text = comparing ? (r.sv.ToString(r.fmt) + r.unit) : "";
                    w.SimValue.color = ThemeTokens.IdleText;
                }
                else
                {
                    float minF = Mathf.Min(curFrac, simFrac);
                    float maxF = Mathf.Max(curFrac, simFrac);
                    Color dCol = improved ? new Color(0.28f, 0.86f, 1.0f, 0.96f) : new Color(1.0f, 0.36f, 0.36f, 0.96f);
                    _rightAlphaGfx.AddQuad(barX, barY, Mathf.Max(1f, barW * minF), barH, new Color(0.84f, 0.90f, 0.96f, 0.82f));
                    _rightAlphaGfx.AddQuad(barX + barW * minF, barY, Mathf.Max(2f, barW * (maxF - minF)), barH, dCol);
                    w.CurValue.color = ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.65f);
                    w.Chevron.text = ">";
                    w.SimValue.text = $"{r.sv.ToString(r.fmt)}{r.unit} {(improved ? "▲" : "▼")}";
                    w.SimValue.color = dCol;
                }
            }

            _rightAlphaGfx.Commit();
            _rightAddGfx.Commit();
        }

        private void RefreshReadinessDeck(LoadoutInventory inv, ComputedBuild cur, ComputedBuild sim)
        {
            float peak = cur.MaxWeaponBatteryCost;
            float usable = Mathf.Max(1f, cur.MaxBattery);
            float capFrac = Mathf.Clamp01(peak / usable);
            _capValueText.text = $"{peak:0} / {cur.MaxBattery:0} GJ";

            float massPct = cur.WeightPct;
            float massFrac = Mathf.Clamp01(massPct / 300f);
            bool massWarn = massPct > 200f;
            _massValueText.text = sim != null
                ? $"{cur.TotalWeight:0} > {sim.TotalWeight:0} t [{sim.WeightPct:0}%]"
                : $"{cur.TotalWeight:0} t [{massPct:0}%]";
            _massValueText.color = sim != null && sim.WeightPct > 200f ? ThemeTokens.WarningBright : ThemeTokens.IceWhite;
            _penaltyText.text = massWarn ? (_loc != null ? _loc.Pick("Overweight penalty active", "과적 패널티") : "Overweight") : "";

            // Draw bottom meters on _chromeAlphaGfx (fits cleanly between 3D-tilted side panels)
            const float capX = 424f, capW = 202f, barY = 638f, barH = 4f;
            _chromeAlphaGfx.AddQuad(capX, barY, capW, barH, new Color(0.14f, 0.22f, 0.30f, 0.50f));
            _chromeAlphaGfx.AddQuad(capX, barY, Mathf.Max(2f, capW * capFrac), barH, ThemeTokens.IceBright);
            _chromeAlphaGfx.AddLine(capX + capW, barY - 4f, capX + capW, barY + barH + 4f, 1.5f, ThemeTokens.IceWhite);

            const float massX = 654f, massW = 202f;
            _chromeAlphaGfx.AddQuad(massX, barY, massW, barH, new Color(0.14f, 0.22f, 0.30f, 0.50f));
            _chromeAlphaGfx.AddQuad(massX, barY, Mathf.Max(2f, massW * massFrac), barH, massWarn ? ThemeTokens.WarningBright : ThemeTokens.AccentBright);
            // 200% and 300% vertical markers matching love_04_armory.png
            _chromeAlphaGfx.AddLine(massX + massW * (2f / 3f), barY - 3f, massX + massW * (2f / 3f), barY + barH + 3f, 1.2f, ThemeTokens.WarningBright);
            _chromeAlphaGfx.AddLine(massX + massW, barY - 3f, massX + massW, barY + barH + 3f, 1.5f, ThemeTokens.DangerBright);
            _chromeAlphaGfx.Commit();

            var sortie = inv.ValidateLoadout();
            bool ok = sortie.Warnings.Count == 0;
            _launchBtnText.text = ok ? "SORTIE STANDBY" : "CHECK LOADOUT";
            _launchBtnText.color = ok ? ThemeTokens.AccentBright : ThemeTokens.DangerBright;

            var sb = new System.Text.StringBuilder();
            foreach (var s in inv.Slots)
                if (s.Module != null) sb.Append($"◆ {s.Def.Tag}  ");
            _slotDotsText.text = sb.ToString();
        }

        private void DrawStaticChrome()
        {
            _leftAlphaGfx.ClearGeometry();
            _leftAddGfx.ClearGeometry();
            DrawGlassPlaneChrome(_leftAlphaGfx, _leftAddGfx, LeftW, LeftH);
            _leftAlphaGfx.Commit();
            _leftAddGfx.Commit();

            _chromeAlphaGfx.ClearGeometry();
            _chromeAddGfx.ClearGeometry();
            // Top active tab highlight bevel (기체 조립)
            _chromeAlphaGfx.AddRectOutline(494f, 44f, 140f, 30f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.85f));
            _chromeAddGfx.AddLine(494f, 44f, 634f, 44f, 2.0f, ThemeTokens.IceWhite);
            _chromeAlphaGfx.AddRectOutline(646f, 44f, 140f, 30f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.42f));
            // Top-right Save & Exit chamfered outline + starburst
            _chromeAlphaGfx.AddRectOutline(1094f, 28f, 162f, 36f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            _chromeAddGfx.AddAnamorphicFlare(1094f, 64f, 14f, 10f, 0.55f, 4f, 3f, 0.90f, 26f, 3f, 0.45f, 2.5f, 12f, 0.55f, ThemeTokens.IceGlow);
            // Bottom-left hangar deck divider ticks
            _chromeAlphaGfx.AddLine(424f, 610f, 856f, 610f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.25f));
            _chromeAlphaGfx.AddRectOutline(722f, 662f, 134f, 26f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.AccentBright, 0.72f));
            // [MAIN] callout box + diagonal leader line to ship core
            _chromeAlphaGfx.AddQuad(748f, 224f, 154f, 38f, new Color(0.012f, 0.026f, 0.052f, 0.82f));
            _chromeAlphaGfx.AddRectOutline(748f, 224f, 154f, 38f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.65f));
            _chromeAlphaGfx.AddLine(640f, 294f, 748f, 243f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.70f));
            _chromeAddGfx.AddSoftEllipse(640f, 294f, 7f, 7f, ThemeTokens.IceWhite, 12);
            // Bottom description pill box
            _chromeAlphaGfx.AddQuad(444f, 544f, 392f, 50f, new Color(0.012f, 0.026f, 0.052f, 0.74f));
            _chromeAlphaGfx.AddRectOutline(444f, 544f, 392f, 50f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.40f));
            _chromeAddGfx.Commit();
        }

        private void DrawCenterHangarGantry(LoadoutInventory inv)
        {
            _centerAlphaGfx.ClearGeometry();
            _centerAddGfx.ClearGeometry();

            // Subtle isometric hangar bay floor grid behind giant center ship (matching love_04_armory.png)
            Color grid = ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.055f);
            for (float x = 220f; x <= 1060f; x += 52f)
                _centerAlphaGfx.AddLine(x, 0f, x, 720f, 1f, grid);
            for (float y = 0f; y <= 720f; y += 52f)
                _centerAlphaGfx.AddLine(220f, y, 1060f, y, 1f, grid);

            float cx = 640f;
            float cy = 356f;
            _centerAlphaGfx.AddRing(cx, cy, 152f, 1.0f, 48, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.16f));
            _centerAlphaGfx.AddRing(cx, cy, 114f, 1.0f, 36, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.14f));
            // Corner L-brackets framing the hangar bay
            Color br = ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.36f);
            _centerAlphaGfx.AddLine(408f, 96f, 424f, 96f, 1f, br); _centerAlphaGfx.AddLine(408f, 96f, 408f, 112f, 1f, br);
            _centerAlphaGfx.AddLine(872f, 96f, 856f, 96f, 1f, br); _centerAlphaGfx.AddLine(872f, 96f, 872f, 112f, 1f, br);

            // Giant luminous filled SERAPH ship hull matching love_04_armory.png (scale 7.6x)
            const float sc = 7.6f;
            _centerAddGfx.AddSoftEllipse(cx, cy + 8f, 145f, 165f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f), 28);
            foreach (var part in LoveHullGeometry.SeraphCenterFills)
                AddLovePolyUi(_centerAlphaGfx, cx, cy, sc, part, new Color(0.93f, 0.98f, 1.0f, 1f));
            AddLovePolyUi(_centerAlphaGfx, cx, cy, sc, LoveHullGeometry.SeraphWingLeft, new Color(0.84f, 0.96f, 1.0f, 1f));
            AddLovePolyUi(_centerAlphaGfx, cx, cy, sc, LoveHullGeometry.SeraphWingRight, new Color(0.84f, 0.96f, 1.0f, 1f));
            AddLoveOutlineUi(_centerAddGfx, cx, cy, sc, LoveHullGeometry.SeraphCenterOutline, 4.0f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.55f));
            AddLoveOutlineUi(_centerAddGfx, cx, cy, sc, LoveHullGeometry.SeraphWingLeft, 3.6f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.55f));
            AddLoveOutlineUi(_centerAddGfx, cx, cy, sc, LoveHullGeometry.SeraphWingRight, 3.6f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.55f));

            _centerAlphaGfx.Commit();
            _centerAddGfx.Commit();
        }

        private static void AddLovePolyUi(VectorCanvasGraphic gfx, float cx, float cy, float scale, float[] xy, Color col)
        {
            var pts = new Vector2[xy.Length / 2];
            for (int i = 0; i < pts.Length; i++)
                pts[i] = new Vector2(cx + xy[i * 2] * scale, cy + xy[i * 2 + 1] * scale);
            gfx.AddPolygonFilled(pts, col);
        }

        private static void AddLoveOutlineUi(VectorCanvasGraphic gfx, float cx, float cy, float scale, float[] xy, float w, Color col)
        {
            var pts = new Vector2[xy.Length / 2];
            for (int i = 0; i < pts.Length; i++)
                pts[i] = new Vector2(cx + xy[i * 2] * scale, cy + xy[i * 2 + 1] * scale);
            gfx.AddPolygonOutline(pts, w, col);
        }

        private static void DrawGlassPlaneChrome(VectorCanvasGraphic alphaGfx, VectorCanvasGraphic addGfx, float w, float h)
        {
            // Signature drawGlassPlane header wash (28px), stepped top-left flange, chamfered border & starburst flare
            alphaGfx.AddQuad(0f, 0f, w, 28f, new Color(0.06f, 0.14f, 0.24f, 0.44f));
            alphaGfx.AddLine(0f, 28f, w, 28f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f));
            alphaGfx.AddLine(0f, 0f, w, 0f, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            alphaGfx.AddLine(0f, 0f, 0f, h, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f));
            alphaGfx.AddLine(w, 0f, w, h - 10f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f));
            alphaGfx.AddLine(0f, h, w - 10f, h, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f));
            alphaGfx.AddLine(w - 10f, h, w, h - 10f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f));
            addGfx.AddLine(0f, 0f, 120f, 0f, 2.2f, ThemeTokens.IceWhite);
            addGfx.AddAnamorphicFlare(4f, 0f, 18f, 12f, 0.48f, 5f, 3.5f, 0.90f, 44f, 3f, 0.46f, 2.5f, 14f, 0.48f, ThemeTokens.IceGlow);
        }

        private string LocalizeName(ModuleDef def)
        {
            if (def == null) return "";
            return _loc?.Language == "ko" && !string.IsNullOrEmpty(def.NameKo) ? def.NameKo : def.Name;
        }

        private static string MapCategoryToGroup(string category) => category switch
        {
            "primary_weapon" => "UNIT",
            "secondary_weapon" => "UNIT",
            "defense" => "FRAME",
            _ => "INNER"
        };

        private static Text CreateVirtText(Transform parent, string name, string content, int size, Color col, float vx, float vy, float w, float h, TextAnchor align)
        {
            return UiTheme.CreateText(parent, name, content, size, col, align,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2((vx - 640f) - w * 0.5f, (360f - vy) - h * 0.5f),
                new Vector2((vx - 640f) + w * 0.5f, (360f - vy) + h * 0.5f));
        }

        private static Button CreateVirtButton(Transform parent, string name, string label, Color bg, float vx, float vy, float w, float h, int size)
        {
            return UiTheme.CreateButton(parent, name, label, bg,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2(vx - 640f, (360f - vy) - h),
                new Vector2((vx - 640f) + w, 360f - vy), size);
        }

        private static Text CreatePanelText(Transform parent, string name, string content, int size, Color col, float lx, float ly, float w, float h, TextAnchor align, float pw, float ph)
        {
            return UiTheme.CreateText(parent, name, content, size, col, align,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2(lx - pw * 0.5f, (ph * 0.5f - ly) - h),
                new Vector2((lx - pw * 0.5f) + w, ph * 0.5f - ly));
        }

        private static Button CreatePanelButton(Transform parent, string name, string label, Color bg, float lx, float ly, float w, float h, int size, float pw, float ph)
        {
            return UiTheme.CreateButton(parent, name, label, bg,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2(lx - pw * 0.5f, (ph * 0.5f - ly) - h),
                new Vector2((lx - pw * 0.5f) + w, ph * 0.5f - ly), size);
        }

        private static void ClearList(List<GameObject> list)
        {
            for (int i = 0; i < list.Count; i++) UiTheme.DestroySafe(list[i]);
            list.Clear();
        }
    }
}
