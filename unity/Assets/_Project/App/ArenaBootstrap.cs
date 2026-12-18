using System;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Sim;
using UnityEngine;
using UnityEngine.InputSystem;

namespace SpaceGladiator.App
{
    /// <summary>
    /// Phase 1 Composition Root wiring Input System, SimulationWorld, ArenaCameraController,
    /// and DebugArenaRenderer using exported JSON SSOT catalogs.
    /// </summary>
    public sealed class ArenaBootstrap : MonoBehaviour
    {
        [SerializeField] private ArenaCameraController cameraController;
        [SerializeField] private DebugArenaRenderer arenaRenderer;

        public SimulationWorld World { get; private set; }
        public GameDatabase Database { get; private set; }

        private void Awake()
        {
            if (cameraController == null)
                cameraController = FindFirstObjectByType<ArenaCameraController>();
            if (arenaRenderer == null)
                arenaRenderer = GetComponent<DebugArenaRenderer>();

            Database = LoadResourcesDatabase();
            ShipBuildParams build = Database != null
                ? ShipBuildParams.CreateStarterStriker(Database)
                : ShipBuildParams.CreateDefault();
            WeaponConfig primaryWeapon = Database != null
                ? WeaponConfig.FromModule(Database.Modules.Get("spread turret"))
                : WeaponConfig.CreateDefaultSpreadTurret();

            World = new SimulationWorld();
            World.Initialize(in build, in primaryWeapon, 1f);

            if (cameraController != null)
                cameraController.Sync(World);
        }

        private void Update()
        {
            if (World == null) return;

            Keyboard kb = Keyboard.current;
            Mouse mouse = Mouse.current;

            if (kb != null)
            {
                if (kb.rKey.wasPressedThisFrame)
                    World.ResetRun();

                if (kb.bKey.wasPressedThisFrame)
                {
                    float nextScale = World.ArenaScale > 1.05f ? 1.0f : ArenaBounds.BossScale;
                    World.SetArenaScale(nextScale);
                }

                if (kb.tKey.wasPressedThisFrame)
                {
                    World.ApplyDamageToPlayer(150f, new Vec2(0f, -1f));
                }
            }

            Vector2 screenMouse = mouse != null ? mouse.position.ReadValue() : new Vector2(Screen.width * 0.5f, Screen.height * 0.75f);
            Vec2 aimWorld = cameraController != null
                ? cameraController.ScreenToArenaWorld(screenMouse)
                : new Vec2(World.ArenaWidth * 0.5f, World.ArenaHeight * 0.75f);

            var input = new InputCommand
            {
                MoveUp = kb != null && (kb.wKey.isPressed || kb.upArrowKey.isPressed),
                MoveDown = kb != null && (kb.sKey.isPressed || kb.downArrowKey.isPressed),
                MoveLeft = kb != null && (kb.aKey.isPressed || kb.leftArrowKey.isPressed),
                MoveRight = kb != null && (kb.dKey.isPressed || kb.rightArrowKey.isPressed),
                Boost = kb != null && kb.spaceKey.isPressed,
                FirePrimary = mouse != null && mouse.leftButton.isPressed,
                FireSecondary = mouse != null && mouse.rightButton.isPressed,
                AimWorldPosition = aimWorld
            };

            World.Step(Time.deltaTime, in input);

            if (cameraController != null)
                cameraController.Sync(World);
            if (arenaRenderer != null)
                arenaRenderer.Render(World);
        }

        private static GameDatabase LoadResourcesDatabase()
        {
            string rarity = ReadResource("Data/rarity");
            string chassis = ReadResource("Data/chassis");
            string modules = ReadResource("Data/modules");
            string rigs = ReadResource("Data/rigs");
            string techTrees = ReadResource("Data/tech_trees");
            string i18n = ReadResource("Data/i18n");
            string enemyTypes = ReadResource("Data/enemy_types");

            if (rarity == null || chassis == null || modules == null || rigs == null ||
                techTrees == null || i18n == null || enemyTypes == null)
            {
                Debug.LogWarning("[SG.App] One or more JSON catalogs missing under Resources/Data; using fallback defaults.");
                return null;
            }

            return GameDatabase.LoadFromJson(rarity, chassis, modules, rigs, techTrees, i18n, enemyTypes);
        }

        private static string ReadResource(string path)
        {
            TextAsset ta = Resources.Load<TextAsset>(path);
            return ta != null ? ta.text : null;
        }
    }
}
