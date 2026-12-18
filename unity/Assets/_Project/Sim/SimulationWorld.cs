using System;
using SpaceGladiator.Core;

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
        public ProjectilePool Projectiles { get; }
        public CameraRigState CameraRig { get; }
        public ToroidalSpatialGrid SpatialGrid { get; }
        public SimEventBuffer Events { get; }

        public WeaponConfig PrimaryWeapon => _primaryWeapon;
        public float ElapsedTime { get; private set; }
        public int TickCount { get; private set; }

        private float _accumulator;
        private readonly ulong _initialSeed;
        private ShipBuildParams _currentBuild;
        private WeaponConfig _primaryWeapon;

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
            _currentBuild = build;
            _primaryWeapon = primaryWeapon;
            SetArenaScale(arenaScale);
            ResetRun();
        }

        public void ResetRun()
        {
            Rng.Reseed(_initialSeed);
            _accumulator = 0f;
            ElapsedTime = 0f;
            TickCount = 0;

            Ship.ResetPose(new Vec2(Arena.Width * 0.5f, Arena.Height * 0.5f), MathUtil.Pi * 0.5f);
            Ship.ApplyBuild(in _currentBuild, resetVitals: true);
            Turret.Reset(MathUtil.Pi * 0.5f);
            Projectiles.Clear();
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
            if (frameDt > 0f)
            {
                _accumulator += MathF.Min(frameDt, FixedDt * MaxTicksPerFrameClamp());
            }

            int ticks = 0;
            while (_accumulator >= FixedDt && ticks < MaxTicksPerStep)
            {
                Tick(in input);
                _accumulator -= FixedDt;
                ticks++;
            }
            return ticks;
        }

        /// <summary>Advances the simulation by exactly one fixed 60Hz tick (1/60s).</summary>
        public void Tick(in InputCommand input)
        {
            Events.Clear();

            FlightControls.ResolveFlightInput(Ship, FixedDt, in input, out float turn, out bool thrust, out bool brake);
            ShipPhysics.Update(Ship, FixedDt, turn, thrust, brake, input.Boost, Arena, Events);
            Turret.Update(FixedDt, Ship, input.AimWorldPosition, input.FirePrimary, in _primaryWeapon, Projectiles, Arena, Rng, Events);
            Projectiles.StepAll(FixedDt, Arena);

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
            {
                SpatialGrid.Insert(active[i].Id, active[i].Position, active[i].Radius);
            }
        }

        private static float MaxTicksPerFrameClamp() => MaxTicksPerStep;
    }
}
