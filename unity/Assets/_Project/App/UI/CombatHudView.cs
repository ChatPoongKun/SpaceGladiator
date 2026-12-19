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
    /// 1:1 optical & functional port of src/ui/hud.lua, hud_shaders.lua, hud_weapons.lua,
    /// fever_bar.lua, boss_hud.lua, wave_banner.lua, warp_hud.lua, stage_transition.lua overlays,
    /// gladiator.lua floating popups, and menu.lua rounded-glass modals on a 1280x720 virtual canvas.
    /// </summary>
    public sealed class CombatHudView
    {
        private const float CockpitCx = 640f;
        private const float CockpitCy = 720f - 108f; // 612
        private const float CockpitRadius = 86f;
        private const float BorderDotRadius = 84f;
        private const float BorderDotSpacing = 2.6f;
        private const float BorderArcRadius = 80f;
        private const float RingOuterRadius = 72f;
        private const float RingStep = 10f;
        private const float HullExtraStep = 2f;
        private const float RingThickness = 5.0f;
        private const float HullThickness = 7.0f;
        private const float CapHubRadius = 14f;
        private const float WeaponRingBase = 84f;
        private const float WeaponRingStep = 7.0f;
        private const float WeaponRingThick = 4.0f;
        private const float WeaponHalfGapDeg = 6f;
        private const float WeaponFlashDur = 0.36f;

        private const float FeverWidth = 248f;
        private const float FeverWingWidth = 20f;
        private const float FeverY = 18f;

        private const float WaveApproachDur = 0.20f;
        private const float WaveTraceDur = 0.725f;
        private const float WaveHoldDur = 0.50f;
        private const float WaveFadeDur = 0.60f;
        private const float WaveTotalDur = WaveApproachDur + WaveTraceDur + WaveHoldDur + WaveFadeDur;

        private const int MaxPopupPool = 16;

        public GameObject Root { get; }
        public GameObject PauseOverlay { get; }
        public GameObject StageSummaryOverlay { get; }
        public GameObject GameOverOverlay { get; }

        private readonly VectorCanvasGraphic _alphaGfx;
        private readonly VectorCanvasGraphic _addGfx;
        private readonly VectorCanvasGraphic _shieldCloudGfx;
        private readonly VectorCanvasGraphic _armorCloudGfx;
        private readonly VectorCanvasGraphic _hullSteelGfx;
        private readonly Material _shieldCloudMat;
        private readonly Material _armorCloudMat;
        private readonly Material _hullSteelMat;

        private readonly Text _capValueText;
        private readonly Text _speedValueText;
        private readonly Text _speedUnitText;
        private readonly Text _bossNameText;
        private readonly Text _bossStateText;
        private readonly Text[] _bossPartTexts = new Text[4];
        private readonly Text _bossWarnTagText;
        private readonly Text _bossWarnNameText;
        private readonly Text _bossWarnSubText;
        private readonly Text _warpHeaderLeft;
        private readonly Text _warpHeaderRight;
        private readonly Text _warpStageText;
        private readonly Text _warpProgressLabel;
        private readonly Text _warpSubLeft;
        private readonly Text _warpSubRight;
        private readonly Text _warpGatePrompt;
        private readonly Text _warpBossWarn;
        private readonly Text _clearBannerTitle;
        private readonly Text _clearBannerSub;
        private readonly Text[] _gateShortTexts = new Text[3];
        private readonly Text[] _gateTitleTexts = new Text[3];
        private readonly Text[] _gateSubTexts = new Text[3];
        private readonly Text[] _popupTexts = new Text[MaxPopupPool];
        private readonly Text _stageSummaryTitle;
        private readonly Text _stageSummaryBody;
        private readonly Text _gameOverSummary;
        private readonly LocalizationService _loc;

        private readonly List<WeaponGaugeEntry> _primaryGauges = new List<WeaponGaugeEntry>(4);
        private readonly List<WeaponGaugeEntry> _secondaryGauges = new List<WeaponGaugeEntry>(4);
        private readonly Dictionary<string, WeaponFlashState> _weaponStates = new Dictionary<string, WeaponFlashState>();
        private readonly List<(Vector2 a, Vector2 b, float d0, float d1)> _waveSegs = new List<(Vector2, Vector2, float, float)>(256);
        private readonly List<HullShatterBurst> _hullShatters = new List<HullShatterBurst>(4);

        private float _hudAlpha = 0.80f;
        private float _outerRadius = CockpitRadius;
        private float _animTime;

        // Vital animations
        private float? _prevShield;
        private float? _prevArmor;
        private int? _prevHull;
        private int? _prevMaxHull;
        private float _shieldRippleTimer;
        private float _shieldRippleOrigin = 1f;
        private float _shieldHitFlash;
        private bool _shieldRegenActive;
        private bool _shieldBoostRegen;
        private float _armorTrail;
        private float _armorTrailHold;
        private float _armorHitFlash;
        private bool _armorRegenActive;
        private int _shatterSeq;
        private float? _prevBattery;
        private float _batteryFlow;
        private readonly float[] _batteryAfterglow = new float[24];

        // Fever bar damped spring
        private float _feverDisplayFill;
        private float _feverFillVel;
        private float _feverPrevTarget;
        private float _feverSurgeEnergy;
        private float _feverSurgePos = 1.2f;
        private float _feverDisplayCd;
        private float _feverActiveMix;
        private float _feverWarnMix;

        // Boss HUD state
        private float _bossTrailRatio = 1.0f;
        private float _bossAlpha = 0.94f;
        private string _lastBossId;
        private float _bossIntroTimer;
        private const float BossIntroDuration = 2.2f;

        // Wave banner state
        private int _lastWaveNumber;
        private float _waveBannerElapsed;
        private bool _waveBannerActive;
        private string _waveBannerStr = "WAVE #1";
        private float _waveTotalW;
        private float _waveTotalLen;

        private struct WeaponFlashState
        {
            public float FlashTimer;
            public bool WasReady;
            public int PrevCharges;
            public int FlashSegment;
        }

        private sealed class HullShatterBurst
        {
            public float Age;
            public float MaxLife = 0.50f;
            public readonly List<Vector2[]> Cracks = new List<Vector2[]>(6);
            public readonly List<HullShard> Shards = new List<HullShard>(16);
        }

        private struct HullShard
        {
            public float X, Y, Vx, Vy, Rot, Vrot, WhiteMix, Life, Age;
            public Vector2[] Verts;
        }

        private static readonly Color Cyan = new Color(0.43f, 0.87f, 0.95f, 1f);
        private static readonly Color Dim = new Color(0.56f, 0.77f, 0.82f, 1f);
        private static readonly Color Amber = new Color(1.00f, 0.72f, 0.30f, 1f);
        private static readonly Color AmberCore = new Color(1.00f, 0.90f, 0.62f, 1f);
        private static readonly Color Crimson = new Color(1.00f, 0.22f, 0.20f, 1f);
        private static readonly Color CrimsonCore = new Color(1.00f, 0.72f, 0.68f, 1f);
        private static readonly Color ReserveCol = new Color(0.36f, 0.66f, 0.84f, 1f);
        private static readonly Color ReserveLockedFill = new Color(0.46f, 0.31f, 0.31f, 1f);
        private static readonly Color CapGlowCol = new Color(1.00f, 0.36f, 0.15f, 1f);
        private static readonly Color ArmorCol = new Color(0.91f, 0.83f, 0.64f, 1f);
        private static readonly Color HullCol = new Color(0.95f, 0.54f, 0.43f, 1f);
        private static readonly Color ArmorRegenGlow = new Color(1.00f, 0.86f, 0.44f, 1f);

        private static readonly int PropTimeSec = Shader.PropertyToID("_TimeSec");
        private static readonly int PropColor = Shader.PropertyToID("_Color");
        private static readonly int PropLitStart = Shader.PropertyToID("_LitStart");
        private static readonly int PropLitEnd = Shader.PropertyToID("_LitEnd");
        private static readonly int PropCenter = Shader.PropertyToID("_Center");
        private static readonly int PropHalfWidth = Shader.PropertyToID("_HalfWidth");
        private static readonly int PropArcLenPx = Shader.PropertyToID("_ArcLenPx");
        private static readonly int PropRadSpanPx = Shader.PropertyToID("_RadSpanPx");
        private static readonly int PropEndFeather = Shader.PropertyToID("_EndFeather");
        private static readonly int PropBarV = Shader.PropertyToID("_BarV");
        private static readonly int PropHalfT = Shader.PropertyToID("_HalfT");
        private static readonly int PropHeat = Shader.PropertyToID("_Heat");

        private static readonly float[] VignetteStopFracs = { 0f, 0.35f, 0.80f, 1.0f };
        private static readonly float[] VignetteStopAlphas = { 0.15f, 0.15f, 0.70f, 0.0f };
        private static readonly float[] CapRowRadii = { 21f, 27f, 33f };
        private static readonly float[] CapDotRadii = { 1.3f, 1.6f, 1.9f };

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

            _alphaGfx = CreateVectorLayer(rootRt, "HudVectorAlpha", additive: false);
            _addGfx = CreateVectorLayer(rootRt, "HudVectorAdditive", additive: true);
            _hullSteelGfx = CreateVectorLayer(rootRt, "HudHullSteel", additive: false);
            _shieldCloudGfx = CreateVectorLayer(rootRt, "HudShieldCloud", additive: true);
            _armorCloudGfx = CreateVectorLayer(rootRt, "HudArmorCloud", additive: true);

            Shader cloudShader = Shader.Find("SpaceGladiator/ShieldArcCloud");
            if (cloudShader != null)
            {
                _shieldCloudMat = new Material(cloudShader);
                _shieldCloudMat.SetFloat(PropEndFeather, 0.08f);
                _shieldCloudMat.SetFloat(PropBarV, 0.42f);
                _shieldCloudGfx.SetCustomMaterial(_shieldCloudMat);

                _armorCloudMat = new Material(cloudShader);
                _armorCloudMat.SetFloat(PropEndFeather, 0.08f);
                _armorCloudMat.SetFloat(PropBarV, 0.50f);
                _armorCloudGfx.SetCustomMaterial(_armorCloudMat);
            }

            Shader steelShader = Shader.Find("SpaceGladiator/HullSteel");
            if (steelShader != null)
            {
                _hullSteelMat = new Material(steelShader);
                _hullSteelMat.SetFloat(PropHalfT, HullThickness * 0.5f);
                _hullSteelMat.SetColor(PropColor, Color.white);
                _hullSteelGfx.SetCustomMaterial(_hullSteelMat);
            }

            // Sharp crisp UI Text labels anchored at exact virtual positions
            _capValueText = CreateAnchoredText(rootRt, "CapacitorValue", "420", 10, AmberCore, CockpitCx, CockpitCy, 28f, 16f, TextAnchor.MiddleCenter);
            _speedValueText = CreateAnchoredText(rootRt, "SpeedValue", "0", 15, new Color(0.90f, 0.98f, 1f, 1f), CockpitCx, CockpitCy + 51f, 80f, 22f, TextAnchor.MiddleCenter);
            _speedUnitText = CreateAnchoredText(rootRt, "SpeedUnit", UnitsFormatter.HudSpeedUnit, 7, Cyan, CockpitCx, CockpitCy + 64f, 72f, 12f, TextAnchor.MiddleCenter);

            _bossNameText = CreateAnchoredText(rootRt, "BossName", "", 13, ThemeTokens.IceWhite, 520f, 26f, 280f, 20f, TextAnchor.MiddleLeft);
            _bossStateText = CreateAnchoredText(rootRt, "BossState", "", 11, ThemeTokens.WarningBright, 760f, 26f, 240f, 20f, TextAnchor.MiddleRight);
            for (int i = 0; i < 4; i++)
            {
                _bossPartTexts[i] = CreateAnchoredText(rootRt, $"BossPart_{i}", "", 10, ThemeTokens.IceWhite, 640f, 70f, 124f, 18f, TextAnchor.MiddleCenter);
                _bossPartTexts[i].gameObject.SetActive(false);
            }
            _bossWarnTagText = CreateAnchoredText(rootRt, "BossWarnTag", "", 10, new Color(1f, 0.38f, 0.28f, 1f), 640f, 164f, 516f, 18f, TextAnchor.MiddleCenter);
            _bossWarnNameText = CreateAnchoredText(rootRt, "BossWarnName", "", 16, ThemeTokens.IceWhite, 640f, 184f, 516f, 24f, TextAnchor.MiddleCenter);
            _bossWarnSubText = CreateAnchoredText(rootRt, "BossWarnSub", "", 11, ThemeTokens.WarningBright, 640f, 205f, 516f, 18f, TextAnchor.MiddleCenter);
            _bossWarnTagText.gameObject.SetActive(false);
            _bossWarnNameText.gameObject.SetActive(false);
            _bossWarnSubText.gameObject.SetActive(false);

            // Warp Telemetry Visor labels
            _warpHeaderLeft = CreateAnchoredText(rootRt, "WarpHdrLeft", "HYPERDRIVE", 10, ThemeTokens.IceBright, 588f, 18f, 110f, 16f, TextAnchor.MiddleRight);
            _warpHeaderRight = CreateAnchoredText(rootRt, "WarpHdrRight", "VECTOR LOCK", 10, ThemeTokens.IceWhite, 692f, 18f, 110f, 16f, TextAnchor.MiddleLeft);
            _warpStageText = CreateAnchoredText(rootRt, "WarpStage", "STAGE 01", 15, ThemeTokens.IceWhite, 558f, 41f, 120f, 24f, TextAnchor.MiddleRight);
            _warpProgressLabel = CreateAnchoredText(rootRt, "WarpProgressLbl", "WARP IN PROGRESS", 15, new Color(0.58f, 0.92f, 1f, 1f), 698f, 41f, 200f, 24f, TextAnchor.MiddleLeft);
            _warpSubLeft = CreateAnchoredText(rootRt, "WarpSubLeft", "STARLIGHT TRANSIT", 10, ThemeTokens.IdleText, 578f, 68f, 160f, 16f, TextAnchor.MiddleRight);
            _warpSubRight = CreateAnchoredText(rootRt, "WarpSubRight", "SYSTEM SYNC", 10, ThemeTokens.IceBright, 702f, 68f, 180f, 16f, TextAnchor.MiddleLeft);
            _warpGatePrompt = CreateAnchoredText(rootRt, "WarpGatePrompt", "", 12, ThemeTokens.IceWhite, 640f, 110f, 480f, 24f, TextAnchor.MiddleCenter);
            _warpBossWarn = CreateAnchoredText(rootRt, "WarpBossWarn", "", 11, new Color(1f, 0.42f, 0.34f, 1f), 640f, 148f, 360f, 22f, TextAnchor.MiddleCenter);
            SetWarpVisorVisible(false);
            _warpGatePrompt.gameObject.SetActive(false);
            _warpBossWarn.gameObject.SetActive(false);

            // Stage Clear Banner labels
            _clearBannerTitle = CreateAnchoredText(rootRt, "ClearBannerTitle", "STAGE CLEAR", 26, new Color(1f, 0.88f, 0.40f, 1f), 640f, 344f, 580f, 40f, TextAnchor.MiddleCenter);
            _clearBannerSub = CreateAnchoredText(rootRt, "ClearBannerSub", "", 12, ThemeTokens.IceBright, 640f, 382f, 580f, 24f, TextAnchor.MiddleCenter);
            _clearBannerTitle.gameObject.SetActive(false);
            _clearBannerSub.gameObject.SetActive(false);

            // 3 Warp Gate holographic reward card label triples
            for (int i = 0; i < 3; i++)
            {
                _gateShortTexts[i] = CreateAnchoredText(rootRt, $"GateShort_{i}", "", 9, ThemeTokens.IceWhite, 0f, 0f, 180f, 14f, TextAnchor.MiddleLeft);
                _gateTitleTexts[i] = CreateAnchoredText(rootRt, $"GateTitle_{i}", "", 12, ThemeTokens.IceWhite, 0f, 0f, 180f, 18f, TextAnchor.MiddleLeft);
                _gateSubTexts[i] = CreateAnchoredText(rootRt, $"GateSub_{i}", "", 9, ThemeTokens.IceBright, 0f, 0f, 180f, 14f, TextAnchor.MiddleLeft);
                _gateShortTexts[i].gameObject.SetActive(false);
                _gateTitleTexts[i].gameObject.SetActive(false);
                _gateSubTexts[i].gameObject.SetActive(false);
            }

            // Pooled floating score/graze popups
            for (int i = 0; i < MaxPopupPool; i++)
            {
                _popupTexts[i] = CreateAnchoredText(rootRt, $"Popup_{i}", "", 11, ThemeTokens.IceWhite, 0f, 0f, 120f, 18f, TextAnchor.MiddleLeft);
                _popupTexts[i].gameObject.SetActive(false);
            }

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
            _outerRadius = CockpitRadius;
            _bossTrailRatio = 1.0f;
            _bossAlpha = 0.94f;
            _lastBossId = null;
            _bossIntroTimer = 0f;
            _lastWaveNumber = 0;
            _waveBannerElapsed = 0f;
            _waveBannerActive = false;
            _prevShield = null;
            _prevArmor = null;
            _prevHull = null;
            _prevMaxHull = null;
            _prevBattery = null;
            _shieldRippleTimer = 0f;
            _shieldHitFlash = 0f;
            _armorTrail = 0f;
            _armorTrailHold = 0f;
            _armorHitFlash = 0f;
            _hullShatters.Clear();
            Array.Clear(_batteryAfterglow, 0, _batteryAfterglow.Length);
            _weaponStates.Clear();
            _feverDisplayFill = 0f;
            _feverFillVel = 0f;
            _feverPrevTarget = 0f;
            _feverSurgeEnergy = 0f;
            _feverSurgePos = 1.2f;
            _feverDisplayCd = 0f;
            _feverActiveMix = 0f;
            _feverWarnMix = 0f;
        }

        public void Refresh(IRenderStateProvider state, float realDt = 1f / 60f, CombatFeedbackController feedback = null)
        {
            if (state?.Ship == null || !Root.activeSelf) return;
            float dt = MathF.Max(0f, realDt);
            _animTime += dt;

            _alphaGfx.ClearGeometry();
            _addGfx.ClearGeometry();
            _hullSteelGfx.ClearGeometry();
            _shieldCloudGfx.ClearGeometry();
            _armorCloudGfx.ClearGeometry();

            // Screen-space atmospheric overlays behind cockpit chrome
            RenderScreenOverlays(state, feedback);

            UpdateVitalAnim(dt, state.Ship);
            UpdateWeaponStates(state, dt);
            UpdateProximityAlpha(state, dt);

            RenderCockpitHud(state);
            RenderWeaponRings(state);
            RenderFeverBar(state, dt);
            RenderWaveBanner(state, dt);
            RenderWarpHud(state);
            RenderWarpGateCards(state);
            RenderStageClearBanner(state);
            RenderBossHud(state, dt);
            RenderFloatingPopups(state);
            RenderReticle();
            RefreshModalSummaries(state);

            _alphaGfx.Commit();
            _addGfx.Commit();
            _hullSteelGfx.Commit();
            _shieldCloudGfx.Commit();
            _armorCloudGfx.Commit();
        }

        private void RenderScreenOverlays(IRenderStateProvider state, CombatFeedbackController feedback)
        {
            ShipState ship = state.Ship;
            float t = _animTime;
            bool inModal = PauseOverlay.activeSelf || StageSummaryOverlay.activeSelf || GameOverOverlay.activeSelf;

            // (a) Boost edge vignette + 24 radial tapered speedlines
            float boost = ship != null ? Mathf.Clamp01(ship.BoostLevel) : 0f;
            if (boost > 0.02f && !inModal)
            {
                Color bCol = new Color(0.28f, 0.80f, 1f, 0.16f * boost);
                _addGfx.AddGradientQuadH(0f, 0f, 190f, 720f, bCol, Color.clear);
                _addGfx.AddGradientQuadH(1090f, 0f, 190f, 720f, Color.clear, bCol);
                _addGfx.AddGradientQuadV(0f, 0f, 1280f, 120f, bCol, Color.clear);
                _addGfx.AddGradientQuadV(0f, 600f, 1280f, 120f, Color.clear, bCol);
                for (int i = 0; i < 24; i++)
                {
                    float h = ShatterHash(i * 19.3f + 4.1f);
                    float ang = (i / 24f) * MathF.PI * 2f + (h - 0.5f) * 0.12f;
                    float scroll = (t * (1.8f + h * 1.4f) + h) % 1f;
                    float r0 = 320f + scroll * 380f;
                    float r1 = r0 + 68f + boost * 85f;
                    float cs = MathF.Cos(ang), sn = MathF.Sin(ang);
                    float la = (0.20f + 0.36f * boost) * MathF.Sin(scroll * MathF.PI);
                    _addGfx.AddLine(640f + cs * r0, 360f + sn * r0, 640f + cs * r1, 360f + sn * r1, 1.3f,
                        new Color(0.62f, 0.94f, 1f, la));
                }
            }

            // (b) Smooth Low-Armor Crimson Warning Wash + 5 concentric bands + inset frame + 4 corner brackets
            float lowAura = feedback != null ? feedback.LowArmorAura : 0f;
            if (lowAura > 0.005f)
            {
                float pulse = 0.62f + 0.38f * MathF.Sin(t * 7.2f);
                float a = lowAura * pulse;
                _alphaGfx.AddQuad(0f, 0f, 1280f, 720f, new Color(0.86f, 0.10f, 0.12f, 0.08f * a));
                float[] bands = { 14f, 30f, 50f, 74f, 102f };
                float[] bAlphas = { 0.24f, 0.18f, 0.12f, 0.07f, 0.03f };
                for (int i = 0; i < bands.Length; i++)
                {
                    float bw = bands[i];
                    Color bc = new Color(0.95f, 0.14f, 0.16f, bAlphas[i] * a);
                    _alphaGfx.AddQuad(0f, 0f, 1280f, bw, bc);
                    _alphaGfx.AddQuad(0f, 720f - bw, 1280f, bw, bc);
                    _alphaGfx.AddQuad(0f, bw, bw, 720f - bw * 2f, bc);
                    _alphaGfx.AddQuad(1280f - bw, bw, bw, 720f - bw * 2f, bc);
                }
                _addGfx.AddRectOutline(16f, 16f, 1248f, 688f, 1.3f, new Color(1f, 0.24f, 0.22f, 0.36f * a));
                DrawCornerBrackets(_addGfx, 22f, 22f, 1236f, 676f, 34f, 2.6f, new Color(1f, 0.26f, 0.22f, 0.72f * a));
            }

            // (c) Hull Hit Warm-White Peak + p² Crimson Flash + 3 red bands
            float hitP = feedback != null ? feedback.HullFlashRatio : 0f;
            if (hitP > 0.005f)
            {
                if (hitP > 0.70f)
                {
                    float wp = (hitP - 0.70f) / 0.30f;
                    _alphaGfx.AddQuad(0f, 0f, 1280f, 720f, new Color(1f, 0.94f, 0.86f, 0.26f * wp));
                }
                float p2 = hitP * hitP;
                _alphaGfx.AddQuad(0f, 0f, 1280f, 720f, new Color(0.92f, 0.08f, 0.10f, 0.34f * p2));
                float[] bands = { 14f, 28f, 42f };
                float[] bAlphas = { 0.32f, 0.20f, 0.10f };
                for (int i = 0; i < bands.Length; i++)
                {
                    float bw = bands[i];
                    Color bc = new Color(1f, 0.12f, 0.14f, bAlphas[i] * hitP);
                    _alphaGfx.AddQuad(0f, 0f, 1280f, bw, bc);
                    _alphaGfx.AddQuad(0f, 720f - bw, 1280f, bw, bc);
                    _alphaGfx.AddQuad(0f, bw, bw, 720f - bw * 2f, bc);
                    _alphaGfx.AddQuad(1280f - bw, bw, bw, 720f - bw * 2f, bc);
                }
            }

            // (d) Fever ignition flash + 3 gold-coral strips + double border + 4 pulsing corner brackets
            GladiatorScoreSystem g = state.Gladiator;
            if (g != null)
            {
                if (g.FeverFlash > 0.01f)
                {
                    _addGfx.AddQuad(0f, 0f, 1280f, 720f, new Color(1f, 0.86f, 0.42f, 0.20f * g.FeverFlash));
                }
                if (g.FeverAura > 0.01f)
                {
                    float fa = g.FeverAura * (0.78f + 0.22f * MathF.Sin(t * 9.5f));
                    float[] bands = { 12f, 28f, 48f };
                    for (int i = 0; i < bands.Length; i++)
                    {
                        float bw = bands[i];
                        Color bc = i % 2 == 0
                            ? new Color(1f, 0.78f, 0.26f, (0.14f - i * 0.03f) * fa)
                            : new Color(1f, 0.34f, 0.56f, 0.08f * fa);
                        _addGfx.AddQuad(0f, 0f, 1280f, bw, bc);
                        _addGfx.AddQuad(0f, 720f - bw, 1280f, bw, bc);
                        _addGfx.AddQuad(0f, bw, bw, 720f - bw * 2f, bc);
                        _addGfx.AddQuad(1280f - bw, bw, bw, 720f - bw * 2f, bc);
                    }
                    _addGfx.AddRectOutline(10f, 10f, 1260f, 700f, 1.4f, new Color(1f, 0.84f, 0.34f, 0.50f * fa));
                    _addGfx.AddRectOutline(18f, 18f, 1244f, 684f, 1.0f, new Color(1f, 0.36f, 0.62f, 0.38f * fa));
                    DrawCornerBrackets(_addGfx, 22f, 22f, 1236f, 676f, 38f, 2.5f, new Color(1f, 0.86f, 0.38f, 0.72f * fa));
                }
            }
        }

        private static void DrawCornerBrackets(VectorCanvasGraphic gfx, float x, float y, float w, float h, float len, float thick, Color col)
        {
            gfx.AddLine(x, y, x + len, y, thick, col);
            gfx.AddLine(x, y, x, y + len, thick, col);
            gfx.AddLine(x + w, y, x + w - len, y, thick, col);
            gfx.AddLine(x + w, y, x + w, y + len, thick, col);
            gfx.AddLine(x, y + h, x + len, y + h, thick, col);
            gfx.AddLine(x, y + h, x, y + h - len, thick, col);
            gfx.AddLine(x + w, y + h, x + w - len, y + h, thick, col);
            gfx.AddLine(x + w, y + h, x + w, y + h - len, thick, col);
        }

        private void UpdateVitalAnim(float dt, ShipState ship)
        {
            float maxS = ship.MaxShield;
            float curS = maxS > 0f ? Mathf.Clamp(ship.Shield, 0f, maxS) : 0f;
            _shieldRippleTimer = MathF.Max(0f, _shieldRippleTimer - dt);
            _shieldHitFlash = MathF.Max(0f, _shieldHitFlash - dt);
            if (_prevShield.HasValue && curS < _prevShield.Value - 1e-3f && maxS > 0f)
            {
                _shieldRippleTimer = 0.42f;
                _shieldRippleOrigin = Mathf.Clamp01(curS / maxS);
                _shieldHitFlash = 0.18f;
            }
            _shieldBoostRegen = ship.BoostShieldRegenBuff.Remaining > 0f;
            _shieldRegenActive = maxS > 0f && curS < maxS - 1e-3f &&
                (_shieldBoostRegen || (_prevShield.HasValue && curS > _prevShield.Value + 1e-3f) ||
                 (ship.ShieldRegen > 0f && ship.ShieldRegenTimer <= 1e-4f && ship.Battery > 0f));
            _prevShield = curS;

            float maxA = ship.MaxArmor;
            float curA = maxA > 0f ? Mathf.Clamp(ship.Armor, 0f, maxA) : 0f;
            _armorHitFlash = MathF.Max(0f, _armorHitFlash - dt);
            if (!_prevArmor.HasValue) _armorTrail = curA;
            else if (curA < _prevArmor.Value - 1e-3f)
            {
                _armorTrail = MathF.Max(_armorTrail, _prevArmor.Value);
                _armorTrailHold = 0.14f;
                _armorHitFlash = 0.14f;
            }
            else if (curA > _armorTrail) _armorTrail = curA;
            if (_armorTrail > curA)
            {
                float rec = dt;
                if (_armorTrailHold > 0f)
                {
                    float u = MathF.Min(rec, _armorTrailHold);
                    _armorTrailHold = MathF.Max(0f, _armorTrailHold - u);
                    rec -= u;
                }
                if (rec > 0f)
                    _armorTrail = MathF.Max(curA, _armorTrail - MathF.Max(maxA * 0.45f, (_armorTrail - curA) * 7.5f) * rec);
            }
            _armorRegenActive = maxA > 0f && curA < maxA - 1e-3f &&
                ((_prevArmor.HasValue && curA > _prevArmor.Value + 1e-3f) || ship.HullHitArmorRegen.Remaining > 0f);
            _prevArmor = curA;

            int maxH = Math.Max(0, ship.MaxHull);
            int curH = maxH > 0 ? Mathf.Clamp(ship.Hull, 0, maxH) : 0;
            if (_prevHull.HasValue && _prevMaxHull == maxH && curH < _prevHull.Value && maxH > 0)
            {
                for (int seg = curH; seg < _prevHull.Value; seg++) SpawnHullShatter(ship, seg, maxH);
            }
            _prevHull = curH;
            _prevMaxHull = maxH;

            float drag = MathF.Exp(-3.6f * dt);
            for (int i = _hullShatters.Count - 1; i >= 0; i--)
            {
                var b = _hullShatters[i];
                b.Age += dt;
                if (b.Age >= b.MaxLife) { _hullShatters.RemoveAt(i); continue; }
                for (int k = 0; k < b.Shards.Count; k++)
                {
                    var s = b.Shards[k];
                    s.Age += dt;
                    s.Vx *= drag;
                    s.Vy = s.Vy * drag + 65f * dt;
                    s.X += s.Vx * dt;
                    s.Y += s.Vy * dt;
                    s.Rot += s.Vrot * dt;
                    b.Shards[k] = s;
                }
            }

            float maxB = ship.MaxBattery;
            float curB = ship.Battery;
            float usableMax = ship.UsableMaxBattery;
            float curFrac = maxB > 0f ? Mathf.Clamp01(curB / maxB) : 0f;
            float prevFrac = _prevBattery.HasValue && maxB > 0f ? Mathf.Clamp01(_prevBattery.Value / maxB) : curFrac;
            float deltaB = _prevBattery.HasValue ? curB - _prevBattery.Value : 0f;
            float targetFlow = (deltaB < -1e-3f || ((ship.Boosting || ship.BoostLevel > 0.05f) && curB < usableMax - 1e-3f)) ? -1f
                : (deltaB > 1e-3f && curB < usableMax - 1e-3f ? 1f : 0f);
            _batteryFlow = ThemeTokens.ExpLerp(_batteryFlow, targetFlow, 10f, dt);

            float agDecay = dt / 0.24f;
            for (int col = 0; col < 24; col++)
                _batteryAfterglow[col] = MathF.Max(0f, _batteryAfterglow[col] - agDecay);

            if (_prevBattery.HasValue && maxB > 0f)
            {
                float prevDep = (1f - prevFrac) * 24f;
                float curDep = (1f - curFrac) * 24f;
                for (int col = 0; col < 24; col++)
                {
                    float prevC = Mathf.Clamp01((col + 1) - prevDep);
                    float curC = Mathf.Clamp01((col + 1) - curDep);
                    if (prevC > 0.12f && curC < prevC - 0.05f)
                        _batteryAfterglow[col] = MathF.Max(_batteryAfterglow[col], Mathf.Clamp(prevC - curC + 0.35f, 0.45f, 1f));
                    else if (curC > 0.55f)
                        _batteryAfterglow[col] = 0f;
                }
            }
            _prevBattery = curB;
        }

        private void SpawnHullShatter(ShipState ship, int lostSegIdx, int maxHull)
        {
            float healthStart = MathF.PI * 5f / 6f;
            float healthSweep = MathF.PI * 4f / 3f;
            float sweep = healthSweep / maxHull;
            float gap = MathF.Min(9f * Mathf.Deg2Rad, sweep * 0.35f);
            float a0 = healthStart + lostSegIdx * sweep + gap * 0.5f;
            float a1 = a0 + sweep - gap;
            if (a1 - a0 <= 1e-4f) return;

            int first = ship.MaxShield > 0f ? 0 : 1;
            float radius = RingOuterRadius - (2 - first) * RingStep - HullExtraStep;
            float halfT = HullThickness * 0.5f;
            _shatterSeq++;
            int seed = _shatterSeq * 97 + lostSegIdx * 31;
            var burst = new HullShatterBurst();
            for (int k = 1; k <= 5; k++)
            {
                float h1 = ShatterHash(seed + k * 7 + 1), h2 = ShatterHash(seed + k * 7 + 2), h3 = ShatterHash(seed + k * 7 + 3), h4 = ShatterHash(seed + k * 7 + 4);
                float ca0 = a0 + (a1 - a0) * (0.10f + 0.80f * ((k - 0.5f + (h1 - 0.5f) * 0.5f) / 5f));
                float ca1 = ca0 + (h2 - 0.5f) * 0.08f;
                float ca2 = ca1 + (h3 - 0.5f) * 0.09f;
                burst.Cracks.Add(new[]
                {
                    new Vector2(MathF.Cos(ca0) * (radius - halfT * (0.65f + 0.25f * h4)), MathF.Sin(ca0) * (radius - halfT * (0.65f + 0.25f * h4))),
                    new Vector2(MathF.Cos(ca1) * (radius + (h3 - 0.5f) * halfT * 0.65f), MathF.Sin(ca1) * (radius + (h3 - 0.5f) * halfT * 0.65f)),
                    new Vector2(MathF.Cos(ca2) * (radius + halfT * (0.65f + 0.25f * h1)), MathF.Sin(ca2) * (radius + halfT * (0.65f + 0.25f * h1))),
                });
            }
            for (int k = 1; k <= 14; k++)
            {
                float h1 = ShatterHash(seed + 100 + k * 11 + 1), h2 = ShatterHash(seed + 100 + k * 11 + 2), h3 = ShatterHash(seed + 100 + k * 11 + 3), h4 = ShatterHash(seed + 100 + k * 11 + 4), h5 = ShatterHash(seed + 100 + k * 11 + 5);
                float ang = a0 + (a1 - a0) * Mathf.Clamp((k - 0.5f + (h1 - 0.5f) * 0.65f) / 14f, 0.04f, 0.96f);
                float r = radius + (h2 * 2f - 1f) * halfT * 0.72f;
                float ux = MathF.Cos(ang), uy = MathF.Sin(ang);
                float outSpd = 34f + h3 * 71f, tanSpd = (h4 * 2f - 1f) * 32f;
                float w = 1.6f + h1 * 1.9f, l = 2.2f + h5 * 2.4f;
                Vector2[] verts = (k % 3 == 0)
                    ? new[] { new Vector2(-l, -w * 0.35f), new Vector2(l * 0.75f, -w * 0.65f), new Vector2(l, w * 0.45f), new Vector2(-l * 0.55f, w * 0.75f) }
                    : new[] { new Vector2(-l * 0.85f, -w * 0.65f), new Vector2(l, -w * 0.15f), new Vector2(-l * 0.35f, w * 0.85f) };
                burst.Shards.Add(new HullShard
                {
                    X = ux * r, Y = uy * r,
                    Vx = ux * outSpd - uy * tanSpd, Vy = uy * outSpd + ux * tanSpd,
                    Rot = ang + (h5 - 0.5f) * 1.8f, Vrot = (h2 - 0.5f) * 14f,
                    WhiteMix = 0.05f + h1 * 0.63f, Life = 0.30f + h4 * 0.18f, Verts = verts
                });
            }
            _hullShatters.Add(burst);
        }

        private void UpdateWeaponStates(IRenderStateProvider state, float dt)
        {
            _primaryGauges.Clear();
            _secondaryGauges.Clear();
            if (state.Turret != null)
            {
                var world = state as SimulationWorld;
                state.Turret.CollectWeaponGauges(world?.ComputedBuild?.PrimaryWeaponModules, world?.ComputedBuild?.SecondaryWeaponModules, state.Companions, _primaryGauges, _secondaryGauges);
            }
            int maxRings = Math.Max(_primaryGauges.Count, _secondaryGauges.Count);
            _outerRadius = CockpitRadius + Math.Max(0, maxRings - 1) * WeaponRingStep;
            UpdateGaugeFlashSide(_primaryGauges, "p", dt);
            UpdateGaugeFlashSide(_secondaryGauges, "s", dt);
        }

        private void UpdateGaugeFlashSide(List<WeaponGaugeEntry> list, string side, float dt)
        {
            for (int i = 0; i < list.Count; i++)
            {
                var e = list[i];
                string key = $"{side}:{i}:{e.Key}";
                if (!_weaponStates.TryGetValue(key, out var st))
                {
                    _weaponStates[key] = new WeaponFlashState { WasReady = e.Ready, PrevCharges = e.Charges, FlashSegment = -1 };
                    continue;
                }
                st.FlashTimer = MathF.Max(0f, st.FlashTimer - dt);
                if (!e.IsCharges && !st.WasReady && e.Ready)
                {
                    st.FlashTimer = WeaponFlashDur;
                    st.FlashSegment = -1;
                }
                else if (e.IsCharges && e.Charges > st.PrevCharges)
                {
                    st.FlashTimer = WeaponFlashDur * 0.85f;
                    st.FlashSegment = e.Charges;
                }
                st.WasReady = e.Ready;
                st.PrevCharges = e.Charges;
                _weaponStates[key] = st;
            }
        }

        private void UpdateProximityAlpha(IRenderStateProvider state, float dt)
        {
            const float inner = 18f;
            const float outer = 96f;
            float zoom = state.CameraRig != null && state.CameraRig.ZoomScale > 0.01f ? state.CameraRig.ZoomScale : 1f;
            float proximity = 0f;

            void ConsiderCircle(float sx, float sy, float rPx)
            {
                if (proximity >= 1f) return;
                float dx = sx - CockpitCx, dy = sy - CockpitCy;
                float gap = MathF.Sqrt(dx * dx + dy * dy) - (_outerRadius + rPx);
                if (gap <= inner) proximity = 1f;
                else if (gap < outer)
                {
                    float f = 1f - (gap - inner) / (outer - inner);
                    if (f > proximity) proximity = f;
                }
            }

            void ConsiderWorld(Vec2 p, float r)
            {
                Vector2 sp = WorldToVirtual(state, p);
                ConsiderCircle(sp.x, sp.y, r * zoom);
            }

            if (state.Ship != null && !state.Ship.IsDestroyed)
            {
                ConsiderWorld(state.Ship.Position, ShipConstants.Radius);
                if (state.Arena != null && state.Ship.Position.Y < 80f)
                    ConsiderWorld(new Vec2(state.Ship.Position.X, state.Ship.Position.Y + state.Arena.Height), ShipConstants.Radius);
            }
            if (proximity < 1f && state.Enemies != null)
            {
                var items = state.Enemies.Items;
                for (int i = 0; i < items.Count && proximity < 1f; i++)
                    if (!items[i].Dead) ConsiderWorld(items[i].Position, items[i].Radius);
            }
            if (proximity < 1f && state.EnemyFire != null)
            {
                var shots = state.EnemyFire.ActiveShots;
                for (int i = 0; i < shots.Length && proximity < 1f; i++)
                    ConsiderWorld(shots[i].Position, (shots[i].Profile?.Radius ?? 4f) + 6f);
            }
            if (proximity < 1f && state.Bosses != null && state.Bosses.HasActiveBoss)
            {
                var cols = state.Bosses.Active.GetColliders();
                for (int i = 0; i < cols.Count && proximity < 1f; i++)
                    if (cols[i].Tangible) ConsiderWorld(cols[i].Position, cols[i].Radius);
            }
            if (proximity < 1f)
            {
                var proj = state.ActiveProjectiles;
                for (int i = 0; i < proj.Length && proximity < 1f; i++)
                    ConsiderWorld(proj[i].Position, 10f);
                if (state.Turret != null)
                {
                    var exps = state.Turret.Explosions;
                    for (int i = 0; i < exps.Count && proximity < 1f; i++)
                        ConsiderWorld(exps[i].Position, exps[i].Radius);
                }
            }
            if (proximity < 1f && state.Transition != null && state.Transition.GatesActive)
            {
                foreach (var gate in state.Transition.Gates)
                {
                    if (proximity >= 1f) break;
                    ConsiderWorld(gate.Position, gate.Width * 0.5f);
                }
            }

            float eased = proximity * proximity * (3f - 2f * proximity);
            float targetAlpha = 0.80f + (0.10f - 0.80f) * eased;
            _hudAlpha = ThemeTokens.ExpLerp(_hudAlpha, targetAlpha, 12f, dt);
        }

        private void RenderCockpitHud(IRenderStateProvider state)
        {
            ShipState s = state.Ship;
            float a = _hudAlpha;
            float t = _animTime;
            bool destroyed = s.IsDestroyed;

            // 1. Multi-stop radial glass vignette (0..0.35..0.80..1.0)
            float[] scaledAlphas = new float[VignetteStopAlphas.Length];
            for (int i = 0; i < VignetteStopAlphas.Length; i++) scaledAlphas[i] = VignetteStopAlphas[i] * a;
            _alphaGfx.AddRadialVignette(CockpitCx, CockpitCy, 90f, 64, new Color(0.016f, 0.063f, 0.11f, 1f), VignetteStopFracs, scaledAlphas);

            // Hairline housing ring (R=82)
            _alphaGfx.AddRing(CockpitCx, CockpitCy, 82f, 0.7f, 64, ThemeTokens.WithAlpha(Dim, 0.28f * a));

            // 2. Outer dotted ring (R=84, ~202 dots, masked where active weapon gauges exist)
            bool hasLeft = _primaryGauges.Count > 0;
            bool hasRight = _secondaryGauges.Count > 0;
            int dotCount = Mathf.FloorToInt(MathF.PI * 2f * BorderDotRadius / BorderDotSpacing);
            float gapRad = WeaponHalfGapDeg * Mathf.Deg2Rad;
            float leftMin = MathF.PI * 0.5f + gapRad, leftMax = MathF.PI * 1.5f - gapRad;
            float rightMaxLow = MathF.PI * 0.5f - gapRad, rightMinHigh = MathF.PI * 1.5f + gapRad;
            Color dotCol = ThemeTokens.WithAlpha(Cyan, 0.55f * a);
            for (int i = 0; i < dotCount; i++)
            {
                float ang = MathF.PI * 2f * i / dotCount;
                bool draw = (!hasLeft && !hasRight) ||
                            (!hasLeft && ang >= leftMin && ang <= leftMax) ||
                            (!hasRight && (ang <= rightMaxLow || ang >= rightMinHigh));
                if (draw)
                    _alphaGfx.AddFilledCircle(CockpitCx + MathF.Cos(ang) * BorderDotRadius, CockpitCy + MathF.Sin(ang) * BorderDotRadius, 0.55f, 6, dotCol);
            }

            // 220° thin top arc (160°..380°), endpoint dots (210°, 330°), 12 o'clock downward triangle
            _alphaGfx.AddArc(CockpitCx, CockpitCy, BorderArcRadius, 160f * Mathf.Deg2Rad, 380f * Mathf.Deg2Rad, 0.7f, 48, ThemeTokens.WithAlpha(Dim, 0.35f * a));
            _alphaGfx.AddFilledCircle(CockpitCx + MathF.Cos(210f * Mathf.Deg2Rad) * BorderArcRadius, CockpitCy + MathF.Sin(210f * Mathf.Deg2Rad) * BorderArcRadius, 1.1f, 8, ThemeTokens.WithAlpha(Cyan, a));
            _alphaGfx.AddFilledCircle(CockpitCx + MathF.Cos(330f * Mathf.Deg2Rad) * BorderArcRadius, CockpitCy + MathF.Sin(330f * Mathf.Deg2Rad) * BorderArcRadius, 1.1f, 8, ThemeTokens.WithAlpha(Cyan, a));
            Color triCol = ThemeTokens.WithAlpha(Cyan, 0.90f * a);
            _alphaGfx.AddTriangle(CockpitCx - 2.4f, CockpitCy - 83.6f, CockpitCx + 2.4f, CockpitCy - 83.6f, CockpitCx, CockpitCy - 79.4f, triCol, triCol, triCol);

            // 3. 240° Vital Arcs (150°..390°) — Shield (100u), Armor (100u), Hull (1u)
            float healthStart = MathF.PI * 5f / 6f;
            float healthSweep = MathF.PI * 4f / 3f;
            int first = s.MaxShield > 0f ? 0 : 1;
            float shieldBreathe = 0.90f + 0.10f * MathF.Sin(t * 2.1f);
            float shieldShimmerPos = ((t * 0.30f) % 1.72f) - 0.36f;
            float armorSheenPos = ((t * 0.15f) % 1.96f) - 0.48f;
            bool rippleActive = _shieldRippleTimer > 0f;
            float rippleFrac = rippleActive ? (1f - _shieldRippleTimer / 0.42f) : 0f;
            float rippleEnv = rippleActive ? (_shieldRippleTimer / 0.42f) : 0f;
            float shieldFlash = Mathf.Clamp01(_shieldHitFlash / 0.18f);
            float armorFlash = Mathf.Clamp01(_armorHitFlash / 0.14f);

            for (int rIdx = first; rIdx < 3; rIdx++)
            {
                bool isShield = rIdx == 0, isArmor = rIdx == 1, isHull = rIdx == 2;
                float radius = RingOuterRadius - (rIdx - first) * RingStep - (isHull ? HullExtraStep : 0f);
                float thick = isHull ? HullThickness : RingThickness;
                float halfT = thick * 0.5f;
                float baseGap = (isHull ? 9f : 3.5f) * Mathf.Deg2Rad;
                float maxVal = isShield ? s.MaxShield : (isArmor ? s.MaxArmor : s.MaxHull);
                float unit = isHull ? 1f : 100f;
                float val = maxVal > 0f ? Mathf.Clamp(isShield ? s.Shield : (isArmor ? s.Armor : s.Hull), 0f, maxVal) : 0f;
                Color baseCol = isShield ? Cyan : (isArmor ? ArmorCol : HullCol);
                int segs = Mathf.CeilToInt(maxVal / unit);
                if (segs <= 0) continue;

                float sweep = healthSweep / segs;
                float gap = MathF.Min(baseGap, sweep * 0.35f);
                float trailVal = isArmor ? Mathf.Clamp(_armorTrail, val, maxVal) : val;
                float litStartA = float.NaN, litEndA = float.NaN;

                for (int seg = 0; seg < segs; seg++)
                {
                    float a0 = healthStart + seg * sweep + gap * 0.5f;
                    float a1 = a0 + sweep - gap;
                    float used = seg * unit;
                    float segCap = MathF.Min(unit, maxVal - used);
                    float fill = segCap > 0f ? Mathf.Clamp01((val - used) / segCap) : 0f;
                    float trailFill = isArmor && segCap > 0f ? Mathf.Clamp01((trailVal - used) / segCap) : fill;

                    // Track slot
                    _alphaGfx.AddArc(CockpitCx, CockpitCy, radius, a0, a1, thick, 10, new Color(baseCol.r * 0.14f, baseCol.g * 0.14f, baseCol.b * 0.14f, 0.32f * a));
                    _alphaGfx.AddArc(CockpitCx, CockpitCy, radius + halfT, a0, a1, 0.9f, 10, ThemeTokens.WithAlpha(baseCol, 0.24f * a));
                    _alphaGfx.AddArc(CockpitCx, CockpitCy, radius - halfT, a0, a1, 0.9f, 10, ThemeTokens.WithAlpha(baseCol, 0.24f * a));

                    // Armor trailing damage bar
                    if (trailFill > fill + 1e-4f)
                    {
                        float t0 = a0 + (a1 - a0) * fill;
                        float t1 = a0 + (a1 - a0) * trailFill;
                        _addGfx.AddArc(CockpitCx, CockpitCy, radius, t0, t1, thick * 0.92f, 8, new Color(1f, 0.72f + 0.22f * armorFlash, 0.30f + 0.45f * armorFlash, (0.34f + 0.24f * armorFlash) * a));
                        _alphaGfx.AddArc(CockpitCx, CockpitCy, radius, t0, t1, thick * 0.92f, 8, new Color(1f, 0.86f, 0.58f, (0.58f + 0.26f * armorFlash) * a));
                    }

                    if (fill > 0.001f)
                    {
                        float fillEnd = a0 + (a1 - a0) * fill;
                        if (isShield || isArmor)
                        {
                            if (float.IsNaN(litStartA)) litStartA = a0;
                            litEndA = fillEnd;
                        }
                        float bloomMult = 1f, whiteBoost = 0f, extraOut = isShield ? 14f : (isHull ? 1.8f : 1.2f);
                        if (isShield)
                        {
                            float segCenter = (used + segCap * fill * 0.5f) / maxVal;
                            float ripBoost = 0f;
                            if (rippleActive)
                            {
                                float front = _shieldRippleOrigin - rippleFrac * 0.95f;
                                float dist = MathF.Abs(segCenter - front);
                                if (dist < 0.22f) ripBoost = (1f - dist / 0.22f) * rippleEnv;
                            }
                            bloomMult = shieldBreathe + 0.45f * ripBoost;
                            whiteBoost = MathF.Max(shieldFlash * 0.55f, ripBoost * 0.45f);
                        }
                        else if (isArmor) whiteBoost = armorFlash * 0.20f;
                        else if (isHull && val <= 1f && !destroyed)
                        {
                            float u = (t % 1.15f) / 1.15f;
                            float hb = MathF.Max(MathF.Exp(-MathF.Pow((u - 0.12f) / 0.055f, 2f)), 0.78f * MathF.Exp(-MathF.Pow((u - 0.30f) / 0.065f, 2f)));
                            bloomMult = 1f + 0.65f * hb;
                            whiteBoost = 0.26f * hb;
                            if (_hullSteelMat != null) _hullSteelMat.SetFloat(PropHeat, hb);
                        }
                        else if (isHull && _hullSteelMat != null) _hullSteelMat.SetFloat(PropHeat, 0f);

                        Color dCol = Color.Lerp(baseCol, Color.white, whiteBoost);
                        _addGfx.AddOutwardArcBloom(CockpitCx, CockpitCy, radius, halfT, a0, fillEnd, dCol, 0.38f * a * bloomMult, isHull ? 6.2f : 5.5f, extraOut, 10);

                        if (isHull && _hullSteelMat != null)
                        {
                            _hullSteelGfx.AddCurvedUvArcStrip(CockpitCx, CockpitCy, radius - halfT, radius + halfT, a0, fillEnd, 14, ThemeTokens.WithAlpha(dCol, 0.96f * a), pixelUvForSteel: true);
                        }
                        else
                        {
                            _alphaGfx.AddArc(CockpitCx, CockpitCy, radius, a0, fillEnd, thick, 10, ThemeTokens.WithAlpha(dCol, 0.80f * a));
                            _alphaGfx.AddArc(CockpitCx, CockpitCy, radius, a0, fillEnd, MathF.Max(1.4f, thick * 0.46f), 10, ThemeTokens.WithAlpha(Color.Lerp(dCol, Color.white, 0.62f), 0.56f * a));
                        }

                        // Armor diagonal brushed ribs + inner sheen
                        if (isArmor && (fillEnd - a0) * radius > 5f)
                        {
                            int ribCount = Mathf.FloorToInt(((fillEnd - a0) * radius) / 6.5f);
                            float rIn = radius - halfT * 0.70f, rOut = radius + halfT * 0.70f;
                            float da = (halfT * 0.46f) / radius;
                            for (int k = 1; k <= ribCount; k++)
                            {
                                float ra = a0 + (fillEnd - a0) * (k / (float)(ribCount + 1));
                                _alphaGfx.AddLine(CockpitCx + MathF.Cos(ra - da) * rIn, CockpitCy + MathF.Sin(ra - da) * rIn,
                                    CockpitCx + MathF.Cos(ra + da) * rOut, CockpitCy + MathF.Sin(ra + da) * rOut, 0.9f, new Color(0.18f, 0.14f, 0.08f, 0.24f * a));
                            }
                        }

                        // Crisp neon tube borders
                        Color rimCol = Color.Lerp(dCol, Color.white, 0.50f);
                        _alphaGfx.AddArc(CockpitCx, CockpitCy, radius + halfT, a0, fillEnd, isHull ? 1.15f : 1.1f, 10, ThemeTokens.WithAlpha(rimCol, 0.94f * a));
                        _alphaGfx.AddArc(CockpitCx, CockpitCy, radius - halfT, a0, fillEnd, isHull ? 1.15f : 1.1f, 10, ThemeTokens.WithAlpha(rimCol, 0.94f * a));
                    }
                }

                // Curved Shield/Armor FBM cloud arc strips (exact replacement for flat horizontal RawImage)
                if (isShield && !float.IsNaN(litStartA) && litEndA > litStartA && _shieldCloudMat != null)
                {
                    float litU0 = Mathf.Clamp01((litStartA - healthStart) / healthSweep);
                    float litU1 = Mathf.Clamp01((litEndA - healthStart) / healthSweep);
                    _shieldCloudMat.SetFloat(PropTimeSec, t);
                    _shieldCloudMat.SetFloat(PropCenter, shieldShimmerPos);
                    _shieldCloudMat.SetFloat(PropHalfWidth, 0.16f);
                    _shieldCloudMat.SetFloat(PropLitStart, litU0);
                    _shieldCloudMat.SetFloat(PropLitEnd, litU1);
                    _shieldCloudMat.SetFloat(PropArcLenPx, healthSweep * radius);
                    _shieldCloudMat.SetFloat(PropRadSpanPx, 19f);
                    _shieldCloudMat.SetColor(PropColor, Color.white);
                    _shieldCloudGfx.AddCurvedUvArcStrip(CockpitCx, CockpitCy, radius - 5.5f, radius + 13.5f, healthStart, healthStart + healthSweep, 48,
                        ThemeTokens.WithAlpha(Color.Lerp(Cyan, Color.white, shieldFlash * 0.45f), (0.42f + 0.14f * shieldFlash) * a));
                }
                else if (isArmor && !float.IsNaN(litStartA) && litEndA > litStartA && _armorCloudMat != null)
                {
                    float litU0 = Mathf.Clamp01((litStartA - healthStart) / healthSweep);
                    float litU1 = Mathf.Clamp01((litEndA - healthStart) / healthSweep);
                    _armorCloudMat.SetFloat(PropTimeSec, t + 17.3f);
                    _armorCloudMat.SetFloat(PropCenter, armorSheenPos);
                    _armorCloudMat.SetFloat(PropHalfWidth, 0.13f);
                    _armorCloudMat.SetFloat(PropLitStart, litU0);
                    _armorCloudMat.SetFloat(PropLitEnd, litU1);
                    _armorCloudMat.SetFloat(PropArcLenPx, healthSweep * radius);
                    _armorCloudMat.SetFloat(PropRadSpanPx, 9.5f);
                    _armorCloudMat.SetColor(PropColor, Color.white);
                    _armorCloudGfx.AddCurvedUvArcStrip(CockpitCx, CockpitCy, radius - 5.0f, radius + 4.5f, healthStart, healthStart + healthSweep, 48,
                        ThemeTokens.WithAlpha(Color.Lerp(ArmorCol, Color.white, armorFlash * 0.25f), (0.28f + 0.16f * armorFlash) * a));
                }

                // White marker tick + regen soft radial glow
                float total = maxVal > 0f ? val / maxVal : 0f;
                if (!isHull && total > 0f && total < 1f)
                {
                    float ma = healthStart + healthSweep * total;
                    float mx = CockpitCx + MathF.Cos(ma) * radius, my = CockpitCy + MathF.Sin(ma) * radius;
                    if (isShield && _shieldRegenActive)
                    {
                        float p = 0.5f + 0.5f * MathF.Sin(t * (_shieldBoostRegen ? 12f : 6f));
                        _addGfx.AddSoftEllipse(mx, my, 9f + p * 3f, 9f + p * 3f, ThemeTokens.WithAlpha(Cyan, (0.45f + 0.35f * p) * a), 16);
                    }
                    else if (isArmor && _armorRegenActive)
                    {
                        float p = 0.5f + 0.5f * MathF.Sin(t * 4.5f);
                        _addGfx.AddSoftEllipse(mx, my, 7.5f + p * 2.5f, 7.5f + p * 2.5f, ThemeTokens.WithAlpha(ArmorRegenGlow, (0.36f + 0.28f * p) * a), 16);
                    }
                    _alphaGfx.AddLine(CockpitCx + MathF.Cos(ma) * (radius - halfT - 1.2f), CockpitCy + MathF.Sin(ma) * (radius - halfT - 1.2f),
                        CockpitCx + MathF.Cos(ma) * (radius + halfT + 1.2f), CockpitCy + MathF.Sin(ma) * (radius + halfT + 1.2f), 1.0f, new Color(1f, 1f, 1f, a));
                }
            }

            // Hull shatter cracks & flying steel shards
            for (int i = 0; i < _hullShatters.Count; i++)
            {
                var burst = _hullShatters[i];
                if (burst.Age < 0.07f)
                {
                    float ca = (1f - burst.Age / 0.07f) * 0.92f * a;
                    Color cc = ThemeTokens.WithAlpha(Color.Lerp(HullCol, Color.white, 0.75f), ca);
                    foreach (var poly in burst.Cracks)
                    {
                        _alphaGfx.AddLine(CockpitCx + poly[0].x, CockpitCy + poly[0].y, CockpitCx + poly[1].x, CockpitCy + poly[1].y, 0.9f, cc);
                        _alphaGfx.AddLine(CockpitCx + poly[1].x, CockpitCy + poly[1].y, CockpitCx + poly[2].x, CockpitCy + poly[2].y, 0.9f, cc);
                    }
                }
                foreach (var sh in burst.Shards)
                {
                    if (sh.Age >= sh.Life) continue;
                    float f = 1f - sh.Age / sh.Life;
                    float cs = MathF.Cos(sh.Rot), sn = MathF.Sin(sh.Rot);
                    var pts = new Vector2[sh.Verts.Length];
                    for (int k = 0; k < sh.Verts.Length; k++)
                        pts[k] = new Vector2(CockpitCx + sh.X + sh.Verts[k].x * cs - sh.Verts[k].y * sn, CockpitCy + sh.Y + sh.Verts[k].x * sn + sh.Verts[k].y * cs);
                    _alphaGfx.AddPolygonFilled(pts, ThemeTokens.WithAlpha(Color.Lerp(HullCol, Color.white, sh.WhiteMix), f * f * 0.92f * a));
                }
            }

            // 4. Center 24×3 Capacitor Dot Matrix (clockwise depletion from 12 o'clock)
            RenderCapacitor(s, a, t, destroyed);

            // 5. Lower Velocity Tick Scale (140°..40° = 100°, 25 ticks, UnitsFormatter km/s 1/10!)
            float spd = MathF.Max(0f, s.Speed);
            float velFrac = s.MaxSpeed > 0f ? Mathf.Clamp01(spd / s.MaxSpeed) : 0f;
            const int ticks = 25;
            int litTicks = Mathf.FloorToInt(velFrac * (ticks - 1) + 0.5f);
            const float outer = 79f;
            for (int k = 0; k < ticks; k++)
            {
                float ang = (140f - k * 100f / (ticks - 1)) * Mathf.Deg2Rad;
                bool major = (k % 6) == 0;
                float inner = major ? outer - 6f : outer - 4f;
                float x0 = CockpitCx + MathF.Cos(ang) * inner, y0 = CockpitCy + MathF.Sin(ang) * inner;
                float x1 = CockpitCx + MathF.Cos(ang) * outer, y1 = CockpitCy + MathF.Sin(ang) * outer;
                if (k <= litTicks && velFrac > 0f)
                {
                    _addGfx.AddLine(x0, y0, x1, y1, (major ? 1.1f : 0.8f) * 3f, ThemeTokens.WithAlpha(Cyan, 0.22f * a));
                    _alphaGfx.AddLine(x0, y0, x1, y1, major ? 1.15f : 0.85f, ThemeTokens.WithAlpha(Cyan, a));
                }
                else
                {
                    _alphaGfx.AddLine(x0, y0, x1, y1, 0.7f, ThemeTokens.WithAlpha(Dim, 0.25f * a));
                }
            }
            float displayKmS = UnitsFormatter.PxPerSecToKmPerSec(spd);
            _speedValueText.text = Mathf.FloorToInt(displayKmS + 0.5f).ToString();
            _speedValueText.color = ThemeTokens.WithAlpha(s.BoostLevel > 0f ? new Color(0.62f, 0.98f, 1f) : new Color(0.90f, 0.98f, 1f), a);
            _speedUnitText.color = ThemeTokens.WithAlpha(Cyan, 0.95f * a);
        }

        private void RenderCapacitor(ShipState s, float a, float t, bool destroyed)
        {
            const int cols = 24;
            float maxB = MathF.Max(1f, s.MaxBattery);
            float batFrac = Mathf.Clamp01(s.Battery / maxB);
            float reserveFrac = Mathf.Clamp01(s.BatteryReserve / maxB);
            float depletedCols = (1f - batFrac) * cols;
            float reserveCols = Mathf.Clamp(reserveFrac * cols, 0f, cols);
            bool odActive = s.OverdriveActive;
            bool odExhausted = s.OverdriveExhausted;
            bool isOd = odActive || odExhausted;
            float odFlash = odActive ? (0.45f + 0.55f * (0.5f + 0.5f * MathF.Sin(t * 28f)))
                : (odExhausted ? (0.30f + 0.40f * (0.5f + 0.5f * MathF.Sin(t * 10f))) : 0f);
            float idleBreath = 0.5f + 0.5f * MathF.Sin(t * 2f);
            Color dotCol = isOd ? Crimson : Amber;
            Color coreCol = isOd ? CrimsonCore : AmberCore;
            Color glowCol = isOd ? Crimson : CapGlowCol;

            if (!destroyed && (isOd || batFrac > 1e-3f))
            {
                float amp = isOd ? (0.20f + 0.34f * odFlash) * a : (0.14f + 0.28f * idleBreath) * a * Mathf.Clamp01(batFrac * 1.35f);
                _addGfx.AddSoftEllipse(CockpitCx, CockpitCy, 42f, 42f, ThemeTokens.WithAlpha(glowCol, amp * 0.72f), 28);
            }

            float stepA = MathF.PI * 2f / cols;
            float fm = Mathf.Clamp01(MathF.Abs(_batteryFlow));
            for (int col = 0; col < cols; col++)
            {
                float ang = -MathF.PI * 0.5f + (col + 0.5f) * stepA;
                float cs = MathF.Cos(ang), sn = MathF.Sin(ang);
                bool isRes = !destroyed && reserveCols > 0f && col < reserveCols;
                float charge = destroyed ? 0f : Mathf.Clamp01((col + 1) - depletedCols);
                for (int row = 0; row < 3; row++)
                {
                    float px = CockpitCx + cs * CapRowRadii[row];
                    float py = CockpitCy + sn * CapRowRadii[row];
                    float dot = CapDotRadii[row];
                    if (odActive && s.Battery < 0f)
                    {
                        _alphaGfx.AddFilledCircle(px, py, dot + 0.5f, 6, ThemeTokens.WithAlpha(Crimson, (0.25f + 0.65f * odFlash) * a));
                    }
                    else if (isRes)
                    {
                        float rb = 0.5f + 0.5f * MathF.Sin(t * 2.4f - (row + 1) * 0.45f);
                        _alphaGfx.AddFilledCircle(px, py, dot * 0.78f, 6, ThemeTokens.WithAlpha(ReserveLockedFill, (0.52f + 0.18f * rb) * a));
                        _alphaGfx.AddRing(px, py, dot, 0.7f, 8, ThemeTokens.WithAlpha(Color.Lerp(ReserveCol, Color.white, 0.16f * rb), (0.42f + 0.24f * rb) * a));
                    }
                    else if (charge > 0.001f)
                    {
                        if (!isOd)
                        {
                            float flowWave = _batteryFlow > 0f
                                ? (0.5f + 0.5f * MathF.Sin(t * 7.5f - (row + 1) * 1.35f))
                                : (0.5f + 0.5f * MathF.Sin(t * 11.5f + (row + 1) * 1.35f));
                            float coreMix = (0.06f * idleBreath) * (1f - fm) + (0.30f * flowWave) * fm;
                            _addGfx.AddFilledCircle(px, py, dot + 2.0f, 8, ThemeTokens.WithAlpha(CapGlowCol, (0.12f + 0.18f * idleBreath) * charge * a));
                            _alphaGfx.AddFilledCircle(px, py, dot + 1.1f, 8, ThemeTokens.WithAlpha(Color.Lerp(dotCol, Color.white, coreMix * 0.5f), 0.25f * charge * a));
                            _alphaGfx.AddFilledCircle(px, py, dot, 6, ThemeTokens.WithAlpha(Color.Lerp(dotCol, Color.white, coreMix), (0.35f + 0.65f * charge) * a));
                        }
                        else
                        {
                            float ba = (0.65f + 0.35f * odFlash) * a;
                            _alphaGfx.AddFilledCircle(px, py, dot + 1.2f, 6, ThemeTokens.WithAlpha(dotCol, 0.25f * charge * ba));
                            _alphaGfx.AddFilledCircle(px, py, dot, 6, ThemeTokens.WithAlpha(dotCol, (0.35f + 0.65f * charge) * ba));
                        }
                    }
                    else
                    {
                        _alphaGfx.AddRing(px, py, dot, 0.6f, 8, ThemeTokens.WithAlpha(dotCol, (isOd ? 0.28f + 0.42f * odFlash : 0.25f) * a));
                        float ag = (!destroyed && !isOd) ? _batteryAfterglow[col] : 0f;
                        if (ag > 0.01f)
                        {
                            float ag2 = ag * ag;
                            Color ac = new Color(0.85f + 0.15f * ag, 0.22f + 0.36f * ag, 0.08f + 0.10f * ag, 0.68f * ag2 * a);
                            _alphaGfx.AddFilledCircle(px, py, dot * (0.72f + 0.28f * ag), 6, ac);
                        }
                    }
                }
            }

            // Hub disk, ring, 4 crosshair ticks
            _alphaGfx.AddFilledCircle(CockpitCx, CockpitCy, CapHubRadius, 24, new Color(0.012f, 0.031f, 0.055f, 0.90f * a));
            if (isOd)
                _alphaGfx.AddFilledCircle(CockpitCx, CockpitCy, CapHubRadius, 24, ThemeTokens.WithAlpha(Crimson, (0.22f + 0.32f * odFlash) * a));
            else if (!destroyed && batFrac > 0.001f)
                _addGfx.AddRing(CockpitCx, CockpitCy, CapHubRadius, 3.0f, 24, ThemeTokens.WithAlpha(CapGlowCol, (0.14f + 0.22f * idleBreath) * a));

            _alphaGfx.AddRing(CockpitCx, CockpitCy, CapHubRadius, isOd ? 1.2f : 0.7f, 24,
                ThemeTokens.WithAlpha(dotCol, (isOd ? 0.55f + 0.45f * odFlash : 0.45f) * a));
            Color tickCol = ThemeTokens.WithAlpha(dotCol, (isOd ? 0.7f + 0.3f * odFlash : 0.6f) * a);
            for (int i = 0; i < 4; i++)
            {
                float ta = i * MathF.PI * 0.5f;
                _alphaGfx.AddLine(CockpitCx + MathF.Cos(ta) * CapHubRadius, CockpitCy + MathF.Sin(ta) * CapHubRadius,
                    CockpitCx + MathF.Cos(ta) * (CapHubRadius + 2.5f), CockpitCy + MathF.Sin(ta) * (CapHubRadius + 2.5f), 0.9f, tickCol);
            }

            _capValueText.color = ThemeTokens.WithAlpha(coreCol, a);
            if (!destroyed && odActive && s.Battery < 0f)
            {
                _capValueText.fontSize = 10;
                _capValueText.text = "OD";
            }
            else
            {
                int dispVal = destroyed ? 0 : Math.Max(0, Mathf.FloorToInt(s.Battery + 0.5f));
                _capValueText.fontSize = dispVal >= 10000 ? 7 : (dispVal >= 1000 ? 8 : 10);
                _capValueText.text = UnitsFormatter.FormatEnergyNumber(dispVal, 0);
            }
        }

        private void RenderWeaponRings(IRenderStateProvider state)
        {
            if (_primaryGauges.Count == 0 && _secondaryGauges.Count == 0) return;
            float a = _hudAlpha;
            bool destroyed = state.Ship?.IsDestroyed ?? false;
            // Both sides fill BOTTOM -> TOP: left 96°->264° (+Δ), right 84°->-84° (-Δ)
            DrawElectricGaugeSide(_primaryGauges, "p", (90f + WeaponHalfGapDeg) * Mathf.Deg2Rad, (270f - WeaponHalfGapDeg) * Mathf.Deg2Rad,
                new Color(0.14f, 0.76f, 1f), new Color(0.46f, 0.93f, 1f), new Color(0.90f, 0.99f, 1f), a, destroyed);
            DrawElectricGaugeSide(_secondaryGauges, "s", (90f - WeaponHalfGapDeg) * Mathf.Deg2Rad, (-90f + WeaponHalfGapDeg) * Mathf.Deg2Rad,
                new Color(1f, 0.64f, 0.14f), new Color(1f, 0.84f, 0.38f), new Color(1f, 0.97f, 0.80f), a, destroyed);
        }

        private void DrawElectricGaugeSide(List<WeaponGaugeEntry> list, string side, float aStart, float aEnd, Color cBase, Color cMid, Color cCore, float a, bool destroyed)
        {
            float totalSpan = aEnd - aStart;
            for (int ringIdx = 0; ringIdx < list.Count; ringIdx++)
            {
                var e = list[ringIdx];
                float r = WeaponRingBase + ringIdx * WeaponRingStep;
                string key = $"{side}:{ringIdx}:{e.Key}";
                float flash = _weaponStates.TryGetValue(key, out var st) ? Mathf.Clamp01(st.FlashTimer / WeaponFlashDur) : 0f;

                if (!e.IsCharges)
                {
                    DrawElectricTrack(r, aStart, aEnd, cBase, cMid, a);
                    if (!destroyed && e.Progress > 0.002f)
                        DrawElectricFill(r, aStart, aStart + totalSpan * Mathf.Clamp01(e.Progress), cBase, cMid, cCore, a, ringIdx, flash, e.Ready, !e.Ready);
                }
                else
                {
                    int n = Math.Max(1, e.MaxCharges);
                    float segSpan = totalSpan / n;
                    float gapMag = MathF.Min(2.2f * Mathf.Deg2Rad, MathF.Abs(segSpan) * 0.24f);
                    float signedGap = totalSpan >= 0f ? gapMag : -gapMag;
                    for (int seg = 1; seg <= n; seg++)
                    {
                        float s0 = aStart + (seg - 1) * segSpan + signedGap * 0.5f;
                        float s1 = aStart + seg * segSpan - signedGap * 0.5f;
                        DrawElectricTrack(r, s0, s1, cBase, cMid, a);
                        if (destroyed) continue;
                        if (seg <= e.Charges)
                            DrawElectricFill(r, s0, s1, cBase, cMid, cCore, a, ringIdx, (st.FlashSegment == seg || e.Charges >= n) ? flash : 0f, e.Charges >= n || seg == e.Charges, false);
                        else if (seg == e.Charges + 1 && e.Progress > 0.005f)
                            DrawElectricFill(r, s0, s0 + (s1 - s0) * Mathf.Clamp01(e.Progress), cBase, cMid, cCore, a * 0.78f, ringIdx, 0f, false, true);
                    }
                }
            }
        }

        private void DrawElectricTrack(float r, float a0, float a1, Color cBase, Color cMid, float a)
        {
            _alphaGfx.AddArc(CockpitCx, CockpitCy, r, a0, a1, WeaponRingThick, 18, new Color(cBase.r * 0.12f, cBase.g * 0.12f, cBase.b * 0.12f, 0.36f * a));
            float absSpan = MathF.Abs(a1 - a0);
            int dotCount = Math.Max(2, Mathf.FloorToInt(absSpan * r / 3.4f));
            for (int i = 1; i < dotCount; i++)
            {
                float ang = Mathf.Lerp(a0, a1, i / (float)dotCount);
                _alphaGfx.AddFilledCircle(CockpitCx + MathF.Cos(ang) * r, CockpitCy + MathF.Sin(ang) * r, 0.45f, 5, ThemeTokens.WithAlpha(cMid, 0.22f * a));
            }
        }

        private void DrawElectricFill(float r, float a0, float a1, Color cBase, Color cMid, Color cCore, float a, int ringIdx, float flash, bool isReady, bool headSpark)
        {
            float span = a1 - a0;
            float absSpan = MathF.Abs(span);
            if (absSpan <= 1e-4f) return;
            int steps = Math.Clamp(Mathf.CeilToInt(absSpan * r / 5f), 6, 36);
            float t = _animTime;
            float phase = ringIdx * 1.37f;

            _addGfx.AddArc(CockpitCx, CockpitCy, r, a0, a1, WeaponRingThick * (2.05f + 0.35f * flash + (isReady ? 0.25f : 0f)), steps,
                ThemeTokens.WithAlpha(Color.Lerp(cBase, cCore, 0.25f * flash), (0.20f + 0.22f * flash + (isReady ? 0.10f : 0f)) * a));

            var pts1 = new Vector2[steps + 1];
            var pts2 = new Vector2[steps + 1];
            for (int i = 0; i <= steps; i++)
            {
                float u = i / (float)steps;
                float ang = a0 + span * u;
                float w1 = MathF.Sin(absSpan * u * 20f - t * 9.5f + phase);
                float w2 = MathF.Sin(absSpan * u * 37f - t * 15.2f + phase * 1.7f);
                float w3 = MathF.Sin(absSpan * u * 61f + t * 11.4f - phase * 0.8f);
                float env = MathF.Sin(u * MathF.PI);
                float cs = MathF.Cos(ang), sn = MathF.Sin(ang);
                pts1[i] = new Vector2(CockpitCx + cs * (r + 1.24f * (0.65f * w1 + 0.35f * w2) * env), CockpitCy + sn * (r + 1.24f * (0.65f * w1 + 0.35f * w2) * env));
                pts2[i] = new Vector2(CockpitCx + cs * (r + 1.44f * (-0.55f * w2 + 0.45f * w3) * env), CockpitCy + sn * (r + 1.44f * (-0.55f * w2 + 0.45f * w3) * env));
            }
            _alphaGfx.AddArc(CockpitCx, CockpitCy, r, a0, a1, WeaponRingThick * 0.88f, steps,
                ThemeTokens.WithAlpha(Color.Lerp(cMid, cCore, flash * 0.70f + (isReady ? 0.25f : 0f)), 0.76f * a));
            _addGfx.AddPolyline(pts1, 1.35f, ThemeTokens.WithAlpha(Color.Lerp(cMid, cCore, 0.65f), (0.76f + 0.24f * flash) * a));
            _addGfx.AddPolyline(pts2, 0.95f, ThemeTokens.WithAlpha(cCore, (0.54f + 0.30f * flash) * a));

            float hc = MathF.Cos(a1), hs = MathF.Sin(a1);
            float hx = CockpitCx + hc * r, hy = CockpitCy + hs * r;
            if (headSpark)
            {
                _addGfx.AddSoftEllipse(hx, hy, 5.2f, 5.2f, ThemeTokens.WithAlpha(cMid, 0.56f * a), 10);
                _addGfx.AddFilledCircle(hx, hy, 1.5f, 8, ThemeTokens.WithAlpha(cCore, 0.96f * a));
            }
            else if (isReady)
            {
                _addGfx.AddFilledCircle(hx, hy, 1.5f, 8, ThemeTokens.WithAlpha(cCore, (0.55f + 0.35f * flash) * a));
            }
        }

        private void RenderReticle()
        {
            if (PauseOverlay.activeSelf || StageSummaryOverlay.activeSelf || GameOverOverlay.activeSelf) return;
            Mouse m = Mouse.current;
            if (m == null || Screen.width <= 0 || Screen.height <= 0) return;
            Vector2 mp = m.position.ReadValue();
            float vx = (mp.x / Screen.width) * 1280f;
            float vy = (1f - mp.y / Screen.height) * 720f;
            bool firing = m.leftButton.isPressed || m.rightButton.isPressed;
            Color rc = firing ? ThemeTokens.WarningBright : new Color(0.74f, 0.94f, 1f, 0.92f);
            // LÖVE2D style: r=7 circle + 4 ticks (9..12px), NO center dot
            _alphaGfx.AddRing(vx, vy, 7.0f, 1.2f, 20, rc);
            _alphaGfx.AddLine(vx - 12f, vy, vx - 9f, vy, 1.2f, rc);
            _alphaGfx.AddLine(vx + 9f, vy, vx + 12f, vy, 1.2f, rc);
            _alphaGfx.AddLine(vx, vy - 12f, vx, vy - 9f, 1.2f, rc);
            _alphaGfx.AddLine(vx, vy + 9f, vx, vy + 12f, 1.2f, rc);
        }

        private void RenderFeverBar(IRenderStateProvider state, float dt)
        {
            GladiatorScoreSystem g = state.Gladiator;
            if (g == null) return;

            float targetFill = 0f, targetActive = 0f, targetWarn = 0f, targetCd = 0f;
            if (g.FeverActive)
            {
                float rate = g.FeverAverageRate();
                targetFill = Mathf.Clamp01(rate / GladiatorScoreSystem.FeverSustainRate);
                targetActive = 1f;
                if (g.FeverDuration >= GladiatorScoreSystem.FeverMinDuration && rate < GladiatorScoreSystem.FeverSustainRate)
                    targetWarn = 1f;
            }
            else if (g.FeverCooldown > 0f)
                targetCd = Mathf.Clamp01(g.FeverCooldown / GladiatorScoreSystem.FeverCooldownDuration);
            else
                targetFill = Mathf.Clamp01(g.RecentPoints() / (float)GladiatorScoreSystem.FeverThreshold);

            if (targetFill > _feverPrevTarget + 0.015f)
            {
                _feverSurgeEnergy = MathF.Min(1f, _feverSurgeEnergy + MathF.Min(0.85f, (targetFill - _feverPrevTarget) * 2.4f));
                if (_feverSurgePos >= 0.85f || _feverSurgeEnergy < 0.2f) _feverSurgePos = 0f;
            }
            _feverPrevTarget = targetFill;
            _feverSurgePos = MathF.Min(1.3f, _feverSurgePos + dt * 1.9f);
            _feverSurgeEnergy *= MathF.Exp(-3.2f * dt);

            float omega = 9f, zeta = 0.84f;
            float acc = omega * omega * (targetFill - _feverDisplayFill) - 2f * zeta * omega * _feverFillVel;
            _feverFillVel += acc * MathF.Min(dt, 1f / 30f);
            _feverDisplayFill = Mathf.Clamp01(_feverDisplayFill + _feverFillVel * MathF.Min(dt, 1f / 30f));

            _feverDisplayCd = targetCd > 0f && _feverDisplayCd <= 0.001f ? targetCd : ThemeTokens.ExpLerp(_feverDisplayCd, targetCd, targetCd > 0f ? 16f : 18f, dt);
            _feverActiveMix = ThemeTokens.ExpLerp(_feverActiveMix, targetActive, 7f, dt);
            _feverWarnMix = ThemeTokens.ExpLerp(_feverWarnMix, targetWarn, 9f, dt);

            float xLeft = 640f - FeverWidth * 0.5f;
            bool isCd = g.FeverCooldown > 0f && !g.FeverActive;
            float railAlpha = isCd ? 0.16f : (0.28f + 0.10f * _feverActiveMix);
            Color rail = new Color(0.56f, 0.72f, 0.86f, railAlpha);

            _alphaGfx.AddGradientQuadH(xLeft - FeverWingWidth, FeverY - 0.5f, FeverWingWidth, 1f, Color.clear, rail);
            _alphaGfx.AddGradientQuadH(xLeft + FeverWidth, FeverY - 0.5f, FeverWingWidth, 1f, rail, Color.clear);
            _alphaGfx.AddLine(xLeft, FeverY, xLeft + FeverWidth, FeverY, 1f, rail);

            if (!isCd)
            {
                _addGfx.AddSoftEllipse(xLeft, FeverY, 4f, 4f, new Color(0.36f, 0.74f, 1f, 0.34f), 12);
                _addGfx.AddSoftEllipse(xLeft + FeverWidth, FeverY, 4f, 4f, new Color(0.36f, 0.74f, 1f, 0.28f), 12);
                _alphaGfx.AddFilledCircle(xLeft, FeverY, 1.15f, 8, new Color(0.74f, 0.90f, 1f, 0.72f));
                _alphaGfx.AddFilledCircle(xLeft + FeverWidth, FeverY, 1.15f, 8, new Color(0.74f, 0.90f, 1f, 0.72f));

                if (_feverDisplayFill > 0.004f)
                {
                    Color cDeep = Color.Lerp(new Color(0.16f, 0.44f, 0.76f), new Color(0.84f, 0.42f, 0.12f), _feverActiveMix);
                    Color cGlow = Color.Lerp(new Color(0.36f, 0.74f, 1f), new Color(1f, 0.72f, 0.24f), _feverActiveMix);
                    Color cWhite = Color.Lerp(new Color(0.94f, 0.99f, 1f), new Color(1f, 0.97f, 0.86f), _feverActiveMix);
                    if (_feverWarnMix > 0.005f)
                    {
                        cDeep = Color.Lerp(cDeep, new Color(0.70f, 0.14f, 0.26f), _feverWarnMix);
                        cGlow = Color.Lerp(cGlow, new Color(0.98f, 0.30f, 0.44f), _feverWarnMix);
                        cWhite = Color.Lerp(cWhite, new Color(1f, 0.88f, 0.90f), _feverWarnMix);
                    }
                    float breathe = _feverActiveMix > 0.5f ? (0.82f + 0.18f * MathF.Sin(_animTime * 13f)) : (0.88f + 0.12f * MathF.Sin(_animTime * 3f));
                    float fw = MathF.Max(4f, FeverWidth * _feverDisplayFill);
                    Vector2 tip = _addGfx.AddMultiBandWaveRibbon(xLeft, FeverY, fw, 6f + 3f * _feverActiveMix, _animTime, cDeep, 0.32f * breathe, 24);
                    _addGfx.AddMultiBandWaveRibbon(xLeft, FeverY, fw, 2.4f + _feverActiveMix, _animTime, cGlow, 0.62f * breathe, 24);
                    _addGfx.AddMultiBandWaveRibbon(xLeft, FeverY, fw, 0.95f + 0.25f * _feverActiveMix, _animTime, cWhite, 0.96f, 24);
                    _addGfx.AddAnamorphicFlare(tip.x, tip.y, 13f + 7f * _feverActiveMix, 6f + 3f * _feverActiveMix, 0.58f * breathe, 4.2f, 2.6f, 0.94f, 0f, 0f, 0f, 2.2f, 10f + 6f * _feverActiveMix, 0.62f * breathe, cGlow);
                }
            }
            else
            {
                _alphaGfx.AddRoundedRect(xLeft, FeverY - 1f, FeverWidth, 2f, 1f, new Color(0.04f, 0.07f, 0.11f, 0.72f));
                if (_feverDisplayCd > 0.004f)
                {
                    float ovW = MathF.Max(3f, FeverWidth * _feverDisplayCd);
                    float blink = 0.18f + 0.82f * (0.5f + 0.5f * MathF.Sin(_animTime * 13.5f));
                    _alphaGfx.AddRoundedRect(xLeft, FeverY - 1f, ovW, 2f, 1f, new Color(0.46f, 0.56f, 0.66f, 0.72f * blink));
                    _alphaGfx.AddFilledCircle(xLeft + ovW, FeverY, 1.1f, 6, new Color(0.70f, 0.80f, 0.90f, 0.62f * blink));
                }
            }
        }

        private void RenderWaveBanner(IRenderStateProvider state, float dt)
        {
            bool isBossStage = state.Stage != null && state.Stage.HasBossEncounter;
            int curWave = state.Enemies?.CurrentWave ?? 0;
            if (isBossStage || (state.Bosses != null && state.Bosses.HasActiveBoss))
            {
                _waveBannerActive = false;
                return;
            }
            if (curWave > 0 && curWave != _lastWaveNumber)
            {
                _lastWaveNumber = curWave;
                _waveBannerActive = true;
                _waveBannerElapsed = 0f;
                _waveBannerStr = $"WAVE #{curWave}";
                VectorGlyphs.BuildSegments(_waveBannerStr, 640f, 309.6f, 54f, 14f, _waveSegs, out _waveTotalW, out _waveTotalLen);
            }
            if (!_waveBannerActive || _waveSegs.Count == 0) return;

            _waveBannerElapsed += dt;
            if (_waveBannerElapsed >= WaveTotalDur) { _waveBannerActive = false; return; }

            float t = _waveBannerElapsed;
            float tTraceEnd = WaveApproachDur + WaveTraceDur;
            float tHoldEnd = tTraceEnd + WaveHoldDur;
            float globalAlpha = t >= tHoldEnd ? (1f - Mathf.SmoothStep(0f, 1f, Mathf.Clamp01((t - tHoldEnd) / WaveFadeDur))) : 1f;
            float breathe = 0.88f + 0.12f * MathF.Sin(t * 4.5f);
            float midDist = _waveTotalLen * 0.5f;
            float cy = 309.6f + (t >= tHoldEnd ? -4f * (1f - globalAlpha) : 0f);
            float yOff = cy - 309.6f;

            float leftD = 0f, rightD = _waveTotalLen;
            if (t >= WaveApproachDur && t < tTraceEnd)
            {
                float tp = Mathf.Clamp01((t - WaveApproachDur) / WaveTraceDur);
                leftD = tp * midDist;
                rightD = _waveTotalLen - tp * (_waveTotalLen - midDist);
            }
            else if (t >= tTraceEnd) { leftD = midDist; rightD = midDist; }

            if (t >= WaveApproachDur)
            {
                for (int i = 0; i < _waveSegs.Count; i++)
                {
                    var s = _waveSegs[i];
                    if (s.d1 <= leftD || s.d0 >= rightD)
                        DrawHollowWaveSeg(s.a, s.b, yOff, globalAlpha, breathe);
                    else
                    {
                        float len = MathF.Max(1e-4f, s.d1 - s.d0);
                        if (leftD > s.d0) DrawHollowWaveSeg(s.a, Vector2.Lerp(s.a, s.b, (leftD - s.d0) / len), yOff, globalAlpha, breathe);
                        if (rightD < s.d1) DrawHollowWaveSeg(Vector2.Lerp(s.a, s.b, (rightD - s.d0) / len), s.b, yOff, globalAlpha, breathe);
                    }
                }
            }

            // Dual comet heads sweeping inward during approach & trace
            if (t < WaveApproachDur)
            {
                float apT = Mathf.Clamp01(t / WaveApproachDur);
                Vector2 lEnd = _waveSegs[0].a;
                Vector2 rEnd = _waveSegs[_waveSegs.Count - 1].b;
                DrawComet(new Vector2(lEnd.x - 300f, lEnd.y + yOff), new Vector2(lEnd.x, lEnd.y + yOff), apT, globalAlpha);
                DrawComet(new Vector2(rEnd.x + 300f, rEnd.y + yOff), new Vector2(rEnd.x, rEnd.y + yOff), apT, globalAlpha);
            }
            else if (t < tTraceEnd)
            {
                Vector2 lp = SampleWavePos(leftD) + new Vector2(0f, yOff);
                Vector2 rp = SampleWavePos(rightD) + new Vector2(0f, yOff);
                _addGfx.AddAnamorphicFlare(lp.x, lp.y, 20f, 20f, 0.72f * globalAlpha, 6f, 6f, 0.96f * globalAlpha, 44f, 3.2f, 0.68f * globalAlpha, 3.2f, 36f, 0.68f * globalAlpha, ThemeTokens.IceGlow);
                _addGfx.AddAnamorphicFlare(rp.x, rp.y, 20f, 20f, 0.72f * globalAlpha, 6f, 6f, 0.96f * globalAlpha, 44f, 3.2f, 0.68f * globalAlpha, 3.2f, 36f, 0.68f * globalAlpha, ThemeTokens.IceGlow);
            }
        }

        private void DrawHollowWaveSeg(Vector2 a, Vector2 b, float yOff, float globalAlpha, float breathe)
        {
            _addGfx.AddLine(a.x, a.y + yOff, b.x, b.y + yOff, 5.2f, ThemeTokens.WithAlpha(ThemeTokens.IceDeep, 0.28f * breathe * globalAlpha));
            _addGfx.AddLine(a.x, a.y + yOff, b.x, b.y + yOff, 2.7f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f * breathe * globalAlpha));
            _alphaGfx.AddLine(a.x, a.y + yOff, b.x, b.y + yOff, 1.35f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.96f * globalAlpha));
            _addGfx.AddLine(a.x, a.y + yOff, b.x, b.y + yOff, 0.95f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.62f * globalAlpha));
        }

        private void DrawComet(Vector2 start, Vector2 end, float headT, float alpha)
        {
            Vector2 h = Vector2.Lerp(start, end, headT);
            Vector2 tail = Vector2.Lerp(start, end, MathF.Max(0f, headT - 0.38f));
            _addGfx.AddLine(tail.x, tail.y, h.x, h.y, 3.6f, ThemeTokens.WithAlpha(ThemeTokens.IceDeep, 0.34f * alpha));
            _addGfx.AddLine(tail.x, tail.y, h.x, h.y, 1.6f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.90f * alpha));
            _addGfx.AddAnamorphicFlare(h.x, h.y, 18f, 18f, 0.72f * alpha, 5.5f, 5.5f, 0.96f * alpha, 38f, 2.8f, 0.64f * alpha, 2.8f, 30f, 0.64f * alpha, ThemeTokens.IceGlow);
        }

        private Vector2 SampleWavePos(float dist)
        {
            for (int i = 0; i < _waveSegs.Count; i++)
            {
                var s = _waveSegs[i];
                if (dist <= s.d1)
                    return Vector2.Lerp(s.a, s.b, Mathf.Clamp01((dist - s.d0) / MathF.Max(1e-4f, s.d1 - s.d0)));
            }
            return _waveSegs[_waveSegs.Count - 1].b;
        }

        private void SetWarpVisorVisible(bool v)
        {
            _warpHeaderLeft.gameObject.SetActive(v);
            _warpHeaderRight.gameObject.SetActive(v);
            _warpStageText.gameObject.SetActive(v);
            _warpProgressLabel.gameObject.SetActive(v);
            _warpSubLeft.gameObject.SetActive(v);
            _warpSubRight.gameObject.SetActive(v);
        }

        private void RenderWarpHud(IRenderStateProvider state)
        {
            StageTransitionState tr = state.Transition;
            bool warping = tr != null && tr.WarpActive;
            bool selecting = tr != null && tr.GatesActive;
            SetWarpVisorVisible(warping);
            _warpGatePrompt.gameObject.SetActive(selecting);
            _warpBossWarn.gameObject.SetActive(selecting && state.Stage != null && (state.Stage.Number + 1) % 3 == 0);

            if (warping)
            {
                const float w = 496f, h = 70f, halfW = 248f, inset = 38f, halfBot = 210f, topTip = 2.5f, shelfY = 66f, shelfHalf = 92f;
                float cx = 640f, topY = 18f;
                float prog = Mathf.Clamp01(tr.TotalWarpDuration > 0f ? tr.WarpElapsed / tr.TotalWarpDuration : 0f);
                float sf = Mathf.Clamp01(tr.WarpSpeedFactorValue);
                bool aligning = tr.WarpPhase == "align";

                // 9-layer inverted-trapezoid glass visor matching warp_hud.lua
                _alphaGfx.AddSoftEllipse(cx, topY + h * 0.52f, w * 0.64f, 74f, ThemeTokens.WithAlpha(ThemeTokens.BgDeep, 0.42f), 28);
                _alphaGfx.AddQuadColors(cx - halfW, topY, cx + halfW, topY, cx + halfBot, topY + h, cx - halfBot, topY + h,
                    new Color(0.036f, 0.072f, 0.128f, 0.86f), new Color(0.036f, 0.072f, 0.128f, 0.86f),
                    new Color(0.022f, 0.044f, 0.082f, 0.90f), new Color(0.022f, 0.044f, 0.082f, 0.90f));
                _alphaGfx.AddGradientQuadH(cx - halfW - 60f, topY - 0.5f, 60f, 1f, Color.clear, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.36f));
                _alphaGfx.AddGradientQuadH(cx + halfW, topY - 0.5f, 60f, 1f, ThemeTokens.WithAlpha(ThemeTokens.RailLine, 0.36f), Color.clear);

                var pts = new[]
                {
                    new Vector2(cx - 88f, topY + 5f), new Vector2(cx - 93f, topY), new Vector2(cx - halfW, topY),
                    new Vector2(cx - halfW, topY + topTip), new Vector2(cx - halfBot, topY + h), new Vector2(cx - shelfHalf - 4f, topY + h),
                    new Vector2(cx - shelfHalf, topY + shelfY), new Vector2(cx + shelfHalf, topY + shelfY),
                    new Vector2(cx + shelfHalf + 4f, topY + h), new Vector2(cx + halfBot, topY + h), new Vector2(cx + halfW, topY + topTip),
                    new Vector2(cx + halfW, topY), new Vector2(cx + 93f, topY), new Vector2(cx + 88f, topY + 5f)
                };
                _addGfx.AddPolyline(pts, 4.2f, ThemeTokens.WithAlpha(ThemeTokens.IceDeep, 0.32f));
                _addGfx.AddPolyline(pts, 2.0f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.48f));
                _alphaGfx.AddPolyline(pts, 1.15f, ThemeTokens.WithAlpha(ThemeTokens.IceBright, 0.94f));

                // Embedded progress bar + specular glint sweep
                float trkW = (shelfHalf - 6f) * 2f;
                float trkX = cx - trkW * 0.5f, trkY = topY + shelfY + 2f;
                _alphaGfx.AddRoundedRect(trkX, trkY, trkW, 2f, 1f, ThemeTokens.WithAlpha(ThemeTokens.IceDeep, 0.34f));
                float fillW = trkW * Mathf.Clamp01(aligning ? prog * 0.08f : 0.08f + 0.92f * prog);
                _addGfx.AddRoundedRect(trkX, trkY - 0.4f, fillW, 2.6f, 1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.56f));
                _addGfx.AddRoundedRect(trkX, trkY + 0.2f, fillW, 1.4f, 0.7f, ThemeTokens.WithAlpha(ThemeTokens.IceWhite, 0.94f));
                float gx = trkX + ((_animTime * 160f) % trkW);
                _addGfx.AddFeatheredBeamH(gx - 32f, topY + shelfY, 64f, 2f, 0.5f, ThemeTokens.IceWhite, 0.52f);
                _addGfx.AddAnamorphicFlare(cx - halfW, topY, 14f, 6.5f, 0.45f, 2.8f, 1.8f, 0.85f, 52f, 2.4f, 0.55f, 1.6f, 11f, 0.48f, ThemeTokens.IceGlow);
                _addGfx.AddAnamorphicFlare(cx + halfW, topY, 14f, 6.5f, 0.45f, 2.8f, 1.8f, 0.85f, 52f, 2.4f, 0.55f, 1.6f, 11f, 0.48f, ThemeTokens.IceGlow);

                _warpHeaderRight.text = aligning ? "VECTOR LOCK" : $"{0.2f + sf * 9.8f:0.0}c";
                _warpStageText.text = $"STAGE {tr.NextStageNumber:00}";
                _warpSubLeft.text = tr.IsEntryWarp ? "ARENA ENTRY" : (aligning ? "VECTOR ALIGN" : "STARLIGHT TRANSIT");
                _warpSubRight.text = tr.IsEntryWarp ? (prog >= 0.78f ? "SYSTEM ONLINE" : "SYSTEM SYNC...") : (tr.SelectedGate?.Reward != null ? (_loc != null ? _loc.Pick(tr.SelectedGate.Reward.TitleEn, tr.SelectedGate.Reward.TitleKo) : tr.SelectedGate.Reward.TitleEn) : "NEXT SECTOR");
            }
            else if (selecting)
            {
                _alphaGfx.AddRoundedRect(640f - 250f, 96f, 500f, 28f, 6f, new Color(0.025f, 0.055f, 0.105f, 0.84f));
                _alphaGfx.AddRoundedRectOutline(640f - 250f, 96f, 500f, 28f, 6f, 1.1f, ThemeTokens.WithAlpha(ThemeTokens.IceGlow, 0.72f));
                _warpGatePrompt.text = _loc != null ? _loc.Pick("SECTOR CLEARED · FLY INTO A WARP GATE", "섹터 클리어 · 워프 게이트로 진입하세요") : "FLY INTO A WARP GATE";
                if (_warpBossWarn.gameObject.activeSelf)
                {
                    _alphaGfx.AddRoundedRect(640f - 170f, 136f, 340f, 24f, 6f, new Color(0.24f, 0.04f, 0.06f, 0.86f));
                    _alphaGfx.AddRoundedRectOutline(640f - 170f, 136f, 340f, 24f, 6f, 1.1f, new Color(1f, 0.34f, 0.28f, 0.86f));
                    _warpBossWarn.text = _loc != null ? _loc.Pick("⚠ BOSS SECTOR AHEAD", "⚠ 다음 섹터: 보스 출현 경고") : "⚠ BOSS SECTOR AHEAD";
                }
            }
        }

        private void RenderWarpGateCards(IRenderStateProvider state)
        {
            StageTransitionState tr = state.Transition;
            bool show = tr != null && tr.GatesActive && tr.Gates.Count > 0;
            for (int i = 0; i < 3; i++)
            {
                bool active = show && i < tr.Gates.Count;
                _gateShortTexts[i].gameObject.SetActive(active);
                _gateTitleTexts[i].gameObject.SetActive(active);
                _gateSubTexts[i].gameObject.SetActive(active);
                if (!active) continue;

                var gate = tr.Gates[i];
                var rw = gate.Reward;
                Color rc = rw != null ? new Color(rw.R, rw.G, rw.B, 1f) : Cyan;
                const float cw = 196f, ch = 62f;
                Vector2 gScreen = WorldToVirtual(state, gate.Position);
                bool horiz = gate.Edge == "top" || gate.Edge == "bottom";
                float cx = Mathf.Clamp(gScreen.x - (horiz ? 0f : gate.OutwardDir.X * 124f), cw * 0.5f + 16f, 1280f - cw * 0.5f - 16f);
                float cy = Mathf.Clamp(gScreen.y + (horiz ? gate.OutwardDir.Y * 72f : 0f), ch * 0.5f + 16f, 720f - ch * 0.5f - 16f);
                float x = cx - cw * 0.5f, y = cy - ch * 0.5f;

                _alphaGfx.AddRoundedRect(x, y, cw, ch, 6f, new Color(0.025f, 0.055f, 0.10f, 0.88f));
                _alphaGfx.AddQuad(x, y + 6f, 3f, ch - 12f, rc);
                _addGfx.AddRoundedRectOutline(x, y, cw, ch, 6f, 1.8f, ThemeTokens.WithAlpha(rc, 0.45f));
                _alphaGfx.AddRoundedRectOutline(x, y, cw, ch, 6f, 1.1f, ThemeTokens.WithAlpha(rc, 0.88f));

                PositionAnchoredText(_gateShortTexts[i], x + 100f, y + 13f);
                PositionAnchoredText(_gateTitleTexts[i], x + 100f, y + 31f);
                PositionAnchoredText(_gateSubTexts[i], x + 100f, y + 48f);
                _gateShortTexts[i].color = rc;
                _gateShortTexts[i].text = $"WARP  /  {rw?.ShortLabel ?? "NEXT"}";
                _gateTitleTexts[i].text = rw != null ? (_loc != null ? _loc.Pick(rw.TitleEn, rw.TitleKo) : rw.TitleEn) : "NEXT SECTOR";
                _gateSubTexts[i].text = rw != null ? (_loc != null ? _loc.Pick(rw.SubtitleEn, rw.SubtitleKo) : rw.SubtitleEn) : "";
            }
        }

        private void RenderStageClearBanner(IRenderStateProvider state)
        {
            StageTransitionState tr = state.Transition;
            bool show = tr != null && tr.ClearBannerActive && !StageSummaryOverlay.activeSelf;
            _clearBannerTitle.gameObject.SetActive(show);
            _clearBannerSub.gameObject.SetActive(show);
            if (!show) return;

            float p = Mathf.Clamp01(tr.ClearElapsed / 0.30f);
            float a = p * (1f - Mathf.Clamp01((tr.ClearElapsed - StageTransitionState.ClearHoldDuration) / 0.35f));
            if (a <= 0.01f) { _clearBannerTitle.gameObject.SetActive(false); _clearBannerSub.gameObject.SetActive(false); return; }

            const float bw = 620f, bh = 128f;
            float bx = 640f - bw * 0.5f, by = 360f - bh * 0.5f;
            _addGfx.AddRing(640f, 360f, 90f + tr.ClearElapsed * 240f, 3.0f, 48, new Color(1f, 0.86f, 0.36f, 0.28f * a));
            _alphaGfx.AddRoundedRect(bx, by, bw, bh, 8f, new Color(0.024f, 0.046f, 0.088f, 0.86f * a));
            _alphaGfx.AddRoundedRectOutline(bx, by, bw, bh, 8f, 1.8f, new Color(1f, 0.84f, 0.34f, 0.88f * a));
            _addGfx.AddFeatheredBeamH(bx - 60f, 360f, 70f, 2f, 0.5f, Cyan, 0.72f * a);
            _addGfx.AddFeatheredBeamH(bx + bw - 10f, 360f, 70f, 2f, 0.5f, Cyan, 0.72f * a);

            float rem = 1f - Mathf.Clamp01(tr.ClearElapsed / StageTransitionState.ClearHoldDuration);
            _alphaGfx.AddQuad(bx + 60f, by + bh - 12f, (bw - 120f) * rem, 3f, new Color(1f, 0.84f, 0.34f, 0.90f * a));
            _clearBannerTitle.color = new Color(1f, 0.90f, 0.44f, a);
            _clearBannerSub.color = ThemeTokens.WithAlpha(ThemeTokens.IceBright, a);
            _clearBannerSub.text = _loc != null
                ? string.Format(_loc.Pick("STAGE {0} SECURED", "스테이지 {0} 확보 완료"), tr.ClearedStageNumber)
                : $"STAGE {tr.ClearedStageNumber} SECURED";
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
                _bossIntroTimer = 0f;
                for (int i = 0; i < _bossPartTexts.Length; i++) _bossPartTexts[i]?.gameObject.SetActive(false);
                _bossWarnTagText.gameObject.SetActive(false);
                _bossWarnNameText.gameObject.SetActive(false);
                _bossWarnSubText.gameObject.SetActive(false);
                return;
            }

            BossHudState hud = bosses.Active.GetHudState();
            if (_lastBossId != hud.Id)
            {
                _lastBossId = hud.Id;
                _bossIntroTimer = BossIntroDuration;
                _bossTrailRatio = hud.MaxHp > 0f ? Mathf.Clamp01(hud.Hp / hud.MaxHp) : 1f;
            }
            if (_bossIntroTimer > 0f) _bossIntroTimer = MathF.Max(0f, _bossIntroTimer - dt);

            float targetRatio = hud.MaxHp > 0f ? Mathf.Clamp01(hud.Hp / hud.MaxHp) : 0f;
            _bossTrailRatio = targetRatio > _bossTrailRatio ? targetRatio : ThemeTokens.ExpLerp(_bossTrailRatio, targetRatio, 3.2f, dt);

            float shipScreenY = WorldToVirtual(state, state.Ship.Position).y;
            _bossAlpha = ThemeTokens.ExpLerp(_bossAlpha, shipScreenY < 125f ? 0.32f : 0.94f, 10f, dt);

            const float barW = 480f, barH = 11f, barY = 38f;
            float bx = 640f - barW * 0.5f;
            Color acc = new Color(hud.R, hud.G, hud.B, 1f);

            _alphaGfx.AddRoundedRect(bx - 2f, barY - 2f, barW + 4f, barH + 4f, 4f, new Color(0.020f, 0.036f, 0.064f, 0.86f * _bossAlpha));
            if (_bossTrailRatio > 0.001f)
                _alphaGfx.AddRoundedRect(bx, barY, barW * _bossTrailRatio, barH, 2f, new Color(1f, 0.90f, 0.68f, 0.45f * _bossAlpha));
            if (targetRatio > 0.001f)
            {
                float fillW = MathF.Max(3f, barW * targetRatio);
                _alphaGfx.AddRoundedRect(bx, barY, fillW, barH, 2f, ThemeTokens.WithAlpha(acc, 0.92f * _bossAlpha));
                _alphaGfx.AddRoundedRect(bx, barY, fillW, 3f, 1f, new Color(1f, 1f, 1f, 0.30f * _bossAlpha));
            }
            _alphaGfx.AddRoundedRectOutline(bx - 2f, barY - 2f, barW + 4f, barH + 4f, 4f, 1.2f, ThemeTokens.WithAlpha(acc, 0.78f * _bossAlpha));

            if (hud.PhaseMarkers != null)
            {
                for (int i = 0; i < hud.PhaseMarkers.Length; i++)
                {
                    float mx = bx + barW * hud.PhaseMarkers[i];
                    _alphaGfx.AddLine(mx, barY - 2f, mx, barY + barH + 2f, 1.4f, new Color(0.95f, 0.98f, 1f, 0.65f * _bossAlpha));
                }
            }

            PositionAnchoredText(_bossNameText, bx + 140f, barY - 11f);
            _bossNameText.color = new Color(0.96f, 0.98f, 1f, 0.96f * _bossAlpha);
            _bossNameText.text = hud.Name;
            PositionAnchoredText(_bossStateText, bx + barW - 120f, barY - 11f);
            _bossStateText.color = ThemeTokens.WithAlpha(acc, 0.92f * _bossAlpha);
            _bossStateText.text = LocalizeBossState(hud.StateLabel);

            int count = hud.Parts.Count;
            float chipW = count >= 4 ? 128f : 158f;
            float chipH = 20f, gap = 8f;
            float startX = 640f - (count * chipW + Math.Max(0, count - 1) * gap) * 0.5f;
            float cy = barY + barH + 7f;
            bool isCitadel = hud.GimmickType == "citadel";
            for (int i = 0; i < _bossPartTexts.Length; i++)
            {
                if (i >= count) { _bossPartTexts[i]?.gameObject.SetActive(false); continue; }
                var p = hud.Parts[i];
                float x = startX + i * (chipW + gap);
                bool broken = p.Destroyed;
                float pr = !broken && p.MaxHp > 0f ? Mathf.Clamp01(p.Hp / p.MaxHp) : 0f;
                _alphaGfx.AddRoundedRect(x, cy, chipW, chipH, 4f, new Color(0.025f, 0.042f, 0.072f, (broken ? 0.45f : 0.82f) * _bossAlpha));
                if (!broken && pr > 0f)
                    _alphaGfx.AddRoundedRect(x + 1f, cy + chipH - 4f, MathF.Max(2f, (chipW - 2f) * pr), 3f, 1f, ThemeTokens.WithAlpha(acc, 0.28f * _bossAlpha));
                _alphaGfx.AddRoundedRectOutline(x, cy, chipW, chipH, 4f, 1.0f,
                    broken ? new Color(0.42f, 0.28f, 0.28f, 0.48f * _bossAlpha) : ThemeTokens.WithAlpha(acc, 0.72f * _bossAlpha));

                Text pt = _bossPartTexts[i];
                pt.gameObject.SetActive(true);
                PositionAnchoredText(pt, x + chipW * 0.5f, cy + chipH * 0.5f);
                string status = broken ? (_loc != null ? (isCitadel ? _loc.Pick(" [OVR]", " [과부하]") : _loc.Pick(" [BRK]", " [파괴]")) : (isCitadel ? " [OVR]" : " [BRK]")) : "";
                pt.text = $"{LocalizeBossPart(p.Id, p.Label)}{status}";
                pt.color = broken ? new Color(0.62f, 0.54f, 0.56f, 0.60f * _bossAlpha) : new Color(0.90f, 0.96f, 1f, 0.95f * _bossAlpha);
                if (_loc != null) UiTheme.ApplyLocaleFont(_loc, pt);
            }

            // 2.2s Boss Intro Warning Banner (540x74 at y=148)
            bool showWarn = _bossIntroTimer > 0f;
            _bossWarnTagText.gameObject.SetActive(showWarn);
            _bossWarnNameText.gameObject.SetActive(showWarn);
            _bossWarnSubText.gameObject.SetActive(showWarn);
            if (showWarn)
            {
                float el = BossIntroDuration - _bossIntroTimer;
                float ba = MathF.Min(Mathf.Clamp01(el / 0.28f), Mathf.Clamp01(_bossIntroTimer / 0.45f));
                float pulse = 0.65f + 0.35f * MathF.Sin(_animTime * 14f);
                _alphaGfx.AddRoundedRect(640f - 270f, 148f, 540f, 74f, 8f, new Color(0.06f, 0.02f, 0.04f, 0.86f * ba));
                _alphaGfx.AddRoundedRectOutline(640f - 270f, 148f, 540f, 74f, 8f, 1.8f, ThemeTokens.WithAlpha(acc, 0.88f * pulse * ba));
                _bossWarnTagText.color = new Color(1f, 0.38f, 0.28f, 0.95f * pulse * ba);
                _bossWarnTagText.text = _loc != null ? _loc.Get("boss.hud.warningBanner", _loc.Pick("WARNING // CAPITAL CLASS DETECTED", "경고 // 기함급 개체 출현")) : "WARNING // BOSS DETECTED";
                _bossWarnNameText.color = new Color(0.98f, 0.99f, 1f, ba);
                _bossWarnNameText.text = hud.Name;
                _bossWarnSubText.color = ThemeTokens.WithAlpha(acc, 0.92f * ba);
                _bossWarnSubText.text = hud.Subtitle ?? "";
            }
        }

        private void RenderFloatingPopups(IRenderStateProvider state)
        {
            var popups = state.Gladiator?.Popups;
            int n = popups != null ? Math.Min(popups.Count, MaxPopupPool) : 0;
            for (int i = 0; i < MaxPopupPool; i++)
            {
                if (i >= n) { _popupTexts[i].gameObject.SetActive(false); continue; }
                ScorePopup p = popups[i];
                float u = p.Duration > 0f ? Mathf.Clamp01(p.Age / p.Duration) : 1f;
                float alpha = (1f - u * u);
                float rise = (1f - (1f - u) * (1f - u)) * GladiatorScoreSystem.PopupRise;
                Vector2 sp = WorldToVirtual(state, p.Position);
                float px = sp.x, py = sp.y - rise;
                Color c = p.Fever ? new Color(1f, 0.86f, 0.28f, alpha)
                    : (p.Category == ScoreCategory.Destroy ? new Color(1f, 0.94f, 0.84f, alpha) : new Color(0.56f, 0.95f, 1f, alpha));

                // Minimal vector category icon
                if (p.Category == ScoreCategory.Destroy)
                    _alphaGfx.AddHollowDiamond(px - 8f, py, 4f, 1.1f, c);
                else if (p.Category == ScoreCategory.MissileDodge)
                    _alphaGfx.AddTriangle(px - 12f, py + 3f, px - 4f, py + 3f, px - 8f, py - 4f, c, c, c);
                else
                    _alphaGfx.AddRing(px - 8f, py, 3.8f, 1.1f, 8, c);

                Text txt = _popupTexts[i];
                txt.gameObject.SetActive(true);
                PositionAnchoredText(txt, px + 60f, py);
                txt.color = c;
                txt.text = p.Fever ? $"+{p.Points} x2" : $"+{p.Points}";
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
                    $"Reason: {rep.ClearReason}    Score: {rep.CombatScore:N0}\n" +
                    $"Destroy: {rep.Destroy.Count} (+{rep.Destroy.Points})    Dodge: {rep.MissileDodge.Count} (+{rep.MissileDodge.Points})\n" +
                    $"Aerobatics: {rep.Aerobatics.Count} (+{rep.Aerobatics.Points})    Fever Bonus: +{rep.FeverBonus}\n" +
                    $"Accuracy: x{rep.AccuracyMultiplier:0.00}    Stage Mult: x{rep.StageMultiplier:0.00}\n" +
                    $"FINAL STAGE POINTS: {rep.FinalPoints:N0}";
            }
            if (GameOverOverlay.activeSelf)
            {
                int stageNum = state.Stage?.Number ?? 1;
                int score = state.Gladiator?.CombatScore ?? 0;
                _gameOverSummary.text = $"Stage {stageNum} Reached\nFinal Score: {score:N0}\nKills: {state.Enemies?.Kills ?? 0}";
            }
        }

        private static float ShatterHash(float n)
        {
            float v = MathF.Sin(n * 12.9898f + 78.233f) * 43758.5453f;
            return v - MathF.Floor(v);
        }

        private static Vector2 WorldToVirtual(IRenderStateProvider state, Vec2 worldPos)
            => new Vector2(640f + (worldPos.X - state.CameraCenter.X), 360f - (worldPos.Y - state.CameraCenter.Y));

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
            if (_loc == null || string.IsNullOrEmpty(stateLabel)) return stateLabel ?? "";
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
            rt.anchorMin = Vector2.zero; rt.anchorMax = Vector2.one;
            rt.offsetMin = Vector2.zero; rt.offsetMax = Vector2.zero;
            var vg = go.GetComponent<VectorCanvasGraphic>();
            vg.VirtualSizeOverride = new Vector2(1280f, 720f);
            vg.SetAdditive(additive);
            return vg;
        }

        private static Text CreateAnchoredText(Transform parent, string name, string content, int fontSize, Color col, float vx, float vy, float w, float h, TextAnchor align)
        {
            return UiTheme.CreateText(parent, name, content, fontSize, col, align,
                new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                new Vector2((vx - 640f) - w * 0.5f, (360f - vy) - h * 0.5f),
                new Vector2((vx - 640f) + w * 0.5f, (360f - vy) + h * 0.5f));
        }

        private static void PositionAnchoredText(Text txt, float vx, float vy)
        {
            RectTransform rt = txt.rectTransform;
            float w = rt.sizeDelta.x, h = rt.sizeDelta.y;
            rt.offsetMin = new Vector2((vx - 640f) - w * 0.5f, (360f - vy) - h * 0.5f);
            rt.offsetMax = new Vector2((vx - 640f) + w * 0.5f, (360f - vy) + h * 0.5f);
        }

        private static void DecorateModalGlass(Transform box, float w, float h, Color accent)
        {
            var vg = CreateVectorLayer(box, "ModalChrome", additive: false);
            vg.VirtualSizeOverride = new Vector2(w, h);
            vg.AddRoundedRect(0f, 0f, w, h, 8f, new Color(0.028f, 0.056f, 0.104f, 0.94f));
            vg.AddRoundedRectOutline(0f, 0f, w, h, 8f, 1.3f, ThemeTokens.WithAlpha(accent, 0.65f));
            vg.AddQuad(w * 0.5f - 26f, 0f, 52f, 2f, accent);
            vg.AddLine(w - 18f, 8f, w - 8f, 8f, 1.2f, ThemeTokens.WithAlpha(accent, 0.72f));
            vg.AddLine(w - 8f, 8f, w - 8f, 18f, 1.2f, ThemeTokens.WithAlpha(accent, 0.72f));
            vg.Commit();
            vg.transform.SetAsFirstSibling();
        }

        private GameObject BuildPauseOverlay(Transform rootRt)
        {
            var overlay = UiTheme.CreatePanel(rootRt, "PauseOverlay", new Color(0.01f, 0.02f, 0.04f, 0.78f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            var box = UiTheme.CreatePanel(overlay, "PauseBox", Color.clear, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-190f, -195f), new Vector2(190f, 195f));
            DecorateModalGlass(box, 380f, 390f, Cyan);
            UiTheme.CreateText(box, "Title", _loc != null ? _loc.Get("menu.pause.title", "PAUSED") : "PAUSED", 24, ThemeTokens.IceWhite, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -58f), new Vector2(0f, -14f));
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
            var overlay = UiTheme.CreatePanel(rootRt, "StageSummaryOverlay", new Color(0.01f, 0.02f, 0.04f, 0.80f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            var box = UiTheme.CreatePanel(overlay, "SummaryBox", Color.clear, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-240f, -190f), new Vector2(240f, 190f));
            DecorateModalGlass(box, 480f, 380f, Amber);
            titleTxt = UiTheme.CreateText(box, "Title", "STAGE CLEARED", 22, ThemeTokens.IceBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(16f, -58f), new Vector2(-16f, -14f));
            bodyTxt = UiTheme.CreateText(box, "Body", "", 14, ThemeTokens.TextPrimary, TextAnchor.MiddleCenter,
                new Vector2(0.08f, 0.30f), new Vector2(0.92f, 0.82f), Vector2.zero, Vector2.zero);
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
            var overlay = UiTheme.CreatePanel(rootRt, "GameOverOverlay", new Color(0.06f, 0.01f, 0.02f, 0.84f), Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            var box = UiTheme.CreatePanel(overlay, "GameOverBox", Color.clear, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Vector2(-210f, -190f), new Vector2(210f, 190f));
            DecorateModalGlass(box, 420f, 380f, Crimson);
            UiTheme.CreateText(box, "Title", _loc != null ? _loc.Get("gameOver.subtitle", "SHIP DESTROYED") : "SHIP DESTROYED", 24, ThemeTokens.DangerBright, TextAnchor.MiddleCenter,
                new Vector2(0f, 1f), new Vector2(1f, 1f), new Vector2(0f, -64f), new Vector2(0f, -14f));
            summaryTxt = UiTheme.CreateText(box, "Summary", "", 15, ThemeTokens.TextPrimary, TextAnchor.MiddleCenter,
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
