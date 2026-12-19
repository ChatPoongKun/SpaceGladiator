using System;
using System.Collections.Generic;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Replay;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// Ultra-minimal floating optical wave-motion timeline matching love_08_replay.png & src/ui/replay_bar.lua:
    /// full-width undulating Gaussian wave ribbon along the very bottom edge, starburst playhead flare,
    /// subtle highlight window markers, and ghost-styled transport buttons that never obstruct the replay.
    /// </summary>
    public sealed class ReplayBarView
    {
        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly VectorCanvasGraphic _alphaGfx;
        private readonly VectorCanvasGraphic _addGfx;
        private readonly Slider _scrubber;
        private readonly Text _playPauseLabel;
        private readonly Text _speedLabel;
        private readonly Text _timeLabel;
        private readonly Text _highlightStatus;

        private float _animTime;
        private string _exportMessage;
        private float _exportMessageTimer;

        public event Action PlayPauseClicked;
        public event Action SpeedCycleClicked;
        public event Action<float> SeekRequested;
        public event Action<int> HighlightJumpClicked;
        public event Action ExportClicked;
        public event Action ExitClicked;

        public ReplayBarView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "ReplayBarRoot", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            _alphaGfx = UiTheme.CreateVectorLayer(rootRt, "ReplayVectorAlpha", additive: false);
            _addGfx = UiTheme.CreateVectorLayer(rootRt, "ReplayVectorAdditive", additive: true);
            _alphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _addGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // Subtle corner readouts keeping center 90% crystal-clear like love_08_replay.png
            _highlightStatus = UiTheme.CreateText(rootRt, "HighlightBanner", "", 10, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f), TextAnchor.MiddleLeft,
                new Vector2(0.02f, 0f), new Vector2(0.45f, 0f), new Vector2(0f, 34f), new Vector2(0f, 50f));
            _timeLabel = UiTheme.CreateText(rootRt, "TimeLabel", "0.0s / 0.0s", 10, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.78f), TextAnchor.MiddleRight,
                new Vector2(0.75f, 0f), new Vector2(0.98f, 0f), new Vector2(0f, 34f), new Vector2(0f, 50f));

            // Invisible hit scrubber directly along the full-width bottom wave ribbon
            _scrubber = UiTheme.CreateSlider(rootRt, "Scrubber",
                new Vector2(0.015f, 0f), new Vector2(0.985f, 0f), new Vector2(0f, 16f), new Vector2(0f, 36f));
            foreach (var img in _scrubber.GetComponentsInChildren<Image>()) img.color = Color.clear;
            _scrubber.onValueChanged.AddListener(val => SeekRequested?.Invoke(val));

            Color ghostBg = new Color(0.02f, 0.045f, 0.085f, 0.42f);
            var playBtn = UiTheme.CreateButton(rootRt, "BtnPlayPause", "PAUSE", ghostBg,
                new Vector2(0.02f, 0f), new Vector2(0.02f, 0f), new Vector2(0f, 4f), new Vector2(60f, 22f), 9);
            _playPauseLabel = playBtn.GetComponentInChildren<Text>();
            _playPauseLabel.color = ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.80f);
            playBtn.onClick.AddListener(() => PlayPauseClicked?.Invoke());

            var spdBtn = UiTheme.CreateButton(rootRt, "BtnSpeed", "1.0x", ghostBg,
                new Vector2(0.02f, 0f), new Vector2(0.02f, 0f), new Vector2(66f, 4f), new Vector2(126f, 22f), 9);
            _speedLabel = spdBtn.GetComponentInChildren<Text>();
            _speedLabel.color = ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.86f);
            spdBtn.onClick.AddListener(() => SpeedCycleClicked?.Invoke());

            UiTheme.CreateButton(rootRt, "BtnHi1", "#1", ghostBg,
                new Vector2(0.02f, 0f), new Vector2(0.02f, 0f), new Vector2(132f, 4f), new Vector2(162f, 22f), 9)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(0));
            UiTheme.CreateButton(rootRt, "BtnHi2", "#2", ghostBg,
                new Vector2(0.02f, 0f), new Vector2(0.02f, 0f), new Vector2(166f, 4f), new Vector2(196f, 22f), 9)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(1));

            UiTheme.CreateButton(rootRt, "BtnExport", "PNG", ghostBg,
                new Vector2(0.98f, 0f), new Vector2(0.98f, 0f), new Vector2(-106f, 4f), new Vector2(-56f, 22f), 9)
                .onClick.AddListener(() => ExportClicked?.Invoke());
            UiTheme.CreateButton(rootRt, "BtnExit", "EXIT", new Color(0.24f, 0.08f, 0.12f, 0.50f),
                new Vector2(0.98f, 0f), new Vector2(0.98f, 0f), new Vector2(-50f, 4f), new Vector2(0f, 22f), 9)
                .onClick.AddListener(() => ExitClicked?.Invoke());
        }

        public void SetVisible(bool visible) => Root.SetActive(visible);

        public void SetExportMessage(string msg)
        {
            if (string.IsNullOrEmpty(msg)) return;
            _exportMessage = msg;
            _exportMessageTimer = 3.5f;
            if (_highlightStatus != null) _highlightStatus.text = msg;
        }

        public void Refresh(SnapshotInterpolator interpolator, IReadOnlyList<ReplayHighlightWindow> highlights, float realDt = 1f / 60f)
        {
            if (interpolator?.Recording == null || !Root.activeSelf) return;

            _animTime += MathF.Max(0f, realDt);
            if (_exportMessageTimer > 0f)
                _exportMessageTimer = MathF.Max(0f, _exportMessageTimer - MathF.Max(0f, realDt));

            var rec = interpolator.Recording;
            float norm = rec.Duration > 1e-4f ? Mathf.Clamp01((interpolator.PlaybackTime - rec.StartTime) / rec.Duration) : 0f;
            _scrubber.SetValueWithoutNotify(norm);

            _playPauseLabel.text = interpolator.IsPlaying ? "PAUSE" : "PLAY";
            float effectivePitch = interpolator.CurrentEffectiveSpeed;
            _speedLabel.text = effectivePitch < 0.85f ? $"{effectivePitch:0.00}x SLOW" : $"{interpolator.PlaybackSpeed:0.##}x";
            _timeLabel.text = $"{interpolator.PlaybackTime - rec.StartTime:0.0}s / {rec.Duration:0.0}s";
            _highlightStatus.text = _exportMessageTimer > 0f && !string.IsNullOrEmpty(_exportMessage)
                ? _exportMessage
                : (highlights != null && highlights.Count > 0 ? $"REPLAY  ·  {highlights.Count} HIGHLIGHTS" : "REPLAY");

            DrawOpticalRibbon(norm, rec, highlights);
            UiTheme.ApplyLocaleFont(_loc, _highlightStatus, _timeLabel, _playPauseLabel, _speedLabel);
        }

        private void DrawOpticalRibbon(float norm, ReplayRecording rec, IReadOnlyList<ReplayHighlightWindow> highlights)
        {
            _alphaGfx.ClearGeometry();
            _addGfx.ClearGeometry();

            const float x0 = 18f;
            const float x1 = 1262f;
            const float barW = x1 - x0;
            const float barY = 720f - 28f; // Ultra-low sleek optical timeline matching love_08_replay.png

            // Feather-thin dark edge gradient for readability only at bottom 60px
            _alphaGfx.AddGradientQuadV(0f, 720f - 62f, 1280f, 62f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.62f));

            // Hairline guide rail
            _alphaGfx.AddLine(x0, barY, x1, barY, 1.0f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.28f));

            // Subtle highlight windows
            if (highlights != null && rec.Duration > 1e-4f)
            {
                for (int i = 0; i < highlights.Count; i++)
                {
                    var h = highlights[i];
                    float u0 = Mathf.Clamp01((h.ClipStart - rec.StartTime) / rec.Duration);
                    float u1 = Mathf.Clamp01((h.ClipEnd - rec.StartTime) / rec.Duration);
                    float hx0 = x0 + u0 * barW;
                    float hx1 = Mathf.Max(hx0 + 4f, x0 + u1 * barW);
                    _addGfx.AddQuad(hx0, barY - 1.5f, hx1 - hx0, 3f, ThemeTokens.WithAlpha(ThemeTokens.WarningBright, 0.34f));
                }
            }

            // Multi-band undulating Gaussian optical wave ribbon + starburst playhead flare
            float fillW = barW * norm;
            if (fillW > 2f)
            {
                Vector2 tip = _addGfx.AddMultiBandWaveRibbon(x0, barY, fillW, 6.0f, _animTime, ThemeTokens.IceDeep, 0.36f, 64);
                _addGfx.AddMultiBandWaveRibbon(x0, barY, fillW, 2.5f, _animTime, ThemeTokens.IceGlow, 0.72f, 64);
                _addGfx.AddMultiBandWaveRibbon(x0, barY, fillW, 1.0f, _animTime, ThemeTokens.IceWhite, 0.96f, 64);
                _addGfx.AddAnamorphicFlare(tip.x, tip.y, 18f, 8f, 0.62f, 5f, 3f, 0.95f, 44f, 3f, 0.50f, 3f, 14f, 0.66f, ThemeTokens.IceGlow);
            }

            _alphaGfx.Commit();
            _addGfx.Commit();
        }
    }
}
