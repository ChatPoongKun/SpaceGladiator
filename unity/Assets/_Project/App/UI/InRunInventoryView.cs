using System;
using System.Collections.Generic;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// In-run Rig/Chip Inventory & Socketing overlay opened via Tab/I during Combat/Paused/StageSummary.
    /// Shows equipped hardpoints read-only on the left frosted panel and Rig/Chip PNG grid + live
    /// LoadoutComparisonService.CompareRigCandidate stat deltas on the right frosted panel.
    /// </summary>
    public sealed class InRunInventoryView
    {
        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly Transform _slotsParent;
        private readonly Transform _rigsParent;
        private readonly Text _headerText;
        private readonly Text _deltaText;
        private readonly List<GameObject> _slotRows = new List<GameObject>();
        private readonly List<GameObject> _rigRows = new List<GameObject>();

        private string _selectedSlotId;
        private int _selectedSocketIdx;

        public event Action BackClicked;
        public event Action RigsModified;

        public InRunInventoryView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "InRunInventoryRoot", new Color(0.01f, 0.02f, 0.04f, 0.38f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            var topBar = UiTheme.CreateFrostedPanel(rootRt, "InRunHeader", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(1200f, 46f), new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(40f, -62f), new Vector2(-40f, -16f), 8f);
            _headerText = UiTheme.CreateText(topBar, "Title", "IN-RUN CHIP SOCKETS // TELEMETRY", 18, ThemeTokens.IceWhite, TextAnchor.MiddleLeft,
                new Vector2(0f, 0f), new Vector2(0.75f, 1f), new Vector2(16f, 0f), Vector2.zero);
            UiTheme.CreateButton(topBar, "BtnClose", _loc != null ? _loc.Pick("RESUME (TAB)", "닫기 (TAB)") : "CLOSE (TAB)",
                new Color(0.14f, 0.42f, 0.62f, 0.94f),
                new Vector2(0.78f, 0.14f), new Vector2(0.99f, 0.86f), Vector2.zero, Vector2.zero, 12)
                .onClick.AddListener(() => BackClicked?.Invoke());

            // Left Frosted Panel (+7 deg): Equipped hardpoints & sockets
            var leftRt = UiTheme.CreateFrostedPanel(rootRt, "EquippedSlotsPanel", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(440f, 540f), new Vector2(0f, 0.5f), new Vector2(0f, 0.5f),
                new Vector2(42f, -270f), new Vector2(482f, 270f), 12f);
            leftRt.localRotation = Quaternion.Euler(0f, 7f, 0f);
            UiTheme.CreateText(leftRt, "Lbl", _loc != null ? _loc.Pick("EQUIPPED HARDPOINTS (READ-ONLY)", "장착 하드포인트 및 칩 소켓") : "EQUIPPED HARDPOINTS",
                13, ThemeTokens.IceBright, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -38f), new Vector2(-14f, -10f));
            _slotsParent = UiTheme.CreatePanel(leftRt, "SlotsContainer", Color.clear,
                new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(12f, 12f), new Vector2(-12f, -44f));

            // Right Frosted Panel (-7 deg): Rig / Chip Socketing Grid & Stat Delta
            var rightRt = UiTheme.CreateFrostedPanel(rootRt, "RigTrayPanel", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(680f, 540f), new Vector2(1f, 0.5f), new Vector2(1f, 0.5f),
                new Vector2(-722f, -270f), new Vector2(-42f, 270f), 12f);
            rightRt.localRotation = Quaternion.Euler(0f, -7f, 0f);
            UiTheme.CreateText(rightRt, "Lbl", _loc != null ? _loc.Pick("RIG / CHIP INVENTORY & STAT DELTA", "보유 칩 소켓 장착 및 성능 변화") : "RIG / CHIP INVENTORY",
                13, ThemeTokens.WarningBright, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -38f), new Vector2(-14f, -10f));
            _rigsParent = UiTheme.CreatePanel(rightRt, "RigsContainer", Color.clear,
                new Vector2(0f, 0.34f), new Vector2(1f, 1f), new Vector2(12f, 6f), new Vector2(-12f, -44f));
            _deltaText = UiTheme.CreateText(rightRt, "DeltaReadout", "", 12, ThemeTokens.TextPrimary, TextAnchor.UpperLeft,
                new Vector2(0f, 0f), new Vector2(1f, 0.34f), new Vector2(14f, 12f), new Vector2(-14f, -6f));

            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
            Root.SetActive(false);
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (visible)
            {
                UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
            }
        }

        public void Refresh(SimulationWorld world)
        {
            if (world?.Database == null || world.Inventory == null) return;

            ClearRows(_slotRows);
            ClearRows(_rigRows);

            var inv = world.Inventory;
            var db = world.Database;
            _headerText.text = _loc != null
                ? string.Format(_loc.Pick("STAGE {0} IN-RUN CHIPS · {1} OWNED RIGS", "스테이지 {0} 칩 소켓 · 보유 칩 {1}개"), world.Stage.Number, inv.Rigs.Count)
                : $"STAGE {world.Stage.Number} IN-RUN CHIPS · {inv.Rigs.Count} RIGS";

            float y = 0f;
            for (int i = 0; i < inv.Slots.Count; i++)
            {
                var slot = inv.Slots[i];
                if (string.IsNullOrEmpty(_selectedSlotId) && slot.Module != null) _selectedSlotId = slot.Id;
                bool isSel = slot.Id == _selectedSlotId;
                string modName = slot.Module?.Def?.Name ?? "<Empty>";
                Color bg = isSel ? new Color(0.11f, 0.30f, 0.46f, 0.94f) : new Color(0.04f, 0.10f, 0.17f, 0.88f);

                var btn = UiTheme.CreateButton(_slotsParent, $"Slot_{slot.Id}", $"{slot.Def.Label}: {modName}", bg,
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, y - 40f), new Vector2(0f, y), 12);
                _slotRows.Add(btn.gameObject);
                string capturedSlot = slot.Id;
                btn.onClick.AddListener(() => { _selectedSlotId = capturedSlot; _selectedSocketIdx = 0; Refresh(world); });

                // Socket buttons inside right edge of slot row
                int sockCount = slot.Module != null ? slot.Module.MaxSockets : 0;
                for (int s = 0; s < sockCount && s < 4; s++)
                {
                    RigInstance socketed = s < slot.Module.Sockets.Length ? slot.Module.Sockets[s] : null;
                    Color sc = isSel && _selectedSocketIdx == s ? ThemeTokens.WarningBright : (socketed != null ? ThemeTokens.AccentBright : ThemeTokens.IdleText);
                    float xMax = -6f - s * 32f;
                    var sBtn = UiTheme.CreateButton(btn.transform, $"S_{s}", socketed != null ? "◆" : "◇", new Color(0.02f, 0.05f, 0.09f, 0.92f),
                        new Vector2(1f, 0.12f), new Vector2(1f, 0.88f), new Vector2(xMax - 28f, 0f), new Vector2(xMax, 0f), 13);
                    sBtn.GetComponentInChildren<Text>().color = sc;
                    int capturedSock = s;
                    sBtn.onClick.AddListener(() =>
                    {
                        _selectedSlotId = capturedSlot;
                        _selectedSocketIdx = capturedSock;
                        if (socketed != null)
                        {
                            world.TryUnsocketRigInRun(capturedSlot, capturedSock);
                            RigsModified?.Invoke();
                        }
                        Refresh(world);
                    });
                }

                y -= 44f;
            }

            float ry = 0f;
            string samplePreview = "Select a slot & rig to inspect stat delta or click to socket.";
            for (int i = 0; i < inv.Rigs.Count && ry > -290f; i++)
            {
                RigInstance rigInst = inv.Rigs[i];
                RigDef rig = rigInst?.Def;
                if (rig == null) continue;
                string n = _loc?.Language == "ko" && !string.IsNullOrEmpty(rig.NameKo) ? rig.NameKo : rig.Name;
                var btn = UiTheme.CreateButton(_rigsParent, $"Rig_{rig.Id}_{i}", "", new Color(0.05f, 0.11f, 0.20f, 0.90f),
                    new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, ry - 36f), new Vector2(0f, ry), 12);
                _rigRows.Add(btn.gameObject);

                Texture2D tex = UiTheme.LoadItemTexture(null, "chips", rig.Id, rig.Name);
                if (tex != null)
                {
                    var iconGo = new GameObject("Icon", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                    iconGo.transform.SetParent(btn.transform, false);
                    var irt = iconGo.GetComponent<RectTransform>();
                    irt.anchorMin = new Vector2(0f, 0.5f);
                    irt.anchorMax = new Vector2(0f, 0.5f);
                    irt.offsetMin = new Vector2(8f, -13f);
                    irt.offsetMax = new Vector2(34f, 13f);
                    var raw = iconGo.GetComponent<RawImage>();
                    raw.texture = tex;
                    raw.color = UiTheme.ResolveRarityColor(rig.Rarity);
                    raw.raycastTarget = false;
                }

                UiTheme.CreateText(btn.transform, "Name", $"{n}  [{rig.Target}]", 12, ThemeTokens.IceWhite, TextAnchor.MiddleLeft,
                    new Vector2(0f, 0f), new Vector2(1f, 1f), new Vector2(42f, 0f), new Vector2(-110f, 0f));
                UiTheme.CreateText(btn.transform, "Action", _loc != null ? _loc.Pick("SOCKET ▶", "장착 ▶") : "SOCKET ▶", 11, ThemeTokens.WarningBright, TextAnchor.MiddleRight,
                    new Vector2(1f, 0f), new Vector2(1f, 1f), new Vector2(-110f, 0f), new Vector2(-10f, 0f));

                if (i == 0 && !string.IsNullOrEmpty(_selectedSlotId))
                {
                    var rep = LoadoutComparisonService.CompareRigCandidate(db, inv, _selectedSlotId, _selectedSocketIdx, rig, world.TechBonuses);
                    samplePreview =
                        $"Preview: {n} -> {_selectedSlotId}[{_selectedSocketIdx}]\n" +
                        $"  DPS {(rep.DeltaTotalDps >= 0 ? "+" : "")}{rep.DeltaTotalDps:0.0}  |  Shield {(rep.DeltaMaxShield >= 0 ? "+" : "")}{rep.DeltaMaxShield:0}  |  Armor {(rep.DeltaMaxArmor >= 0 ? "+" : "")}{rep.DeltaMaxArmor:0}  |  Spd {(rep.DeltaMaxSpeed >= 0 ? "+" : "")}{rep.DeltaMaxSpeed:0}";
                }

                string capturedRigId = rig.Id;
                btn.onClick.AddListener(() =>
                {
                    if (!string.IsNullOrEmpty(_selectedSlotId))
                    {
                        world.TrySocketRigInRun(_selectedSlotId, _selectedSocketIdx, capturedRigId);
                        RigsModified?.Invoke();
                        Refresh(world);
                    }
                });

                ry -= 38f;
            }

            _deltaText.text = samplePreview;
            UiTheme.ApplyLocaleFont(_loc, _headerText, _deltaText);
            UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
        }

        private static void ClearRows(List<GameObject> rows)
        {
            for (int i = 0; i < rows.Count; i++)
            {
                UiTheme.DestroySafe(rows[i]);
            }
            rows.Clear();
        }
    }
}
