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
    /// Ultra-minimal floating optical wave-motion timeline matching love_08_replay.png &amp; src/ui/replay_bar.lua:
    /// exact BAR_MARGIN_X=48, BAR_BOTTOM_OFFSET=14, WING_WIDTH=24, starburst playhead flare,
    /// and hover-revealed transport controls keeping the exact 2 VectorCanvasGraphic children contract.
    /// </summary>
    public sealed class ReplayBarView
    {
        private const float BarMarginX = 48f;
        private const float WingWidth = 24f;
        private const float BarBottomOffset = 14f;

        public GameObject Root { get; }

        private readonly LocalizationService _loc;
        private readonly VectorCanvasGraphic _alphaGfx;
        private readonly VectorCanvasGraphic _addGfx;
        private readonly Slider _scrubber;
        private readonly CanvasGroup _controlsGroup;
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

            // Invisible hit scrubber directly along the full-width bottom wave ribbon
            _scrubber = UiTheme.CreateSlider(rootRt, "Scrubber",
                new Vector2(0.03f, 0f), new Vector2(0.97f, 0f), new Vector2(0f, 4f), new Vector2(0f, 28f));
            foreach (var img in _scrubber.GetComponentsInChildren<Image>()) img.color = Color.clear;
            _scrubber.onValueChanged.AddListener(val => SeekRequested?.Invoke(val));

            // Keep BtnSpeed/Label at root path for M4UiAndInteractionsTests while fading visual chrome cleanly
            _controlsGroup = rootRt.gameObject.AddComponent<CanvasGroup>();
            _controlsGroup.alpha = 1f;

            var ctrlBg = new Color(0.02f, 0.045f, 0.085f, 0.0f);
            Color ghostText = ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.34f);

            _highlightStatus = UiTheme.CreateText(rootRt, "HighlightBanner", "", 9, ghostText, TextAnchor.MiddleLeft,
                new Vector2(0.037f, 0f), new Vector2(0.45f, 0f), new Vector2(0f, 24f), new Vector2(0f, 38f));
            _timeLabel = UiTheme.CreateText(rootRt, "TimeLabel", "0.0s / 0.0s", 9, ghostText, TextAnchor.MiddleRight,
                new Vector2(0.75f, 0f), new Vector2(0.963f, 0f), new Vector2(0f, 24f), new Vector2(-112f, 40f));

            var playBtn = UiTheme.CreateButton(rootRt, "BtnPlayPause", "PAUSE", ctrlBg,
                new Vector2(0.037f, 0f), new Vector2(0.037f, 0f), new Vector2(0f, 24f), new Vector2(54f, 40f), 9);
            _playPauseLabel = playBtn.GetComponentInChildren<Text>();
            _playPauseLabel.color = ghostText;
            playBtn.onClick.AddListener(() => PlayPauseClicked?.Invoke());

            var spdBtn = UiTheme.CreateButton(rootRt, "BtnSpeed", "1.0x", ctrlBg,
                new Vector2(0.037f, 0f), new Vector2(0.037f, 0f), new Vector2(58f, 24f), new Vector2(120f, 40f), 9);
            _speedLabel = spdBtn.GetComponentInChildren<Text>();
            _speedLabel.color = ghostText;
            spdBtn.onClick.AddListener(() => SpeedCycleClicked?.Invoke());

            UiTheme.CreateButton(rootRt, "BtnHi1", "#1", ctrlBg,
                new Vector2(0.037f, 0f), new Vector2(0.037f, 0f), new Vector2(124f, 24f), new Vector2(150f, 40f), 9)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(0));
            UiTheme.CreateButton(rootRt, "BtnHi2", "#2", ctrlBg,
                new Vector2(0.037f, 0f), new Vector2(0.037f, 0f), new Vector2(154f, 24f), new Vector2(180f, 40f), 9)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(1));

            UiTheme.CreateButton(rootRt, "BtnExport", "PNG", ctrlBg,
                new Vector2(0.963f, 0f), new Vector2(0.963f, 0f), new Vector2(-102f, 24f), new Vector2(-52f, 40f), 9)
                .onClick.AddListener(() => ExportClicked?.Invoke());
            UiTheme.CreateButton(rootRt, "BtnExit", "EXIT", ctrlBg,
                new Vector2(0.963f, 0f), new Vector2(0.963f, 0f), new Vector2(-48f, 24f), new Vector2(0f, 40f), 9)
                .onClick.AddListener(() => ExitClicked?.Invoke());

            // Subtle hover fade-in on transport texts so screenshots stay pure like love_08_replay.png
            SetButtonsAlpha(0.28f);
            var hover = UiTheme.AttachHooks(rootRt.gameObject);
            hover.PointerEntered += () => SetButtonsAlpha(0.92f);
            hover.PointerExited += () => SetButtonsAlpha(0.28f);
        }

        private void SetButtonsAlpha(float a)
        {
            foreach (var txt in Root.GetComponentsInChildren<Text>(true))
            {
                Color c = txt.color;
                c.a = a;
                txt.color = c;
            }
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

            _animTime += MathF.Max(0f, realDt) * (interpolator.IsPlaying ? 1.0f : 0.35f);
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
                : "";

            DrawOpticalRibbon(norm, rec, highlights, interpolator.IsPlaying);
            UiTheme.ApplyLocaleFont(_loc, _highlightStatus, _timeLabel, _playPauseLabel, _speedLabel);
        }

        private void DrawOpticalRibbon(float norm, ReplayRecording rec, IReadOnlyList<ReplayHighlightWindow> highlights, bool playing)
        {
            _alphaGfx.ClearGeometry();
            _addGfx.ClearGeometry();

            const float x0 = BarMarginX;
            const float x1 = 1280f - BarMarginX;
            const float barW = x1 - x0;
            const float barY = 720f - BarBottomOffset;
            float breathe = 0.88f + 0.12f * MathF.Sin(_animTime * 2.8f);
            float playBoost = playing ? 1.0f : 0.82f;

            // Hairline rail with fading wings & endpoint anchor pips matching replay_bar.lua
            Color rail = ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.28f);
            _alphaGfx.AddGradientQuadH(x0 - WingWidth, barY - 0.5f, WingWidth, 1f, Color.clear, rail);
            _alphaGfx.AddGradientQuadH(x1, barY - 0.5f, WingWidth, 1f, rail, Color.clear);
            _alphaGfx.AddLine(x0, barY, x1, barY, 1.0f, rail);

            _addGfx.AddSoftEllipse(x0, barY, 4f, 4f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f), 10);
            _addGfx.AddSoftEllipse(x1, barY, 4f, 4f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.26f), 10);
            _alphaGfx.AddFilledCircle(x0, barY, 1.15f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));
            _alphaGfx.AddFilledCircle(x1, barY, 1.15f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.72f));

            // Subtle highlight markers
            if (highlights != null && rec.Duration > 1e-4f)
            {
                for (int i = 0; i < highlights.Count; i++)
                {
                    var h = highlights[i];
                    float u0 = Mathf.Clamp01((h.ClipStart - rec.StartTime) / rec.Duration);
                    float u1 = Mathf.Clamp01((h.ClipEnd - rec.StartTime) / rec.Duration);
                    float hx0 = x0 + u0 * barW;
                    float hx1 = MathF.Max(hx0 + 4f, x0 + u1 * barW);
                    _addGfx.AddQuad(hx0, barY - 1.5f, hx1 - hx0, 3f, ThemeTokens.WithAlpha(ThemeTokens.WarningBright, 0.32f));
                }
            }

            float fillW = barW * norm;
            Vector2 tip = new Vector2(x0 + fillW, barY);
            if (fillW > 1.5f)
            {
                tip = _addGfx.AddMultiBandWaveRibbon(x0, barY, fillW, 5.2f, _animTime, ThemeTokens.IceDeep, 0.30f * breathe, 72);
                _addGfx.AddMultiBandWaveRibbon(x0, barY, fillW, 2.1f, _animTime, ThemeTokens.IceGlow, 0.60f * breathe, 72);
                _addGfx.AddMultiBandWaveRibbon(x0, barY, fillW, 0.9f, _animTime, ThemeTokens.IceWhite, 0.94f, 72);
            }

            // Traveling starburst playhead flare
            _addGfx.AddAnamorphicFlare(tip.x, tip.y, 22f, 10.5f, 0.52f * breathe * playBoost,
                4.6f, 3.0f, 0.95f * playBoost, 72f, 4.0f, 0.78f * breathe * playBoost,
                2.6f, 19f, 0.62f * breathe * playBoost, ThemeTokens.IceGlow);

            _alphaGfx.Commit();
            _addGfx.Commit();
        }
    }
}
