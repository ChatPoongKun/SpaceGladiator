using System;
using System.Collections.Generic;
using SpaceGladiator.Data;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    public sealed class ArmoryAndInventoryView
    {
        public GameObject Root { get; }

        private readonly Text _headerStats;
        private readonly Text _comparisonText;
        private readonly Transform _slotListParent;
        private readonly Transform _moduleListParent;
        private readonly List<GameObject> _slotRows = new List<GameObject>();
        private readonly List<GameObject> _moduleRows = new List<GameObject>();

        private string _selectedSlotId;
        private ModuleDef _hoveredOrSelectedCandidate;

        public event Action BackClicked;
        public event Action LaunchClicked;
        public event Action LoadoutModified;

        public ArmoryAndInventoryView(Transform canvasRoot)
        {
            var rootRt = UiTheme.CreatePanel(canvasRoot, "ArmoryRoot", new Color(0.02f, 0.04f, 0.07f, 0.94f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            UiTheme.CreateText(rootRt, "Header", "ARMORY & HARDPOINTS", 26, UiTheme.IceCyan, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(0.5f, 1f), new Vector2(28f, -64f), new Vector2(0f, -16f));

            _headerStats = UiTheme.CreateText(rootRt, "BuildStats", "", 14, UiTheme.TextPrimary, TextAnchor.MiddleRight,
                new Vector2(0.45f, 1f), new Vector2(1f, 1f), new Vector2(0f, -64f), new Vector2(-28f, -16f));

            // Left: Hardpoint Slots
            var slotsPanel = UiTheme.CreatePanel(rootRt, "SlotsPanel", UiTheme.PanelBg,
                new Vector2(0f, 0f), new Vector2(0.34f, 1f), new Vector2(28f, 78f), new Vector2(-8f, -76f));
            UiTheme.CreateText(slotsPanel, "Title", "HARDPOINT SLOTS", 16, UiTheme.IceCyan, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -38f), new Vector2(-14f, -8f));
            _slotListParent = UiTheme.CreatePanel(slotsPanel, "SlotList", Color.clear,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(10f, 10f), new Vector2(-10f, -44f));

            // Center: Compatible Modules
            var modPanel = UiTheme.CreatePanel(rootRt, "ModulesPanel", UiTheme.PanelBg,
                new Vector2(0.34f, 0f), new Vector2(0.70f, 1f), new Vector2(8f, 78f), new Vector2(-8f, -76f));
            UiTheme.CreateText(modPanel, "Title", "COMPATIBLE MODULES", 16, UiTheme.IceCyan, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -38f), new Vector2(-14f, -8f));
            _moduleListParent = UiTheme.CreatePanel(modPanel, "ModuleList", Color.clear,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(10f, 10f), new Vector2(-10f, -44f));

            // Right: Comparison & Validation
            var detailPanel = UiTheme.CreatePanel(rootRt, "ComparisonPanel", UiTheme.PanelBg,
                new Vector2(0.70f, 0f), new Vector2(1f, 1f), new Vector2(8f, 78f), new Vector2(-28f, -76f));
            UiTheme.CreateText(detailPanel, "Title", "STAT DELTA PREVIEW", 16, UiTheme.IceCyan, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -38f), new Vector2(-14f, -8f));
            _comparisonText = UiTheme.CreateText(detailPanel, "ComparisonBody", "Select a hardpoint slot.", 14, UiTheme.TextPrimary, TextAnchor.UpperLeft,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(14f, 14f), new Vector2(-14f, -46f));

            // Bottom Action Bar
            UiTheme.CreateButton(rootRt, "BtnBack", "BACK", UiTheme.ButtonBg,
                new Vector2(0f, 0f), new Vector2(0f, 0f), new Vector2(28f, 20f), new Vector2(180f, 64f))
                .onClick.AddListener(() => BackClicked?.Invoke());
            UiTheme.CreateButton(rootRt, "BtnLaunch", "LAUNCH ARENA", new Color(0.14f, 0.42f, 0.62f, 0.96f),
                new Vector2(1f, 0f), new Vector2(1f, 0f), new Vector2(-230f, 20f), new Vector2(-28f, 64f), 17)
                .onClick.AddListener(() => LaunchClicked?.Invoke());
        }

        public void SetVisible(bool visible) => Root.SetActive(visible);

        public void Refresh(GameDatabase db, LoadoutInventory inv, TechTreeService techTree)
        {
            if (db == null || inv == null) return;
            TechBonusSummary bonuses = techTree?.ComputeBonuses(inv.ChassisId);
            ComputedBuild build = StatCalculator.ComputeBuild(db, inv, default, bonuses);

            _headerStats.text = $"Chassis: {inv.Chassis?.Name ?? inv.ChassisId}  |  Weight: {build.TotalWeight:0.0}t ({build.WeightPct}% - {build.WeightStatus})  |  DPS: {build.TotalDps:0.0}  |  Spd: {build.MaxSpeed:0}";

            ClearChildren(_slotRows);
            float yTop = 0f;
            for (int i = 0; i < inv.Slots.Count; i++)
            {
                HardpointSlotState slot = inv.Slots[i];
                if (string.IsNullOrEmpty(_selectedSlotId)) _selectedSlotId = slot.Id;

                bool selected = slot.Id == _selectedSlotId;
                string modName = slot.Module?.Def?.Name ?? "<Empty>";
                Color bg = selected ? new Color(0.14f, 0.34f, 0.50f, 0.96f) : UiTheme.ButtonBg;
                var btn = UiTheme.CreateButton(_slotListParent, $"Slot_{slot.Id}", $"{slot.Def.Label}: {modName}", bg,
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, yTop - 38f), new Vector2(0f, yTop), 13);
                string capturedSlotId = slot.Id;
                btn.onClick.AddListener(() =>
                {
                    _selectedSlotId = capturedSlotId;
                    _hoveredOrSelectedCandidate = null;
                    Refresh(db, inv, techTree);
                });
                _slotRows.Add(btn.gameObject);
                yTop -= 44f;
            }

            ClearChildren(_moduleRows);
            HardpointSlotState activeSlot = inv.GetSlot(_selectedSlotId);
            if (activeSlot != null)
            {
                float my = 0f;
                var unequipBtn = UiTheme.CreateButton(_moduleListParent, "BtnUnequip", "[Unequip Slot]", new Color(0.24f, 0.12f, 0.14f, 0.92f),
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, my - 34f), new Vector2(0f, my), 13);
                unequipBtn.onClick.AddListener(() =>
                {
                    inv.UnequipModule(activeSlot.Id);
                    _hoveredOrSelectedCandidate = null;
                    LoadoutModified?.Invoke();
                    Refresh(db, inv, techTree);
                });
                _moduleRows.Add(unequipBtn.gameObject);
                my -= 40f;

                List<ModuleDef> matching = db.Modules.GetByCategory(activeSlot.SlotType);
                for (int i = 0; i < matching.Count && my > -460f; i++)
                {
                    ModuleDef def = matching[i];
                    bool isEquipped = activeSlot.Module?.DefId == def.Id;
                    Color rowBg = isEquipped ? new Color(0.14f, 0.38f, 0.30f, 0.95f) : UiTheme.ButtonBg;
                    var btn = UiTheme.CreateButton(_moduleListParent, $"Mod_{def.Id}", $"{def.Name} ({def.Weight:0.#}t)", rowBg,
                        new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, my - 34f), new Vector2(0f, my), 13);
                    ModuleDef capturedDef = def;
                    btn.onClick.AddListener(() =>
                    {
                        _hoveredOrSelectedCandidate = capturedDef;
                        inv.EquipModule(activeSlot.Id, capturedDef.Id, capturedDef.Rarity);
                        LoadoutModified?.Invoke();
                        Refresh(db, inv, techTree);
                    });
                    _moduleRows.Add(btn.gameObject);
                    my -= 40f;
                }
            }

            if (activeSlot != null)
            {
                ModuleDef previewDef = _hoveredOrSelectedCandidate ?? activeSlot.Module?.Def;
                LoadoutDeltaReport report = LoadoutComparisonService.CompareModuleCandidate(db, inv, activeSlot.Id, previewDef, bonuses);
                _comparisonText.text =
                    $"Slot: {activeSlot.Def.Label}\n" +
                    $"Shield: {report.Candidate.MaxShield:0} ({report.DeltaMaxShield:+0;-0;0})\n" +
                    $"Armor: {report.Candidate.MaxArmor:0} ({report.DeltaMaxArmor:+0;-0;0})\n" +
                    $"Hull: {report.Candidate.MaxHull} ({report.DeltaMaxHull:+0;-0;0})\n" +
                    $"Battery: {report.Candidate.MaxBattery:0} ({report.DeltaMaxBattery:+0;-0;0})\n" +
                    $"Speed: {report.Candidate.MaxSpeed:0} ({report.DeltaMaxSpeed:+0;-0;0})\n" +
                    $"Weight: {report.Candidate.WeightPct}% ({report.DeltaWeightPct:+0;-0;0}%)\n" +
                    $"DPS: {report.Candidate.TotalDps:0.0} ({report.DeltaTotalDps:+0.0;-0.0;0.0})";
            }
        }

        private static void ClearChildren(List<GameObject> list)
        {
            for (int i = 0; i < list.Count; i++)
            {
                if (list[i] != null) UnityEngine.Object.Destroy(list[i]);
            }
            list.Clear();
        }
    }
}
