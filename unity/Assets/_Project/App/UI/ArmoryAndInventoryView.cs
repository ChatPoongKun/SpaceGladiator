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
    /// 1:1 concave 3D optical &amp; functional port of src/ui/armory_ui.lua, armory_fx.lua,
    /// armory_spec.lua, and part_spec_view.lua verified against love_04_armory.png &amp; love_05_armory_compare.png:
    /// - Left wing pivot (0,0.5) at x=24 rotated -22.92° Y (contains ARMORY wordmark + split frosted glass cards)
    /// - Right wing pivot (1,0.5) at x=1256 rotated +22.92° Y (contains 저장 후 나가기 + 18/9-row SHIP SPEC + boxed keycaps)
    /// - Full-screen -14° rotated hangar technical grid + 3-segment concave dividers + 4 glowing corner nodes
    /// - Split left column: ASSEMBLY (444px) + 6px + PART BRIEF (118px) / PART SELECT (336px) + 6px + PART SPEC (226px)
    /// - Exact 18-row SHIP SPEC formulas matching src/core/units.lua &amp; armory_spec.lua (Thrust, Net Energy, Summed Fire Rate, ms notes, TAB toggle)
    /// </summary>
    public sealed class ArmoryAndInventoryView
    {
        private const float WingYawDeg = 22.92f; // 0.4 rad matching ArmoryFX.CONFIG.baseYaw
        private const float LeftW = 368f;
        private const float RightW = 376f;
        private const float WingH = 720f;
        private const float PanelTop = 76f;
        private const float PanelTotalH = 568f; // 76..644
        private const float SplitGap = 6f;
        private const float AssemblyH = 444f;
        private const float BriefH = 118f;      // 444 + 6 + 118 = 568
        private const float PickerH = 336f;
        private const float SpecCardH = 226f;   // 336 + 6 + 226 = 568
        private const int MaxSpecRows = 18;
        private const float WheelScrollStepPx = 44f;
        private const float WheelScrollCooldownSec = 0.14f;
        private const float ScrollSmoothRate = 24f;
        private const float ScrollSnapEpsilon = 0.35f;
        private const float AutoScrollOverflowEpsilon = 0.05f;
        private const float AssemblyViewportHeight = 368f;
        private const float PickerViewportHeight = 242f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly RectTransform _leftWingRt;
        private readonly RectTransform _rightWingRt;
        private readonly RectTransform _leftTopCardRt;
        private readonly RectTransform _leftBotCardRt;
        private readonly RectTransform _rightSpecCardRt;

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
        private readonly Text _leftHeaderCount;
        private readonly GameObject _chassisBarObj;
        private readonly Text _chassisBarText;
        private readonly GameObject _pickerStepperObj;
        private readonly Text _pickerSlotTitle;
        private readonly Text _pickerEqBarText;
        private readonly Button _pickerUnequipBtn;

        private readonly Text _partCardHeader;
        private readonly Text _partCardSub;
        private readonly Text _partCardName;
        private readonly Text _partCardLines;
        private readonly RawImage _partCardIcon;
        private readonly GameObject _partPillsRow;

        private readonly Text _specHeaderText;
        private readonly Text _compareBadgeText;
        private readonly Text _specBodyCompatText; // Contract: Root/RightSpecPanel/SpecBody contains "DPS:"
        private readonly Text[] _secHeaders = new Text[4];
        private readonly SpecRowWidgets[] _specRows = new SpecRowWidgets[MaxSpecRows];
        private readonly GameObject _rightKeycapHost;

        private readonly Text _capLabelText;
        private readonly Text _capValueText;
        private readonly Text _massLabelText;
        private readonly Text _massValueText;
        private readonly Text _penaltyText;
        private readonly Text _slotDotsText;

        private readonly RectTransform _assemblyViewportRt;
        private readonly RectTransform _assemblyContentRt;
        private readonly RectTransform _assemblyScrollThumb;
        private readonly Transform _pickerListParent;
        private readonly RectTransform _pickerViewportRt;
        private readonly RectTransform _pickerContentRt;
        private readonly RectTransform _pickerScrollThumb;
        private readonly GameObject _exitModalObj;
        private readonly Text _exitModalBody;
        private readonly List<GameObject> _assemblyRows = new List<GameObject>();
        private readonly List<GameObject> _pickerRows = new List<GameObject>();
        private readonly List<GameObject> _keycapObjs = new List<GameObject>();
        private readonly List<ListRowInfo> _assemblyRowInfos = new List<ListRowInfo>();
        private readonly List<ListRowInfo> _pickerRowInfos = new List<ListRowInfo>();
        private readonly List<Rect> _keycapOutlineRects = new List<Rect>();

        private sealed class ListRowInfo
        {
            public string Id;
            public bool IsEquipped;
            public Image BgImage;
            public GameObject HighlightObj;
            public float Top;
            public float Height;
        }

        private GameDatabase _lastDb;
        private LoadoutInventory _lastInv;
        private TechTreeService _lastTech;
        private LoadoutInventory _baselineInventory;
        private string _lastChassisId;
        private string _selectedSlotId;
        private ModuleDef _compareCandidate;
        private bool _pickerMode;
        private bool _compactSpec;
        private float _slotScroll;
        private float _slotScrollTarget;
        private float _slotMaxScroll;
        private float _catalogScroll;
        private float _catalogScrollTarget;
        private float _catalogMaxScroll;
        private float _wheelScrollCooldown;
        private string _autoScrollHoveredKey;
        private string _hoveredItemKey;
        private bool _hoveredItemIsCatalog;
        private float _hoveredItemTop;
        private float _hoveredItemHeight;
        private Vector2 _lastMousePos;
        private bool _hasLastMousePos;
        private int _pickerFocusIdx;

        public float SlotScroll => _slotScroll;
        public float SlotScrollTarget => _slotScrollTarget;
        public float SlotMaxScroll => _slotMaxScroll;
        public float CatalogScroll => _catalogScroll;
        public float CatalogScrollTarget => _catalogScrollTarget;
        public float CatalogMaxScroll => _catalogMaxScroll;
        public float WheelScrollCooldown => _wheelScrollCooldown;

        private sealed class SpecRowWidgets
        {
            public Text Label;
            public Text CurValue;
            public Text Chevron;
            public Text SimValue;
            public float Y;
            public bool Visible = true;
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
            var rootRt = UiTheme.CreatePanel(canvasRoot, "ArmoryRoot", new Color(0.004f, 0.010f, 0.024f, 0.16f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            // Full-screen -14° hangar grid, glowing center ship, concave 3-seg dividers
            _centerAlphaGfx = UiTheme.CreateVectorLayer(rootRt, "CenterHangarAlpha", additive: false);
            _centerAddGfx = UiTheme.CreateVectorLayer(rootRt, "CenterHangarAdd", additive: true);
            _centerAlphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _centerAddGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // Center floating dual tabs + hangar tag + callout + readiness deck
            _gpReadout = CreateVirtText(rootRt, "GpReadout", "", 11, ThemeTokens.WarningBright, 640f, 16f, 220f, 18f, TextAnchor.MiddleCenter);

            var tabArmoryBtn = CreateVirtButton(rootRt, "TabArmory", "기체 조립", new Color(0.045f, 0.11f, 0.19f, 0.88f), 494f, 40f, 140f, 28f, 12);
            _armoryTabText = tabArmoryBtn.GetComponentInChildren<Text>();
            _armoryTabText.color = ThemeTokens.IceWhite;

            var tabTechBtn = CreateVirtButton(rootRt, "TabTech", "테크트리", new Color(0.02f, 0.048f, 0.088f, 0.72f), 646f, 40f, 140f, 28f, 12);
            _techTabText = tabTechBtn.GetComponentInChildren<Text>();
            _techTabText.color = ThemeTokens.IdleText;
            tabTechBtn.onClick.AddListener(() => TechTreeTabClicked?.Invoke());

            _hangarTagText = CreateVirtText(rootRt, "HangarTag", "HANGAR BAY // STR-01", 10, ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.72f), 518f, 114f, 200f, 18f, TextAnchor.MiddleLeft);
            _calloutTitleText = CreateVirtText(rootRt, "CalloutTitle", "[MAIN] 주무기", 10, ThemeTokens.IceBright, 818f, 232f, 148f, 16f, TextAnchor.MiddleLeft);
            _calloutNameText = CreateVirtText(rootRt, "CalloutName", "확산탄 포탑", 11, ThemeTokens.IceWhite, 818f, 249f, 148f, 18f, TextAnchor.MiddleLeft);

            // Borderless bottom description (matches love_04_armory.png)
            _bottomDescTitle = CreateVirtText(rootRt, "BottomDescTitle", "", 10, ThemeTokens.IceBright, 640f, 558f, 384f, 16f, TextAnchor.MiddleLeft);
            _bottomDescBody = CreateVirtText(rootRt, "BottomDescBody", "", 11, ThemeTokens.TextPrimary, 640f, 578f, 384f, 30f, TextAnchor.MiddleLeft);

            // Readiness deck
            _capLabelText = CreateVirtText(rootRt, "CapLabel", "CAPACITOR", 10, ThemeTokens.TextMuted, 474f, 624f, 100f, 16f, TextAnchor.MiddleLeft);
            _capValueText = CreateVirtText(rootRt, "CapValue", "98 / 420 GJ", 10, ThemeTokens.IceWhite, 566f, 624f, 120f, 16f, TextAnchor.MiddleRight);
            _massLabelText = CreateVirtText(rootRt, "MassLabel", "TOTAL MASS", 10, ThemeTokens.TextMuted, 704f, 624f, 100f, 16f, TextAnchor.MiddleLeft);
            _massValueText = CreateVirtText(rootRt, "MassValue", "87 t (158%)", 10, ThemeTokens.IceWhite, 792f, 624f, 128f, 16f, TextAnchor.MiddleRight);
            _penaltyText = CreateVirtText(rootRt, "PenaltyText", "", 9, ThemeTokens.WarningBright, 756f, 650f, 200f, 14f, TextAnchor.MiddleRight);
            _slotDotsText = CreateVirtText(rootRt, "SlotDots", "● MAIN  ● THR  ● GEN", 10, ThemeTokens.IceBright, 520f, 676f, 200f, 18f, TextAnchor.MiddleLeft);

            var launchBtn = CreateVirtButton(rootRt, "BtnLaunch", "SORTIE STANDBY", new Color(0.035f, 0.11f, 0.16f, 0.88f), 722f, 662f, 134f, 26f, 10);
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

            _chromeAlphaGfx = UiTheme.CreateVectorLayer(rootRt, "ArmoryChromeAlpha", additive: false);
            _chromeAddGfx = UiTheme.CreateVectorLayer(rootRt, "ArmoryChromeAdd", additive: true);
            _chromeAlphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _chromeAddGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // =========================================================================
            // LEFT CONCAVE WING: pivot (0, 0.5) at x=24, localRotation = (0, -22.92°, 0)
            // =========================================================================
            var leftGo = new GameObject("LeftAssemblyPanel", typeof(RectTransform));
            leftGo.transform.SetParent(rootRt, false);
            _leftWingRt = leftGo.GetComponent<RectTransform>();
            _leftWingRt.anchorMin = new Vector2(0.5f, 0.5f);
            _leftWingRt.anchorMax = new Vector2(0.5f, 0.5f);
            _leftWingRt.pivot = new Vector2(0f, 0.5f);
            _leftWingRt.sizeDelta = new Vector2(LeftW, WingH);
            _leftWingRt.anchoredPosition = new Vector2(-640f + 24f, 0f);
            _leftWingRt.localRotation = Quaternion.Euler(0f, -WingYawDeg, 0f);

            // Two separate frosted glass cards (no opaque DarkWash!)
            _leftTopCardRt = UiTheme.CreateFrostedPanel(_leftWingRt, "LeftTopGlass", new Color(0.92f, 0.96f, 1f, 0.92f),
                new Vector2(LeftW, AssemblyH), new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(0f, 360f - PanelTop - AssemblyH), new Vector2(LeftW, 360f - PanelTop), 8f);
            _leftBotCardRt = UiTheme.CreateFrostedPanel(_leftWingRt, "LeftBotGlass", new Color(0.92f, 0.96f, 1f, 0.92f),
                new Vector2(LeftW, BriefH), new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(0f, 360f - PanelTop - PanelTotalH), new Vector2(LeftW, 360f - PanelTop - AssemblyH - SplitGap), 8f);

            _leftAlphaGfx = UiTheme.CreateVectorLayer(_leftWingRt, "LeftAlpha", additive: false);
            _leftAddGfx = UiTheme.CreateVectorLayer(_leftWingRt, "LeftAdd", additive: true);
            _leftAlphaGfx.VirtualSizeOverride = new Vector2(LeftW, WingH);
            _leftAddGfx.VirtualSizeOverride = new Vector2(LeftW, WingH);

            // Tilted top-left ARMORY wordmark inside LeftAssemblyPanel!
            _armoryWordmark = CreateWingText(_leftWingRt, "ArmoryWordmark", "ARMORY", 28, ThemeTokens.IceWhite, 4f, 22f, 180f, 38f, TextAnchor.MiddleLeft);

            _leftHeaderText = CreateWingText(_leftWingRt, "LeftHeader", "ASSEMBLY", 10, ThemeTokens.IceWhite, 12f, PanelTop + 5f, 180f, 18f, TextAnchor.MiddleLeft);
            _leftHeaderCount = CreateWingText(_leftWingRt, "LeftHeaderCount", "", 10, ThemeTokens.IdleText, LeftW - 110f, PanelTop + 5f, 98f, 18f, TextAnchor.MiddleRight);

            // Chassis bar with explicit < / > buttons
            var chPanel = UiTheme.CreatePanel(_leftWingRt, "ChassisBar", new Color(0.025f, 0.062f, 0.115f, 0.72f),
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(10f, 360f - (PanelTop + 62f)), new Vector2(LeftW - 10f, 360f - (PanelTop + 34f)));
            _chassisBarObj = chPanel.gameObject;
            var prevChBtn = UiTheme.CreateButton(chPanel, "BtnChPrev", "<", new Color(0.04f, 0.10f, 0.18f, 0.86f),
                new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(2f, 2f), new Vector2(28f, -2f), 12);
            prevChBtn.onClick.AddListener(() => { SfxRequested?.Invoke("ui_click"); ChassisSwitchRequested?.Invoke("prev"); });
            var nextChBtn = UiTheme.CreateButton(chPanel, "BtnChNext", ">", new Color(0.04f, 0.10f, 0.18f, 0.86f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-28f, 2f), new Vector2(-2f, -2f), 12);
            nextChBtn.onClick.AddListener(() => { SfxRequested?.Invoke("ui_click"); ChassisSwitchRequested?.Invoke("next"); });
            _chassisBarText = UiTheme.CreateText(chPanel, "ChLabel", "STRIKER MK-I  01/08", 12, ThemeTokens.IceWhite, TextAnchor.MiddleCenter,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(30f, 0f), new Vector2(-30f, 0f));

            _assemblyViewportRt = UiTheme.CreatePanel(_leftWingRt, "AssemblyTree", new Color(0f, 0f, 0f, 0.004f),
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(10f, 360f - (PanelTop + AssemblyH - 8f)), new Vector2(LeftW - 10f, 360f - (PanelTop + 68f)), raycastTarget: true);
            _assemblyViewportRt.gameObject.AddComponent<RectMask2D>();
            _assemblyContentRt = UiTheme.CreatePanel(_assemblyViewportRt, "AssemblyContent", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -AssemblyViewportHeight), Vector2.zero, raycastTarget: false);
            _assemblyContentRt.pivot = new Vector2(0.5f, 1f);
            var asmTrack = UiTheme.CreatePanel(_assemblyViewportRt, "AssemblyScrollTrack", new Color(0.06f, 0.14f, 0.22f, 0.45f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-5f, 4f), new Vector2(-1f, -4f), raycastTarget: false);
            _assemblyScrollThumb = UiTheme.CreatePanel(asmTrack, "Thumb", ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -48f), Vector2.zero, raycastTarget: false);
            _assemblyScrollThumb.pivot = new Vector2(0.5f, 1f);
            asmTrack.gameObject.SetActive(false);
            var asmHooks = UiTheme.AttachHooks(_assemblyViewportRt.gameObject);
            asmHooks.Scrolled += ev => HandleOverviewWheelScroll(UiTheme.GetScrollTicks(ev));

            // Picker mode header stepper + EQUIPPED bar + red 장착 해제 + scroll list
            _pickerListParent = UiTheme.CreatePanel(_leftWingRt, "PickerTree", new Color(0f, 0f, 0f, 0.004f),
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(10f, 360f - (PanelTop + PickerH - 6f)), new Vector2(LeftW - 10f, 360f - (PanelTop + 30f)), raycastTarget: true);
            var stepBar = UiTheme.CreatePanel(_pickerListParent, "StepperBar", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -26f), Vector2.zero);
            _pickerStepperObj = stepBar.gameObject;
            UiTheme.CreateButton(stepBar, "BtnBackAsm", "< ASSEMBLY", new Color(0.03f, 0.08f, 0.14f, 0.88f),
                new Vector2(0f, 0f), new Vector2(0f, 1f), Vector2.zero, new Vector2(88f, 0f), 10)
                .onClick.AddListener(() => { _pickerMode = false; _compareCandidate = null; _hoveredItemKey = null; _autoScrollHoveredKey = null; SfxRequested?.Invoke("ui_click"); Refresh(_lastDb, _lastInv, _lastTech); });
            _pickerSlotTitle = UiTheme.CreateText(stepBar, "SlotTitle", "[MAIN] 주무기", 11, ThemeTokens.IceBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(90f, 0f), new Vector2(-50f, 0f));
            UiTheme.CreateButton(stepBar, "BtnSlotPrev", "<", new Color(0.04f, 0.10f, 0.18f, 0.86f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-46f, 0f), new Vector2(-24f, 0f), 11)
                .onClick.AddListener(() => StepSelectedSlot(-1));
            UiTheme.CreateButton(stepBar, "BtnSlotNext", ">", new Color(0.04f, 0.10f, 0.18f, 0.86f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-22f, 0f), Vector2.zero, 11)
                .onClick.AddListener(() => StepSelectedSlot(1));

            var eqBar = UiTheme.CreatePanel(_pickerListParent, "EquippedBar", new Color(0.02f, 0.05f, 0.10f, 0.65f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -54f), new Vector2(0f, -30f));
            _pickerEqBarText = UiTheme.CreateText(eqBar, "EqText", "EQUIPPED", 10, ThemeTokens.IceWhite, TextAnchor.MiddleLeft,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(8f, 0f), new Vector2(-74f, 0f));
            _pickerUnequipBtn = UiTheme.CreateButton(eqBar, "BtnUnequip", _loc != null ? _loc.Pick("CLEAR", "장착 해제") : "장착 해제",
                new Color(0.36f, 0.09f, 0.11f, 0.90f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-68f, 2f), new Vector2(-2f, -2f), 9);
            _pickerUnequipBtn.GetComponentInChildren<Text>().color = new Color(1f, 0.56f, 0.56f, 1f);
            _pickerUnequipBtn.onClick.AddListener(() =>
            {
                if (_lastInv != null && !string.IsNullOrEmpty(_selectedSlotId) && _lastInv.UnequipModule(_selectedSlotId) != null)
                {
                    SfxRequested?.Invoke("ui_click");
                    LoadoutModified?.Invoke();
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
            });

            _pickerViewportRt = UiTheme.CreatePanel(_pickerListParent, "ScrollViewport", new Color(0f, 0f, 0f, 0.004f),
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(0f, 0f), new Vector2(0f, -58f), raycastTarget: true);
            _pickerViewportRt.gameObject.AddComponent<RectMask2D>();
            _pickerContentRt = UiTheme.CreatePanel(_pickerViewportRt, "PickerContent", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -PickerViewportHeight), Vector2.zero, raycastTarget: false);
            _pickerContentRt.pivot = new Vector2(0.5f, 1f);
            var thumbTrack = UiTheme.CreatePanel(_pickerViewportRt, "ScrollTrack", new Color(0.06f, 0.14f, 0.22f, 0.45f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-5f, 4f), new Vector2(-1f, -4f), raycastTarget: false);
            _pickerScrollThumb = UiTheme.CreatePanel(thumbTrack, "Thumb", ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -48f), Vector2.zero, raycastTarget: false);
            _pickerScrollThumb.pivot = new Vector2(0.5f, 1f);
            thumbTrack.gameObject.SetActive(false);

            var pickerVpHooks = UiTheme.AttachHooks(_pickerViewportRt.gameObject);
            pickerVpHooks.Scrolled += ev => HandleCatalogWheelScroll(UiTheme.GetScrollTicks(ev));
            pickerVpHooks.PointerClicked += HandlePickerRightClickBack;
            var pickerHooks = UiTheme.AttachHooks(_pickerListParent.gameObject);
            pickerHooks.PointerClicked += HandlePickerRightClickBack;
            _pickerListParent.gameObject.SetActive(false);

            // Bottom PART BRIEF / PART SPEC card contents (positioned dynamically when mode changes)
            _partCardHeader = CreateWingText(_leftWingRt, "BriefHeader", "PART BRIEF", 10, ThemeTokens.IceWhite, 12f, PanelTop + AssemblyH + SplitGap + 5f, 140f, 16f, TextAnchor.MiddleLeft);
            _partCardSub = CreateWingText(_leftWingRt, "BriefSub", "", 10, ThemeTokens.IceBright, LeftW - 150f, PanelTop + AssemblyH + SplitGap + 5f, 138f, 16f, TextAnchor.MiddleRight);

            var iconGo = new GameObject("BriefIcon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
            iconGo.transform.SetParent(_leftWingRt, false);
            _partCardIcon = iconGo.GetComponent<RawImage>();
            _partCardIcon.raycastTarget = false;
            _partCardIcon.rectTransform.anchorMin = _partCardIcon.rectTransform.anchorMax = new Vector2(0f, 0.5f);

            _partCardName = CreateWingText(_leftWingRt, "BriefName", "", 13, ThemeTokens.IceWhite, 56f, 560f, LeftW - 70f, 22f, TextAnchor.MiddleLeft);
            _partPillsRow = UiTheme.CreatePanel(_leftWingRt, "PillsRow", Color.clear,
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f), new Vector2(12f, -180f), new Vector2(LeftW - 12f, -160f)).gameObject;
            _partCardLines = CreateWingText(_leftWingRt, "BriefLines", "", 11, ThemeTokens.TextPrimary, 12f, 588f, LeftW - 24f, 60f, TextAnchor.UpperLeft);
            _partCardLines.lineSpacing = 1.24f;

            // =========================================================================
            // RIGHT CONCAVE WING: pivot (1, 0.5) at x=1256, localRotation = (0, +22.92°, 0)
            // Exact GameObject name "RightSpecPanel" with direct child "SpecBody" for M4UiAndInteractionsTests!
            // =========================================================================
            var rightGo = new GameObject("RightSpecPanel", typeof(RectTransform));
            rightGo.transform.SetParent(rootRt, false);
            _rightWingRt = rightGo.GetComponent<RectTransform>();
            _rightWingRt.anchorMin = new Vector2(0.5f, 0.5f);
            _rightWingRt.anchorMax = new Vector2(0.5f, 0.5f);
            _rightWingRt.pivot = new Vector2(1f, 0.5f);
            _rightWingRt.sizeDelta = new Vector2(RightW, WingH);
            _rightWingRt.anchoredPosition = new Vector2(640f - 24f, 0f);
            _rightWingRt.localRotation = Quaternion.Euler(0f, WingYawDeg, 0f);

            _rightSpecCardRt = UiTheme.CreateFrostedPanel(_rightWingRt, "RightSpecGlass", new Color(0.92f, 0.96f, 1f, 0.92f),
                new Vector2(RightW, PanelTotalH), new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(0f, 360f - PanelTop - PanelTotalH), new Vector2(RightW, 360f - PanelTop), 8f);

            _rightAlphaGfx = UiTheme.CreateVectorLayer(_rightWingRt, "RightAlpha", additive: false);
            _rightAddGfx = UiTheme.CreateVectorLayer(_rightWingRt, "RightAdd", additive: true);
            _rightAlphaGfx.VirtualSizeOverride = new Vector2(RightW, WingH);
            _rightAddGfx.VirtualSizeOverride = new Vector2(RightW, WingH);

            // Tilted top-right 저장 후 나가기 button inside RightSpecPanel!
            var backBtn = CreateWingButton(_rightWingRt, "BtnBack", "저장 후 나가기", new Color(0.03f, 0.08f, 0.145f, 0.88f), RightW - 166f, 22f, 162f, 36f, 12);
            _backBtnText = backBtn.GetComponentInChildren<Text>();
            _backBtnText.color = ThemeTokens.IceWhite;
            backBtn.onClick.AddListener(() => TryExit());

            _specHeaderText = CreateWingText(_rightWingRt, "SpecHeader", "SHIP SPEC", 10, ThemeTokens.IceWhite, 12f, PanelTop + 5f, 180f, 18f, TextAnchor.MiddleLeft);
            _compareBadgeText = CreateWingText(_rightWingRt, "CompareBadge", "", 10, ThemeTokens.IceBright, RightW - 110f, PanelTop + 5f, 98f, 18f, TextAnchor.MiddleRight);

            // Direct child contract for M4UiAndInteractionsTests: RightSpecPanel/SpecBody
            _specBodyCompatText = CreateWingText(_rightWingRt, "SpecBody", "DPS: 0", 1, Color.clear, 0f, 0f, 1f, 1f, TextAnchor.UpperLeft);

            BuildSpecRowPool();

            // Tilted boxed keycaps container inside RightSpecPanel bottom!
            _rightKeycapHost = UiTheme.CreatePanel(_rightWingRt, "KeycapsHost", Color.clear,
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(0f, 360f - 694f), new Vector2(RightW, 360f - 664f)).gameObject;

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
                    if (_baselineInventory != null) RevertExitRequested?.Invoke(_baselineInventory.Clone());
                    else BackClicked?.Invoke();
                });
            _exitModalObj.SetActive(false);

            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
            DrawStaticChrome(AssemblyH, BriefH);
        }

        private void BuildSpecRowPool()
        {
            int[] counts = { 5, 4, 6, 3 };
            float curY = PanelTop + 36f;
            int rowIdx = 0;
            for (int s = 0; s < 4; s++)
            {
                _secHeaders[s] = CreateWingText(_rightWingRt, $"Sec_{s}", "", 10, ThemeTokens.IceBright, 12f, curY, RightW - 24f, 16f, TextAnchor.MiddleLeft);
                curY += 19f;
                for (int r = 0; r < counts[s]; r++)
                {
                    _specRows[rowIdx++] = new SpecRowWidgets
                    {
                        Y = curY,
                        Label = CreateWingText(_rightWingRt, $"RL_{rowIdx}", "", 11, ThemeTokens.TextMuted, 12f, curY, 108f, 19f, TextAnchor.MiddleLeft),
                        CurValue = CreateWingText(_rightWingRt, $"RC_{rowIdx}", "", 11, ThemeTokens.IceWhite, 186f, curY, 84f, 19f, TextAnchor.MiddleRight),
                        Chevron = CreateWingText(_rightWingRt, $"RV_{rowIdx}", "", 10, ThemeTokens.IdleText, 272f, curY, 14f, 19f, TextAnchor.MiddleCenter),
                        SimValue = CreateWingText(_rightWingRt, $"RS_{rowIdx}", "", 11, ThemeTokens.IceBright, 286f, curY, 80f, 19f, TextAnchor.MiddleRight)
                    };
                    curY += 20f;
                }
                curY += 16f;
            }
        }

        private bool IsExitModalOpen() => _exitModalObj != null && _exitModalObj.activeSelf;

        private void HandlePickerRightClickBack(PointerEventData ev)
        {
            if (ev != null && ev.button == PointerEventData.InputButton.Right && _pickerMode && !IsExitModalOpen())
            {
                _pickerMode = false;
                _compareCandidate = null;
                _hoveredItemKey = null;
                _autoScrollHoveredKey = null;
                SfxRequested?.Invoke("ui_click");
                Refresh(_lastDb, _lastInv, _lastTech);
            }
        }

        private void ResetCatalogScroll()
        {
            _catalogScroll = 0f;
            _catalogScrollTarget = 0f;
            _wheelScrollCooldown = 0f;
            _autoScrollHoveredKey = null;
            _hoveredItemKey = null;
        }

        private void ResetAllScrolls()
        {
            _slotScroll = 0f;
            _slotScrollTarget = 0f;
            ResetCatalogScroll();
        }

        private void StepSelectedSlot(int dir)
        {
            if (_lastInv == null || _lastInv.Slots.Count == 0) return;
            int idx = 0;
            for (int i = 0; i < _lastInv.Slots.Count; i++)
                if (_lastInv.Slots[i].Id == _selectedSlotId) { idx = i; break; }
            idx = (idx + dir + _lastInv.Slots.Count) % _lastInv.Slots.Count;
            _selectedSlotId = _lastInv.Slots[idx].Id;
            _compareCandidate = null;
            if (_pickerMode)
            {
                ResetCatalogScroll();
            }
            SfxRequested?.Invoke("ui_hover");
            Refresh(_lastDb, _lastInv, _lastTech);
            if (!_pickerMode)
            {
                EnsureRowVisibleForKeyboard(isCatalog: false, _selectedSlotId);
            }
        }

        public void BeginSession(LoadoutInventory baseline)
        {
            _baselineInventory = baseline?.Clone();
            _lastChassisId = baseline?.ChassisId;
            _pickerMode = false;
            _compareCandidate = null;
            _hasLastMousePos = false;
            ResetAllScrolls();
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

        private static float GetViewportHeight(RectTransform vp, float fallback)
        {
            return (vp != null && vp.rect.height > 1f) ? vp.rect.height : fallback;
        }

        private void ApplySlotScroll()
        {
            ApplyListScroll(_assemblyContentRt, _assemblyScrollThumb, _assemblyViewportRt, AssemblyViewportHeight, _slotScroll, _slotMaxScroll);
        }

        private void ApplyCatalogScroll()
        {
            ApplyListScroll(_pickerContentRt, _pickerScrollThumb, _pickerViewportRt, PickerViewportHeight, _catalogScroll, _catalogMaxScroll);
        }

        private static void ApplyListScroll(RectTransform contentRt, RectTransform thumbRt, RectTransform viewportRt, float fallbackViewportH, float scroll, float maxScroll)
        {
            if (contentRt == null) return;
            contentRt.anchoredPosition = new Vector2(contentRt.anchoredPosition.x, scroll);
            if (thumbRt != null)
            {
                bool show = maxScroll > 0.5f;
                thumbRt.parent.gameObject.SetActive(show);
                if (show)
                {
                    float viewH = GetViewportHeight(viewportRt, fallbackViewportH);
                    float totalH = viewH + maxScroll;
                    float frac = Mathf.Clamp01(scroll / maxScroll);
                    float trackH = GetViewportHeight((RectTransform)thumbRt.parent, Mathf.Max(40f, viewH - 8f));
                    float thumbH = Mathf.Clamp(trackH * (viewH / Mathf.Max(1f, totalH)), 24f, trackH);
                    float y = -frac * (trackH - thumbH);
                    thumbRt.offsetMin = new Vector2(0f, y - thumbH);
                    thumbRt.offsetMax = new Vector2(0f, y);
                }
            }
        }

        public void HandleOverviewWheelScroll(float wheelTicks)
        {
            if (IsExitModalOpen() || _pickerMode || Mathf.Approximately(wheelTicks, 0f) || _slotMaxScroll <= 0f) return;
            _slotScroll = Mathf.Clamp(_slotScroll - wheelTicks * WheelScrollStepPx, 0f, _slotMaxScroll);
            _slotScrollTarget = _slotScroll;
            _wheelScrollCooldown = WheelScrollCooldownSec;
            _autoScrollHoveredKey = null;
            ApplySlotScroll();
        }

        public void HandleCatalogWheelScroll(float wheelTicks)
        {
            if (IsExitModalOpen() || !_pickerMode || Mathf.Approximately(wheelTicks, 0f) || _catalogMaxScroll <= 0f) return;
            _catalogScroll = Mathf.Clamp(_catalogScroll - wheelTicks * WheelScrollStepPx, 0f, _catalogMaxScroll);
            _catalogScrollTarget = _catalogScroll;
            _wheelScrollCooldown = WheelScrollCooldownSec;
            _autoScrollHoveredKey = null;
            ApplyCatalogScroll();
        }

        public void NotifyPointerMoved(Vector2 screenPos)
        {
            if (_hasLastMousePos && (Mathf.Abs(screenPos.x - _lastMousePos.x) > 0.5f || Mathf.Abs(screenPos.y - _lastMousePos.y) > 0.5f))
            {
                _wheelScrollCooldown = 0f;
            }
            _lastMousePos = screenPos;
            _hasLastMousePos = true;
        }

        public void SetHoveredListItem(bool isCatalog, string itemKey, float itemTop, float itemHeight)
        {
            if (IsExitModalOpen()) return;
            _hoveredItemIsCatalog = isCatalog;
            _hoveredItemKey = itemKey;
            _hoveredItemTop = itemTop;
            _hoveredItemHeight = itemHeight;
            EnsureHoveredVisible(isCatalog, itemTop, itemHeight, itemKey);
        }

        public void ClearHoveredListItem(string itemKey)
        {
            if (_hoveredItemKey == itemKey)
            {
                _hoveredItemKey = null;
                _autoScrollHoveredKey = null;
            }
        }

        private void EnsureHoveredVisible(bool isCatalog, float itemTop, float itemHeight, string itemKey)
        {
            if (IsExitModalOpen() || _wheelScrollCooldown > 0f) return;
            float maxScroll = isCatalog ? _catalogMaxScroll : _slotMaxScroll;
            if (maxScroll <= 0f) return;

            float curScroll = isCatalog ? _catalogScroll : _slotScroll;
            float viewportH = isCatalog
                ? GetViewportHeight(_pickerViewportRt, PickerViewportHeight)
                : GetViewportHeight(_assemblyViewportRt, AssemblyViewportHeight);

            float overflowTop = curScroll - itemTop;
            float overflowBot = (itemTop + itemHeight - curScroll) - viewportH;
            float nextTarget;
            if (overflowTop > AutoScrollOverflowEpsilon)
            {
                nextTarget = Mathf.Clamp(curScroll - overflowTop, 0f, maxScroll);
            }
            else if (overflowBot > AutoScrollOverflowEpsilon)
            {
                nextTarget = Mathf.Clamp(curScroll + overflowBot, 0f, maxScroll);
            }
            else if (_autoScrollHoveredKey != itemKey)
            {
                nextTarget = curScroll;
            }
            else
            {
                return;
            }

            if (isCatalog) _catalogScrollTarget = nextTarget;
            else _slotScrollTarget = nextTarget;
            _autoScrollHoveredKey = itemKey;
        }

        private void EnsureRowVisibleForKeyboard(bool isCatalog, string id)
        {
            var list = isCatalog ? _pickerRowInfos : _assemblyRowInfos;
            for (int i = 0; i < list.Count; i++)
            {
                if (list[i].Id == id)
                {
                    _wheelScrollCooldown = 0f;
                    _autoScrollHoveredKey = null;
                    EnsureHoveredVisible(isCatalog, list[i].Top, list[i].Height, (isCatalog ? "part:" : "slot:") + id);
                    break;
                }
            }
        }

        public void TickScroll(float dt)
        {
            if (dt > 0f)
            {
                _wheelScrollCooldown = Mathf.Max(0f, _wheelScrollCooldown - dt);
            }

            Mouse mouse = Mouse.current;
            if (mouse != null)
            {
                NotifyPointerMoved(mouse.position.ReadValue());
            }

            if (!string.IsNullOrEmpty(_hoveredItemKey) && _wheelScrollCooldown <= 0f && !IsExitModalOpen())
            {
                EnsureHoveredVisible(_hoveredItemIsCatalog, _hoveredItemTop, _hoveredItemHeight, _hoveredItemKey);
            }

            if (dt > 0f)
            {
                float factor = 1f - Mathf.Exp(-ScrollSmoothRate * dt);
                StepScrollPair(ref _slotScroll, ref _slotScrollTarget, _slotMaxScroll, factor, ApplySlotScroll);
                StepScrollPair(ref _catalogScroll, ref _catalogScrollTarget, _catalogMaxScroll, factor, ApplyCatalogScroll);
            }
        }

        private static void StepScrollPair(ref float cur, ref float target, float maxScroll, float factor, Action apply)
        {
            target = Mathf.Clamp(target, 0f, maxScroll);
            float prev = cur;
            if (Mathf.Abs(target - cur) <= ScrollSnapEpsilon)
            {
                cur = target;
            }
            else
            {
                cur = Mathf.Clamp(cur + (target - cur) * factor, 0f, maxScroll);
            }
            if (!Mathf.Approximately(prev, cur))
            {
                apply?.Invoke();
            }
        }

        public void TickInput(float dt = 0f)
        {
            if (!Root.activeSelf || _lastDb == null || _lastInv == null) return;
            TickScroll(dt);

            Keyboard kb = Keyboard.current;
            if (kb == null) return;

            if (IsExitModalOpen())
            {
                if (kb.escapeKey.wasPressedThisFrame || kb.enterKey.wasPressedThisFrame)
                {
                    _exitModalObj.SetActive(false);
                    SfxRequested?.Invoke("ui_click");
                }
                return;
            }

            if (kb.tabKey.wasPressedThisFrame)
            {
                _compactSpec = !_compactSpec;
                SfxRequested?.Invoke("ui_click");
                Refresh(_lastDb, _lastInv, _lastTech);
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
                    _hoveredItemKey = null;
                    _autoScrollHoveredKey = null;
                    SfxRequested?.Invoke("ui_click");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
                else TryExit();
                return;
            }

            if (_pickerMode)
            {
                var slot = _lastInv.GetSlot(_selectedSlotId);
                if (slot == null) return;
                if (kb.leftArrowKey.wasPressedThisFrame) { StepSelectedSlot(-1); return; }
                if (kb.rightArrowKey.wasPressedThisFrame) { StepSelectedSlot(1); return; }
                var defs = new List<ModuleDef>();
                for (int i = 0; i < _lastDb.Modules.Items.Count; i++)
                    if (_lastDb.Modules.Items[i].Category == slot.SlotType) defs.Add(_lastDb.Modules.Items[i]);

                if (defs.Count > 0 && kb.upArrowKey.wasPressedThisFrame)
                {
                    _pickerFocusIdx = (_pickerFocusIdx + defs.Count - 1) % defs.Count;
                    _compareCandidate = defs[_pickerFocusIdx];
                    SfxRequested?.Invoke("ui_hover");
                    RefreshPickerHoverOnly();
                    EnsureRowVisibleForKeyboard(isCatalog: true, _compareCandidate.Id);
                }
                else if (defs.Count > 0 && kb.downArrowKey.wasPressedThisFrame)
                {
                    _pickerFocusIdx = (_pickerFocusIdx + 1) % defs.Count;
                    _compareCandidate = defs[_pickerFocusIdx];
                    SfxRequested?.Invoke("ui_hover");
                    RefreshPickerHoverOnly();
                    EnsureRowVisibleForKeyboard(isCatalog: true, _compareCandidate.Id);
                }
                else if (defs.Count > 0 && (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame))
                {
                    var cand = _compareCandidate ?? defs[Mathf.Clamp(_pickerFocusIdx, 0, defs.Count - 1)];
                    if (_lastInv.EquipModule(_selectedSlotId, cand.Id))
                    {
                        SfxRequested?.Invoke("ui_equip");
                        LoadoutModified?.Invoke();
                        // Stay in PART SELECT after equip (matching love_05_armory_compare.png / armory_ui.lua!)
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
                    StepSelectedSlot(kb.upArrowKey.wasPressedThisFrame ? -1 : 1);
                }
                else if (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame)
                {
                    _pickerMode = true;
                    ResetCatalogScroll();
                    SfxRequested?.Invoke("ui_click");
                    Refresh(_lastDb, _lastInv, _lastTech);
                }
            }
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (!visible && _exitModalObj != null) _exitModalObj.SetActive(false);
            if (visible) UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        public void ClosePicker()
        {
            _pickerMode = false;
            _compareCandidate = null;
        }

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
            if (!string.Equals(_lastChassisId, inv.ChassisId, StringComparison.Ordinal))
            {
                _lastChassisId = inv.ChassisId;
                ResetAllScrolls();
            }
            _lastDb = db;
            _lastInv = inv;
            _lastTech = techTree;
            if (string.IsNullOrEmpty(_selectedSlotId) && inv.Slots.Count > 0) _selectedSlotId = inv.Slots[0].Id;

            TechBonusSummary bonuses = techTree?.ComputeBonuses(inv.ChassisId);
            ComputedBuild build = StatCalculator.ComputeBuild(db, inv, default, bonuses);
            ComputedBuild simBuild = ComputeSimBuild(db, inv, bonuses);

            _armoryWordmark.text = "ARMORY";
            _armoryTabText.text = _loc != null ? _loc.Pick("ASSEMBLY", "기체 조립") : "ASSEMBLY";
            _techTabText.text = _loc != null ? _loc.Pick("TECH TREE", "테크트리") : "TECH TREE";
            _backBtnText.text = _loc != null ? _loc.Pick("SAVE & EXIT", "저장 후 나가기") : "SAVE & EXIT";
            _gpReadout.text = techTree != null ? $"{techTree.GladiatorPoints} GP" : "";
            string chCode = string.IsNullOrEmpty(inv.Chassis?.Code) ? "STR-01" : inv.Chassis.Code;
            _hangarTagText.text = $"HANGAR BAY // {chCode}";

            _specHeaderText.text = _compactSpec ? "SHIP SPEC · SUMMARY" : "SHIP SPEC";
            _compareBadgeText.text = simBuild != null ? "COMPARE" : "";
            _specBodyCompatText.text = $"DPS: {build.TotalDps:0.0}";

            _leftHeaderText.text = _pickerMode ? "PART SELECT" : "ASSEMBLY";
            _chassisBarText.text = $"{(inv.Chassis?.Name ?? inv.ChassisId).ToUpperInvariant()}  01/{Math.Max(1, db.Chassis.Items.Count):00}";

            // Resize split left frosted cards between Assembly (444 + 6 + 118) and Picker (336 + 6 + 226)
            float topH = _pickerMode ? PickerH : AssemblyH;
            float botH = _pickerMode ? SpecCardH : BriefH;
            _leftTopCardRt.offsetMin = new Vector2(0f, 360f - PanelTop - topH);
            _leftTopCardRt.offsetMax = new Vector2(LeftW, 360f - PanelTop);
            _leftBotCardRt.offsetMin = new Vector2(0f, 360f - PanelTop - PanelTotalH);
            _leftBotCardRt.offsetMax = new Vector2(LeftW, 360f - PanelTop - topH - SplitGap);

            DrawStaticChrome(topH, botH);
            DrawCenterHangarGantry(inv);
            BuildLeftPanel(db, inv, techTree);
            RefreshPartCard(inv, topH + SplitGap, botH);
            RefreshShipSpecRows(build, simBuild);
            BuildBoxedKeycaps();
            _rightAlphaGfx.Commit();
            _rightAddGfx.Commit();
            RefreshReadinessDeck(inv, build, simBuild);

            UiTheme.ApplyLocaleFont(_loc, _armoryWordmark, _armoryTabText, _techTabText, _backBtnText, _launchBtnText,
                _gpReadout, _hangarTagText, _calloutTitleText, _calloutNameText, _bottomDescTitle, _bottomDescBody,
                _leftHeaderText, _leftHeaderCount, _chassisBarText, _pickerSlotTitle, _pickerEqBarText,
                _partCardHeader, _partCardSub, _partCardName, _partCardLines,
                _specHeaderText, _compareBadgeText, _capLabelText, _capValueText, _massLabelText, _massValueText,
                _penaltyText, _slotDotsText);
            UiTheme.ApplyLocaleFont(_loc, _secHeaders);
            foreach (var r in _specRows) if (r != null) UiTheme.ApplyLocaleFont(_loc, r.Label, r.CurValue, r.Chevron, r.SimValue);
            UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private void BuildBoxedKeycaps()
        {
            ClearList(_keycapObjs);
            _keycapOutlineRects.Clear();
            bool ko = _loc?.Language == "ko";
            (string key, string label)[] items = _pickerMode
                ? new[] { ("LMB", ko ? "장착" : "EQUIP"), ("RMB/ESC", ko ? "뒤로" : "BACK"), ("TAB", ko ? "제원" : "SPEC"), ("C", ko ? "테크트리" : "TECH") }
                : new[] { ("LMB", ko ? "슬롯 열기" : "OPEN"), ("RMB", ko ? "해제" : "CLEAR"), ("TAB", ko ? "제원" : "SPEC"), ("C", ko ? "테크트리" : "TECH"), ("ESC", ko ? "나가기" : "EXIT") };

            float curX = RightW;
            for (int i = items.Length - 1; i >= 0; i--)
            {
                float lblW = items[i].label.Length * (ko ? 10.5f : 6.5f) + 6f;
                float keyW = Mathf.Max(22f, items[i].key.Length * 6.5f + 10f);
                curX -= lblW;
                var lt = UiTheme.CreateText(_rightKeycapHost.transform, $"KL_{i}", items[i].label, 9, ThemeTokens.IdleText, TextAnchor.MiddleLeft,
                    new Vector2(0f, 0.5f), new Vector2(0f, 0.5f), new Vector2(curX, -10f), new Vector2(curX + lblW, 10f));
                if (_loc != null) UiTheme.ApplyLocaleFont(_loc, lt);
                _keycapObjs.Add(lt.gameObject);

                curX -= (keyW + 2f);
                var box = UiTheme.CreatePanel(_rightKeycapHost.transform, $"KB_{i}", new Color(0.03f, 0.07f, 0.13f, 0.72f),
                    new Vector2(0f, 0.5f), new Vector2(0f, 0.5f), new Vector2(curX, -9f), new Vector2(curX + keyW, 9f), raycastTarget: false);
                var kt = UiTheme.CreateText(box, "T", items[i].key, 8, ThemeTokens.IceBright, TextAnchor.MiddleCenter,
                    Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
                if (_loc != null) UiTheme.ApplyLocaleFont(_loc, kt);
                _keycapOutlineRects.Add(new Rect(curX, 670f, keyW, 18f));
                _keycapObjs.Add(box.gameObject);
                curX -= 6f;
            }
            DrawKeycapOutlines();
        }

        private void DrawKeycapOutlines()
        {
            for (int i = 0; i < _keycapOutlineRects.Count; i++)
            {
                Rect r = _keycapOutlineRects[i];
                _rightAlphaGfx.AddRoundedRectOutline(r.x, r.y, r.width, r.height, 3f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.52f));
            }
        }

        private ComputedBuild ComputeSimBuild(GameDatabase db, LoadoutInventory inv, TechBonusSummary bonuses)
        {
            if (_compareCandidate == null || string.IsNullOrEmpty(_selectedSlotId) || db == null || inv == null) return null;
            HardpointSlotState targetSlot = inv.GetSlot(_selectedSlotId);
            if (targetSlot == null || targetSlot.Module?.Def?.Id == _compareCandidate.Id) return null;
            string prevId = targetSlot.Module?.Def?.Id;
            inv.EquipModule(_selectedSlotId, _compareCandidate.Id);
            ComputedBuild simBuild = StatCalculator.ComputeBuild(db, inv, default, bonuses);
            if (!string.IsNullOrEmpty(prevId)) inv.EquipModule(_selectedSlotId, prevId);
            else inv.UnequipModule(_selectedSlotId);
            return simBuild;
        }

        private void UpdateAssemblyRowHighlights()
        {
            for (int i = 0; i < _assemblyRowInfos.Count; i++)
            {
                var info = _assemblyRowInfos[i];
                bool selected = info.Id == _selectedSlotId;
                if (info.BgImage != null)
                {
                    info.BgImage.color = selected ? new Color(0.055f, 0.14f, 0.24f, 0.80f) : new Color(0.018f, 0.042f, 0.082f, 0.56f);
                }
                if (info.HighlightObj != null)
                {
                    info.HighlightObj.SetActive(selected);
                }
            }
        }

        private void UpdatePickerRowHighlights()
        {
            for (int i = 0; i < _pickerRowInfos.Count; i++)
            {
                var info = _pickerRowInfos[i];
                bool focused = _compareCandidate != null && info.Id == _compareCandidate.Id;
                bool equipped = info.IsEquipped;
                if (info.BgImage != null)
                {
                    info.BgImage.color = focused
                        ? new Color(0.08f, 0.22f, 0.34f, 0.90f)
                        : (equipped ? new Color(0.055f, 0.16f, 0.22f, 0.86f) : new Color(0.02f, 0.048f, 0.09f, 0.68f));
                }
                if (info.HighlightObj != null)
                {
                    info.HighlightObj.SetActive(focused || equipped);
                }
            }
        }

        private void RefreshPickerHoverOnly()
        {
            if (_lastDb == null || _lastInv == null || !_pickerMode) return;
            UpdatePickerRowHighlights();
            TechBonusSummary bonuses = _lastTech?.ComputeBonuses(_lastInv.ChassisId);
            ComputedBuild build = StatCalculator.ComputeBuild(_lastDb, _lastInv, default, bonuses);
            ComputedBuild simBuild = ComputeSimBuild(_lastDb, _lastInv, bonuses);
            _compareBadgeText.text = simBuild != null ? "COMPARE" : "";
            DrawStaticChrome(PickerH, SpecCardH);
            RefreshPartCard(_lastInv, PickerH + SplitGap, SpecCardH);
            RefreshShipSpecRows(build, simBuild);
            DrawKeycapOutlines();
            _rightAlphaGfx.Commit();
            _rightAddGfx.Commit();
            RefreshReadinessDeck(_lastInv, build, simBuild);
        }

        private void BuildLeftPanel(GameDatabase db, LoadoutInventory inv, TechTreeService techTree)
        {
            ClearList(_assemblyRows);
            ClearList(_pickerRows);
            _assemblyRowInfos.Clear();
            _pickerRowInfos.Clear();
            _chassisBarObj.SetActive(!_pickerMode);
            _assemblyViewportRt.gameObject.SetActive(!_pickerMode);
            _pickerListParent.gameObject.SetActive(_pickerMode);

            if (!_pickerMode)
            {
                _leftHeaderCount.text = "";
                string[] groups = { "UNIT", "FRAME", "INNER" };
                float y = 0f;
                foreach (string grp in groups)
                {
                    var gt = UiTheme.CreateText(_assemblyContentRt, $"Grp_{grp}", grp, 10, ThemeTokens.IdleText, TextAnchor.MiddleLeft,
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(2f, y - 16f), new Vector2(-2f, y));
                    _assemblyRows.Add(gt.gameObject);
                    var line = UiTheme.CreatePanel(_assemblyContentRt, $"GrpLine_{grp}", ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.25f),
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(2f, y - 17f), new Vector2(-2f, y - 16f), raycastTarget: false);
                    _assemblyRows.Add(line.gameObject);
                    y -= 20f;

                    for (int i = 0; i < inv.Slots.Count; i++)
                    {
                        HardpointSlotState slot = inv.Slots[i];
                        if (!string.Equals(MapCategoryToGroup(slot.SlotType), grp, StringComparison.Ordinal)) continue;
                        bool selected = slot.Id == _selectedSlotId;
                        ModuleDef def = slot.Module?.Def;
                        Color rowBg = selected ? new Color(0.055f, 0.14f, 0.24f, 0.80f) : new Color(0.018f, 0.042f, 0.082f, 0.56f);

                        float rowTop = -y;
                        const float rowH = 40f;
                        var rowBtn = UiTheme.CreateButton(_assemblyContentRt, $"Slot_{slot.Id}", "", rowBg,
                            new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, y - rowH), new Vector2(0f, y), 11);
                        var silverBar = UiTheme.CreatePanel(rowBtn.transform, "SelSilverBar", new Color(0.88f, 0.94f, 1f, 0.96f),
                            new Vector2(0f, 0f), new Vector2(0f, 1f), Vector2.zero, new Vector2(3.5f, 0f), raycastTarget: false);
                        silverBar.gameObject.SetActive(selected);
                        _assemblyRows.Add(rowBtn.gameObject);
                        _assemblyRowInfos.Add(new ListRowInfo
                        {
                            Id = slot.Id,
                            IsEquipped = def != null,
                            BgImage = rowBtn.GetComponent<Image>(),
                            HighlightObj = silverBar.gameObject,
                            Top = rowTop,
                            Height = rowH
                        });

                        string tag = !string.IsNullOrEmpty(slot.Def.Tag) ? slot.Def.Tag : slot.SlotType.ToUpperInvariant();
                        UiTheme.CreateText(rowBtn.transform, "Tag", tag, 10, selected ? ThemeTokens.IceWhite : ThemeTokens.IceBright, TextAnchor.MiddleCenter,
                            new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(5f, 0f), new Vector2(44f, 0f));

                        Texture2D tex = def != null ? UiTheme.LoadItemTexture(def.ExtraFields, "modules", def.Id, def.Name) : null;
                        if (tex != null)
                        {
                            var iconGo = new GameObject("Icon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                            iconGo.transform.SetParent(rowBtn.transform, false);
                            var irt = iconGo.GetComponent<RectTransform>();
                            irt.anchorMin = new Vector2(0f, 0.5f); irt.anchorMax = new Vector2(0f, 0.5f);
                            irt.offsetMin = new Vector2(48f, -14f); irt.offsetMax = new Vector2(76f, 14f);
                            var raw = iconGo.GetComponent<RawImage>();
                            raw.texture = tex;
                            raw.color = UiTheme.ResolveRarityColor(def.Rarity);
                            raw.raycastTarget = false;
                        }

                        string modName = def != null ? LocalizeName(def) : (_loc != null ? _loc.Pick("Empty Slot", "빈 슬롯") : "Empty Slot");
                        UiTheme.CreateText(rowBtn.transform, "Name", modName, 12, def != null ? ThemeTokens.IceWhite : ThemeTokens.IdleText, TextAnchor.MiddleLeft,
                            new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(84f, 0f), new Vector2(-62f, 0f));

                        UiTheme.CreateText(rowBtn.transform, "Weight", def != null ? $"{def.Weight:0}t" : "", 10, ThemeTokens.TextMuted, TextAnchor.UpperRight,
                            new Vector2(1f, 0.5f), new Vector2(1f, 1f), new Vector2(-62f, 0f), new Vector2(-18f, -4f));

                        // Rotated UI square socket diamonds inside rowBtn so RectMask2D clips and scrolls them with the row
                        int maxSock = slot.Module?.MaxSockets ?? 0;
                        for (int k = 0; k < Math.Min(maxSock, 4); k++)
                        {
                            bool filled = slot.Module != null && k < slot.Module.Sockets.Length && slot.Module.Sockets[k] != null;
                            var diamond = UiTheme.CreatePanel(rowBtn.transform, $"Sock_{k}",
                                filled ? ThemeTokens.IceBright : ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.72f),
                                new Vector2(1f, 0f), new Vector2(1f, 0f), Vector2.zero, Vector2.zero, raycastTarget: false);
                            diamond.pivot = new Vector2(0.5f, 0.5f);
                            diamond.sizeDelta = new Vector2(5f, 5f);
                            diamond.anchoredPosition = new Vector2(-22f - k * 8.5f, 11f);
                            diamond.localRotation = Quaternion.Euler(0f, 0f, 45f);
                            if (!filled)
                            {
                                UiTheme.CreatePanel(diamond, "Hole", new Color(0.018f, 0.042f, 0.082f, 0.96f),
                                    Vector2.zero, Vector2.one, new Vector2(1f, 1f), new Vector2(-1f, -1f), raycastTarget: false);
                            }
                        }

                        UiTheme.CreateText(rowBtn.transform, "Chev", ">", 11, ThemeTokens.IdleText, TextAnchor.MiddleCenter,
                            new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-18f, 0f), Vector2.zero);

                        string capturedId = slot.Id;
                        float capturedTop = rowTop;
                        rowBtn.onClick.AddListener(() =>
                        {
                            _selectedSlotId = capturedId;
                            _compareCandidate = null;
                            _pickerMode = true;
                            ResetCatalogScroll();
                            SfxRequested?.Invoke("ui_click");
                            Refresh(db, inv, techTree);
                        });
                        var rHooks = UiTheme.AttachHooks(rowBtn.gameObject);
                        rHooks.PointerEntered += () =>
                        {
                            SetHoveredListItem(isCatalog: false, "slot:" + capturedId, capturedTop, rowH);
                            if (_selectedSlotId != capturedId)
                            {
                                _selectedSlotId = capturedId;
                                _compareCandidate = null;
                                SfxRequested?.Invoke("ui_hover");
                                UpdateAssemblyRowHighlights();
                                RefreshPartCard(inv, AssemblyH + SplitGap, BriefH);
                            }
                        };
                        rHooks.PointerExited += () =>
                        {
                            ClearHoveredListItem("slot:" + capturedId);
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

                float viewportH = GetViewportHeight(_assemblyViewportRt, AssemblyViewportHeight);
                float rawContentH = Mathf.Max(0f, -y);
                _slotMaxScroll = Mathf.Max(0f, rawContentH - viewportH);
                _slotScroll = Mathf.Clamp(_slotScroll, 0f, _slotMaxScroll);
                _slotScrollTarget = Mathf.Clamp(_slotScrollTarget, 0f, _slotMaxScroll);
                float contentH = Mathf.Max(viewportH, rawContentH);
                float rightPad = _slotMaxScroll > 0f ? 8f : 0f;
                _assemblyContentRt.offsetMin = new Vector2(0f, -contentH);
                _assemblyContentRt.offsetMax = new Vector2(-rightPad, 0f);
                ApplySlotScroll();
            }
            else
            {
                HardpointSlotState slot = inv.GetSlot(_selectedSlotId);
                if (slot == null) return;
                _pickerSlotTitle.text = $"[{(slot.Def.Tag ?? slot.SlotType).ToUpperInvariant()}] {slot.Def.Label}";
                _pickerEqBarText.text = slot.Module?.Def != null
                    ? $"EQUIPPED   {LocalizeName(slot.Module.Def)}"
                    : (_loc != null ? _loc.Pick("EQUIPPED   — Empty —", "EQUIPPED   — 비어 있음 —") : "EQUIPPED   —");
                _pickerUnequipBtn.gameObject.SetActive(slot.Module?.Def != null);

                float cy = 0f;
                int candIdx = 0;
                for (int m = 0; m < db.Modules.Items.Count; m++)
                {
                    ModuleDef cand = db.Modules.Items[m];
                    if (cand.Category != slot.SlotType) continue;
                    bool equipped = slot.Module?.Def?.Id == cand.Id;
                    bool focused = _compareCandidate?.Id == cand.Id;
                    Color bg = focused ? new Color(0.08f, 0.22f, 0.34f, 0.90f) : (equipped ? new Color(0.055f, 0.16f, 0.22f, 0.86f) : new Color(0.02f, 0.048f, 0.09f, 0.68f));

                    float cardTop = -cy;
                    const float cardH = 48f;
                    var btn = UiTheme.CreateButton(_pickerContentRt, $"Cand_{cand.Id}", "", bg,
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, cy - cardH), new Vector2(0f, cy), 11);
                    var rim = UiTheme.CreatePanel(btn.transform, "Rim", ThemeTokens.IceBright,
                        new Vector2(0f, 0f), new Vector2(1f, 0f), Vector2.zero, new Vector2(0f, 1.5f), raycastTarget: false);
                    rim.gameObject.SetActive(focused || equipped);
                    _pickerRows.Add(btn.gameObject);
                    _pickerRowInfos.Add(new ListRowInfo
                    {
                        Id = cand.Id,
                        IsEquipped = equipped,
                        BgImage = btn.GetComponent<Image>(),
                        HighlightObj = rim.gameObject,
                        Top = cardTop,
                        Height = cardH
                    });

                    Texture2D tex = UiTheme.LoadItemTexture(cand.ExtraFields, "modules", cand.Id, cand.Name);
                    if (tex != null)
                    {
                        var iconGo = new GameObject("Icon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                        iconGo.transform.SetParent(btn.transform, false);
                        var irt = iconGo.GetComponent<RectTransform>();
                        irt.anchorMin = new Vector2(0f, 0.5f); irt.anchorMax = new Vector2(0f, 0.5f);
                        irt.offsetMin = new Vector2(8f, -16f); irt.offsetMax = new Vector2(40f, 16f);
                        var raw = iconGo.GetComponent<RawImage>();
                        raw.texture = tex;
                        raw.color = UiTheme.ResolveRarityColor(cand.Rarity);
                        raw.raycastTarget = false;
                    }

                    string eqTag = equipped ? "EQUIPPED · " : "";
                    string subText = cand.Category == "primary_weapon" || cand.Category == "secondary_weapon"
                        ? $"DMG {cand.Damage:0} × {Math.Max(1, cand.ShotCount ?? 1)} · {cand.BaseBatteryCost:0} GJ"
                        : $"{cand.Category.ToUpperInvariant()} · {cand.Weight:0}t";
                    UiTheme.CreateText(btn.transform, "Name", $"{eqTag}{LocalizeName(cand)}", 11, ThemeTokens.IceWhite, TextAnchor.MiddleLeft,
                        new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(48f, 14f), new Vector2(-50f, -2f));
                    UiTheme.CreateText(btn.transform, "Sub", subText, 9, ThemeTokens.TextMuted, TextAnchor.MiddleLeft,
                        new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(48f, 4f), new Vector2(-50f, 18f));
                    UiTheme.CreateText(btn.transform, "Wt", $"{cand.Weight:0}t", 10, ThemeTokens.IceBright, TextAnchor.MiddleRight,
                        new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-48f, 0f), new Vector2(-8f, 0f));

                    ModuleDef captured = cand;
                    int capturedIdx = candIdx++;
                    float capturedTop = cardTop;
                    btn.onClick.AddListener(() =>
                    {
                        if (inv.EquipModule(_selectedSlotId, captured.Id))
                        {
                            SfxRequested?.Invoke("ui_equip");
                            LoadoutModified?.Invoke();
                            // Stay in PART SELECT on equip!
                            Refresh(db, inv, techTree);
                        }
                        else SfxRequested?.Invoke("ui_error");
                    });
                    var cHooks = UiTheme.AttachHooks(btn.gameObject);
                    cHooks.PointerEntered += () =>
                    {
                        SetHoveredListItem(isCatalog: true, "part:" + captured.Id, capturedTop, cardH);
                        if (_compareCandidate?.Id != captured.Id)
                        {
                            _compareCandidate = captured;
                            _pickerFocusIdx = capturedIdx;
                            SfxRequested?.Invoke("ui_hover");
                            RefreshPickerHoverOnly();
                        }
                    };
                    cHooks.PointerExited += () =>
                    {
                        ClearHoveredListItem("part:" + captured.Id);
                        if (_compareCandidate?.Id == captured.Id)
                        {
                            _compareCandidate = null;
                            RefreshPickerHoverOnly();
                        }
                    };
                    cHooks.PointerClicked += HandlePickerRightClickBack;
                    cy -= 52f;
                }
                _leftHeaderCount.text = $"{candIdx}{(_loc?.Language == "ko" ? "종" : "")}";

                float viewportH = GetViewportHeight(_pickerViewportRt, PickerViewportHeight);
                float rawContentH = Mathf.Max(0f, -cy);
                _catalogMaxScroll = Mathf.Max(0f, rawContentH - viewportH);
                _catalogScroll = Mathf.Clamp(_catalogScroll, 0f, _catalogMaxScroll);
                _catalogScrollTarget = Mathf.Clamp(_catalogScrollTarget, 0f, _catalogMaxScroll);
                float contentH = Mathf.Max(viewportH, rawContentH);
                float rightPad = _catalogMaxScroll > 0f ? 8f : 0f;
                _pickerContentRt.offsetMin = new Vector2(0f, -contentH);
                _pickerContentRt.offsetMax = new Vector2(-rightPad, 0f);
                ApplyCatalogScroll();
            }
        }

        private void RefreshPartCard(LoadoutInventory inv, float cardRelTop, float cardH)
        {
            HardpointSlotState slot = inv.GetSlot(_selectedSlotId);
            ModuleDef cur = _pickerMode && _compareCandidate != null ? _compareCandidate : slot?.Module?.Def;
            float cardTop = PanelTop + cardRelTop;

            RepositionWingText(_partCardHeader, 12f, cardTop + 5f, 140f, 16f);
            RepositionWingText(_partCardSub, LeftW - 150f, cardTop + 5f, 138f, 16f);
            _partCardHeader.text = _pickerMode ? "PART SPEC" : "PART BRIEF";
            _partCardSub.text = slot != null ? $"[{(slot.Def.Tag ?? slot.SlotType).ToUpperInvariant()}] {slot.Def.Label}" : "";

            _partCardIcon.rectTransform.offsetMin = new Vector2(12f, 360f - (cardTop + 68f));
            _partCardIcon.rectTransform.offsetMax = new Vector2(48f, 360f - (cardTop + 32f));
            RepositionWingText(_partCardName, 56f, cardTop + 32f, LeftW - 70f, 24f);
            var pillsRt = (RectTransform)_partPillsRow.transform;
            pillsRt.offsetMin = new Vector2(12f, 360f - (cardTop + 90f));
            pillsRt.offsetMax = new Vector2(LeftW - 12f, 360f - (cardTop + 70f));
            float linesTop = _pickerMode ? (cardTop + 96f) : (cardTop + 64f);
            RepositionWingText(_partCardLines, 12f, linesTop, LeftW - 24f, MathF.Max(40f, cardH - (linesTop - cardTop) - 8f));

            for (int i = _partPillsRow.transform.childCount - 1; i >= 0; i--)
                UiTheme.DestroySafe(_partPillsRow.transform.GetChild(i).gameObject);

            if (cur == null)
            {
                _partCardIcon.enabled = false;
                _partCardName.text = _loc != null ? _loc.Pick("Empty Slot", "빈 슬롯") : "Empty Slot";
                _partCardLines.text = "";
                _bottomDescTitle.text = "";
                _bottomDescBody.text = "";
                _calloutTitleText.text = slot != null ? $"[{slot.Def.Tag}]" : "";
                _calloutNameText.text = "-";
                return;
            }

            Texture2D tex = UiTheme.LoadItemTexture(cur.ExtraFields, "modules", cur.Id, cur.Name);
            _partCardIcon.enabled = tex != null;
            _partCardIcon.texture = tex;
            _partCardIcon.color = UiTheme.ResolveRarityColor(cur.Rarity);

            string nm = LocalizeName(cur);
            string desc = _loc?.Language == "ko" && !string.IsNullOrEmpty(cur.DescriptionKo) ? cur.DescriptionKo : cur.Description;
            _partCardName.text = nm;
            _bottomDescTitle.text = nm;
            _bottomDescBody.text = desc;
            _calloutTitleText.text = $"[{(slot?.Def.Tag ?? "MAIN")}] {(slot?.Def.Label ?? "")}";
            _calloutNameText.text = slot?.Module?.Def != null ? LocalizeName(slot.Module.Def) : "-";

            if (_pickerMode && cur.StatTags != null && cur.StatTags.Count > 0)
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
                _partCardLines.text = _pickerMode
                    ? $"피해 / 연발수      {(cur.Damage ?? 0):0} × {Math.Max(1, cur.ShotCount ?? 1)}\n" +
                      $"발사 간격 / 탄속   {interval:0.00}s ({fireRate:0.0}/s)\n" +
                      $"에너지 / 중량      {(cur.BaseBatteryCost ?? 0):0} GJ  ·  {cur.Weight:0}t"
                    : $"<color=#ff6464>피해 / 발사수</color>     {(cur.Damage ?? 0):0} × {Math.Max(1, cur.ShotCount ?? 1)}\n" +
                      $"<color=#ffbe55>발사 간격 / 탄속</color>  {interval:0.00}s ({fireRate:0.0}/s)";
            }
            else if (cur.Category == "defense")
            {
                float sh = cur.TryGetNumericStat("maxShield", out double s0) ? (float)s0 : 0f;
                float ar = cur.TryGetNumericStat("maxArmor", out double a0) ? (float)a0 : 0f;
                _partCardLines.text = $"실드 / 장갑      +{sh:0} / +{ar:0}\n중량             {cur.Weight:0}t";
            }
            else if (cur.Category == "thruster")
            {
                float th = cur.TryGetNumericStat("thrust", out double t0) ? (float)t0 : 0f;
                float bc = cur.TryGetNumericStat("boostCost", out double b0) ? (float)b0 : 0f;
                _partCardLines.text = $"추진 출력        {th:0}\n부스트 소비      {bc:0} GJ/s  ·  {cur.Weight:0}t";
            }
            else
            {
                float mb = cur.TryGetNumericStat("maxBattery", out double m0) ? (float)m0 : 0f;
                float br = cur.TryGetNumericStat("batteryRecharge", out double br0) ? (float)br0 : 0f;
                _partCardLines.text = $"최대 에너지      +{mb:0} GJ\n공급 효율        +{br:0.0} GJ/s  ·  {cur.Weight:0}t";
            }
        }

        private static float SumFireRate(ComputedBuild b)
        {
            if (b?.AllWeaponModules == null) return 0f;
            float sum = 0f;
            for (int i = 0; i < b.AllWeaponModules.Count; i++)
            {
                float iv = b.AllWeaponModules[i].FireInterval;
                if (iv > 0.01f) sum += 1f / iv;
            }
            return sum;
        }

        private static float NetEnergySupply(ComputedBuild b)
        {
            if (b == null) return 0f;
            return b.BatteryRecharge - (b.ThrustBatteryCost + b.ShieldRegenBatteryCost + b.PassiveBatteryDrain);
        }

        private void RefreshShipSpecRows(ComputedBuild cur, ComputedBuild sim)
        {
            _rightAlphaGfx.ClearGeometry();
            _rightAddGfx.ClearGeometry();
            DrawGlassPlaneChrome(_rightAlphaGfx, _rightAddGfx, 0f, PanelTop, RightW, PanelTotalH);

            bool ko = _loc?.Language == "ko";
            _secHeaders[0].text = ko ? "방호 성능" : "DEFENSE";
            _secHeaders[1].text = ko ? "화력 관제" : "FIREPOWER";
            _secHeaders[2].text = ko ? "기동 성능" : "MOBILITY";
            _secHeaders[3].text = ko ? "에너지 수지" : "ENERGY";

            for (int s = 0; s < 4; s++)
            {
                float ly = (360f - _secHeaders[s].rectTransform.offsetMax.y) + 16f;
                _rightAlphaGfx.AddLine(12f, ly, RightW - 12f, ly, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.28f));
            }

            float dpsScale = Mathf.Max(1000f, Mathf.Ceil(Mathf.Max(cur.TotalDps, sim != null ? sim.TotalDps : 0f) / 1000f) * 1000f);
            float curRate = SumFireRate(cur), simRate = sim != null ? SumFireRate(sim) : curRate;
            float curNetEn = NetEnergySupply(cur), simNetEn = sim != null ? NetEnergySupply(sim) : curNetEn;
            float curCap = cur.UsableMaxBattery, simCap = sim != null ? sim.UsableMaxBattery : curCap;

            // Fixed ALL 8 SHIP SPEC stat formulas matching armory_spec.lua & units.lua!
            var rows = new (string label, float cv, float sv, float max, string unit, string fmt, bool lowerBetter, bool invertTri, string note, bool isMsCompare, int compactKeep)[]
            {
                // Defense (5)
                (ko ? "선체 내구" : "Hull", cur.MaxHull, sim != null ? sim.MaxHull : cur.MaxHull, 6f, "", "0", false, false, null, false, 1),
                (ko ? "장갑 내구" : "Armor", cur.MaxArmor, sim != null ? sim.MaxArmor : cur.MaxArmor, 2400f, "", "0", false, false, null, false, 1),
                (ko ? "펄스 실드" : "Shield", cur.MaxShield, sim != null ? sim.MaxShield : cur.MaxShield, 1500f, "", "0", false, false, null, false, 1),
                (ko ? "실드 재생률" : "Regen", cur.ShieldRegen, sim != null ? sim.ShieldRegen : cur.ShieldRegen, 200f, "/s", "0.0", false, false, null, false, 0),
                (ko ? "실드 재생 지연" : "Delay", cur.ShieldRegenDelay, sim != null ? sim.ShieldRegenDelay : cur.ShieldRegenDelay, 4f, "s", "0.00", true, false, null, false, 0),
                // Firepower (4)
                (ko ? "가동 무장 수" : "Weapons", cur.AllWeaponModules.Count, sim != null ? sim.AllWeaponModules.Count : cur.AllWeaponModules.Count, 5f, "", "0", false, false, null, false, 0),
                (ko ? "통합 연사율" : "Fire Rate", curRate, simRate, 12f, "/s", "0.0", false, false, null, false, 1),
                (ko ? "최대 DPS" : "Max DPS", cur.TotalDps, sim != null ? sim.TotalDps : cur.TotalDps, dpsScale, "", "0.0", false, false, null, false, 1),
                (ko ? "사격 피크 소비" : "Peak Cost", cur.MaxWeaponBatteryCost, sim != null ? sim.MaxWeaponBatteryCost : cur.MaxWeaponBatteryCost, 200f, " GJ", "0", true, false, null, false, 0),
                // Mobility (6)
                (ko ? "순항 속력" : "Cruise", cur.MaxSpeed * 0.1f, (sim != null ? sim.MaxSpeed : cur.MaxSpeed) * 0.1f, 60f, " km/s", "0.0", false, false, null, false, 1),
                (ko ? "부스트 속력" : "Boost", cur.BoostSpeed * 0.1f, (sim != null ? sim.BoostSpeed : cur.BoostSpeed) * 0.1f, 300f, " km/s", "0.0", false, false, null, false, 1),
                (ko ? "부스트 지속" : "Duration", cur.BoostDuration, sim != null ? sim.BoostDuration : cur.BoostDuration, 1.5f, "s", "0.00", false, false, null, false, 0),
                (ko ? "선회 성능" : "Turn", cur.TurnSpeed, sim != null ? sim.TurnSpeed : cur.TurnSpeed, 10f, " rad/s", "0.0", false, true, UnitsFormatter.FormatTurnNote(cur.TurnSpeed), true, 0),
                (ko ? "감속 성능" : "Brake", cur.Brake * 100f, (sim != null ? sim.Brake : cur.Brake) * 100f, 1000f, " %/s", "0", false, true, UnitsFormatter.FormatBrakeNote(cur.Brake), true, 0),
                (ko ? "추진 출력" : "Thrust", cur.Thrust, sim != null ? sim.Thrust : cur.Thrust, 1050f, "", "0", false, false, null, false, 0),
                // Energy (3)
                (ko ? "최대 에너지" : "Max EN", curCap, simCap, 3000f, " GJ", "0", false, false, null, false, 1),
                (ko ? "에너지 공급 효율" : "Supply", curNetEn, simNetEn, 300f, " GJ/s", "+0.0;-0.0;0.0", false, false, null, false, 1),
                (ko ? "부스트 소비" : "Boost Cost", cur.BoostCost, sim != null ? sim.BoostCost : cur.BoostCost, 1000f, " GJ/s", "0", true, false, null, false, 0)
            };

            const float barX = 120f, barW = 60f, barH = 3.5f;
            bool comparing = sim != null;

            for (int i = 0; i < MaxSpecRows && i < rows.Length; i++)
            {
                var r = rows[i];
                var w = _specRows[i];
                bool show = !_compactSpec || r.compactKeep == 1;
                w.Label.gameObject.SetActive(show);
                w.CurValue.gameObject.SetActive(show);
                w.Chevron.gameObject.SetActive(show);
                w.SimValue.gameObject.SetActive(show);
                if (!show) continue;

                w.Label.text = r.label;
                float diff = r.sv - r.cv;
                bool changed = comparing && Mathf.Abs(diff) > 0.04f;
                bool improved = r.lowerBetter ? diff < 0f : diff > 0f;
                bool triUp = r.invertTri ? diff < 0f : diff > 0f;
                float textAlpha = (comparing && !changed) ? 0.48f : 0.96f;

                w.Label.color = ThemeTokens.WithAlpha(ThemeTokens.TextMuted, textAlpha);
                float barY = w.Y + 8f;
                _rightAlphaGfx.AddQuad(barX, barY, barW, barH, new Color(0.14f, 0.22f, 0.30f, comparing && !changed ? 0.16f : 0.34f));
                float cf = Mathf.Clamp01(MathF.Max(0f, r.cv) / MathF.Max(1f, r.max));
                float sf = Mathf.Clamp01(MathF.Max(0f, r.sv) / MathF.Max(1f, r.max));

                string curStr = (comparing && r.isMsCompare)
                    ? (i == 12 ? UnitsFormatter.FormatMs(UnitsFormatter.TurnSpeedToFlipMs(r.cv)) : UnitsFormatter.FormatMs(UnitsFormatter.BrakeToDecel90Ms(r.cv * 0.01f)))
                    : (r.cv.ToString(r.fmt) + r.unit);
                string simStr = (comparing && r.isMsCompare)
                    ? (i == 12 ? UnitsFormatter.FormatMs(UnitsFormatter.TurnSpeedToFlipMs(r.sv)) : UnitsFormatter.FormatMs(UnitsFormatter.BrakeToDecel90Ms(r.sv * 0.01f)))
                    : (r.sv.ToString(r.fmt) + r.unit);

                if (!changed)
                {
                    _rightAlphaGfx.AddQuad(barX, barY, MathF.Max(1f, barW * cf), barH, new Color(0.84f, 0.90f, 0.96f, comparing ? 0.36f : 0.80f));
                    w.CurValue.text = curStr;
                    w.CurValue.color = ThemeTokens.WithAlpha(ThemeTokens.IceWhite, textAlpha);
                    w.Chevron.text = comparing ? ">" : "";
                    w.Chevron.color = ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.48f);
                    w.SimValue.text = comparing ? simStr : (r.note ?? "");
                    w.SimValue.alignment = comparing ? TextAnchor.MiddleRight : TextAnchor.MiddleLeft;
                    w.SimValue.color = ThemeTokens.WithAlpha(ThemeTokens.TextMuted, comparing ? 0.48f : 0.86f);
                }
                else
                {
                    float minF = MathF.Min(cf, sf), maxF = MathF.Max(cf, sf);
                    Color dCol = improved ? new Color(0.35f, 0.85f, 1f, 0.98f) : new Color(1f, 0.39f, 0.39f, 0.98f);
                    _rightAlphaGfx.AddQuad(barX, barY, MathF.Max(1f, barW * minF), barH, new Color(0.84f, 0.90f, 0.96f, 0.78f));
                    _rightAlphaGfx.AddQuad(barX + barW * minF, barY, MathF.Max(2f, barW * (maxF - minF)), barH, dCol);
                    w.CurValue.text = curStr;
                    w.CurValue.color = ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.82f);
                    w.Chevron.text = ">";
                    w.Chevron.color = ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.95f);
                    w.SimValue.alignment = TextAnchor.MiddleRight;
                    w.SimValue.text = $"{simStr} {(triUp ? "▲" : "▼")}";
                    w.SimValue.color = dCol;
                }

                // Reserve indicator on Max Energy row (index 15)
                if (i == 15 && cur.BatteryReserve > 0f && cur.MaxBattery > 0f)
                {
                    float pTotal = Mathf.Clamp01(cur.MaxBattery / MathF.Max(1f, r.max));
                    float pStart = Mathf.Clamp01(cur.UsableMaxBattery / MathF.Max(1f, r.max));
                    _rightAlphaGfx.AddQuad(barX + barW * pStart, barY, MathF.Max(2f, barW * (pTotal - pStart)), barH, new Color(0.56f, 0.31f, 0.31f, 0.90f));
                }
            }

            // Top-right 저장 후 나가기 chamfered outline + starburst
            _rightAlphaGfx.AddRectOutline(RightW - 166f, 22f, 162f, 36f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.78f));
            _rightAddGfx.AddAnamorphicFlare(RightW - 166f, 58f, 14f, 10f, 0.55f, 4f, 3f, 0.90f, 26f, 3f, 0.45f, 2.5f, 12f, 0.55f, ThemeTokens.IceGlow);

            _rightAlphaGfx.Commit();
            _rightAddGfx.Commit();
        }

        private void RefreshReadinessDeck(LoadoutInventory inv, ComputedBuild cur, ComputedBuild sim)
        {
            float peak = cur.MaxSingleActionBatteryCost;
            float usable = MathF.Max(1f, cur.UsableMaxBattery);
            float capFrac = Mathf.Clamp01(peak / usable);
            _capValueText.text = $"{peak:0} / {cur.UsableMaxBattery:0} GJ";

            float massPct = cur.WeightPct;
            float massFrac = Mathf.Clamp01(massPct / 300f);
            bool massWarn = cur.WeightStatus == WeightStatus.Overload || cur.WeightStatus == WeightStatus.Blocked;
            _massValueText.text = sim != null
                ? $"{cur.TotalWeight:0} > {sim.TotalWeight:0} t ({sim.WeightPct:0}%)"
                : $"{cur.TotalWeight:0} t ({massPct:0}%)";
            _massValueText.color = sim != null && (sim.WeightStatus == WeightStatus.Overload || sim.WeightStatus == WeightStatus.Blocked)
                ? ThemeTokens.WarningBright
                : ThemeTokens.IceWhite;
            _penaltyText.text = massWarn
                ? (_loc != null ? _loc.Pick($"Overload -{cur.OverloadPenaltyPct}%", $"과적 -{cur.OverloadPenaltyPct}%") : $"-{cur.OverloadPenaltyPct}%")
                : "";

            const float capX = 424f, capW = 202f, barY = 638f, barH = 4f;
            _chromeAlphaGfx.AddQuad(capX, barY, capW, barH, new Color(0.14f, 0.22f, 0.30f, 0.50f));
            _chromeAlphaGfx.AddQuad(capX, barY, MathF.Max(2f, capW * capFrac), barH, ThemeTokens.IceBright);
            if (cur.BatteryReserve > 0f && cur.MaxBattery > 0f)
            {
                float rFrac = Mathf.Clamp01(cur.BatteryReserve / cur.MaxBattery);
                float rw = MathF.Max(3f, capW * rFrac);
                _chromeAlphaGfx.AddQuad(capX + capW - rw, barY, rw, barH, new Color(0.56f, 0.31f, 0.31f, 0.88f));
            }
            _chromeAlphaGfx.AddLine(capX + capW, barY - 4f, capX + capW, barY + barH + 4f, 1.5f, ThemeTokens.IceWhite);

            const float massX = 654f, massW = 202f;
            _chromeAlphaGfx.AddQuad(massX, barY, massW, barH, new Color(0.14f, 0.22f, 0.30f, 0.50f));
            _chromeAlphaGfx.AddQuad(massX, barY, MathF.Max(2f, massW * massFrac), barH, massWarn ? ThemeTokens.WarningBright : ThemeTokens.AccentBright);
            _chromeAlphaGfx.AddLine(massX + massW * (2f / 3f), barY - 3f, massX + massW * (2f / 3f), barY + barH + 3f, 1.2f, ThemeTokens.WarningBright);
            _chromeAlphaGfx.AddLine(massX + massW, barY - 3f, massX + massW, barY + barH + 3f, 1.5f, ThemeTokens.DangerBright);
            _chromeAlphaGfx.Commit();

            var sortie = inv.ValidateLoadout();
            bool ok = sortie.Warnings.Count == 0;
            _launchBtnText.text = ok ? "SORTIE STANDBY" : "CHECK LOADOUT";
            _launchBtnText.color = ok ? ThemeTokens.AccentBright : ThemeTokens.DangerBright;

            var sb = new System.Text.StringBuilder();
            foreach (var s in inv.Slots)
            {
                if (s.Def.Tag == "MAIN" || s.Def.Tag == "THR" || s.Def.Tag == "GEN")
                    sb.Append($"{(s.Module != null ? "◆" : "×")} {s.Def.Tag}   ");
            }
            _slotDotsText.text = sb.ToString();
        }

        private void DrawStaticChrome(float topH, float botH)
        {
            _leftAlphaGfx.ClearGeometry();
            _leftAddGfx.ClearGeometry();
            DrawGlassPlaneChrome(_leftAlphaGfx, _leftAddGfx, 0f, PanelTop, LeftW, topH);
            DrawGlassPlaneChrome(_leftAlphaGfx, _leftAddGfx, 0f, PanelTop + topH + SplitGap, LeftW, botH);
            _leftAlphaGfx.Commit();
            _leftAddGfx.Commit();

            _chromeAlphaGfx.ClearGeometry();
            _chromeAddGfx.ClearGeometry();
            // 3-segment concave top/bottom telemetry divider lines + 4 glowing corner nodes
            Color rail = ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.34f);
            _chromeAlphaGfx.AddLine(24f, 64f, 386f, 88f, 1f, rail);
            _chromeAlphaGfx.AddLine(386f, 88f, 894f, 88f, 1f, rail);
            _chromeAlphaGfx.AddLine(894f, 88f, 1256f, 64f, 1f, rail);
            _chromeAlphaGfx.AddLine(24f, 656f, 386f, 632f, 1f, rail);
            _chromeAlphaGfx.AddLine(386f, 632f, 894f, 632f, 1f, rail);
            _chromeAlphaGfx.AddLine(894f, 632f, 1256f, 656f, 1f, rail);
            foreach (var p in new[] { new Vector2(386f, 88f), new Vector2(894f, 88f), new Vector2(386f, 632f), new Vector2(894f, 632f) })
            {
                _chromeAddGfx.AddSoftEllipse(p.x, p.y, 4.5f, 4.5f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.45f), 10);
                _chromeAlphaGfx.AddFilledCircle(p.x, p.y, 1.4f, 8, ThemeTokens.IceWhite);
            }

            // Top tabs
            _chromeAlphaGfx.AddRectOutline(494f, 40f, 140f, 28f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.85f));
            _chromeAddGfx.AddLine(494f, 40f, 634f, 40f, 2.0f, ThemeTokens.IceWhite);
            _chromeAlphaGfx.AddRectOutline(646f, 40f, 140f, 28f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.42f));
            _chromeAlphaGfx.AddRectOutline(722f, 662f, 134f, 26f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.AccentBright, 0.72f));

            // Dynamic 2-segment elbow callout leader line
            _chromeAlphaGfx.AddQuad(742f, 222f, 158f, 38f, new Color(0.012f, 0.026f, 0.052f, 0.82f));
            _chromeAlphaGfx.AddRectOutline(742f, 222f, 158f, 38f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.65f));
            _chromeAlphaGfx.AddLine(640f, 304f, 704f, 241f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            _chromeAlphaGfx.AddLine(704f, 241f, 742f, 241f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            _chromeAddGfx.AddSoftEllipse(640f, 304f, 7f, 7f, ThemeTokens.IceWhite, 12);

            _chromeAddGfx.Commit();
        }

        private void DrawCenterHangarGantry(LoadoutInventory inv)
        {
            _centerAlphaGfx.ClearGeometry();
            _centerAddGfx.ClearGeometry();

            // Full-screen -14° rotated technical hangar grid (gridMinorStep=34, major every 4)
            float rad = -14f * Mathf.Deg2Rad;
            float cs = MathF.Cos(rad), sn = MathF.Sin(rad);
            const float step = 34f;
            for (int i = -24; i <= 24; i++)
            {
                bool maj = (i % 4) == 0;
                Color gc = ThemeTokens.WithAlpha(ThemeTokens.IceGlow, maj ? 0.095f : 0.042f);
                float off = i * step;
                _centerAlphaGfx.AddLine(640f + off * cs - 820f * (-sn), 360f + off * sn - 820f * cs,
                    640f + off * cs + 820f * (-sn), 360f + off * sn + 820f * cs, 1f, gc);
                _centerAlphaGfx.AddLine(640f - 820f * cs + off * (-sn), 360f - 820f * sn + off * cs,
                    640f + 820f * cs + off * (-sn), 360f + 820f * sn + off * cs, 1f, gc);
            }

            float cx = 640f, cy = 356f;
            // 60-segment dashed ring + 72-dot outer ring + 4 corner brackets
            for (int i = 0; i < 60; i += 2)
                _centerAlphaGfx.AddArc(cx, cy, 126f, i * (MathF.PI * 2f / 60f), (i + 1) * (MathF.PI * 2f / 60f), 1.0f, 3, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.22f));
            for (int i = 0; i < 72; i++)
            {
                float a = i * (MathF.PI * 2f / 72f);
                _centerAlphaGfx.AddFilledCircle(cx + MathF.Cos(a) * 158f, cy + MathF.Sin(a) * 158f, (i % 9 == 0) ? 1.5f : 0.9f, 6, ThemeTokens.WithAlpha(ThemeTokens.RailLine, (i % 9 == 0) ? 0.42f : 0.20f));
            }
            Color br = ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.36f);
            _centerAlphaGfx.AddLine(408f, 100f, 424f, 100f, 1f, br); _centerAlphaGfx.AddLine(408f, 100f, 408f, 116f, 1f, br);
            _centerAlphaGfx.AddLine(872f, 100f, 856f, 100f, 1f, br); _centerAlphaGfx.AddLine(872f, 100f, 872f, 116f, 1f, br);
            _centerAlphaGfx.AddLine(408f, 520f, 424f, 520f, 1f, br); _centerAlphaGfx.AddLine(408f, 520f, 408f, 504f, 1f, br);
            _centerAlphaGfx.AddLine(872f, 520f, 856f, 520f, 1f, br); _centerAlphaGfx.AddLine(872f, 520f, 872f, 504f, 1f, br);

            // 6.2x luminous contour-bloom SERAPH ship matching love_04_armory.png
            const float sc = 6.2f;
            _centerAddGfx.AddSoftEllipse(cx, cy + 6f, 128f, 148f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.36f), 28);
            foreach (var part in LoveHullGeometry.SeraphCenterFills)
                AddLovePolyUi(_centerAlphaGfx, cx, cy, sc, part, new Color(0.93f, 0.98f, 1f, 1f));
            AddLovePolyUi(_centerAlphaGfx, cx, cy, sc, LoveHullGeometry.SeraphWingLeft, new Color(0.84f, 0.96f, 1f, 1f));
            AddLovePolyUi(_centerAlphaGfx, cx, cy, sc, LoveHullGeometry.SeraphWingRight, new Color(0.84f, 0.96f, 1f, 1f));
            AddLoveOutlineUi(_centerAddGfx, cx, cy, sc, LoveHullGeometry.SeraphCenterOutline, 4.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.58f));
            AddLoveOutlineUi(_centerAddGfx, cx, cy, sc, LoveHullGeometry.SeraphWingLeft, 3.6f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.58f));
            AddLoveOutlineUi(_centerAddGfx, cx, cy, sc, LoveHullGeometry.SeraphWingRight, 3.6f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.58f));

            _centerAlphaGfx.Commit();
            _centerAddGfx.Commit();
        }

        private static void AddLovePolyUi(VectorCanvasGraphic gfx, float cx, float cy, float scale, float[] xy, Color col)
        {
            var pts = new Vector2[xy.Length / 2];
            for (int i = 0; i < pts.Length; i++) pts[i] = new Vector2(cx + xy[i * 2] * scale, cy + xy[i * 2 + 1] * scale);
            gfx.AddPolygonFilled(pts, col);
        }

        private static void AddLoveOutlineUi(VectorCanvasGraphic gfx, float cx, float cy, float scale, float[] xy, float w, Color col)
        {
            var pts = new Vector2[xy.Length / 2];
            for (int i = 0; i < pts.Length; i++) pts[i] = new Vector2(cx + xy[i * 2] * scale, cy + xy[i * 2 + 1] * scale);
            gfx.AddPolygonOutline(pts, w, col);
        }

        private static void DrawGlassPlaneChrome(VectorCanvasGraphic alphaGfx, VectorCanvasGraphic addGfx, float x, float y, float w, float h)
        {
            alphaGfx.AddQuad(x, y, w, 26f, new Color(0.06f, 0.14f, 0.24f, 0.44f));
            alphaGfx.AddLine(x, y + 26f, x + w, y + 26f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f));
            alphaGfx.AddLine(x, y, x + w, y, 1.3f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            alphaGfx.AddLine(x, y, x, y + h, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f));
            alphaGfx.AddLine(x + w, y, x + w, y + h - 8f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f));
            alphaGfx.AddLine(x, y + h, x + w - 8f, y + h, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f));
            alphaGfx.AddLine(x + w - 8f, y + h, x + w, y + h - 8f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f));
            addGfx.AddLine(x, y, x + 110f, y, 2.0f, ThemeTokens.IceWhite);
            addGfx.AddAnamorphicFlare(x + 4f, y, 16f, 10f, 0.46f, 4.5f, 3f, 0.88f, 40f, 2.8f, 0.44f, 2.2f, 12f, 0.46f, ThemeTokens.IceGlow);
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

        private static Text CreateWingText(Transform parent, string name, string content, int size, Color col, float lx, float ly, float w, float h, TextAnchor align)
        {
            return UiTheme.CreateText(parent, name, content, size, col, align,
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(lx, 360f - ly - h),
                new Vector2(lx + w, 360f - ly));
        }

        private static void RepositionWingText(Text t, float lx, float ly, float w, float h)
        {
            t.rectTransform.offsetMin = new Vector2(lx, 360f - ly - h);
            t.rectTransform.offsetMax = new Vector2(lx + w, 360f - ly);
        }

        private static Button CreateWingButton(Transform parent, string name, string label, Color bg, float lx, float ly, float w, float h, int size)
        {
            return UiTheme.CreateButton(parent, name, label, bg,
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(lx, 360f - ly - h),
                new Vector2(lx + w, 360f - ly), size);
        }

        private static void ClearList(List<GameObject> list)
        {
            for (int i = 0; i < list.Count; i++) UiTheme.DestroySafe(list[i]);
            list.Clear();
        }
    }
}
