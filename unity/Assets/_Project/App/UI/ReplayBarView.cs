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
    /// Ultra-thin optical wave-motion timeline scrubber matching src/ui/replay_bar.lua:
    /// draws hairline fading wings, flowing additive sine wave ribbon, starburst playhead,
    /// highlight slow-mo zone ticks, and sleek transport controls.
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

            // Subtle dark bottom optical vignette + vector optical ribbon
            _alphaGfx = UiTheme.CreateVectorLayer(rootRt, "ReplayVectorAlpha", additive: false);
            _addGfx = UiTheme.CreateVectorLayer(rootRt, "ReplayVectorAdditive", additive: true);

            _highlightStatus = UiTheme.CreateText(rootRt, "HighlightBanner", "REPLAY MODE", 12, ThemeTokens.WarningBright, TextAnchor.MiddleLeft,
                new Vector2(0.08f, 0f), new Vector2(0.55f, 0f), new Vector2(0f, 64f), new Vector2(0f, 84f));
            _timeLabel = UiTheme.CreateText(rootRt, "TimeLabel", "0.0s / 0.0s", 12, ThemeTokens.IceWhite, TextAnchor.MiddleRight,
                new Vector2(0.55f, 0f), new Vector2(0.92f, 0f), new Vector2(0f, 64f), new Vector2(0f, 84f));

            // Invisible hit scrubber aligned right on top of the optical wave line (y=684 / bottom+50px)
            _scrubber = UiTheme.CreateSlider(rootRt, "Scrubber",
                new Vector2(0.08f, 0f), new Vector2(0.92f, 0f), new Vector2(0f, 40f), new Vector2(0f, 62f));
            foreach (var img in _scrubber.GetComponentsInChildren<Image>())
            {
                img.color = Color.clear;
            }
            _scrubber.onValueChanged.AddListener(val => SeekRequested?.Invoke(val));

            var playBtn = UiTheme.CreateButton(rootRt, "BtnPlayPause", "PAUSE", new Color(0.04f, 0.09f, 0.16f, 0.80f),
                new Vector2(0.08f, 0f), new Vector2(0.08f, 0f), new Vector2(0f, 10f), new Vector2(88f, 36f), 11);
            _playPauseLabel = playBtn.GetComponentInChildren<Text>();
            playBtn.onClick.AddListener(() => PlayPauseClicked?.Invoke());

            var spdBtn = UiTheme.CreateButton(rootRt, "BtnSpeed", "1.0x", new Color(0.04f, 0.09f, 0.16f, 0.80f),
                new Vector2(0.08f, 0f), new Vector2(0.08f, 0f), new Vector2(96f, 10f), new Vector2(162f, 36f), 11);
            _speedLabel = spdBtn.GetComponentInChildren<Text>();
            spdBtn.onClick.AddListener(() => SpeedCycleClicked?.Invoke());

            UiTheme.CreateButton(rootRt, "BtnHi1", _loc != null ? _loc.Pick("HIGHLIGHT #1", "하이라이트 #1") : "HIGHLIGHT #1",
                new Color(0.08f, 0.22f, 0.34f, 0.84f),
                new Vector2(0.08f, 0f), new Vector2(0.08f, 0f), new Vector2(170f, 10f), new Vector2(276f, 36f), 11)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(0));

            UiTheme.CreateButton(rootRt, "BtnHi2", _loc != null ? _loc.Pick("HIGHLIGHT #2", "하이라이트 #2") : "HIGHLIGHT #2",
                new Color(0.08f, 0.22f, 0.34f, 0.84f),
                new Vector2(0.08f, 0f), new Vector2(0.08f, 0f), new Vector2(284f, 10f), new Vector2(390f, 36f), 11)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(1));

            UiTheme.CreateButton(rootRt, "BtnExport", _loc != null ? _loc.Pick("EXPORT PNG", "PNG 저장") : "EXPORT PNG",
                new Color(0.04f, 0.09f, 0.16f, 0.80f),
                new Vector2(0.92f, 0f), new Vector2(0.92f, 0f), new Vector2(-206f, 10f), new Vector2(-94f, 36f), 11)
                .onClick.AddListener(() => ExportClicked?.Invoke());

            UiTheme.CreateButton(rootRt, "BtnExit", _loc != null ? _loc.Pick("EXIT", "나가기") : "EXIT",
                new Color(0.32f, 0.10f, 0.14f, 0.88f),
                new Vector2(0.92f, 0f), new Vector2(0.92f, 0f), new Vector2(-86f, 10f), new Vector2(0f, 36f), 11)
                .onClick.AddListener(() => ExitClicked?.Invoke());
        }

        public void SetVisible(bool visible) => Root.SetActive(visible);

        public void SetExportMessage(string msg)
        {
            if (_highlightStatus != null && !string.IsNullOrEmpty(msg))
                _highlightStatus.text = msg;
        }

        public void Refresh(SnapshotInterpolator interpolator, IReadOnlyList<ReplayHighlightWindow> highlights, float realDt = 1f / 60f)
        {
            if (interpolator?.Recording == null || !Root.activeSelf) return;

            _animTime += MathF.Max(0f, realDt);
            var rec = interpolator.Recording;
            float norm = rec.Duration > 1e-4f ? Mathf.Clamp01((interpolator.PlaybackTime - rec.StartTime) / rec.Duration) : 0f;
            _scrubber.SetValueWithoutNotify(norm);

            _playPauseLabel.text = interpolator.IsPlaying ? "PAUSE" : "PLAY";
            float effectivePitch = interpolator.CurrentEffectiveSpeed;
            _speedLabel.text = effectivePitch < 0.85f ? $"{effectivePitch:0.00}x SLOW" : $"{interpolator.PlaybackSpeed:0.##}x";
            _timeLabel.text = $"{interpolator.PlaybackTime - rec.StartTime:0.0}s / {rec.Duration:0.0}s";
            _highlightStatus.text = highlights != null && highlights.Count > 0
                ? $"REPLAY  ·  {rec.Frames.Count} FRAMES  ·  {highlights.Count} HIGHLIGHTS"
                : $"REPLAY  ·  {rec.Frames.Count} FRAMES";

            DrawOpticalRibbon(norm, rec, highlights);
            UiTheme.ApplyLocaleFont(_loc, _highlightStatus, _timeLabel, _playPauseLabel, _speedLabel);
        }

        private void DrawOpticalRibbon(float norm, ReplayRecording rec, IReadOnlyList<ReplayHighlightWindow> highlights)
        {
            _alphaGfx.ClearGeometry();
            _addGfx.ClearGeometry();

            float x0 = 1280f * 0.08f;
            float x1 = 1280f * 0.92f;
            float barW = x1 - x0;
            float barY = 720f - 52f;
            float wing = 38f;

            // Subtle bottom vignette strip
            _alphaGfx.AddGradientQuadV(0f, 720f - 105f, 1280f, 105f,
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0f),
                ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.82f));

            // Hairline rail + tapered wings
            _alphaGfx.AddGradientQuadH(x0 - wing, barY, wing, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f), ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.40f));
            _alphaGfx.AddLine(x0, barY, x1, barY, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.35f));
            _alphaGfx.AddGradientQuadH(x1, barY, wing, 1.2f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.40f), ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f));

            // Slow-mo highlight windows along the rail
            if (highlights != null && rec.Duration > 1e-4f)
            {
                for (int i = 0; i < highlights.Count; i++)
                {
                    var h = highlights[i];
                    float u0 = Mathf.Clamp01((h.ClipStart - rec.StartTime) / rec.Duration);
                    float u1 = Mathf.Clamp01((h.ClipEnd - rec.StartTime) / rec.Duration);
                    float hx0 = x0 + u0 * barW;
                    float hx1 = Mathf.Max(hx0 + 4f, x0 + u1 * barW);
                    _addGfx.AddQuad(hx0, barY - 2.5f, hx1 - hx0, 5f, ThemeTokens.WithAlpha(ThemeTokens.WarningBright, 0.38f));
                }
            }

            // Optical undulating sine ribbon up to current playhead
            float fillW = barW * norm;
            const int segs = 64;
            if (fillW > 2f)
            {
                Vector2 prev = new Vector2(x0, barY);
                for (int i = 1; i <= segs; i++)
                {
                    float u = i / (float)segs;
                    float dist = u * fillW;
                    float taper = Mathf.Clamp01(dist / 24f);
                    float dy = taper * (MathF.Sin(dist * 0.048f - _animTime * 4.8f) * 0.85f + MathF.Sin(dist * 0.105f - _animTime * 7.8f) * 0.32f);
                    Vector2 cur = new Vector2(x0 + dist, barY + dy);
                    _addGfx.AddLine(prev.x, prev.y, cur.x, cur.y, 4.2f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.34f));
                    _addGfx.AddLine(prev.x, prev.y, cur.x, cur.y, 1.5f, ThemeTokens.IceWhite);
                    prev = cur;
                }

                // Starburst optical playhead flare
                _addGfx.AddSoftRadial(prev.x, prev.y, 15f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.72f), 16);
                _addGfx.AddLine(prev.x - 14f, prev.y, prev.x + 14f, prev.y, 1.6f, ThemeTokens.IceWhite);
                _addGfx.AddLine(prev.x, prev.y - 11f, prev.x, prev.y + 11f, 1.6f, ThemeTokens.IceWhite);
            }

            _alphaGfx.Commit();
            _addGfx.Commit();
        }
    }
}
