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
    internal sealed class NodeHoldTrigger : MonoBehaviour, IPointerDownHandler, IPointerUpHandler, IPointerExitHandler
    {
        public Action Pressed;
        public Action Released;

        public void OnPointerDown(PointerEventData eventData) => Pressed?.Invoke();
        public void OnPointerUp(PointerEventData eventData) => Released?.Invoke();
        public void OnPointerExit(PointerEventData eventData) => Released?.Invoke();
    }

    /// <summary>
    /// 1:1 visual parity rebuild of src/ui/tech_tree_ui.lua verified against love_06_tech_tree.png:
    /// - Floating bare ARMORY header, dual tabs ("기체 조립 | 테크트리" active), "저장 후 나가기", chassis selector pill
    /// - 3D-tilted full-screen perspective grid floor + polar rings + glowing center SERAPH ship
    /// - Tier-specific polygon nodes (octagon, diamond, hexagon) with bespoke vector emblems & glowing conduits
    /// - 1.0s perimeter-tracing hold-to-unlock/unassign (AddPartialPolygonLoop) with glowing spark tip
    /// - Dark frosted 3D-tilted right NODE SPEC card ("해금 완료", "CORE R0", category pills, core footer bar)
    /// </summary>
    public sealed class TechTreeView
    {
        private const float BoardCx = 632f;
        private const float BoardCy = 378f;
        private const float MinZoom = 0.34f;
        private const float MaxZoom = 0.76f;
        private const float InspW = 332f;
        private const float InspH = 490f;
        public const float HoldDuration = 1.0f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly VectorCanvasGraphic _chromeAlphaGfx;
        private readonly VectorCanvasGraphic _chromeAddGfx;
        private readonly RectTransform _boardTiltedRt;
        private readonly VectorCanvasGraphic _boardAlphaGfx;
        private readonly VectorCanvasGraphic _boardAddGfx;
        private readonly Transform _nodeButtonsLayer;
        private readonly RectTransform _inspectorRt;
        private readonly VectorCanvasGraphic _inspAlphaGfx;
        private readonly VectorCanvasGraphic _inspAddGfx;

        private readonly Text _armoryWordmark;
        private readonly Text _armoryTabText;
        private readonly Text _techTabText;
        private readonly Text _backBtnText;
        private readonly Text _chassisPillText;
        private readonly Text _gpText;
        private readonly Text _footerKeysText;

        private readonly Text _inspHeaderLeft;
        private readonly Text _inspStatusRight;
        private readonly Text _inspTierTag;
        private readonly Text _inspTitle;
        private readonly Text _inspDesc;
        private readonly Text _inspBonusSummary;
        private readonly Text _inspFooterNote;
        private readonly Text _inspActionLabel;
        private readonly GameObject _inspPillsRow;
        private readonly List<GameObject> _nodeObjs = new List<GameObject>();

        private GameDatabase _lastDb;
        private TechTreeService _lastService;
        private string _lastChassisId;
        private string _selectedNodeId;
        private string _holdingNodeId;
        private float _holdTimer;
        private float _zoom = 0.56f;
        private Vector2 _panOffset = Vector2.zero;
        private float _animTime;

        public string SelectedNodeId => _selectedNodeId;
        public float CurrentHoldProgress => Mathf.Clamp01(_holdTimer / HoldDuration);

        public event Action BackClicked;
        public event Action ArmoryTabClicked;
        public event Action TechChanged;
        public event Action<string> SfxRequested;
        public event Action<int> ChassisSwitchRequested;

        public TechTreeView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "TechTreeRoot", new Color(0.006f, 0.014f, 0.030f, 0.24f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            // 3D-tilted full-screen orbital perspective grid floor & node graph
            _boardTiltedRt = UiTheme.CreatePanel(rootRt, "OrbitalBoardTilted", new Color(0f, 0f, 0f, 0.004f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero, raycastTarget: true);
            _boardTiltedRt.localRotation = Quaternion.Euler(14f, 0f, -4f);
            var boardHooks = UiTheme.AttachHooks(_boardTiltedRt.gameObject);
            boardHooks.Dragged += ev =>
            {
                _panOffset += new Vector2(ev.delta.x, -ev.delta.y);
                _panOffset.x = Mathf.Clamp(_panOffset.x, -420f, 420f);
                _panOffset.y = Mathf.Clamp(_panOffset.y, -300f, 300f);
                RedrawCached();
            };
            boardHooks.Scrolled += ev =>
            {
                _zoom = Mathf.Clamp(_zoom + ev.scrollDelta.y * 0.04f, MinZoom, MaxZoom);
                RedrawCached();
            };
            _boardAlphaGfx = UiTheme.CreateVectorLayer(_boardTiltedRt, "OrbitalAlpha", additive: false);
            _boardAddGfx = UiTheme.CreateVectorLayer(_boardTiltedRt, "OrbitalAdditive", additive: true);
            _boardAlphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _boardAddGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _nodeButtonsLayer = UiTheme.CreatePanel(_boardTiltedRt, "NodeButtonsLayer", Color.clear,
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);

            // Overlay floating top chrome & bottom footer bar
            _chromeAlphaGfx = UiTheme.CreateVectorLayer(rootRt, "TechChromeAlpha", additive: false);
            _chromeAddGfx = UiTheme.CreateVectorLayer(rootRt, "TechChromeAdd", additive: true);
            _chromeAlphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _chromeAddGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            _armoryWordmark = CreateVirtText(rootRt, "ArmoryWordmark", "ARMORY", 26, ThemeTokens.IceWhite, 108f, 32f, 180f, 36f, TextAnchor.MiddleLeft);
            _gpText = CreateVirtText(rootRt, "GpLabel", "0 GP", 11, ThemeTokens.WarningBright, 640f, 16f, 180f, 18f, TextAnchor.MiddleCenter);

            var armBtn = CreateVirtButton(rootRt, "BtnArmoryTab", "기체 조립", new Color(0.02f, 0.048f, 0.088f, 0.78f), 494f, 44f, 140f, 30f, 12);
            _armoryTabText = armBtn.GetComponentInChildren<Text>();
            _armoryTabText.color = ThemeTokens.IdleText;
            armBtn.onClick.AddListener(() => ArmoryTabClicked?.Invoke());

            var techBtn = CreateVirtButton(rootRt, "BtnTechTab", "테크트리", new Color(0.045f, 0.11f, 0.19f, 0.88f), 646f, 44f, 140f, 30f, 12);
            _techTabText = techBtn.GetComponentInChildren<Text>();
            _techTabText.color = ThemeTokens.IceWhite;

            var backBtn = CreateVirtButton(rootRt, "BtnBack", "저장 후 나가기", new Color(0.03f, 0.075f, 0.135f, 0.88f), 1094f, 28f, 162f, 36f, 12);
            _backBtnText = backBtn.GetComponentInChildren<Text>();
            _backBtnText.color = ThemeTokens.IceWhite;
            backBtn.onClick.AddListener(() => BackClicked?.Invoke());

            // Subtle chassis pill beneath tabs matching love_06_tech_tree.png + clickable < / > arrows
            _chassisPillText = CreateVirtText(rootRt, "ChassisPill", "<   STR-01 · 스트라이커 MK-I (01/08)   >", 11, ThemeTokens.IceWhite, 640f, 108f, 310f, 24f, TextAnchor.MiddleCenter);
            CreateVirtButton(rootRt, "BtnChassisPrev", "<", Color.clear, 482f, 96f, 32f, 24f, 12)
                .onClick.AddListener(() => { SfxRequested?.Invoke("ui_click"); ChassisSwitchRequested?.Invoke(-1); });
            CreateVirtButton(rootRt, "BtnChassisNext", ">", Color.clear, 766f, 96f, 32f, 24f, 12)
                .onClick.AddListener(() => { SfxRequested?.Invoke("ui_click"); ChassisSwitchRequested?.Invoke(1); });

            // Subtle zoom buttons tucked above bottom keycaps
            CreateVirtButton(rootRt, "BtnZoomOut", "-", new Color(0.02f, 0.05f, 0.09f, 0.75f), 818f, 650f, 26f, 22f, 13)
                .onClick.AddListener(() => { _zoom = Mathf.Clamp(_zoom - 0.08f, MinZoom, MaxZoom); RedrawCached(); });
            CreateVirtButton(rootRt, "BtnZoomIn", "+", new Color(0.02f, 0.05f, 0.09f, 0.75f), 848f, 650f, 26f, 22f, 13)
                .onClick.AddListener(() => { _zoom = Mathf.Clamp(_zoom + 0.08f, MinZoom, MaxZoom); RedrawCached(); });

            _footerKeysText = CreateVirtText(rootRt, "FooterKeys", "", 10, ThemeTokens.IdleText, 996f, 678f, 520f, 18f, TextAnchor.MiddleRight);

            // Dark frosted 3D-tilted right NODE SPEC glass card matching love_06_tech_tree.png
            _inspectorRt = UiTheme.CreateFrostedPanel(rootRt, "NodeInspectorCard", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(InspW, InspH),
                new Vector2(1f, 0.5f), new Vector2(1f, 0.5f),
                new Vector2(-28f - InspW, -InspH * 0.5f - 10f), new Vector2(-28f, InspH * 0.5f - 10f), 10f);
            _inspectorRt.localRotation = Quaternion.Euler(0f, -7f, 0f);
            UiTheme.CreatePanel(_inspectorRt, "DarkWash", new Color(0.012f, 0.026f, 0.052f, 0.74f),
                Vector2.zero, Vector2.one, new Vector2(1f, 1f), new Vector2(-1f, -1f));

            _inspAlphaGfx = UiTheme.CreateVectorLayer(_inspectorRt, "InspAlpha", additive: false);
            _inspAddGfx = UiTheme.CreateVectorLayer(_inspectorRt, "InspAdd", additive: true);
            _inspAlphaGfx.VirtualSizeOverride = new Vector2(InspW, InspH);
            _inspAddGfx.VirtualSizeOverride = new Vector2(InspW, InspH);

            _inspHeaderLeft = CreatePanelText(_inspectorRt, "HeaderLeft", "NODE SPEC", 10, ThemeTokens.IceWhite, 12f, 4f, 140f, 20f, TextAnchor.MiddleLeft, InspW, InspH);
            _inspStatusRight = CreatePanelText(_inspectorRt, "StatusRight", "", 10, ThemeTokens.IceBright, InspW - 140f, 4f, 126f, 20f, TextAnchor.MiddleRight, InspW, InspH);
            _inspTierTag = CreatePanelText(_inspectorRt, "TierTag", "CORE R0", 10, ThemeTokens.IdleText, InspW - 110f, 36f, 96f, 16f, TextAnchor.MiddleRight, InspW, InspH);
            _inspTitle = CreatePanelText(_inspectorRt, "NodeTitle", "", 15, ThemeTokens.IceWhite, 14f, 44f, InspW - 96f, 26f, TextAnchor.MiddleLeft, InspW, InspH);

            _inspPillsRow = UiTheme.CreatePanel(_inspectorRt, "PillsRow", Color.clear,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -94f), new Vector2(-14f, -74f)).gameObject;

            _inspDesc = CreatePanelText(_inspectorRt, "NodeDesc", "", 12, ThemeTokens.TextPrimary, 14f, 108f, InspW - 28f, 110f, TextAnchor.UpperLeft, InspW, InspH);
            _inspBonusSummary = CreatePanelText(_inspectorRt, "BonusSummary", "", 11, ThemeTokens.TextMuted, 14f, 232f, InspW - 28f, 175f, TextAnchor.UpperLeft, InspW, InspH);
            _inspBonusSummary.lineSpacing = 1.25f;
            _inspFooterNote = CreatePanelText(_inspectorRt, "FooterNote", "", 10, ThemeTokens.IdleText, 14f, InspH - 70f, InspW - 28f, 16f, TextAnchor.MiddleLeft, InspW, InspH);

            var actBtn = CreatePanelButton(_inspectorRt, "BtnApplyNode", "", new Color(0.032f, 0.072f, 0.130f, 0.88f), 14f, InspH - 46f, InspW - 28f, 32f, 11, InspW, InspH);
            _inspActionLabel = actBtn.GetComponentInChildren<Text>();
            _inspActionLabel.color = ThemeTokens.IceWhite;
            actBtn.onClick.AddListener(() => TriggerImmediateToggleSelected());

            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
            DrawStaticChrome();
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (!visible)
            {
                _holdingNodeId = null;
                _holdTimer = 0f;
            }
            else
            {
                UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
            }
        }

        public void TickInput()
        {
            if (!Root.activeSelf) return;
            Keyboard kb = Keyboard.current;
            if (kb == null) return;

            if (kb.fKey.wasPressedThisFrame)
            {
                _zoom = 0.56f;
                _panOffset = Vector2.zero;
                SfxRequested?.Invoke("ui_click");
                RedrawCached();
            }
            else if (kb.cKey.wasPressedThisFrame)
            {
                SfxRequested?.Invoke("ui_click");
                ArmoryTabClicked?.Invoke();
            }
            else if (kb.leftArrowKey.wasPressedThisFrame)
            {
                SfxRequested?.Invoke("ui_click");
                ChassisSwitchRequested?.Invoke(-1);
            }
            else if (kb.rightArrowKey.wasPressedThisFrame)
            {
                SfxRequested?.Invoke("ui_click");
                ChassisSwitchRequested?.Invoke(1);
            }
        }

        public void Tick(float realDt)
        {
            if (!Root.activeSelf || _lastDb == null || _lastService == null) return;
            _animTime += MathF.Max(0f, realDt);

            if (!string.IsNullOrEmpty(_holdingNodeId))
            {
                _holdTimer += MathF.Max(0f, realDt);
                if (_holdTimer >= HoldDuration)
                {
                    string target = _holdingNodeId;
                    _holdingNodeId = null;
                    _holdTimer = 0f;
                    ExecuteNodeToggle(target);
                }
                else
                {
                    DrawOrbitalGraph();
                }
            }
        }

        public bool StepHoldForNode(string nodeId, float holdSeconds)
        {
            if (_lastDb == null || _lastService == null || string.IsNullOrEmpty(nodeId)) return false;
            _selectedNodeId = nodeId;
            _holdingNodeId = nodeId;
            _holdTimer = 0f;
            Tick(holdSeconds);
            return string.IsNullOrEmpty(_holdingNodeId);
        }

        public void Refresh(GameDatabase db, TechTreeService service, string chassisId)
        {
            _lastDb = db;
            _lastService = service;
            _lastChassisId = chassisId;
            if (db == null || service == null) return;

            bool ko = _loc?.Language == "ko";
            _armoryTabText.text = ko ? "기체 조립" : "ASSEMBLY";
            _techTabText.text = ko ? "테크트리" : "TECH TREE";
            _backBtnText.text = ko ? "저장 후 나가기" : "SAVE & EXIT";
            _gpText.text = $"{service.GladiatorPoints} GP";
            _chassisPillText.text = $"<   {(chassisId ?? "STR-01").ToUpperInvariant()} · {(db.Chassis.Get(chassisId)?.Name ?? "STRIKER MK-I").ToUpperInvariant()} (01/08)   >";
            _footerKeysText.text = ko
                ? "[LMB] 길게 누르기: 해금/취소   [DRAG] 이동   [WHEEL] 확대/축소   [F] 화면 맞춤   [C] 기체 조립   [ESC] 뒤로"
                : "[LMB] HOLD: UNLOCK/REFUND   [DRAG] PAN   [WHEEL] ZOOM   [F] FIT   [C] ASSEMBLY   [ESC] BACK";

            TechTreeDef tree = db.TechTrees?.Get(chassisId);
            if (tree != null && string.IsNullOrEmpty(_selectedNodeId) && tree.Nodes.Count > 0)
            {
                _selectedNodeId = tree.Nodes[0].Id;
            }

            DrawStaticChrome();
            RebuildNodeButtons(tree, service, chassisId);
            DrawOrbitalGraph();
            RefreshInspector(tree, service, chassisId);

            UiTheme.ApplyLocaleFont(_loc, _armoryWordmark, _armoryTabText, _techTabText, _backBtnText, _chassisPillText, _gpText,
                _footerKeysText, _inspHeaderLeft, _inspStatusRight, _inspTierTag, _inspTitle, _inspDesc, _inspBonusSummary, _inspFooterNote, _inspActionLabel);
            UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private void RedrawCached()
        {
            if (_lastDb != null && _lastService != null) Refresh(_lastDb, _lastService, _lastChassisId);
        }

        private void RebuildNodeButtons(TechTreeDef tree, TechTreeService service, string chassisId)
        {
            for (int i = 0; i < _nodeObjs.Count; i++) UiTheme.DestroySafe(_nodeObjs[i]);
            _nodeObjs.Clear();
            if (tree == null) return;

            HashSet<string> visible = service.ComputeVisibleNodes(chassisId);
            for (int i = 0; i < tree.Nodes.Count; i++)
            {
                TechNodeDef node = tree.Nodes[i];
                if (!visible.Contains(node.Id)) continue;

                Vector2 pt = NodeToVirtual(node);
                float sz = node.Ring == 0 ? 48f : 38f;
                float lx = pt.x - 640f;
                float ly = 360f - pt.y;
                // Transparent hit target so bespoke vector polygons & emblems shine cleanly
                var btn = UiTheme.CreateButton(_nodeButtonsLayer, $"Node_{node.Id}", "", new Color(0f, 0f, 0f, 0.005f),
                    new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                    new Vector2(lx - sz * 0.5f, ly - sz * 0.5f), new Vector2(lx + sz * 0.5f, ly + sz * 0.5f), 10);

                string capturedId = node.Id;
                btn.onClick.AddListener(() =>
                {
                    _selectedNodeId = capturedId;
                    SfxRequested?.Invoke("ui_click");
                    DrawOrbitalGraph();
                    RefreshInspector(tree, service, chassisId);
                });
                var nHooks = UiTheme.AttachHooks(btn.gameObject);
                nHooks.PointerEntered += () =>
                {
                    if (_selectedNodeId != capturedId)
                    {
                        _selectedNodeId = capturedId;
                        SfxRequested?.Invoke("ui_hover");
                        DrawOrbitalGraph();
                        RefreshInspector(tree, service, chassisId);
                    }
                };

                var hold = btn.gameObject.AddComponent<NodeHoldTrigger>();
                hold.Pressed = () =>
                {
                    _selectedNodeId = capturedId;
                    _holdingNodeId = capturedId;
                    _holdTimer = 0f;
                    RefreshInspector(tree, service, chassisId);
                };
                hold.Released = () =>
                {
                    if (_holdingNodeId == capturedId)
                    {
                        _holdingNodeId = null;
                        _holdTimer = 0f;
                        DrawOrbitalGraph();
                    }
                };
                _nodeObjs.Add(btn.gameObject);
            }
        }

        private void DrawStaticChrome()
        {
            _chromeAlphaGfx.ClearGeometry();
            _chromeAddGfx.ClearGeometry();

            // Active tech tab top bevel
            _chromeAlphaGfx.AddRectOutline(494f, 44f, 140f, 30f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.42f));
            _chromeAlphaGfx.AddRectOutline(646f, 44f, 140f, 30f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.85f));
            _chromeAddGfx.AddLine(646f, 44f, 786f, 44f, 2.0f, ThemeTokens.IceWhite);

            // Top-right Save & Exit chamfered outline + starburst
            _chromeAlphaGfx.AddRectOutline(1094f, 28f, 162f, 36f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            _chromeAddGfx.AddAnamorphicFlare(1094f, 64f, 14f, 10f, 0.55f, 4f, 3f, 0.90f, 26f, 3f, 0.45f, 2.5f, 12f, 0.55f, ThemeTokens.IceGlow);

            // Chassis selector pill beneath dual tabs
            _chromeAlphaGfx.AddQuad(482f, 96f, 316f, 24f, new Color(0.015f, 0.032f, 0.062f, 0.72f));
            _chromeAlphaGfx.AddRectOutline(482f, 96f, 316f, 24f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.52f));

            // Faint corner frame line echoing love_06_tech_tree.png
            _chromeAlphaGfx.AddLine(36f, 640f, 1244f, 640f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.14f));
            _chromeAlphaGfx.Commit();
            _chromeAddGfx.Commit();

            _inspAlphaGfx.ClearGeometry();
            _inspAddGfx.ClearGeometry();
            _inspAlphaGfx.AddQuad(0f, 0f, InspW, 28f, new Color(0.06f, 0.14f, 0.24f, 0.44f));
            _inspAlphaGfx.AddLine(0f, 28f, InspW, 28f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f));
            _inspAlphaGfx.AddLine(0f, 0f, InspW, 0f, 1.4f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            _inspAlphaGfx.AddLine(0f, 0f, 0f, InspH, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f));
            _inspAlphaGfx.AddLine(InspW, 0f, InspW, InspH - 10f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f));
            _inspAlphaGfx.AddLine(0f, InspH, InspW - 10f, InspH, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f));
            _inspAlphaGfx.AddLine(InspW - 10f, InspH, InspW, InspH - 10f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f));
            _inspAlphaGfx.AddRectOutline(14f, InspH - 46f, InspW - 28f, 32f, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.50f));
            _inspAddGfx.AddLine(0f, 0f, 100f, 0f, 2.0f, ThemeTokens.IceWhite);
            _inspAddGfx.AddAnamorphicFlare(4f, 0f, 16f, 10f, 0.46f, 4.5f, 3f, 0.88f, 38f, 2.6f, 0.44f, 2.2f, 12f, 0.44f, ThemeTokens.IceGlow);
            _inspAlphaGfx.Commit();
            _inspAddGfx.Commit();
        }

        private void DrawOrbitalGraph()
        {
            _boardAlphaGfx.ClearGeometry();
            _boardAddGfx.ClearGeometry();

            Vector2 origin = new Vector2(BoardCx + _panOffset.x, BoardCy + _panOffset.y);
            float step = (_lastDb?.TechTrees?.RingStep ?? 110f) * _zoom;

            // 1. Full-screen 3D-tilted perspective grid floor matching love_06_tech_tree.png
            Color gridCol = ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.055f);
            for (float x = -120f; x <= 1400f; x += 58f) _boardAlphaGfx.AddLine(x, -120f, x, 860f, 1f, gridCol);
            for (float y = -120f; y <= 860f; y += 58f) _boardAlphaGfx.AddLine(-120f, y, 1400f, y, 1f, gridCol);

            // Polar orbital rings & 12 radial spokes
            for (int ring = 1; ring <= 4; ring++)
                _boardAlphaGfx.AddRing(origin.x, origin.y, ring * step, 1.0f, 64, ThemeTokens.WithAlpha(ThemeTokens.RailLine, ring == 1 ? 0.28f : 0.16f));
            for (int s = 0; s < 12; s++)
            {
                float a = s * (30f * Mathf.Deg2Rad);
                _boardAlphaGfx.AddLine(
                    origin.x + MathF.Cos(a) * step * 0.42f, origin.y + MathF.Sin(a) * step * 0.42f,
                    origin.x + MathF.Cos(a) * step * 4.2f, origin.y + MathF.Sin(a) * step * 4.2f,
                    1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.12f));
            }

            // Glowing luminous center SERAPH ship at Ring 0 origin
            const float shipScale = 1.65f;
            _boardAddGfx.AddSoftEllipse(origin.x, origin.y, 46f, 52f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.42f), 20);
            foreach (var part in LoveHullGeometry.SeraphCenterFills) AddLovePolyUi(_boardAlphaGfx, origin.x, origin.y, shipScale, part, ThemeTokens.IceWhite);
            AddLovePolyUi(_boardAlphaGfx, origin.x, origin.y, shipScale, LoveHullGeometry.SeraphWingLeft, new Color(0.84f, 0.96f, 1.0f, 1f));
            AddLovePolyUi(_boardAlphaGfx, origin.x, origin.y, shipScale, LoveHullGeometry.SeraphWingRight, new Color(0.84f, 0.96f, 1.0f, 1f));

            TechTreeDef tree = _lastDb?.TechTrees?.Get(_lastChassisId);
            if (tree != null && _lastService != null)
            {
                HashSet<string> visible = _lastService.ComputeVisibleNodes(_lastChassisId);
                var byId = new Dictionary<string, TechNodeDef>(StringComparer.Ordinal);
                for (int i = 0; i < tree.Nodes.Count; i++) byId[tree.Nodes[i].Id] = tree.Nodes[i];

                // 2. Conduit edges + glowing junction pips
                for (int i = 0; i < tree.Edges.Count; i++)
                {
                    var e = tree.Edges[i];
                    if (!byId.TryGetValue(e.From, out var fromN) || !byId.TryGetValue(e.To, out var toN)) continue;
                    bool visFrom = visible.Contains(fromN.Id), visTo = visible.Contains(toN.Id);
                    if (!visFrom && !visTo) continue;

                    Vector2 p0 = NodeToVirtual(fromN), p1 = NodeToVirtual(toN);
                    bool active = _lastService.IsUnlocked(_lastChassisId, fromN.Id) && _lastService.IsUnlocked(_lastChassisId, toN.Id);
                    if (visFrom && visTo)
                    {
                        _boardAlphaGfx.AddLine(p0.x, p0.y, p1.x, p1.y, active ? 2.0f : 1.1f,
                            active ? ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.85f) : ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.42f));
                        Vector2 mid = Vector2.Lerp(p0, p1, 0.5f);
                        _boardAlphaGfx.AddPolygonOutline(BuildPolygon(mid.x, mid.y, 4.5f, 6, 0f), 1.0f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.55f));
                        if (active)
                        {
                            float pulseU = Mathf.Repeat(_animTime * 0.65f + i * 0.17f, 1f);
                            Vector2 pulsePos = Vector2.Lerp(p0, p1, pulseU);
                            _boardAddGfx.AddSoftEllipse(pulsePos.x, pulsePos.y, 6f, 6f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.65f), 10);
                        }
                    }
                    else
                    {
                        Vector2 mistStart = visFrom ? p0 : p1;
                        Vector2 mistEnd = Vector2.Lerp(mistStart, visFrom ? p1 : p0, 0.42f);
                        _boardAlphaGfx.AddLine(mistStart.x, mistStart.y, mistEnd.x, mistEnd.y, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.16f));
                    }
                }

                // 3. Tier-specific polygon nodes + bespoke vector emblems + perimeter hold-charge spark
                for (int i = 0; i < tree.Nodes.Count; i++)
                {
                    var node = tree.Nodes[i];
                    if (!visible.Contains(node.Id) || node.Ring == 0) continue;

                    Vector2 p = NodeToVirtual(node);
                    bool unlocked = _lastService.IsUnlocked(_lastChassisId, node.Id);
                    bool canUnlock = _lastService.CanUnlock(_lastChassisId, node.Id);
                    Color nc = ResolveNodeColor(node.NodeType);
                    float r = node.NodeType == "core" ? 21f : (node.NodeType == "module" ? 19f : 17f);
                    int sides = node.NodeType == "core" ? 8 : (node.NodeType == "module" ? 4 : 6);
                    float rot = node.NodeType == "module" ? 0f : MathF.PI / sides;
                    Vector2[] poly = BuildPolygon(p.x, p.y, r, sides, rot);

                    _boardAlphaGfx.AddPolygonFilled(poly, new Color(0.015f, 0.032f, 0.062f, unlocked ? 0.90f : 0.72f));
                    if (unlocked)
                    {
                        _boardAddGfx.AddSoftEllipse(p.x, p.y, r * 1.4f, r * 1.4f, ThemeTokens.WithAlpha(nc, 0.34f), 14);
                        _boardAddGfx.AddPolygonOutline(poly, 2.2f, ThemeTokens.WithAlpha(nc, 0.94f));
                    }
                    else
                    {
                        _boardAlphaGfx.AddPolygonOutline(poly, canUnlock ? 1.5f : 1.1f, ThemeTokens.WithAlpha(nc, canUnlock ? 0.85f : 0.45f));
                    }

                    // Bespoke vector emblem inside node (matching love_06_tech_tree.png: hex, diamond, triangle)
                    DrawNodeEmblem(p, node.NodeType, r * 0.48f, unlocked ? ThemeTokens.IceWhite : ThemeTokens.WithAlpha(nc, 0.82f));

                    if (node.Id == _selectedNodeId)
                    {
                        Vector2[] selPoly = BuildPolygon(p.x, p.y, r + 5f, sides, rot);
                        _boardAddGfx.AddPolygonOutline(selPoly, 1.5f, ThemeTokens.IceWhite);
                    }

                    if (node.Id == _holdingNodeId && _holdTimer > 0f)
                    {
                        float frac = Mathf.Clamp01(_holdTimer / HoldDuration);
                        Vector2[] progPoly = BuildPolygon(p.x, p.y, r + 7f, sides, rot);
                        Vector2 tip = _boardAddGfx.AddPartialPolygonLoop(progPoly, frac, 3.0f, ThemeTokens.WarningBright);
                        _boardAddGfx.AddSoftEllipse(tip.x, tip.y, 8f, 8f, ThemeTokens.IceWhite, 10);
                    }
                }
            }

            _boardAlphaGfx.Commit();
            _boardAddGfx.Commit();
        }

        private void DrawNodeEmblem(Vector2 p, string nodeType, float r, Color col)
        {
            switch ((nodeType ?? "stat").ToLowerInvariant())
            {
                case "module":
                    _boardAlphaGfx.AddPolygonOutline(BuildPolygon(p.x, p.y, r, 4, 0f), 1.3f, col);
                    _boardAlphaGfx.AddFilledCircle(p.x, p.y, 2.0f, 8, col);
                    break;
                case "rig":
                    _boardAlphaGfx.AddPolygonOutline(BuildPolygon(p.x, p.y, r, 3, -MathF.PI * 0.5f), 1.3f, col);
                    break;
                default:
                    _boardAlphaGfx.AddPolygonOutline(BuildPolygon(p.x, p.y, r, 6, 0f), 1.3f, col);
                    break;
            }
        }

        private void RefreshInspector(TechTreeDef tree, TechTreeService service, string chassisId)
        {
            TechBonusSummary b = service.ComputeBonuses(chassisId);
            TechNodeDef sel = null;
            if (tree != null)
                for (int i = 0; i < tree.Nodes.Count; i++)
                    if (tree.Nodes[i].Id == _selectedNodeId) { sel = tree.Nodes[i]; break; }

            for (int i = _inspPillsRow.transform.childCount - 1; i >= 0; i--)
                UiTheme.DestroySafe(_inspPillsRow.transform.GetChild(i).gameObject);

            if (sel == null) return;

            bool ko = _loc?.Language == "ko";
            bool unlocked = service.IsUnlocked(chassisId, sel.Id);
            bool canUnlock = service.CanUnlock(chassisId, sel.Id);
            bool canUnassign = service.CanUnassign(chassisId, sel.Id);

            _inspStatusRight.text = unlocked ? (ko ? "해금 완료" : "UNLOCKED") : (canUnlock ? (ko ? "해금 가능" : "AVAILABLE") : (ko ? "잠김" : "LOCKED"));
            _inspStatusRight.color = unlocked ? ThemeTokens.IceBright : (canUnlock ? ThemeTokens.WarningBright : ThemeTokens.IdleText);
            _inspTierTag.text = $"{(sel.NodeType ?? "CORE").ToUpperInvariant()} R{sel.Ring}";
            _inspTitle.text = string.IsNullOrEmpty(sel.Name) ? sel.Id.ToUpperInvariant() : sel.Name;

            // Category pills matching love_06_tech_tree.png
            string[] pills = { sel.Ring == 0 ? (ko ? "섀시 귀속" : "CHASSIS") : (ko ? $"{sel.Cost} GP" : $"{sel.Cost} GP"), sel.Category ?? (ko ? "강화" : "UPGRADE") };
            float px = 0f;
            foreach (string pl in pills)
            {
                var chip = UiTheme.CreatePanel(_inspPillsRow.transform, pl, new Color(0.06f, 0.14f, 0.24f, 0.85f),
                    new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(px, 0f), new Vector2(px + 66f, 0f));
                UiTheme.CreateText(chip, "Txt", pl, 9, ThemeTokens.IceBright, TextAnchor.MiddleCenter, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
                px += 72f;
            }

            _inspDesc.text = sel.Ring == 0
                ? (ko ? "고속 기동 · 탄막 회피 · 관성 사격에 특화된 경량 기체" : "Lightweight chassis specialized in drift evasion and high-speed maneuvers.")
                : (ko ? $"노드 등급: Tier {sel.Tier} · 필요 GP: {sel.Cost}\n선행 조건: {sel.UnlockLogic} ({sel.Prerequisites.Count}개)" : $"Tier {sel.Tier} · Cost: {sel.Cost} GP\nLogic: {sel.UnlockLogic} ({sel.Prerequisites.Count} prereq)");

            _inspBonusSummary.text =
                $"{(ko ? "누적 기체 보너스" : "CHASSIS TOTALS")}\n" +
                $"Shield +{b.MaxShieldFlat:0}   Armor +{b.MaxArmorFlat:0}   Hull +{b.MaxHullFlat}\n" +
                $"Weapon +{b.WeaponPowerPct * 100f:0}%   Thrust +{b.ThrustPct * 100f:0}%\n" +
                $"Weight -{b.WeightReductionPct * 100f:0}%   Items: {b.UnlockedItemIds.Count}";

            _inspFooterNote.text = sel.Ring == 0
                ? (ko ? "독립 테스트 · 무한 할당" : "Core chassis starting node")
                : (ko ? "1.0초 길게 눌러 해금 / 환불" : "Hold 1.0s to unlock / refund");
            _inspActionLabel.text = sel.Ring == 0
                ? (ko ? "섀시 시작 코어 노드" : "CHASSIS START CORE NODE")
                : (unlocked ? (canUnassign ? (ko ? "할당 해제 (GP 환불)" : "UNASSIGN (REFUND)") : (ko ? "사용 중 (해제 불가)" : "IN USE")) : (ko ? "노드 해금" : "UNLOCK NODE"));
        }

        private void TriggerImmediateToggleSelected()
        {
            if (string.IsNullOrEmpty(_selectedNodeId)) return;
            ExecuteNodeToggle(_selectedNodeId);
        }

        private void ExecuteNodeToggle(string nodeId)
        {
            if (_lastService == null || string.IsNullOrEmpty(_lastChassisId)) return;
            bool changed = _lastService.CanUnlock(_lastChassisId, nodeId)
                ? _lastService.UnlockNode(_lastChassisId, nodeId)
                : (_lastService.CanUnassign(_lastChassisId, nodeId) && _lastService.UnassignNode(_lastChassisId, nodeId));
            if (changed)
            {
                TechChanged?.Invoke();
                Refresh(_lastDb, _lastService, _lastChassisId);
            }
        }

        private Vector2 NodeToVirtual(TechNodeDef node) => new Vector2(BoardCx + _panOffset.x + node.X * _zoom, BoardCy + _panOffset.y - node.Y * _zoom);

        private static Vector2[] BuildPolygon(float cx, float cy, float r, int sides, float rot)
        {
            var pts = new Vector2[sides];
            for (int i = 0; i < sides; i++)
            {
                float a = rot + i * (MathF.PI * 2f / sides);
                pts[i] = new Vector2(cx + MathF.Cos(a) * r, cy + MathF.Sin(a) * r);
            }
            return pts;
        }

        private static void AddLovePolyUi(VectorCanvasGraphic gfx, float cx, float cy, float scale, float[] xy, Color col)
        {
            var pts = new Vector2[xy.Length / 2];
            for (int i = 0; i < pts.Length; i++) pts[i] = new Vector2(cx + xy[i * 2] * scale, cy + xy[i * 2 + 1] * scale);
            gfx.AddPolygonFilled(pts, col);
        }

        private static Color ResolveNodeColor(string nodeType) => (nodeType ?? "stat").ToLowerInvariant() switch
        {
            "module" => new Color(0.28f, 0.90f, 0.72f, 1f),
            "rig" => new Color(1.00f, 0.74f, 0.28f, 1f),
            "core" => new Color(0.86f, 0.96f, 1.00f, 1f),
            _ => ThemeTokens.IceGlow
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
    }
}
