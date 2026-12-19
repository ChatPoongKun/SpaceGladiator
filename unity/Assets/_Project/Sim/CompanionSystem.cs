using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public sealed class DroneState
    {
        public int Id;
        public string OwnerKey;
        public string Role;
        public Vec2 Position;
        public Vec2 Velocity;
        public float Angle;
        public float OrbitPhase;
        public float OrbitRadius;
        public float Radius;
        public float Armor;
        public float MaxArmor;
        public float FireInterval;
        public float FireCooldown;
        public float Damage;
        public float ProjectileSpeed;
        public float ProjectileRange;
        public bool Homing;
        public float HomingTurnRate;
        public float InterceptRadius;
        public float InterceptCooldown;
        public float InterceptDamage;
        public InterceptSpec InterceptProjectiles;
        public float HitFlash;
        public bool Dead;
    }

    public sealed class DecoyState
    {
        public int Id;
        public string OwnerKey;
        public string ChassisId;
        public Vec2 Position;
        public Vec2 Velocity;
        public float Angle;
        public float Radius;
        public float Armor;
        public float MaxArmor;
        public float Age;
        public float Duration;
        public float AggroRadius;
        public float RoamSpeed;
        public Vec2 Goal;
        public float GoalTimer;
        public bool CanAttack;
        public float DamageMult;
        public float AttackDamage;
        public float AttackInterval;
        public float AttackCooldown;
        public float ProjectileSpeed;
        public float ProjectileRange;
        public float HitFlash;
        public bool Dead;
        public List<WeaponConfig> PrimaryWeapons;
        public readonly Dictionary<string, float> WeaponCooldowns = new Dictionary<string, float>(StringComparer.Ordinal);
        public readonly Dictionary<string, float> AmmoRecharge = new Dictionary<string, float>(StringComparer.Ordinal);
        public readonly Dictionary<string, int> AmmoCount = new Dictionary<string, int>(StringComparer.Ordinal);

        public bool IsDestroyed => Dead || Armor <= 0f || Age >= Duration;
    }

    /// <summary>
    /// Autonomous assault/defense drones and holographic decoys matching src/combat/companions.lua.
    /// </summary>
    public sealed class CompanionSystem
    {
        private readonly List<DroneState> _drones = new List<DroneState>(16);
        private readonly List<DecoyState> _decoys = new List<DecoyState>(8);
        private readonly Dictionary<string, float> _spawnerTimers = new Dictionary<string, float>(StringComparer.Ordinal);
        private readonly HashSet<string> _activeSpawnerKeys = new HashSet<string>(StringComparer.Ordinal);
        private readonly List<string> _staleKeys = new List<string>(8);
        private readonly List<InterceptBeamEffect> _interceptBeams = new List<InterceptBeamEffect>(16);
        private readonly List<ExplosionEffect> _explosions = new List<ExplosionEffect>(16);
        private int _nextId = 1;

        public IReadOnlyList<DroneState> Drones => _drones;
        public IReadOnlyList<DecoyState> Decoys => _decoys;
        public IReadOnlyList<InterceptBeamEffect> InterceptBeams => _interceptBeams;
        public IReadOnlyList<ExplosionEffect> Explosions => _explosions;

        public bool TryGetDecoyPose(int decoyId, out Vec2 pos, out float angle)
        {
            for (int i = 0; i < _decoys.Count; i++)
            {
                var dec = _decoys[i];
                if (dec.Id == decoyId && !dec.IsDestroyed)
                {
                    pos = dec.Position;
                    angle = dec.Angle;
                    return true;
                }
            }
            pos = Vec2.Zero;
            angle = 0f;
            return false;
        }

        public int CountAliveDrones(string ownerKey)
        {
            int count = 0;
            for (int i = 0; i < _drones.Count; i++)
            {
                if (_drones[i].OwnerKey == ownerKey && !_drones[i].Dead && _drones[i].Armor > 0f)
                    count++;
            }
            return count;
        }

        public float GetSpawnerTimer(string ownerKey)
        {
            return _spawnerTimers.TryGetValue(ownerKey, out float t) ? t : 0f;
        }

        public void Clear()
        {
            for (int i = 0; i < _decoys.Count; i++)
                _decoys[i].Dead = true;
            _drones.Clear();
            _decoys.Clear();
            _spawnerTimers.Clear();
            _interceptBeams.Clear();
            _explosions.Clear();
        }

        public DroneState SpawnDrone(ShipState ship, WeaponConfig cfg, string ownerKey, ArenaBounds arena = null)
        {
            if (ship == null || cfg?.DroneBay == null) return null;
            return SpawnDrone(ship, cfg.DroneBay, ownerKey ?? cfg.DefId, arena);
        }

        public DroneState SpawnDrone(ShipState ship, DroneBaySpec db, string ownerKey, ArenaBounds arena = null)
        {
            if (ship == null || db == null) return null;
            string key = string.IsNullOrEmpty(ownerKey) ? "drone_bay" : ownerKey;
            int maxCount = Math.Max(1, db.MaxCount);

            int existingCount = 0;
            int oldestIdx = -1;
            for (int i = 0; i < _drones.Count; i++)
            {
                if (_drones[i].OwnerKey == key && !_drones[i].Dead)
                {
                    if (oldestIdx < 0) oldestIdx = i;
                    existingCount++;
                }
            }

            while (existingCount >= maxCount && oldestIdx >= 0)
            {
                var removed = _drones[oldestIdx];
                PushExplosion(removed.Position, 18f, 0.20f);
                _drones.RemoveAt(oldestIdx);
                existingCount--;
                oldestIdx = -1;
                for (int i = 0; i < _drones.Count; i++)
                {
                    if (_drones[i].OwnerKey == key && !_drones[i].Dead)
                    {
                        oldestIdx = i;
                        break;
                    }
                }
            }

            int id = _nextId++;
            float slotAngle = MathUtil.PositiveMod((id - 1) * (MathUtil.Tau / maxCount), MathUtil.Tau);
            Vec2 pos = ship.Position + Vec2.FromAngle(slotAngle) * 28f;
            if (arena != null) pos = arena.Wrap(pos);

            float maxArmor = MathF.Max(1f, db.Armor);
            var drone = new DroneState
            {
                Id = id,
                OwnerKey = key,
                Role = string.IsNullOrEmpty(db.Role) ? "assault" : db.Role,
                Position = pos,
                Velocity = ship.Velocity,
                Angle = ship.Angle,
                OrbitPhase = slotAngle,
                OrbitRadius = 56f + ((id % 2) * 14f),
                Radius = db.Radius > 0f ? db.Radius : 10f,
                Armor = maxArmor,
                MaxArmor = maxArmor,
                FireInterval = MathF.Max(0.1f, db.FireInterval),
                FireCooldown = 0.25f,
                Damage = db.Damage,
                ProjectileSpeed = db.ProjectileSpeed,
                ProjectileRange = db.ProjectileRange,
                Homing = db.Homing,
                HomingTurnRate = db.HomingTurnRate,
                InterceptRadius = db.InterceptRadius,
                InterceptCooldown = MathF.Max(0.05f, db.InterceptCooldown),
                InterceptDamage = MathF.Max(1f, db.InterceptDamage),
                InterceptProjectiles = db.InterceptProjectiles
            };
            _drones.Add(drone);
            PushExplosion(pos, 22f, 0.22f);
            return drone;
        }

        public DecoyState SpawnDecoy(
            ShipState ship,
            WeaponConfig cfg,
            string ownerKey,
            IReadOnlyList<WeaponConfig> primaryWeapons,
            ArenaBounds arena,
            Xoshiro128StarStar rng)
        {
            if (ship == null || cfg?.Decoy == null) return null;
            DecoySpec dc = cfg.Decoy;
            string key = string.IsNullOrEmpty(ownerKey) ? "decoy" : ownerKey;
            int maxActive = Math.Max(1, dc.MaxActive);

            int sameCount = 0;
            int oldestIdx = -1;
            for (int i = 0; i < _decoys.Count; i++)
            {
                if (_decoys[i].OwnerKey == key && !_decoys[i].IsDestroyed)
                {
                    if (oldestIdx < 0) oldestIdx = i;
                    sameCount++;
                }
            }

            while (sameCount >= maxActive && oldestIdx >= 0)
            {
                var removed = _decoys[oldestIdx];
                removed.Dead = true;
                PushExplosion(removed.Position, 28f, 0.24f);
                _decoys.RemoveAt(oldestIdx);
                sameCount--;
                oldestIdx = -1;
                for (int i = 0; i < _decoys.Count; i++)
                {
                    if (_decoys[i].OwnerKey == key && !_decoys[i].IsDestroyed)
                    {
                        oldestIdx = i;
                        break;
                    }
                }
            }

            int id = _nextId++;
            float aw = arena?.Width ?? ArenaBounds.BaseWidth;
            float ah = arena?.Height ?? ArenaBounds.BaseHeight;
            Vec2 fwd = Vec2.FromAngle(ship.Angle);
            Vec2 pos = new Vec2(
                MathUtil.Clamp(ship.Position.X + fwd.X * 26f, 50f, aw - 50f),
                MathUtil.Clamp(ship.Position.Y + fwd.Y * 26f, 50f, ah - 50f));
            Vec2 goal = PickRoamGoal(rng, pos, aw, ah);

            var scaledPrimary = new List<WeaponConfig>();
            if (primaryWeapons != null)
            {
                for (int i = 0; i < primaryWeapons.Count; i++)
                {
                    var w = primaryWeapons[i];
                    if (w != null && w.Installed && !w.Disabled &&
                        w.FireMode != WeaponFireMode.Decoy && w.FireMode != WeaponFireMode.DroneBay &&
                        w.Decoy == null && w.DroneBay == null)
                    {
                        var copy = w.ShallowCopy();
                        copy.DamageMult *= dc.DamageMult;
                        copy.BaseBatteryCost = 0f;
                        scaledPrimary.Add(copy);
                    }
                }
            }

            var decoy = new DecoyState
            {
                Id = id,
                OwnerKey = key,
                ChassisId = ship.ChassisId,
                Position = pos,
                Velocity = fwd * 160f,
                Angle = ship.Angle,
                Radius = ShipConstants.Radius,
                Armor = MathF.Max(1f, dc.Armor),
                MaxArmor = MathF.Max(1f, dc.Armor),
                Duration = MathF.Max(0.5f, dc.Duration),
                AggroRadius = dc.AggroRadius > 0f ? dc.AggroRadius : 1200f,
                RoamSpeed = dc.RoamSpeed > 0f ? dc.RoamSpeed : 220f,
                Goal = goal,
                GoalTimer = 2.0f,
                CanAttack = dc.CanAttack,
                DamageMult = dc.DamageMult,
                AttackDamage = dc.AttackDamage,
                AttackInterval = MathF.Max(0.08f, dc.AttackInterval),
                AttackCooldown = 0.25f,
                ProjectileSpeed = dc.ProjectileSpeed,
                ProjectileRange = dc.ProjectileRange,
                PrimaryWeapons = scaledPrimary
            };

            _decoys.Add(decoy);
            PushExplosion(pos, 34f, 0.26f);
            return decoy;
        }

        public bool DamageDrone(DroneState drone, float amount)
        {
            if (drone == null || drone.Dead || drone.Armor <= 0f || amount <= 0f) return false;
            drone.Armor = MathF.Max(0f, drone.Armor - amount);
            drone.HitFlash = 0.14f;
            if (drone.Armor <= 0f)
            {
                drone.Dead = true;
                PushExplosion(drone.Position, drone.Radius * 2.4f, 0.28f);
                return true;
            }
            return false;
        }

        public bool DamageDecoy(DecoyState decoy, float amount)
        {
            if (decoy == null || decoy.IsDestroyed || amount <= 0f) return false;
            decoy.Armor = MathF.Max(0f, decoy.Armor - amount);
            decoy.HitFlash = 0.14f;
            if (decoy.Armor <= 0f)
            {
                decoy.Dead = true;
                PushExplosion(decoy.Position, decoy.Radius * 2.4f, 0.28f);
                return true;
            }
            return false;
        }

        public Vec2 GetAggroPosition(ShipState ship, Vec2 fromPos)
        {
            float bestDistSq = float.PositiveInfinity;
            Vec2 bestPos = ship != null ? ship.Position : Vec2.Zero;
            for (int i = 0; i < _decoys.Count; i++)
            {
                var dec = _decoys[i];
                if (dec.IsDestroyed) continue;
                float dSq = (dec.Position - fromPos).LengthSquared;
                if (dSq <= dec.AggroRadius * dec.AggroRadius && dSq < bestDistSq)
                {
                    bestDistSq = dSq;
                    bestPos = dec.Position;
                }
            }
            return bestPos;
        }

        public void Update(
            float dt,
            ShipState ship,
            TurretState turret,
            ProjectilePool pool,
            ComputedBuild build,
            ITargetQuery targets,
            ArenaBounds arena,
            Xoshiro128StarStar rng,
            SimEventBuffer events)
        {
            if (dt <= 0f) return;

            for (int i = _explosions.Count - 1; i >= 0; i--)
            {
                var ex = _explosions[i];
                ex.Age += dt;
                if (ex.Age >= ex.Lifetime)
                {
                    _explosions[i] = _explosions[_explosions.Count - 1];
                    _explosions.RemoveAt(_explosions.Count - 1);
                }
                else
                {
                    _explosions[i] = ex;
                }
            }

            for (int i = _interceptBeams.Count - 1; i >= 0; i--)
            {
                var ib = _interceptBeams[i];
                ib.Age += dt;
                if (ib.Age >= ib.Lifetime)
                {
                    _interceptBeams[i] = _interceptBeams[_interceptBeams.Count - 1];
                    _interceptBeams.RemoveAt(_interceptBeams.Count - 1);
                }
                else
                {
                    _interceptBeams[i] = ib;
                }
            }

            _activeSpawnerKeys.Clear();
            if (build != null && ship != null && !ship.IsDestroyed)
            {
                ProcessDroneSpawners(build.PrimaryWeaponModules, "p", dt, ship, arena);
                ProcessDroneSpawners(build.SecondaryWeaponModules, "s", dt, ship, arena);
                if (build.DefenseDroneBays != null)
                {
                    for (int i = 0; i < build.DefenseDroneBays.Count; i++)
                    {
                        var db = build.DefenseDroneBays[i];
                        string key = $"d_{db.DefId}_{i}";
                        StepSpawner(key, db, dt, ship, arena);
                    }
                }
            }

            // Cleanup removed spawners
            _staleKeys.Clear();
            foreach (string k in _spawnerTimers.Keys)
            {
                if (!_activeSpawnerKeys.Contains(k)) _staleKeys.Add(k);
            }
            for (int i = 0; i < _staleKeys.Count; i++)
                _spawnerTimers.Remove(_staleKeys[i]);

            // Update drones
            for (int i = _drones.Count - 1; i >= 0; i--)
            {
                var d = _drones[i];
                if (d.Dead || d.Armor <= 0f)
                {
                    _drones.RemoveAt(i);
                    continue;
                }

                d.HitFlash = MathF.Max(0f, d.HitFlash - dt);
                d.OrbitPhase = MathUtil.PositiveMod(d.OrbitPhase + dt * 1.15f, MathUtil.Tau);

                if (ship != null)
                {
                    Vec2 targetOrbit = arena.Wrap(ship.Position + Vec2.FromAngle(d.OrbitPhase) * d.OrbitRadius);
                    Vec2 delta = arena.WrappedDelta(d.Position, targetOrbit);
                    float dist = delta.Length;
                    float desiredSpd = MathF.Min(360f, dist * 4.8f);
                    Vec2 desiredVel = dist > 1e-3f ? (delta / dist) * desiredSpd : Vec2.Zero;
                    float blend = MathF.Min(1f, dt * 7.5f);
                    d.Velocity += (desiredVel - d.Velocity) * blend;
                    d.Position = arena.Wrap(d.Position + d.Velocity * dt);
                }

                d.FireCooldown = MathF.Max(0f, d.FireCooldown - dt);
                if (d.Role == "defense")
                {
                    if (targets != null && targets.TryFindNearestEnemyShot(d.Position, d.InterceptRadius, out int shotId, out Vec2 shotPos))
                    {
                        float aimAngle = arena.WrappedDelta(d.Position, shotPos).ToAngle();
                        d.Angle = TurnToward(d.Angle, aimAngle, MathUtil.Tau * 2.4f, dt);
                        if (d.FireCooldown <= 0f)
                        {
                            targets.DamageShot(shotId, d.InterceptDamage, shotPos);
                            _interceptBeams.Add(new InterceptBeamEffect
                            {
                                Start = d.Position,
                                End = shotPos,
                                Age = 0f,
                                Lifetime = 0.14f
                            });
                            d.FireCooldown = d.InterceptCooldown;
                        }
                    }
                    else if (d.Velocity.LengthSquared > 100f)
                    {
                        d.Angle = TurnToward(d.Angle, d.Velocity.ToAngle(), MathUtil.Tau, dt);
                    }
                }
                else
                {
                    if (targets != null && targets.TryFindNearestTarget(d.Position, d.ProjectileRange * 1.15f, -1, out int tid, out Vec2 tPos))
                    {
                        float aimAngle = arena.WrappedDelta(d.Position, tPos).ToAngle();
                        d.Angle = TurnToward(d.Angle, aimAngle, MathUtil.Tau * 1.2f, dt);
                        if (d.FireCooldown <= 0f && pool != null && turret != null)
                        {
                            Vec2 vel = Vec2.FromAngle(d.Angle) * d.ProjectileSpeed;
                            float life = d.ProjectileRange / MathF.Max(50f, d.ProjectileSpeed);
                            pool.Spawn(new ProjectileState
                            {
                                Id = ++turret.NextProjectileId,
                                Position = d.Position,
                                StartPosition = d.Position,
                                PrevPosition = d.Position,
                                Velocity = vel,
                                Angle = d.Angle,
                                Age = 0f,
                                Lifetime = life,
                                BaseLifetime = life,
                                Speed = d.ProjectileSpeed,
                                Damage = d.Damage,
                                Radius = 3.5f,
                                FireMode = WeaponFireMode.Projectile,
                                Style = "homing_dart",
                                ImpactStyle = "scatter_ring",
                                IsCompanion = true,
                                LastHitTargetId = -1,
                                Homing = d.Homing,
                                HomingTurnRate = d.HomingTurnRate,
                                HomingMode = "nearest",
                                HomingTargetId = tid,
                                Intercept = d.InterceptProjectiles
                            });
                            d.FireCooldown = d.FireInterval;
                        }
                    }
                    else if (d.Velocity.LengthSquared > 100f)
                    {
                        d.Angle = TurnToward(d.Angle, d.Velocity.ToAngle(), MathUtil.Tau, dt);
                    }
                }
            }

            // Update decoys
            for (int i = _decoys.Count - 1; i >= 0; i--)
            {
                var dec = _decoys[i];
                dec.Age += dt;
                if (dec.IsDestroyed)
                {
                    turret?.StopCompanionBeams(dec.Id);
                    PushExplosion(dec.Position, dec.Radius * 2.2f, 0.26f);
                    _decoys.RemoveAt(i);
                    continue;
                }

                dec.HitFlash = MathF.Max(0f, dec.HitFlash - dt);
                dec.GoalTimer -= dt;
                Vec2 toGoal = dec.Goal - dec.Position;
                if (dec.GoalTimer <= 0f || toGoal.LengthSquared < 36f * 36f)
                {
                    dec.Goal = PickRoamGoal(rng, dec.Position, arena.Width, arena.Height);
                    dec.GoalTimer = 2.0f + (rng != null ? rng.NextFloat() * 1.2f : 0.6f);
                    toGoal = dec.Goal - dec.Position;
                }

                float goalLen = toGoal.Length;
                Vec2 desiredVel = goalLen > 1e-3f ? (toGoal / goalLen) * dec.RoamSpeed : Vec2.Zero;
                dec.Velocity += (desiredVel - dec.Velocity) * MathF.Min(1f, dt * 4.2f);
                dec.Position = new Vec2(
                    MathUtil.Clamp(dec.Position.X + dec.Velocity.X * dt, 40f, arena.Width - 40f),
                    MathUtil.Clamp(dec.Position.Y + dec.Velocity.Y * dt, 40f, arena.Height - 40f));

                // Tick decoy weapon cooldowns and ammo recharge
                if (dec.WeaponCooldowns.Count > 0)
                {
                    _staleKeys.Clear();
                    foreach (var kv in dec.WeaponCooldowns) _staleKeys.Add(kv.Key);
                    for (int k = 0; k < _staleKeys.Count; k++)
                    {
                        string wk = _staleKeys[k];
                        float nv = dec.WeaponCooldowns[wk] - dt;
                        if (nv <= 1e-4f) dec.WeaponCooldowns.Remove(wk);
                        else dec.WeaponCooldowns[wk] = nv;
                    }
                }
                if (dec.PrimaryWeapons != null)
                {
                    for (int wi = 0; wi < dec.PrimaryWeapons.Count; wi++)
                    {
                        var wc = dec.PrimaryWeapons[wi];
                        if (wc?.Ammo == null) continue;
                        string wk = !string.IsNullOrEmpty(wc.SlotId) ? wc.SlotId : $"pw_{wi}";
                        int maxA = Math.Max(1, wc.Ammo.Max);
                        if (!dec.AmmoCount.TryGetValue(wk, out int curA)) { curA = maxA; dec.AmmoCount[wk] = curA; }
                        if (curA < maxA)
                        {
                            float tmr = (dec.AmmoRecharge.TryGetValue(wk, out float prevT) ? prevT : 0f) + dt;
                            float recIv = MathF.Max(0.02f, wc.Ammo.RechargeInterval);
                            while (tmr >= recIv && curA < maxA) { tmr -= recIv; curA++; }
                            dec.AmmoCount[wk] = curA;
                            dec.AmmoRecharge[wk] = curA >= maxA ? 0f : tmr;
                        }
                    }
                }

                if (dec.CanAttack && targets != null &&
                    targets.TryFindNearestTarget(dec.Position, dec.ProjectileRange * 1.2f, -1, out _, out Vec2 targetPos))
                {
                    float aimAngle = (targetPos - dec.Position).ToAngle();
                    dec.Angle = TurnToward(dec.Angle, aimAngle, MathUtil.Tau * 2.2f, dt);

                    bool aimed = MathF.Abs(MathUtil.ShortestAngleDiff(dec.Angle, aimAngle)) <= 18f * (MathUtil.Pi / 180f);
                    if (aimed && pool != null && turret != null)
                    {
                        if (dec.PrimaryWeapons != null && dec.PrimaryWeapons.Count > 0)
                        {
                            for (int wi = 0; wi < dec.PrimaryWeapons.Count; wi++)
                            {
                                var wc = dec.PrimaryWeapons[wi];
                                if (wc == null || wc.Disabled || wc.KineticBarrier != null || wc.DroneBay != null || wc.Decoy != null) continue;
                                string wk = !string.IsNullOrEmpty(wc.SlotId) ? wc.SlotId : $"pw_{wi}";
                                if (dec.WeaponCooldowns.ContainsKey(wk)) continue;
                                if (wc.Ammo != null)
                                {
                                    int curA = dec.AmmoCount.TryGetValue(wk, out int ca) ? ca : Math.Max(1, wc.Ammo.Max);
                                    if (curA < 1) continue;
                                    dec.AmmoCount[wk] = curA - 1;
                                }
                                if (turret.FireWeapon(ship, targetPos, wc, pool, this, targets, dec.PrimaryWeapons, arena, rng, events,
                                    free: true, fromBurst: false, fixedAngle: dec.Angle, chargeRatio: wc.Charge != null ? 1f : 0f,
                                    isCompanion: true, decoyId: dec.Id, weaponKey: wk, burstIndex: 1,
                                    damageMultOverride: dec.DamageMult > 0f ? dec.DamageMult : 0.5f, originOverride: dec.Position))
                                {
                                    float iv = wc.Ammo != null ? MathF.Max(0.02f, wc.Ammo.FireInterval) : MathF.Max(0.05f, wc.FireInterval * wc.CooldownMult);
                                    dec.WeaponCooldowns[wk] = iv;
                                }
                            }
                        }
                        else
                        {
                            dec.AttackCooldown -= dt;
                            if (dec.AttackCooldown <= 0f)
                            {
                                float dmg = dec.AttackDamage * dec.DamageMult;
                                Vec2 vel = Vec2.FromAngle(dec.Angle) * dec.ProjectileSpeed;
                                float life = dec.ProjectileRange / MathF.Max(50f, dec.ProjectileSpeed);
                                pool.Spawn(new ProjectileState
                                {
                                    Id = ++turret.NextProjectileId,
                                    Position = dec.Position + Vec2.FromAngle(dec.Angle) * 18f,
                                    StartPosition = dec.Position,
                                    PrevPosition = dec.Position,
                                    Velocity = vel,
                                    Angle = dec.Angle,
                                    Age = 0f,
                                    Lifetime = life,
                                    BaseLifetime = life,
                                    Speed = dec.ProjectileSpeed,
                                    Damage = dmg,
                                    Radius = 3.5f,
                                    FireMode = WeaponFireMode.Projectile,
                                    Style = "twin_dart",
                                    ImpactStyle = "scatter_ring",
                                    IsCompanion = true,
                                    LastHitTargetId = -1
                                });
                                dec.AttackCooldown = dec.AttackInterval;
                            }
                        }
                    }
                }
                else if (dec.Velocity.LengthSquared > 100f)
                {
                    dec.Angle = TurnToward(dec.Angle, dec.Velocity.ToAngle(), MathUtil.Tau, dt);
                }
            }
        }

        private void ProcessDroneSpawners(IReadOnlyList<WeaponConfig> list, string prefix, float dt, ShipState ship, ArenaBounds arena)
        {
            if (list == null) return;
            for (int i = 0; i < list.Count; i++)
            {
                var w = list[i];
                if (w?.DroneBay == null || !w.DroneBay.AutoDeploy) continue;
                string key = !string.IsNullOrEmpty(w.SlotId) ? $"{prefix}_{w.SlotId}" : $"{prefix}_{w.DefId}_{i}";
                StepSpawner(key, w.DroneBay, dt, ship, arena);
            }
        }

        private void StepSpawner(string key, DroneBaySpec db, float dt, ShipState ship, ArenaBounds arena)
        {
            _activeSpawnerKeys.Add(key);
            int aliveCount = 0;
            for (int i = 0; i < _drones.Count; i++)
            {
                if (_drones[i].OwnerKey == key && !_drones[i].Dead && _drones[i].Armor > 0f)
                    aliveCount++;
            }

            if (aliveCount >= Math.Max(1, db.MaxCount))
            {
                _spawnerTimers[key] = 0f;
                return;
            }

            float timer = _spawnerTimers.TryGetValue(key, out float prev) ? prev + dt : dt;
            float interval = MathF.Max(0.25f, db.SpawnInterval);
            while (timer >= interval && aliveCount < db.MaxCount)
            {
                timer -= interval;
                SpawnDrone(ship, db, key, arena);
                aliveCount++;
            }
            _spawnerTimers[key] = aliveCount >= db.MaxCount ? 0f : timer;
        }

        private void PushExplosion(Vec2 pos, float radius, float lifetime)
        {
            _explosions.Add(new ExplosionEffect
            {
                Position = pos,
                Radius = radius,
                Age = 0f,
                Lifetime = lifetime,
                Style = "companion"
            });
        }

        private static Vec2 PickRoamGoal(Xoshiro128StarStar rng, Vec2 curPos, float arenaW, float arenaH)
        {
            float padX = MathF.Min(110f, arenaW * 0.15f);
            float padY = MathF.Min(100f, arenaH * 0.15f);
            float minX = padX;
            float maxX = MathF.Max(padX + 10f, arenaW - padX);
            float minY = padY;
            float maxY = MathF.Max(padY + 10f, arenaH - padY);

            if (rng != null)
            {
                for (int attempt = 0; attempt < 6; attempt++)
                {
                    float gx = minX + rng.NextFloat() * (maxX - minX);
                    float gy = minY + rng.NextFloat() * (maxY - minY);
                    var candidate = new Vec2(gx, gy);
                    if ((candidate - curPos).LengthSquared >= 180f * 180f)
                        return candidate;
                }
            }
            return new Vec2((minX + maxX) * 0.5f, (minY + maxY) * 0.5f);
        }

        private static float TurnToward(float current, float target, float rate, float dt)
        {
            float diff = MathUtil.ShortestAngleDiff(current, target);
            float maxStep = rate * dt;
            if (MathF.Abs(diff) <= maxStep)
                return MathUtil.PositiveMod(target, MathUtil.Tau);
            return MathUtil.PositiveMod(current + (diff > 0f ? maxStep : -maxStep), MathUtil.Tau);
        }
    }
}
