using System;
using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using SpaceGladiator.Core;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// 1:1 data-driven port of src/data/module_effects.lua.
    /// Merges module stats/effect descriptors with socketed rigs, tag modifiers,
    /// conditional buffs (Flywheel, PhaseAmp), and weight/overdrive penalties.
    /// </summary>
    public static class ModuleEffectsPipeline
    {
        public static double ApplyTagPercent(ModuleDatabase db, ModuleDef def, string statKey, double value, double pct)
        {
            if (Math.Abs(pct) < 1e-9) return value;

            StatPenaltyMode mode = (db != null && def != null)
                ? db.GetStatPenaltyMode(def, statKey)
                : StatPenaltyMode.Decrease;

            double result;
            if (mode == StatPenaltyMode.Increase)
            {
                result = pct > 0.0 ? (value / (1.0 + pct)) : (value * (1.0 - pct));
            }
            else if (mode == StatPenaltyMode.SignedDelay)
            {
                if (pct > 0.0)
                    result = value > 0.0 ? (value / (1.0 + pct)) : (value * (1.0 + pct));
                else
                    result = value > 0.0 ? (value * (1.0 - pct)) : (value * (1.0 + pct));
            }
            else
            {
                result = value * Math.Max(0.05, 1.0 + pct);
            }

            if (db != null && db.IsIntegerMin1Stat(statKey))
            {
                if (value <= 0.0) return 0.0;
                return Math.Max(1.0, Math.Floor(result + 0.5));
            }
            return result;
        }

        public static double ResolveRiggedWeight(double baseWeight, IReadOnlyList<RigDef> rigs)
        {
            double w = baseWeight;
            if (rigs == null || rigs.Count == 0)
                return Math.Max(0.0, w);

            double add = 0.0;
            double mult = 1.0;
            for (int i = 0; i < rigs.Count; i++)
            {
                JObject mods = rigs[i]?.Modifiers;
                if (mods == null) continue;
                if (TryGetNumber(mods, "weight", out double wAdd)) add += wAdd;
                if (TryGetNumber(mods, "weightMult", out double wMult)) mult *= wMult;
            }
            return Math.Max(0.0, (w + add) * mult);
        }

        public static float ComputeLowBatteryPowerBonus(LowBatteryPowerSpec lbp, ShipState ship)
        {
            if (lbp == null || ship == null) return 0f;
            float usableMax = ship.UsableMaxBattery;
            if (usableMax <= 0f) return 0f;

            float ratio = MathUtil.Clamp(ship.Battery / usableMax, 0f, 1f);
            if (ratio > lbp.StartRatio + 1e-6f) return 0f;
            if (ratio <= lbp.MaxRatio + 1e-6f) return lbp.MaxBonus;

            float span = MathF.Max(1e-6f, lbp.StartRatio - lbp.MaxRatio);
            float t = (lbp.StartRatio - ratio) / span;
            return lbp.MinBonus + t * (lbp.MaxBonus - lbp.MinBonus);
        }

        public static double? ResolveRiggedStat(
            ModuleDatabase db,
            ModuleDef def,
            string statKey,
            double? baseVal,
            IReadOnlyList<RigDef> rigs,
            double overloadPenalty,
            double extraPenalty,
            in BuildEvalContext ctx)
        {
            double? val = baseVal;
            if (rigs != null && rigs.Count > 0)
            {
                string tagId = def?.GetStatTag(statKey);
                double add = 0.0;
                double mult = 1.0;
                double tagPctSum = 0.0;
                double tagCostMult = 1.0;
                List<double> allTagsPenalties = null;

                for (int i = 0; i < rigs.Count; i++)
                {
                    JObject mods = rigs[i]?.Modifiers;
                    if (mods == null) continue;

                    if (TryGetNumber(mods, statKey, out double mAdd))
                        add += mAdd;
                    if (TryGetNumber(mods, statKey + "Mult", out double mMult))
                        mult *= mMult;

                    if (!string.IsNullOrEmpty(tagId))
                    {
                        if (mods["tagAdd"] is JObject tagAddObj && val.HasValue && TryGetNumber(tagAddObj, tagId, out double tAdd))
                            add += tAdd;

                        if (mods["tagPct"] is JObject tagPctObj && TryGetNumber(tagPctObj, tagId, out double tPct))
                            tagPctSum += tPct;

                        if (tagId == "cost" && TryGetNumber(mods, "tagCostMult", out double tCostMult))
                            tagCostMult *= tCostMult;

                        if (TryGetNumber(mods, "allTagsPenalty", out double allPen) && allPen > 0.0)
                        {
                            allTagsPenalties ??= new List<double>();
                            allTagsPenalties.Add(allPen);
                        }

                        if (ctx.FlywheelActive && mods["onBrakeTagBuff"]?["tagPct"] is JObject brakeTagPct &&
                            TryGetNumber(brakeTagPct, tagId, out double bPct))
                        {
                            tagPctSum += bPct;
                        }

                        if (ctx.PhaseAmpActive && mods["onPhaseShiftTagBuff"]?["tagPct"] is JObject phaseTagPct &&
                            TryGetNumber(phaseTagPct, tagId, out double pPct))
                        {
                            tagPctSum += pPct;
                        }
                    }
                }

                if (add != 0.0 || mult != 1.0)
                    val = ((val ?? 0.0) + add) * mult;

                if (val.HasValue && Math.Abs(tagPctSum) > 1e-9)
                    val = ApplyTagPercent(db, def, statKey, val.Value, tagPctSum);

                if (val.HasValue && Math.Abs(tagCostMult - 1.0) > 1e-9)
                    val = val.Value * tagCostMult;

                if (val.HasValue && allTagsPenalties != null && db != null)
                {
                    foreach (double penRatio in allTagsPenalties)
                        val = db.ApplyOverloadPenalty(def, statKey, val.Value, penRatio);
                }
            }

            if (val.HasValue && def != null && db != null)
                val = db.ApplyTagPenalties(def, statKey, val.Value, overloadPenalty, extraPenalty);

            return val;
        }

        public static JObject MergeEffects(ModuleDef def, IReadOnlyList<RigDef> rigs)
        {
            var merged = new JObject();
            if (def?.Effects != null)
                MergeInto(merged, def.Effects);

            if (rigs == null || rigs.Count == 0)
                return merged;

            for (int i = 0; i < rigs.Count; i++)
            {
                RigDef rig = rigs[i];
                if (rig == null) continue;

                if (rig.Effects != null)
                    MergeInto(merged, rig.Effects);

                JObject mods = rig.Modifiers;
                if (mods == null) continue;

                if (mods.TryGetValue("homing", out var homingTok) && homingTok.Type == JTokenType.Boolean)
                {
                    var homingObj = EnsureObject(merged, "homing");
                    homingObj["enabled"] = homingTok.Value<bool>();
                    if (TryGetNumber(mods, "homingTurnRate", out double tr))
                    {
                        double prev = TryGetNumber(homingObj, "turnRate", out double p) ? p : 0.0;
                        homingObj["turnRate"] = prev + tr;
                    }
                }
                if (mods.TryGetValue("homingMode", out var hmTok) && hmTok.Type == JTokenType.String)
                {
                    EnsureObject(merged, "homing")["mode"] = hmTok.Value<string>();
                }
                if (mods.TryGetValue("pierceCount", out var pcTok) &&
                    (pcTok.Type == JTokenType.Integer || pcTok.Type == JTokenType.Float))
                {
                    var pierceObj = EnsureObject(merged, "pierce");
                    int prev = TryGetNumber(pierceObj, "count", out double p) ? (int)p : 0;
                    int add = pcTok.Value<int>();
                    pierceObj["count"] = (prev >= 999999 || add >= 999999) ? 999999 : prev + add;
                }
                if (TryGetNumber(mods, "empDuration", out double empDur))
                {
                    var empObj = EnsureObject(merged, "emp");
                    double prev = TryGetNumber(empObj, "duration", out double p) ? p : 0.0;
                    empObj["duration"] = prev + empDur;
                }
                if (mods.TryGetValue("decoyCanAttack", out var decAtkTok) && decAtkTok.Type == JTokenType.Boolean)
                {
                    EnsureObject(merged, "decoy")["canAttack"] = decAtkTok.Value<bool>();
                }
                if (mods.TryGetValue("linearFlight", out var lfTok) && lfTok.Type == JTokenType.Boolean)
                {
                    merged["linearFlight"] = lfTok.Value<bool>();
                }
                if (mods.TryGetValue("disableBoost", out var dbTok) && dbTok.Type == JTokenType.Boolean)
                {
                    merged["disableBoost"] = dbTok.Value<bool>();
                }
                if (TryGetNumber(mods, "phaseShiftDistance", out double psDist))
                {
                    var psObj = EnsureObject(merged, "phaseShift");
                    double prev = TryGetNumber(psObj, "distance", out double p) ? p : 0.0;
                    psObj["distance"] = prev + psDist;
                    if (!psObj.ContainsKey("duration")) psObj["duration"] = 0.1;
                }
                if (TryGetNumber(mods, "boostFlameDamage", out double bfDmg))
                {
                    var bfObj = EnsureObject(merged, "boostFlame");
                    double prev = TryGetNumber(bfObj, "damage", out double p) ? p : 0.0;
                    bfObj["damage"] = prev + bfDmg;
                    if (!bfObj.ContainsKey("tickInterval")) bfObj["tickInterval"] = 0.1;
                    if (!bfObj.ContainsKey("length")) bfObj["length"] = 160;
                    if (!bfObj.ContainsKey("width")) bfObj["width"] = 28;
                    if (!bfObj.ContainsKey("visualScale")) bfObj["visualScale"] = 2.0;
                }
                if (TryGetNumber(mods, "decelEnergyGain", out double decelGain))
                {
                    var deObj = EnsureObject(merged, "decelEnergy");
                    double prev = TryGetNumber(deObj, "ratio", out double p) ? p : 0.0;
                    deObj["ratio"] = prev + decelGain;
                }
                if (TryGetNumber(mods, "damageReduction", out double dr))
                {
                    double prev = TryGetNumber(merged, "damageReduction", out double p) ? p : 0.0;
                    merged["damageReduction"] = prev + dr;
                }
                if (mods.TryGetValue("interceptProjectiles", out var ipTok) && ipTok.Type == JTokenType.Boolean)
                {
                    EnsureObject(merged, "interceptProjectiles")["enabled"] = ipTok.Value<bool>();
                }
                if (TryGetNumber(mods, "interceptDamage", out double ipDmg))
                {
                    var ipObj = EnsureObject(merged, "interceptProjectiles");
                    if (!ipObj.ContainsKey("enabled")) ipObj["enabled"] = true;
                    double prev = TryGetNumber(ipObj, "damage", out double p) ? p : 0.0;
                    ipObj["damage"] = prev + ipDmg;
                }
                if (TryGetNumber(mods, "interceptRadiusBonus", out double ipRad))
                {
                    var ipObj = EnsureObject(merged, "interceptProjectiles");
                    if (!ipObj.ContainsKey("enabled")) ipObj["enabled"] = true;
                    ipObj["radiusBonus"] = ipRad;
                }
                if (mods.TryGetValue("interceptConsumeOnHit", out var ipConTok) && ipConTok.Type == JTokenType.Boolean)
                {
                    var ipObj = EnsureObject(merged, "interceptProjectiles");
                    if (!ipObj.ContainsKey("enabled")) ipObj["enabled"] = true;
                    ipObj["consumeOnHit"] = ipConTok.Value<bool>();
                }
            }

            return merged;
        }

        public static WeaponConfig BuildWeaponConfig(
            ModuleDatabase db,
            ModuleDef def,
            ModuleInstance modInstance,
            HardpointSlotDef slot,
            double overloadPenalty,
            double extraPenalty,
            in BuildEvalContext ctx)
        {
            IReadOnlyList<RigDef> rigs = ExtractRigDefs(modInstance);
            BuildEvalContext evalCtx = ctx;

            double? Stat(string key, double? baseVal)
            {
                if (def == null && !baseVal.HasValue) return null;
                return ResolveRiggedStat(db, def, key, baseVal, rigs, overloadPenalty, extraPenalty, in evalCtx);
            }

            double? GetOpt(string key) => (def != null && def.TryGetNumericStat(key, out double v)) ? v : (double?)null;

            JObject eff = MergeEffects(def, rigs);

            var cfg = new WeaponConfig
            {
                SlotId = slot?.Id ?? modInstance?.SlotId,
                SlotType = slot?.SlotType ?? def?.Category,
                ModuleInstanceId = modInstance?.Id ?? 0,
                DefId = def?.Id,
                Name = def?.Name,
                WeaponIndex = def?.WeaponIndex,
                FireMode = WeaponConfig.ParseFireMode(def?.FireMode),
                ProjectileStyle = def?.ProjectileStyle ?? (def?.FireMode == "beam" ? "snap_beam" : (def?.FireMode == "rocket" ? "salvo_lance" : "twin_dart")),
                ImpactStyle = def?.ImpactStyle ?? (def?.FireMode == "beam" ? "beam_impact" : (def?.FireMode == "rocket" ? "salvo_spark" : "scatter_ring")),
                FireSfx = def?.FireSfx ?? (def?.FireMode == "beam" ? "laser" : (def?.FireMode == "rocket" ? "missile" : "projectile")),
                ImpactSfx = def?.ImpactSfx ?? "impact",
                FireInterval = (float)(Stat("fireInterval", def?.FireInterval) ?? 0.18),
                BeamDuration = (float)(Stat("beamDuration", GetOpt("beamDuration")) ?? 0.0),
                BeamTickInterval = (float)(Stat("beamTickInterval", GetOpt("beamTickInterval")) ?? 0.1),
                Damage = (float)(Stat("damage", def?.Damage) ?? 0.0),
                ShotCount = Math.Max(1, (int)Math.Floor((Stat("shotCount", def?.ShotCount) ?? 1.0) + 0.5)),
                BurstCount = Math.Max(1, (int)Math.Floor((Stat("burstCount", GetOpt("burstCount")) ?? 1.0) + 0.5)),
                BurstInterval = (float)(GetOpt("burstInterval") ?? 0.06),
                EjectBend = (float)(GetOpt("ejectBend") ?? 38.0),
                SpreadDeg = (float)(GetOpt("spreadDeg") ?? 0.0),
                AngleInaccuracy = (float)(GetOpt("angleInaccuracy") ?? 0.0),
                TargetScatterRadius = (float)(GetOpt("targetScatterRadius") ?? 0.0),
                ProjectileSpeed = (float)(Stat("projectileSpeed", def?.ProjectileSpeed) ?? 900.0),
                ProjectileRange = def?.FireMode == "beam" && def?.ProjectileRange == null
                    ? (float)(Stat("projectileRange", null) ?? 0.0)
                    : (float)(Stat("projectileRange", def?.ProjectileRange) ?? 600.0),
                BlastRadius = (float)(Stat("blastRadius", GetOpt("blastRadius")) ?? 90.0),
                Installed = modInstance != null,
                BaseBatteryCost = (float)Math.Max(0.0, Stat("baseBatteryCost", def?.BaseBatteryCost ?? 0.0) ?? 0.0),
                ProjectileSpeedJitter = TryGetNumber(eff, "projectileSpeedJitter", out double psj) ? (float)psj : 0f,
                LinearFlight = TryGetBool(eff, "linearFlight", false)
            };

            if (def?.ExtraFields != null && def.ExtraFields.TryGetValue("ejectAnglesDeg", out var eaTok) && eaTok is JArray eaArr && eaArr.Count > 0)
            {
                cfg.EjectAnglesDeg = new float[eaArr.Count];
                for (int i = 0; i < eaArr.Count; i++)
                    cfg.EjectAnglesDeg[i] = eaArr[i].Value<float>();
            }

            if (eff["charge"] is JObject chObj)
            {
                double maxT = Stat("chargeMaxTime", TryGetNumber(chObj, "maxTime", out double cm) ? cm : 1.5) ?? 1.5;
                double baseExtra = TryGetNumber(chObj, "extraBatteryCost", out double ceb) ? ceb : (GetOpt("extraBatteryCost") ?? 0.0);
                double extraCost = Stat("extraBatteryCost", baseExtra) ?? 0.0;
                cfg.Charge = new ChargeSpec
                {
                    MaxTime = (float)Math.Max(0.05, maxT),
                    DamageMultMax = TryGetNumber(chObj, "damageMultMax", out double dmm) ? (float)dmm : 1f,
                    RangeMultMax = TryGetNumber(chObj, "rangeMultMax", out double rmm) ? (float)rmm : 1f,
                    SpeedMultMax = TryGetNumber(chObj, "speedMultMax", out double smm) ? (float)smm : 1f,
                    ExtraBatteryCost = (float)Math.Max(0.0, extraCost)
                };
            }

            if (eff["pierce"] is JObject pObj)
            {
                if (TryGetNumber(pObj, "count", out double pCnt))
                    cfg.PierceCount = Math.Max(0, (int)pCnt);
                else if (!pObj.TryGetValue("count", out var cTok) || cTok.Type == JTokenType.Null)
                    cfg.PierceCount = int.MaxValue;
            }

            if (eff["homing"] is JObject hObj && TryGetBool(hObj, "enabled", true))
            {
                cfg.Homing = true;
                cfg.HomingTurnRate = TryGetNumber(hObj, "turnRate", out double htr) ? (float)htr : 3.0f;
                cfg.HomingMode = hObj["mode"]?.Value<string>() ?? "nearest";
                cfg.HomingConeRad = TryGetNumber(hObj, "coneHalfAngleRad", out double hcr)
                    ? (float)hcr
                    : 65f * (MathUtil.Pi / 180f);
            }

            if (eff["ammo"] is JObject aObj)
            {
                int aMax = Math.Max(1, (int)Math.Floor((Stat("ammoMax", TryGetNumber(aObj, "max", out double am) ? am : 1.0) ?? 1.0) + 0.5));
                float aRec = (float)Math.Max(0.02, Stat("ammoRechargeInterval", TryGetNumber(aObj, "rechargeInterval", out double ari) ? ari : 1.0) ?? 1.0);
                float aFire = (float)Math.Max(0.02, Stat("fireInterval", TryGetNumber(aObj, "fireInterval", out double afi) ? afi : (def?.FireInterval ?? 0.1)) ?? 0.1);
                cfg.Ammo = new AmmoSpec { Max = aMax, RechargeInterval = aRec, FireInterval = aFire };
            }

            if (eff["mine"] is JObject mObj)
            {
                float br = (float)(Stat("blastRadius", TryGetNumber(mObj, "blastRadius", out double mbr) ? mbr : (GetOpt("blastRadius") ?? 75.0)) ?? 75.0);
                cfg.Mine = new MineSpec
                {
                    EjectSpeedMin = TryGetNumber(mObj, "ejectSpeedMin", out double esMin) ? (float)esMin : 155f,
                    EjectSpeedMax = TryGetNumber(mObj, "ejectSpeedMax", out double esMax) ? (float)esMax : 245f,
                    Drag = TryGetNumber(mObj, "drag", out double mDrag) ? (float)mDrag : 4.0f,
                    ArmDelay = TryGetNumber(mObj, "armDelay", out double mArm) ? (float)mArm : 0.22f,
                    ChainDelay = TryGetNumber(mObj, "chainDelay", out double mChain) ? (float)mChain : 0.08f,
                    TriggerRadius = TryGetNumber(mObj, "triggerRadius", out double mTrig) ? (float)mTrig : 26f,
                    BlastRadius = br,
                    Lifetime = TryGetNumber(mObj, "lifetime", out double mLife) ? (float)mLife : 4.0f,
                    RandomDirection = TryGetBool(mObj, "randomDirection", true)
                };
            }

            if (eff["emp"] is JObject empObj)
            {
                double baseEmp = TryGetNumber(def?.Effects?["emp"] as JObject, "duration", out double ed) ? ed : (GetOpt("empDuration") ?? 0.0);
                cfg.EmpDuration = (float)(Stat("empDuration", baseEmp) ?? 0.0);
            }

            if (eff["droneBay"] is JObject dObj)
            {
                cfg.DroneBay = new DroneBaySpec
                {
                    DefId = def?.Id,
                    Role = dObj["role"]?.Value<string>() ?? "assault",
                    AutoDeploy = TryGetBool(dObj, "autoDeploy", true),
                    MaxCount = Math.Max(1, (int)Math.Floor((Stat("droneMaxCount", TryGetNumber(dObj, "maxCount", out double dmc) ? dmc : 1.0) ?? 1.0) + 0.5)),
                    SpawnInterval = (float)Math.Max(0.2, Stat("droneSpawnInterval", TryGetNumber(dObj, "spawnInterval", out double dsi) ? dsi : 5.0) ?? 5.0),
                    Armor = (float)Math.Max(1.0, Stat("droneArmor", TryGetNumber(dObj, "armor", out double da) ? da : 100.0) ?? 100.0),
                    Radius = TryGetNumber(dObj, "radius", out double drad) ? (float)drad : 10f,
                    Damage = (float)Math.Max(1.0, Stat("damage", TryGetNumber(dObj, "damage", out double dd) ? dd : (def?.Damage ?? 30.0)) ?? 30.0),
                    FireInterval = (float)Math.Max(0.05, Stat("fireInterval", TryGetNumber(dObj, "fireInterval", out double dfi) ? dfi : (def?.FireInterval ?? 0.85)) ?? 0.85),
                    ProjectileRange = (float)Math.Max(50.0, Stat("projectileRange", TryGetNumber(dObj, "projectileRange", out double dpr) ? dpr : (def?.ProjectileRange ?? 500.0)) ?? 500.0),
                    ProjectileSpeed = (float)Math.Max(50.0, Stat("projectileSpeed", TryGetNumber(dObj, "projectileSpeed", out double dps) ? dps : (def?.ProjectileSpeed ?? 600.0)) ?? 600.0),
                    Homing = TryGetBool(dObj, "homing", true),
                    HomingTurnRate = TryGetNumber(dObj, "homingTurnRate", out double dhtr) ? (float)dhtr : 200f * (MathUtil.Pi / 180f)
                };
            }

            if (eff["decoy"] is JObject decObj)
            {
                double baseMult = TryGetNumber(decObj, "damageMult", out double ddm) ? ddm : 0.5;
                cfg.Decoy = new DecoySpec
                {
                    CanAttack = TryGetBool(decObj, "canAttack", true),
                    MaxActive = Math.Max(1, (int)Math.Floor((Stat("decoyMaxActive", TryGetNumber(decObj, "maxActive", out double dma) ? dma : 1.0) ?? 1.0) + 0.5)),
                    Duration = (float)Math.Max(0.5, Stat("decoyDuration", TryGetNumber(decObj, "duration", out double ddur) ? ddur : 10.0) ?? 10.0),
                    Armor = (float)Math.Max(1.0, Stat("decoyArmor", TryGetNumber(decObj, "armor", out double darm) ? darm : 300.0) ?? 300.0),
                    AggroRadius = TryGetNumber(decObj, "aggroRadius", out double dag) ? (float)dag : 540f,
                    RoamSpeed = TryGetNumber(decObj, "roamSpeed", out double drs) ? (float)drs : 220f,
                    AttackDamage = (float)Math.Max(1.0, Stat("damage", TryGetNumber(decObj, "attackDamage", out double datk) ? datk : (def?.Damage ?? 35.0)) ?? 35.0),
                    AttackInterval = TryGetNumber(decObj, "attackInterval", out double dai) ? (float)dai : 0.6f,
                    DamageMult = (float)Math.Max(0.0, Stat("decoyDamageMult", baseMult) ?? 0.5),
                    ProjectileSpeed = TryGetNumber(decObj, "projectileSpeed", out double dcps) ? (float)dcps : 760f,
                    ProjectileRange = TryGetNumber(decObj, "projectileRange", out double dcpr) ? (float)dcpr : 500f
                };
            }

            if (eff["interceptProjectiles"] is JObject ipObj && TryGetBool(ipObj, "enabled", true))
            {
                cfg.InterceptProjectiles = new InterceptSpec
                {
                    Damage = TryGetNumber(ipObj, "damage", out double ipd) ? (float)ipd : 1f,
                    RadiusBonus = TryGetNumber(ipObj, "radiusBonus", out double ipr) ? (float)ipr : 6f,
                    ConsumeOnHit = TryGetBool(ipObj, "consumeOnHit", true)
                };
                if (cfg.DroneBay != null) cfg.DroneBay.InterceptProjectiles = cfg.InterceptProjectiles;
                if (cfg.Decoy != null) cfg.Decoy.InterceptProjectiles = cfg.InterceptProjectiles;
            }

            if (eff["chain"] is JObject chnObj)
            {
                int cnt = Math.Max(1, (int)Math.Floor((Stat("chainCount", TryGetNumber(chnObj, "count", out double cc) ? cc : (GetOpt("chainCount") ?? 3.0)) ?? 3.0) + 0.5));
                float rad = (float)Math.Max(20.0, Stat("chainRadius", TryGetNumber(chnObj, "radius", out double cr) ? cr : (GetOpt("chainRadius") ?? 200.0)) ?? 200.0);
                cfg.Chain = new ChainSpec
                {
                    Count = cnt,
                    Radius = rad,
                    DamageMult = TryGetNumber(chnObj, "damageMult", out double cdm) ? (float)cdm : 1f
                };
            }

            if (eff["spinUp"] is JObject suObj)
            {
                cfg.SpinUp = new SpinUpSpec
                {
                    DrainPerSec = (float)Math.Max(0.0, Stat("spinUpDrainPerSec", TryGetNumber(suObj, "drainPerSec", out double sd) ? sd : (GetOpt("spinUpDrainPerSec") ?? 45.0)) ?? 45.0),
                    RampTime = (float)Math.Max(0.1, Stat("spinUpRampTime", TryGetNumber(suObj, "rampTime", out double sr) ? sr : (GetOpt("spinUpRampTime") ?? 3.0)) ?? 3.0),
                    DecayRate = (float)Math.Max(0.1, TryGetNumber(suObj, "decayRate", out double sdec) ? sdec : (GetOpt("spinUpDecayRate") ?? 1.5)),
                    MinInterval = (float)Math.Max(0.02, Stat("spinUpMinInterval", TryGetNumber(suObj, "minInterval", out double smi) ? smi : (GetOpt("spinUpMinInterval") ?? 0.06)) ?? 0.06)
                };
            }

            if (eff["kineticBarrier"] is JObject kbObj)
            {
                float halfDeg = (float)Math.Max(1.0, Stat("barrierArcDeg", TryGetNumber(kbObj, "halfAngleDeg", out double kba) ? kba : (GetOpt("barrierArcDeg") ?? 12.0)) ?? 12.0);
                float dr = (float)MathUtil.Clamp((float)(Stat("barrierDamageReduction", TryGetNumber(kbObj, "damageReduction", out double kbdr) ? kbdr : (GetOpt("barrierDamageReduction") ?? 0.50)) ?? 0.50), 0f, 0.95f);
                float drain = (float)Math.Max(0.0, Stat("barrierDrainPerSec", TryGetNumber(kbObj, "drainPerSec", out double kbd) ? kbd : (GetOpt("barrierDrainPerSec") ?? 35.0)) ?? 35.0);
                cfg.KineticBarrier = new KineticBarrierSpec
                {
                    HalfAngleDeg = halfDeg,
                    HalfAngleRad = halfDeg * (MathUtil.Pi / 180f),
                    DamageReduction = dr,
                    DrainPerSec = drain
                };
            }

            if (eff["slowField"] is JObject sfObj)
            {
                float rad = (float)Math.Max(20.0, Stat("blastRadius", TryGetNumber(sfObj, "radius", out double sfr) ? sfr : (GetOpt("blastRadius") ?? 260.0)) ?? 260.0);
                float dur = (float)Math.Max(0.2, Stat("slowDuration", TryGetNumber(sfObj, "duration", out double sfd) ? sfd : (GetOpt("slowDuration") ?? 5.0)) ?? 5.0);
                float spdM = TryGetNumber(sfObj, "speedMult", out double sfsm) ? (float)sfsm : (float)(GetOpt("slowSpeedMult") ?? 0.30);
                cfg.SlowField = new SlowFieldSpec
                {
                    Radius = rad,
                    Duration = dur,
                    SpeedMult = MathUtil.Clamp(spdM, 0.05f, 1.0f)
                };
            }

            void AddLowBatteryPower(JObject lbpObj)
            {
                if (lbpObj == null) return;
                float minB = TryGetNumber(lbpObj, "minBonus", out double mib) ? (float)mib : 0.05f;
                float maxB = TryGetNumber(lbpObj, "maxBonus", out double mab) ? (float)mab : 0.35f;
                if (cfg.LowBatteryPower == null)
                {
                    cfg.LowBatteryPower = new LowBatteryPowerSpec
                    {
                        StartRatio = TryGetNumber(lbpObj, "startRatio", out double sr) ? (float)sr : 0.75f,
                        MaxRatio = TryGetNumber(lbpObj, "maxRatio", out double mr) ? (float)mr : 0.15f,
                        MinBonus = minB,
                        MaxBonus = maxB
                    };
                }
                else
                {
                    cfg.LowBatteryPower.MinBonus += minB;
                    cfg.LowBatteryPower.MaxBonus += maxB;
                }
            }

            if (def?.Effects?["lowBatteryPower"] is JObject defLbp) AddLowBatteryPower(defLbp);
            if (def?.Effects?["awakeningTrigger"] is JObject defAwk && TryGetBool(defAwk, "enabled", true)) cfg.AwakeningTrigger++;

            if (rigs != null)
            {
                for (int i = 0; i < rigs.Count; i++)
                {
                    JObject rEff = rigs[i]?.Effects;
                    if (rEff == null) continue;
                    if (rEff["lowBatteryPower"] is JObject rLbp) AddLowBatteryPower(rLbp);
                    if (rEff["awakeningTrigger"] is JObject rAwk && TryGetBool(rAwk, "enabled", true)) cfg.AwakeningTrigger++;
                }
            }

            return cfg;
        }

        public static void AccumulateShipEffects(
            ComputedBuild build,
            ModuleDatabase db,
            ModuleDef def,
            IReadOnlyList<RigDef> rigs,
            double overloadPenalty,
            double extraPenalty,
            in BuildEvalContext ctx)
        {
            JObject stats = def?.Stats;
            JObject defEff = def?.Effects;
            JObject eff = MergeEffects(def, rigs);
            BuildEvalContext evalCtx = ctx;

            double? Stat(string key, double? baseVal)
            {
                return ResolveRiggedStat(db, def, key, baseVal, rigs, overloadPenalty, extraPenalty, in evalCtx);
            }

            if (rigs != null)
            {
                for (int i = 0; i < rigs.Count; i++)
                {
                    RigDef rig = rigs[i];
                    if (rig == null) continue;

                    if (rig.ShipStats != null)
                    {
                        if (TryGetNumber(rig.ShipStats, "maxShield", out double ms) && ms != 0.0)
                            build.MaxShieldBonus += (float)ms;
                        if (TryGetNumber(rig.ShipStats, "batteryReserve", out double br) && br > 0.0)
                            build.BatteryReserve += (float)br;
                        if (TryGetNumber(rig.ShipStats, "thrustBatteryCost", out double tbc) && tbc != 0.0)
                            build.ThrustBatteryCostBonus += (float)tbc;
                        if (TryGetNumber(rig.ShipStats, "shieldRegenMult", out double srm) && srm > 0.0)
                            build.ShieldRegenMult *= (float)srm;
                        if (TryGetNumber(rig.ShipStats, "shieldRegenDelayMult", out double srdm) && srdm > 0.0)
                            build.ShieldRegenDelayMult *= (float)srdm;
                        if (TryGetNumber(rig.ShipStats, "turretTurnSpeedMult", out double ttsm) && ttsm != 0.0)
                            build.TurretTurnSpeedMult += (float)ttsm;
                    }

                    if (rig.Effects != null)
                    {
                        if (TryGetNumber(rig.Effects, "brakingDamageReduction", out double bdr) && bdr > 0.0)
                        {
                            float clamped = MathUtil.Clamp((float)bdr, 0f, 0.85f);
                            build.BrakingDamageReduction = MathF.Min(0.85f, 1f - (1f - build.BrakingDamageReduction) * (1f - clamped));
                        }
                        if (rig.Effects["speedScaledEvasion"] is JObject sseObj)
                        {
                            build.SpeedScaledEvasions.Add(new SpeedScaledEvasionSpec
                            {
                                MinSpeedKm = TryGetNumber(sseObj, "minSpeedKm", out double mink) ? (float)mink : 10f,
                                MaxSpeedKm = TryGetNumber(sseObj, "maxSpeedKm", out double maxk) ? (float)maxk : 50f,
                                MinChance = TryGetNumber(sseObj, "minChance", out double minc) ? (float)minc : 0.10f,
                                MaxChance = TryGetNumber(sseObj, "maxChance", out double maxc) ? (float)maxc : 0.50f
                            });
                        }
                        if (rig.Effects["velocityAmmo"] is JObject vaObj)
                        {
                            double pct = TryGetNumber(vaObj, "pctPerKmPerSec", out double p) ? p : 0.01;
                            if (pct > 0.0) build.VelocityAmmoPctPerKm += (float)pct;
                        }
                    }

                    if (rig.Modifiers != null)
                    {
                        if (rig.Modifiers["onBrakeTagBuff"] is JObject obObj)
                        {
                            float dur = TryGetNumber(obObj, "duration", out double d) ? (float)d : 2.0f;
                            build.FlywheelDuration = MathF.Max(build.FlywheelDuration, dur);
                        }
                        if (rig.Modifiers["onPhaseShiftTagBuff"] is JObject opObj)
                        {
                            float dur = TryGetNumber(opObj, "duration", out double d) ? (float)d : 2.0f;
                            build.PhaseAmpDuration = MathF.Max(build.PhaseAmpDuration, dur);
                        }
                    }
                }
            }

            if (TryGetNumber(stats, "maxHull", out double baseHull))
            {
                double? hVal = Stat("maxHull", baseHull);
                if (hVal.HasValue && hVal.Value != 0.0)
                    build.MaxHullBonus += (float)hVal.Value;
            }

            double? baseDr = TryGetNumber(stats, "damageReduction", out double sdr)
                ? sdr
                : (TryGetNumber(defEff, "damageReduction", out double edr) ? edr : (double?)null);
            if (baseDr.HasValue)
            {
                double? drVal = Stat("damageReduction", baseDr);
                if (drVal.HasValue && drVal.Value > 0.0)
                {
                    float clamped = MathUtil.Clamp((float)drVal.Value, 0f, 0.85f);
                    build.DamageReduction = MathF.Min(0.85f, 1f - (1f - build.DamageReduction) * (1f - clamped));
                }
            }

            if (TryGetNumber(stats, "batteryReserve", out double baseRes))
            {
                double? resVal = Stat("batteryReserve", baseRes);
                if (resVal.HasValue && resVal.Value > 0.0)
                    build.BatteryReserve += (float)resVal.Value;
            }

            if (TryGetNumber(stats, "passiveBatteryDrain", out double baseDrain))
            {
                double? drainVal = Stat("passiveBatteryDrain", baseDrain);
                if (drainVal.HasValue && drainVal.Value > 0.0)
                    build.PassiveBatteryDrain += (float)drainVal.Value;
            }

            if (eff["damageRecovery"] is JObject drRecObj)
            {
                double baseRatio = TryGetNumber(drRecObj, "ratio", out double drr) ? drr : (TryGetNumber(stats, "damageRecoveryRatio", out double srr) ? srr : 0.0);
                double baseDur = TryGetNumber(drRecObj, "duration", out double drd) ? drd : (TryGetNumber(stats, "damageRecoveryDuration", out double srd) ? srd : 4.0);
                double ratio = Stat("damageRecoveryRatio", baseRatio) ?? 0.0;
                double dur = Stat("damageRecoveryDuration", baseDur) ?? 4.0;
                if (ratio > 0.0 && dur > 0.0)
                {
                    string layerStr = drRecObj["layer"]?.Value<string>();
                    build.DamageRecoveryEffects.Add(new DamageRecoveryEffectSpec
                    {
                        Ratio = (float)ratio,
                        Duration = (float)dur,
                        Layer = layerStr == "shield" ? DamageLayer.Shield : DamageLayer.Armor
                    });
                }
            }

            if (eff["onHullHitArmorRegen"] is JObject hullRegenObj)
            {
                double basePct = TryGetNumber(hullRegenObj, "percent", out double hp) ? hp : (TryGetNumber(stats, "hullHitArmorRegenPct", out double shp) ? shp : 0.0);
                double baseDur = TryGetNumber(hullRegenObj, "duration", out double hd) ? hd : (TryGetNumber(stats, "hullHitArmorRegenDuration", out double shd) ? shd : 4.0);
                double pct = Stat("hullHitArmorRegenPct", basePct) ?? 0.0;
                double dur = Stat("hullHitArmorRegenDuration", baseDur) ?? 4.0;
                if (pct > 0.0 && dur > 0.0)
                {
                    build.HullHitArmorRegenEffects.Add(new HullHitArmorRegenSpec
                    {
                        Percent = (float)pct,
                        Duration = (float)dur
                    });
                }
            }

            if (defEff?["onBoostShieldRegen"] is JObject defBsrObj)
            {
                double baseRate = TryGetNumber(defBsrObj, "rate", out double r) ? r : (TryGetNumber(stats, "boostShieldRegenRate", out double sr) ? sr : 0.0);
                double baseDur = TryGetNumber(defBsrObj, "duration", out double d) ? d : (TryGetNumber(stats, "boostShieldRegenDuration", out double sd) ? sd : 0.5);
                double rate = Stat("boostShieldRegenRate", baseRate) ?? 0.0;
                double dur = Stat("boostShieldRegenDuration", baseDur) ?? 0.5;
                if (rate > 0.0 && dur > 0.0)
                {
                    build.BoostShieldRegenEffects.Add(new BoostShieldRegenSpec
                    {
                        Rate = (float)rate,
                        Duration = (float)dur,
                        Uninterruptible = TryGetBool(defBsrObj, "uninterruptible", true)
                    });
                }
            }
            if (rigs != null)
            {
                for (int i = 0; i < rigs.Count; i++)
                {
                    if (rigs[i]?.Effects?["onBoostShieldRegen"] is JObject rigBsrObj)
                    {
                        double rate = TryGetNumber(rigBsrObj, "rate", out double r) ? r : 0.0;
                        double dur = TryGetNumber(rigBsrObj, "duration", out double d) ? d : 0.0;
                        if (rate > 0.0 && dur > 0.0)
                        {
                            build.BoostShieldRegenEffects.Add(new BoostShieldRegenSpec
                            {
                                Rate = (float)rate,
                                Duration = (float)dur,
                                Uninterruptible = TryGetBool(rigBsrObj, "uninterruptible", true)
                            });
                        }
                    }
                }
            }

            if (eff["phaseShift"] is JObject psEffObj)
            {
                double baseDist = TryGetNumber(defEff?["phaseShift"] as JObject, "distance", out double d1) ? d1
                    : (TryGetNumber(stats, "phaseShiftDistance", out double d2) ? d2 : 0.0);
                double dist = Stat("phaseShiftDistance", baseDist) ?? 0.0;
                double baseDur = TryGetNumber(defEff?["phaseShift"] as JObject, "duration", out double du1) ? du1
                    : (TryGetNumber(stats, "boostDuration", out double du2) ? du2
                    : (TryGetNumber(psEffObj, "duration", out double du3) ? du3 : 0.1));
                double dur = Stat("boostDuration", baseDur) ?? 0.1;
                if (dist > 0.0)
                {
                    build.PhaseShiftDistance += (float)dist;
                    build.PhaseShiftDuration = MathF.Max(build.PhaseShiftDuration, (float)Math.Max(0.02, dur));
                }
            }

            if (eff["boostFlame"] is JObject bfEffObj)
            {
                double baseDmg = TryGetNumber(defEff?["boostFlame"] as JObject, "damage", out double b1) ? b1
                    : (TryGetNumber(stats, "boostFlameDamage", out double b2) ? b2 : 0.0);
                double dmg = Stat("boostFlameDamage", baseDmg) ?? 0.0;
                double baseLen = TryGetNumber(bfEffObj, "length", out double l1) ? l1
                    : (TryGetNumber(stats, "boostFlameLength", out double l2) ? l2 : 160.0);
                double len = Stat("boostFlameLength", baseLen) ?? 160.0;
                if (dmg > 0.0 || len > 0.0)
                {
                    float tickIv = TryGetNumber(bfEffObj, "tickInterval", out double ti) ? (float)ti : 0.1f;
                    float width = TryGetNumber(bfEffObj, "width", out double bw) ? (float)bw : 28f;
                    float vScale = TryGetNumber(bfEffObj, "visualScale", out double vs) ? (float)vs : 2.0f;
                    if (build.BoostFlame == null)
                    {
                        build.BoostFlame = new BoostFlameSpec
                        {
                            Damage = (float)dmg,
                            TickInterval = tickIv,
                            Length = (float)len,
                            Width = width,
                            VisualScale = vScale
                        };
                    }
                    else
                    {
                        build.BoostFlame.Damage += (float)dmg;
                        build.BoostFlame.Length = MathF.Max(build.BoostFlame.Length, (float)len);
                        build.BoostFlame.Width = MathF.Max(build.BoostFlame.Width, width);
                        build.BoostFlame.VisualScale = MathF.Max(build.BoostFlame.VisualScale, vScale);
                    }
                }
            }

            if (TryGetBool(eff, "disableBoost", false))
                build.DisableBoost = true;

            if (eff["decelEnergy"] is JObject deEffObj)
            {
                double baseRatio = TryGetNumber(defEff?["decelEnergy"] as JObject, "ratio", out double r1) ? r1
                    : (TryGetNumber(stats, "decelEnergyGain", out double r2) ? r2 : 0.0);
                double ratio = Stat("decelEnergyGain", baseRatio) ?? 0.0;
                if (ratio > 0.0)
                    build.DecelEnergyGain += (float)ratio;
            }

            if (eff["overdrive"] is JObject odEffObj)
            {
                double baseDur = TryGetNumber(odEffObj, "maxDuration", out double m1) ? m1 : (TryGetNumber(stats, "overdriveDuration", out double m2) ? m2 : 2.0);
                double maxDur = Stat("overdriveDuration", baseDur) ?? 2.0;
                double pen = TryGetNumber(odEffObj, "recoveryPenalty", out double p1) ? p1 : (TryGetNumber(stats, "overdrivePenalty", out double p2) ? p2 : 0.50);
                if (maxDur > 0.0)
                {
                    build.OverdriveMaxDuration += (float)maxDur;
                    build.OverdrivePenalty = MathF.Max(build.OverdrivePenalty, (float)pen);
                }
            }

            if (eff["droneBay"] is JObject dbObj && def != null && !IsWeaponCategory(def.Category))
            {
                build.DefenseDroneBays.Add(new DroneBaySpec
                {
                    DefId = def.Id,
                    Role = dbObj["role"]?.Value<string>() ?? "defense",
                    AutoDeploy = TryGetBool(dbObj, "autoDeploy", true),
                    MaxCount = Math.Max(1, (int)Math.Floor((Stat("droneMaxCount", TryGetNumber(dbObj, "maxCount", out double mc) ? mc : (TryGetNumber(stats, "droneMaxCount", out double smc) ? smc : 2.0)) ?? 2.0) + 0.5)),
                    SpawnInterval = (float)Math.Max(0.2, Stat("droneSpawnInterval", TryGetNumber(dbObj, "spawnInterval", out double si) ? si : (TryGetNumber(stats, "droneSpawnInterval", out double ssi) ? ssi : 5.0)) ?? 5.0),
                    Armor = (float)Math.Max(1.0, Stat("droneArmor", TryGetNumber(dbObj, "armor", out double da) ? da : (TryGetNumber(stats, "droneArmor", out double sda) ? sda : 160.0)) ?? 160.0),
                    InterceptRadius = (float)Math.Max(20.0, Stat("interceptRadius", TryGetNumber(dbObj, "interceptRadius", out double ir) ? ir : (TryGetNumber(stats, "interceptRadius", out double sir) ? sir : 200.0)) ?? 200.0),
                    InterceptCooldown = (float)Math.Max(0.05, Stat("interceptCooldown", TryGetNumber(dbObj, "interceptCooldown", out double ic) ? ic : (TryGetNumber(stats, "interceptCooldown", out double sic) ? sic : 0.45)) ?? 0.45),
                    InterceptDamage = TryGetNumber(dbObj, "interceptDamage", out double idmg) ? (float)Math.Max(1.0, idmg) : 1f,
                    Radius = TryGetNumber(dbObj, "radius", out double drad) ? (float)Math.Max(4.0, drad) : 10f
                });
            }

            if (eff["speedEvasion"] is JObject seObj)
            {
                double minSpd = Stat("evasionSpeedThreshold", TryGetNumber(seObj, "minSpeedPx", out double m1) ? m1 : (TryGetNumber(stats, "evasionSpeedThreshold", out double m2) ? m2 : 200.0)) ?? 200.0;
                double chance = Stat("evasionChance", TryGetNumber(seObj, "chance", out double c1) ? c1 : (TryGetNumber(stats, "evasionChance", out double c2) ? c2 : 0.50)) ?? 0.50;
                if (chance > 0.0)
                {
                    float ch = MathUtil.Clamp((float)chance, 0f, 0.95f);
                    if (build.SpeedEvasion == null)
                    {
                        build.SpeedEvasion = new SpeedEvasionSpec
                        {
                            MinSpeedPx = MathF.Max(0f, (float)minSpd),
                            Chance = ch
                        };
                    }
                    else
                    {
                        build.SpeedEvasion.MinSpeedPx = MathF.Min(build.SpeedEvasion.MinSpeedPx, MathF.Max(0f, (float)minSpd));
                        build.SpeedEvasion.Chance = MathF.Min(0.95f, 1f - (1f - build.SpeedEvasion.Chance) * (1f - ch));
                    }
                }
            }

            if (eff["batteryRechargeDelay"] is JObject brdObj)
            {
                double baseDelay = TryGetNumber(brdObj, "duration", out double b1) ? b1 : (TryGetNumber(stats, "batteryRechargeDelay", out double b2) ? b2 : 1.0);
                double dur = Stat("batteryRechargeDelay", baseDelay) ?? 0.0;
                if (dur > 0.0)
                    build.BatteryRechargeDelay = MathF.Max(build.BatteryRechargeDelay, (float)dur);
            }

            if (eff["reactivePulse"] is JObject rpObj)
            {
                double srB = Stat("shieldRegenMultBonus", TryGetNumber(rpObj, "shieldRegenMultBonus", out double s1) ? s1 : (TryGetNumber(stats, "shieldRegenMultBonus", out double s2) ? s2 : 0.0)) ?? 0.0;
                double scB = Stat("shieldRegenCostMultBonus", TryGetNumber(rpObj, "shieldRegenCostMultBonus", out double c1) ? c1 : (TryGetNumber(stats, "shieldRegenCostMultBonus", out double c2) ? c2 : 0.0)) ?? 0.0;
                double fsB = Stat("fullShieldRechargeBonus", TryGetNumber(rpObj, "fullShieldRechargeBonus", out double f1) ? f1 : (TryGetNumber(stats, "fullShieldRechargeBonus", out double f2) ? f2 : 0.0)) ?? 0.0;

                if (srB != 0.0) build.ShieldRegenMult *= (float)Math.Max(0.1, 1.0 + srB);
                if (scB != 0.0) build.ShieldRegenBatteryCostMult *= (float)Math.Max(0.1, 1.0 + scB);
                if (fsB != 0.0) build.FullShieldBatteryRechargeMult += (float)fsB;
            }

            if (eff["damageToBattery"] is JObject dtbObj)
            {
                double baseRatio = TryGetNumber(dtbObj, "ratio", out double r1) ? r1 : (TryGetNumber(stats, "damageToBatteryRatio", out double r2) ? r2 : 0.0);
                double ratio = Stat("damageToBatteryRatio", baseRatio) ?? 0.0;
                if (ratio > 0.0)
                    build.DamageToBatteryRatio += (float)ratio;
            }

            double? baseKb = TryGetNumber(stats, "knockbackReduction", out double kb1) ? kb1
                : (TryGetNumber(defEff, "knockbackReduction", out double kb2) ? kb2 : (double?)null);
            if (baseKb.HasValue)
            {
                double? kbRed = Stat("knockbackReduction", baseKb);
                if (kbRed.HasValue && kbRed.Value > 0.0)
                {
                    float clamped = MathUtil.Clamp((float)kbRed.Value, 0f, 0.85f);
                    build.KnockbackReduction = MathF.Min(0.85f, 1f - (1f - build.KnockbackReduction) * (1f - clamped));
                }
            }
        }

        public static bool IsWeaponCategory(string category)
        {
            return category == "primary_weapon" || category == "secondary_weapon";
        }

        public static IReadOnlyList<RigDef> ExtractRigDefs(ModuleInstance mod)
        {
            if (mod == null || mod.Sockets.Length == 0) return null;
            List<RigDef> list = null;
            for (int i = 0; i < mod.Sockets.Length; i++)
            {
                if (mod.Sockets[i]?.Def != null)
                {
                    list ??= new List<RigDef>(mod.Sockets.Length);
                    list.Add(mod.Sockets[i].Def);
                }
            }
            return list;
        }

        private static JObject EnsureObject(JObject parent, string key)
        {
            if (parent[key] is JObject existing) return existing;
            var created = new JObject();
            parent[key] = created;
            return created;
        }

        private static void MergeInto(JObject dst, JObject src)
        {
            foreach (var prop in src.Properties())
            {
                if (prop.Value is JObject srcObj)
                {
                    var dstObj = EnsureObject(dst, prop.Name);
                    MergeInto(dstObj, srcObj);
                }
                else
                {
                    dst[prop.Name] = prop.Value.DeepClone();
                }
            }
        }

        private static bool TryGetNumber(JObject obj, string key, out double value)
        {
            if (obj != null && obj.TryGetValue(key, out var tok) &&
                (tok.Type == JTokenType.Float || tok.Type == JTokenType.Integer))
            {
                value = tok.Value<double>();
                return true;
            }
            value = 0.0;
            return false;
        }

        private static bool TryGetBool(JObject obj, string key, bool defaultVal)
        {
            if (obj != null && obj.TryGetValue(key, out var tok) && tok.Type == JTokenType.Boolean)
                return tok.Value<bool>();
            return defaultVal;
        }
    }
}
