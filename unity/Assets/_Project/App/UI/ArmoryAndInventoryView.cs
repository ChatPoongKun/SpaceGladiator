using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// AC6-inspired 3-column 3D-tilted Frosted Glass Hangar / Armory view:
    /// Left (+7 deg): Chassis selector + UNIT/FRAME/INNER collapsible assembly tree & Part Brief/Candidate picker with real PNG icons.
    /// Center: Open cosmic gantry showcasing scaled hero chassis silhouette & callout lines.
    /// Right (-7 deg): 4-section SHIP SPEC + live LoadoutComparisonService stat delta bars & sortie validation.
    /// </summary>
    public sealed class ArmoryAndInventoryView
    {
        private const float LeftW = 376f;
        private const float LeftH = 568f;
        private const float RightW = 392f;
        private const float RightH = 568f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly RectTransform _leftPanelRt;
        private readonly RectTransform _rightPanelRt;
        private readonly VectorCanvasGraphic _leftGfx;
        private readonly VectorCanvasGraphic _rightGfx;
        private readonly VectorCanvasGraphic _centerGfx;

        private readonly Text _headerTitle;
        private readonly Text _gpReadout;
        private readonly Text _techTabText;
        private readonly Text _backBtnText;
        private readonly Text _launchBtnText;
        private readonly Text _specHeaderText;
        private readonly Text _chassisBarText;
        private readonly Text _partBriefText;
        private readonly Text _specSummaryText;
        private readonly Text _sortieStatusText;
        private readonly Image _weightFillImg;
        private readonly Text _weightValueText;
        private readonly Transform _assemblyListParent;
        private readonly Transform _candidateListParent;
        private readonly List<GameObject> _assemblyRows = new List<GameObject>();
        private readonly List<GameObject> _candidateRows = new List<GameObject>();

        private string _selectedSlotId;
        private ModuleDef _hoveredOrSelectedCandidate;
        private bool _pickerMode;
        private readonly Dictionary<string, bool> _groupExpanded = new Dictionary<string, bool>(StringComparer.Ordinal)
        {
            { "UNIT", true },
            { "FRAME", true },
            { "INNER", true }
        };

        public event Action BackClicked;
        public event Action LaunchClicked;
        public event Action TechTreeTabClicked;
        public event Action LoadoutModified;
        public event Action<string> ChassisSwitchRequested;

        public ArmoryAndInventoryView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "ArmoryRoot", new Color(0.01f, 0.02f, 0.04f, 0.28f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            // Center open gantry silhouette canvas behind side panels
            _centerGfx = UiTheme.CreateVectorLayer(rootRt, "CenterHangarGantry", additive: false);

            // Top Header Bar
            var topBar = UiTheme.CreateFrostedPanel(rootRt, "TopHeaderBar", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(1224f, 46f), new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(28f, -62f), new Vector2(-28f, -16f), 8f);
            _headerTitle = UiTheme.CreateText(topBar, "Title", "ARMORY  //  AC HANGAR ASSEMBLY", 19, ThemeTokens.IceWhite, TextAnchor.MiddleLeft,
                new Vector2(0f, 0f), new Vector2(0.42f, 1f), new Vector2(16f, 0f), Vector2.zero);
            _gpReadout = UiTheme.CreateText(topBar, "GpHeader", "0 GP", 14, ThemeTokens.WarningBright, TextAnchor.MiddleCenter,
                new Vector2(0.42f, 0f), new Vector2(0.58f, 1f), Vector2.zero, Vector2.zero);

            var techBtn = UiTheme.CreateButton(topBar, "BtnTechTab", _loc != null ? _loc.Pick("TECH TREE", "테크 트리") : "TECH TREE",
                new Color(0.08f, 0.20f, 0.34f, 0.88f),
                new Vector2(0.60f, 0.14f), new Vector2(0.74f, 0.86f), Vector2.zero, Vector2.zero, 12);
            _techTabText = techBtn.GetComponentInChildren<Text>();
            techBtn.onClick.AddListener(() => TechTreeTabClicked?.Invoke());

            var backBtn = UiTheme.CreateButton(topBar, "BtnBack", _loc != null ? _loc.Pick("BACK", "뒤로") : "BACK",
                UiTheme.ButtonBg,
                new Vector2(0.75f, 0.14f), new Vector2(0.86f, 0.86f), Vector2.zero, Vector2.zero, 12);
            _backBtnText = backBtn.GetComponentInChildren<Text>();
            backBtn.onClick.AddListener(() => BackClicked?.Invoke());

            var launchBtn = UiTheme.CreateButton(topBar, "BtnLaunch", _loc != null ? _loc.Pick("SORTIE", "출격") : "SORTIE",
                new Color(0.14f, 0.44f, 0.66f, 0.94f),
                new Vector2(0.87f, 0.14f), new Vector2(0.99f, 0.86f), Vector2.zero, Vector2.zero, 13);
            _launchBtnText = launchBtn.GetComponentInChildren<Text>();
            launchBtn.onClick.AddListener(() => LaunchClicked?.Invoke());

            // Left 3D-tilted Frosted Glass Assembly Panel (+7 deg Y), anchored cleanly at x = 24..400
            _leftPanelRt = UiTheme.CreateFrostedPanel(rootRt, "LeftAssemblyPanel", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(LeftW, LeftH),
                new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(24f, -LeftH * 0.5f - 8f), new Vector2(24f + LeftW, LeftH * 0.5f - 8f), 12f);
            _leftPanelRt.localRotation = Quaternion.Euler(0f, 7f, 0f);
            _leftGfx = UiTheme.CreateVectorLayer(_leftPanelRt, "LeftChrome", additive: false);

            var chassisBarBtn = UiTheme.CreateButton(_leftPanelRt, "BtnCycleChassis", "CHASSIS: STRIKER  ▶",
                new Color(0.05f, 0.12f, 0.22f, 0.90f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(12f, -44f), new Vector2(-12f, -12f), 13);
            _chassisBarText = chassisBarBtn.GetComponentInChildren<Text>();
            chassisBarBtn.onClick.AddListener(() => ChassisSwitchRequested?.Invoke(string.Empty));

            _assemblyListParent = UiTheme.CreatePanel(_leftPanelRt, "AssemblyTree", Color.clear,
                new Vector2(0f, 0.42f), new Vector2(1f, 1f), new Vector2(12f, 4f), new Vector2(-12f, -52f));

            var briefBox = UiTheme.CreatePanel(_leftPanelRt, "PartBriefSection", new Color(0.015f, 0.032f, 0.062f, 0.80f),
                new Vector2(0f, 0f), new Vector2(1f, 0.42f), new Vector2(12f, 12f), new Vector2(-12f, -4f));
            _partBriefText = UiTheme.CreateText(briefBox, "BriefText", "", 11, ThemeTokens.TextPrimary, TextAnchor.UpperLeft,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(8f, 6f), new Vector2(-8f, -6f));
            _candidateListParent = UiTheme.CreatePanel(briefBox, "CandidateOverlayList", new Color(0.018f, 0.040f, 0.075f, 0.95f),
                new Vector2(0f, 0f), new Vector2(1f, 1f), Vector2.zero, Vector2.zero);
            _candidateListParent.gameObject.SetActive(false);

            // Right 3D-tilted Frosted Glass Spec Panel (-7 deg Y), anchored cleanly at x = 864..1256
            _rightPanelRt = UiTheme.CreateFrostedPanel(rootRt, "RightSpecPanel", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(RightW, RightH),
                new Vector2(1f, 0.5f), new Vector2(1f, 0.5f),
                new Vector2(-24f - RightW, -RightH * 0.5f - 8f), new Vector2(-24f, RightH * 0.5f - 8f), 12f);
            _rightPanelRt.localRotation = Quaternion.Euler(0f, -7f, 0f);
            _rightGfx = UiTheme.CreateVectorLayer(_rightPanelRt, "RightChrome", additive: false);

            _specHeaderText = UiTheme.CreateText(_rightPanelRt, "SpecHeader", _loc != null ? _loc.Pick("SHIP SPEC  //  LOADOUT TELEMETRY", "기체 제원  //  무장 텔레메트리") : "SHIP SPEC  //  LOADOUT TELEMETRY",
                14, ThemeTokens.IceBright, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -40f), new Vector2(-14f, -10f));

            _specSummaryText = UiTheme.CreateText(_rightPanelRt, "SpecBody", "", 13, ThemeTokens.TextPrimary, TextAnchor.UpperLeft,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(14f, 82f), new Vector2(-14f, -48f));

            (_weightFillImg, _weightValueText) = UiTheme.CreateMeterBar(_rightPanelRt, "WeightMeter", ThemeTokens.IceGlow,
                new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(14f, 44f), new Vector2(-14f, 70f));

            _sortieStatusText = UiTheme.CreateText(_rightPanelRt, "SortieCheck", "SORTIE READY", 12, ThemeTokens.AccentBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(14f, 12f), new Vector2(-14f, 38f));

            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
            DrawPanelFrames();
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (visible)
            {
                UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
            }
        }

        public void Refresh(GameDatabase db, LoadoutInventory inv, TechTreeService techTree)
        {
            if (db == null || inv == null) return;
            TechBonusSummary bonuses = techTree?.ComputeBonuses(inv.ChassisId);
            ComputedBuild build = StatCalculator.ComputeBuild(db, inv, default, bonuses);

            _headerTitle.text = _loc != null ? _loc.Pick("ARMORY  //  AC HANGAR ASSEMBLY", "무기고  //  기체 하드포인트 조립") : "ARMORY  //  AC HANGAR ASSEMBLY";
            _specHeaderText.text = _loc != null ? _loc.Pick("SHIP SPEC  //  LOADOUT TELEMETRY", "기체 제원  //  무장 텔레메트리") : "SHIP SPEC  //  LOADOUT TELEMETRY";
            _techTabText.text = _loc != null ? _loc.Pick("TECH TREE", "테크 트리") : "TECH TREE";
            _backBtnText.text = _loc != null ? _loc.Pick("BACK", "뒤로") : "BACK";
            _launchBtnText.text = _loc != null ? _loc.Pick("SORTIE", "출격") : "SORTIE";
            _gpReadout.text = $"{techTree?.GladiatorPoints ?? 0} GP";
            _chassisBarText.text = $"{(_loc != null ? _loc.Pick("CHASSIS", "기체") : "CHASSIS")}: {(inv.Chassis?.Name ?? inv.ChassisId).ToUpperInvariant()}  ({inv.Slots.Count} SLOTS)";

            DrawCenterHangarGantry(inv, db);
            BuildAssemblyTree(db, inv, techTree);
            BuildCandidateOverlay(db, inv, techTree);
            RefreshSpecTelemetry(db, inv, bonuses, build);
            UiTheme.ApplyLocaleFont(_loc, _headerTitle, _specHeaderText, _techTabText, _backBtnText, _launchBtnText, _gpReadout, _chassisBarText, _partBriefText, _specSummaryText, _sortieStatusText, _weightValueText);
            UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private void BuildAssemblyTree(GameDatabase db, LoadoutInventory inv, TechTreeService techTree)
        {
            ClearList(_assemblyRows);
            string[] groups = { "UNIT", "FRAME", "INNER" };
            float y = 0f;

            for (int g = 0; g < groups.Length; g++)
            {
                string grp = groups[g];
                bool expanded = !_groupExpanded.TryGetValue(grp, out bool ex) || ex;

                var grpBtn = UiTheme.CreateButton(_assemblyListParent, $"Grp_{grp}",
                    $"{(expanded ? "▼" : "▶")}  {grp}", new Color(0.03f, 0.08f, 0.14f, 0.85f),
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, y - 22f), new Vector2(0f, y), 11);
                string capturedGrp = grp;
                grpBtn.onClick.AddListener(() =>
                {
                    _groupExpanded[capturedGrp] = !expanded;
                    Refresh(db, inv, techTree);
                });
                _assemblyRows.Add(grpBtn.gameObject);
                y -= 24f;
                if (!expanded) continue;

                for (int i = 0; i < inv.Slots.Count; i++)
                {
                    HardpointSlotState slot = inv.Slots[i];
                    if (!string.Equals(MapCategoryToGroup(slot.SlotType), grp, StringComparison.Ordinal)) continue;
                    if (string.IsNullOrEmpty(_selectedSlotId)) _selectedSlotId = slot.Id;
                    if (y < -280f) break;

                    bool selected = slot.Id == _selectedSlotId;
                    ModuleDef def = slot.Module?.Def;
                    Color rowBg = selected ? new Color(0.11f, 0.30f, 0.46f, 0.94f) : new Color(0.04f, 0.10f, 0.17f, 0.88f);
                    string modName = def != null ? (_loc?.Language == "ko" && !string.IsNullOrEmpty(def.NameKo) ? def.NameKo : def.Name) : (_loc != null ? _loc.Pick("<Empty>", "<비어 있음>") : "<Empty>");
                    string tag = !string.IsNullOrEmpty(slot.Def.Tag) ? slot.Def.Tag : slot.SlotType.ToUpperInvariant();

                    var rowBtn = UiTheme.CreateButton(_assemblyListParent, $"Slot_{slot.Id}", "", rowBg,
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, y - 34f), new Vector2(0f, y), 12);
                    _assemblyRows.Add(rowBtn.gameObject);

                    // Tag badge
                    UiTheme.CreateText(rowBtn.transform, "Tag", tag, 10, ThemeTokens.IceBright, TextAnchor.MiddleCenter,
                        new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(4f, 2f), new Vector2(46f, -2f));

                    // Real item PNG thumbnail via RawImage (supports Unity Multiple-spriteMode imports!)
                    Texture2D tex = def != null ? UiTheme.LoadItemTexture(def.ExtraFields, "modules", def.Id, def.Name) : null;
                    if (tex != null)
                    {
                        var iconGo = new GameObject("Icon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                        iconGo.transform.SetParent(rowBtn.transform, false);
                        var irt = iconGo.GetComponent<RectTransform>();
                        irt.anchorMin = new Vector2(0f, 0.5f);
                        irt.anchorMax = new Vector2(0f, 0.5f);
                        irt.offsetMin = new Vector2(48f, -13f);
                        irt.offsetMax = new Vector2(74f, 13f);
                        var raw = iconGo.GetComponent<RawImage>();
                        raw.texture = tex;
                        raw.color = UiTheme.ResolveRarityColor(def.Rarity);
                        raw.raycastTarget = false;
                    }

                    Color txtCol = def != null ? ThemeTokens.IceWhite : ThemeTokens.IdleText;
                    UiTheme.CreateText(rowBtn.transform, "Name", modName, 12, txtCol, TextAnchor.MiddleLeft,
                        new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(80f, 0f), new Vector2(-60f, 0f));

                    int sockCount = slot.Module?.MaxSockets ?? 0;
                    string wt = def != null ? $"{def.Weight:0}t  [{sockCount}◇]" : "[0◇]";
                    UiTheme.CreateText(rowBtn.transform, "Meta", wt, 10, ThemeTokens.TextMuted, TextAnchor.MiddleRight,
                        new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-62f, 0f), new Vector2(-8f, 0f));

                    string capturedId = slot.Id;
                    rowBtn.onClick.AddListener(() =>
                    {
                        if (_selectedSlotId == capturedId)
                        {
                            _pickerMode = !_pickerMode;
                        }
                        else
                        {
                            _selectedSlotId = capturedId;
                            _pickerMode = true;
                            _hoveredOrSelectedCandidate = null;
                        }
                        Refresh(db, inv, techTree);
                    });

                    y -= 36f;
                }
            }
        }

        private void BuildCandidateOverlay(GameDatabase db, LoadoutInventory inv, TechTreeService techTree)
        {
            ClearList(_candidateRows);
            HardpointSlotState slot = inv.GetSlot(_selectedSlotId);
            if (slot == null)
            {
                _candidateListParent.gameObject.SetActive(false);
                _partBriefText.text = _loc != null ? _loc.Pick("Select a hardpoint slot above to inspect or swap modules.", "상단 하드포인트 슬롯을 선택하여 모듈을 확인·교체하세요.") : "Select a hardpoint slot above.";
                return;
            }

            if (!_pickerMode)
            {
                _candidateListParent.gameObject.SetActive(false);
                ModuleDef cur = slot.Module?.Def;
                if (cur != null)
                {
                    string n = _loc?.Language == "ko" && !string.IsNullOrEmpty(cur.NameKo) ? cur.NameKo : cur.Name;
                    string d = _loc?.Language == "ko" && !string.IsNullOrEmpty(cur.DescriptionKo) ? cur.DescriptionKo : cur.Description;
                    _partBriefText.text = $"[ {slot.Def.Label}  ·  {n} ]\nRarity: {cur.Rarity}   Weight: {cur.Weight:0.0}t   Sockets: {slot.Module?.MaxSockets ?? 0}\n\n{d}\n\n(Click selected slot again to browse compatible modules)";
                }
                else
                {
                    _partBriefText.text = $"[ {slot.Def.Label}  ·  EMPTY ]\nClick slot again to equip a compatible module.";
                }
                return;
            }

            _candidateListParent.gameObject.SetActive(true);
            float cy = -4f;
            var closeBtn = UiTheme.CreateButton(_candidateListParent, "BtnClosePicker",
                _loc != null ? _loc.Pick("◀  CLOSE PICKER", "◀  목록 닫기") : "◀  CLOSE PICKER",
                new Color(0.08f, 0.16f, 0.26f, 0.94f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(6f, cy - 24f), new Vector2(-6f, cy), 11);
            closeBtn.onClick.AddListener(() => { _pickerMode = false; Refresh(db, inv, techTree); });
            _candidateRows.Add(closeBtn.gameObject);
            cy -= 28f;

            var compatible = new List<ModuleDef>();
            for (int m = 0; m < db.Modules.Items.Count; m++)
            {
                if (db.Modules.Items[m].Category == slot.SlotType) compatible.Add(db.Modules.Items[m]);
            }
            for (int i = 0; i < compatible.Count && cy > -190f; i++)
            {
                ModuleDef cand = compatible[i];
                bool equipped = slot.Module?.Def?.Id == cand.Id;
                string n = _loc?.Language == "ko" && !string.IsNullOrEmpty(cand.NameKo) ? cand.NameKo : cand.Name;
                Color bg = equipped ? new Color(0.14f, 0.42f, 0.34f, 0.95f) : new Color(0.05f, 0.11f, 0.19f, 0.92f);

                var btn = UiTheme.CreateButton(_candidateListParent, $"Cand_{cand.Id}",
                    $"{n}   ({cand.Weight:0}t)", bg,
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(6f, cy - 28f), new Vector2(-6f, cy), 11);
                ModuleDef captured = cand;
                btn.onClick.AddListener(() =>
                {
                    _hoveredOrSelectedCandidate = captured;
                    inv.EquipModule(_selectedSlotId, captured.Id);
                    LoadoutModified?.Invoke();
                    Refresh(db, inv, techTree);
                });
                _candidateRows.Add(btn.gameObject);
                cy -= 30f;
            }
        }

        private void RefreshSpecTelemetry(GameDatabase db, LoadoutInventory inv, TechBonusSummary bonuses, ComputedBuild build)
        {
            var sb = new System.Text.StringBuilder(512);
            sb.AppendLine("[ OFFENSE / COMBAT ]");
            sb.AppendLine($"  DPS: {build.TotalDps:0.0}     Weapons: {build.AllWeaponModules.Count}");
            sb.AppendLine("\n[ DEFENSE / PROTECTION ]");
            sb.AppendLine($"  Shield: {build.MaxShield:0} (Regen {build.ShieldRegen:0.0}/s)");
            sb.AppendLine($"  Armor : {build.MaxArmor:0}    Hull: {build.MaxHull}");
            sb.AppendLine("\n[ MOBILITY / GENERATOR ]");
            sb.AppendLine($"  Speed : {build.MaxSpeed:0} km/s   Boost: {build.BoostSpeed:0} km/s");
            sb.AppendLine($"  Battery: {build.MaxBattery:0}     Gen: +{build.BatteryRecharge:0.0}/s");

            HardpointSlotState selectedSlot = inv.GetSlot(_selectedSlotId);
            if (_hoveredOrSelectedCandidate != null && selectedSlot != null)
            {
                var rep = LoadoutComparisonService.CompareModuleCandidate(db, inv, _selectedSlotId, _hoveredOrSelectedCandidate, bonuses);
                sb.AppendLine($"\n[ DELTA vs {_hoveredOrSelectedCandidate.Name} ]");
                AppendDelta(sb, "DPS", rep.DeltaTotalDps);
                AppendDelta(sb, "Shield", rep.DeltaMaxShield);
                AppendDelta(sb, "Armor", rep.DeltaMaxArmor);
                AppendDelta(sb, "Speed", rep.DeltaMaxSpeed);
                AppendDelta(sb, "Weight%", rep.DeltaWeightPct);
            }

            _specSummaryText.text = sb.ToString();

            float wtFrac = Mathf.Clamp01(build.WeightPct / 300f);
            _weightFillImg.rectTransform.localScale = new Vector3(wtFrac, 1f, 1f);
            _weightFillImg.color = build.WeightPct > 300 ? ThemeTokens.DangerBright : (build.WeightPct > 200 ? ThemeTokens.WarningBright : ThemeTokens.IceGlow);
            _weightValueText.text = $"LOAD WEIGHT {build.TotalWeight:0.0}t / {build.WeightPct}%";

            var sortie = inv.ValidateLoadout();
            bool canSortie = sortie.Warnings.Count == 0;
            _sortieStatusText.text = canSortie
                ? (_loc != null ? _loc.Pick("SORTIE CHECK PASSED · READY FOR LAUNCH", "출격 검증 통과 · 발진 준비 완료") : "SORTIE CHECK PASSED")
                : $"BLOCKED: {sortie.Warnings[0].Message}";
            _sortieStatusText.color = canSortie ? ThemeTokens.AccentBright : ThemeTokens.DangerBright;
        }

        private void DrawCenterHangarGantry(LoadoutInventory inv, GameDatabase db)
        {
            _centerGfx.ClearGeometry();
            float cx = 640f;
            float cy = 368f;

            // Gantry outer circular lock & alignment reticles
            _centerGfx.AddRing(cx, cy, 138f, 1.2f, 48, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.28f));
            _centerGfx.AddRing(cx, cy, 102f, 1.0f, 36, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.22f));
            _centerGfx.AddLine(cx - 160f, cy, cx - 110f, cy, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.35f));
            _centerGfx.AddLine(cx + 110f, cy, cx + 160f, cy, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.35f));
            _centerGfx.AddLine(cx, cy - 160f, cx, cy - 110f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.35f));
            _centerGfx.AddLine(cx, cy + 110f, cx, cy + 160f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.35f));

            // Large scaled procedural ship silhouette from ProceduralMeshCache vertices
            using (var cache = new ProceduralMeshCache())
            {
                float[] verts = cache.GetChassisOutlineVertices(inv.ChassisId);
                if (verts != null && verts.Length >= 6)
                {
                    float scale = 5.4f;
                    var pts = new List<Vector2>(verts.Length / 2);
                    for (int i = 0; i + 1 < verts.Length; i += 2)
                    {
                        pts.Add(new Vector2(cx + verts[i] * scale, cy - verts[i + 1] * scale));
                    }
                    _centerGfx.AddPolyline(pts, 2.4f, ThemeTokens.IceBright, closed: true);
                    _centerGfx.AddSoftRadial(cx, cy, 90f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.16f), 24);
                }
            }

            // Hardpoint callout pins along left & right wings
            for (int i = 0; i < inv.Slots.Count; i++)
            {
                var slot = inv.Slots[i];
                bool selected = slot.Id == _selectedSlotId;
                float angle = -MathF.PI * 0.7f + (i / (float)Math.Max(1, inv.Slots.Count - 1)) * MathF.PI * 1.4f;
                float rIn = 46f;
                float rOut = 92f;
                Vector2 pIn = new Vector2(cx + MathF.Cos(angle) * rIn, cy + MathF.Sin(angle) * rIn);
                Vector2 pOut = new Vector2(cx + MathF.Cos(angle) * rOut, cy + MathF.Sin(angle) * rOut);
                Color pinCol = selected ? ThemeTokens.WarningBright : (slot.Module != null ? ThemeTokens.IceGlow : ThemeTokens.IdleText);
                _centerGfx.AddLine(pIn.x, pIn.y, pOut.x, pOut.y, selected ? 1.8f : 1.0f, ThemeTokens.WithAlpha(pinCol, selected ? 0.90f : 0.45f));
                _centerGfx.AddFilledCircle(pOut.x, pOut.y, selected ? 4.5f : 3.0f, 8, pinCol);
            }

            _centerGfx.Commit();
        }

        private void DrawPanelFrames()
        {
            DrawTechFrame(_leftGfx, LeftW, LeftH);
            DrawTechFrame(_rightGfx, RightW, RightH);
        }

        private static void DrawTechFrame(VectorCanvasGraphic gfx, float w, float h)
        {
            gfx.ClearGeometry();
            Color rail = ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.55f);
            Color grid = ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.055f);
            for (float d = -h; d < w + h; d += 36f)
            {
                gfx.AddLine(Mathf.Max(0f, d), Mathf.Max(0f, -d), Mathf.Min(w, d + h), Mathf.Min(h, w - d), 1f, grid);
            }
            gfx.AddLine(0f, 0f, w, 0f, 1.5f, rail);
            gfx.AddLine(0f, 0f, 0f, h, 1.5f, rail);
            gfx.AddLine(0f, h, w - 12f, h, 1.5f, rail);
            gfx.AddLine(w - 12f, h, w, h - 12f, 1.5f, rail);
            gfx.AddLine(w, 0f, w, h - 12f, 1.5f, rail);
            gfx.Commit();
        }

        private static void AppendDelta(System.Text.StringBuilder sb, string label, float val)
        {
            if (Mathf.Abs(val) < 0.05f) return;
            sb.AppendLine($"  {label}: {(val > 0f ? "▲ +" : "▼ ")}{val:0.#}");
        }

        private static string MapCategoryToGroup(string category)
        {
            switch (category)
            {
                case "primary_weapon":
                case "secondary_weapon":
                    return "UNIT";
                case "defense":
                    return "FRAME";
                default:
                    return "INNER";
            }
        }

        private static void ClearList(List<GameObject> list)
        {
            for (int i = 0; i < list.Count; i++)
            {
                UiTheme.DestroySafe(list[i]);
            }
            list.Clear();
        }
    }
}
