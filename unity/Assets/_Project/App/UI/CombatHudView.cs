using System;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// Procedural uGUI HUD covering ship vitals, score/fever, stage/wave/boss bar,
    /// stage-clear/warp prompts, Pause overlay, and Game Over report.
    /// </summary>
    public sealed class CombatHudView
    {
        public GameObject Root { get; }
        public GameObject PauseOverlay { get; }
        public GameObject GameOverOverlay { get; }

        private readonly Image _shieldFill;
        private readonly Text _shieldText;
        private readonly Image _armorFill;
        private readonly Text _armorText;
        private readonly Image _batteryFill;
        private readonly Text _batteryText;
        private readonly Text _hullText;
        private readonly Text _stageText;
        private readonly Text _scoreText;
        private readonly Text _feverText;
        private readonly RectTransform _bossPanel;
        private readonly Text _bossNameText;
        private readonly Image _bossHpFill;
        private readonly Text _bannerText;
        private readonly Text _gameOverSummary;

        public event Action ResumeClicked;
        public event Action RestartClicked;
        public event Action ArmoryClicked;
        public event Action WatchReplayClicked;
        public event Action ReturnTitleClicked;

        public CombatHudView(Transform canvasRoot)
        {
            var rootRt = UiTheme.CreatePanel(canvasRoot, "CombatHudRoot", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            // Top-Left Vitals Panel
            var vitalsPanel = UiTheme.CreatePanel(rootRt, "VitalsPanel", UiTheme.PanelBg, new Vector2(0f, 1f), new Vector2(0f, 1f), new Vector2(18f, -138f), new Vector2(310f, -18f));
            (_shieldFill, _shieldText) = UiTheme.CreateMeterBar(vitalsPanel, "ShieldBar", new Color(0.24f, 0.78f, 1f, 0.92f), new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(10f, -28f), new Vector2(-10f, -8f));
            (_armorFill, _armorText) = UiTheme.CreateMeterBar(vitalsPanel, "ArmorBar", new Color(1f, 0.64f, 0.24f, 0.92f), new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(10f, -54f), new Vector2(-10f, -34f));
            (_batteryFill, _batteryText) = UiTheme.CreateMeterBar(vitalsPanel, "BatteryBar", new Color(0.32f, 0.95f, 0.68f, 0.92f), new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(10f, -80f), new Vector2(-10f, -60f));
            _hullText = UiTheme.CreateText(vitalsPanel, "HullText", "HULL: 3 / 3", 14, UiTheme.TextPrimary, TextAnchor.MiddleLeft,
                new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(12f, 8f), new Vector2(-12f, 34f));

            // Top-Right Stage & Gladiator Score
            var scorePanel = UiTheme.CreatePanel(rootRt, "ScorePanel", UiTheme.PanelBg, new Vector2(1f, 1f), new Vector2(1f, 1f), new Vector2(-310f, -110f), new Vector2(-18f, -18f));
            _stageText = UiTheme.CreateText(scorePanel, "StageText", "STAGE 1  WAVE 1/6", 14, UiTheme.IceCyan, TextAnchor.MiddleRight,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(10f, -32f), new Vector2(-12f, -6f));
            _scoreText = UiTheme.CreateText(scorePanel, "ScoreText", "SCORE 0", 20, UiTheme.TextPrimary, TextAnchor.MiddleRight,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(10f, -64f), new Vector2(-12f, -32f));
            _feverText = UiTheme.CreateText(scorePanel, "FeverText", "", 15, UiTheme.GoldFever, TextAnchor.MiddleRight,
                new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(10f, 6f), new Vector2(-12f, 30f));

            // Top-Center Boss HP Bar
            _bossPanel = UiTheme.CreatePanel(rootRt, "BossBarPanel", UiTheme.PlateDark, new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(-240f, -72f), new Vector2(240f, -18f));
            _bossNameText = UiTheme.CreateText(_bossPanel, "BossName", "BOSS", 14, UiTheme.GoldFever, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(8f, -26f), new Vector2(-8f, -4f));
            (_bossHpFill, _) = UiTheme.CreateMeterBar(_bossPanel, "BossHp", new Color(1f, 0.30f, 0.35f, 0.95f),
                new Vector2(0f, 0f), new Vector2(1f, 0f), new Vector2(10f, 8f), new Vector2(-10f, 24f));
            _bossPanel.gameObject.SetActive(false);

            // Center-Bottom Status / Warp Prompt Banner
            _bannerText = UiTheme.CreateText(rootRt, "StageBanner", "", 18, UiTheme.IceCyan, TextAnchor.MiddleCenter,
                new Vector2(0.2f, 0f), new Vector2(0.8f, 0f), new Vector2(0f, 24f), new Vector2(0f, 64f));

            // Pause Overlay
            var pauseRt = UiTheme.CreatePanel(rootRt, "PauseOverlay", new Color(0.01f, 0.03f, 0.06f, 0.80f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            PauseOverlay = pauseRt.gameObject;
            var pauseBox = UiTheme.CreatePanel(pauseRt, "PauseBox", UiTheme.PanelBg, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-180f, -170f), new Vector2(180f, 170f));
            UiTheme.CreateText(pauseBox, "Title", "PAUSED", 26, UiTheme.IceCyan, TextAnchor.MiddleCenter, new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -60f), new Vector2(0f, -12f));
            UiTheme.CreateButton(pauseBox, "BtnResume", "Resume (Esc)", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 210f), new Vector2(0f, 254f))
                .onClick.AddListener(() => ResumeClicked?.Invoke());
            UiTheme.CreateButton(pauseBox, "BtnArmory", "Armory", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 152f), new Vector2(0f, 196f))
                .onClick.AddListener(() => ArmoryClicked?.Invoke());
            UiTheme.CreateButton(pauseBox, "BtnRestart", "Restart Run", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 94f), new Vector2(0f, 138f))
                .onClick.AddListener(() => RestartClicked?.Invoke());
            UiTheme.CreateButton(pauseBox, "BtnTitle", "Main Menu", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 36f), new Vector2(0f, 80f))
                .onClick.AddListener(() => ReturnTitleClicked?.Invoke());
            PauseOverlay.SetActive(false);

            // Game Over Overlay
            var overRt = UiTheme.CreatePanel(rootRt, "GameOverOverlay", new Color(0.03f, 0.01f, 0.02f, 0.86f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            GameOverOverlay = overRt.gameObject;
            var overBox = UiTheme.CreatePanel(overRt, "GameOverBox", UiTheme.PanelBg, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-210f, -190f), new Vector2(210f, 190f));
            UiTheme.CreateText(overBox, "Title", "SHIP DESTROYED", 28, UiTheme.WarnRed, TextAnchor.MiddleCenter, new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -64f), new Vector2(0f, -14f));
            _gameOverSummary = UiTheme.CreateText(overBox, "Summary", "", 16, UiTheme.TextPrimary, TextAnchor.MiddleCenter, new Vector2(0.08f, 0.5f), new Vector2(0.92f, 0.82f), Vector2.zero, Vector2.zero);
            UiTheme.CreateButton(overBox, "BtnRetry", "Launch Again", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 134f), new Vector2(0f, 178f))
                .onClick.AddListener(() => RestartClicked?.Invoke());
            UiTheme.CreateButton(overBox, "BtnReplay", "Watch Replay", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 80f), new Vector2(0f, 124f))
                .onClick.AddListener(() => WatchReplayClicked?.Invoke());
            UiTheme.CreateButton(overBox, "BtnTitle", "Main Menu", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 26f), new Vector2(0f, 70f))
                .onClick.AddListener(() => ReturnTitleClicked?.Invoke());
            GameOverOverlay.SetActive(false);
        }

        public void SetVisible(bool visible, GameScreenState state)
        {
            Root.SetActive(visible);
            PauseOverlay.SetActive(visible && state == GameScreenState.Paused);
            GameOverOverlay.SetActive(visible && state == GameScreenState.GameOver);
        }

        public void Refresh(IRenderStateProvider state)
        {
            if (state?.Ship == null || !Root.activeSelf) return;
            ShipState s = state.Ship;

            SetMeter(_shieldFill, _shieldText, s.Shield, s.MaxShield, "SHD");
            SetMeter(_armorFill, _armorText, s.Armor, s.MaxArmor, "ARM");
            SetMeter(_batteryFill, _batteryText, s.Battery, s.UsableMaxBattery > 0f ? s.UsableMaxBattery : s.MaxBattery, "BAT");
            _hullText.text = $"HULL {s.Hull} / {s.MaxHull}" + (s.OverdriveActive ? "  [OVERDRIVE]" : (s.Boosting ? "  [BOOST]" : string.Empty));

            int stageNum = state.Stage?.Number ?? 1;
            int waveCur = state.Enemies?.CurrentWave ?? 1;
            int waveMax = state.Stage?.TotalWaves ?? 6;
            _stageText.text = $"STAGE {stageNum}  WAVE {waveCur}/{waveMax}";

            int score = state.Gladiator?.CombatScore ?? 0;
            _scoreText.text = $"SCORE {score:N0}";
            bool fever = state.Gladiator?.FeverActive ?? false;
            _feverText.text = fever ? "FEVER x2 ACTIVE!" : string.Empty;

            if (state.Bosses != null && state.Bosses.HasActiveBoss)
            {
                _bossPanel.gameObject.SetActive(true);
                BossHudState hud = state.Bosses.Active.GetHudState();
                _bossNameText.text = $"{hud.Name} ({hud.StateLabel})";
                _bossHpFill.rectTransform.anchorMax = new Vector2(hud.MaxHp > 0f ? Mathf.Clamp01(hud.Hp / hud.MaxHp) : 0f, 1f);
            }
            else
            {
                _bossPanel.gameObject.SetActive(false);
            }

            if (state.Transition != null && state.Transition.GatesActive)
            {
                _bannerText.text = "STAGE CLEARED — FLY INTO A BOUNDARY WARP GATE";
            }
            else
            {
                _bannerText.text = string.Empty;
            }

            if (GameOverOverlay.activeSelf)
            {
                _gameOverSummary.text = $"Stage {stageNum} Reached\nFinal Score: {score:N0}\nKills: {state.Enemies?.Kills ?? 0}";
            }
        }

        private static void SetMeter(Image fill, Text label, float val, float maxVal, string prefix)
        {
            float ratio = maxVal > 0f ? Mathf.Clamp01(val / maxVal) : 0f;
            fill.rectTransform.anchorMax = new Vector2(ratio, 1f);
            label.text = $"{prefix} {Mathf.RoundToInt(val)} / {Mathf.RoundToInt(maxVal)}";
        }
    }
}
