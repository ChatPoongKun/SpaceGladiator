using System;
using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using SpaceGladiator.Core;
using SpaceGladiator.Data;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Pure C# build evaluator computing derived chassis, hardpoint, rig, weight overload,
    /// and weapon DPS telemetry matching src/progression/inventory.lua 1:1.
    /// </summary>
    public static class StatCalculator
    {
        public const float WeightOverloadWarnRatio = 2.0f;
        public const float WeightOverloadBlockRatio = 3.0f;

        public static void EvaluateWeightStatus(
            float totalWeight,
            float chassisWeight,
            out WeightStatus status,
            out float ratio,
            out int pct,
            out float warnLimit,
            out float maxLimit)
        {
            if (chassisWeight <= 0f)
            {
                status = WeightStatus.Normal;
                ratio = 0f;
                pct = 0;
                warnLimit = 0f;
                maxLimit = 0f;
                return;
            }

            warnLimit = chassisWeight * WeightOverloadWarnRatio;
            maxLimit = chassisWeight * WeightOverloadBlockRatio;
            ratio = totalWeight / chassisWeight;
            pct = (int)MathF.Floor(ratio * 100f + 0.5f);

            if (totalWeight > maxLimit + 1e-6f)
            {
                status = WeightStatus.Blocked;
                pct = Math.Max(301, pct);
            }
            else if (totalWeight > warnLimit + 1e-6f)
            {
                status = WeightStatus.Overload;
                pct = Math.Max(201, pct);
            }
            else
            {
                status = WeightStatus.Normal;
            }
        }

        public static void ComputeWeightOverloadPenalty(
            WeightStatus status,
            int weightPct,
            out float penaltyRatio,
            out int penaltyPct)
        {
            if (status != WeightStatus.Overload && status != WeightStatus.Blocked)
            {
                penaltyRatio = 0f;
                penaltyPct = 0;
                return;
            }

            float ratio = weightPct / 100f;
            float t = MathUtil.Clamp(ratio - WeightOverloadWarnRatio, 0f, 1f);
            float penalty = t * t * (3f - 2f * t);
            penaltyPct = (int)MathF.Floor(penalty * 100f + 0.5f);
            penaltyRatio = penaltyPct / 100f;
        }

        public static float ApplyShieldRegenDelayMod(float mult, float mod)
        {
            if (mod == 0f) return mult;
            if (mod < 0f) return mult / (1f - mod);
            return mult * (1f + mod);
        }

        public static ComputedBuild ComputeBuild(GameDatabase db, LoadoutInventory inventory, in BuildEvalContext ctx)
        {
            return ComputeBuild(db, inventory, in ctx, null);
        }

        public static ComputedBuild ComputeBuild(GameDatabase db, LoadoutInventory inventory, in BuildEvalContext ctx, TechBonusSummary techBonuses)
        {
            ChassisDef chassis = inventory.Chassis ?? db.Chassis.Get(inventory.ChassisId);
            ChassisBaseStats baseStats = chassis?.BaseStats;

            float baseWeight = baseStats?.Weight ?? 0f;
            float baseShield = baseStats?.MaxShield ?? 0f;
            float baseShieldRegen = baseStats?.ShieldRegen ?? 0f;
            float baseShieldRegenCost = baseStats?.ShieldRegenBatteryCost ?? 0f;
            float baseArmor = baseStats?.MaxArmor ?? 0f;
            int baseHull = baseStats?.MaxHull ?? 3;
            float baseBattery = baseStats?.MaxBattery ?? 0f;
            float baseRecharge = (baseStats?.BatteryRecharge ?? 0f) * (1f + (techBonuses?.BatteryRechargePct ?? 0f));
            float baseThrust = (baseStats?.Thrust ?? 0f) * (1f + (techBonuses?.ThrustPct ?? 0f));
            float baseBoostThrust = baseStats?.BoostThrust ?? 0f;
            float baseBoostDuration = baseStats?.BoostDuration ?? 0f;
            float baseBoostCost = baseStats?.BoostCost ?? 0f;
            float baseThrustBatteryCost = baseStats?.ThrustBatteryCost ?? 0f;
            float baseTurnSpeed = (baseStats?.TurnSpeed ?? 0f) + (techBonuses?.TurnSpeedFlat ?? 0f);
            float baseBrake = (baseStats?.Brake ?? 0f) + (techBonuses?.BrakeFlat ?? 0f);

            var build = new ComputedBuild
            {
                ChassisId = chassis?.Id ?? inventory.ChassisId,
                Chassis = chassis,
                TotalSlots = inventory.Slots.Count,
                ChassisWeight = baseWeight,
                OverdrivePenalty = 0.5f
            };

            double moduleWeight = 0.0;
            for (int i = 0; i < inventory.Slots.Count; i++)
            {
                ModuleInstance mod = inventory.Slots[i].Module;
                if (mod?.Def == null) continue;
                build.UsedSlots++;
                IReadOnlyList<RigDef> rigs = ModuleEffectsPipeline.ExtractRigDefs(mod);
                moduleWeight += ModuleEffectsPipeline.ResolveRiggedWeight(mod.Def.Weight, rigs);
            }

            build.ModuleWeight = (float)(moduleWeight * MathF.Max(0.25f, 1f - (techBonuses?.WeightReductionPct ?? 0f)));
            build.TotalWeight = baseWeight + build.ModuleWeight;

            EvaluateWeightStatus(
                build.TotalWeight,
                baseWeight,
                out var wStatus,
                out float wRatio,
                out int wPct,
                out float wWarn,
                out float wMax);

            ComputeWeightOverloadPenalty(wStatus, wPct, out float overloadPenalty, out int overloadPenaltyPct);
            int warnBasePct = (int)MathF.Floor(WeightOverloadWarnRatio * 100f + 0.5f);
            int overloadExcessPct = (wStatus == WeightStatus.Overload || wStatus == WeightStatus.Blocked)
                ? Math.Max(0, wPct - warnBasePct)
                : 0;

            build.WeightStatus = wStatus;
            build.WeightRatio = wRatio;
            build.WeightPct = wPct;
            build.WeightWarnLimit = wWarn;
            build.WeightMaxLimit = wMax;
            build.OverloadExcessPct = overloadExcessPct;
            build.OverloadPenalty = overloadPenalty;
            build.OverloadPenaltyPct = overloadPenaltyPct;

            ModuleDatabase modDb = db.Modules;

            for (int i = 0; i < inventory.Slots.Count; i++)
            {
                HardpointSlotState slot = inventory.Slots[i];
                ModuleInstance mod = slot.Module;
                ModuleDef def = mod?.Def;
                if (mod == null || def == null) continue;

                IReadOnlyList<RigDef> rigs = ModuleEffectsPipeline.ExtractRigDefs(mod);
                BuildEvalContext evalCtx = ctx;
                JObject stats = def.Stats;
                if (stats != null)
                {
                    float Resolve(string key)
                    {
                        if (!stats.TryGetValue(key, out var tok) || (tok.Type != JTokenType.Float && tok.Type != JTokenType.Integer))
                            return 0f;
                        return (float)(ModuleEffectsPipeline.ResolveRiggedStat(
                            modDb, def, key, tok.Value<double>(), rigs, overloadPenalty, evalCtx.ExtraPenalty, in evalCtx) ?? 0.0);
                    }

                    build.MaxShieldBonus += Resolve("maxShield");
                    build.ShieldRegenBonus += Resolve("shieldRegen");
                    build.ShieldRegenBatteryCostBonus += Resolve("shieldRegenBatteryCost");

                    if (stats.TryGetValue("shieldRegenDelayMod", out var delayTok) &&
                        (delayTok.Type == JTokenType.Float || delayTok.Type == JTokenType.Integer) &&
                        Math.Abs(delayTok.Value<double>()) > 1e-9)
                    {
                        double effMod = ModuleEffectsPipeline.ResolveRiggedStat(
                            modDb, def, "shieldRegenDelayMod", delayTok.Value<double>(), rigs, overloadPenalty, ctx.ExtraPenalty, in ctx) ?? 0.0;
                        build.ShieldRegenDelayMult = ApplyShieldRegenDelayMod(build.ShieldRegenDelayMult, (float)effMod);
                    }

                    build.MaxArmorBonus += Resolve("maxArmor");
                    build.MaxBatteryBonus += Resolve("maxBattery");
                    build.BatteryRechargeBonus += Resolve("batteryRecharge");
                    build.ThrustBonus += Resolve("thrust");
                    build.BoostThrustBonus += Resolve("boostThrust");
                    build.BoostDurationBonus += Resolve("boostDuration");
                    build.BoostCostBase += Resolve("boostCost");
                    build.ThrustBatteryCostBonus += Resolve("thrustBatteryCost");
                    build.TurnSpeedBonus += Resolve("turnSpeed");
                    build.BrakeBonus += Resolve("brake");
                }

                ModuleEffectsPipeline.AccumulateShipEffects(build, modDb, def, rigs, overloadPenalty, ctx.ExtraPenalty, in ctx);

                if (ModuleEffectsPipeline.IsWeaponCategory(slot.SlotType) ||
                    ModuleEffectsPipeline.IsWeaponCategory(def.Category) ||
                    !string.IsNullOrEmpty(def.FireMode))
                {
                    WeaponConfig wCfg = ModuleEffectsPipeline.BuildWeaponConfig(
                        modDb, def, mod, slot.Def, overloadPenalty, ctx.ExtraPenalty, in ctx);
                    if (techBonuses != null && techBonuses.WeaponPowerPct > 0f)
                        wCfg.DamageMult *= (1f + techBonuses.WeaponPowerPct);

                    if (slot.SlotType == "secondary_weapon")
                        build.SecondaryWeaponModules.Add(wCfg);
                    else
                        build.PrimaryWeaponModules.Add(wCfg);

                    build.AllWeaponModules.Add(wCfg);

                    float sustainDrain =
                        (wCfg.SpinUp?.DrainPerSec ?? 0f) +
                        (wCfg.KineticBarrier?.DrainPerSec ?? 0f);
                    float shotCost = MathF.Max(
                        wCfg.BaseBatteryCost + (wCfg.Charge?.ExtraBatteryCost ?? 0f),
                        sustainDrain);

                    if (shotCost > build.MaxWeaponBatteryCost)
                    {
                        build.MaxWeaponBatteryCost = shotCost;
                        build.MaxWeaponBatteryName = def.Name;
                    }
                }
            }

            build.MaxShield = build.NoShield ? 0f : (baseShield + build.MaxShieldBonus + (techBonuses?.MaxShieldFlat ?? 0f));
            build.ShieldRegen = build.NoShield ? 0f : ((baseShieldRegen + build.ShieldRegenBonus) * build.ShieldRegenMult * (1f + (techBonuses?.ShieldRegenPct ?? 0f)));
            build.ShieldRegenBatteryCost = build.NoShield ? 0f : ((baseShieldRegenCost + build.ShieldRegenBatteryCostBonus) * build.ShieldRegenBatteryCostMult);
            build.ShieldRegenDelay = ShipConstants.ShieldRegenDelay * build.ShieldRegenDelayMult;
            build.MaxArmor = baseArmor + build.MaxArmorBonus + (techBonuses?.MaxArmorFlat ?? 0f);
            build.MaxHull = Math.Max(1, (int)MathF.Floor(baseHull + build.MaxHullBonus + (techBonuses?.MaxHullFlat ?? 0) + 0.5f));
            build.MaxBattery = baseBattery + build.MaxBatteryBonus + (techBonuses?.MaxBatteryFlat ?? 0f);
            build.UsableMaxBattery = MathF.Max(0f, build.MaxBattery - build.BatteryReserve);
            build.BatteryRecharge = (baseRecharge + build.BatteryRechargeBonus) * build.BatteryRechargeMult;

            float thrust = baseThrust + build.ThrustBonus;
            build.Thrust = thrust;
            float boostThrust = build.DisableBoost ? 0f : (baseBoostThrust + build.BoostThrustBonus);
            build.BoostDuration = build.DisableBoost ? 0f : MathF.Max(0f, baseBoostDuration + build.BoostDurationBonus);
            build.TurnSpeed = MathF.Max(0f, baseTurnSpeed + build.TurnSpeedBonus);
            build.Brake = MathF.Max(0f, baseBrake + build.BrakeBonus);

            build.MaxSpeed = ShipBuildParams.ComputeSpeed(thrust, build.TotalWeight);
            build.BoostSpeed = build.DisableBoost ? 0f : ShipBuildParams.ComputeSpeed(boostThrust, build.TotalWeight);
            build.Acceleration = ShipBuildParams.ComputeAcceleration(thrust, build.TotalWeight);
            build.BoostAcceleration = build.DisableBoost ? 0f : ShipBuildParams.ComputeAcceleration(boostThrust, build.TotalWeight);

            if (build.DisableBoost)
            {
                build.BoostCost = 0f;
            }
            else
            {
                float cost = MathF.Floor(baseBoostCost + build.BoostCostBase + 0.5f);
                if (cost > 0f)
                    cost = MathF.Max(0f, MathF.Floor(cost + build.BoostCostBonus + 0.5f));
                build.BoostCost = cost;
            }

            build.ThrustBatteryCost = MathF.Max(0f, baseThrustBatteryCost + build.ThrustBatteryCostBonus);

            float boostNetDrain = build.DisableBoost ? 0f : MathF.Max(0f, build.BoostCost - build.BatteryRecharge);
            float boostPeakRaw = boostNetDrain * build.BoostDuration;
            build.BoostPeakBatteryCost = boostPeakRaw > 1e-6f ? MathF.Ceiling(boostPeakRaw - 1e-6f) : 0f;
            build.MaxSingleActionBatteryCost = MathF.Max(build.MaxWeaponBatteryCost, build.BoostPeakBatteryCost);
            if (build.BoostPeakBatteryCost > build.MaxWeaponBatteryCost)
            {
                build.MaxPartBatteryCost = build.BoostPeakBatteryCost;
                build.MaxPartBatteryName = "Booster";
            }
            else
            {
                build.MaxPartBatteryCost = build.MaxWeaponBatteryCost;
                build.MaxPartBatteryName = build.MaxWeaponBatteryName;
            }

            build.TotalDps = ComputeBuildDps(build);
            return build;
        }

        public static float ComputeWeaponDps(WeaponConfig cfg, ComputedBuild build = null)
        {
            if (cfg == null) return 0f;
            if (cfg.KineticBarrier != null) return 0f;
            if (cfg.DroneBay != null)
            {
                float iv = MathF.Max(0.05f, cfg.DroneBay.FireInterval);
                return (cfg.DroneBay.Damage * cfg.DroneBay.MaxCount) / iv;
            }
            if (cfg.Decoy != null)
            {
                if (!cfg.Decoy.CanAttack) return 0f;
                float mult = cfg.Decoy.DamageMult;
                int count = Math.Max(1, cfg.Decoy.MaxActive);
                float primarySum = 0f;
                if (build != null)
                {
                    foreach (var pCfg in build.PrimaryWeaponModules)
                    {
                        if (pCfg != null && pCfg.Decoy == null)
                            primarySum += ComputeWeaponDps(pCfg);
                    }
                }
                if (primarySum > 0f) return primarySum * mult * count;
                float div = MathF.Max(0.05f, cfg.Decoy.AttackInterval);
                return (cfg.Decoy.AttackDamage * mult * count) / div;
            }

            float interval = cfg.FireInterval;
            if (cfg.Ammo != null)
                interval = MathF.Max(interval, cfg.Ammo.RechargeInterval);
            if (cfg.SpinUp != null && cfg.SpinUp.MinInterval > 0f)
                interval = cfg.SpinUp.MinInterval;
            if (interval <= 0f) return 0f;

            interval = MathF.Max(0.02f, interval * cfg.CooldownMult * cfg.ManualCooldownMult);
            float damage = MathF.Max(0.1f, cfg.Damage * cfg.DamageMult);
            if (cfg.Charge != null)
                return (damage * cfg.Charge.DamageMultMax) / (interval + cfg.Charge.MaxTime);

            int bursts = Math.Max(1, cfg.BurstCount) + Math.Max(0, cfg.ExtraBurst);
            int ticks = 1;
            if (cfg.FireMode == WeaponFireMode.Beam && cfg.BeamDuration > 0f)
            {
                float tickIv = MathF.Max(0.01f, cfg.BeamTickInterval);
                ticks = Math.Max(1, (int)MathF.Floor(cfg.BeamDuration / tickIv + 1e-6f));
            }
            return damage * bursts * ticks / interval;
        }

        public static float ComputeBuildDps(ComputedBuild build)
        {
            if (build == null) return 0f;
            float sum = 0f;
            foreach (var cfg in build.AllWeaponModules)
                sum += ComputeWeaponDps(cfg, build);
            return sum;
        }
    }
}
