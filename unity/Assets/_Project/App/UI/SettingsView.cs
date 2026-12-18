using System;
using SpaceGladiator.Presentation.Audio;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    public sealed class SettingsView
    {
        public GameObject Root { get; }

        private readonly Slider _masterSlider;
        private readonly Slider _bgmSlider;
        private readonly Slider _sfxSlider;
        private readonly Text _masterPct;
        private readonly Text _bgmPct;
        private readonly Text _sfxPct;
        private readonly Text _langLabel;

        public event Action BackClicked;
        public event Action SettingsChanged;

        public SettingsView(Transform canvasRoot, AudioSettingsState audioSettings, SaveProfileService saveService)
        {
            var rootRt = UiTheme.CreatePanel(canvasRoot, "SettingsRoot", new Color(0.02f, 0.04f, 0.08f, 0.94f),
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            var box = UiTheme.CreatePanel(rootRt, "SettingsBox", UiTheme.PanelBg,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-260f, -210f), new Vector2(260f, 210f));

            UiTheme.CreateText(box, "Title", "AUDIO & LANGUAGE SETTINGS", 22, UiTheme.IceCyan, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -54f), new Vector2(0f, -12f));

            (_masterSlider, _masterPct) = BuildSliderRow(box, "Master Volume", -94f, val =>
            {
                audioSettings?.SetVolume(AudioChannel.Master, val);
                SettingsChanged?.Invoke();
            });
            (_bgmSlider, _bgmPct) = BuildSliderRow(box, "BGM Volume", -144f, val =>
            {
                audioSettings?.SetVolume(AudioChannel.Bgm, val);
                SettingsChanged?.Invoke();
            });
            (_sfxSlider, _sfxPct) = BuildSliderRow(box, "SFX Volume", -194f, val =>
            {
                audioSettings?.SetVolume(AudioChannel.Sfx, val);
                SettingsChanged?.Invoke();
            });

            var langBtn = UiTheme.CreateButton(box, "BtnLang", "Language: KO", UiTheme.ButtonBg,
                new Vector2(0.1f, 1f), new Vector2(0.9f, 1f), new Vector2(0f, -264f), new Vector2(0f, -224f));
            _langLabel = langBtn.GetComponentInChildren<Text>();
            langBtn.onClick.AddListener(() =>
            {
                if (saveService?.Data != null)
                {
                    saveService.Data.Language = saveService.Data.Language == "ko" ? "en" : "ko";
                    _langLabel.text = $"Language: {saveService.Data.Language.ToUpperInvariant()}";
                    SettingsChanged?.Invoke();
                }
            });

            UiTheme.CreateButton(box, "BtnReset", "Reset Defaults", UiTheme.ButtonBg,
                new Vector2(0.1f, 0f), new Vector2(0.48f, 0f), new Vector2(0f, 24f), new Vector2(0f, 68f))
                .onClick.AddListener(() =>
                {
                    audioSettings?.ResetDefaults();
                    SyncFromState(audioSettings, saveService?.Data);
                    SettingsChanged?.Invoke();
                });

            UiTheme.CreateButton(box, "BtnBack", "Save & Back", new Color(0.14f, 0.42f, 0.62f, 0.96f),
                new Vector2(0.52f, 0f), new Vector2(0.9f, 0f), new Vector2(0f, 24f), new Vector2(0f, 68f))
                .onClick.AddListener(() => BackClicked?.Invoke());
        }

        public void SetVisible(bool visible) => Root.SetActive(visible);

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
            if (profile != null)
            {
                _langLabel.text = $"Language: {(profile.Language ?? "ko").ToUpperInvariant()}";
            }
        }

        private static (Slider, Text) BuildSliderRow(Transform parent, string label, float topY, Action<float> onChanged)
        {
            UiTheme.CreateText(parent, label + "_Label", label, 14, UiTheme.TextPrimary, TextAnchor.MiddleLeft,
                new Vector2(0.08f, 1f), new Vector2(0.40f, 1f), new Vector2(0f, topY - 28f), new Vector2(0f, topY));
            var slider = UiTheme.CreateSlider(parent, label + "_Slider",
                new Vector2(0.40f, 1f), new Vector2(0.80f, 1f), new Vector2(0f, topY - 24f), new Vector2(0f, topY - 4f));
            var pct = UiTheme.CreateText(parent, label + "_Pct", "100%", 14, UiTheme.IceCyan, TextAnchor.MiddleRight,
                new Vector2(0.80f, 1f), new Vector2(0.92f, 1f), new Vector2(0f, topY - 28f), new Vector2(0f, topY));
            slider.onValueChanged.AddListener(v =>
            {
                pct.text = AudioSettingsState.FormatPercent(v);
                onChanged?.Invoke(v);
            });
            return (slider, pct);
        }
    }
}
