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
        public LoadoutInventory Inventory { get; private set; }

        private void Awake()
        {
            if (cameraController == null)
                cameraController = FindFirstObjectByType<ArenaCameraController>();
            if (arenaRenderer == null)
                arenaRenderer = GetComponent<DebugArenaRenderer>();

            Database = LoadResourcesDatabase();
            World = new SimulationWorld();

            if (Database != null)
            {
                Inventory = LoadoutInventory.CreateStarter(Database);
                World.Initialize(Database, Inventory, null, 1f, startStage1: true);
            }
            else
            {
                ShipBuildParams build = ShipBuildParams.CreateDefault();
                WeaponConfig primaryWeapon = WeaponConfig.CreateDefaultSpreadTurret();
                World.Initialize(in build, in primaryWeapon, 1f);
            }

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

                if (kb.f1Key.wasPressedThisFrame)
                    World.Enemies.SpawnWave(World.Ship, World.Rng, null, World.Arena, World.Events);
                if (kb.f2Key.wasPressedThisFrame)
                    World.StartStage(3, "dreadnought");
                if (kb.f3Key.wasPressedThisFrame)
                    World.StartStage(6, "ouroboros");
                if (kb.f4Key.wasPressedThisFrame)
                    World.StartStage(9, "citadel");
                if (kb.f5Key.wasPressedThisFrame)
                    World.StartStage(World.Stage.Number + 1);

                if (Database != null && Inventory != null)
                {
                    if (kb.digit1Key.wasPressedThisFrame) ApplyWeaponPreset(1);
                    else if (kb.digit2Key.wasPressedThisFrame) ApplyWeaponPreset(2);
                    else if (kb.digit3Key.wasPressedThisFrame) ApplyWeaponPreset(3);
                    else if (kb.digit4Key.wasPressedThisFrame) ApplyWeaponPreset(4);
                    else if (kb.digit5Key.wasPressedThisFrame) ApplyWeaponPreset(5);
                    else if (kb.digit6Key.wasPressedThisFrame) ApplyWeaponPreset(6);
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

        public void ApplyWeaponPreset(int preset)
        {
            if (Database == null || Inventory == null || World == null) return;

            Inventory.SetChassis("striker");
            for (int i = 0; i < Inventory.Slots.Count; i++)
                Inventory.UnequipModule(Inventory.Slots[i].Id);

            EquipIfPresent("thruster_1", "small drift thruster");
            EquipIfPresent("generator_1", "core generator");

            switch (preset)
            {
                case 2:
                    EquipIfPresent("primary_weapon_1", "laser emitter");
                    EquipIfPresent("secondary_weapon_1", "stasis field projector");
                    break;
                case 3:
                    EquipIfPresent("primary_weapon_1", "arc tesla coil");
                    EquipIfPresent("secondary_weapon_1", "kinetic barrier");
                    break;
                case 4:
                    EquipIfPresent("primary_weapon_1", "railgun");
                    EquipIfPresent("secondary_weapon_1", "assault drone bay");
                    break;
                case 5:
                    EquipIfPresent("primary_weapon_1", "homing missile");
                    EquipIfPresent("secondary_weapon_1", "space mine");
                    EquipIfPresent("defense_1", "defense drone bay");
                    break;
                case 6:
                    EquipIfPresent("primary_weapon_1", "plasma claymore");
                    EquipIfPresent("secondary_weapon_1", "hologram decoy generator");
                    break;
                default:
                    EquipIfPresent("primary_weapon_1", "spread turret");
                    EquipIfPresent("secondary_weapon_1", "emp bomb");
                    break;
            }

            World.SyncInventoryBuild(resetVitals: false, overdriveSync: false);
        }

        private void EquipIfPresent(string slotId, string moduleId)
        {
            if (Database.Modules.Get(moduleId) != null)
                Inventory.EquipModule(slotId, moduleId);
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
