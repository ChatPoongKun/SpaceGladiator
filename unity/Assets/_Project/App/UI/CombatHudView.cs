using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>
    /// Full procedural Vector UI HUD matching src/ui/hud.lua, hud_weapons.lua, fever_bar.lua,
    /// wave_banner.lua, warp_hud.lua, and boss_hud.lua on a 1280x720 virtual canvas.
    /// Uses separate Alpha + Additive VectorCanvasGraphic layers plus SG_ShieldArcCloud shader.
    /// </summary>
    public sealed class CombatHudView
    {
        private const float CockpitCx = 640f;
        private const float CockpitCy = 720f - 108f; // 612
        private const float CockpitRadius = 86f;
        private const float ShieldRadius = 72f;
        private const float ArmorRadius = 62f;
        private const float HullRadius = 50f;
        private const float FeverWidth = 248f;
        private const float FeverY = 14f;

        public GameObject Root { get; }
        public GameObject PauseOverlay { get; }
        public GameObject StageSummaryOverlay { get; }
        public GameObject GameOverOverlay { get; }

        private readonly VectorCanvasGraphic _alphaGfx;
        private readonly VectorCanvasGraphic _addGfx;
        private readonly RawImage _shieldCloudImg;
        private readonly Material _shieldCloudMat;

        private readonly Text _capValueText;
        private readonly Text _speedText;
        private readonly Text _feverScoreText;
        private readonly Text _feverLabelText;
        private readonly Text _bossNameText;
        private readonly Text _bossStateText;
        private readonly Text[] _bossPartTexts = new Text[4];
        private readonly Text _waveBannerText;
        private readonly Text _warpTitleText;
        private readonly Text _warpSubText;
        private readonly List<WeaponGaugeEntry> _primaryGauges = new List<WeaponGaugeEntry>(4);
        private readonly List<WeaponGaugeEntry> _secondaryGauges = new List<WeaponGaugeEntry>(4);
        private readonly Text _stageSummaryTitle;
        private readonly Text _stageSummaryBody;
        private readonly Text _gameOverSummary;
        private readonly LocalizationService _loc;

        private float _hudAlpha = 0.80f;
        private float _bossTrailRatio = 1.0f;
        private float _bossAlpha = 0.94f;
        private string _lastBossId;
        private int _lastWaveNumber;
        private float _waveBannerTimer;
        private const float WaveBannerDuration = 2.025f;

        private static readonly int ShaderTimeProp = Shader.PropertyToID("_TimeSec");
        private static readonly int ShaderColorProp = Shader.PropertyToID("_Color");
        private static readonly int ShaderLitEndProp = Shader.PropertyToID("_LitEnd");

        public event Action ResumeClicked;
        public event Action RestartClicked;
        public event Action ArmoryClicked;
        public event Action InRunInventoryClicked;
        public event Action StageSummaryContinueClicked;
        public event Action WatchReplayClicked;
        public event Action ReturnTitleClicked;

        public CombatHudView(Transform canvasRoot, LocalizationService loc = null)
        {
            _loc = loc;
            var rootRt = UiTheme.CreatePanel(canvasRoot, "CombatHudRoot", Color.clear, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            Root = rootRt.gameObject;

            // Full-canvas Vector layers (Alpha behind Additive)
            _alphaGfx = CreateVectorLayer(rootRt, "HudVectorAlpha", additive: false);
            _addGfx = CreateVectorLayer(rootRt, "HudVectorAdditive", additive: true);
            _alphaGfx.VirtualSizeOverride = new Vector2(1280f, 720f);
            _addGfx.VirtualSizeOverride = new Vector2(1280f, 720f);

            // Live FBM Shield Arc Cloud shader quad centered over top shield arc
            Shader cloudShader = Shader.Find("SpaceGladiator/ShieldArcCloud");
            if (cloudShader != null)
            {
                _shieldCloudMat = new Material(cloudShader);
                _shieldCloudMat.SetFloat(Shader.PropertyToID("_Center"), 0.5f);
                _shieldCloudMat.SetFloat(Shader.PropertyToID("_HalfWidth"), 0.42f);
                _shieldCloudMat.SetFloat(Shader.PropertyToID("_LitStart"), 0.04f);
                _shieldCloudMat.SetFloat(Shader.PropertyToID("_EndFeather"), 0.08f);
                _shieldCloudMat.SetFloat(Shader.PropertyToID("_ArcLenPx"), 220f);
                _shieldCloudMat.SetFloat(Shader.PropertyToID("_RadSpanPx"), 26f);
                _shieldCloudMat.SetFloat(Shader.PropertyToID("_BarV"), 0.48f);

                var cloudGo = new GameObject("ShieldArcCloud", typeof(RectTransform), typeof(CanvasRenderer), typeof(RawImage));
                cloudGo.transform.SetParent(rootRt, false);
                var cloudRt = cloudGo.GetComponent<RectTransform>();
                cloudRt.anchorMin = new Vector2(0.5f, 0.5f);
                cloudRt.anchorMax = new Vector2(0.5f, 0.5f);
                Vector2 localCenter = _alphaGfx.ToLocal(CockpitCx, CockpitCy - ShieldRadius * 0.88f);
                cloudRt.anchoredPosition = localCenter;
                cloudRt.sizeDelta = new Vector2(126f, 22f);

                _shieldCloudImg = cloudGo.GetComponent<RawImage>();
                _shieldCloudImg.texture = Texture2D.whiteTexture;
                _shieldCloudImg.material = _shieldCloudMat;
                _shieldCloudImg.raycastTarget = false;
            }

            // Sharp crisp UI Text labels anchored at exact virtual positions
            _capValueText = CreateAnchoredText(rootRt, "CapacitorValue", "420", 12, ThemeTokens.WarningBright, CockpitCx, CockpitCy, 76f, 22f, TextAnchor.MiddleCenter);
            _speedText = CreateAnchoredText(rootRt, "SpeedValue", "0\nKM/S", 11, ThemeTokens.TextPrimary, CockpitCx, CockpitCy + 58f, 76f, 34f, TextAnchor.MiddleCenter);
            _speedText.lineSpacing = 0.85f;

            _feverScoreText = CreateAnchoredText(rootRt, "FeverScore", "", 11, ThemeTokens.WithAlpha(ThemeTokens.IdleText, 0.72f), 192f, 20f, 340f, 20f, TextAnchor.MiddleLeft);
            _feverLabelText = CreateAnchoredText(rootRt, "FeverLabel", "", 10, ThemeTokens.WarningBright, 640f, FeverY + 14f, 260f, 16f, TextAnchor.MiddleCenter);

            _bossNameText = CreateAnchoredText(rootRt, "BossName", "", 13, ThemeTokens.IceWhite, 520f, 26f, 240f, 20f, TextAnchor.MiddleLeft);
            _bossStateText = CreateAnchoredText(rootRt, "BossState", "", 11, ThemeTokens.WarningBright, 760f, 26f, 240f, 20f, TextAnchor.MiddleRight);
            for (int i = 0; i < 4; i++)
            {
                _bossPartTexts[i] = CreateAnchoredText(rootRt, $"BossPart_{i}", "", 10, ThemeTokens.IceWhite, 640f, 70f, 114f, 18f, TextAnchor.MiddleCenter);
                _bossPartTexts[i].gameObject.SetActive(false);
            }

            _waveBannerText = CreateAnchoredText(rootRt, "WaveBannerText", "", 16, ThemeTokens.IceWhite, 640f, 132f, 340f, 28f, TextAnchor.MiddleCenter);
            _waveBannerText.gameObject.SetActive(false);
            _warpTitleText = CreateAnchoredText(rootRt, "WarpTitle", "", 15, ThemeTokens.IceWhite, 640f, 64f, 440f, 24f, TextAnchor.MiddleCenter);
            _warpSubText = CreateAnchoredText(rootRt, "WarpSub", "", 12, ThemeTokens.IceBright, 640f, 86f, 440f, 20f, TextAnchor.MiddleCenter);

            PauseOverlay = BuildPauseOverlay(rootRt);
            StageSummaryOverlay = BuildStageSummaryOverlay(rootRt, out _stageSummaryTitle, out _stageSummaryBody);
            GameOverOverlay = BuildGameOverOverlay(rootRt, out _gameOverSummary);
        }

        public void SetVisible(bool visible, GameScreenState state)
        {
            Root.SetActive(visible);
            PauseOverlay.SetActive(visible && state == GameScreenState.Paused);
            StageSummaryOverlay.SetActive(visible && state == GameScreenState.StageSummary);
            GameOverOverlay.SetActive(visible && state == GameScreenState.GameOver);
        }

        public void ResetVisualState()
        {
            _hudAlpha = 0.80f;
            _bossTrailRatio = 1.0f;
            _bossAlpha = 0.94f;
            _lastBossId = null;
            _lastWaveNumber = 0;
            _waveBannerTimer = 0f;
        }

        public void Refresh(IRenderStateProvider state, float realDt = 1f / 60f)
        {
            if (state?.Ship == null || !Root.activeSelf) return;

            _alphaGfx.ClearGeometry();
            _addGfx.ClearGeometry();

            UpdateProximityAlpha(state, realDt);
            RenderCockpitHud(state, realDt);
            RenderWeaponRings(state);
            RenderFeverBar(state);
            RenderWaveBanner(state, realDt);
            RenderWarpHud(state);
            RenderBossHud(state, realDt);
            RenderReticle(state);
            RefreshModalSummaries(state);

            _alphaGfx.Commit();
            _addGfx.Commit();
        }

        private void UpdateProximityAlpha(IRenderStateProvider state, float dt)
        {
            Vector2 shipScreen = WorldToVirtual(state, state.Ship.Position);
            float minDist = Vector2.Distance(shipScreen, new Vector2(CockpitCx, CockpitCy));

            if (state.Enemies != null)
            {
                var items = state.Enemies.Items;
                for (int i = 0; i < items.Count; i++)
                {
                    if (items[i].Dead) continue;
                    float d = Vector2.Distance(WorldToVirtual(state, items[i].Position), new Vector2(CockpitCx, CockpitCy));
                    if (d < minDist) minDist = d;
                }
            }

            float inner = CockpitRadius + 18f;
            float outer = CockpitRadius + 96f;
            float t = Mathf.InverseLerp(inner, outer, minDist);
            float targetAlpha = Mathf.Lerp(0.10f, 0.80f, t);
            _hudAlpha = ThemeTokens.ExpLerp(_hudAlpha, targetAlpha, 12f, dt);
        }

        private void RenderCockpitHud(IRenderStateProvider state, float dt)
        {
            ShipState s = state.Ship;
            float a = _hudAlpha;
            float t = state.ElapsedTime;

            // Glass dark vignette behind cockpit dial
            _alphaGfx.AddFilledCircle(CockpitCx, CockpitCy, 90f, 36, new Color(0.012f, 0.024f, 0.045f, 0.62f * a));

            // Outer dotted ring (R=84) + thin top arc (R=80)
            int dotCount = 64;
            for (int i = 0; i < dotCount; i++)
            {
                float ang = i * (MathF.PI * 2f / dotCount);
                float dx = CockpitCx + MathF.Cos(ang) * 84f;
                float dy = CockpitCy + MathF.Sin(ang) * 84f;
                _alphaGfx.AddFilledCircle(dx, dy, 1.0f, 6, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.28f * a));
            }
            _alphaGfx.AddArc(CockpitCx, CockpitCy, 80f, -MathF.PI * 0.94f, -MathF.PI * 0.06f, 1.2f, 36, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.35f * a));

            // Upper arcs: Screen Y points DOWN so top semi-circle spans -pi (left) -> -pi/2 (top) -> 0 (right)
            float shieldFrac = s.MaxShield > 0f ? Mathf.Clamp01(s.Shield / s.MaxShield) : 0f;
            float armorFrac = s.MaxArmor > 0f ? Mathf.Clamp01(s.Armor / s.MaxArmor) : 0f;

            // Shield arc (outermost R=72, cyan glow)
            DrawSegmentedArc(_alphaGfx, _addGfx, CockpitCx, CockpitCy, ShieldRadius, 5.0f, s.MaxShield, shieldFrac,
                new Color(0.43f, 0.87f, 0.95f, 1f), a, maxSegs: 10, gapDeg: 3.5f);

            if (_shieldCloudMat != null && _shieldCloudImg != null)
            {
                _shieldCloudImg.enabled = s.MaxShield > 0f && shieldFrac > 0.01f;
                _shieldCloudMat.SetFloat(ShaderTimeProp, t);
                _shieldCloudMat.SetFloat(ShaderLitEndProp, Mathf.Clamp(shieldFrac, 0.02f, 0.98f));
                _shieldCloudMat.SetColor(ShaderColorProp, new Color(0.43f, 0.87f, 0.95f, 0.44f * a));
            }

            // Armor arc (middle R=62, sand gold)
            DrawSegmentedArc(_alphaGfx, _addGfx, CockpitCx, CockpitCy, ArmorRadius, 5.0f, s.MaxArmor, armorFrac,
                new Color(0.91f, 0.83f, 0.64f, 1f), a, maxSegs: 10, gapDeg: 3.5f);

            // Hull segments (inner R=50, thick coral segments)
            int hullMax = Math.Max(1, s.MaxHull);
            float hullGap = 9f * Mathf.Deg2Rad;
            float totalSpan = MathF.PI * 0.86f;
            float aStart = -MathF.PI * 0.93f;
            float segSpan = (totalSpan - hullGap * (hullMax - 1)) / hullMax;
            Color hullCol = new Color(0.95f, 0.54f, 0.43f, 1f);
            for (int h = 0; h < hullMax; h++)
            {
                float c0 = aStart + h * (segSpan + hullGap);
                float c1 = c0 + segSpan;
                bool lit = h < s.Hull;
                _alphaGfx.AddArc(CockpitCx, CockpitCy, HullRadius, c0, c1, 7.0f, 8,
                    ThemeTokens.WithAlpha(hullCol, (lit ? 0.86f : 0.16f) * a));
                if (lit)
                {
                    _addGfx.AddArc(CockpitCx, CockpitCy, HullRadius, c0, c1, 11.0f, 8,
                        ThemeTokens.WithAlpha(hullCol, 0.24f * a));
                }
            }

            // Bottom velocity tick scale (25 ticks along bottom semi-circle +pi*0.18 .. +pi*0.82)
            float spd = s.Speed;
            float maxSpd = MathF.Max(100f, s.MaxSpeed);
            float spdFrac = Mathf.Clamp01(spd / maxSpd);
            const int tickCount = 25;
            for (int i = 0; i < tickCount; i++)
            {
                float u = i / (float)(tickCount - 1);
                float ang = Mathf.Lerp(MathF.PI * 0.82f, MathF.PI * 0.18f, u);
                bool major = (i % 6) == 0;
                bool lit = u <= spdFrac + 0.01f;
                float rOut = 79f;
                float rIn = rOut - (major ? 6.5f : 3.8f);
                Color tc = lit
                    ? (s.Boosting ? ThemeTokens.IceWhite : ThemeTokens.IceGlow)
                    : ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.26f);
                _alphaGfx.AddLine(
                    CockpitCx + MathF.Cos(ang) * rIn, CockpitCy + MathF.Sin(ang) * rIn,
                    CockpitCx + MathF.Cos(ang) * rOut, CockpitCy + MathF.Sin(ang) * rOut,
                    major ? 1.8f : 1.1f, ThemeTokens.WithAlpha(tc, tc.a * a));
            }
            _speedText.color = ThemeTokens.WithAlpha(ThemeTokens.TextPrimary, a);
            _speedText.text = $"{Mathf.RoundToInt(spd)}\nKM/S";

            // Center 24 x 3 Capacitor Dot Matrix
            float batMax = MathF.Max(1f, s.MaxBattery);
            float batFrac = Mathf.Clamp01(s.Battery / batMax);
            const int cols = 24;
            float[] rowRadii = { 21f, 27f, 33f };
            float[] dotRadii = { 1.3f, 1.6f, 1.9f };
            bool od = s.OverdriveActive || s.OverdriveExhausted;
            Color capColor = od ? ThemeTokens.DangerBright : ThemeTokens.WarningBright;

            _addGfx.AddSoftRadial(CockpitCx, CockpitCy, 42f, ThemeTokens.WithAlpha(capColor, 0.18f * a * MathF.Max(0.25f, batFrac)), 24);
            for (int col = 0; col < cols; col++)
            {
                float angle = -MathF.PI * 0.5f + ((col + 0.5f) / cols) * MathF.PI * 2f;
                bool lit = (col / (float)cols) < batFrac;
                float cs = MathF.Cos(angle);
                float sn = MathF.Sin(angle);
                for (int row = 0; row < 3; row++)
                {
                    float px = CockpitCx + cs * rowRadii[row];
                    float py = CockpitCy + sn * rowRadii[row];
                    Color c = lit
                        ? ThemeTokens.WithAlpha(capColor, 0.92f * a)
                        : ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.14f * a);
                    _alphaGfx.AddFilledCircle(px, py, dotRadii[row], 6, c);
                }
            }
            _capValueText.color = ThemeTokens.WithAlpha(capColor, a);
            _capValueText.text = s.OverdriveActive ? "OVR" : $"{Mathf.RoundToInt(s.Battery)}";
        }

        private void RenderWeaponRings(IRenderStateProvider state)
        {
            if (state.Turret == null) return;
            float a = _hudAlpha;
            TurretState t = state.Turret;
            var world = state as SimulationWorld;
            var pri = world?.ComputedBuild?.PrimaryWeaponModules;
            var sec = world?.ComputedBuild?.SecondaryWeaponModules;

            t.CollectWeaponGauges(pri, sec, state.Companions, _primaryGauges, _secondaryGauges);

            float halfGap = 6f * Mathf.Deg2Rad;
            Color priCol = new Color(0.28f, 0.88f, 1.00f, 0.88f * a);
            Color secCol = new Color(1.00f, 0.72f, 0.24f, 0.88f * a);

            // Fallback classic outer rings when no weapon meets threshold / standalone mode
            if (_primaryGauges.Count == 0 && _secondaryGauges.Count == 0)
            {
                float leftStart = MathF.PI * 0.5f + halfGap;
                float leftEnd = MathF.PI * 1.5f - halfGap;
                _alphaGfx.AddArc(CockpitCx, CockpitCy, 91f, leftStart, leftEnd, 3.8f, 20, ThemeTokens.WithAlpha(priCol, 0.15f * a));
                _addGfx.AddArc(CockpitCx, CockpitCy, 91f, leftStart, leftEnd, 3.8f, 20, ThemeTokens.WithAlpha(priCol, 0.45f * a));
                float rightStart = -MathF.PI * 0.5f + halfGap;
                float rightEnd = MathF.PI * 0.5f - halfGap;
                float secFrac = t.ActiveChargeRatio > 0.01f ? Mathf.Clamp01(t.ActiveChargeRatio) : 1f;
                _alphaGfx.AddArc(CockpitCx, CockpitCy, 91f, rightStart, rightEnd, 3.8f, 20, ThemeTokens.WithAlpha(secCol, 0.15f * a));
                _addGfx.AddArc(CockpitCx, CockpitCy, 91f, rightStart, Mathf.Lerp(rightStart, rightEnd, secFrac), 3.8f, 20, ThemeTokens.WithAlpha(secCol, 0.65f * a));
                return;
            }

            DrawGaugeSide(_primaryGauges, MathF.PI * 0.5f + halfGap, MathF.PI * 1.5f - halfGap, priCol, a);
            DrawGaugeSide(_secondaryGauges, -MathF.PI * 0.5f + halfGap, MathF.PI * 0.5f - halfGap, secCol, a);
        }

        private void DrawGaugeSide(List<WeaponGaugeEntry> gauges, float a0, float a1, Color col, float a)
        {
            for (int i = 0; i < gauges.Count; i++)
            {
                var g = gauges[i];
                float r = 91f + i * 7.0f;
                if (g.IsCharges && g.MaxCharges > 0)
                {
                    float gap = 4f * Mathf.Deg2Rad;
                    float segSpan = ((a1 - a0) - gap * (g.MaxCharges - 1)) / g.MaxCharges;
                    for (int c = 0; c < g.MaxCharges; c++)
                    {
                        float s0 = a0 + c * (segSpan + gap);
                        float s1 = s0 + segSpan;
                        bool filled = c < g.Charges;
                        _alphaGfx.AddArc(CockpitCx, CockpitCy, r, s0, s1, 4.0f, 8, ThemeTokens.WithAlpha(col, (filled ? 0.85f : 0.16f) * a));
                        if (filled)
                        {
                            _addGfx.AddArc(CockpitCx, CockpitCy, r, s0, s1, 4.0f, 8, ThemeTokens.WithAlpha(col, 0.72f * a));
                        }
                        else if (c == g.Charges && g.Progress > 0.01f)
                        {
                            _addGfx.AddArc(CockpitCx, CockpitCy, r, s0, Mathf.Lerp(s0, s1, g.Progress), 3.6f, 8, ThemeTokens.WithAlpha(col, 0.45f * a));
                        }
                    }
                }
                else
                {
                    _alphaGfx.AddArc(CockpitCx, CockpitCy, r, a0, a1, 4.0f, 20, ThemeTokens.WithAlpha(col, 0.16f * a));
                    if (g.Progress > 0.01f)
                    {
                        _addGfx.AddArc(CockpitCx, CockpitCy, r, a0, Mathf.Lerp(a0, a1, g.Progress), 4.0f, 20, ThemeTokens.WithAlpha(col, (g.Ready ? 0.92f : 0.65f) * a));
                    }
                }
            }
        }

        private void RenderReticle(IRenderStateProvider state)
        {
            if (PauseOverlay.activeSelf || StageSummaryOverlay.activeSelf || GameOverOverlay.activeSelf) return;
            Mouse m = Mouse.current;
            if (m == null || Screen.width <= 0 || Screen.height <= 0) return;
            Vector2 mp = m.position.ReadValue();
            float vx = (mp.x / Screen.width) * 1280f;
            float vy = (1f - mp.y / Screen.height) * 720f;
            bool firing = m.leftButton.isPressed || m.rightButton.isPressed;
            Color rc = firing ? ThemeTokens.WarningBright : ThemeTokens.IceBright;
            const float gap = 5f, arm = 11f;
            _addGfx.AddLine(vx - arm, vy, vx - gap, vy, 1.4f, rc);
            _addGfx.AddLine(vx + gap, vy, vx + arm, vy, 1.4f, rc);
            _addGfx.AddLine(vx, vy - arm, vx, vy - gap, 1.4f, rc);
            _addGfx.AddLine(vx, vy + gap, vx, vy + arm, 1.4f, rc);
            _addGfx.AddFilledCircle(vx, vy, 1.4f, 6, ThemeTokens.IceWhite);
        }

        private void RenderFeverBar(IRenderStateProvider state)
        {
            GladiatorScoreSystem g = state.Gladiator;
            if (g == null) return;

            float xLeft = 640f - FeverWidth * 0.5f;
            float fillFrac = g.FeverActive
                ? Mathf.Clamp01(g.FeverDuration / GladiatorScoreSystem.FeverMinDuration)
                : (g.FeverCooldown > 0f
                    ? 1f - Mathf.Clamp01(g.FeverCooldown / GladiatorScoreSystem.FeverCooldownDuration)
                    : Mathf.Clamp01(g.FeverPoints / (float)GladiatorScoreSystem.FeverThreshold));

            Color lineCol = g.FeverActive ? ThemeTokens.WarningBright : (g.FeverCooldown > 0f ? ThemeTokens.IdleText : ThemeTokens.IceGlow);
            Color coreCol = g.FeverActive ? ThemeTokens.WarningText : ThemeTokens.IceWhite;

            // Glacier ice-blue hairline rails + left/right feathered wings
            _alphaGfx.AddGradientQuadH(xLeft - 20f, FeverY, 20f, 1.5f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f), ThemeTokens.WithAlpha(lineCol, 0.65f));
            _alphaGfx.AddLine(xLeft, FeverY, xLeft + FeverWidth, FeverY, 1.5f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.45f));
            _alphaGfx.AddGradientQuadH(xLeft + FeverWidth, FeverY, 20f, 1.5f, ThemeTokens.WithAlpha(lineCol, 0.65f), ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0f));

            if (fillFrac > 0.01f)
            {
                float fw = FeverWidth * fillFrac;
                Vector2 tip = _addGfx.AddMultiBandWaveRibbon(xLeft, FeverY, fw, 6.5f, state.ElapsedTime, lineCol, 0.36f, 32);
                _addGfx.AddMultiBandWaveRibbon(xLeft, FeverY, fw, 2.5f, state.ElapsedTime, lineCol, 0.72f, 32);
                _addGfx.AddMultiBandWaveRibbon(xLeft, FeverY, fw, 1.0f, state.ElapsedTime, coreCol, 0.96f, 32);
                _addGfx.AddAnamorphicFlare(tip.x, tip.y, 13f, 6f, 0.62f, 4f, 2.4f, 0.92f, 22f, 2.5f, 0.45f, 2.2f, 10f, 0.62f, lineCol);
            }

            // Minimalist anchor pips echoing love_02_combat.png
            _alphaGfx.AddFilledCircle(xLeft, FeverY, 1.3f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.78f));
            _alphaGfx.AddFilledCircle(xLeft + FeverWidth, FeverY, 1.3f, 8, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.78f));

            bool showBoss = state.Bosses != null && state.Bosses.HasActiveBoss;
            if (showBoss)
            {
                _feverScoreText.text = "";
                _feverLabelText.text = "";
            }
            else
            {
                int stageNum = state.Stage?.Number ?? 1;
                int waveCur = state.Enemies?.CurrentWave ?? 1;
                int waveMax = state.Stage?.TotalWaves ?? 6;
                string stageFmt = _loc != null ? _loc.Pick("STAGE {0} · WAVE {1}/{2} · SCORE {3:N0}", "스테이지 {0} · 웨이브 {1}/{2} · 점수 {3:N0}") : "STAGE {0} · WAVE {1}/{2} · SCORE {3:N0}";
                _feverScoreText.text = string.Format(stageFmt, stageNum, waveCur, waveMax, g.CombatScore);
                _feverLabelText.text = g.FeverActive
                    ? "FEVER x2.0"
                    : (g.FeverCooldown > 0f ? $"COOLDOWN {g.FeverCooldown:0.0}s" : "");
            }
        }

        private void RenderWaveBanner(IRenderStateProvider state, float dt)
        {
            int curWave = state.Enemies?.CurrentWave ?? 0;
            if (curWave > 0 && curWave != _lastWaveNumber)
            {
                _lastWaveNumber = curWave;
                _waveBannerTimer = WaveBannerDuration;
            }
            if (_waveBannerTimer <= 0f)
            {
                _waveBannerText.gameObject.SetActive(false);
                return;
            }
            _waveBannerTimer = MathF.Max(0f, _waveBannerTimer - dt);

            float elapsed = WaveBannerDuration - _waveBannerTimer;
            float fade = elapsed > (WaveBannerDuration - 0.6f)
                ? 1f - Mathf.Clamp01((elapsed - (WaveBannerDuration - 0.6f)) / 0.6f)
                : Mathf.Clamp01(elapsed / 0.25f);

            float y = 132f;
            float trace = Mathf.Clamp01(elapsed / 0.90f);
            float halfW = 140f * trace;
            _addGfx.AddLine(640f - halfW, y - 16f, 640f + halfW, y - 16f, 1.5f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.72f * fade));
            _addGfx.AddLine(640f - halfW, y + 16f, 640f + halfW, y + 16f, 1.5f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.72f * fade));
            _addGfx.AddSoftRadial(640f - halfW, y, 14f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.65f * fade), 12);
            _addGfx.AddSoftRadial(640f + halfW, y, 14f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.65f * fade), 12);
            bool isBossWave = state.Stage != null && state.Stage.HasBossEncounter && curWave >= state.Stage.BossWave;
            _waveBannerText.gameObject.SetActive(true);
            _waveBannerText.text = isBossWave
                ? (_loc != null ? _loc.Pick("WARNING // BOSS DETECTED", "경고 // 보스 개체 접근") : "WARNING // BOSS")
                : (_loc != null ? _loc.Pick($"WAVE {curWave}", $"웨이브 {curWave}") : $"WAVE {curWave}");
            _waveBannerText.color = ThemeTokens.WithAlpha(isBossWave ? ThemeTokens.DangerBright : ThemeTokens.IceWhite, fade);
        }

        private void RenderWarpHud(IRenderStateProvider state)
        {
            StageTransitionState tr = state.Transition;
            bool show = tr != null && tr.GatesActive;
            _warpTitleText.gameObject.SetActive(show);
            _warpSubText.gameObject.SetActive(show);
            if (!show) return;

            const float w = 496f;
            const float h = 68f;
            float cx = 640f;
            float topY = 42f;
            float x0 = cx - w * 0.5f;
            float x1 = cx + w * 0.5f;
            float bInset = 36f;

            // Inverted trapezoid frosted dark plate
            Color cTop = ThemeTokens.WithAlpha(ThemeTokens.PlateLeft, 0.86f);
            Color cBot = ThemeTokens.WithAlpha(ThemeTokens.PlateDark, 0.90f);
            _alphaGfx.AddQuadColors(x0, topY, x1, topY, x1 - bInset, topY + h, x0 + bInset, topY + h, cTop, cTop, cBot, cBot);

            // 2-pass glowing glacier-ice perimeter outline
            Color rim = ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.88f);
            _addGfx.AddLine(x0, topY, x1, topY, 2.0f, rim);
            _addGfx.AddLine(x1, topY, x1 - bInset, topY + h, 1.8f, rim);
            _addGfx.AddLine(x1 - bInset, topY + h, x0 + bInset, topY + h, 1.8f, rim);
            _addGfx.AddLine(x0 + bInset, topY + h, x0, topY, 1.8f, rim);

            _warpTitleText.text = _loc != null ? _loc.Pick("SECTOR CLEARED · SELECT WARP GATE", "섹터 클리어 · 워프 게이트 선택") : "SECTOR CLEARED · SELECT WARP GATE";
            _warpSubText.text = _loc != null ? _loc.Pick("Fly through a highlighted boundary warp gate to proceed", "아레나 외곽의 워프 게이트로 비행해 다음 스테이지로 이동하세요") : "Fly through any boundary warp gate";
        }

        private void RenderBossHud(IRenderStateProvider state, float dt)
        {
            BossSystem bosses = state.Bosses;
            bool active = bosses != null && bosses.HasActiveBoss;
            _bossNameText.gameObject.SetActive(active);
            _bossStateText.gameObject.SetActive(active);
            if (!active)
            {
                _lastBossId = null;
                for (int i = 0; i < _bossPartTexts.Length; i++) _bossPartTexts[i]?.gameObject.SetActive(false);
                return;
            }

            BossHudState hud = bosses.Active.GetHudState();
            if (_lastBossId != hud.Id)
            {
                _lastBossId = hud.Id;
                _bossTrailRatio = hud.MaxHp > 0f ? Mathf.Clamp01(hud.Hp / hud.MaxHp) : 1f;
            }

            float targetRatio = hud.MaxHp > 0f ? Mathf.Clamp01(hud.Hp / hud.MaxHp) : 0f;
            _bossTrailRatio = targetRatio > _bossTrailRatio
                ? targetRatio
                : ThemeTokens.ExpLerp(_bossTrailRatio, targetRatio, 3.2f, dt);

            float shipScreenY = WorldToVirtual(state, state.Ship.Position).y;
            float targetAlpha = shipScreenY < 125f ? 0.32f : 0.94f;
            _bossAlpha = ThemeTokens.ExpLerp(_bossAlpha, targetAlpha, 10f, dt);

            const float barW = 480f;
            const float barH = 12f;
            float bx = 640f - barW * 0.5f;
            float by = 40f;
            Color acc = new Color(hud.R, hud.G, hud.B, 1f);

            // Track + trail + active fill + glossy top highlight matching love_03_boss_dreadnought.png
            _alphaGfx.AddQuad(bx - 2f, by - 2f, barW + 4f, barH + 4f, new Color(0.020f, 0.036f, 0.064f, 0.88f * _bossAlpha));
            if (_bossTrailRatio > targetRatio)
            {
                _alphaGfx.AddQuad(bx, by, barW * _bossTrailRatio, barH, new Color(1f, 0.90f, 0.68f, 0.45f * _bossAlpha));
            }
            if (targetRatio > 0.001f)
            {
                float fillW = Mathf.Max(3f, barW * targetRatio);
                _alphaGfx.AddQuad(bx, by, fillW, barH, ThemeTokens.WithAlpha(acc, 0.92f * _bossAlpha));
                _alphaGfx.AddQuad(bx, by, fillW, 3f, new Color(1f, 1f, 1f, 0.30f * _bossAlpha));
            }
            _addGfx.AddRectOutline(bx - 2f, by - 2f, barW + 4f, barH + 4f, 1.3f, ThemeTokens.WithAlpha(acc, 0.80f * _bossAlpha));

            // Phase notches (0.55 & 0.35 for Dreadnought)
            foreach (float notch in new[] { 0.35f, 0.55f })
            {
                float nx = bx + barW * notch;
                _alphaGfx.AddLine(nx, by - 2f, nx, by + barH + 2f, 1.4f, new Color(0.95f, 0.98f, 1.0f, 0.65f * _bossAlpha));
            }

            _bossNameText.rectTransform.anchoredPosition = new Vector2((bx + 120f) - 640f, 360f - (by - 12f));
            _bossNameText.color = new Color(0.96f, 0.98f, 1.0f, 0.96f * _bossAlpha);
            _bossNameText.text = hud.Name;

            _bossStateText.rectTransform.anchoredPosition = new Vector2((bx + barW - 120f) - 640f, 360f - (by - 12f));
            _bossStateText.color = ThemeTokens.WithAlpha(acc, 0.94f * _bossAlpha);
            _bossStateText.text = LocalizeBossState(hud.StateLabel);

            // Subsystem part chips strip beneath main bar WITH localized part names + [파괴]/[과부하] status
            int count = hud.Parts.Count;
            float chipW = count >= 4 ? 115f : 152f;
            float chipH = 20f;
            float gap = 6.6f;
            float startX = 640f - (count * chipW + Math.Max(0, count - 1) * gap) * 0.5f;
            float cy = by + barH + 7f;
            for (int i = 0; i < _bossPartTexts.Length; i++)
            {
                if (i >= count)
                {
                    _bossPartTexts[i]?.gameObject.SetActive(false);
                    continue;
                }
                BossPartInfo p = hud.Parts[i];
                float x = startX + i * (chipW + gap);
                bool broken = p.Destroyed;
                float pr = !broken && p.MaxHp > 0f ? Mathf.Clamp01(p.Hp / p.MaxHp) : 0f;
                _alphaGfx.AddQuad(x, cy, chipW, chipH, new Color(0.024f, 0.042f, 0.072f, (broken ? 0.42f : 0.84f) * _bossAlpha));
                if (pr > 0f)
                {
                    _alphaGfx.AddQuad(x + 1f, cy + chipH - 3.5f, Mathf.Max(2f, (chipW - 2f) * pr), 2.5f,
                        ThemeTokens.WithAlpha(acc, 0.80f * _bossAlpha));
                }
                _alphaGfx.AddRectOutline(x, cy, chipW, chipH, 1.1f, ThemeTokens.WithAlpha(broken ? ThemeTokens.Danger : acc, (broken ? 0.42f : 0.72f) * _bossAlpha));

                Text pt = _bossPartTexts[i];
                if (pt != null)
                {
                    pt.gameObject.SetActive(true);
                    pt.rectTransform.anchoredPosition = new Vector2((x + chipW * 0.5f) - 640f, 360f - (cy + chipH * 0.5f - 1f));
                    string partName = LocalizeBossPart(p.Id, p.Label);
                    string suffix = broken ? (_loc != null ? _loc.Pick(" [BRK]", " [파괴]") : " [BRK]") : "";
                    pt.text = $"{partName}{suffix}";
                    pt.color = broken
                        ? new Color(1.0f, 0.44f, 0.44f, 0.80f * _bossAlpha)
                        : new Color(0.92f, 0.96f, 1.0f, 0.92f * _bossAlpha);
                    if (_loc != null) UiTheme.ApplyLocaleFont(_loc, pt);
                }
            }
        }

        private void RefreshModalSummaries(IRenderStateProvider state)
        {
            if (StageSummaryOverlay.activeSelf && state.Gladiator?.LastSettlement != null)
            {
                var rep = state.Gladiator.LastSettlement;
                _stageSummaryTitle.text = _loc != null
                    ? string.Format(_loc.Pick("STAGE {0} CLEARED", "스테이지 {0} 클리어"), rep.StageNumber)
                    : $"STAGE {rep.StageNumber} CLEARED";
                _stageSummaryBody.text =
                    $"Reason: {rep.ClearReason}\n" +
                    $"Combat Score: {rep.CombatScore:N0}\n" +
                    $"Base Points: {rep.BasePoints}  |  Fever Bonus: +{rep.FeverBonus}\n" +
                    $"Accuracy Mult: x{rep.AccuracyMultiplier:0.00}  |  Stage Mult: x{rep.StageMultiplier:0.00}\n" +
                    $"Final Stage Points: {rep.FinalPoints:N0}";
            }

            if (GameOverOverlay.activeSelf)
            {
                int stageNum = state.Stage?.Number ?? 1;
                int score = state.Gladiator?.CombatScore ?? 0;
                _gameOverSummary.text = $"Stage {stageNum} Reached\nFinal Score: {score:N0}\nKills: {state.Enemies?.Kills ?? 0}";
            }
        }

        private void DrawSegmentedArc(
            VectorCanvasGraphic alphaGfx, VectorCanvasGraphic addGfx,
            float cx, float cy, float radius, float thickness,
            float maxVal, float frac, Color baseCol, float alpha, int maxSegs, float gapDeg)
        {
            if (maxVal <= 0f) return;
            float gapRad = gapDeg * Mathf.Deg2Rad;
            float span = MathF.PI * 0.88f;
            float startA = -MathF.PI * 0.94f;
            float cellSpan = (span - gapRad * (maxSegs - 1)) / maxSegs;
            float litTotal = frac * maxSegs;

            for (int i = 0; i < maxSegs; i++)
            {
                float a0 = startA + i * (cellSpan + gapRad);
                float a1 = a0 + cellSpan;
                alphaGfx.AddArc(cx, cy, radius, a0, a1, thickness, 6, ThemeTokens.WithAlpha(baseCol, 0.16f * alpha));

                float cellFill = Mathf.Clamp01(litTotal - i);
                if (cellFill > 0.01f)
                {
                    float fillEnd = a0 + (a1 - a0) * cellFill;
                    alphaGfx.AddArc(cx, cy, radius, a0, fillEnd, thickness, 6, ThemeTokens.WithAlpha(baseCol, 0.82f * alpha));
                    addGfx.AddArc(cx, cy, radius, a0, fillEnd, thickness * 1.9f, 6, ThemeTokens.WithAlpha(baseCol, 0.25f * alpha));
                }
            }
        }

        private static Vector2 WorldToVirtual(IRenderStateProvider state, Vec2 worldPos)
        {
            float sx = 640f + (worldPos.X - state.CameraCenter.X);
            float sy = 360f - (worldPos.Y - state.CameraCenter.Y);
            return new Vector2(sx, sy);
        }

        private string LocalizeBossPart(string id, string fallback)
        {
            if (_loc == null) return string.IsNullOrEmpty(fallback) ? id : fallback;
            return id switch
            {
                "port_rail" => _loc.Get("boss.dreadnought.part.port_rail", _loc.Pick("Port Rail", "좌현 레일포")),
                "starboard_mortar" => _loc.Get("boss.dreadnought.part.starboard_mortar", _loc.Pick("Stbd Mortar", "우현 공성포")),
                "dorsal_hangar" => _loc.Get("boss.dreadnought.part.dorsal_hangar", _loc.Pick("Hangar", "상부 격납고")),
                "ventral_aegis" => _loc.Get("boss.dreadnought.part.ventral_aegis", _loc.Pick("Aegis Gen", "전방 방벽기")),
                _ => string.IsNullOrEmpty(fallback) ? id : fallback
            };
        }

        private string LocalizeBossState(string stateLabel)
        {
            if (_loc == null) return stateLabel;
            if (string.IsNullOrEmpty(stateLabel)) return "";
            if (stateLabel.Contains("AEGIS") || stateLabel.Contains("PHASE 1")) return _loc.Pick("AEGIS ONLINE", "방벽 가동 중");
            if (stateLabel.Contains("PHASE 2")) return _loc.Pick("PHASE 2", "2페이즈");
            if (stateLabel.Contains("OVERDRIVE")) return _loc.Pick("OVERDRIVE", "과부하");
            return stateLabel;
        }

        private static VectorCanvasGraphic CreateVectorLayer(Transform parent, string name, bool additive)
        {
            var go = new GameObject(name, typeof(RectTransform), typeof(CanvasRenderer), typeof(VectorCanvasGraphic));
            go.transform.SetParent(parent, false);
            var rt = go.GetComponent<RectTransform>();
            rt.anchorMin = Vector2.zero;
            rt.anchorMax = Vector2.one;
            rt.offsetMin = Vector2.zero;
            rt.offsetMax = Vector2.zero;
            var vg = go.GetComponent<VectorCanvasGraphic>();
            vg.SetAdditive(additive);
            return vg;
        }

        private static Text CreateAnchoredText(Transform parent, string name, string content, int fontSize, Color col, float vx, float vy, float w, float h, TextAnchor align)
        {
            var txt = UiTheme.CreateText(parent, name, content, fontSize, col, align,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2((vx - 640f) - w * 0.5f, (360f - vy) - h * 0.5f),
                new Vector2((vx - 640f) + w * 0.5f, (360f - vy) + h * 0.5f));
            return txt;
        }

        private GameObject BuildPauseOverlay(Transform rootRt)
        {
            var overlay = UiTheme.CreatePanel(rootRt, "PauseOverlay", ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.84f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            var box = UiTheme.CreatePanel(overlay, "PauseBox", ThemeTokens.WithAlpha(ThemeTokens.PanelBg, 0.96f), new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-190f, -195f), new Vector2(190f, 195f));
            UiTheme.CreateText(box, "Title", _loc != null ? _loc.Get("menu.pause.title", "PAUSED") : "PAUSED", 26, ThemeTokens.IceWhite, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -58f), new Vector2(0f, -12f));
            UiTheme.CreateButton(box, "BtnResume", _loc != null ? _loc.Get("menu.pause.resume", "Resume (Esc)") : "Resume (Esc)", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 250f), new Vector2(0f, 294f))
                .onClick.AddListener(() => ResumeClicked?.Invoke());
            UiTheme.CreateButton(box, "BtnInv", _loc != null ? _loc.Pick("In-Run Chips / Loadout", "칩 소켓 / 장비 확인") : "Chips & Loadout", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 196f), new Vector2(0f, 240f))
                .onClick.AddListener(() => InRunInventoryClicked?.Invoke());
            UiTheme.CreateButton(box, "BtnArmory", _loc != null ? _loc.Get("menu.title.armory", "Armory") : "Armory", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 142f), new Vector2(0f, 186f))
                .onClick.AddListener(() => ArmoryClicked?.Invoke());
            UiTheme.CreateButton(box, "BtnRestart", "Restart Run", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 88f), new Vector2(0f, 132f))
                .onClick.AddListener(() => RestartClicked?.Invoke());
            UiTheme.CreateButton(box, "BtnTitle", _loc != null ? _loc.Get("menu.pause.quitToTitle", "Main Menu") : "Main Menu", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 34f), new Vector2(0f, 78f))
                .onClick.AddListener(() => ReturnTitleClicked?.Invoke());
            overlay.gameObject.SetActive(false);
            return overlay.gameObject;
        }

        private GameObject BuildStageSummaryOverlay(Transform rootRt, out Text titleTxt, out Text bodyTxt)
        {
            var overlay = UiTheme.CreatePanel(rootRt, "StageSummaryOverlay", ThemeTokens.WithAlpha(ThemeTokens.BgOverlay, 0.86f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            var box = UiTheme.CreatePanel(overlay, "SummaryBox", ThemeTokens.WithAlpha(ThemeTokens.PanelBg, 0.96f), new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-240f, -190f), new Vector2(240f, 190f));
            titleTxt = UiTheme.CreateText(box, "Title", "STAGE CLEARED", 24, ThemeTokens.IceBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(16f, -58f), new Vector2(-16f, -12f));
            bodyTxt = UiTheme.CreateText(box, "Body", "", 15, ThemeTokens.TextPrimary, TextAnchor.MiddleCenter,
                new Vector2(0.08f, 0.34f), new Vector2(0.92f, 0.82f), Vector2.zero, Vector2.zero);

            UiTheme.CreateButton(box, "BtnChips", _loc != null ? _loc.Pick("Socket Rigs / Inspect", "칩 소켓 장착") : "Socket Rigs", UiTheme.ButtonBg,
                new Vector2(0.10f, 0f), new Vector2(0.48f, 0f), new Vector2(0f, 28f), new Vector2(0f, 74f))
                .onClick.AddListener(() => InRunInventoryClicked?.Invoke());
            UiTheme.CreateButton(box, "BtnWarp", _loc != null ? _loc.Pick("Open Warp Gates", "워프 게이트 열기") : "Open Warp Gates", new Color(0.14f, 0.42f, 0.62f, 0.96f),
                new Vector2(0.52f, 0f), new Vector2(0.90f, 0f), new Vector2(0f, 28f), new Vector2(0f, 74f))
                .onClick.AddListener(() => StageSummaryContinueClicked?.Invoke());

            overlay.gameObject.SetActive(false);
            return overlay.gameObject;
        }

        private GameObject BuildGameOverOverlay(Transform rootRt, out Text summaryTxt)
        {
            var overlay = UiTheme.CreatePanel(rootRt, "GameOverOverlay", ThemeTokens.WithAlpha(ThemeTokens.DangerBg, 0.88f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            var box = UiTheme.CreatePanel(overlay, "GameOverBox", ThemeTokens.WithAlpha(ThemeTokens.PanelBg, 0.96f), new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-210f, -190f), new Vector2(210f, 190f));
            UiTheme.CreateText(box, "Title", _loc != null ? _loc.Get("gameOver.subtitle", "SHIP DESTROYED") : "SHIP DESTROYED", 26, ThemeTokens.DangerBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -64f), new Vector2(0f, -14f));
            summaryTxt = UiTheme.CreateText(box, "Summary", "", 16, ThemeTokens.TextPrimary, TextAnchor.MiddleCenter,
                new Vector2(0.08f, 0.5f), new Vector2(0.92f, 0.82f), Vector2.zero, Vector2.zero);
            UiTheme.CreateButton(box, "BtnRetry", "Launch Again", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 134f), new Vector2(0f, 178f))
                .onClick.AddListener(() => RestartClicked?.Invoke());
            UiTheme.CreateButton(box, "BtnReplay", "Watch Replay", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 80f), new Vector2(0f, 124f))
                .onClick.AddListener(() => WatchReplayClicked?.Invoke());
            UiTheme.CreateButton(box, "BtnTitle", "Main Menu", UiTheme.ButtonBg, new Vector2(0.12f, 0f), new Vector2(0.88f, 0f), new Vector2(0f, 26f), new Vector2(0f, 70f))
                .onClick.AddListener(() => ReturnTitleClicked?.Invoke());
            overlay.gameObject.SetActive(false);
            return overlay.gameObject;
        }
    }
}
