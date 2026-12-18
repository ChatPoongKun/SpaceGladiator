using System;
using System.Collections.Generic;
using SpaceGladiator.Data;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    public sealed class TechTreeView
    {
        public GameObject Root { get; }

        private readonly Text _gpText;
        private readonly Text _bonusSummaryText;
        private readonly Transform _nodeListParent;
        private readonly List<GameObject> _rows = new List<GameObject>();

        public event Action BackClicked;
        public event Action TechChanged;

        public TechTreeView(Transform canvasRoot)
        {
            var rootRt = UiTheme.CreatePanel(canvasRoot, "TechTreeRoot", new Color(0.02f, 0.04f, 0.08f, 0.94f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            UiTheme.CreateText(rootRt, "Title", "NEURAL TECH TREE", 26, UiTheme.IceCyan, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(0.5f, 1f), new Vector2(28f, -64f), new Vector2(0f, -16f));
            _gpText = UiTheme.CreateText(rootRt, "GpLabel", "GP: 0", 20, UiTheme.GoldFever, TextAnchor.MiddleRight,
                new Vector2(0.5f, 1f), new Vector2(1f, 1f), new Vector2(0f, -64f), new Vector2(-28f, -16f));

            var leftPanel = UiTheme.CreatePanel(rootRt, "NodePanel", UiTheme.PanelBg,
                new Vector2(0f, 0f), new Vector2(0.65f, 1f), new Vector2(28f, 78f), new Vector2(-8f, -76f));
            _nodeListParent = UiTheme.CreatePanel(leftPanel, "NodeList", Color.clear,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(12f, 12f), new Vector2(-12f, -12f));

            var rightPanel = UiTheme.CreatePanel(rootRt, "BonusPanel", UiTheme.PanelBg,
                new Vector2(0.65f, 0f), new Vector2(1f, 1f), new Vector2(8f, 78f), new Vector2(-28f, -76f));
            UiTheme.CreateText(rightPanel, "Header", "ACTIVE CHASSIS BONUSES", 16, UiTheme.IceCyan, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -40f), new Vector2(-14f, -10f));
            _bonusSummaryText = UiTheme.CreateText(rightPanel, "Body", "", 14, UiTheme.TextPrimary, TextAnchor.UpperLeft,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(14f, 64f), new Vector2(-14f, -48f));

            UiTheme.CreateButton(rootRt, "BtnBack", "BACK", UiTheme.ButtonBg,
                new Vector2(0f, 0f), new Vector2(0f, 0f), new Vector2(28f, 20f), new Vector2(180f, 64f))
                .onClick.AddListener(() => BackClicked?.Invoke());
        }

        public void SetVisible(bool visible) => Root.SetActive(visible);

        public void Refresh(GameDatabase db, TechTreeService service, string chassisId)
        {
            if (db == null || service == null) return;
            _gpText.text = $"GLADIATOR POINTS: {service.GladiatorPoints} GP";

            TechBonusSummary b = service.ComputeBonuses(chassisId);
            _bonusSummaryText.text =
                $"Max Shield: +{b.MaxShieldFlat:0}\n" +
                $"Max Armor: +{b.MaxArmorFlat:0}\n" +
                $"Max Hull: +{b.MaxHullFlat}\n" +
                $"Max Battery: +{b.MaxBatteryFlat:0}\n" +
                $"Weapon Power: +{b.WeaponPowerPct * 100f:0}%\n" +
                $"Thrust: +{b.ThrustPct * 100f:0}%\n" +
                $"Turn Speed: +{b.TurnSpeedFlat:0.00}\n" +
                $"Weight Reduction: -{b.WeightReductionPct * 100f:0}%\n" +
                $"Unlocked Tech Items: {b.UnlockedItemIds.Count}";

            for (int i = 0; i < _rows.Count; i++)
            {
                if (_rows[i] != null) UnityEngine.Object.Destroy(_rows[i]);
            }
            _rows.Clear();

            TechTreeDef tree = db.TechTrees?.Get(chassisId);
            if (tree == null) return;

            HashSet<string> visible = service.ComputeVisibleNodes(chassisId);
            float y = 0f;
            for (int i = 0; i < tree.Nodes.Count && y > -480f; i++)
            {
                TechNodeDef node = tree.Nodes[i];
                if (!visible.Contains(node.Id)) continue;

                bool unlocked = service.IsUnlocked(chassisId, node.Id);
                bool canUnlock = service.CanUnlock(chassisId, node.Id);
                bool canUnassign = service.CanUnassign(chassisId, node.Id);

                Color col = unlocked
                    ? new Color(0.14f, 0.42f, 0.34f, 0.95f)
                    : (canUnlock ? new Color(0.14f, 0.30f, 0.48f, 0.95f) : new Color(0.08f, 0.10f, 0.14f, 0.85f));
                string tag = unlocked ? "[UNLOCKED]" : (canUnlock ? $"[UNLOCK {node.Cost} GP]" : $"[LOCKED {node.Cost} GP]");
                var btn = UiTheme.CreateButton(_nodeListParent, $"Node_{node.Id}", $"{node.Name} ({node.Tier})  {tag}", col,
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, y - 34f), new Vector2(0f, y), 13);

                string capturedId = node.Id;
                btn.onClick.AddListener(() =>
                {
                    bool changed = canUnlock
                        ? service.UnlockNode(chassisId, capturedId)
                        : (canUnassign && service.UnassignNode(chassisId, capturedId));
                    if (changed)
                    {
                        TechChanged?.Invoke();
                        Refresh(db, service, chassisId);
                    }
                });
                _rows.Add(btn.gameObject);
                y -= 40f;
            }
        }
    }
}
