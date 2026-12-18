using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace SpaceGladiator.Data
{
    public sealed class EnemyTypeDef
    {
        [JsonProperty("index")] public int Index { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("vertices")] public float[] Vertices { get; set; } = Array.Empty<float>();
        [JsonProperty("radius")] public float Radius { get; set; }
        [JsonProperty("mass")] public float Mass { get; set; }
        [JsonProperty("evadeSpeed")] public float EvadeSpeed { get; set; }
        [JsonProperty("turnSpeed")] public float TurnSpeed { get; set; }
        [JsonProperty("thrust")] public float Thrust { get; set; }
        [JsonProperty("brake")] public float Brake { get; set; }
        [JsonProperty("maxSpeed")] public float MaxSpeed { get; set; }
        [JsonProperty("patrolMin")] public float PatrolMin { get; set; }
        [JsonProperty("patrolMax")] public float PatrolMax { get; set; }
        [JsonProperty("arrivalRadius")] public float ArrivalRadius { get; set; }
        [JsonProperty("combatPower")] public float CombatPower { get; set; }
        [JsonProperty("maxHp")] public float MaxHp { get; set; }
    }

    public sealed class EnemyTypeDatabase
    {
        [JsonProperty("coordinateSystem")] public string CoordinateSystem { get; set; }
        [JsonProperty("items")] public List<EnemyTypeDef> Items { get; set; } = new List<EnemyTypeDef>();

        private Dictionary<string, EnemyTypeDef> _byName;

        public void BuildIndex()
        {
            _byName = new Dictionary<string, EnemyTypeDef>(StringComparer.OrdinalIgnoreCase);
            foreach (var item in Items)
            {
                if (!string.IsNullOrEmpty(item?.Name))
                    _byName[item.Name] = item;
            }
        }

        public EnemyTypeDef Get(string name)
        {
            if (_byName == null) BuildIndex();
            return !string.IsNullOrEmpty(name) && _byName.TryGetValue(name, out var def) ? def : null;
        }
    }
}
