using System.IO;
using Newtonsoft.Json;

namespace SpaceGladiator.Data
{
    /// <summary>
    /// Immutable SSOT container holding all exported JSON game catalogs.
    /// </summary>
    public sealed class GameDatabase
    {
        public RarityDatabase Rarities { get; }
        public ChassisDatabase Chassis { get; }
        public ModuleDatabase Modules { get; }
        public RigDatabase Rigs { get; }
        public TechTreeDatabase TechTrees { get; }
        public LocalizationDatabase Localization { get; }
        public EnemyTypeDatabase EnemyTypes { get; }

        public GameDatabase(
            RarityDatabase rarities,
            ChassisDatabase chassis,
            ModuleDatabase modules,
            RigDatabase rigs,
            TechTreeDatabase techTrees,
            LocalizationDatabase localization,
            EnemyTypeDatabase enemyTypes)
        {
            Rarities = rarities;
            Chassis = chassis;
            Modules = modules;
            Rigs = rigs;
            TechTrees = techTrees;
            Localization = localization;
            EnemyTypes = enemyTypes;

            Rarities.BuildIndex();
            Chassis.BuildIndex();
            Modules.BuildIndex();
            Rigs.BuildIndex();
            TechTrees.BuildIndex();
            EnemyTypes.BuildIndex();
        }

        public static GameDatabase LoadFromJson(
            string rarityJson,
            string chassisJson,
            string modulesJson,
            string rigsJson,
            string techTreesJson,
            string i18nJson,
            string enemyTypesJson)
        {
            return new GameDatabase(
                Deserialize<RarityDatabase>(rarityJson, "rarity.json"),
                Deserialize<ChassisDatabase>(chassisJson, "chassis.json"),
                Deserialize<ModuleDatabase>(modulesJson, "modules.json"),
                Deserialize<RigDatabase>(rigsJson, "rigs.json"),
                Deserialize<TechTreeDatabase>(techTreesJson, "tech_trees.json"),
                Deserialize<LocalizationDatabase>(i18nJson, "i18n.json"),
                Deserialize<EnemyTypeDatabase>(enemyTypesJson, "enemy_types.json"));
        }

        public static GameDatabase LoadFromDirectory(string directoryPath)
        {
            if (string.IsNullOrEmpty(directoryPath) || !Directory.Exists(directoryPath))
                throw new DirectoryNotFoundException($"Data directory not found: '{directoryPath}'");

            return LoadFromJson(
                File.ReadAllText(Path.Combine(directoryPath, "rarity.json")),
                File.ReadAllText(Path.Combine(directoryPath, "chassis.json")),
                File.ReadAllText(Path.Combine(directoryPath, "modules.json")),
                File.ReadAllText(Path.Combine(directoryPath, "rigs.json")),
                File.ReadAllText(Path.Combine(directoryPath, "tech_trees.json")),
                File.ReadAllText(Path.Combine(directoryPath, "i18n.json")),
                File.ReadAllText(Path.Combine(directoryPath, "enemy_types.json")));
        }

        private static T Deserialize<T>(string json, string sourceName) where T : class
        {
            var result = JsonConvert.DeserializeObject<T>(json);
            if (result == null)
                throw new InvalidDataException($"Failed to deserialize '{sourceName}' as {typeof(T).Name}.");
            return result;
        }
    }
}
