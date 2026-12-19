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
    /// 1:1 visual parity rebuild of src/ui/inventory_ui.lua verified against love_07_inventory.png:
    /// - Top header: "TACTICAL STATUS // LOADOUT & RIGS", "기체 세팅 및 리그", "모듈 변경 불가 (아머리 전용)", "전투 복귀"
    /// - Left column: HARDPOINTS & SOCKETS cards + PART SPEC with color-coded tag pills (Pwr, Rng, Spd, Cnt, Cst)
    /// - Center column: RIG BAY (selected module sockets + 보유 리그 with 전체/호환 filter tabs & 장착 cards)
    /// - Right column: Full 18-row 4-section SHIP SPEC + PEAK LOAD / CAPACITOR + TOTAL MASS + COMBAT READY
    /// </summary>
    public sealed class InRunInventoryView
    {
        private const float ColY = 58f;
        private const float ColH = 616f;
        private const float LeftW = 408f;
        private const float MidW = 398f;
        private const float RightW = 414f;
        private const float RigViewportHeight = 292f;
        private const float RigWheelStepPx = 52f;
        private const float RigKeyStepPx = 50f;
        private const float RigPageStepPx = 180f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly VectorCanvasGraphic _bgAlphaGfx;
        private readonly VectorCanvasGraphic _bgAddGfx;
        private readonly Text _topKicker;
        private readonly Text _topTitle;
        private readonly Text _topNote;
        private readonly Text _backBtnText;
        private readonly Text _leftCountText;
        private readonly Text _partSpecName;
        private readonly Text _partSpecSub;
        private readonly Text _partSpecLines;
        private readonly RawImage _partSpecIcon;
        private readonly GameObject _partPillsRow;

        private readonly Text _rigBaySub;
        private readonly RawImage _selModIcon;
        private readonly Text _selModName;
        private readonly Text _selModSub;
        private readonly Text _filterAllText;
        private readonly Text _filterCompatText;
        private readonly Text _footerKeys;

        private readonly Text[] _secHeaders = new Text[4];
        private readonly SpecRow[] _specRows = new SpecRow[18];
        private readonly Text _peakValText;
        private readonly Text _massValText;
        private readonly Text _readyText;
        private readonly Text _slotDotsText;

        private readonly Transform _slotsParent;
        private readonly Transform _socketsParent;
        private readonly Transform _rigsParent;
        private readonly RectTransform _rigContentRt;
        private readonly RectTransform _rigScrollThumb;
        private readonly List<GameObject> _dynamicObjs = new List<GameObject>();

        private SimulationWorld _lastWorld;
        private string _selectedSlotId;
        private int _selectedSocketIdx;
        private bool _compatOnly;
        private float _rigScroll;
        private float _rigMaxScroll;
        private string _hoverRigId;
        private int _hoverUnsocketIdx = -1;

        public float RigScroll => _rigScroll;
        public float RigMaxScroll => _rigMaxScroll;

        private sealed class SpecRow { public Text Label; public Text Value; public float Y; }

        public event Action BackClicked;
        public event Action RigsModified;
        public event Action<string> SfxRequested;

        public InRunInventoryView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "InRunInventoryRoot", new Color(0.006f, 0.014f, 0.028f, 0.86f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            var rootHooks = UiTheme.AttachHooks(Root);
            rootHooks.Scrolled += ev => HandleWheelScroll(UiTheme.GetScrollTicks(ev));

            _bgAlphaGfx = UiTheme.CreateVectorLayer(rootRt, "InvAlpha", additive: false);
            _bgAddGfx = UiTheme.CreateVectorLayer(rootRt, "InvAdd", additive: true);
            _bgAlphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _bgAddGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // Top tactical header
            _topKicker = CreateVirtText(rootRt, "TopKicker", "▪ TACTICAL STATUS // LOADOUT & RIGS", 9, ThemeTokens.IceBright, 178f, 16f, 320f, 14f, TextAnchor.MiddleLeft);
            _topTitle = CreateVirtText(rootRt, "TopTitle", "기체 세팅 및 리그", 20, ThemeTokens.IceWhite, 178f, 36f, 320f, 26f, TextAnchor.MiddleLeft);
            _topNote = CreateVirtText(rootRt, "TopNote", "모듈 변경 불가 (아머리 전용)", 10, ThemeTokens.IdleText, 976f, 30f, 220f, 18f, TextAnchor.MiddleRight);
            var backBtn = CreateVirtButton(rootRt, "BtnClose", "전투 복귀", new Color(0.035f, 0.095f, 0.145f, 0.90f), 1104f, 14f, 158f, 34f, 12);
            _backBtnText = backBtn.GetComponentInChildren<Text>();
            _backBtnText.color = ThemeTokens.IceWhite;
            backBtn.onClick.AddListener(() => BackClicked?.Invoke());

            // Left column: HARDPOINTS & SOCKETS + PART SPEC
            CreateVirtText(rootRt, "LeftHdr", "HARDPOINTS & SOCKETS", 10, ThemeTokens.IceBright, 118f, ColY + 12f, 180f, 16f, TextAnchor.MiddleLeft);
            _leftCountText = CreateVirtText(rootRt, "LeftCount", "STR-01 · 3 / 5", 10, ThemeTokens.IdleText, 328f, ColY + 12f, 176f, 16f, TextAnchor.MiddleRight);
            _slotsParent = CreateVirtContainer(rootRt, "SlotsParent", 26f, ColY + 32f, LeftW - 20f, 356f);

            CreateVirtText(rootRt, "PartSpecHdr", "PART SPEC", 10, ThemeTokens.IceBright, 118f, ColY + 402f, 180f, 16f, TextAnchor.MiddleLeft);
            var piGo = new GameObject("PartSpecIcon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
            piGo.transform.SetParent(rootRt, false);
            var pirt = piGo.GetComponent<RectTransform>();
            pirt.anchorMin = pirt.anchorMax = new Vector2(0.5f, 0.5f);
            pirt.offsetMin = new Vector2(28f - 640f, 360f - (ColY + 462f));
            pirt.offsetMax = new Vector2(66f - 640f, 360f - (ColY + 424f));
            _partSpecIcon = piGo.GetComponent<RawImage>();
            _partSpecIcon.raycastTarget = false;

            _partSpecName = CreateVirtText(rootRt, "PartSpecName", "", 13, ThemeTokens.IceWhite, 232f, ColY + 436f, 300f, 20f, TextAnchor.MiddleLeft);
            _partSpecSub = CreateVirtText(rootRt, "PartSpecSub", "", 10, ThemeTokens.IdleText, 232f, ColY + 455f, 300f, 16f, TextAnchor.MiddleLeft);
            _partPillsRow = CreateVirtContainer(rootRt, "PartPills", 28f, ColY + 474f, LeftW - 24f, 22f).gameObject;
            _partSpecLines = CreateVirtText(rootRt, "PartSpecLines", "", 11, ThemeTokens.TextPrimary, 220f, ColY + 550f, LeftW - 28f, 108f, TextAnchor.UpperLeft);
            _partSpecLines.lineSpacing = 1.32f;

            // Center column: RIG BAY + sockets + filter tabs + owned rigs
            CreateVirtText(rootRt, "MidHdr", "RIG BAY", 10, ThemeTokens.IceBright, 502f, ColY + 12f, 110f, 16f, TextAnchor.MiddleLeft);
            _rigBaySub = CreateVirtText(rootRt, "MidSub", "소켓 튜닝", 10, ThemeTokens.IdleText, 766f, ColY + 12f, 130f, 16f, TextAnchor.MiddleRight);

            var smGo = new GameObject("SelModIcon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
            smGo.transform.SetParent(rootRt, false);
            var smrt = smGo.GetComponent<RectTransform>();
            smrt.anchorMin = smrt.anchorMax = new Vector2(0.5f, 0.5f);
            smrt.offsetMin = new Vector2(458f - 640f, 360f - (ColY + 102f));
            smrt.offsetMax = new Vector2(494f - 640f, 360f - (ColY + 66f));
            _selModIcon = smGo.GetComponent<RawImage>();
            _selModIcon.raycastTarget = false;

            _selModName = CreateVirtText(rootRt, "SelModName", "", 13, ThemeTokens.IceWhite, 650f, ColY + 76f, 290f, 20f, TextAnchor.MiddleLeft);
            _selModSub = CreateVirtText(rootRt, "SelModSub", "", 10, ThemeTokens.TextMuted, 650f, ColY + 95f, 290f, 16f, TextAnchor.MiddleLeft);
            _socketsParent = CreateVirtContainer(rootRt, "SocketsParent", 452f, ColY + 114f, MidW - 24f, 128f);

            CreateVirtText(rootRt, "OwnedHdr", "보유 리그", 11, ThemeTokens.IceWhite, 514f, ColY + 286f, 120f, 18f, TextAnchor.MiddleLeft);
            var fAllBtn = CreateVirtButton(rootRt, "BtnFilterAll", "전체 0", new Color(0.055f, 0.14f, 0.24f, 0.90f), 708f, ColY + 276f, 62f, 20f, 10);
            _filterAllText = fAllBtn.GetComponentInChildren<Text>();
            fAllBtn.onClick.AddListener(() => { _compatOnly = false; _rigScroll = 0f; SfxRequested?.Invoke("ui_click"); if (_lastWorld != null) Refresh(_lastWorld); });

            var fCmpBtn = CreateVirtButton(rootRt, "BtnFilterCompat", "호환 0", new Color(0.02f, 0.048f, 0.088f, 0.80f), 774f, ColY + 276f, 62f, 20f, 10);
            _filterCompatText = fCmpBtn.GetComponentInChildren<Text>();
            fCmpBtn.onClick.AddListener(() => { _compatOnly = true; _rigScroll = 0f; SfxRequested?.Invoke("ui_click"); if (_lastWorld != null) Refresh(_lastWorld); });

            _rigsParent = CreateVirtContainer(rootRt, "RigsParent", 452f, ColY + 312f, MidW - 24f, RigViewportHeight);
            _rigsParent.gameObject.AddComponent<RectMask2D>();
            var rpImg = _rigsParent.gameObject.GetComponent<Image>() ?? _rigsParent.gameObject.AddComponent<Image>();
            rpImg.color = new Color(0f, 0f, 0f, 0.004f);
            rpImg.raycastTarget = true;
            _rigContentRt = UiTheme.CreatePanel(_rigsParent, "RigContent", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -RigViewportHeight), Vector2.zero, raycastTarget: false);
            _rigContentRt.pivot = new Vector2(0.5f, 1f);
            var rTrack = UiTheme.CreatePanel(_rigsParent, "RigScrollTrack", new Color(0.06f, 0.14f, 0.22f, 0.45f),
                new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-6f, 0f), new Vector2(-1f, 0f), raycastTarget: false);
            _rigScrollThumb = UiTheme.CreatePanel(rTrack, "Thumb", ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -48f), Vector2.zero, raycastTarget: false);
            _rigScrollThumb.pivot = new Vector2(0.5f, 1f);
            rTrack.gameObject.SetActive(false);

            // Right column: Full 18-row 4-section SHIP SPEC + bottom readiness meters
            CreateVirtText(rootRt, "RightHdr", "SHIP SPEC", 10, ThemeTokens.IceBright, 916f, ColY + 12f, 120f, 16f, TextAnchor.MiddleLeft);
            CreateVirtText(rootRt, "RightLive", "LIVE TELEMETRY", 10, ThemeTokens.IdleText, 1184f, ColY + 12f, 140f, 16f, TextAnchor.MiddleRight);

            int[] secCounts = { 5, 4, 6, 3 };
            float curY = ColY + 34f;
            int rIdx = 0;
            for (int s = 0; s < 4; s++)
            {
                _secHeaders[s] = CreateVirtText(rootRt, $"Sec_{s}", "", 10, ThemeTokens.IceBright, 1054f, curY + 8f, RightW - 24f, 16f, TextAnchor.MiddleLeft);
                curY += 20f;
                for (int r = 0; r < secCounts[s]; r++)
                {
                    _specRows[rIdx++] = new SpecRow
                    {
                        Y = curY,
                        Label = CreateVirtText(rootRt, $"SL_{rIdx}", "", 11, ThemeTokens.TextMuted, 916f, curY + 9f, 118f, 18f, TextAnchor.MiddleLeft),
                        Value = CreateVirtText(rootRt, $"SV_{rIdx}", "", 11, ThemeTokens.IceWhite, 1180f, curY + 9f, 148f, 18f, TextAnchor.MiddleRight)
                    };
                    curY += 20f;
                }
                curY += 10f;
            }

            CreateVirtText(rootRt, "PeakLbl", "PEAK LOAD / CAPACITOR", 9, ThemeTokens.TextMuted, 940f, ColY + 506f, 160f, 14f, TextAnchor.MiddleLeft);
            _peakValText = CreateVirtText(rootRt, "PeakVal", "0 / 420 GJ", 10, ThemeTokens.IceWhite, 1180f, ColY + 506f, 148f, 14f, TextAnchor.MiddleRight);
            CreateVirtText(rootRt, "MassLbl", "TOTAL MASS / HARDPOINTS", 9, ThemeTokens.TextMuted, 940f, ColY + 544f, 160f, 14f, TextAnchor.MiddleLeft);
            _massValText = CreateVirtText(rootRt, "MassVal", "87 t (158%)", 10, ThemeTokens.IceWhite, 1180f, ColY + 544f, 148f, 14f, TextAnchor.MiddleRight);
            _slotDotsText = CreateVirtText(rootRt, "SlotDots", "◆ PRI  ◆ THR  ◆ GEN", 9, ThemeTokens.IceBright, 950f, ColY + 586f, 190f, 16f, TextAnchor.MiddleLeft);
            _readyText = CreateVirtText(rootRt, "CombatReady", "COMBAT READY", 10, ThemeTokens.AccentBright, 1184f, ColY + 586f, 132f, 18f, TextAnchor.MiddleCenter);

            _footerKeys = CreateVirtText(rootRt, "FooterKeys", "", 10, ThemeTokens.IdleText, 1080f, 696f, 360f, 18f, TextAnchor.MiddleRight);

            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
            Root.SetActive(false);
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (visible) UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private static float GetViewportHeight(RectTransform rt, float fallback)
        {
            return (rt != null && rt.rect.height > 1f) ? rt.rect.height : fallback;
        }

        public void HandleWheelScroll(float wheelTicks)
        {
            if (Mathf.Approximately(wheelTicks, 0f) || _rigMaxScroll <= 0f) return;
            _rigScroll = Mathf.Clamp(_rigScroll - wheelTicks * RigWheelStepPx, 0f, _rigMaxScroll);
            ApplyRigScroll();
        }

        private void ApplyRigScroll()
        {
            if (_rigContentRt == null) return;
            _rigContentRt.anchoredPosition = new Vector2(_rigContentRt.anchoredPosition.x, _rigScroll);
            if (_rigScrollThumb != null)
            {
                bool show = _rigMaxScroll > 0.5f;
                _rigScrollThumb.parent.gameObject.SetActive(show);
                if (show)
                {
                    float viewH = GetViewportHeight(_rigsParent as RectTransform, RigViewportHeight);
                    float contentH = viewH + _rigMaxScroll;
                    float frac = Mathf.Clamp01(_rigScroll / Mathf.Max(1f, _rigMaxScroll));
                    float trackH = GetViewportHeight((RectTransform)_rigScrollThumb.parent, viewH);
                    float thumbRatio = Mathf.Clamp(viewH / Mathf.Max(1f, contentH), 0.12f, 1f);
                    float thumbH = Mathf.Max(24f, Mathf.Floor(trackH * thumbRatio));
                    float y = -Mathf.Floor((trackH - thumbH) * frac);
                    _rigScrollThumb.offsetMin = new Vector2(0f, y - thumbH);
                    _rigScrollThumb.offsetMax = new Vector2(0f, y);
                }
            }
        }

        public void TickInput()
        {
            if (!Root.activeSelf || _lastWorld == null) return;
            Keyboard kb = Keyboard.current;
            if (kb == null) return;

            if (kb.fKey.wasPressedThisFrame)
            {
                _compatOnly = !_compatOnly;
                _rigScroll = 0f;
                SfxRequested?.Invoke("ui_click");
                Refresh(_lastWorld);
            }
            else if (kb.downArrowKey.wasPressedThisFrame || kb.sKey.wasPressedThisFrame)
            {
                _rigScroll = Mathf.Clamp(_rigScroll + RigKeyStepPx, 0f, _rigMaxScroll);
                ApplyRigScroll();
            }
            else if (kb.upArrowKey.wasPressedThisFrame || kb.wKey.wasPressedThisFrame)
            {
                _rigScroll = Mathf.Clamp(_rigScroll - RigKeyStepPx, 0f, _rigMaxScroll);
                ApplyRigScroll();
            }
            else if (kb.pageDownKey.wasPressedThisFrame)
            {
                _rigScroll = Mathf.Clamp(_rigScroll + RigPageStepPx, 0f, _rigMaxScroll);
                ApplyRigScroll();
            }
            else if (kb.pageUpKey.wasPressedThisFrame)
            {
                _rigScroll = Mathf.Clamp(_rigScroll - RigPageStepPx, 0f, _rigMaxScroll);
                ApplyRigScroll();
            }
        }

        private int ResolveTargetSocketIndex(ModuleInstance mod)
        {
            if (mod == null || mod.MaxSockets < 1) return 0;
            int idx = Mathf.Clamp(_selectedSocketIdx, 0, mod.MaxSockets - 1);
            if (idx < mod.Sockets.Length && mod.Sockets[idx] != null)
            {
                for (int s = 0; s < mod.MaxSockets && s < mod.Sockets.Length; s++)
                    if (mod.Sockets[s] == null) return s;
            }
            return idx;
        }

        public void Refresh(SimulationWorld world)
        {
            if (world?.Database == null || world.Inventory == null) return;
            _lastWorld = world;
            for (int i = 0; i < _dynamicObjs.Count; i++) UiTheme.DestroySafe(_dynamicObjs[i]);
            _dynamicObjs.Clear();

            bool ko = _loc?.Language == "ko";
            var inv = world.Inventory;
            var db = world.Database;
            if (string.IsNullOrEmpty(_selectedSlotId) && inv.Slots.Count > 0) _selectedSlotId = inv.Slots[0].Id;

            _topTitle.text = ko ? "기체 세팅 및 리그" : "LOADOUT & RIGS";
            _topNote.text = ko ? "모듈 변경 불가 (아머리 전용)" : "Modules locked in-run (Armory only)";
            _backBtnText.text = ko ? "전투 복귀" : "RESUME";
            _rigBaySub.text = ko ? "소켓 튜닝" : "SOCKET TUNING";
            _footerKeys.text = ko ? "[LMB] 선택/장착   [RMB] 리그 해제   [WHEEL] 스크롤   [TAB/ESC] 닫기" : "[LMB] EQUIP   [RMB] UNSOCKET   [TAB/ESC] CLOSE";

            int equippedCount = 0;
            foreach (var s in inv.Slots) if (s.Module != null) equippedCount++;
            _leftCountText.text = $"{(inv.ChassisId ?? "STR-01").ToUpperInvariant()} · {equippedCount} / {inv.Slots.Count}";

            DrawFrameChrome();
            BuildHardpointsAndPartSpec(world, inv, ko);
            BuildRigBay(world, inv, db, ko);
            BuildShipSpecRight(world, inv, db, ko);

            UiTheme.ApplyLocaleFont(_loc, _topKicker, _topTitle, _topNote, _backBtnText, _leftCountText,
                _partSpecName, _partSpecSub, _partSpecLines, _rigBaySub, _selModName, _selModSub,
                _filterAllText, _filterCompatText, _footerKeys, _peakValText, _massValText, _readyText, _slotDotsText);
            UiTheme.ApplyLocaleFont(_loc, _secHeaders);
            foreach (var r in _specRows) UiTheme.ApplyLocaleFont(_loc, r.Label, r.Value);
            UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private void BuildHardpointsAndPartSpec(SimulationWorld world, LoadoutInventory inv, bool ko)
        {
            float y = 0f;
            const float gap = 5f;
            float rowH = Mathf.Min(62f, Mathf.Floor((356f - Mathf.Max(0, inv.Slots.Count - 1) * gap) / Mathf.Max(1, inv.Slots.Count)));
            for (int i = 0; i < inv.Slots.Count; i++)
            {
                var slot = inv.Slots[i];
                bool sel = slot.Id == _selectedSlotId;
                ModuleDef def = slot.Module?.Def;
                Color bg = sel ? new Color(0.055f, 0.14f, 0.24f, 0.90f) : new Color(0.018f, 0.042f, 0.082f, 0.72f);

                var btn = UiTheme.CreateButton(_slotsParent, $"Slot_{slot.Id}", "", bg,
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, y - rowH), new Vector2(0f, y), 11);
                if (sel)
                {
                    UiTheme.CreatePanel(btn.transform, "Rim", ThemeTokens.IceBright, new Vector2(0f, 0f), new Vector2(1f, 0f), Vector2.zero, new Vector2(0f, 1.5f), raycastTarget: false);
                }
                _dynamicObjs.Add(btn.gameObject);

                string tag = !string.IsNullOrEmpty(slot.Def.Tag) ? slot.Def.Tag : slot.SlotType.ToUpperInvariant();
                string inputBadge = tag == "MAIN" ? "  <color=#8de2ff>LMB</color>" : (tag == "SUB" ? "  <color=#ffd070>RMB</color>" : "");
                UiTheme.CreateText(btn.transform, "Tag", $"{tag}  {slot.Def.Label}{inputBadge}", 10, ThemeTokens.IceBright, TextAnchor.MiddleLeft,
                    new Vector2(0f, 1f), new Vector2(0.75f, 1f), new Vector2(8f, -18f), new Vector2(0f, -2f));
                UiTheme.CreateText(btn.transform, "Wt", def != null ? $"{def.Weight:0}t" : (ko ? "비어 있음" : "Empty"), 10, ThemeTokens.TextMuted, TextAnchor.MiddleRight,
                    new Vector2(0.7f, 1f), new Vector2(1f, 1f), Vector2.zero, new Vector2(-8f, -2f));

                if (def != null)
                {
                    Texture2D tex = UiTheme.LoadItemTexture(def.ExtraFields, "modules", def.Id, def.Name);
                    if (tex != null)
                    {
                        var ig = new GameObject("Icon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                        ig.transform.SetParent(btn.transform, false);
                        var rt = ig.GetComponent<RectTransform>();
                        rt.anchorMin = rt.anchorMax = new Vector2(0f, 0.5f);
                        rt.offsetMin = new Vector2(8f, -20f); rt.offsetMax = new Vector2(36f, 8f);
                        var raw = ig.GetComponent<RawImage>();
                        raw.texture = tex; raw.color = UiTheme.ResolveRarityColor(def.Rarity); raw.raycastTarget = false;
                    }
                }
                string modName = def != null ? (ko && !string.IsNullOrEmpty(def.NameKo) ? def.NameKo : def.Name) : (ko ? "모듈 미장착" : "Not Equipped");
                UiTheme.CreateText(btn.transform, "ModName", modName, 12, def != null ? ThemeTokens.IceWhite : ThemeTokens.IdleText, TextAnchor.MiddleLeft,
                    new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(44f, 6f), new Vector2(-86f, -16f));

                int maxS = slot.Module?.MaxSockets ?? 0;
                for (int s = 0; s < maxS && s < 4; s++)
                {
                    RigInstance ri = s < slot.Module.Sockets.Length ? slot.Module.Sockets[s] : null;
                    // Left-to-right socket diamond buttons (LMB select, RMB unsocket, hover preview)
                    float xMin = -8f - (Math.Min(maxS, 4) - s) * 22f;
                    var sb = UiTheme.CreateButton(btn.transform, $"S_{s}", ri != null ? "◆" : "◇", new Color(0.02f, 0.05f, 0.09f, 0.90f),
                        new Vector2(1f, 0.14f), new Vector2(1f, 0.58f), new Vector2(xMin, 0f), new Vector2(xMin + 19f, 0f), 11);
                    sb.GetComponentInChildren<Text>().color = (sel && _selectedSocketIdx == s) ? ThemeTokens.WarningBright : (ri != null ? ThemeTokens.AccentBright : ThemeTokens.IdleText);
                    string cs = slot.Id; int ci = s;
                    bool hasR = ri != null;
                    sb.onClick.AddListener(() => { _selectedSlotId = cs; _selectedSocketIdx = ci; SfxRequested?.Invoke("ui_click"); Refresh(world); });
                    var sh = UiTheme.AttachHooks(sb.gameObject);
                    sh.PointerClicked += ev =>
                    {
                        if (ev.button == PointerEventData.InputButton.Right && hasR)
                        {
                            world.TryUnsocketRigInRun(cs, ci);
                            _hoverUnsocketIdx = -1;
                            SfxRequested?.Invoke("ui_click");
                            RigsModified?.Invoke();
                            Refresh(world);
                        }
                    };
                    sh.PointerEntered += () => { if (hasR) { _selectedSlotId = cs; _hoverUnsocketIdx = ci; _hoverRigId = null; RedrawSpecOnly(world); } };
                    sh.PointerExited += () => { if (_hoverUnsocketIdx == ci) { _hoverUnsocketIdx = -1; RedrawSpecOnly(world); } };
                }

                string captured = slot.Id;
                btn.onClick.AddListener(() => { _selectedSlotId = captured; _selectedSocketIdx = 0; _rigScroll = 0f; SfxRequested?.Invoke("ui_click"); Refresh(world); });
                UiTheme.AttachHooks(btn.gameObject);
                y -= (rowH + gap);
            }

            // Bottom PART SPEC card
            for (int i = _partPillsRow.transform.childCount - 1; i >= 0; i--) UiTheme.DestroySafe(_partPillsRow.transform.GetChild(i).gameObject);
            HardpointSlotState selSlot = inv.GetSlot(_selectedSlotId);
            ModuleDef cur = selSlot?.Module?.Def;
            if (cur == null) { _partSpecIcon.enabled = false; _partSpecName.text = ko ? "선택 모듈 없음" : "None"; _partSpecSub.text = ""; _partSpecLines.text = ""; return; }

            Texture2D pTex = UiTheme.LoadItemTexture(cur.ExtraFields, "modules", cur.Id, cur.Name);
            _partSpecIcon.enabled = pTex != null; _partSpecIcon.texture = pTex; _partSpecIcon.color = UiTheme.ResolveRarityColor(cur.Rarity);
            _partSpecName.text = ko && !string.IsNullOrEmpty(cur.NameKo) ? cur.NameKo : cur.Name;
            _partSpecSub.text = $"{selSlot.Def.Tag}  ·  {cur.Weight:0}t  ·  {selSlot.Module.MaxSockets} sockets";

            var pills = new[] { ("◆ Pwr", new Color(0.95f, 0.36f, 0.32f)), ("◆ Rng", new Color(0.32f, 0.85f, 0.56f)), ("◆ Spd", new Color(0.96f, 0.78f, 0.28f)), ("◆ Cnt", new Color(0.76f, 0.45f, 0.96f)), ("◆ Cst", new Color(0.28f, 0.82f, 1.00f)) };
            float px = 0f;
            foreach (var (lbl, col) in pills)
            {
                var chip = UiTheme.CreatePanel(_partPillsRow.transform, lbl, new Color(col.r * 0.25f, col.g * 0.25f, col.b * 0.25f, 0.86f),
                    new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(px, 0f), new Vector2(px + 54f, 0f));
                UiTheme.CreateText(chip, "T", lbl, 9, col, TextAnchor.MiddleCenter, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
                px += 60f;
            }
            float iv = (float)(cur.FireInterval ?? 0.0);
            _partSpecLines.text =
                $"{(ko ? "피해 / 발사수" : "DMG / Shots")}           {(cur.Damage ?? 0):0} × {Math.Max(1, cur.ShotCount ?? 1)}\n" +
                $"{(ko ? "발사 간격 / 연사율" : "Interval / Rate")}        {iv:0.00}s ({(iv > 0.01f ? 1f / iv : 0f):0.0}/s)\n" +
                $"{(ko ? "에너지 소비" : "Energy Cost")}           {(cur.BaseBatteryCost ?? 0):0} GJ\n" +
                $"{(ko ? "중량" : "Weight")}                  {cur.Weight:0} t";
        }

        private void BuildRigBay(SimulationWorld world, LoadoutInventory inv, GameDatabase db, bool ko)
        {
            HardpointSlotState slot = inv.GetSlot(_selectedSlotId);
            ModuleDef modDef = slot?.Module?.Def;
            if (modDef != null)
            {
                Texture2D mt = UiTheme.LoadItemTexture(modDef.ExtraFields, "modules", modDef.Id, modDef.Name);
                _selModIcon.enabled = mt != null; _selModIcon.texture = mt; _selModIcon.color = UiTheme.ResolveRarityColor(modDef.Rarity);
                _selModName.text = ko && !string.IsNullOrEmpty(modDef.NameKo) ? modDef.NameKo : modDef.Name;
                int used = 0; foreach (var s in slot.Module.Sockets) if (s != null) used++;
                _selModSub.text = $"{(ko ? "중량" : "Weight")} {modDef.Weight:0}t · {(ko ? "소켓" : "Sockets")} {used}/{slot.Module.MaxSockets}";
            }
            else
            {
                _selModIcon.enabled = false; _selModName.text = ko ? "비어 있음" : "Empty"; _selModSub.text = "";
            }

            float sy = 0f;
            int maxS = slot?.Module?.MaxSockets ?? 0;
            for (int s = 0; s < maxS && s < 3; s++)
            {
                RigInstance ri = s < slot.Module.Sockets.Length ? slot.Module.Sockets[s] : null;
                bool active = s == _selectedSocketIdx;
                string lbl = ri?.Def != null ? $"◆ {(ko ? "소켓" : "Socket")} {s + 1} // {(ko && !string.IsNullOrEmpty(ri.Def.NameKo) ? ri.Def.NameKo : ri.Def.Name)}" : $"◇ {(ko ? "소켓" : "Socket")} {s + 1} // {(ko ? "비어 있음" : "EMPTY")}";
                var sb = UiTheme.CreateButton(_socketsParent, $"SockRow_{s}", lbl, active ? new Color(0.06f, 0.16f, 0.26f, 0.94f) : new Color(0.02f, 0.05f, 0.10f, 0.78f),
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, sy - 36f), new Vector2(0f, sy), 11);
                var sbt = sb.GetComponentInChildren<Text>();
                sbt.color = active ? ThemeTokens.IceWhite : ThemeTokens.TextMuted;
                sbt.alignment = TextAnchor.MiddleLeft;
                sbt.rectTransform.offsetMin = new Vector2(10f, 0f);
                sbt.rectTransform.offsetMax = new Vector2(ri != null ? -60f : -8f, 0f);
                if (ri != null)
                {
                    int unsockIdx = s;
                    var uBtn = UiTheme.CreateButton(sb.transform, $"Unsock_{s}", ko ? "해제" : "OUT", new Color(0.38f, 0.10f, 0.12f, 0.90f),
                        new Vector2(1f, 0.16f), new Vector2(1f, 0.84f), new Vector2(-52f, 0f), new Vector2(-6f, 0f), 9);
                    uBtn.GetComponentInChildren<Text>().color = new Color(1f, 0.56f, 0.56f, 1f);
                    uBtn.onClick.AddListener(() =>
                    {
                        if (!string.IsNullOrEmpty(_selectedSlotId) && world.TryUnsocketRigInRun(_selectedSlotId, unsockIdx))
                        {
                            SfxRequested?.Invoke("ui_click");
                            _hoverUnsocketIdx = -1;
                            RigsModified?.Invoke();
                            Refresh(world);
                        }
                    });
                }
                int cs = s;
                sb.onClick.AddListener(() => { _selectedSocketIdx = cs; SfxRequested?.Invoke("ui_click"); Refresh(world); });
                var sHooks = UiTheme.AttachHooks(sb.gameObject);
                bool hasRig = ri != null;
                sHooks.PointerClicked += ev =>
                {
                    if (ev.button == PointerEventData.InputButton.Right && hasRig && !string.IsNullOrEmpty(_selectedSlotId))
                    {
                        if (world.TryUnsocketRigInRun(_selectedSlotId, cs))
                        {
                            SfxRequested?.Invoke("ui_click");
                            _hoverUnsocketIdx = -1;
                            RigsModified?.Invoke();
                            Refresh(world);
                        }
                    }
                };
                sHooks.PointerEntered += () =>
                {
                    if (hasRig && _hoverUnsocketIdx != cs)
                    {
                        _hoverUnsocketIdx = cs;
                        _hoverRigId = null;
                        SfxRequested?.Invoke("ui_hover");
                        RedrawSpecOnly(world);
                    }
                };
                sHooks.PointerExited += () =>
                {
                    if (_hoverUnsocketIdx == cs) { _hoverUnsocketIdx = -1; RedrawSpecOnly(world); }
                };
                _dynamicObjs.Add(sb.gameObject);
                sy -= 40f;
            }

            int compatCount = 0;
            foreach (var r in inv.Rigs) if (r?.Def != null && modDef != null && RigDatabase.IsCompatible(r.Def, modDef)) compatCount++;
            _filterAllText.text = ko ? $"전체 {inv.Rigs.Count}" : $"ALL {inv.Rigs.Count}";
            _filterCompatText.text = ko ? $"호환 {compatCount}" : $"FIT {compatCount}";

            // Compat-first sorting matching inventory_ui.lua
            var sortedRigs = new List<(RigInstance ri, bool compat)>(inv.Rigs.Count);
            for (int i = 0; i < inv.Rigs.Count; i++)
            {
                RigInstance ri = inv.Rigs[i];
                if (ri?.Def == null) continue;
                bool compat = modDef != null && RigDatabase.IsCompatible(ri.Def, modDef);
                if (_compatOnly && !compat) continue;
                sortedRigs.Add((ri, compat));
            }
            sortedRigs.Sort((a, b) => b.compat.CompareTo(a.compat));

            float ry = 0f;
            for (int i = 0; i < sortedRigs.Count; i++)
            {
                RigInstance ri = sortedRigs[i].ri;
                bool compat = sortedRigs[i].compat;

                float dim = compat ? 1f : 0.48f;
                string rn = ko && !string.IsNullOrEmpty(ri.Def.NameKo) ? ri.Def.NameKo : ri.Def.Name;
                var card = UiTheme.CreateButton(_rigContentRt, $"RigCard_{i}", "", new Color(0.018f, 0.042f, 0.082f, 0.85f * dim),
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, ry - 48f), new Vector2(0f, ry), 11);
                UiTheme.CreatePanel(card.transform, "BotLine", ThemeTokens.WithAlpha(compat ? ThemeTokens.IceGlow : ThemeTokens.RailLine, 0.35f * dim),
                    new Vector2(0f, 0f), new Vector2(1f, 0f), Vector2.zero, new Vector2(0f, 1f), raycastTarget: false);
                _dynamicObjs.Add(card.gameObject);

                UiTheme.CreateText(card.transform, "RName", $"{rn}  [{ri.Def.Target}]", 11, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, dim), TextAnchor.MiddleLeft,
                    new Vector2(0f, 1f), new Vector2(0.76f, 1f), new Vector2(12f, -24f), new Vector2(0f, -4f));
                UiTheme.CreateText(card.transform, "RDesc", ri.Def.Description ?? "", 9, ThemeTokens.WithAlpha(ThemeTokens.TextMuted, dim), TextAnchor.MiddleLeft,
                    new Vector2(0f, 0f), new Vector2(0.76f, 0.55f), new Vector2(12f, 4f), Vector2.zero);

                var eqChip = UiTheme.CreatePanel(card.transform, "Eq", new Color(0.04f, 0.12f, 0.20f, 0.90f * dim),
                    new Vector2(0.78f, 0.24f), new Vector2(0.97f, 0.76f), Vector2.zero, Vector2.zero, raycastTarget: false);
                UiTheme.CreateText(eqChip, "T", compat ? (ko ? "장착" : "FIT") : (ko ? "불가" : "N/A"), 10, compat ? ThemeTokens.IceBright : ThemeTokens.IdleText, TextAnchor.MiddleCenter,
                    Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);

                string capturedId = ri.Def.Id;
                bool isCompat = compat;
                card.onClick.AddListener(() =>
                {
                    if (!isCompat || string.IsNullOrEmpty(_selectedSlotId) || slot?.Module == null || slot.Module.MaxSockets < 1)
                    {
                        SfxRequested?.Invoke("ui_error");
                        return;
                    }
                    int targetSock = ResolveTargetSocketIndex(slot.Module);
                    if (world.TrySocketRigInRun(_selectedSlotId, targetSock, capturedId))
                    {
                        _selectedSocketIdx = targetSock;
                        _hoverRigId = null;
                        SfxRequested?.Invoke("ui_equip");
                        RigsModified?.Invoke();
                        Refresh(world);
                    }
                    else SfxRequested?.Invoke("ui_error");
                });
                var cHooks = UiTheme.AttachHooks(card.gameObject);
                cHooks.PointerEntered += () =>
                {
                    if (_hoverRigId != capturedId)
                    {
                        _hoverRigId = capturedId;
                        _hoverUnsocketIdx = -1;
                        SfxRequested?.Invoke("ui_hover");
                        RedrawSpecOnly(world);
                    }
                };
                cHooks.PointerExited += () =>
                {
                    if (_hoverRigId == capturedId) { _hoverRigId = null; RedrawSpecOnly(world); }
                };
                ry -= 52f;
            }

            float rawContentH = sortedRigs.Count > 0 ? sortedRigs.Count * 48f + (sortedRigs.Count - 1) * 4f : 0f;
            float viewportH = GetViewportHeight(_rigsParent as RectTransform, RigViewportHeight);
            _rigMaxScroll = Mathf.Max(0f, rawContentH - viewportH);
            _rigScroll = Mathf.Clamp(_rigScroll, 0f, _rigMaxScroll);
            float contentH = Mathf.Max(viewportH, rawContentH);
            float rightPad = _rigMaxScroll > 0f ? 12f : 0f;
            _rigContentRt.offsetMin = new Vector2(0f, -contentH);
            _rigContentRt.offsetMax = new Vector2(-rightPad, 0f);
            ApplyRigScroll();
        }

        private void RedrawSpecOnly(SimulationWorld world)
        {
            if (world?.Database == null || world.Inventory == null) return;
            DrawFrameChrome();
            BuildShipSpecRight(world, world.Inventory, world.Database, _loc?.Language == "ko");
        }

        private void BuildShipSpecRight(SimulationWorld world, LoadoutInventory inv, GameDatabase db, bool ko)
        {
            ComputedBuild cur = StatCalculator.ComputeBuild(db, inv, default, world.TechBonuses);
            ComputedBuild sim = null;
            if (!string.IsNullOrEmpty(_selectedSlotId))
            {
                var slot = inv.GetSlot(_selectedSlotId);
                if (!string.IsNullOrEmpty(_hoverRigId) && slot?.Module != null && slot.Module.MaxSockets >= 1)
                {
                    int targetSock = ResolveTargetSocketIndex(slot.Module);
                    var simInv = inv.Clone();
                    var simSlot = simInv.GetSlot(_selectedSlotId);
                    var simRig = simInv.CreateRig(_hoverRigId);
                    if (simSlot?.Module != null && simInv.EquipRig(simSlot.Module, targetSock, simRig, out _))
                        sim = StatCalculator.ComputeBuild(db, simInv, default, world.TechBonuses);
                }
                else if (_hoverUnsocketIdx >= 0 && slot?.Module != null)
                {
                    var simInv = inv.Clone();
                    var simSlot = simInv.GetSlot(_selectedSlotId);
                    if (simSlot?.Module != null && simInv.UnequipRig(simSlot.Module, _hoverUnsocketIdx, returnToBag: true) != null)
                        sim = StatCalculator.ComputeBuild(db, simInv, default, world.TechBonuses);
                }
            }
            _secHeaders[0].text = ko ? "방호 성능" : "DEFENSE";
            _secHeaders[1].text = ko ? "화력 관제" : "FIREPOWER";
            _secHeaders[2].text = ko ? "기동 성능" : "MOBILITY";
            _secHeaders[3].text = ko ? "에너지 수지" : "ENERGY";

            float dpsScale = Mathf.Max(1000f, Mathf.Ceil(Mathf.Max(cur.TotalDps, sim != null ? sim.TotalDps : 0f) / 1000f) * 1000f);
            float rate = 0f;
            for (int i = 0; i < cur.AllWeaponModules.Count; i++) if (cur.AllWeaponModules[i].FireInterval > 0.01f) rate += 1f / cur.AllWeaponModules[i].FireInterval;
            float sRate = sim == null ? rate : 0f;
            if (sim != null)
                for (int i = 0; i < sim.AllWeaponModules.Count; i++) if (sim.AllWeaponModules[i].FireInterval > 0.01f) sRate += 1f / sim.AllWeaponModules[i].FireInterval;
            float netEn = cur.BatteryRecharge - (cur.ThrustBatteryCost + cur.ShieldRegenBatteryCost + cur.PassiveBatteryDrain);
            float sNetEn = sim != null ? (sim.BatteryRecharge - (sim.ThrustBatteryCost + sim.ShieldRegenBatteryCost + sim.PassiveBatteryDrain)) : netEn;
            float usableEn = cur.UsableMaxBattery;
            float sUsableEn = sim != null ? sim.UsableMaxBattery : usableEn;
            var rows = new (string l, float v, float sv, float max, string fmt, string unit, bool lowerBetter, bool invertTri, string note, bool isMs)[]
            {
                (ko ? "선체 내구" : "Hull", cur.MaxHull, sim != null ? sim.MaxHull : cur.MaxHull, 6f, "0", "", false, false, null, false),
                (ko ? "장갑 내구" : "Armor", cur.MaxArmor, sim != null ? sim.MaxArmor : cur.MaxArmor, 2400f, "0", "", false, false, null, false),
                (ko ? "펄스 실드" : "Shield", cur.MaxShield, sim != null ? sim.MaxShield : cur.MaxShield, 1500f, "0", "", false, false, null, false),
                (ko ? "실드 재생률" : "Regen", cur.ShieldRegen, sim != null ? sim.ShieldRegen : cur.ShieldRegen, 200f, "0.0", "/s", false, false, null, false),
                (ko ? "실드 재생 지연" : "Delay", cur.ShieldRegenDelay, sim != null ? sim.ShieldRegenDelay : cur.ShieldRegenDelay, 4f, "0.00", "s", true, false, null, false),
                (ko ? "가동 무장 수" : "Weapons", cur.AllWeaponModules.Count, sim != null ? sim.AllWeaponModules.Count : cur.AllWeaponModules.Count, 5f, "0", "", false, false, null, false),
                (ko ? "통합 연사율" : "Fire Rate", rate, sRate, 12f, "0.0", "/s", false, false, null, false),
                (ko ? "최대 DPS" : "Max DPS", cur.TotalDps, sim != null ? sim.TotalDps : cur.TotalDps, dpsScale, "0.0", "", false, false, null, false),
                (ko ? "사격 피크 소비" : "Peak Cost", cur.MaxWeaponBatteryCost, sim != null ? sim.MaxWeaponBatteryCost : cur.MaxWeaponBatteryCost, 200f, "0", " GJ", true, false, null, false),
                (ko ? "순항 속력" : "Cruise", cur.MaxSpeed * 0.1f, (sim != null ? sim.MaxSpeed : cur.MaxSpeed) * 0.1f, 60f, "0.0", " km/s", false, false, null, false),
                (ko ? "부스트 속력" : "Boost", cur.BoostSpeed * 0.1f, (sim != null ? sim.BoostSpeed : cur.BoostSpeed) * 0.1f, 300f, "0.0", " km/s", false, false, null, false),
                (ko ? "부스트 지속" : "Duration", cur.BoostDuration, sim != null ? sim.BoostDuration : cur.BoostDuration, 1.5f, "0.00", "s", false, false, null, false),
                (ko ? "선회 성능" : "Turn", cur.TurnSpeed, sim != null ? sim.TurnSpeed : cur.TurnSpeed, 10f, "0.0", " rad/s", false, true, UnitsFormatter.FormatTurnNote(cur.TurnSpeed), true),
                (ko ? "감속 성능" : "Brake", cur.Brake * 100f, (sim != null ? sim.Brake : cur.Brake) * 100f, 1000f, "0", " %/s", false, true, UnitsFormatter.FormatBrakeNote(cur.Brake), true),
                (ko ? "추진 출력" : "Thrust", cur.Thrust, sim != null ? sim.Thrust : cur.Thrust, 1050f, "0", "", false, false, null, false),
                (ko ? "최대 에너지" : "Max EN", usableEn, sUsableEn, 3000f, "0", " GJ", false, false, null, false),
                (ko ? "에너지 공급 효율" : "Supply", netEn, sNetEn, 300f, "+0.0;-0.0;0.0", " GJ/s", false, false, null, false),
                (ko ? "부스트 소비" : "Boost Cost", cur.BoostCost, sim != null ? sim.BoostCost : cur.BoostCost, 1000f, "0", " GJ/s", true, false, null, false)
            };

            const float barX = 978f, barW = 92f, barH = 4f;
            bool comparing = sim != null;
            for (int i = 0; i < 18; i++)
            {
                var r = rows[i];
                _specRows[i].Label.text = r.l;
                float diff = r.sv - r.v;
                bool changed = comparing && Mathf.Abs(diff) > 0.04f;
                bool improved = r.lowerBetter ? diff < 0f : diff > 0f;
                bool triUp = r.invertTri ? diff < 0f : diff > 0f;
                float ta = (comparing && !changed) ? 0.48f : 0.96f;
                _specRows[i].Label.color = ThemeTokens.WithAlpha(ThemeTokens.TextMuted, ta);
                float by = _specRows[i].Y + 7f;
                float cf = Mathf.Clamp01(MathF.Max(0f, r.v) / MathF.Max(1f, r.max));
                float sf = Mathf.Clamp01(MathF.Max(0f, r.sv) / MathF.Max(1f, r.max));
                _bgAlphaGfx.AddQuad(barX, by, barW, barH, new Color(0.14f, 0.22f, 0.30f, comparing && !changed ? 0.16f : 0.42f));
                if (changed)
                {
                    float minF = MathF.Min(cf, sf), maxF = MathF.Max(cf, sf);
                    Color dCol = improved ? new Color(0.35f, 0.85f, 1f, 0.98f) : new Color(1f, 0.39f, 0.39f, 0.98f);
                    _bgAlphaGfx.AddQuad(barX, by, MathF.Max(1.5f, barW * minF), barH, new Color(0.84f, 0.90f, 0.96f, 0.80f));
                    _bgAlphaGfx.AddQuad(barX + barW * minF, by, MathF.Max(2f, barW * (maxF - minF)), barH, dCol);
                    string cs = r.isMs ? (i == 12 ? UnitsFormatter.FormatMs(UnitsFormatter.TurnSpeedToFlipMs(r.v)) : UnitsFormatter.FormatMs(UnitsFormatter.BrakeToDecel90Ms(r.v * 0.01f))) : r.v.ToString(r.fmt);
                    string ss = r.isMs ? (i == 12 ? UnitsFormatter.FormatMs(UnitsFormatter.TurnSpeedToFlipMs(r.sv)) : UnitsFormatter.FormatMs(UnitsFormatter.BrakeToDecel90Ms(r.sv * 0.01f))) : r.sv.ToString(r.fmt);
                    _specRows[i].Value.text = $"{cs} > {ss}{(r.isMs ? "" : r.unit)} {(triUp ? "▲" : "▼")}";
                    _specRows[i].Value.color = dCol;
                }
                else
                {
                    _bgAlphaGfx.AddQuad(barX, by, MathF.Max(1.5f, barW * cf), barH, new Color(0.84f, 0.90f, 0.96f, comparing ? 0.36f : 0.86f));
                    _specRows[i].Value.text = string.IsNullOrEmpty(r.note) ? (r.v.ToString(r.fmt) + r.unit) : $"{r.v.ToString(r.fmt)}{r.unit} {r.note}";
                    _specRows[i].Value.color = ThemeTokens.WithAlpha(ThemeTokens.IceWhite, ta);
                }
            }

            _peakValText.text = $"{cur.MaxSingleActionBatteryCost:0} / {cur.UsableMaxBattery:0} GJ";
            int usedSlots = 0; foreach (var sl in inv.Slots) if (sl.Module != null) usedSlots++;
            _massValText.text = $"{cur.TotalWeight:0} t ({cur.WeightPct:0}%) / {usedSlots}·{inv.Slots.Count}";
            float pkFrac = Mathf.Clamp01(cur.MaxSingleActionBatteryCost / MathF.Max(1f, cur.UsableMaxBattery));
            float msFrac = Mathf.Clamp01(cur.WeightPct / 300f);
            _bgAlphaGfx.AddQuad(860f, ColY + 520f, 386f, 4f, new Color(0.14f, 0.22f, 0.30f, 0.50f));
            _bgAlphaGfx.AddQuad(860f, ColY + 520f, MathF.Max(2f, 386f * pkFrac), 4f, ThemeTokens.IceBright);
            _bgAlphaGfx.AddQuad(860f, ColY + 558f, 386f, 4f, new Color(0.14f, 0.22f, 0.30f, 0.50f));
            _bgAlphaGfx.AddQuad(860f, ColY + 558f, MathF.Max(2f, 386f * msFrac), 4f, (cur.WeightStatus == WeightStatus.Overload || cur.WeightStatus == WeightStatus.Blocked) ? ThemeTokens.WarningBright : ThemeTokens.AccentBright);
            _bgAlphaGfx.Commit();
            _bgAddGfx.Commit();

            var sb = new System.Text.StringBuilder();
            foreach (var s in inv.Slots) if (s.Module != null) sb.Append($"◆ {s.Def.Tag}  ");
            _slotDotsText.text = sb.ToString();
            bool valid = inv.ValidateLoadout().Warnings.Count == 0;
            _readyText.text = valid ? (ko ? "SYSTEM NOMINAL" : "COMBAT READY") : "CHECK LOADOUT";
        }

        private void DrawFrameChrome()
        {
            _bgAlphaGfx.ClearGeometry();
            _bgAddGfx.ClearGeometry();
            // Split left column with 10px gap matching love_07_inventory.png!
            DrawGlassColumn(18f, ColY, LeftW, 384f);
            DrawGlassColumn(18f, ColY + 394f, LeftW, ColH - 394f);
            DrawGlassColumn(440f, ColY, MidW, ColH);
            DrawGlassColumn(848f, ColY, RightW, ColH);
            _bgAlphaGfx.AddRectOutline(1104f, 14f, 158f, 34f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            _bgAddGfx.AddAnamorphicFlare(1104f, 48f, 12f, 9f, 0.45f, 3.5f, 2.5f, 0.85f, 22f, 2.5f, 0.40f, 2f, 10f, 0.45f, ThemeTokens.IceGlow);
            _bgAlphaGfx.AddRectOutline(1118f, ColY + 577f, 132f, 18f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.AccentBright, 0.72f));
        }

        private void DrawGlassColumn(float x, float y, float w, float h)
        {
            _bgAlphaGfx.AddQuad(x, y, w, h, new Color(0.014f, 0.030f, 0.056f, 0.86f));
            _bgAlphaGfx.AddQuad(x, y, w, 24f, new Color(0.045f, 0.11f, 0.19f, 0.48f));
            _bgAlphaGfx.AddLine(x, y + 24f, x + w, y + 24f, 1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.30f));
            _bgAlphaGfx.AddRectOutline(x, y, w, h, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f));
            _bgAddGfx.AddLine(x, y, x + 90f, y, 1.8f, ThemeTokens.IceBright);
        }

        private static Transform CreateVirtContainer(Transform parent, string name, float vx, float vy, float w, float h)
        {
            return UiTheme.CreatePanel(parent, name, Color.clear, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2(vx - 640f, (360f - vy) - h), new Vector2((vx - 640f) + w, 360f - vy));
        }

        private static Text CreateVirtText(Transform parent, string name, string content, int size, Color col, float vx, float vy, float w, float h, TextAnchor align)
        {
            return UiTheme.CreateText(parent, name, content, size, col, align,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2((vx - 640f) - w * 0.5f, (360f - vy) - h * 0.5f),
                new Vector2((vx - 640f) + w * 0.5f, (360f - vy) + h * 0.5f));
        }

        private static Button CreateVirtButton(Transform parent, string name, string label, Color bg, float vx, float vy, float w, float h, int size)
        {
            return UiTheme.CreateButton(parent, name, label, bg, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2(vx - 640f, (360f - vy) - h), new Vector2((vx - 640f) + w, 360f - vy), size);
        }
    }
}
