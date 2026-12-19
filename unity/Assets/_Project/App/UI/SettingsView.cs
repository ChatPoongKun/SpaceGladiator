using System;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.Audio;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// Frosted Glass Settings View supporting Master/BGM/SFX audio channels, KO/EN LocalizationService toggle,
    /// UI font switching (april16_promise / drift / Mulmaru), Display window mode + 12 resolution presets,
    /// and a reset-save confirmation modal.
    /// </summary>
    public sealed class SettingsView
    {
        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly DisplaySettingsState _display;
        private readonly Slider _masterSlider;
        private readonly Slider _bgmSlider;
        private readonly Slider _sfxSlider;
        private readonly Text _masterPct;
        private readonly Text _bgmPct;
        private readonly Text _sfxPct;
        private readonly Text _langLabel;
        private readonly Text _fontLabel;
        private readonly Text _displayModeLabel;
        private readonly Text _resolutionLabel;
        private readonly GameObject _confirmResetModal;

        public event Action BackClicked;
        public event Action SettingsChanged;
        public event Action ResetSaveConfirmed;

        public SettingsView(Transform canvasRoot, AudioSettingsState audioSettings, SaveProfileService saveService,
            LocalizationService loc = null, DisplaySettingsState displaySettings = null)
        {
            _loc = loc;
            _display = displaySettings;

            var rootRt = UiTheme.CreatePanel(canvasRoot, "SettingsRoot", new Color(0.01f, 0.02f, 0.04f, 0.42f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            var box = UiTheme.CreateFrostedPanel(rootRt, "SettingsBox", new Color(1f, 1f, 1f, 0.92f),
                new Vector2(640f, 520f),
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-320f, -260f), new Vector2(320f, 260f), 10f);
            UiTheme.CreatePanel(box, "DarkWash", new Color(0.012f, 0.026f, 0.052f, 0.78f),
                Vector2.zero, Vector2.one, new Vector2(1f, 1f), new Vector2(-1f, -1f));
            var setAlpha = UiTheme.CreateVectorLayer(box, "SettingsAlpha", additive: false);
            var setAdd = UiTheme.CreateVectorLayer(box, "SettingsAdd", additive: true);
            setAlpha.VirtualSizeOverride = new Vector2(640f, 520f);
            setAdd.VirtualSizeOverride = new Vector2(640f, 520f);
            setAlpha.AddQuad(0f, 0f, 640f, 48f, new Color(0.05f, 0.12f, 0.22f, 0.45f));
            setAlpha.AddLine(0f, 48f, 640f, 48f, 1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.38f));
            setAlpha.AddRectOutline(0f, 0f, 640f, 520f, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.52f));
            setAdd.AddLine(0f, 0f, 140f, 0f, 2.2f, ThemeTokens.IceWhite);
            setAdd.AddAnamorphicFlare(6f, 0f, 18f, 10f, 0.48f, 5f, 3f, 0.90f, 42f, 3f, 0.45f, 2.5f, 12f, 0.46f, ThemeTokens.IceGlow);
            setAlpha.Commit();
            setAdd.Commit();

            UiTheme.CreateText(box, "Title", _loc != null ? _loc.Pick("SYSTEM SETTINGS", "시스템 설정") : "SYSTEM SETTINGS",
                21, ThemeTokens.IceWhite, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -52f), new Vector2(0f, -12f));

            (_masterSlider, _masterPct) = BuildSliderRow(box, _loc != null ? _loc.Pick("Master Volume", "마스터 음량") : "Master Volume", -72f, val =>
            {
                audioSettings?.SetVolume(AudioChannel.Master, val);
                SettingsChanged?.Invoke();
            });
            (_bgmSlider, _bgmPct) = BuildSliderRow(box, _loc != null ? _loc.Pick("BGM Volume", "배경음(BGM)") : "BGM Volume", -116f, val =>
            {
                audioSettings?.SetVolume(AudioChannel.Bgm, val);
                SettingsChanged?.Invoke();
            });
            (_sfxSlider, _sfxPct) = BuildSliderRow(box, _loc != null ? _loc.Pick("SFX Volume", "효과음(SFX)") : "SFX Volume", -160f, val =>
            {
                audioSettings?.SetVolume(AudioChannel.Sfx, val);
                SettingsChanged?.Invoke();
            });

            var langBtn = UiTheme.CreateButton(box, "BtnLang", "Language: KO", UiTheme.ButtonBg,
                new Vector2(0.08f, 1f), new Vector2(0.49f, 1f), new Vector2(0f, -246f), new Vector2(0f, -208f), 13);
            _langLabel = langBtn.GetComponentInChildren<Text>();
            langBtn.onClick.AddListener(() =>
            {
                _loc?.ToggleLanguage();
                if (saveService?.Data != null && _loc != null)
                {
                    saveService.Data.Language = _loc.Language;
                }
                else if (saveService?.Data != null)
                {
                    saveService.Data.Language = saveService.Data.Language == "ko" ? "en" : "ko";
                }
                SyncFromState(audioSettings, saveService?.Data);
                SettingsChanged?.Invoke();
            });

            var fontBtn = UiTheme.CreateButton(box, "BtnFont", "Font: april16_promise", UiTheme.ButtonBg,
                new Vector2(0.51f, 1f), new Vector2(0.92f, 1f), new Vector2(0f, -246f), new Vector2(0f, -208f), 13);
            _fontLabel = fontBtn.GetComponentInChildren<Text>();
            fontBtn.onClick.AddListener(() =>
            {
                _loc?.CycleFont(1);
                SyncFromState(audioSettings, saveService?.Data);
                SettingsChanged?.Invoke();
            });

            var modeBtn = UiTheme.CreateButton(box, "BtnDisplayMode", "Window: Borderless", UiTheme.ButtonBg,
                new Vector2(0.08f, 1f), new Vector2(0.49f, 1f), new Vector2(0f, -296f), new Vector2(0f, -258f), 13);
            _displayModeLabel = modeBtn.GetComponentInChildren<Text>();
            modeBtn.onClick.AddListener(() =>
            {
                _display?.CycleMode(1);
                _display?.ApplyToScreen();
                _display?.SaveToFile();
                SyncFromState(audioSettings, saveService?.Data);
                SettingsChanged?.Invoke();
            });

            var resBtn = UiTheme.CreateButton(box, "BtnResolution", "Res: 1280x720", UiTheme.ButtonBg,
                new Vector2(0.51f, 1f), new Vector2(0.92f, 1f), new Vector2(0f, -296f), new Vector2(0f, -258f), 13);
            _resolutionLabel = resBtn.GetComponentInChildren<Text>();
            resBtn.onClick.AddListener(() =>
            {
                _display?.CycleResolution(1);
                _display?.ApplyToScreen();
                _display?.SaveToFile();
                SyncFromState(audioSettings, saveService?.Data);
                SettingsChanged?.Invoke();
            });

            UiTheme.CreateButton(box, "BtnResetAudio", _loc != null ? _loc.Pick("Reset Defaults", "기본값 복원") : "Reset Defaults", UiTheme.ButtonBg,
                new Vector2(0.08f, 0f), new Vector2(0.35f, 0f), new Vector2(0f, 22f), new Vector2(0f, 64f), 12)
                .onClick.AddListener(() =>
                {
                    audioSettings?.ResetDefaults();
                    SyncFromState(audioSettings, saveService?.Data);
                    SettingsChanged?.Invoke();
                });

            UiTheme.CreateButton(box, "BtnResetSave", _loc != null ? _loc.Pick("Reset Save...", "세이브 초기화...") : "Reset Save...", new Color(0.34f, 0.12f, 0.16f, 0.92f),
                new Vector2(0.37f, 0f), new Vector2(0.64f, 0f), new Vector2(0f, 22f), new Vector2(0f, 64f), 12)
                .onClick.AddListener(() => _confirmResetModal.SetActive(true));

            UiTheme.CreateButton(box, "BtnBack", _loc != null ? _loc.Pick("Save & Back", "저장 및 닫기") : "Save & Back", new Color(0.14f, 0.42f, 0.62f, 0.96f),
                new Vector2(0.66f, 0f), new Vector2(0.92f, 0f), new Vector2(0f, 22f), new Vector2(0f, 64f), 13)
                .onClick.AddListener(() => BackClicked?.Invoke());

            // Confirmation Modal for Save Reset
            _confirmResetModal = UiTheme.CreatePanel(box, "ConfirmResetModal", new Color(0.01f, 0.02f, 0.04f, 0.92f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero).gameObject;
            var modalCard = UiTheme.CreateFrostedPanel(_confirmResetModal.transform, "ModalCard", new Color(0.06f, 0.03f, 0.05f, 0.94f),
                new Vector2(360f, 180f), new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-180f, -90f), new Vector2(180f, 90f), 10f);
            UiTheme.CreateText(modalCard, "ConfirmText", _loc != null ? _loc.Pick("Erase all progress & GP?\nThis cannot be undone.", "모든 진행 기록과 GP를 초기화할까요?") : "Erase all progress?",
                14, ThemeTokens.DangerBright, TextAnchor.MiddleCenter,
                new Vector2(0.08f, 0.42f), new Vector2(0.92f, 0.90f), Vector2.zero, Vector2.zero);
            UiTheme.CreateButton(modalCard, "BtnNo", "Cancel", UiTheme.ButtonBg,
                new Vector2(0.10f, 0f), new Vector2(0.46f, 0f), new Vector2(0f, 18f), new Vector2(0f, 54f), 12)
                .onClick.AddListener(() => _confirmResetModal.SetActive(false));
            UiTheme.CreateButton(modalCard, "BtnYes", "Confirm Erase", new Color(0.55f, 0.16f, 0.18f, 0.96f),
                new Vector2(0.54f, 0f), new Vector2(0.90f, 0f), new Vector2(0f, 18f), new Vector2(0f, 54f), 12)
                .onClick.AddListener(() =>
                {
                    _confirmResetModal.SetActive(false);
                    ResetSaveConfirmed?.Invoke();
                });
            _confirmResetModal.SetActive(false);

            SyncFromState(audioSettings, saveService?.Data);
            UiTheme.SetLayerRecursive(Root, rootRt.gameObject.layer);
        }

        public void SetVisible(bool visible)
        {
            Root.SetActive(visible);
            if (!visible && _confirmResetModal != null) _confirmResetModal.SetActive(false);
            if (visible)
            {
                UiTheme.SetLayerRecursive(Root, Root.transform.parent != null ? Root.transform.parent.gameObject.layer : 5);
            }
        }

        public void SyncFromState(AudioSettingsState audioSettings, SaveProfileData profile)
        {
            if (audioSettings != null)
            {
                _masterSlider.SetValueWithoutNotify(audioSettings.Master);
                _bgmSlider.SetValueWithoutNotify(audioSettings.Bgm);
                _sfxSlider.SetValueWithoutNotify(audioSettings.Sfx);
                _masterPct.text = AudioSettingsState.FormatPercent(audioSettings.Master);
                _bgmPct.text = AudioSettingsState.FormatPercent(audioSettings.Bgm);
                _sfxPct.text = AudioSettingsState.FormatPercent(audioSettings.Sfx);
            }
            string lang = _loc?.Language ?? profile?.Language ?? "ko";
            _langLabel.text = $"Language: {lang.ToUpperInvariant()}";
            _fontLabel.text = $"Font: {_loc?.FontId ?? LocalizationService.FontApril16}";
            if (_display != null)
            {
                _displayModeLabel.text = $"Mode: {_display.Mode}";
                _resolutionLabel.text = $"Res: {_display.SelectedWidth}x{_display.SelectedHeight} ({DisplaySettingsState.FormatAspect(_display.SelectedWidth, _display.SelectedHeight)})";
            }
            UiTheme.ApplyLocaleFont(_loc, _masterPct, _bgmPct, _sfxPct, _langLabel, _fontLabel, _displayModeLabel, _resolutionLabel);
        }

        private static (Slider, Text) BuildSliderRow(Transform parent, string label, float topY, Action<float> onChanged)
        {
            UiTheme.CreateText(parent, label + "_Label", label, 13, ThemeTokens.TextPrimary, TextAnchor.MiddleLeft,
                new Vector2(0.08f, 1f), new Vector2(0.36f, 1f), new Vector2(0f, topY - 26f), new Vector2(0f, topY));
            Slider slider = UiTheme.CreateSlider(parent, label + "_Slider",
                new Vector2(0.38f, 1f), new Vector2(0.80f, 1f), new Vector2(0f, topY - 24f), new Vector2(0f, topY - 2f));
            Text pct = UiTheme.CreateText(parent, label + "_Pct", "100%", 13, ThemeTokens.IceBright, TextAnchor.MiddleRight,
                new Vector2(0.82f, 1f), new Vector2(0.92f, 1f), new Vector2(0f, topY - 26f), new Vector2(0f, topY));
            slider.onValueChanged.AddListener(v =>
            {
                pct.text = AudioSettingsState.FormatPercent(v);
                onChanged(v);
            });
            return (slider, pct);
        }
    }
}
