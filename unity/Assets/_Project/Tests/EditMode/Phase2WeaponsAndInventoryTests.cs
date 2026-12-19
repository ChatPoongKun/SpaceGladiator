using System;
using System.Collections.Generic;
using System.IO;
using NUnit.Framework;
using SpaceGladiator.Core;
using SpaceGladiator.Data;
using SpaceGladiator.Sim;
using UnityEngine;
using SimCollision = SpaceGladiator.Sim.Collision2D;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class Phase2WeaponsAndInventoryTests
    {
        private GameDatabase _db;

        private sealed class MockTarget
        {
            public int Id;
            public Vec2 Position;
            public float Radius = 18f;
            public float Hp = 1000f;
            public float MaxHp = 1000f;
            public float DamageTaken;
            public float EmpTimer;
            public float SlowMult = 1f;
            public float SlowTimer;
            public bool IsBoss;
            public bool Alive => Hp > 0f;
        }

        private sealed class MockShot
        {
            public int Id;
            public Vec2 Position;
            public float Radius = 5f;
            public float Hp = 10f;
            public float SlowMult = 1f;
            public float SlowTimer;
            public bool Alive => Hp > 0f;
        }

        private sealed class MockTargetQuery : ITargetQuery
        {
            public readonly List<MockTarget> Targets = new List<MockTarget>();
            public readonly List<MockShot> Shots = new List<MockShot>();
            public int NextTargetId = 1;
            public int NextShotId = 100;

            public MockTarget AddTarget(Vec2 pos, float hp = 1000f, float radius = 18f, bool isBoss = false)
            {
                var t = new MockTarget
                {
                    Id = NextTargetId++,
                    Position = pos,
                    Radius = radius,
                    Hp = hp,
                    MaxHp = hp,
                    IsBoss = isBoss
                };
                Targets.Add(t);
                return t;
            }

            public MockShot AddShot(Vec2 pos, float hp = 5f, float radius = 5f)
            {
                var s = new MockShot
                {
                    Id = NextShotId++,
                    Position = pos,
                    Hp = hp,
                    Radius = radius
                };
                Shots.Add(s);
                return s;
            }

            public bool TryFindNearestTarget(Vec2 origin, float maxRange, int excludeTargetId, out int targetId, out Vec2 targetPos)
            {
                float maxSq = maxRange * maxRange;
                float bestSq = float.PositiveInfinity;
                targetId = 0;
                targetPos = Vec2.Zero;
                bool found = false;

                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive || t.Id == excludeTargetId) continue;
                    float dSq = (t.Position - origin).LengthSquared;
                    if (dSq <= maxSq && dSq < bestSq)
                    {
                        bestSq = dSq;
                        targetId = t.Id;
                        targetPos = t.Position;
                        found = true;
                    }
                }
                return found;
            }

            public bool TryFindNearestTargetExcluding(Vec2 origin, float maxRange, HashSet<int> excludeTargetIds, out int targetId, out Vec2 targetPos)
            {
                float maxSq = maxRange * maxRange;
                float bestSq = float.PositiveInfinity;
                targetId = 0;
                targetPos = Vec2.Zero;
                bool found = false;

                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive || (excludeTargetIds != null && excludeTargetIds.Contains(t.Id))) continue;
                    float dSq = (t.Position - origin).LengthSquared;
                    if (dSq <= maxSq && dSq < bestSq)
                    {
                        bestSq = dSq;
                        targetId = t.Id;
                        targetPos = t.Position;
                        found = true;
                    }
                }
                return found;
            }

            public bool HasTargetWithinTrigger(Vec2 origin, float triggerRadius)
            {
                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive) continue;
                    float r = triggerRadius + t.Radius;
                    if ((t.Position - origin).LengthSquared <= r * r)
                        return true;
                }
                return false;
            }

            public void FindCapsuleHitsAll(Vec2 start, Vec2 end, float capsuleRadius, HashSet<int> alreadyHit, List<TargetHitInfo> results)
            {
                Vec2 seg = end - start;
                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive || (alreadyHit != null && alreadyHit.Contains(t.Id))) continue;
                    float dist = SimCollision.ClosestDistance(start - t.Position, seg, out float tHit);
                    if (dist <= capsuleRadius + t.Radius)
                    {
                        results.Add(new TargetHitInfo { TargetId = t.Id, HitPosition = start + seg * tHit, T = tHit, IsBoss = t.IsBoss });
                    }
                }
                results.Sort((a, b) => a.T.CompareTo(b.T));
            }

            public bool TryFindForwardConeTarget(Vec2 origin, float aimAngle, float coneHalfAngleRad, float maxRange, Vec2 cursorWorld, float cursorPriorityRadius, out int targetId, out Vec2 targetPos)
            {
                float maxSq = maxRange * maxRange;
                float bestSq = float.PositiveInfinity;
                targetId = 0;
                targetPos = Vec2.Zero;
                bool found = false;

                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive) continue;
                    Vec2 d = t.Position - origin;
                    float dSq = d.LengthSquared;
                    if (dSq > maxSq) continue;
                    float angDiff = MathF.Abs(MathUtil.ShortestAngleDiff(aimAngle, d.ToAngle()));
                    if (angDiff <= coneHalfAngleRad && dSq < bestSq)
                    {
                        bestSq = dSq;
                        targetId = t.Id;
                        targetPos = t.Position;
                        found = true;
                    }
                }
                return found;
            }

            public bool TryGetTargetPosition(int targetId, out Vec2 pos, out bool alive)
            {
                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (t.Id == targetId)
                    {
                        pos = t.Position;
                        alive = t.Alive;
                        return true;
                    }
                }
                pos = Vec2.Zero;
                alive = false;
                return false;
            }

            public bool TryFindSegmentHit(Vec2 start, Vec2 end, int excludeTargetId, out TargetHitInfo hit)
            {
                Vec2 seg = end - start;
                float bestT = float.PositiveInfinity;
                hit = default;
                bool found = false;

                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive || t.Id == excludeTargetId) continue;
                    if (SimCollision.CircleEntry(start - t.Position, seg, t.Radius, out float thit) && thit < bestT)
                    {
                        bestT = thit;
                        hit = new TargetHitInfo
                        {
                            TargetId = t.Id,
                            HitPosition = start + seg * thit,
                            T = thit,
                            IsBoss = t.IsBoss
                        };
                        found = true;
                    }
                }
                return found;
            }

            public void FindSegmentHitsAll(Vec2 start, Vec2 end, HashSet<int> alreadyHit, List<TargetHitInfo> results)
            {
                Vec2 seg = end - start;
                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive) continue;
                    if (alreadyHit != null && alreadyHit.Contains(t.Id)) continue;
                    if (SimCollision.CircleEntry(start - t.Position, seg, t.Radius, out float thit))
                    {
                        results.Add(new TargetHitInfo
                        {
                            TargetId = t.Id,
                            HitPosition = start + seg * thit,
                            T = thit,
                            IsBoss = t.IsBoss
                        });
                    }
                }
                results.Sort((a, b) => a.T.CompareTo(b.T));
            }

            public void DamageTarget(int targetId, float damage, Vec2 hitPos)
            {
                for (int i = 0; i < Targets.Count; i++)
                {
                    if (Targets[i].Id == targetId)
                    {
                        Targets[i].Hp = MathF.Max(0f, Targets[i].Hp - damage);
                        Targets[i].DamageTaken += damage;
                        return;
                    }
                }
            }

            public bool HitArea(Vec2 center, float radius, float damage)
            {
                bool any = false;
                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive) continue;
                    float r = radius + t.Radius;
                    if ((t.Position - center).LengthSquared <= r * r)
                    {
                        t.Hp = MathF.Max(0f, t.Hp - damage);
                        t.DamageTaken += damage;
                        any = true;
                    }
                }
                return any;
            }

            public void ApplyEmp(int targetId, float duration)
            {
                for (int i = 0; i < Targets.Count; i++)
                {
                    if (Targets[i].Id == targetId)
                    {
                        Targets[i].EmpTimer = MathF.Max(Targets[i].EmpTimer, duration);
                        return;
                    }
                }
            }

            public bool ApplyEmpArea(Vec2 center, float radius, float duration)
            {
                bool any = false;
                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive) continue;
                    float r = radius + t.Radius;
                    if ((t.Position - center).LengthSquared <= r * r)
                    {
                        t.EmpTimer = MathF.Max(t.EmpTimer, duration);
                        any = true;
                    }
                }
                return any;
            }

            public void ApplySlowArea(Vec2 center, float radius, float speedMult, float duration)
            {
                for (int i = 0; i < Targets.Count; i++)
                {
                    var t = Targets[i];
                    if (!t.Alive) continue;
                    float r = radius + t.Radius;
                    if ((t.Position - center).LengthSquared <= r * r)
                    {
                        t.SlowMult = MathF.Min(t.SlowMult, speedMult);
                        t.SlowTimer = MathF.Max(t.SlowTimer, duration);
                    }
                }
            }

            public void FindShotSegmentHits(Vec2 start, Vec2 end, float radiusBonus, HashSet<int> alreadyHitShots, List<ShotHitInfo> results)
            {
                Vec2 seg = end - start;
                for (int i = 0; i < Shots.Count; i++)
                {
                    var s = Shots[i];
                    if (!s.Alive) continue;
                    if (alreadyHitShots != null && alreadyHitShots.Contains(s.Id)) continue;
                    if (SimCollision.CircleEntry(start - s.Position, seg, s.Radius + radiusBonus, out float thit))
                    {
                        results.Add(new ShotHitInfo
                        {
                            ShotId = s.Id,
                            HitPosition = start + seg * thit,
                            T = thit
                        });
                    }
                }
                results.Sort((a, b) => a.T.CompareTo(b.T));
            }

            public bool TryFindNearestEnemyShot(Vec2 origin, float maxRadius, out int shotId, out Vec2 shotPos)
            {
                float maxSq = maxRadius * maxRadius;
                float bestSq = float.PositiveInfinity;
                shotId = 0;
                shotPos = Vec2.Zero;
                bool found = false;
                for (int i = 0; i < Shots.Count; i++)
                {
                    var s = Shots[i];
                    if (!s.Alive) continue;
                    float dSq = (s.Position - origin).LengthSquared;
                    if (dSq <= maxSq && dSq < bestSq)
                    {
                        bestSq = dSq;
                        shotId = s.Id;
                        shotPos = s.Position;
                        found = true;
                    }
                }
                return found;
            }

            public void DamageShot(int shotId, float damage, Vec2 hitPos)
            {
                for (int i = 0; i < Shots.Count; i++)
                {
                    if (Shots[i].Id == shotId)
                    {
                        Shots[i].Hp = MathF.Max(0f, Shots[i].Hp - damage);
                        return;
                    }
                }
            }

            public void DamageShotsArea(Vec2 center, float radius, float damage)
            {
                for (int i = 0; i < Shots.Count; i++)
                {
                    var s = Shots[i];
                    if (!s.Alive) continue;
                    float r = radius + s.Radius;
                    if ((s.Position - center).LengthSquared <= r * r)
                        s.Hp = MathF.Max(0f, s.Hp - damage);
                }
            }

            public void ApplyShotSlowArea(Vec2 center, float radius, float speedMult, float duration)
            {
                for (int i = 0; i < Shots.Count; i++)
                {
                    var s = Shots[i];
                    if (!s.Alive) continue;
                    float r = radius + s.Radius;
                    if ((s.Position - center).LengthSquared <= r * r)
                    {
                        s.SlowMult = MathF.Min(s.SlowMult, speedMult);
                        s.SlowTimer = MathF.Max(s.SlowTimer, duration);
                    }
                }
            }
        }

        [OneTimeSetUp]
        public void SetUp()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            _db = GameDatabase.LoadFromDirectory(dataDir);
            Assert.That(_db, Is.Not.Null);
        }

        [Test]
        public void LoadoutInventory_EquipRigValidationCloneAndSerialization_RoundTrips()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            Assert.That(inv.ChassisId, Is.EqualTo("striker"));
            Assert.That(inv.Slots.Count, Is.EqualTo(5));
            Assert.That(inv.GetSlot("primary_weapon_1").Module.DefId, Is.EqualTo("spread turret"));

            // Category mismatch rejected (secondary weapon cannot enter primary_weapon slot)
            Assert.That(inv.CanEquipModule("primary_weapon_1", "stasis field projector", out _), Is.False);
            Assert.That(inv.EquipModule("secondary_weapon_1", "stasis field projector"), Is.True);

            // Socket rig_barrel_extension into primary slot socket 0
            RigInstance barrelRig = inv.CreateRig("rig_barrel_extension");
            Assert.That(inv.EquipRig("primary_weapon_1", 0, barrelRig, out _), Is.True);

            // Build check: shotCount increased +1 on primary weapon
            var ctx = new BuildEvalContext();
            var build = StatCalculator.ComputeBuild(_db, inv, in ctx);
            Assert.That(build.PrimaryWeaponModules.Count, Is.EqualTo(1));
            Assert.That(build.PrimaryWeaponModules[0].ShotCount + build.PrimaryWeaponModules[0].ExtraCount, Is.GreaterThanOrEqualTo(4));
            Assert.That(build.SecondaryWeaponModules.Count, Is.EqualTo(1));
            Assert.That(build.TotalDps, Is.GreaterThan(0f));

            // Required primary slot missing triggers validation warning
            inv.UnequipModule("primary_weapon_1");
            var validation = inv.ValidateLoadout(in ctx);
            Assert.That(validation.IsValid, Is.False);
            Assert.That(validation.Warnings.Exists(w => w.Code == "missing_primary_weapon"), Is.True);

            inv.EquipModule("primary_weapon_1", "spread turret");
            inv.EquipRig("primary_weapon_1", 0, inv.CreateRig("rig_barrel_extension"), out _);

            // Clone preserves rigs; Serialize -> Deserialize roundtrip preserves slots
            var cloned = inv.Clone();
            Assert.That(cloned.GetSlot("primary_weapon_1").Module.Sockets[0]?.DefId, Is.EqualTo("rig_barrel_extension"));

            string serialized = inv.SerializeLoadout();
            Assert.That(serialized, Does.Contain("format=hardpoints_v1"));
            var restored = LoadoutInventory.DeserializeLoadout(_db, serialized);
            Assert.That(restored, Is.Not.Null);
            Assert.That(restored.ChassisId, Is.EqualTo("striker"));
            Assert.That(restored.GetSlot("primary_weapon_1").Module.DefId, Is.EqualTo("spread turret"));
            Assert.That(restored.GetSlot("secondary_weapon_1").Module.DefId, Is.EqualTo("stasis field projector"));
        }

        [Test]
        public void StatCalculator_WeightOverloadAndConditionalBuffs_ComputeExpectedPenaltiesAndBonuses()
        {
            // Smoothstep check: 200% = 0%, 250% = 50%, 300% = 100%, >300% = Blocked
            StatCalculator.EvaluateWeightStatus(200f, 100f, out var s200, out _, out int p200, out _, out _);
            Assert.That(s200, Is.EqualTo(WeightStatus.Normal));
            StatCalculator.ComputeWeightOverloadPenalty(s200, p200, out float r200, out int pct200);
            Assert.That(pct200, Is.EqualTo(0));
            Assert.That(r200, Is.EqualTo(0f));

            StatCalculator.EvaluateWeightStatus(250f, 100f, out var s250, out _, out int p250, out _, out _);
            Assert.That(s250, Is.EqualTo(WeightStatus.Overload));
            StatCalculator.ComputeWeightOverloadPenalty(s250, p250, out _, out int pct250);
            Assert.That(pct250, Is.EqualTo(50));

            StatCalculator.EvaluateWeightStatus(310f, 100f, out var s310, out _, out _, out _, out _);
            Assert.That(s310, Is.EqualTo(WeightStatus.Blocked));

            // Conditional rig checks: rig_flywheel + rig_phase_amp
            var inv = LoadoutInventory.CreateStarter(_db);
            inv.EquipRig("primary_weapon_1", 0, inv.CreateRig("rig_flywheel"), out _);
            inv.EquipModule("thruster_1", "phase shift thruster");
            inv.EquipRig("thruster_1", 0, inv.CreateRig("rig_phase_amp"), out _);

            var normalBuild = StatCalculator.ComputeBuild(_db, inv, new BuildEvalContext());
            var activeBuild = StatCalculator.ComputeBuild(_db, inv, new BuildEvalContext
            {
                FlywheelActive = true,
                PhaseAmpActive = true
            });

            Assert.That(normalBuild.FlywheelDuration, Is.GreaterThan(0f));
            Assert.That(normalBuild.PhaseAmpDuration, Is.GreaterThan(0f));
            Assert.That(activeBuild.PrimaryWeaponModules[0].FireInterval, Is.LessThan(normalBuild.PrimaryWeaponModules[0].FireInterval));

            // Special modules: kinetic dynamo, overcharge barrier coil
            inv.EquipModule("generator_1", "kinetic dynamo");
            inv.EquipModule("defense_1", "overcharge barrier coil");
            var specialBuild = StatCalculator.ComputeBuild(_db, inv, new BuildEvalContext());
            Assert.That(specialBuild.DecelEnergyGain, Is.GreaterThan(0f));
            Assert.That(specialBuild.BoostShieldRegenEffects.Count, Is.EqualTo(1));

            inv.EquipModule("generator_1", "overdrive core");
            var odBuild = StatCalculator.ComputeBuild(_db, inv, new BuildEvalContext());
            Assert.That(odBuild.OverdriveMaxDuration, Is.GreaterThan(0f));
        }

        [Test]
        public void TurretState_BeamRailgunPlasmaAndChainWeapons_HitTargetsAndApplyEffects()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            var targetQuery = new MockTargetQuery();
            var targetA = targetQuery.AddTarget(new Vec2(640f, 520f), 1000f, 20f);
            var targetB = targetQuery.AddTarget(new Vec2(680f, 560f), 1000f, 20f);

            // 1. Laser emitter (instant beam)
            inv.EquipModule("primary_weapon_1", "laser emitter");
            var world = new SimulationWorld(seed: 12345UL);
            world.Initialize(_db, inv, targetQuery, 1f);
            var aimUp = new Vec2(640f, 700f);

            for (int i = 0; i < 10; i++)
            {
                world.Tick(new InputCommand { AimWorldPosition = aimUp, FirePrimary = true });
            }
            Assert.That(targetA.DamageTaken, Is.GreaterThan(0f));
            Assert.That(world.Turret.BeamSegments.Count, Is.GreaterThan(0));

            // 2. Railgun (charge + high-speed piercing slug hitting both inline targets)
            inv.EquipModule("primary_weapon_1", "railgun");
            var inlineQuery = new MockTargetQuery();
            var front = inlineQuery.AddTarget(new Vec2(640f, 480f), 500f, 22f);
            var back = inlineQuery.AddTarget(new Vec2(640f, 580f), 500f, 22f);
            world.Initialize(_db, inv, inlineQuery, 1f);

            float chargeTime = world.ComputedBuild.PrimaryWeaponModules[0].Charge?.MaxTime ?? 0.5f;
            int chargeTicks = (int)MathF.Ceiling(chargeTime / SimulationWorld.FixedDt) + 2;
            for (int i = 0; i < chargeTicks; i++)
                world.Tick(new InputCommand { AimWorldPosition = aimUp, FirePrimary = true });
            for (int i = 0; i < 10; i++)
                world.Tick(new InputCommand { AimWorldPosition = aimUp, FirePrimary = false });

            Assert.That(front.DamageTaken, Is.GreaterThan(0f));
            Assert.That(back.DamageTaken, Is.GreaterThan(0f));

            // 3. Arc tesla coil (chain lightning bounces A -> B)
            inv.EquipModule("primary_weapon_1", "arc tesla coil");
            targetA.DamageTaken = 0f;
            targetB.DamageTaken = 0f;
            world.Initialize(_db, inv, targetQuery, 1f);
            bool sawChainArc = false;
            for (int i = 0; i < 15; i++)
            {
                world.Tick(new InputCommand { AimWorldPosition = aimUp, FirePrimary = true });
                if (world.Turret.ChainArcs.Count > 0) sawChainArc = true;
            }
            Assert.That(targetA.DamageTaken, Is.GreaterThan(0f));
            Assert.That(targetB.DamageTaken, Is.GreaterThan(0f));
            Assert.That(sawChainArc, Is.True);

            // 4. Plasma claymore (channelled multi-tick beam)
            inv.EquipModule("primary_weapon_1", "plasma claymore");
            targetA.DamageTaken = 0f;
            world.Initialize(_db, inv, targetQuery, 1f);
            for (int i = 0; i < 15; i++)
                world.Tick(new InputCommand { AimWorldPosition = aimUp, FirePrimary = true });
            Assert.That(targetA.DamageTaken, Is.GreaterThan(0f));
        }

        [Test]
        public void TurretState_RocketsMinesStasisSpinupAndKineticBarrier_BehavePerSpec()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            var targetQuery = new MockTargetQuery();
            var target = targetQuery.AddTarget(new Vec2(640f, 520f), 2000f, 24f);

            // 1. Standard missile pod (primary_weapon, 6-burst curved rockets)
            inv.EquipModule("primary_weapon_1", "standard missile pod");
            var world = new SimulationWorld(seed: 777UL);
            world.Initialize(_db, inv, targetQuery, 1f);
            var aimTarget = new Vec2(640f, 520f);
            for (int i = 0; i < 60; i++)
                world.Tick(new InputCommand { AimWorldPosition = aimTarget, FirePrimary = true });
            Assert.That(target.DamageTaken, Is.GreaterThan(0f));

            // 2. Stasis field projector + Spinup accelerator cannon
            inv.EquipModule("primary_weapon_1", "spinup accelerator cannon");
            inv.EquipModule("secondary_weapon_1", "stasis field projector");
            world.Initialize(_db, inv, targetQuery, 1f);

            for (int i = 0; i < 50; i++)
                world.Tick(new InputCommand { AimWorldPosition = aimTarget, FirePrimary = true, FireSecondary = true });

            Assert.That(world.Turret.SlowFields.Count, Is.GreaterThan(0));
            Assert.That(world.Turret.ShotsFired, Is.GreaterThan(3));

            // 3. Kinetic barrier active damage reduction while holding secondary (at normal weight)
            inv.EquipModule("primary_weapon_1", "spread turret");
            inv.EquipModule("secondary_weapon_1", "kinetic barrier");
            world.Initialize(_db, inv, null, 1f);
            world.Tick(new InputCommand { AimWorldPosition = new Vec2(640f, 700f), FireSecondary = true });
            Assert.That(world.Ship.DirectionalBarrierActive, Is.True);

            float shieldBefore = world.Ship.Shield;
            world.ApplyDamageToPlayer(100f, new Vec2(0f, -1f));
            float damageTakenFront = shieldBefore - world.Ship.Shield;
            Assert.That(damageTakenFront, Is.EqualTo(80f).Within(1e-2f));

            // Rear attack bypasses the front barrier cone (grant invuln clear first)
            world.Ship.InvulnTimer = 0f;
            float shieldBeforeRear = world.Ship.Shield;
            world.ApplyDamageToPlayer(100f, new Vec2(0f, 1f));
            float damageTakenRear = shieldBeforeRear - world.Ship.Shield;
            Assert.That(damageTakenRear, Is.EqualTo(100f).Within(1e-2f));
        }

        [Test]
        public void CompanionSystem_DronesInterceptAndDecoy_WorkDeterministically()
        {
            var inv = LoadoutInventory.CreateStarter(_db);
            inv.EquipModule("secondary_weapon_1", "assault drone bay");
            inv.EquipModule("defense_1", "defense drone bay");

            var targetQuery = new MockTargetQuery();
            var enemy = targetQuery.AddTarget(new Vec2(640f, 540f), 1000f, 22f);

            var world = new SimulationWorld(seed: 999UL);
            world.Initialize(_db, inv, targetQuery, 1f);

            // Spawn enemy shot close to ship so defense drone intercepts it
            var enemyShot = targetQuery.AddShot(world.Ship.Position + new Vec2(90f, 20f), hp: 1f);

            Assert.That(world.ComputedBuild.SecondaryWeaponModules.Count, Is.EqualTo(1));
            Assert.That(world.ComputedBuild.SecondaryWeaponModules[0].DroneBay, Is.Not.Null);
            Assert.That(world.ComputedBuild.DefenseDroneBays.Count, Is.EqualTo(1));

            // Wait until both autoDeploy bays finish their initial spawnInterval (accounting for any overload scaling)
            float maxSpawnIv = MathF.Max(
                world.ComputedBuild.SecondaryWeaponModules[0].DroneBay.SpawnInterval,
                world.ComputedBuild.DefenseDroneBays[0].SpawnInterval);
            int spawnTicks = (int)MathF.Ceiling((maxSpawnIv + 1.2f) / SimulationWorld.FixedDt);
            for (int i = 0; i < spawnTicks; i++)
            {
                world.Tick(new InputCommand
                {
                    AimWorldPosition = enemy.Position
                });
            }

            Assert.That(world.Companions.Drones.Count, Is.GreaterThanOrEqualTo(2));
            Assert.That(enemyShot.Alive, Is.False);
            Assert.That(enemy.DamageTaken, Is.GreaterThan(0f));

            // Switch secondary to hologram decoy generator and deploy a decoy
            inv.EquipModule("secondary_weapon_1", "hologram decoy generator");
            world.Initialize(_db, inv, targetQuery, 1f);
            for (int i = 0; i < 15; i++)
            {
                world.Tick(new InputCommand
                {
                    AimWorldPosition = enemy.Position,
                    FireSecondary = i < 5
                });
            }

            Assert.That(world.Companions.Decoys.Count, Is.GreaterThanOrEqualTo(1));
            Vec2 aggroPos = world.Companions.GetAggroPosition(world.Ship, world.Companions.Decoys[0].Position + new Vec2(40f, 0f));
            Assert.That((aggroPos - world.Companions.Decoys[0].Position).Length, Is.LessThan(1f));
        }
    }
}
