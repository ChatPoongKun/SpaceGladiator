using System;
using System.Collections.Generic;
using System.IO;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.Audio;
using SpaceGladiator.Presentation.Rendering;
using SpaceGladiator.Replay;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Rendering.Universal;
using UnityEngine.UI;
using SpaceGladiator.App.UI;

namespace SpaceGladiator.App
{
    /// <summary>
    /// Root runtime application MonoBehaviour coordinating GameDatabase, SaveProfileService,
    /// TechTreeService, SimulationWorld, BattleSceneRenderer, Audio, TitleDemoAI, and procedural uGUI views.
    /// </summary>
    public sealed class SpaceGladiatorApp : MonoBehaviour
    {
        [SerializeField] private ArenaCameraController cameraController;
        [SerializeField] private BattleSceneRenderer sceneRenderer;
        [SerializeField] private Transform canvasRoot;

        public GameDatabase Database { get; private set; }
        public SaveProfileService SaveService { get; private set; }
        public TechTreeService TechTree { get; private set; }
        public LoadoutInventory Inventory { get; private set; }
        public SimulationWorld World { get; private set; }
        public GameStateMachine StateMachine { get; private set; }
        public AudioSettingsState AudioSettings { get; private set; }
        public ProceduralSfxLibrary Sfx { get; private set; }
        public ProceduralBgmPlayer Bgm { get; private set; }
        public AudioEventRouter AudioRouter { get; private set; }
        public TitleDemoAI DemoAI { get; private set; }
        public ReplayRecorder Recorder { get; private set; }
        public SnapshotInterpolator ReplayPlayer { get; private set; }
        public LocalizationService Localization { get; private set; }
        public DisplaySettingsState DisplaySettings { get; private set; }
        public CombatHudView HudView => _hudView;
        public TitleMenuView TitleView => _titleView;
        public ArmoryAndInventoryView ArmoryView => _armoryView;
        public TechTreeView TechTreeView => _techTreeView;
        public InRunInventoryView InRunInventoryView => _inRunInvView;
        public SettingsView SettingsView => _settingsView;
        public ReplayBarView ReplayBarView => _replayBarView;
        public Camera PerspectiveUiCamera => _perspectiveUiCamera;

        private CombatHudView _hudView;
        private TitleMenuView _titleView;
        private ArmoryAndInventoryView _armoryView;
        private TechTreeView _techTreeView;
        private InRunInventoryView _inRunInvView;
        private SettingsView _settingsView;
        private ReplayBarView _replayBarView;
        private Transform _perspectiveCanvasRoot;
        private Camera _perspectiveUiCamera;

        private readonly List<ReplayHighlightWindow> _highlights = new List<ReplayHighlightWindow>(4);
        private readonly List<ReplaySfxCue> _replayCuesBuffer = new List<ReplaySfxCue>(16);
        private ReplayRecording _lastCompletedRecording;
        private bool _runRecorded;

        private void Awake()
        {
            InitializeApplication();
        }

        private void OnDestroy()
        {
            PersistProfile();
            Sfx?.Dispose();
            Bgm?.Dispose();
        }

        public void InitializeApplication()
        {
            if (World != null) return;

            Database = LoadDatabaseFromResources();
            SaveService = new SaveProfileService(Path.Combine(Application.persistentDataPath, "space_gladiator_profile.json"));
            SaveProfileData profile = SaveService.LoadOrCreateDefault();

            TechTree = new TechTreeService(Database, profile.GladiatorPoints);
            TechTree.ImportUnlockedMap(profile.UnlockedTechNodes);

            Localization = new LocalizationService(Database.Localization, profile.Language);
            Localization.Changed += OnLocalizationChanged;
            DisplaySettings = new DisplaySettingsState();
            DisplaySettings.LoadFromFile();

            Inventory = LoadInitialInventory(profile);
            World = new SimulationWorld(seed: 0x20261218UL);
            World.PauseAtStageSummaryOnClear = true;
            World.TechBonuses = TechTree.ComputeBonuses(Inventory.ChassisId);

            AudioSettings = new AudioSettingsState();
            AudioSettings.SetAll(profile.AudioMaster, profile.AudioBgm, profile.AudioSfx);

            var audioGo = new GameObject("AudioHost");
            audioGo.transform.SetParent(transform, false);
            var bgmSource = audioGo.AddComponent<AudioSource>();

            Sfx = new ProceduralSfxLibrary(AudioSettings, audioGo.transform);
            Bgm = new ProceduralBgmPlayer(AudioSettings, bgmSource);
            AudioRouter = new AudioEventRouter(Sfx);
            DemoAI = new TitleDemoAI();
            Recorder = new ReplayRecorder();
            ReplayPlayer = new SnapshotInterpolator();
            Sfx.CuePlayed += (cue, pitch) => Recorder?.RecordSfxCue(cue, pitch);
            StateMachine = new GameStateMachine();

            if (cameraController == null) cameraController = FindAnyObjectByType<ArenaCameraController>();
            if (sceneRenderer == null) sceneRenderer = GetComponent<BattleSceneRenderer>() ?? gameObject.AddComponent<BattleSceneRenderer>();
            sceneRenderer.EnsureResources();

            EnsureCanvasRoot();
            BuildViews();
            EnterTitleShowcase();
        }

        private void Update()
        {
            if (World == null) return;

            float realDt = Math.Min(0.05f, Time.unscaledDeltaTime);
            Sfx?.AdvanceClock(realDt);

            HandleGlobalHotkeys();

            bool isReplay = StateMachine.Current == GameScreenState.Replay;
            bool isTitle = StateMachine.Current == GameScreenState.Title;
            if (isReplay)
            {
                Sfx?.SetMuted(false);
                ReplayPlayer.StepPlayback(realDt);
                _replayCuesBuffer.Clear();
                ReplayPlayer.PopTriggeredSfxCues(_replayCuesBuffer);
                for (int i = 0; i < _replayCuesBuffer.Count; i++)
                {
                    Sfx?.Play(_replayCuesBuffer[i].CueName, _replayCuesBuffer[i].PitchScale * ReplayPlayer.CurrentSlowMoPitchScale, notifyListeners: false);
                }

                sceneRenderer.UpdateVisuals(realDt * ReplayPlayer.CurrentEffectiveSpeed, ReplayPlayer, isTitleScreen: false);
                cameraController?.Sync(ReplayPlayer, Vec2.Zero);
                sceneRenderer.Render(ReplayPlayer, Camera.main);
                _replayBarView?.Refresh(ReplayPlayer, _highlights, realDt);
                return;
            }

            if (StateMachine.Current == GameScreenState.TechTree)
            {
                _techTreeView?.Tick(realDt);
            }

            if (StateMachine.IsSimulationRunning)
            {
                Sfx?.SetMuted(isTitle);

                sceneRenderer.Feedback?.Update(realDt, World.Ship);
                if (!(sceneRenderer.Feedback?.IsHitstopped ?? false))
                {
                    if (isTitle)
                    {
                        DemoAI.MaintainShowcaseVitalsAndEnemies(World, realDt);
                        InputCommand aiInput = DemoAI.EvaluateInput(World, realDt);
                        World.Step(realDt, in aiInput);
                    }
                    else
                    {
                        InputCommand playerInput = PollPlayerInput();
                        int ticks = World.Step(realDt, in playerInput);
                        if (ticks > 0)
                        {
                            sceneRenderer.Feedback?.ProcessEvents(World.Events.Events);
                            sceneRenderer.Particles?.ProcessEvents(World.Events.Events, World.Ship);
                            AudioRouter?.RouteEvents(World.Events.Events, sceneRenderer.Feedback);
                            Recorder?.RecordExcitementEvents(World.Events.Events);
                        }
                        Recorder?.SampleStep(realDt, World);
                        EvaluateRunProgression();
                    }
                }
            }

            sceneRenderer.UpdateVisuals(realDt, World, isTitle);
            cameraController?.Sync(World, sceneRenderer.Feedback?.ShakeOffset ?? Vec2.Zero);
            sceneRenderer.Render(World, Camera.main);
            if (isTitle)
            {
                Vector2 normMouse = Vector2.zero;
                Mouse m = Mouse.current;
                if (m != null && Screen.width > 0 && Screen.height > 0)
                {
                    Vector2 mp = m.position.ReadValue();
                    normMouse = new Vector2((mp.x / Screen.width) * 2f - 1f, (mp.y / Screen.height) * 2f - 1f);
                }
                _titleView?.Refresh(SaveService.Data, Inventory.Chassis?.Name ?? Inventory.ChassisId, HasAvailableReplay, realDt, normMouse);
            }
            _hudView?.Refresh(World, realDt);
        }

        public void EnterTitleShowcase()
        {
            StateMachine.TransitionTo(GameScreenState.Title);
            Bgm?.Stop();
            DemoAI.Reset();
            World.TechBonuses = TechTree.ComputeBonuses(Inventory.ChassisId);
            World.Initialize(Database, Inventory, startStage1: false);
            World.SyncInventoryBuild(resetVitals: true);
            World.Enemies.WaveMode = false;
            World.Enemies.SpawnRate = 0f;
            SyncViewVisibility();
            _titleView?.Refresh(SaveService.Data, Inventory.Chassis?.Name ?? Inventory.ChassisId, hasReplay: HasAvailableReplay);
        }

        private bool HasAvailableReplay =>
            (_lastCompletedRecording != null && _lastCompletedRecording.Frames.Count > 0) ||
            (Recorder != null && Recorder.CurrentRecording.Frames.Count > 0);

        public void StartNewRun()
        {
            _runRecorded = false;
            World.TechBonuses = TechTree.ComputeBonuses(Inventory.ChassisId);
            World.Initialize(Database, Inventory, startStage1: true);
            World.SyncInventoryBuild(resetVitals: true);
            Recorder?.BeginRecording();
            StateMachine.TransitionTo(GameScreenState.Combat);
            Sfx?.SetMuted(false);
            Bgm?.PlayForLevel(World.Stage.Level);
            SyncViewVisibility();
        }

        private void EvaluateRunProgression()
        {
            if (World.Ship.IsDestroyed && StateMachine.Current != GameScreenState.GameOver)
            {
                if (!_runRecorded)
                {
                    _runRecorded = true;
                    Recorder?.StopRecording();
                    if (Recorder != null && Recorder.CurrentRecording.Frames.Count > 0)
                    {
                        _lastCompletedRecording = Recorder.CurrentRecording;
                    }
                    int score = World.Gladiator?.CombatScore ?? 0;
                    int gpEarned = Math.Max(1, World.Stage.Number + score / 2500);
                    SaveService.RecordRunResult(score, World.Stage.Number, gpEarned);
                    TechTree.AddGladiatorPoints(gpEarned);
                    PersistProfile();
                }
                StateMachine.TransitionTo(GameScreenState.GameOver);
                SyncViewVisibility();
                return;
            }

            if (World.AwaitingStageSummaryConfirm)
            {
                if (StateMachine.Current != GameScreenState.StageSummary)
                {
                    StateMachine.TransitionTo(GameScreenState.StageSummary);
                    SyncViewVisibility();
                }
                return;
            }

            if (World.Stage.Cleared && StateMachine.Current == GameScreenState.Combat)
            {
                StateMachine.TransitionTo(World.Transition.GatesActive ? GameScreenState.WarpSelect : GameScreenState.StageClear);
                SyncViewVisibility();
            }
            else if (!World.Stage.Cleared && StateMachine.Current != GameScreenState.Combat && StateMachine.Current != GameScreenState.Paused)
            {
                StateMachine.TransitionTo(GameScreenState.Combat);
                Bgm?.PlayForLevel(World.Stage.Level);
                SyncViewVisibility();
            }
        }

        private void HandleGlobalHotkeys()
        {
            Keyboard kb = Keyboard.current;
            if (kb == null) return;

            if (kb.escapeKey.wasPressedThisFrame)
            {
                if (StateMachine.Current == GameScreenState.Combat || StateMachine.Current == GameScreenState.WarpSelect || StateMachine.Current == GameScreenState.StageClear)
                {
                    StateMachine.TransitionTo(GameScreenState.Paused);
                    Bgm?.Pause();
                    SyncViewVisibility();
                }
                else if (StateMachine.Current == GameScreenState.Paused)
                {
                    StateMachine.TransitionTo(GameScreenState.Combat);
                    Bgm?.Resume();
                    SyncViewVisibility();
                }
                else if (StateMachine.Current == GameScreenState.InRunInventory)
                {
                    CloseInRunInventory();
                }
                else if (StateMachine.Current == GameScreenState.Armory || StateMachine.Current == GameScreenState.TechTree || StateMachine.Current == GameScreenState.Settings || StateMachine.Current == GameScreenState.Replay)
                {
                    ReturnFromSubscreen();
                }
            }

            if (kb.tabKey.wasPressedThisFrame || kb.iKey.wasPressedThisFrame)
            {
                var cur = StateMachine.Current;
                if (cur == GameScreenState.Combat || cur == GameScreenState.Paused || cur == GameScreenState.StageSummary)
                {
                    OpenInRunInventory();
                }
                else if (cur == GameScreenState.InRunInventory)
                {
                    CloseInRunInventory();
                }
            }
        }

        private void ReturnFromSubscreen()
        {
            PersistProfile();
            if (StateMachine.Previous == GameScreenState.Paused)
            {
                StateMachine.TransitionTo(GameScreenState.Paused);
                SyncViewVisibility();
            }
            else
            {
                EnterTitleShowcase();
            }
        }

        private InputCommand PollPlayerInput()
        {
            var cmd = new InputCommand();
            Keyboard kb = Keyboard.current;
            Mouse mouse = Mouse.current;

            if (kb != null)
            {
                cmd.MoveUp = kb.wKey.isPressed || kb.upArrowKey.isPressed;
                cmd.MoveDown = kb.sKey.isPressed || kb.downArrowKey.isPressed;
                cmd.MoveLeft = kb.aKey.isPressed || kb.leftArrowKey.isPressed;
                cmd.MoveRight = kb.dKey.isPressed || kb.rightArrowKey.isPressed;
                cmd.Boost = kb.spaceKey.isPressed || kb.leftShiftKey.isPressed;
            }
            if (mouse != null)
            {
                cmd.FirePrimary = mouse.leftButton.isPressed;
                cmd.FireSecondary = mouse.rightButton.isPressed;
                Vector2 mpos = mouse.position.ReadValue();
                if (cameraController != null)
                {
                    cmd.AimWorldPosition = cameraController.ScreenToArenaWorld(mpos);
                }
            }
            return cmd;
        }

        private void BuildViews()
        {
            Transform perspRoot = _perspectiveCanvasRoot != null ? _perspectiveCanvasRoot : canvasRoot;

            _hudView = new CombatHudView(canvasRoot, Localization);
            _hudView.ResumeClicked += () => { StateMachine.TransitionTo(GameScreenState.Combat); Bgm?.Resume(); SyncViewVisibility(); };
            _hudView.RestartClicked += StartNewRun;
            _hudView.ArmoryClicked += OpenArmory;
            _hudView.InRunInventoryClicked += OpenInRunInventory;
            _hudView.StageSummaryContinueClicked += () =>
            {
                World.ConfirmStageSummaryToWarp();
                StateMachine.TransitionTo(GameScreenState.WarpSelect);
                SyncViewVisibility();
            };
            _hudView.WatchReplayClicked += OpenReplay;
            _hudView.ReturnTitleClicked += EnterTitleShowcase;

            _titleView = new TitleMenuView(canvasRoot, Localization);
            _titleView.PlayClicked += StartNewRun;
            _titleView.ArmoryClicked += OpenArmory;
            _titleView.TechTreeClicked += OpenTechTree;
            _titleView.SettingsClicked += OpenSettings;
            _titleView.ReplayClicked += OpenReplay;
            _titleView.ExitClicked += () =>
            {
                PersistProfile();
#if !UNITY_EDITOR
                Application.Quit();
#endif
            };
            _titleView.CycleChassisClicked += CycleChassis;

            _armoryView = new ArmoryAndInventoryView(perspRoot, Localization);
            _armoryView.BackClicked += ReturnFromSubscreen;
            _armoryView.LaunchClicked += StartNewRun;
            _armoryView.TechTreeTabClicked += OpenTechTree;
            _armoryView.ChassisSwitchRequested += _ =>
            {
                CycleChassis();
                _armoryView.Refresh(Database, Inventory, TechTree);
            };
            _armoryView.LoadoutModified += () =>
            {
                World.TechBonuses = TechTree.ComputeBonuses(Inventory.ChassisId);
                World.SyncInventoryBuild(resetVitals: true);
                PersistProfile();
            };

            _techTreeView = new TechTreeView(perspRoot, Localization);
            _techTreeView.BackClicked += ReturnFromSubscreen;
            _techTreeView.ArmoryTabClicked += OpenArmory;
            _techTreeView.TechChanged += () =>
            {
                World.TechBonuses = TechTree.ComputeBonuses(Inventory.ChassisId);
                World.SyncInventoryBuild(resetVitals: false);
                PersistProfile();
            };

            _inRunInvView = new InRunInventoryView(perspRoot, Localization);
            _inRunInvView.BackClicked += CloseInRunInventory;
            _inRunInvView.RigsModified += () => World.SyncInventoryBuild(resetVitals: false);

            _settingsView = new SettingsView(perspRoot, AudioSettings, SaveService, Localization, DisplaySettings);
            _settingsView.BackClicked += ReturnFromSubscreen;
            _settingsView.SettingsChanged += PersistProfile;
            _settingsView.ResetSaveConfirmed += ResetProfileSave;

            _replayBarView = new ReplayBarView(canvasRoot, Localization);
            _replayBarView.PlayPauseClicked += () => ReplayPlayer.SetPlaying(!ReplayPlayer.IsPlaying);
            _replayBarView.SpeedCycleClicked += CycleReplaySpeed;
            _replayBarView.SeekRequested += norm =>
            {
                if (ReplayPlayer.Recording != null)
                {
                    float t = ReplayPlayer.Recording.StartTime + ReplayPlayer.Recording.Duration * norm;
                    ReplayPlayer.Seek(t);
                }
            };
            _replayBarView.HighlightJumpClicked += idx =>
            {
                if (ReplayPlayer.Recording == null) return;
                ReplayHighlightClip clip = ReplayRecorder.SelectHighlightWindow(ReplayPlayer.Recording.PointEvents, ReplayPlayer.Recording.StartTime, ReplayPlayer.Recording.EndTime);
                if (clip != null)
                {
                    ReplayPlayer.LoadHighlightClip(ReplayPlayer.Recording, clip, autoPlay: true);
                }
                else if (idx >= 0 && idx < _highlights.Count)
                {
                    ReplayPlayer.Seek(_highlights[idx].ClipStart);
                }
            };
            _replayBarView.ExportClicked += ExportActiveReplay;
            _replayBarView.ExitClicked += ReturnFromSubscreen;
        }

        public void OpenReplay()
        {
            ReplayRecording rec = _lastCompletedRecording ?? Recorder?.CurrentRecording;
            if (rec == null || rec.Frames.Count == 0) return;

            Recorder?.StopRecording();
            _highlights.Clear();
            _highlights.AddRange(Recorder.ExtractHighlights(3));
            ReplayHighlightClip clip = ReplayRecorder.SelectHighlightWindow(rec.PointEvents, rec.StartTime, rec.EndTime);
            if (clip != null)
            {
                ReplayPlayer.LoadHighlightClip(rec, clip, autoPlay: true);
            }
            else
            {
                ReplayPlayer.Load(rec, autoPlay: true);
                if (_highlights.Count > 0) ReplayPlayer.Seek(_highlights[0].ClipStart);
            }
            StateMachine.TransitionTo(GameScreenState.Replay);
            SyncViewVisibility();
            _replayBarView?.Refresh(ReplayPlayer, _highlights);
        }

        private void CycleReplaySpeed()
        {
            float s = ReplayPlayer.PlaybackSpeed;
            ReplayPlayer.PlaybackSpeed = s < 0.4f ? 0.5f : (s < 0.9f ? 1.0f : (s < 1.8f ? 2.0f : 0.25f));
        }

        private void ExportActiveReplay()
        {
            var res = ReplayExporter.ExportRecordingToPngSequence(ReplayPlayer.Recording, ReplayPlayer, sceneRenderer, Camera.main);
            _replayBarView?.SetExportMessage(res.Message);
        }

        public void OpenArmory()
        {
            StateMachine.TransitionTo(GameScreenState.Armory);
            _armoryView.Refresh(Database, Inventory, TechTree);
            SyncViewVisibility();
        }

        public void OpenTechTree()
        {
            StateMachine.TransitionTo(GameScreenState.TechTree);
            _techTreeView.Refresh(Database, TechTree, Inventory.ChassisId);
            SyncViewVisibility();
        }

        public void OpenInRunInventory()
        {
            StateMachine.TransitionTo(GameScreenState.InRunInventory);
            _inRunInvView?.Refresh(World);
            SyncViewVisibility();
        }

        public void CloseInRunInventory()
        {
            GameScreenState next = World.AwaitingStageSummaryConfirm
                ? GameScreenState.StageSummary
                : (StateMachine.Previous == GameScreenState.Paused ? GameScreenState.Paused : GameScreenState.Combat);
            StateMachine.TransitionTo(next);
            SyncViewVisibility();
        }

        public void OpenSettings()
        {
            StateMachine.TransitionTo(GameScreenState.Settings);
            _settingsView.SyncFromState(AudioSettings, SaveService.Data);
            SyncViewVisibility();
        }

        private void OnLocalizationChanged()
        {
            _titleView?.ApplyLocalizedTexts();
            if (StateMachine.Current == GameScreenState.Armory) _armoryView?.Refresh(Database, Inventory, TechTree);
            if (StateMachine.Current == GameScreenState.TechTree) _techTreeView?.Refresh(Database, TechTree, Inventory.ChassisId);
            if (StateMachine.Current == GameScreenState.InRunInventory) _inRunInvView?.Refresh(World);
            if (StateMachine.Current == GameScreenState.Settings) _settingsView?.SyncFromState(AudioSettings, SaveService.Data);
        }

        private void ResetProfileSave()
        {
            if (File.Exists(SaveService.FilePath)) File.Delete(SaveService.FilePath);
            SaveProfileData fresh = SaveService.LoadOrCreateDefault();
            TechTree = new TechTreeService(Database, fresh.GladiatorPoints);
            Inventory = LoadoutInventory.CreateStarter(Database, fresh.SelectedChassisId);
            World.TechBonuses = TechTree.ComputeBonuses(Inventory.ChassisId);
            World.Initialize(Database, Inventory, startStage1: false);
            World.SyncInventoryBuild(resetVitals: true);
            PersistProfile();
            _settingsView?.SyncFromState(AudioSettings, fresh);
            _titleView?.Refresh(fresh, Inventory.Chassis?.Name ?? Inventory.ChassisId, HasAvailableReplay);
        }

        private void CycleChassis()
        {
            var list = Database.Chassis.Items;
            if (list.Count == 0) return;
            int idx = 0;
            for (int i = 0; i < list.Count; i++)
            {
                if (list[i].Id == Inventory.ChassisId) { idx = i; break; }
            }
            for (int step = 1; step <= list.Count; step++)
            {
                ChassisDef cand = list[(idx + step) % list.Count];
                if (!cand.Locked)
                {
                    Inventory = LoadoutInventory.CreateStarter(Database, cand.Id);
                    World.TechBonuses = TechTree.ComputeBonuses(Inventory.ChassisId);
                    World.Initialize(Database, Inventory, startStage1: false);
                    World.SyncInventoryBuild(resetVitals: true);
                    PersistProfile();
                    _titleView.Refresh(SaveService.Data, cand.Name, hasReplay: HasAvailableReplay);
                    break;
                }
            }
        }

        private void SyncViewVisibility()
        {
            var cur = StateMachine.Current;
            bool inHud = cur == GameScreenState.Combat || cur == GameScreenState.Paused || cur == GameScreenState.StageClear || cur == GameScreenState.StageSummary || cur == GameScreenState.WarpSelect || cur == GameScreenState.GameOver;
            _hudView?.SetVisible(inHud, cur);
            _titleView?.SetVisible(cur == GameScreenState.Title);
            _armoryView?.SetVisible(cur == GameScreenState.Armory);
            _techTreeView?.SetVisible(cur == GameScreenState.TechTree);
            _inRunInvView?.SetVisible(cur == GameScreenState.InRunInventory);
            _settingsView?.SetVisible(cur == GameScreenState.Settings);
            _replayBarView?.SetVisible(cur == GameScreenState.Replay);

            SG_FrostedGlassBackdropFeature.IsActive =
                cur == GameScreenState.Armory ||
                cur == GameScreenState.TechTree ||
                cur == GameScreenState.InRunInventory ||
                cur == GameScreenState.Settings;

            if (sceneRenderer != null)
            {
                sceneRenderer.SuppressWorldEntities =
                    cur == GameScreenState.Armory ||
                    cur == GameScreenState.TechTree ||
                    cur == GameScreenState.Settings;
            }
        }

        private void EnsureCanvasRoot()
        {
            int uiLayer = LayerMask.NameToLayer("UI");
            if (uiLayer < 0) uiLayer = 5;
            int uiMask = 1 << uiLayer;

            Camera mainCam = cameraController != null ? cameraController.GetComponent<Camera>() : Camera.main;
            if (mainCam != null) mainCam.cullingMask &= ~uiMask;

            Canvas mainCanvas = canvasRoot != null ? canvasRoot.GetComponent<Canvas>() : GameObject.Find("MainCanvas")?.GetComponent<Canvas>();
            if (mainCanvas == null)
            {
                var go = new GameObject("MainCanvas", typeof(Canvas), typeof(CanvasScaler), typeof(GraphicRaycaster));
                mainCanvas = go.GetComponent<Canvas>();
                var scaler = go.GetComponent<CanvasScaler>();
                scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
                scaler.referenceResolution = new Vector2(1280f, 720f);
                scaler.matchWidthOrHeight = 0.5f;
            }
            mainCanvas.gameObject.layer = 0;
            mainCanvas.renderMode = RenderMode.ScreenSpaceCamera;
            if (mainCam != null) mainCanvas.worldCamera = mainCam;
            mainCanvas.planeDistance = 1f;
            canvasRoot = mainCanvas.transform;

            GameObject perspCamGo = GameObject.Find("PerspectiveUICamera");
            if (perspCamGo == null)
            {
                perspCamGo = new GameObject("PerspectiveUICamera");
            }
            _perspectiveUiCamera = perspCamGo.GetComponent<Camera>() ?? perspCamGo.AddComponent<Camera>();
            _perspectiveUiCamera.orthographic = false;
            _perspectiveUiCamera.fieldOfView = 35f;
            _perspectiveUiCamera.nearClipPlane = 0.5f;
            _perspectiveUiCamera.farClipPlane = 200f;
            _perspectiveUiCamera.cullingMask = uiMask;
            perspCamGo.transform.position = new Vector3(0f, 0f, -20f);
            var perspData = _perspectiveUiCamera.GetUniversalAdditionalCameraData();
            perspData.renderType = CameraRenderType.Overlay;
            if (mainCam != null)
            {
                var baseData = mainCam.GetUniversalAdditionalCameraData();
                if (!baseData.cameraStack.Contains(_perspectiveUiCamera))
                {
                    baseData.cameraStack.Add(_perspectiveUiCamera);
                }
            }

            Canvas perspCanvas = GameObject.Find("PerspectiveCanvas")?.GetComponent<Canvas>();
            if (perspCanvas == null)
            {
                var pGo = new GameObject("PerspectiveCanvas", typeof(Canvas), typeof(CanvasScaler), typeof(GraphicRaycaster));
                perspCanvas = pGo.GetComponent<Canvas>();
                var pScaler = pGo.GetComponent<CanvasScaler>();
                pScaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
                pScaler.referenceResolution = new Vector2(1280f, 720f);
                pScaler.matchWidthOrHeight = 0.5f;
            }
            perspCanvas.gameObject.layer = uiLayer;
            perspCanvas.renderMode = RenderMode.ScreenSpaceCamera;
            perspCanvas.worldCamera = _perspectiveUiCamera;
            perspCanvas.planeDistance = 10f;
            _perspectiveCanvasRoot = perspCanvas.transform;
        }

        private void PersistProfile()
        {
            if (SaveService == null) return;
            SaveService.SyncFromRuntime(TechTree, Inventory);
            if (AudioSettings != null)
            {
                SaveService.Data.AudioMaster = AudioSettings.Master;
                SaveService.Data.AudioBgm = AudioSettings.Bgm;
                SaveService.Data.AudioSfx = AudioSettings.Sfx;
            }
            SaveService.SaveAtomic();
        }

        private LoadoutInventory LoadInitialInventory(SaveProfileData profile)
        {
            if (!string.IsNullOrEmpty(profile?.SavedLoadoutJson))
            {
                LoadoutInventory restored = LoadoutInventory.DeserializeLoadout(Database, profile.SavedLoadoutJson);
                if (restored != null) return restored;
            }
            return LoadoutInventory.CreateStarter(Database, profile?.SelectedChassisId);
        }

        private static GameDatabase LoadDatabaseFromResources()
        {
            return GameDatabase.LoadFromJson(
                ReadText("Data/rarity"),
                ReadText("Data/chassis"),
                ReadText("Data/modules"),
                ReadText("Data/rigs"),
                ReadText("Data/tech_trees"),
                ReadText("Data/i18n"),
                ReadText("Data/enemy_types"));
        }

        private static string ReadText(string resourcePath)
        {
            TextAsset asset = Resources.Load<TextAsset>(resourcePath);
            if (asset == null)
                throw new InvalidOperationException($"Missing required Resources TextAsset '{resourcePath}'.");
            return asset.text;
        }
    }
}
