-- Generic, data-driven effect descriptors and rig-merging helpers.
-- Allows any module OR socketed Rig to grant or modify weapon, defense,
-- thruster, and generator behaviors without hardcoding module IDs.

local ModulesData = require("src.data.modules_data")

local ModuleEffects = {}

local function shallowCopy(tbl)
    if type(tbl) ~= "table" then return nil end
    local copy = {}
    for k, v in pairs(tbl) do
        copy[k] = v
    end
    return copy
end

local function mergeTable(dst, src)
    if type(src) ~= "table" then return dst end
    dst = dst or {}
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then
            mergeTable(dst[k], v)
        else
            dst[k] = v
        end
    end
    return dst
end

-- Resolves an effective stat value on a module, applying rig additive/multiplicative
-- modifiers first, then weight overload & overdrive tag penalties.
function ModuleEffects.resolveRiggedStat(def, statKey, baseVal, rigs, applyPen)
    local val = baseVal
    if rigs and #rigs > 0 then
        local add = 0
        local mult = 1.0
        for _, rig in ipairs(rigs) do
            local rDef = rig and (rig.def or rig)
            local mods = rDef and rDef.modifiers
            if mods then
                if type(mods[statKey]) == "number" then
                    add = add + mods[statKey]
                end
                local multKey = statKey .. "Mult"
                if type(mods[multKey]) == "number" then
                    mult = mult * mods[multKey]
                end
            end
        end
        if add ~= 0 or mult ~= 1.0 then
            val = ((val or 0) + add) * mult
        end
    end
    if applyPen and def and val ~= nil then
        val = applyPen(def, statKey, val)
    end
    return val
end

-- Merges def.effects with all socketed rigs' effects and modifiers into a single descriptor table.
function ModuleEffects.mergeEffects(def, rigs)
    local merged = {}
    if def and type(def.effects) == "table" then
        mergeTable(merged, def.effects)
    end
    if rigs and #rigs > 0 then
        for _, rig in ipairs(rigs) do
            local rDef = rig and (rig.def or rig)
            if rDef then
                if type(rDef.effects) == "table" then
                    mergeTable(merged, rDef.effects)
                end
                local mods = rDef.modifiers
                if type(mods) == "table" then
                    if mods.homing ~= nil then
                        merged.homing = merged.homing or {}
                        merged.homing.enabled = mods.homing == true
                        if mods.homingTurnRate then
                            merged.homing.turnRate = (merged.homing.turnRate or 0) + mods.homingTurnRate
                        end
                    end
                    if mods.homingMode ~= nil then
                        merged.homing = merged.homing or {}
                        merged.homing.mode = mods.homingMode
                    end
                    if mods.pierceCount ~= nil then
                        merged.pierce = merged.pierce or {}
                        local prev = merged.pierce.count or 0
                        merged.pierce.count = (prev == math.huge or mods.pierceCount == math.huge)
                            and math.huge or (prev + mods.pierceCount)
                    end
                    if mods.empDuration ~= nil then
                        merged.emp = merged.emp or {}
                        merged.emp.duration = (merged.emp.duration or 0) + mods.empDuration
                    end
                    if mods.decoyCanAttack ~= nil then
                        merged.decoy = merged.decoy or {}
                        merged.decoy.canAttack = mods.decoyCanAttack == true
                    end
                    if mods.linearFlight ~= nil then
                        merged.linearFlight = mods.linearFlight == true
                    end
                    if mods.disableBoost ~= nil then
                        merged.disableBoost = mods.disableBoost == true
                    end
                    if mods.phaseShiftDistance ~= nil then
                        merged.phaseShift = merged.phaseShift or {}
                        merged.phaseShift.distance = (merged.phaseShift.distance or 0) + mods.phaseShiftDistance
                        merged.phaseShift.duration = merged.phaseShift.duration or 0.1
                    end
                    if mods.boostFlameDamage ~= nil then
                        merged.boostFlame = merged.boostFlame or {}
                        merged.boostFlame.damage = (merged.boostFlame.damage or 0) + mods.boostFlameDamage
                        merged.boostFlame.tickInterval = merged.boostFlame.tickInterval or 0.1
                        merged.boostFlame.length = merged.boostFlame.length or 160
                        merged.boostFlame.width = merged.boostFlame.width or 28
                        merged.boostFlame.visualScale = merged.boostFlame.visualScale or 2.0
                    end
                    if mods.decelEnergyGain ~= nil then
                        merged.decelEnergy = merged.decelEnergy or {}
                        merged.decelEnergy.ratio = (merged.decelEnergy.ratio or 0) + mods.decelEnergyGain
                    end
                    if mods.damageReduction ~= nil then
                        merged.damageReduction = (merged.damageReduction or 0) + mods.damageReduction
                    end
                    if mods.interceptProjectiles ~= nil then
                        merged.interceptProjectiles = merged.interceptProjectiles or {}
                        merged.interceptProjectiles.enabled = mods.interceptProjectiles == true
                    end
                    if mods.interceptDamage ~= nil then
                        merged.interceptProjectiles = merged.interceptProjectiles or { enabled = true }
                        merged.interceptProjectiles.damage = (merged.interceptProjectiles.damage or 0) + mods.interceptDamage
                    end
                    if mods.interceptRadiusBonus ~= nil then
                        merged.interceptProjectiles = merged.interceptProjectiles or { enabled = true }
                        merged.interceptProjectiles.radiusBonus = mods.interceptRadiusBonus
                    end
                    if mods.interceptConsumeOnHit ~= nil then
                        merged.interceptProjectiles = merged.interceptProjectiles or { enabled = true }
                        merged.interceptProjectiles.consumeOnHit = mods.interceptConsumeOnHit == true
                    end
                end
            end
        end
    end
    return merged
end

function ModuleEffects.collectWeaponEffects(def, rigs, applyPen)
    local eff = ModuleEffects.mergeEffects(def, rigs)
    local result = {
        charge = nil,
        pierceCount = 0,
        projectileSpeedJitter = eff.projectileSpeedJitter or 0,
        homing = false,
        homingTurnRate = 0,
        homingMode = "nearest",
        homingConeRad = math.rad(65),
        ammo = nil,
        mine = nil,
        linearFlight = eff.linearFlight == true,
        empDuration = 0,
        droneBay = nil,
        decoy = nil,
        interceptProjectiles = nil,
        chain = nil,
        spinUp = nil,
        kineticBarrier = nil,
        slowField = nil,
    }

    if eff.charge then
        local c = shallowCopy(eff.charge)
        local maxT = ModuleEffects.resolveRiggedStat(def, "chargeMaxTime", c.maxTime or 1.5, rigs, applyPen)
        c.maxTime = math.max(0.05, maxT or 1.5)
        local extraCost = c.extraBatteryCost or 0
        if applyPen and def and extraCost > 0 then
            local tag = ModulesData.getModuleStatTag(def, "baseBatteryCost")
            if tag then
                extraCost = applyPen(def, "baseBatteryCost", extraCost) or extraCost
            end
        end
        c.extraBatteryCost = extraCost
        result.charge = c
    end

    if eff.pierce then
        result.pierceCount = eff.pierce.count or 0
    end

    if eff.homing and eff.homing.enabled ~= false then
        result.homing = true
        result.homingTurnRate = eff.homing.turnRate or 3.0
        result.homingMode = eff.homing.mode or "nearest"
        result.homingConeRad = eff.homing.coneHalfAngleRad or math.rad(65)
    end

    if eff.ammo then
        local a = shallowCopy(eff.ammo)
        a.max = math.max(1, math.floor(ModuleEffects.resolveRiggedStat(def, "ammoMax", a.max or 1, rigs, applyPen) + 0.5))
        a.rechargeInterval = math.max(0.02, ModuleEffects.resolveRiggedStat(def, "ammoRechargeInterval", a.rechargeInterval or 1.0, rigs, applyPen))
        a.fireInterval = math.max(0.02, ModuleEffects.resolveRiggedStat(def, "fireInterval", a.fireInterval or (def and def.fireInterval) or 0.1, rigs, applyPen))
        result.ammo = a
    end

    if eff.mine then
        local m = shallowCopy(eff.mine)
        m.blastRadius = ModuleEffects.resolveRiggedStat(def, "blastRadius", m.blastRadius or (def and def.blastRadius) or 75, rigs, applyPen)
        result.mine = m
    end

    if eff.emp then
        result.empDuration = ModuleEffects.resolveRiggedStat(def, "empDuration", eff.emp.duration or 0, rigs, applyPen) or 0
    end

    if eff.droneBay then
        local d = shallowCopy(eff.droneBay)
        d.maxCount = math.max(1, math.floor(ModuleEffects.resolveRiggedStat(def, "droneMaxCount", d.maxCount or 1, rigs, applyPen) + 0.5))
        d.spawnInterval = math.max(0.2, ModuleEffects.resolveRiggedStat(def, "droneSpawnInterval", d.spawnInterval or 5.0, rigs, applyPen))
        d.armor = math.max(1, ModuleEffects.resolveRiggedStat(def, "droneArmor", d.armor or 100, rigs, applyPen))
        d.damage = math.max(1, ModuleEffects.resolveRiggedStat(def, "damage", d.damage or (def and def.damage) or 30, rigs, applyPen))
        d.fireInterval = math.max(0.05, ModuleEffects.resolveRiggedStat(def, "fireInterval", d.fireInterval or (def and def.fireInterval) or 0.85, rigs, applyPen))
        d.projectileRange = math.max(50, ModuleEffects.resolveRiggedStat(def, "projectileRange", d.projectileRange or (def and def.projectileRange) or 500, rigs, applyPen))
        d.projectileSpeed = math.max(50, ModuleEffects.resolveRiggedStat(def, "projectileSpeed", d.projectileSpeed or (def and def.projectileSpeed) or 600, rigs, applyPen))
        result.droneBay = d
    end

    if eff.decoy then
        local dc = shallowCopy(eff.decoy)
        dc.canAttack = dc.canAttack ~= false
        dc.maxActive = math.max(1, math.floor(ModuleEffects.resolveRiggedStat(def, "decoyMaxActive", dc.maxActive or 1, rigs, applyPen) + 0.5))
        dc.duration = math.max(0.5, ModuleEffects.resolveRiggedStat(def, "decoyDuration", dc.duration or 10.0, rigs, applyPen))
        dc.armor = math.max(1, ModuleEffects.resolveRiggedStat(def, "decoyArmor", dc.armor or 300, rigs, applyPen))
        dc.attackDamage = math.max(1, ModuleEffects.resolveRiggedStat(def, "damage", dc.attackDamage or (def and def.damage) or 35, rigs, applyPen))
        local baseDmgMult = dc.damageMult ~= nil and dc.damageMult or 0.5
        dc.damageMult = math.max(0, ModuleEffects.resolveRiggedStat(def, "decoyDamageMult", baseDmgMult, rigs, applyPen))
        result.decoy = dc
    end

    if eff.interceptProjectiles and eff.interceptProjectiles.enabled ~= false then
        result.interceptProjectiles = {
            damage = eff.interceptProjectiles.damage or 1,
            radiusBonus = eff.interceptProjectiles.radiusBonus or 6,
            consumeOnHit = eff.interceptProjectiles.consumeOnHit ~= false,
        }
    end

    if eff.chain then
        local ch = shallowCopy(eff.chain)
        ch.count = math.max(1, math.floor(ModuleEffects.resolveRiggedStat(def, "chainCount", ch.count or (def and def.chainCount) or 3, rigs, applyPen) + 0.5))
        ch.radius = math.max(20, ModuleEffects.resolveRiggedStat(def, "chainRadius", ch.radius or (def and def.chainRadius) or 200, rigs, applyPen))
        ch.damageMult = ch.damageMult ~= nil and ch.damageMult or 1.0
        result.chain = ch
    end

    if eff.spinUp then
        local su = shallowCopy(eff.spinUp)
        su.drainPerSec = math.max(0, ModuleEffects.resolveRiggedStat(def, "spinUpDrainPerSec", su.drainPerSec or (def and def.spinUpDrainPerSec) or 45, rigs, applyPen))
        su.rampTime = math.max(0.1, ModuleEffects.resolveRiggedStat(def, "spinUpRampTime", su.rampTime or (def and def.spinUpRampTime) or 3.0, rigs, applyPen))
        su.decayRate = math.max(0.1, su.decayRate or (def and def.spinUpDecayRate) or 1.5)
        su.minInterval = math.max(0.02, ModuleEffects.resolveRiggedStat(def, "spinUpMinInterval", su.minInterval or (def and def.spinUpMinInterval) or 0.06, rigs, applyPen))
        result.spinUp = su
    end

    if eff.kineticBarrier then
        local kb = shallowCopy(eff.kineticBarrier)
        local halfDeg = math.max(1, ModuleEffects.resolveRiggedStat(def, "barrierArcDeg", kb.halfAngleDeg or (def and def.barrierArcDeg) or 12, rigs, applyPen))
        kb.halfAngleDeg = halfDeg
        kb.halfAngleRad = math.rad(halfDeg)
        kb.damageReduction = math.max(0, math.min(0.95, ModuleEffects.resolveRiggedStat(def, "barrierDamageReduction", kb.damageReduction or (def and def.barrierDamageReduction) or 0.50, rigs, applyPen)))
        kb.drainPerSec = math.max(0, ModuleEffects.resolveRiggedStat(def, "barrierDrainPerSec", kb.drainPerSec or (def and def.barrierDrainPerSec) or 35, rigs, applyPen))
        result.kineticBarrier = kb
    end

    if eff.slowField then
        local sf = shallowCopy(eff.slowField)
        sf.radius = math.max(20, ModuleEffects.resolveRiggedStat(def, "blastRadius", sf.radius or (def and def.blastRadius) or 260, rigs, applyPen))
        sf.duration = math.max(0.2, ModuleEffects.resolveRiggedStat(def, "slowDuration", sf.duration or (def and def.slowDuration) or 5.0, rigs, applyPen))
        sf.speedMult = math.max(0.05, math.min(1.0, sf.speedMult or (def and def.slowSpeedMult) or 0.30))
        result.slowField = sf
    end

    return result
end

function ModuleEffects.accumulateShipEffects(build, def, rigs, applyPen)
    local stats = def and def.stats or {}
    local eff = ModuleEffects.mergeEffects(def, rigs)

    -- Hull bonus
    local hullVal = ModuleEffects.resolveRiggedStat(def, "maxHull", stats.maxHull, rigs, applyPen)
    if hullVal and hullVal ~= 0 then
        build.maxHullBonus = (build.maxHullBonus or 0) + hullVal
    end

    -- Damage reduction (multiplicative stacking, capped at 0.85)
    local drVal = ModuleEffects.resolveRiggedStat(def, "damageReduction", stats.damageReduction or eff.damageReduction, rigs, applyPen)
    if drVal and drVal > 0 then
        drVal = math.max(0, math.min(0.85, drVal))
        local cur = build.damageReduction or 0
        build.damageReduction = math.min(0.85, 1 - (1 - cur) * (1 - drVal))
    end

    -- Reserved battery & passive continuous battery drain
    local reserveVal = ModuleEffects.resolveRiggedStat(def, "batteryReserve", stats.batteryReserve, rigs, applyPen)
    if reserveVal and reserveVal > 0 then
        build.batteryReserve = (build.batteryReserve or 0) + reserveVal
    end
    local passiveDrainVal = ModuleEffects.resolveRiggedStat(def, "passiveBatteryDrain", stats.passiveBatteryDrain, rigs, applyPen)
    if passiveDrainVal and passiveDrainVal > 0 then
        build.passiveBatteryDrain = (build.passiveBatteryDrain or 0) + passiveDrainVal
    end

    -- Shock-absorbing damage recovery
    if eff.damageRecovery then
        local ratio = ModuleEffects.resolveRiggedStat(def, "damageRecoveryRatio", eff.damageRecovery.ratio or stats.damageRecoveryRatio or 0, rigs, applyPen)
        local duration = ModuleEffects.resolveRiggedStat(def, "damageRecoveryDuration", eff.damageRecovery.duration or stats.damageRecoveryDuration or 4.0, rigs, applyPen)
        if ratio > 0 and duration > 0 then
            build.damageRecoveryEffects[#build.damageRecoveryEffects + 1] = {
                ratio = ratio,
                duration = duration,
                layer = eff.damageRecovery.layer or "armor",
                stackMode = eff.damageRecovery.stackMode or "highest_rate",
            }
        end
    end

    -- Hull-hit armor regeneration
    if eff.onHullHitArmorRegen then
        local pct = ModuleEffects.resolveRiggedStat(def, "hullHitArmorRegenPct", eff.onHullHitArmorRegen.percent or stats.hullHitArmorRegenPct or 0, rigs, applyPen)
        local duration = ModuleEffects.resolveRiggedStat(def, "hullHitArmorRegenDuration", eff.onHullHitArmorRegen.duration or stats.hullHitArmorRegenDuration or 4.0, rigs, applyPen)
        if pct > 0 and duration > 0 then
            build.hullHitArmorRegenEffects[#build.hullHitArmorRegenEffects + 1] = {
                percent = pct,
                duration = duration,
                stackMode = eff.onHullHitArmorRegen.stackMode or "latest",
            }
        end
    end

    -- Boost-triggered uninterruptible shield regeneration
    if eff.onBoostShieldRegen then
        local rate = ModuleEffects.resolveRiggedStat(def, "boostShieldRegenRate", eff.onBoostShieldRegen.rate or stats.boostShieldRegenRate or 0, rigs, applyPen)
        local duration = ModuleEffects.resolveRiggedStat(def, "boostShieldRegenDuration", eff.onBoostShieldRegen.duration or stats.boostShieldRegenDuration or 0.5, rigs, applyPen)
        if rate > 0 and duration > 0 then
            build.boostShieldRegenEffects[#build.boostShieldRegenEffects + 1] = {
                rate = rate,
                duration = duration,
                stackMode = eff.onBoostShieldRegen.stackMode or "latest",
                uninterruptible = eff.onBoostShieldRegen.uninterruptible ~= false,
            }
        end
    end

    -- Phase shift thruster (teleport instead of boost acceleration)
    if eff.phaseShift then
        local dist = ModuleEffects.resolveRiggedStat(def, "phaseShiftDistance", eff.phaseShift.distance or stats.phaseShiftDistance or 100, rigs, applyPen)
        local dur = ModuleEffects.resolveRiggedStat(def, "boostDuration", eff.phaseShift.duration or stats.boostDuration or 0.1, rigs, applyPen)
        if dist and dist > 0 then
            if not build.phaseShift then
                build.phaseShift = { distance = dist, duration = math.max(0.02, dur or 0.1) }
            else
                build.phaseShift.distance = build.phaseShift.distance + dist
                build.phaseShift.duration = math.max(build.phaseShift.duration, dur or 0.1)
            end
        end
    end

    -- Afterburner flame damage trail
    if eff.boostFlame then
        local dmg = ModuleEffects.resolveRiggedStat(def, "boostFlameDamage", eff.boostFlame.damage or stats.boostFlameDamage or 0, rigs, applyPen)
        local len = ModuleEffects.resolveRiggedStat(def, "boostFlameLength", eff.boostFlame.length or stats.boostFlameLength or 160, rigs, applyPen)
        if dmg > 0 or len > 0 then
            if not build.boostFlame then
                build.boostFlame = {
                    damage = dmg,
                    tickInterval = eff.boostFlame.tickInterval or 0.1,
                    length = len,
                    width = eff.boostFlame.width or 28,
                    visualScale = eff.boostFlame.visualScale or 2.0,
                }
            else
                build.boostFlame.damage = (build.boostFlame.damage or 0) + dmg
                build.boostFlame.length = math.max(build.boostFlame.length or 0, len)
                build.boostFlame.width = math.max(build.boostFlame.width or 0, eff.boostFlame.width or 28)
                build.boostFlame.visualScale = math.max(build.boostFlame.visualScale or 1, eff.boostFlame.visualScale or 2.0)
            end
        end
    end

    if eff.disableBoost then
        build.disableBoost = true
    end

    -- Deceleration energy gain (Kinetic Dynamo)
    if eff.decelEnergy then
        local ratio = ModuleEffects.resolveRiggedStat(def, "decelEnergyGain", eff.decelEnergy.ratio or stats.decelEnergyGain or 0, rigs, applyPen)
        if ratio and ratio > 0 then
            build.decelEnergyGain = (build.decelEnergyGain or 0) + ratio
        end
    end

    -- Overdrive core (negative battery grace period + recovery penalty)
    if eff.overdrive then
        local maxDur = ModuleEffects.resolveRiggedStat(def, "overdriveDuration", eff.overdrive.maxDuration or stats.overdriveDuration or 2.0, rigs, applyPen)
        local pen = eff.overdrive.recoveryPenalty or stats.overdrivePenalty or 0.50
        if maxDur and maxDur > 0 then
            if not build.overdrive then
                build.overdrive = { maxDuration = maxDur, recoveryPenalty = pen }
            else
                build.overdrive.maxDuration = build.overdrive.maxDuration + maxDur
                build.overdrive.recoveryPenalty = math.max(build.overdrive.recoveryPenalty, pen)
            end
        end
    end
    -- Non-weapon defense drone bays (e.g. Defense Drone module in defense slot)
    if eff.droneBay and def and not ModulesData.isWeaponCategory(def.category) then
        local d = shallowCopy(eff.droneBay)
        d.role = d.role or "defense"
        d.maxCount = math.max(1, math.floor(ModuleEffects.resolveRiggedStat(def, "droneMaxCount", d.maxCount or stats.droneMaxCount or 2, rigs, applyPen) + 0.5))
        d.spawnInterval = math.max(0.2, ModuleEffects.resolveRiggedStat(def, "droneSpawnInterval", d.spawnInterval or stats.droneSpawnInterval or 5.0, rigs, applyPen))
        d.armor = math.max(1, ModuleEffects.resolveRiggedStat(def, "droneArmor", d.armor or stats.droneArmor or 160, rigs, applyPen))
        d.interceptRadius = math.max(20, ModuleEffects.resolveRiggedStat(def, "interceptRadius", d.interceptRadius or stats.interceptRadius or 200, rigs, applyPen))
        d.interceptCooldown = math.max(0.05, ModuleEffects.resolveRiggedStat(def, "interceptCooldown", d.interceptCooldown or stats.interceptCooldown or 0.45, rigs, applyPen))
        d.interceptDamage = math.max(1, d.interceptDamage or 1)
        build.defenseDroneBays = build.defenseDroneBays or {}
        build.defenseDroneBays[#build.defenseDroneBays + 1] = {
            defId = def.id,
            droneBay = d,
        }
    end

    -- Speed-threshold projectile evasion (Phase Evasion Membrane)
    if eff.speedEvasion then
        local minSpd = ModuleEffects.resolveRiggedStat(def, "evasionSpeedThreshold", eff.speedEvasion.minSpeedPx or stats.evasionSpeedThreshold or 200, rigs, applyPen)
        local chance = ModuleEffects.resolveRiggedStat(def, "evasionChance", eff.speedEvasion.chance or stats.evasionChance or 0.50, rigs, applyPen)
        if chance and chance > 0 then
            chance = math.max(0, math.min(0.95, chance))
            if not build.speedEvasion then
                build.speedEvasion = { minSpeedPx = math.max(0, minSpd or 200), chance = chance }
            else
                build.speedEvasion.minSpeedPx = math.min(build.speedEvasion.minSpeedPx, math.max(0, minSpd or 200))
                build.speedEvasion.chance = math.min(0.95, 1 - (1 - build.speedEvasion.chance) * (1 - chance))
            end
        end
    end

    -- Battery recharge delay after spending energy (Burst Generator)
    if eff.batteryRechargeDelay then
        local dur = ModuleEffects.resolveRiggedStat(def, "batteryRechargeDelay", eff.batteryRechargeDelay.duration or stats.batteryRechargeDelay or 1.0, rigs, applyPen)
        if dur and dur > 0 then
            build.batteryRechargeDelay = math.max(build.batteryRechargeDelay or 0, dur)
        end
    end

    -- Reactive Pulse Reactor (shield regen / cost / full-shield battery recharge multipliers)
    if eff.reactivePulse then
        local srBonus = ModuleEffects.resolveRiggedStat(def, "shieldRegenMultBonus", eff.reactivePulse.shieldRegenMultBonus or stats.shieldRegenMultBonus or 0, rigs, applyPen) or 0
        local scBonus = ModuleEffects.resolveRiggedStat(def, "shieldRegenCostMultBonus", eff.reactivePulse.shieldRegenCostMultBonus or stats.shieldRegenCostMultBonus or 0, rigs, applyPen) or 0
        local fsBonus = ModuleEffects.resolveRiggedStat(def, "fullShieldRechargeBonus", eff.reactivePulse.fullShieldRechargeBonus or stats.fullShieldRechargeBonus or 0, rigs, applyPen) or 0
        if srBonus ~= 0 then
            build.shieldRegenMult = (build.shieldRegenMult or 1.0) * math.max(0.1, 1 + srBonus)
        end
        if scBonus ~= 0 then
            build.shieldRegenBatteryCostMult = (build.shieldRegenBatteryCostMult or 1.0) * math.max(0.1, 1 + scBonus)
        end
        if fsBonus ~= 0 then
            build.fullShieldBatteryRechargeMult = (build.fullShieldBatteryRechargeMult or 1.0) + fsBonus
        end
    end

    -- Damage-to-battery conversion (Impact Converter)
    if eff.damageToBattery then
        local ratio = ModuleEffects.resolveRiggedStat(def, "damageToBatteryRatio", eff.damageToBattery.ratio or stats.damageToBatteryRatio or 0, rigs, applyPen)
        if ratio and ratio > 0 then
            build.damageToBatteryRatio = (build.damageToBatteryRatio or 0) + ratio
        end
    end

    -- Knockback reduction (Impact Converter)
    local kbRed = ModuleEffects.resolveRiggedStat(def, "knockbackReduction", stats.knockbackReduction or eff.knockbackReduction, rigs, applyPen)
    if kbRed and kbRed > 0 then
        kbRed = math.max(0, math.min(0.85, kbRed))
        local cur = build.knockbackReduction or 0
        build.knockbackReduction = math.min(0.85, 1 - (1 - cur) * (1 - kbRed))
    end
end

return ModuleEffects
