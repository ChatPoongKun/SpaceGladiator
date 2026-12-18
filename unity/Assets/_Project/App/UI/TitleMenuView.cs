using System;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    public sealed class TitleMenuView
    {
        public GameObject Root { get; }
        private readonly Text _profileSummary;
        private readonly Text _chassisLabel;
        private readonly Button _replayBtn;

        public event Action PlayClicked;
        public event Action ArmoryClicked;
        public event Action TechTreeClicked;
        public event Action SettingsClicked;
        public event Action ReplayClicked;
        public event Action CycleChassisClicked;

        public TitleMenuView(Transform canvasRoot)
        {
            var rootRt = UiTheme.CreatePanel(canvasRoot, "TitleMenuRoot", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            var sidePanel = UiTheme.CreatePanel(rootRt, "LeftMenuPanel", UiTheme.PanelBg,
                new Vector2(0f, 0f), new Vector2(0f, 1f), new Vector2(36f, 48f), new Vector2(380f, -48f));

            UiTheme.CreateText(sidePanel, "GameTitle", "SPACE GLADIATOR", 34, UiTheme.IceCyan, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -88f), new Vector2(-24f, -24f));
            UiTheme.CreateText(sidePanel, "Subtitle", "UNITY 6 URP 2D EDITION", 13, UiTheme.TextMuted, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -112f), new Vector2(-24f, -88f));

            _profileSummary = UiTheme.CreateText(sidePanel, "ProfileStats", "GP: 10 | Best Stage: 1 | High: 0", 14, UiTheme.GoldFever, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -150f), new Vector2(-24f, -120f));

            var chassisBtn = UiTheme.CreateButton(sidePanel, "BtnChassis", "Chassis: STRIKER", new Color(0.10f, 0.16f, 0.24f, 0.95f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -210f), new Vector2(-24f, -166f), 15);
            _chassisLabel = chassisBtn.GetComponentInChildren<Text>();
            chassisBtn.onClick.AddListener(() => CycleChassisClicked?.Invoke());

            UiTheme.CreateButton(sidePanel, "BtnPlay", "LAUNCH ARENA", new Color(0.14f, 0.42f, 0.62f, 0.96f),
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -280f), new Vector2(-24f, -228f), 18)
                .onClick.AddListener(() => PlayClicked?.Invoke());

            UiTheme.CreateButton(sidePanel, "BtnArmory", "ARMORY & HARDPOINTS", UiTheme.ButtonBg,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -342f), new Vector2(-24f, -296f))
                .onClick.AddListener(() => ArmoryClicked?.Invoke());

            UiTheme.CreateButton(sidePanel, "BtnTechTree", "NEURAL TECH TREE", UiTheme.ButtonBg,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -402f), new Vector2(-24f, -356f))
                .onClick.AddListener(() => TechTreeClicked?.Invoke());

            UiTheme.CreateButton(sidePanel, "BtnSettings", "SETTINGS & AUDIO", UiTheme.ButtonBg,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -462f), new Vector2(-24f, -416f))
                .onClick.AddListener(() => SettingsClicked?.Invoke());

            _replayBtn = UiTheme.CreateButton(sidePanel, "BtnReplay", "LAST REPLAY", UiTheme.ButtonBg,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(24f, -522f), new Vector2(-24f, -476f));
            _replayBtn.onClick.AddListener(() => ReplayClicked?.Invoke());
        }

        public void SetVisible(bool visible) => Root.SetActive(visible);

        public void Refresh(SaveProfileData profile, string chassisDisplayName, bool hasReplay)
        {
            if (profile != null)
            {
                _profileSummary.text = $"GP: {profile.GladiatorPoints}  |  Best Stage: {profile.BestStage}  |  High: {profile.HighScore:N0}";
            }
            _chassisLabel.text = $"Chassis: {chassisDisplayName}";
            _replayBtn.interactable = hasReplay;
        }
    }
}
