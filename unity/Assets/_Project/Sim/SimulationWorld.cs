using System;
using SpaceGladiator.Core;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Fixed-60Hz deterministic simulation coordinator implementing IRenderStateProvider.
    /// </summary>
    public sealed class SimulationWorld : IRenderStateProvider
    {
        public const float FixedDt = 1f / 60f;
        public const int MaxTicksPerStep = 8;

        public ArenaBounds Arena { get; }
        public Xoshiro128StarStar Rng { get; }
        public ShipState Ship { get; }
        public TurretState Turret { get; }
        public CompanionSystem Companions { get; }
        public EnemySystem Enemies { get; }
        public EnemyFireSystem EnemyFire => Enemies.Fire;
        public BossSystem Bosses => Enemies.Bosses;
        public GladiatorScoreSystem Gladiator { get; }
        public StageManager Stage { get; }
        public StageTransitionState Transition { get; }
        public ProjectilePool Projectiles { get; }
        public CameraRigState CameraRig { get; }
        public ToroidalSpatialGrid SpatialGrid { get; }
        public SimEventBuffer Events { get; }

        public LoadoutInventory Inventory { get; private set; }
        public GameDatabase Database { get; private set; }
        public ComputedBuild ComputedBuild { get; private set; }
        public ITargetQuery TargetQuery { get; set; }
        public int BonusCoinsEarned { get; private set; }
        public bool StageProgressionActive { get; set; }
        public bool PauseAtStageSummaryOnClear { get; set; }
        public bool AwaitingStageSummaryConfirm { get; private set; }

        public WeaponConfig PrimaryWeapon => _primaryWeapon;
        public TechBonusSummary TechBonuses { get; set; }
        public float ElapsedTime { get; private set; }
        public int TickCount { get; private set; }

        private float _accumulator;
        private readonly ulong _initialSeed;
        private ShipBuildParams _currentBuild;
        private WeaponConfig _primaryWeapon;
        private float _boostFlameTickTimer;
        private int _stageStartShotsFired;
        private int _stageStartShotsHit;
        private bool _lastOverdriveExhausted;
        private bool _lastFlywheelActive;
        private bool _lastPhaseAmpActive;
        private readonly WeaponConfig[] _fallbackPrimaryArray = new WeaponConfig[1];
        private readonly System.Collections.Generic.HashSet<int> _flameHitSet = new System.Collections.Generic.HashSet<int>();
        private readonly System.Collections.Generic.List<TargetHitInfo> _flameHitResults = new System.Collections.Generic.List<TargetHitInfo>(16);
        private readonly System.Collections.Generic.Dictionary<int, float> _boostFlameTimers = new System.Collections.Generic.Dictionary<int, float>(16);

        public float ArenaWidth => Arena.Width;
        public float ArenaHeight => Arena.Height;
        public float ArenaScale => Arena.Scale;
        public Vec2 CameraCenter => CameraRig.Position;
        public ReadOnlySpan<ProjectileState> ActiveProjectiles => Projectiles.Active;

        public SimulationWorld(ulong seed = 0x5A6B7C8D9E0F1234UL, float arenaScale = 1f)
        {
            _initialSeed = seed;
            Arena = new ArenaBounds(arenaScale);
            Rng = new Xoshiro128StarStar(seed);
            Ship = new ShipState(Arena.Width, Arena.Height);
            Turret = new TurretState(MathUtil.Pi * 0.5f);
            Companions = new CompanionSystem();
            Gladiator = new GladiatorScoreSystem();
            Enemies = new EnemySystem(Gladiator);
            Stage = new StageManager();
            Transition = new StageTransitionState();
            TargetQuery = Enemies;
            Projectiles = new ProjectilePool();
            CameraRig = new CameraRigState(Arena.Width, Arena.Height);
            SpatialGrid = new ToroidalSpatialGrid(Arena.Width, Arena.Height);
            Events = new SimEventBuffer();

            _currentBuild = ShipBuildParams.CreateDefault();
            _primaryWeapon = WeaponConfig.CreateDefaultSpreadTurret();
            Ship.ApplyBuild(in _currentBuild, resetVitals: true);
        }

        public void Initialize(in ShipBuildParams build, in WeaponConfig primaryWeapon, float arenaScale = 1f)
        {
            Database = null;
            Inventory = null;
            ComputedBuild = null;
            TargetQuery = Enemies;
            StageProgressionActive = false;
            _currentBuild = build;
            _primaryWeapon = primaryWeapon;
            SetArenaScale(arenaScale);
            ResetRun();
        }

        public void Initialize(GameDatabase db, LoadoutInventory inventory, ITargetQuery targetQuery = null, float arenaScale = 1f, bool startStage1 = false)
        {
            Database = db;
            Inventory = inventory;
            Enemies.SetEnemyDatabase(db?.EnemyTypes);
            TargetQuery = targetQuery ?? Enemies;
            StageProgressionActive = startStage1;
            SetArenaScale(arenaScale);
            ResetRun();
            if (startStage1)
                StartStage(1);
        }

        public void StartStage(int stageNumber, string directBossId = null, string featuredRewardId = null)
        {
            bool preserveKills = StageProgressionActive && stageNumber > 1;
            StageProgressionActive = true;
            AwaitingStageSummaryConfirm = false;
            Stage.Initialize(stageNumber, directBossId, featuredRewardId: featuredRewardId);
            // Expand to 1.2x immediately ONLY for direct boss-only stages; normal boss stages expand on Wave 6.
            float scale = Stage.IsBossOnly ? ArenaBounds.BossScale : 1.0f;
            SetArenaScale(scale);
            Transition.Reset();
            Companions.Clear();
            Projectiles.Clear();
            Turret.BeginStageClear();
            Ship.InvulnTimer = 0f;
            _boostFlameTimers.Clear();
            if (preserveKills)
                Enemies.PrepareNextStage(Arena);
            else
                Enemies.ResetRun(Arena);
            Stage.ConfigureEnemies(Enemies, Arena, Rng, Events);
            Gladiator.BeginStage(Stage.Number);
            // Stage.ScoreMultiplier is applied ONCE at settlement (not during combat).
            Gladiator.ScoreMultiplier = 1f;
            _stageStartShotsFired = Turret.ShotsFired;
            _stageStartShotsHit = Turret.ShotsHit;
            Ship.Position = Stage.IsBossOnly
                ? new Vec2(Arena.Width * 0.5f, Arena.Height * 0.20f)
                : new Vec2(Arena.Width * 0.5f, Arena.Height * 0.5f);
            Ship.PrevPosition = Ship.Position;
        }

        public void ConfirmStageSummaryToWarp()
        {
            if (!AwaitingStageSummaryConfirm) return;
            AwaitingStageSummaryConfirm = false;
            SetArenaScale(1.0f);
            Gladiator.ClearFever();
            Ship.ResetMotionForTransition(new Vec2(Arena.Width * 0.5f, Arena.Height * 0.5f));
            Transition.BeginShutterOpen();
            Transition.GenerateWarpGates(Arena.Width, Arena.Height, Rng);
        }

        public bool TrySocketRigInRun(string slotId, int socketIndex, string rigId)
        {
            if (Inventory == null || Database == null || string.IsNullOrEmpty(rigId)) return false;
            HardpointSlotState slot = Inventory.GetSlot(slotId);
            if (slot?.Module == null) return false;
            RigInstance existing = null;
            for (int i = 0; i < Inventory.Rigs.Count; i++)
            {
                if (string.Equals(Inventory.Rigs[i].DefId, rigId, StringComparison.OrdinalIgnoreCase))
                {
                    existing = Inventory.Rigs[i];
                    break;
                }
            }
            existing ??= Inventory.CreateRig(rigId);
            if (!Inventory.EquipRig(slot.Module, socketIndex, existing, out _)) return false;
            SyncInventoryBuild(resetVitals: false);
            return true;
        }

        public bool TryUnsocketRigInRun(string slotId, int socketIndex)
        {
            if (Inventory == null || Database == null) return false;
            HardpointSlotState slot = Inventory.GetSlot(slotId);
            if (slot?.Module == null) return false;
            RigInstance removed = Inventory.UnequipRig(slot.Module, socketIndex, returnToBag: true);
            if (removed == null) return false;
            SyncInventoryBuild(resetVitals: false);
            return true;
        }

        public void SyncInventoryBuild(bool resetVitals = false, bool overdriveSync = false)
        {
            if (Inventory == null || Database == null) return;

            var ctx = new BuildEvalContext
            {
                ExtraPenalty = Ship.OverdriveExhausted ? Ship.OverdrivePenalty : 0f,
                FlywheelActive = Ship.IsFlywheelActive,
                PhaseAmpActive = Ship.IsPhaseAmpActive
            };

            ComputedBuild = StatCalculator.ComputeBuild(Database, Inventory, in ctx, TechBonuses);
            Ship.ApplyBuild(ComputedBuild, resetVitals, overdriveSync);
            _currentBuild = ComputedBuild.ToShipBuildParams();
            if (ComputedBuild.PrimaryWeaponModules.Count > 0)
            {
                _primaryWeapon = ComputedBuild.PrimaryWeaponModules[0];
            }

            _lastOverdriveExhausted = Ship.OverdriveExhausted;
            _lastFlywheelActive = Ship.IsFlywheelActive;
            _lastPhaseAmpActive = Ship.IsPhaseAmpActive;
        }

        public void ResetRun()
        {
            Rng.Reseed(_initialSeed);
            _accumulator = 0f;
            _boostFlameTickTimer = 0f;
            _stageStartShotsFired = 0;
            _stageStartShotsHit = 0;
            _boostFlameTimers.Clear();
            ElapsedTime = 0f;
            TickCount = 0;

            Ship.ResetPose(new Vec2(Arena.Width * 0.5f, Arena.Height * 0.5f), MathUtil.Pi * 0.5f);
            Companions.Clear();
            Turret.Reset(MathUtil.Pi * 0.5f);
            Projectiles.Clear();
            Enemies.ResetRun(Arena);
            Gladiator.ResetRun();
            Transition.Reset();
            BonusCoinsEarned = 0;

            if (!StageProgressionActive)
            {
                Enemies.WaveMode = false;
                Enemies.SpawnRate = 0f;
            }

            if (Inventory != null && Database != null)
            {
                SyncInventoryBuild(resetVitals: true, overdriveSync: false);
            }
            else
            {
                Ship.ApplyBuild(in _currentBuild, resetVitals: true);
            }

            CameraRig.Reset(Arena);
            SpatialGrid.Resize(Arena.Width, Arena.Height);
            Events.Clear();
        }

        public void SetArenaScale(float scale)
        {
            Arena.SetScale(scale);
            SpatialGrid.Resize(Arena.Width, Arena.Height);
            Ship.Position = Arena.Wrap(Ship.Position);
            CameraRig.Update(0f, Ship, Arena, snap: true);
        }

        /// <summary>
        /// Accumulates variable frame delta time and advances the simulation in fixed 60Hz ticks.
        /// Returns the number of fixed ticks executed.
        /// </summary>
        public int Step(float frameDt, in InputCommand input)
        {
            Events.Clear();
            if (frameDt > 0f)
            {
                _accumulator += MathF.Min(frameDt, FixedDt * MaxTicksPerFrameClamp());
            }

            int ticks = 0;
            while (_accumulator >= FixedDt && ticks < MaxTicksPerStep)
            {
                Tick(in input, clearEvents: false);
                _accumulator -= FixedDt;
                ticks++;
            }
            return ticks;
        }

        /// <summary>Advances the simulation by exactly one fixed 60Hz tick (1/60s).</summary>
        public void Tick(in InputCommand input) => Tick(in input, clearEvents: true);

        public void Tick(in InputCommand input, bool clearEvents)
        {
            if (clearEvents) Events.Clear();

            if (Transition.WarpActive)
            {
                bool wasEntry = Transition.IsEntryWarp;
                if (Transition.UpdateWarp(FixedDt, Ship, Turret, Arena, Events))
                {
                    if (!wasEntry)
                    {
                        var reward = Transition.SelectedGate?.Reward;
                        BonusCoinsEarned += StageTransitionState.ApplyRewardOnArrival(reward, Ship);
                        StartStage(Transition.NextStageNumber, null, reward?.Id);
                    }
                    else
                    {
                        StartStage(1);
                    }
                }
                Gladiator.UpdateVisualEffects(FixedDt);
                CameraRig.Update(FixedDt, Ship, Arena);
                ElapsedTime += FixedDt;
                TickCount++;
                return;
            }

            bool isClearBanner = Transition.ClearBannerActive;
            bool isWarpSelect = Transition.GatesActive;

            if (isWarpSelect)
            {
                WarpGateState preGate = Transition.UpdateAndCheckGateTrigger(0f, Ship);
                if (preGate != null)
                {
                    Transition.BeginGateWarp(preGate, Stage.Number + 1, Ship, Rng, Events);
                    Gladiator.UpdateVisualEffects(FixedDt);
                    CameraRig.Update(FixedDt, Ship, Arena);
                    ElapsedTime += FixedDt;
                    TickCount++;
                    return;
                }
            }

            float turn;
            bool thrust;
            bool brake;
            bool boostInput;
            if (isClearBanner)
            {
                turn = 0f;
                thrust = false;
                brake = true;
                boostInput = false;
            }
            else
            {
                FlightControls.ResolveFlightInput(Ship, FixedDt, in input, out turn, out thrust, out brake);
                boostInput = input.Boost;
            }

            ShipPhysics.Update(Ship, FixedDt, turn, thrust, brake, boostInput, Arena, Events, disableWrapDetection: isClearBanner || isWarpSelect);
            if (!isClearBanner)
            {
                ShipPhysics.UpdateBoostFlame(Ship, FixedDt, ref _boostFlameTickTimer, TargetQuery, Arena, _flameHitSet, _flameHitResults, _boostFlameTimers);
            }

            if (Inventory != null && Database != null &&
                (Ship.OverdriveExhausted != _lastOverdriveExhausted ||
                 Ship.IsFlywheelActive != _lastFlywheelActive ||
                 Ship.IsPhaseAmpActive != _lastPhaseAmpActive))
            {
                SyncInventoryBuild(resetVitals: false, overdriveSync: true);
            }

            System.Collections.Generic.IReadOnlyList<WeaponConfig> primaryWeapons;
            System.Collections.Generic.IReadOnlyList<WeaponConfig> secondaryWeapons;
            if (ComputedBuild != null)
            {
                primaryWeapons = ComputedBuild.PrimaryWeaponModules;
                secondaryWeapons = ComputedBuild.SecondaryWeaponModules;
            }
            else
            {
                _fallbackPrimaryArray[0] = _primaryWeapon;
                primaryWeapons = _fallbackPrimaryArray;
                secondaryWeapons = null;
            }

            if (isClearBanner)
            {
                Turret.UpdateEffectsOnly(FixedDt, Ship, Projectiles, Arena);
                Enemies.Fire.UpdateHarmless(FixedDt);
                if (!AwaitingStageSummaryConfirm && Transition.UpdateStageClear(FixedDt))
                {
                    if (PauseAtStageSummaryOnClear)
                    {
                        AwaitingStageSummaryConfirm = true;
                    }
                    else
                    {
                        SetArenaScale(1.0f);
                        Gladiator.ClearFever();
                        Ship.ResetMotionForTransition(new Vec2(Arena.Width * 0.5f, Arena.Height * 0.5f));
                        Transition.BeginShutterOpen();
                        Transition.GenerateWarpGates(Arena.Width, Arena.Height, Rng);
                    }
                }
                Gladiator.UpdateVisualEffects(FixedDt);
            }
            else if (isWarpSelect)
            {
                if (Transition.ShutterOpening)
                    Transition.UpdateShutterOpen(FixedDt);
                Turret.UpdateEffectsOnly(FixedDt, Ship, Projectiles, Arena);
                WarpGateState gate = Transition.UpdateAndCheckGateTrigger(FixedDt, Ship);
                if (gate != null)
                    Transition.BeginGateWarp(gate, Stage.Number + 1, Ship, Rng, Events);
                Gladiator.UpdateVisualEffects(FixedDt);
            }
            else
            {
                if (Transition.ShutterOpening)
                    Transition.UpdateShutterOpen(FixedDt);

                Enemies.Update(FixedDt, Ship, Turret.Angle, Companions, Arena, Rng, Events);

                Turret.Update(
                    FixedDt,
                    Ship,
                    input.AimWorldPosition,
                    input.FirePrimary,
                    input.FireSecondary,
                    primaryWeapons,
                    secondaryWeapons,
                    Projectiles,
                    Companions,
                    TargetQuery,
                    Arena,
                    Rng,
                    Events,
                    Ship.TurretTurnSpeedMult);

                int awkCount = Gladiator.ConsumePendingAwakeningTriggers();
                for (int ai = 0; ai < awkCount; ai++)
                {
                    Turret.TriggerAwakeningWeapons(Ship, input.AimWorldPosition, primaryWeapons, secondaryWeapons, Projectiles, Companions, TargetQuery, Arena, Rng, Events);
                }

                Companions.Update(
                    FixedDt,
                    Ship,
                    Turret,
                    Projectiles,
                    ComputedBuild,
                    TargetQuery,
                    Arena,
                    Rng,
                    Events);

                if (StageProgressionActive && Stage.HasBossEncounter && MathF.Abs(Arena.Scale - ArenaBounds.BossScale) > 0.01f &&
                    (Enemies.Bosses.HasActiveBoss || Stage.IsBossOnly))
                {
                    SetArenaScale(ArenaBounds.BossScale);
                }

                if (StageProgressionActive && !Stage.Cleared)
                {
                    if (Stage.Update(FixedDt, Enemies, Events))
                    {
                        Enemies.Fire.BeginHarmlessExpiry();
                        Turret.BeginStageClear();
                        Companions.Clear();
                        int stageShots = Math.Max(0, Turret.ShotsFired - _stageStartShotsFired);
                        int stageHits = Math.Max(0, Turret.ShotsHit - _stageStartShotsHit);
                        Gladiator.SettleStage(Stage.Number, Stage.ClearReason, !Ship.IsDestroyed, stageShots, stageHits, Stage.ScoreMultiplier);
                        Transition.BeginStageClear(Stage);
                    }
                }

                Gladiator.Update(FixedDt, Ship, Events);
            }

            RebuildSpatialGrid();
            CameraRig.Update(FixedDt, Ship, Arena);

            ElapsedTime += FixedDt;
            TickCount++;
        }

        public DamageLayer ApplyDamageToPlayer(float amount, Vec2 knockDir, float knockMult = 1f)
        {
            DamageLayer layer = ShipPhysics.TakeDamage(Ship, amount, knockDir, knockMult, Events);
            switch (layer)
            {
                case DamageLayer.Shield:
                    CameraRig.AddShake(4f, 0.15f);
                    break;
                case DamageLayer.Armor:
                    CameraRig.AddShake(6f, 0.20f);
                    break;
                case DamageLayer.Hull:
                    CameraRig.AddShake(Ship.IsDestroyed ? 14f : 11f, Ship.IsDestroyed ? 0.45f : 0.30f);
                    break;
            }
            return layer;
        }

        private void RebuildSpatialGrid()
        {
            SpatialGrid.Clear();
            SpatialGrid.Insert(0, Ship.Position, Ship.HitRadius);
            var active = Projectiles.Active;
            for (int i = 0; i < active.Length; i++)
                SpatialGrid.Insert(active[i].Id, active[i].Position, active[i].Radius);
            var enemies = Enemies.Items;
            for (int i = 0; i < enemies.Count; i++)
                SpatialGrid.Insert(enemies[i].Id + 100000, enemies[i].Position, enemies[i].Radius);
        }

        private static float MaxTicksPerFrameClamp() => MaxTicksPerStep;
    }
}
