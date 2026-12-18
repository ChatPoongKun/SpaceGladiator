using System;
using System.Collections.Generic;
using SpaceGladiator.Replay;
using UnityEngine;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    public sealed class ReplayBarView
    {
        public GameObject Root { get; }

        private readonly Slider _scrubber;
        private readonly Text _playPauseLabel;
        private readonly Text _speedLabel;
        private readonly Text _timeLabel;
        private readonly Text _highlightStatus;

        public event Action PlayPauseClicked;
        public event Action SpeedCycleClicked;
        public event Action<float> SeekRequested;
        public event Action<int> HighlightJumpClicked;
        public event Action ExportClicked;
        public event Action ExitClicked;

        public ReplayBarView(Transform canvasRoot)
        {
            var rootRt = UiTheme.CreatePanel(canvasRoot, "ReplayBarRoot", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            var bar = UiTheme.CreatePanel(rootRt, "BottomReplayBar", UiTheme.PlateDark,
                new Vector2(0.06f, 0f), new Vector2(0.94f, 0f), new Vector2(0f, 16f), new Vector2(0f, 114f));

            _highlightStatus = UiTheme.CreateText(bar, "HighlightBanner", "REPLAY MODE", 13, UiTheme.GoldFever, TextAnchor.MiddleLeft,
                new Vector2(0f, 1f), new Vector2(0.55f, 1f), new Vector2(14f, -28f), new Vector2(0f, -4f));
            _timeLabel = UiTheme.CreateText(bar, "TimeLabel", "0.0s / 0.0s", 13, UiTheme.TextPrimary, TextAnchor.MiddleRight,
                new Vector2(0.55f, 1f), new Vector2(1f, 1f), new Vector2(0f, -28f), new Vector2(-14f, -4f));

            _scrubber = UiTheme.CreateSlider(bar, "Scrubber",
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(14f, -54f), new Vector2(-14f, -32f));
            _scrubber.onValueChanged.AddListener(val => SeekRequested?.Invoke(val));

            var playBtn = UiTheme.CreateButton(bar, "BtnPlayPause", "PAUSE", UiTheme.ButtonBg,
                new Vector2(0f, 0f), new Vector2(0f, 0f), new Vector2(14f, 10f), new Vector2(114f, 44f), 13);
            _playPauseLabel = playBtn.GetComponentInChildren<Text>();
            playBtn.onClick.AddListener(() => PlayPauseClicked?.Invoke());

            var spdBtn = UiTheme.CreateButton(bar, "BtnSpeed", "1.0x", UiTheme.ButtonBg,
                new Vector2(0f, 0f), new Vector2(0f, 0f), new Vector2(122f, 10f), new Vector2(198f, 44f), 13);
            _speedLabel = spdBtn.GetComponentInChildren<Text>();
            spdBtn.onClick.AddListener(() => SpeedCycleClicked?.Invoke());

            UiTheme.CreateButton(bar, "BtnHi1", "Peak #1", UiTheme.ButtonBg,
                new Vector2(0f, 0f), new Vector2(0f, 0f), new Vector2(210f, 10f), new Vector2(298f, 44f), 13)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(0));

            UiTheme.CreateButton(bar, "BtnHi2", "Peak #2", UiTheme.ButtonBg,
                new Vector2(0f, 0f), new Vector2(0f, 0f), new Vector2(304f, 10f), new Vector2(392f, 44f), 13)
                .onClick.AddListener(() => HighlightJumpClicked?.Invoke(1));

            UiTheme.CreateButton(bar, "BtnExport", "EXPORT PNG", UiTheme.ButtonBg,
                new Vector2(1f, 0f), new Vector2(1f, 0f), new Vector2(-246f, 10f), new Vector2(-126f, 44f), 13)
                .onClick.AddListener(() => ExportClicked?.Invoke());

            UiTheme.CreateButton(bar, "BtnExit", "EXIT", new Color(0.32f, 0.14f, 0.16f, 0.94f),
                new Vector2(1f, 0f), new Vector2(1f, 0f), new Vector2(-118f, 10f), new Vector2(-14f, 44f), 13)
                .onClick.AddListener(() => ExitClicked?.Invoke());
        }

        public void SetVisible(bool visible) => Root.SetActive(visible);

        public void SetExportMessage(string msg)
        {
            if (_highlightStatus != null && !string.IsNullOrEmpty(msg))
                _highlightStatus.text = msg;
        }

        public void Refresh(SnapshotInterpolator interpolator, IReadOnlyList<ReplayHighlightWindow> highlights)
        {
            if (interpolator?.Recording == null || !Root.activeSelf) return;

            var rec = interpolator.Recording;
            float norm = rec.Duration > 1e-4f ? Mathf.Clamp01((interpolator.PlaybackTime - rec.StartTime) / rec.Duration) : 0f;
            _scrubber.SetValueWithoutNotify(norm);
            _playPauseLabel.text = interpolator.IsPlaying ? "PAUSE" : "PLAY";
            _speedLabel.text = $"{interpolator.PlaybackSpeed:0.##}x";
            _timeLabel.text = $"{interpolator.PlaybackTime - rec.StartTime:0.0}s / {rec.Duration:0.0}s";
            _highlightStatus.text = highlights != null && highlights.Count > 0
                ? $"REPLAY ({rec.Frames.Count} frames, {highlights.Count} highlights)"
                : $"REPLAY ({rec.Frames.Count} frames)";
        }
    }
}
