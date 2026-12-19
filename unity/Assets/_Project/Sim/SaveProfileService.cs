using System;
using System.Collections.Generic;
using System.IO;
using Newtonsoft.Json;

namespace SpaceGladiator.Sim
{
    public sealed class SaveProfileData
    {
        [JsonProperty("schemaVersion")] public int SchemaVersion { get; set; } = 1;
        [JsonProperty("gladiatorPoints")] public int GladiatorPoints { get; set; } = 10;
        [JsonProperty("highScore")] public int HighScore { get; set; }
        [JsonProperty("bestStage")] public int BestStage { get; set; } = 1;
        [JsonProperty("totalRuns")] public int TotalRuns { get; set; }
        [JsonProperty("selectedChassisId")] public string SelectedChassisId { get; set; } = "striker";
        [JsonProperty("language")] public string Language { get; set; } = "ko";
        [JsonProperty("fontId")] public string FontId { get; set; } = "april16_promise";
        [JsonProperty("audioMaster")] public float AudioMaster { get; set; } = 1.0f;
        [JsonProperty("audioBgm")] public float AudioBgm { get; set; } = 1.0f;
        [JsonProperty("audioSfx")] public float AudioSfx { get; set; } = 1.0f;
        [JsonProperty("unlockedTechNodes")]
        public Dictionary<string, List<string>> UnlockedTechNodes { get; set; } = new Dictionary<string, List<string>>(StringComparer.Ordinal);
        [JsonProperty("savedLoadoutJson")] public string SavedLoadoutJson { get; set; }
    }

    /// <summary>
    /// Versioned, atomic JSON save/load profile manager in Pure C#.
    /// Recovers gracefully from missing or corrupt save files.
    /// </summary>
    public sealed class SaveProfileService
    {
        public const int CurrentSchemaVersion = 1;
        public string FilePath { get; }
        public SaveProfileData Data { get; private set; } = new SaveProfileData();

        public SaveProfileService(string filePath)
        {
            if (string.IsNullOrWhiteSpace(filePath))
                throw new ArgumentException("Save file path cannot be empty.", nameof(filePath));
            FilePath = filePath;
        }

        public SaveProfileData LoadOrCreateDefault()
        {
            try
            {
                if (!File.Exists(FilePath))
                {
                    Data = new SaveProfileData();
                    return Data;
                }

                string raw = File.ReadAllText(FilePath);
                if (string.IsNullOrWhiteSpace(raw))
                {
                    Data = new SaveProfileData();
                    return Data;
                }

                SaveProfileData parsed = JsonConvert.DeserializeObject<SaveProfileData>(raw);
                if (parsed == null)
                {
                    Data = new SaveProfileData();
                    return Data;
                }

                parsed.SchemaVersion = CurrentSchemaVersion;
                parsed.GladiatorPoints = Math.Max(0, parsed.GladiatorPoints);
                parsed.HighScore = Math.Max(0, parsed.HighScore);
                parsed.BestStage = Math.Max(1, parsed.BestStage);
                parsed.TotalRuns = Math.Max(0, parsed.TotalRuns);
                if (string.IsNullOrEmpty(parsed.SelectedChassisId)) parsed.SelectedChassisId = "striker";
                if (parsed.Language != "ko" && parsed.Language != "en") parsed.Language = "ko";
                parsed.UnlockedTechNodes ??= new Dictionary<string, List<string>>(StringComparer.Ordinal);

                Data = parsed;
                return Data;
            }
            catch
            {
                Data = new SaveProfileData();
                return Data;
            }
        }

        public bool SaveAtomic()
        {
            try
            {
                string dir = Path.GetDirectoryName(FilePath);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);

                Data.SchemaVersion = CurrentSchemaVersion;
                string json = JsonConvert.SerializeObject(Data, Formatting.Indented);
                string tmpPath = FilePath + ".tmp";
                File.WriteAllText(tmpPath, json);

                if (File.Exists(FilePath))
                {
                    File.Delete(FilePath);
                }
                File.Move(tmpPath, FilePath);
                return true;
            }
            catch
            {
                return false;
            }
        }

        public void SyncFromRuntime(TechTreeService techTree, LoadoutInventory inventory = null)
        {
            if (techTree != null)
            {
                Data.GladiatorPoints = techTree.GladiatorPoints;
                Data.UnlockedTechNodes = techTree.ExportUnlockedMap();
            }
            if (inventory != null)
            {
                Data.SelectedChassisId = inventory.ChassisId;
                Data.SavedLoadoutJson = inventory.SerializeLoadout();
            }
        }

        public void RecordRunResult(int score, int reachedStage, int earnedGp)
        {
            Data.TotalRuns++;
            if (score > Data.HighScore) Data.HighScore = score;
            if (reachedStage > Data.BestStage) Data.BestStage = reachedStage;
            if (earnedGp > 0) Data.GladiatorPoints += earnedGp;
        }
    }
}
