using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.EventSystems;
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
    /// Embedded 3D-tilted Orbital Neural Tech Tree matching src/ui/tech_tree_ui.lua:
    /// Polar rings & radial spokes, 2-hop BFS fog-of-war + cosmic mist outer silhouette,
    /// pan/zoom (0.34..0.76), 1.0s perimeter-charge hold-to-unlock/unassign, and auto-flipping inspector.
    /// </summary>
    public sealed class TechTreeView
    {
        private const float BoardCx = 632f;
        private const float BoardCy = 368f;
        private const float MinZoom = 0.34f;
        private const float MaxZoom = 0.76f;
        public const float HoldDuration = 1.0f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly RectTransform _boardTiltedRt;
        private readonly VectorCanvasGraphic _boardAlphaGfx;
        private readonly VectorCanvasGraphic _boardAddGfx;
        private readonly Transform _nodeButtonsLayer;
        private readonly RectTransform _inspectorRt;
        private readonly Text _gpText;
        private readonly Text _headerTitle;
        private readonly Text _armoryTabText;
        private readonly Text _backBtnText;
        private readonly Text _inspectorTitle;
        private readonly Text _inspectorBody;
        private readonly Text _holdStatusText;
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

        public TechTreeView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "TechTreeRoot", new Color(0.01f, 0.02f, 0.04f, 0.32f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            // Top Frosted Glass Header
            var topBar = UiTheme.CreateFrostedPanel(rootRt, "TechHeaderBar", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(1224f, 46f), new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(28f, -62f), new Vector2(-28f, -16f), 8f);
            _headerTitle = UiTheme.CreateText(topBar, "Title", _loc != null ? _loc.Pick("ANOMALY // ORBITAL TECH MATRIX", "테크 트리 // 궤도 뉴럴 매트릭스") : "ORBITAL TECH MATRIX",
                18, ThemeTokens.IceWhite, TextAnchor.MiddleLeft,
                new Vector2(0f, 0f), new Vector2(0.42f, 1f), new Vector2(16f, 0f), Vector2.zero);
            _gpText = UiTheme.CreateText(topBar, "GpLabel", "0 GP", 15, ThemeTokens.WarningBright, TextAnchor.MiddleCenter,
                new Vector2(0.42f, 0f), new Vector2(0.56f, 1f), Vector2.zero, Vector2.zero);

            UiTheme.CreateButton(topBar, "BtnZoomOut", "-", UiTheme.ButtonBg,
                new Vector2(0.58f, 0.16f), new Vector2(0.62f, 0.84f), Vector2.zero, Vector2.zero, 14)
                .onClick.AddListener(() => { _zoom = Mathf.Clamp(_zoom - 0.08f, MinZoom, MaxZoom); RedrawCached(); });
            UiTheme.CreateButton(topBar, "BtnZoomIn", "+", UiTheme.ButtonBg,
                new Vector2(0.63f, 0.16f), new Vector2(0.67f, 0.84f), Vector2.zero, Vector2.zero, 14)
                .onClick.AddListener(() => { _zoom = Mathf.Clamp(_zoom + 0.08f, MinZoom, MaxZoom); RedrawCached(); });

            var armBtn = UiTheme.CreateButton(topBar, "BtnArmoryTab", _loc != null ? _loc.Pick("ARMORY", "무기고") : "ARMORY",
                new Color(0.08f, 0.20f, 0.34f, 0.88f),
                new Vector2(0.69f, 0.14f), new Vector2(0.83f, 0.86f), Vector2.zero, Vector2.zero, 12);
            _armoryTabText = armBtn.GetComponentInChildren<Text>();
            armBtn.onClick.AddListener(() => ArmoryTabClicked?.Invoke());

            var backBtn = UiTheme.CreateButton(topBar, "BtnBack", _loc != null ? _loc.Pick("BACK", "뒤로") : "BACK",
                UiTheme.ButtonBg,
                new Vector2(0.85f, 0.14f), new Vector2(0.99f, 0.86f), Vector2.zero, Vector2.zero, 12);
            _backBtnText = backBtn.GetComponentInChildren<Text>();
            backBtn.onClick.AddListener(() => BackClicked?.Invoke());

            // Embedded 3D-tilted Orbital Graph Canvas (8 deg X tilt for tactile hangar console depth)
            _boardTiltedRt = UiTheme.CreatePanel(rootRt, "OrbitalBoardTilted", Color.clear,
                Vector2.zero, Vector2.one, new Vector2(0f, 0f), new Vector2(0f, -64f));
            _boardTiltedRt.localRotation = Quaternion.Euler(8f, 0f, 0f);
            _boardAlphaGfx = UiTheme.CreateVectorLayer(_boardTiltedRt, "OrbitalAlpha", additive: false);
            _boardAddGfx = UiTheme.CreateVectorLayer(_boardTiltedRt, "OrbitalAdditive", additive: true);
            _nodeButtonsLayer = UiTheme.CreatePanel(_boardTiltedRt, "NodeButtonsLayer", Color.clear,
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);

            // Auto-flipping 3D-tilted Frosted Glass Inspector Card
            _inspectorRt = UiTheme.CreateFrostedPanel(rootRt, "NodeInspectorCard", new Color(1f, 1f, 1f, 0.94f),
                new Vector2(330f, 440f),
                new Vector2(1f, 0.5f), new Vector2(1f, 0.5f),
                new Vector2(-356f, -220f), new Vector2(-26f, 220f), 12f);
            _inspectorRt.localRotation = Quaternion.Euler(0f, -7f, 0f);

            _inspectorTitle = UiTheme.CreateText(_inspectorRt, "NodeTitle", "SELECT NODE", 15, ThemeTokens.IceWhite, TextAnchor.UpperLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -52f), new Vector2(-14f, -12f));
            _inspectorBody = UiTheme.CreateText(_inspectorRt, "NodeBody", "", 12, ThemeTokens.TextPrimary, TextAnchor.UpperLeft,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(14f, 68f), new Vector2(-14f, -56f));
            _holdStatusText = UiTheme.CreateText(_inspectorRt, "HoldHint", "HOLD NODE 1.0s TO UNLOCK / UNASSIGN", 11, ThemeTokens.WarningBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(14f, 14f), new Vector2(-14f, 52f));

            var actBtn = UiTheme.CreateButton(_inspectorRt, "BtnApplyNode", "UNLOCK / UNASSIGN", new Color(0.12f, 0.34f, 0.52f, 0.92f),
                new Vector2(0.08f, 0f), new Vector2(0.92f, 0f), new Vector2(0f, 48f), new Vector2(0f, 78f), 12);
            actBtn.onClick.AddListener(() => TriggerImmediateToggleSelected());

            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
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

            _headerTitle.text = _loc != null ? _loc.Pick("ANOMALY // ORBITAL TECH MATRIX", "테크 트리 // 궤도 뉴럴 매트릭스") : "ORBITAL TECH MATRIX";
            _armoryTabText.text = _loc != null ? _loc.Pick("ARMORY", "무기고") : "ARMORY";
            _backBtnText.text = _loc != null ? _loc.Pick("BACK", "뒤로") : "BACK";
            _gpText.text = $"{service.GladiatorPoints} GP";
            TechTreeDef tree = db.TechTrees?.Get(chassisId);
            if (tree != null && string.IsNullOrEmpty(_selectedNodeId) && tree.Nodes.Count > 0)
            {
                _selectedNodeId = tree.Nodes[0].Id;
            }

            RebuildNodeButtons(tree, service, chassisId);
            DrawOrbitalGraph();
            RefreshInspector(tree, service, chassisId);
            UiTheme.ApplyLocaleFont(_loc, _headerTitle, _armoryTabText, _backBtnText, _gpText, _inspectorTitle, _inspectorBody, _holdStatusText);
            UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private void RedrawCached()
        {
            if (_lastDb != null && _lastService != null)
            {
                Refresh(_lastDb, _lastService, _lastChassisId);
            }
        }

        private void RebuildNodeButtons(TechTreeDef tree, TechTreeService service, string chassisId)
        {
            for (int i = 0; i < _nodeObjs.Count; i++)
            {
                UiTheme.DestroySafe(_nodeObjs[i]);
            }
            _nodeObjs.Clear();
            if (tree == null) return;

            HashSet<string> visible = service.ComputeVisibleNodes(chassisId);
            for (int i = 0; i < tree.Nodes.Count; i++)
            {
                TechNodeDef node = tree.Nodes[i];
                if (!visible.Contains(node.Id)) continue;

                Vector2 pt = NodeToVirtual(node);
                bool unlocked = service.IsUnlocked(chassisId, node.Id);
                bool canUnlock = service.CanUnlock(chassisId, node.Id);
                Color nodeCol = ResolveNodeColor(node.NodeType);
                Color btnBg = new Color(0f, 0f, 0f, 0.01f);

                float sz = node.Ring == 0 ? 34f : 26f;
                float lx = pt.x - 640f;
                float ly = 360f - pt.y;
                var btn = UiTheme.CreateButton(_nodeButtonsLayer, $"Node_{node.Id}", node.Cost > 0 ? node.Cost.ToString() : "0", btnBg,
                    new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                    new Vector2(lx - sz * 0.5f, ly - sz * 0.5f), new Vector2(lx + sz * 0.5f, ly + sz * 0.5f), 10);
                btn.GetComponentInChildren<Text>().color = unlocked
                    ? ThemeTokens.IceWhite
                    : (canUnlock ? nodeCol : ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.7f));

                string capturedId = node.Id;
                btn.onClick.AddListener(() =>
                {
                    _selectedNodeId = capturedId;
                    DrawOrbitalGraph();
                    RefreshInspector(tree, service, chassisId);
                });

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

        private void DrawOrbitalGraph()
        {
            _boardAlphaGfx.ClearGeometry();
            _boardAddGfx.ClearGeometry();

            Vector2 origin = new Vector2(BoardCx + _panOffset.x, BoardCy + _panOffset.y);
            float step = (_lastDb?.TechTrees?.RingStep ?? 110f) * _zoom;

            // 1. Polar coordinate rings & 12 radial spokes (30 deg step)
            for (int ring = 1; ring <= 4; ring++)
            {
                _boardAlphaGfx.AddRing(origin.x, origin.y, ring * step, 1.0f, 64, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.22f));
            }
            for (int s = 0; s < 12; s++)
            {
                float a = s * (30f * Mathf.Deg2Rad);
                _boardAlphaGfx.AddLine(
                    origin.x + MathF.Cos(a) * step * 0.45f, origin.y + MathF.Sin(a) * step * 0.45f,
                    origin.x + MathF.Cos(a) * step * 4.25f, origin.y + MathF.Sin(a) * step * 4.25f,
                    1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.14f));
            }

            TechTreeDef tree = _lastDb?.TechTrees?.Get(_lastChassisId);
            if (tree != null && _lastService != null)
            {
                HashSet<string> visible = _lastService.ComputeVisibleNodes(_lastChassisId);
                var byId = new Dictionary<string, TechNodeDef>(StringComparer.Ordinal);
                for (int i = 0; i < tree.Nodes.Count; i++) byId[tree.Nodes[i].Id] = tree.Nodes[i];

                // 2. Edges & cosmic mist outer silhouette beyond 2-hop frontier
                for (int i = 0; i < tree.Edges.Count; i++)
                {
                    var e = tree.Edges[i];
                    if (!byId.TryGetValue(e.From, out var fromN) || !byId.TryGetValue(e.To, out var toN)) continue;

                    bool visFrom = visible.Contains(fromN.Id);
                    bool visTo = visible.Contains(toN.Id);
                    if (!visFrom && !visTo) continue;

                    Vector2 p0 = NodeToVirtual(fromN);
                    Vector2 p1 = NodeToVirtual(toN);
                    bool activeEdge = _lastService.IsUnlocked(_lastChassisId, fromN.Id) && _lastService.IsUnlocked(_lastChassisId, toN.Id);

                    if (visFrom && visTo)
                    {
                        Color lineCol = activeEdge
                            ? ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.85f)
                            : ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.34f);
                        _boardAlphaGfx.AddLine(p0.x, p0.y, p1.x, p1.y, activeEdge ? 2.0f : 1.1f, lineCol);
                        if (activeEdge)
                        {
                            float pulseU = Mathf.Repeat(_animTime * 0.65f + i * 0.17f, 1f);
                            Vector2 pulsePos = Vector2.Lerp(p0, p1, pulseU);
                            _boardAddGfx.AddSoftRadial(pulsePos.x, pulsePos.y, 7f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.55f), 10);
                        }
                    }
                    else
                    {
                        // Cosmic mist faded silhouette edge leading to fog-of-war unknown nodes
                        Vector2 mistEnd = visFrom ? Vector2.Lerp(p0, p1, 0.45f) : Vector2.Lerp(p1, p0, 0.45f);
                        Vector2 mistStart = visFrom ? p0 : p1;
                        _boardAlphaGfx.AddLine(mistStart.x, mistStart.y, mistEnd.x, mistEnd.y, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.14f));
                        _boardAlphaGfx.AddSoftRadial(mistEnd.x, mistEnd.y, 18f, new Color(0.06f, 0.14f, 0.24f, 0.22f), 12);
                    }
                }

                // 3. Node rings, selection reticle & 1.0s perimeter charge progress arc
                for (int i = 0; i < tree.Nodes.Count; i++)
                {
                    var node = tree.Nodes[i];
                    if (!visible.Contains(node.Id)) continue;
                    Vector2 p = NodeToVirtual(node);
                    Color nc = ResolveNodeColor(node.NodeType);
                    bool unlocked = _lastService.IsUnlocked(_lastChassisId, node.Id);

                    if (unlocked)
                    {
                        _boardAddGfx.AddSoftRadial(p.x, p.y, 20f, ThemeTokens.WithAlpha(nc, 0.35f), 14);
                        _boardAlphaGfx.AddFilledCircle(p.x, p.y, 15f, 20, ThemeTokens.WithAlpha(nc, 0.24f));
                        _boardAddGfx.AddRing(p.x, p.y, 16f, 1.8f, 24, ThemeTokens.WithAlpha(nc, 0.90f));
                    }
                    else
                    {
                        _boardAlphaGfx.AddFilledCircle(p.x, p.y, 14f, 20, new Color(0.02f, 0.045f, 0.085f, 0.82f));
                        _boardAlphaGfx.AddRing(p.x, p.y, 14.5f, 1.2f, 20, ThemeTokens.WithAlpha(nc, 0.52f));
                    }

                    if (node.Id == _selectedNodeId)
                    {
                        _boardAddGfx.AddRing(p.x, p.y, 21f, 1.8f, 24, ThemeTokens.IceWhite);
                    }

                    if (node.Id == _holdingNodeId && _holdTimer > 0f)
                    {
                        float frac = Mathf.Clamp01(_holdTimer / HoldDuration);
                        float endAngle = -MathF.PI * 0.5f + frac * MathF.PI * 2f;
                        _boardAddGfx.AddArc(p.x, p.y, 23f, -MathF.PI * 0.5f, endAngle, 3.2f, 28, ThemeTokens.WarningBright);
                    }
                }
            }

            _boardAlphaGfx.Commit();
            _boardAddGfx.Commit();
        }

        private void RefreshInspector(TechTreeDef tree, TechTreeService service, string chassisId)
        {
            TechBonusSummary b = service.ComputeBonuses(chassisId);
            TechNodeDef sel = null;
            if (tree != null)
            {
                for (int i = 0; i < tree.Nodes.Count; i++)
                {
                    if (tree.Nodes[i].Id == _selectedNodeId) { sel = tree.Nodes[i]; break; }
                }
            }

            if (sel == null)
            {
                _inspectorTitle.text = "TECH MATRIX OVERVIEW";
                _inspectorBody.text = $"Unlocked Bonuses:\nShield +{b.MaxShieldFlat:0}\nArmor +{b.MaxArmorFlat:0}\nPower +{b.WeaponPowerPct * 100f:0}%\nThrust +{b.ThrustPct * 100f:0}%";
                return;
            }

            // Auto-flip inspector card side depending on node X position relative to center (640)
            Vector2 pt = NodeToVirtual(sel);
            bool placeOnLeft = pt.x > 680f;
            _inspectorRt.anchorMin = new Vector2(placeOnLeft ? 0f : 1f, 0.5f);
            _inspectorRt.anchorMax = new Vector2(placeOnLeft ? 0f : 1f, 0.5f);
            _inspectorRt.offsetMin = new Vector2(placeOnLeft ? 26f : -356f, -220f);
            _inspectorRt.offsetMax = new Vector2(placeOnLeft ? 356f : -26f, 220f);
            _inspectorRt.localRotation = Quaternion.Euler(0f, placeOnLeft ? 7f : -7f, 0f);

            bool unlocked = service.IsUnlocked(chassisId, sel.Id);
            bool canUnlock = service.CanUnlock(chassisId, sel.Id);
            bool canUnassign = service.CanUnassign(chassisId, sel.Id);

            _inspectorTitle.text = $"{sel.Name}\n[{sel.NodeType?.ToUpperInvariant()} · Tier {sel.Tier} · {sel.Cost} GP]";
            string stateStr = unlocked
                ? (canUnassign ? "STATE: UNLOCKED (Hold 1.0s to Unassign)" : "STATE: UNLOCKED (Core / In Use)")
                : (canUnlock ? "STATE: AVAILABLE (Hold 1.0s to Unlock)" : "STATE: LOCKED (Prerequisites / GP required)");
            _inspectorBody.text =
                $"{stateStr}\n\n" +
                $"Category: {sel.Category}\n" +
                $"Logic: {sel.UnlockLogic} ({sel.Prerequisites.Count} prereq)\n\n" +
                $"--- CHASSIS TOTALS ---\n" +
                $"Shield +{b.MaxShieldFlat:0}   Armor +{b.MaxArmorFlat:0}   Hull +{b.MaxHullFlat}\n" +
                $"Weapon +{b.WeaponPowerPct * 100f:0}%   Thrust +{b.ThrustPct * 100f:0}%\n" +
                $"Weight Reduction -{b.WeightReductionPct * 100f:0}%\n" +
                $"Unlocked Tech Items: {b.UnlockedItemIds.Count}";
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

        private Vector2 NodeToVirtual(TechNodeDef node)
        {
            return new Vector2(BoardCx + _panOffset.x + node.X * _zoom, BoardCy + _panOffset.y - node.Y * _zoom);
        }

        private static Color ResolveNodeColor(string nodeType)
        {
            switch ((nodeType ?? "stat").ToLowerInvariant())
            {
                case "module": return new Color(0.28f, 0.90f, 0.72f, 1f);
                case "rig": return new Color(1.00f, 0.74f, 0.28f, 1f);
                case "core": return new Color(0.86f, 0.96f, 1.00f, 1f);
                default: return ThemeTokens.IceGlow;
            }
        }
    }
}
