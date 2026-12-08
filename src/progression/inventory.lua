-- Chassis-driven Hardpoint Slot Inventory.
-- Pure Lua logic (no LÖVE graphics dependency) so it can be unit-tested cleanly.
-- Handles hardpoint slot equipping/unequipping, rig socketing mockup,
-- derived build stats, weight overload, sortie validation, cloning, and serialization.

local ChassisData = require("src.data.chassis_data")
local ModulesData = require("src.data.modules_data")
local ModuleEffects = require("src.data.module_effects")
local RigsData = require("src.data.rigs_data")
local Rarity = require("src.data.rarity")
local I18n = require("src.core.i18n")
local Units = require("src.core.units")

local Inventory = {}
Inventory.__index = Inventory
Inventory.BASE_SHIELD_REGEN_DELAY = 2.0
Inventory.SPEED_SCALE = 2000
Inventory.SPEED_THRUST_EXP = 0.8
Inventory.SPEED_WEIGHT_EXP = 1.2
Inventory.ACCEL_SPEED_FACTOR = 20
Inventory.ACCEL_WEIGHT_EXP = 0.5
Inventory.WEIGHT_OVERLOAD_WARN_RATIO = 2.0
Inventory.WEIGHT_OVERLOAD_BLOCK_RATIO = 3.0
Inventory.WEIGHT_OVERLOAD_PENALTY_BASE = 0.20
Inventory.WEIGHT_OVERLOAD_PENALTY_STEP = 0.05
Inventory.WEIGHT_OVERLOAD_PENALTY_STEP_PCT = 10
Inventory.WEIGHT_OVERLOAD_PENALTY_MAX = 0.70

-- Evaluates total weight against chassis base weight into "normal", "overload" (>200%), or "blocked" (>300%).
function Inventory.evaluateWeightStatus(totalWeight, chassisWeight)
    local cw = tonumber(chassisWeight) or 0
    local tw = tonumber(totalWeight) or 0
    if cw <= 0 then
        return "normal", 0, 0, 0, 0
    end
    local warnLimit = cw * Inventory.WEIGHT_OVERLOAD_WARN_RATIO
    local maxLimit = cw * Inventory.WEIGHT_OVERLOAD_BLOCK_RATIO
    local ratio = tw / cw
    local pct = math.floor(ratio * 100 + 0.5)
    if tw > maxLimit + 1e-9 then
        return "blocked", ratio, math.max(301, pct), warnLimit, maxLimit
    elseif tw > warnLimit + 1e-9 then
        return "overload", ratio, math.max(201, pct), warnLimit, maxLimit
    end
    return "normal", ratio, pct, warnLimit, maxLimit
end

function Inventory.computeWeightOverloadPenalty(weightStatus, weightPct)
    if weightStatus ~= "overload" and weightStatus ~= "blocked" then
        return 0, 0
    end
    -- T = (totalWeight / chassisWeight) - 2, clamped to [0, 1]; penalty = T*T*(3-2T)
    local ratio = (tonumber(weightPct) or 0) / 100
    local t = math.max(0, math.min(1, ratio - Inventory.WEIGHT_OVERLOAD_WARN_RATIO))
    local penalty = t * t * (3 - 2 * t)
    local penaltyPct = math.floor(penalty * 100 + 0.5)
    return penaltyPct / 100, penaltyPct
end

function Inventory.computeSpeed(thrust, weight)
    if not thrust or thrust <= 0 or not weight or weight <= 0 then
        return 0
    end
    return Inventory.SPEED_SCALE * (thrust ^ Inventory.SPEED_THRUST_EXP) / (weight ^ Inventory.SPEED_WEIGHT_EXP)
end

function Inventory.computeAcceleration(thrust, weight)
    local speed = Inventory.computeSpeed(thrust, weight)
    if speed <= 0 then
        return 0
    end
    return speed * Inventory.ACCEL_SPEED_FACTOR / (weight ^ Inventory.ACCEL_WEIGHT_EXP)
end

function Inventory.applyShieldRegenDelayMod(mult, mod)
    if not mod or mod == 0 then return mult end
    if mod < 0 then
        return mult / (1 - mod)
    end
    return mult * (1 + mod)
end

local function removeFromList(list, item)
    for i = 1, #list do
        if list[i] == item then
            table.remove(list, i)
            return true
        end
    end
    return false
end

local function initHardpointsForChassis(self, chassis)
    self.chassisId = chassis.id
    self.chassis = chassis
    self.slots = ChassisData.buildSlots(chassis)
    self.slotsById = {}
    for _, slot in ipairs(self.slots) do
        slot.module = nil
        self.slotsById[slot.id] = slot
    end
    self.rigs = {}
end

function Inventory.new(opts)
    opts = opts or {}
    local chassis = ChassisData.get(opts.chassisId or ChassisData.DEFAULT_ID)
    local self = setmetatable({
        nextId = 1,
        metaPoints = opts.metaPoints or 0,
    }, Inventory)

    initHardpointsForChassis(self, chassis)
    return self
end

function Inventory:setChassis(chassisId)
    local chassis = ChassisData.get(chassisId)
    initHardpointsForChassis(self, chassis)
    return chassis
end

function Inventory:getSlots(slotType)
    if not slotType then
        return self.slots
    end
    local filtered = {}
    for _, slot in ipairs(self.slots) do
        if slot.slotType == slotType then
            filtered[#filtered + 1] = slot
        end
    end
    return filtered
end

function Inventory:getSlot(slotId)
    return slotId and self.slotsById and self.slotsById[slotId] or nil
end

function Inventory:getEquippedModules()
    local result = {}
    for _, slot in ipairs(self.slots) do
        if slot.module then
            result[#result + 1] = slot.module
        end
    end
    return result
end

function Inventory:equippedSlotCount(slotType)
    local count = 0
    for _, slot in ipairs(self.slots) do
        if (not slotType or slot.slotType == slotType) and slot.module ~= nil then
            count = count + 1
        end
    end
    return count
end

function Inventory:totalSlotCount(slotType)
    if not slotType then
        return #self.slots
    end
    local count = 0
    for _, slot in ipairs(self.slots) do
        if slot.slotType == slotType then
            count = count + 1
        end
    end
    return count
end

function Inventory:findFirstSlotForCategory(category, preferEmpty)
    local firstMatch = nil
    for _, slot in ipairs(self.slots) do
        if slot.slotType == category then
            if not firstMatch then
                firstMatch = slot
            end
            if not preferEmpty or slot.module == nil then
                return slot
            end
        end
    end
    return firstMatch
end

function Inventory:createModule(defId, opts)
    local def = type(defId) == "table" and defId or ModulesData.get(defId)
    assert(def, "Unknown module id: " .. tostring(defId))
    local mod = {
        kind = "module",
        id = self.nextId,
        defId = def.id,
        def = def,
        rarity = Rarity.normalize((opts and opts.rarity) or def.rarity),
        slotId = nil,
        maxSockets = def.maxSockets or 0,
        sockets = {},
    }
    self.nextId = self.nextId + 1
    return mod
end

function Inventory:createRig(rigId, opts)
    local def = type(rigId) == "table" and rigId or RigsData.get(rigId)
    assert(def, "Unknown rig id: " .. tostring(rigId))
    local rig = {
        kind = "rig",
        id = self.nextId,
        defId = def.id,
        def = def,
        rarity = Rarity.normalize((opts and opts.rarity) or def.rarity),
    }
    self.nextId = self.nextId + 1
    return rig
end

function Inventory:addRig(rigIdOrObj, opts)
    local rig = (type(rigIdOrObj) == "table" and rigIdOrObj.kind == "rig")
        and rigIdOrObj
        or self:createRig(rigIdOrObj, opts)
    for _, existing in ipairs(self.rigs) do
        if existing == rig then
            return rig
        end
    end
    self.rigs[#self.rigs + 1] = rig
    return rig
end

function Inventory:removeRig(rig)
    if not rig then return false end
    return removeFromList(self.rigs, rig)
end

function Inventory:canEquipModule(slotId, modOrDef)
    if self.chassis and self.chassis.locked then
        return false, "locked_chassis"
    end
    local slot = self:getSlot(slotId)
    if not slot then
        return false, "invalid_slot"
    end
    local def
    if type(modOrDef) == "string" then
        def = ModulesData.get(modOrDef)
    elseif type(modOrDef) == "table" then
        def = modOrDef.def or modOrDef
    end
    if not def or not def.id then
        return false, "unknown_module"
    end
    if def.category ~= slot.slotType then
        return false, "incompatible_slot"
    end
    return true
end

function Inventory:equipModule(slotId, modOrDef, opts)
    local ok, reason = self:canEquipModule(slotId, modOrDef)
    if not ok then
        return false, reason
    end
    local slot = self:getSlot(slotId)
    local mod
    if type(modOrDef) == "table" and modOrDef.kind == "module" then
        mod = modOrDef
    else
        local defId = type(modOrDef) == "table" and modOrDef.id or modOrDef
        mod = self:createModule(defId, opts)
    end

    if mod.slotId and mod.slotId ~= slot.id then
        local oldSlot = self:getSlot(mod.slotId)
        if oldSlot and oldSlot.module == mod then
            oldSlot.module = nil
        end
    end

    local previous = slot.module
    if previous == mod then
        return true, nil, mod
    end
    if previous then
        previous.slotId = nil
    end

    slot.module = mod
    mod.slotId = slot.id
    return true, previous, mod
end

function Inventory:unequipModule(slotId)
    local slot = self:getSlot(slotId)
    if not slot or not slot.module then
        return nil
    end
    local removed = slot.module
    slot.module = nil
    removed.slotId = nil
    return removed
end

function Inventory:findEquippedRig(rig)
    if not rig then return nil, nil end
    for _, slot in ipairs(self.slots) do
        local mod = slot.module
        if mod then
            for i = 1, (mod.maxSockets or 0) do
                if mod.sockets[i] == rig then
                    return mod, i
                end
            end
        end
    end
    return nil, nil
end

local function resolveTargetModule(self, slotIdOrMod)
    if type(slotIdOrMod) == "string" then
        local slot = self:getSlot(slotIdOrMod)
        return slot and slot.module or nil
    elseif type(slotIdOrMod) == "table" then
        if slotIdOrMod.kind == "module" then
            return slotIdOrMod
        elseif slotIdOrMod.module then
            return slotIdOrMod.module
        end
    end
    return nil
end

function Inventory:equippedSocketCount(mod)
    if not mod then return 0 end
    local count = 0
    for i = 1, (mod.maxSockets or 0) do
        if mod.sockets[i] then
            count = count + 1
        end
    end
    return count
end

function Inventory:getEquippedRigs(mod)
    local result = {}
    if not mod then return result end
    for i = 1, (mod.maxSockets or 0) do
        if mod.sockets[i] then
            result[#result + 1] = mod.sockets[i]
        end
    end
    return result
end

function Inventory:equipRig(slotIdOrMod, socketIndex, rig)
    local mod = resolveTargetModule(self, slotIdOrMod)
    if not mod or not rig then
        return false, "invalid_args"
    end
    if not socketIndex or socketIndex < 1 or socketIndex > (mod.maxSockets or 0) then
        return false, "invalid_socket"
    end
    if not RigsData.isCompatible(rig.def, mod.def) then
        return false, "incompatible_target"
    end

    local previous = mod.sockets[socketIndex]
    if previous == rig then
        return true, nil
    end

    removeFromList(self.rigs, rig)
    local oldMod, oldIdx = self:findEquippedRig(rig)
    if oldMod and oldIdx then
        oldMod.sockets[oldIdx] = nil
    end

    if previous then
        self.rigs[#self.rigs + 1] = previous
    end

    mod.sockets[socketIndex] = rig
    return true, previous
end

function Inventory:unequipRig(slotIdOrMod, socketIndex, returnToBag)
    local mod = resolveTargetModule(self, slotIdOrMod)
    if not mod or not socketIndex then
        return nil
    end
    local rig = mod.sockets[socketIndex]
    if not rig then
        return nil
    end
    mod.sockets[socketIndex] = nil
    if returnToBag ~= false then
        self.rigs[#self.rigs + 1] = rig
    end
    return rig
end

function Inventory.isWeaponModule(item)
    return item ~= nil
        and item.kind == "module"
        and item.def ~= nil
        and ModulesData.isWeaponCategory(item.def.category)
end

function Inventory:countByCategory(category)
    local count = 0
    for _, slot in ipairs(self.slots) do
        if slot.module and slot.module.def then
            local cat = slot.module.def.category
            if category == "weapon" then
                if ModulesData.isWeaponCategory(cat) then
                    count = count + 1
                end
            elseif cat == category then
                count = count + 1
            end
        end
    end
    return count
end

function Inventory:getPartPeakBatteryCost(mod)
    if not mod or not mod.def then return 0 end
    local def = mod.def
    local fireCost = def.baseBatteryCost or 0
    local continuousDrain = math.max(
        def.spinUpDrainPerSec or (def.effects and def.effects.spinUp and def.effects.spinUp.drainPerSec) or 0,
        def.barrierDrainPerSec or (def.effects and def.effects.kineticBarrier and def.effects.kineticBarrier.drainPerSec) or 0
    )
    local activationCost = (def.stats and def.stats.boostCost) or 0
    if activationCost > 0 then
        local dur = (def.stats and def.stats.boostDuration) or 0
        local raw = activationCost * dur
        activationCost = raw > 1e-9 and math.ceil(raw - 1e-9) or 0
    end
    return math.max(fireCost, continuousDrain, activationCost)
end

local function getModRigs(mod)
    if not mod or not mod.sockets then return nil end
    local rigs = {}
    for i = 1, (mod.maxSockets or 0) do
        if mod.sockets[i] then
            rigs[#rigs + 1] = mod.sockets[i]
        end
    end
    return #rigs > 0 and rigs or nil
end

local function newWeaponConfig(def, mod, slot, overloadPenalty, extraPenalty, rigs, buildCtx)
    local function pen(d, key, val)
        if d and val ~= nil then
            return ModulesData.applyTagPenalties(d, key, val, overloadPenalty, extraPenalty)
        end
        return val
    end
    local function stat(key, baseVal)
        if def == nil and baseVal == nil then return nil end
        return ModuleEffects.resolveRiggedStat(def, key, baseVal, rigs, pen, buildCtx)
    end
    local fx = def and ModuleEffects.collectWeaponEffects(def, rigs, pen, buildCtx) or {}
    return {
        slotId = slot and slot.id or (mod and mod.slotId) or nil,
        slotType = slot and slot.slotType or (def and def.category) or nil,
        moduleId = mod and mod.id or nil,
        defId = def and def.id or nil,
        name = def and def.name or nil,
        weaponIndex = def and def.weaponIndex or nil,
        fireMode = def and def.fireMode or nil,
        projectileStyle = def and def.projectileStyle or nil,
        impactStyle = def and def.impactStyle or nil,
        fireSfx = def and def.fireSfx or nil,
        impactSfx = def and def.impactSfx or nil,
        fireInterval = def and stat("fireInterval", def.fireInterval) or nil,
        beamDuration = def and stat("beamDuration", def.beamDuration) or nil,
        beamTickInterval = def and stat("beamTickInterval", def.beamTickInterval) or nil,
        damage = def and stat("damage", def.damage) or nil,
        shotCount = def and stat("shotCount", def.shotCount) or nil,
        burstCount = def and stat("burstCount", def.burstCount) or nil,
        burstInterval = def and def.burstInterval or nil,
        ejectAnglesDeg = def and def.ejectAnglesDeg or nil,
        ejectBend = def and def.ejectBend or nil,
        spreadDeg = def and def.spreadDeg or nil,
        angleInaccuracy = def and def.angleInaccuracy or nil,
        targetScatterRadius = def and def.targetScatterRadius or nil,
        projectileSpeed = def and stat("projectileSpeed", def.projectileSpeed) or nil,
        projectileRange = def and stat("projectileRange", def.projectileRange) or nil,
        blastRadius = def and stat("blastRadius", def.blastRadius) or nil,
        installed = mod ~= nil,
        extraCount = 0,
        extraSpreadDeg = 0,
        extraBurst = 0,
        damageMult = 1.0,
        cooldownMult = 1.0,
        manualCooldownMult = 1.0,
        batteryCost = (def and math.max(0, stat("baseBatteryCost", def.baseBatteryCost or 0) or 0)) or 0,
        bounces = 0,
        homing = fx.homing == true,
        homingTurnRate = fx.homingTurnRate or 0,
        homingMode = fx.homingMode or "nearest",
        homingConeRad = fx.homingConeRad or math.rad(65),
        pierceCount = fx.pierceCount or 0,
        projectileSpeedJitter = fx.projectileSpeedJitter or 0,
        charge = fx.charge,
        ammo = fx.ammo,
        mine = fx.mine,
        linearFlight = fx.linearFlight == true,
        empDuration = fx.empDuration or 0,
        droneBay = fx.droneBay,
        decoy = fx.decoy,
        interceptProjectiles = fx.interceptProjectiles,
        chain = fx.chain,
        spinUp = fx.spinUp,
        kineticBarrier = fx.kineticBarrier,
        slowField = fx.slowField,
        lowBatteryPower = fx.lowBatteryPower,
        awakeningTrigger = fx.awakeningTrigger or 0,
        areaMult = 1.0,
    }
end

-- Theoretical sustained DPS of one weapon config against a single target,
-- assuming unlimited battery. Spread pellets (shotCount + extraCount) fan out,
-- so only one per volley is counted as hitting the target.
function Inventory.computeWeaponDps(cfg, build)
    if not cfg then return 0 end
    if cfg.kineticBarrier then return 0 end
    if cfg.droneBay then
        local db = cfg.droneBay
        local iv = math.max(0.05, db.fireInterval or 0.85)
        return (db.damage or 0) * (db.maxCount or 1) / iv
    end
    if cfg.decoy then
        local dc = cfg.decoy
        if dc.canAttack == false then return 0 end
        local dmgMult = dc.damageMult ~= nil and dc.damageMult or 0.5
        local count = math.max(1, dc.maxActive or 1)
        local primarySum = 0
        if build and build.primaryWeaponModules then
            for _, pCfg in ipairs(build.primaryWeaponModules) do
                if pCfg and not pCfg.decoy then
                    primarySum = primarySum + Inventory.computeWeaponDps(pCfg)
                end
            end
        end
        if primarySum > 0 then
            return primarySum * dmgMult * count
        end
        local iv = math.max(0.05, dc.attackInterval or 0.6)
        return ((dc.attackDamage or cfg.damage or 0) * dmgMult * count) / iv
    end
    local def = (cfg.defId and ModulesData.get(cfg.defId))
        or (cfg.weaponIndex and ModulesData.getByWeaponIndex(cfg.weaponIndex))
        or nil
    local function pick(key, fallback)
        if cfg[key] ~= nil then return cfg[key] end
        if def and def[key] ~= nil then return def[key] end
        return fallback
    end
    local interval = pick("fireInterval", 0)
    if cfg.ammo then
        interval = math.max(interval, cfg.ammo.rechargeInterval or interval)
    end
    if cfg.spinUp and (cfg.spinUp.minInterval or 0) > 0 then
        interval = cfg.spinUp.minInterval
    end
    if interval <= 0 then return 0 end
    interval = math.max(0.02, interval * (cfg.cooldownMult or 1) * (cfg.manualCooldownMult or 1))
    local damage = math.max(0.1, pick("damage", 0) * (cfg.damageMult or 1))
    if cfg.charge then
        local maxT = cfg.charge.maxTime or 0
        local maxMult = cfg.charge.damageMultMax or 1
        return (damage * maxMult) / (interval + maxT)
    end
    local bursts = math.max(1, math.floor(pick("burstCount", 1))) + math.max(0, cfg.extraBurst or 0)
    local ticks = 1
    local beamDuration = pick("beamDuration", 0)
    local fireMode = pick("fireMode", nil)
    if (fireMode == "beam" or fireMode == nil) and beamDuration > 0 then
        local tick = math.max(0.01, pick("beamTickInterval", 0.1))
        ticks = math.max(1, math.floor(beamDuration / tick + 1e-6))
    end
    return damage * bursts * ticks / interval
end

function Inventory.computeBuildDps(build)
    local total = 0
    for _, cfg in ipairs((build and build.weaponModules) or {}) do
        total = total + Inventory.computeWeaponDps(cfg, build)
    end
    return total
end

-- Compute full derived ship + weapon build from the selected chassis and
-- currently mounted hardpoint modules.
function Inventory:computeBuild(feverActive, opts)
    local extraPenalty = opts and opts.extraPenalty or 0
    local buildCtx = {
        flywheelActive = opts and opts.flywheelActive == true,
        phaseAmpActive = opts and opts.phaseAmpActive == true,
    }
    local chassis = self.chassis or ChassisData.get(self.chassisId)
    local base = (chassis and chassis.baseStats) or {}

    local baseWeight = base.weight or (chassis and chassis.weight) or 0
    local baseShield = base.maxShield or 0
    local baseShieldRegen = base.shieldRegen or 0
    local baseShieldRegenBatteryCost = base.shieldRegenBatteryCost or 0
    local baseShieldRegenDelay = Inventory.BASE_SHIELD_REGEN_DELAY
    local baseArmor = base.maxArmor or 0
    local baseHull = base.maxHull or 0
    local baseBattery = base.maxBattery or 0
    local baseRecharge = base.batteryRecharge or 0
    local baseThrust = base.thrust or 0
    local baseBoostThrust = base.boostThrust or 0
    local baseBoostDuration = base.boostDuration or 0
    local baseBoostCost = base.boostCost or 0
    local baseThrustBatteryCost = base.thrustBatteryCost or 0
    local baseTurnSpeed = base.turnSpeed or 0
    local baseBrake = base.brake or 0

    local build = {
        fromChassis = true,
        chassisId = chassis and chassis.id or self.chassisId,
        chassis = chassis,
        specialEffect = chassis and chassis.specialEffect or nil,

        usedSlots = 0,
        totalSlots = #self.slots,

        -- Weight breakdown (chassis + all mounted modules)
        chassisWeight = baseWeight,
        moduleWeight = 0,
        totalWeight = baseWeight,
        weightStatus = "normal",
        weightRatio = 0,
        weightPct = 0,
        weightWarnLimit = 0,
        weightMaxLimit = 0,
        overloadExcessPct = 0,
        overloadPenalty = 0,
        overloadPenaltyPct = 0,

        -- Absolute derived chassis + module stats
        maxShield = baseShield,
        shieldRegen = baseShieldRegen,
        shieldRegenBatteryCost = baseShieldRegenBatteryCost,
        shieldRegenDelay = baseShieldRegenDelay,
        maxArmor = baseArmor,
        maxHull = baseHull,
        maxBattery = baseBattery,
        batteryRecharge = baseRecharge,
        maxSpeed = 0,
        thrust = baseThrust,
        boostThrust = baseBoostThrust,
        boostDuration = baseBoostDuration,
        boostSpeed = 0,
        boostCost = baseBoostCost,
        thrustBatteryCost = baseThrustBatteryCost,
        turnSpeed = baseTurnSpeed,
        brake = baseBrake,

        -- Additive bonus view (module contribution over chassis base)
        maxShieldBonus = 0,
        shieldRegenBonus = 0,
        shieldRegenBatteryCostBonus = 0,
        shieldRegenDelayMult = 1.0,
        maxArmorBonus = 0,
        maxHullBonus = 0,
        maxBatteryBonus = 0,
        batteryReserve = 0,
        passiveBatteryDrain = 0,
        usableMaxBattery = baseBattery,
        batteryRechargeBonus = 0,
        batteryRechargeMult = 1.0,
        thrustBonus = 0,
        boostThrustBonus = 0,
        boostDurationBonus = 0,
        boostCostBase = 0,
        boostCostBonus = 0,
        thrustBatteryCostBonus = 0,
        wrapSpeedMult = 1.0,
        wrapInvulnDuration = 0,
        turnSpeedBonus = 0,
        brakeBonus = 0,

        maxWeaponBatteryCost = 0,
        maxWeaponBatteryName = nil,
        maxSingleActionBatteryCost = 0,
        maxPartBatteryCost = 0,
        maxPartBatteryName = nil,

        noShield = false,
        scoreMultiplier = 1.0,
        onDodgeBattery = 0,
        shockwaveOnHit = false,
        shockwaveRadius = 0,
        shockwaveCooldown = 4.0,
        damageReduction = 0,
        damageRecoveryEffects = {},
        hullHitArmorRegenEffects = {},
        boostShieldRegenEffects = {},
        phaseShift = nil,
        boostFlame = nil,
        disableBoost = false,
        decelEnergyGain = 0,
        overdrive = nil,
        defenseDroneBays = {},
        speedEvasion = nil,
        batteryRechargeDelay = 0,
        shieldRegenMult = 1.0,
        shieldRegenBatteryCostMult = 1.0,
        fullShieldBatteryRechargeMult = 1.0,
        damageToBatteryRatio = 0,
        knockbackReduction = 0,
        brakingDamageReduction = 0,
        speedScaledEvasions = {},
        turretTurnSpeedMult = 1.0,
        velocityAmmoPctPerKm = 0,
        flywheelDuration = 0,
        phaseAmpDuration = 0,
        extraPenalty = extraPenalty,
        weapons = {},
        primaryWeaponModules = {},
        secondaryWeaponModules = {},
        weaponModules = {},
        categoryCounts = {},
    }

    for w = 1, 3 do
        local cfg = newWeaponConfig(nil, nil, nil, 0)
        cfg.weaponIndex = w
        build.weapons[w] = cfg
    end

    for _, slot in ipairs(self.slots) do
        local mod = slot.module
        if mod and mod.def then
            local def = mod.def
            build.usedSlots = build.usedSlots + 1
            local baseModWeight = def.weight or (def.stats and def.stats.weight) or 0
            local modRigs = getModRigs(mod)
            build.moduleWeight = build.moduleWeight + ModuleEffects.resolveRiggedWeight(baseModWeight, modRigs)
            local cat = def.category or slot.slotType
            if cat then
                build.categoryCounts[cat] = (build.categoryCounts[cat] or 0) + 1
            end
        end
    end

    build.totalWeight = baseWeight + build.moduleWeight
    local wStatus, wRatio, wPct, wWarnLimit, wMaxLimit = Inventory.evaluateWeightStatus(build.totalWeight, baseWeight)
    local overloadPenalty, overloadPenaltyPct = Inventory.computeWeightOverloadPenalty(wStatus, wPct)
    local warnBasePct = math.floor(Inventory.WEIGHT_OVERLOAD_WARN_RATIO * 100 + 0.5)
    local overloadExcessPct = (wStatus == "overload" or wStatus == "blocked") and math.max(0, wPct - warnBasePct) or 0
    build.weightStatus = wStatus
    build.weightRatio = wRatio
    build.weightPct = wPct
    build.weightWarnLimit = wWarnLimit
    build.weightMaxLimit = wMaxLimit
    build.overloadExcessPct = overloadExcessPct
    build.overloadPenalty = overloadPenalty
    build.overloadPenaltyPct = overloadPenaltyPct

    local function eff(def, key, val)
        return ModulesData.applyTagPenalties(def, key, val, overloadPenalty, extraPenalty)
    end

    for _, slot in ipairs(self.slots) do
        local mod = slot.module
        local def = mod and mod.def
        if mod and def then
            local rigs = getModRigs(mod)
            local stats = def.stats
            if stats then
                build.maxShieldBonus = build.maxShieldBonus + (ModuleEffects.resolveRiggedStat(def, "maxShield", stats.maxShield, rigs, eff, buildCtx) or 0)
                build.shieldRegenBonus = build.shieldRegenBonus + (ModuleEffects.resolveRiggedStat(def, "shieldRegen", stats.shieldRegen, rigs, eff, buildCtx) or 0)
                build.shieldRegenBatteryCostBonus = build.shieldRegenBatteryCostBonus + (ModuleEffects.resolveRiggedStat(def, "shieldRegenBatteryCost", stats.shieldRegenBatteryCost, rigs, eff, buildCtx) or 0)
                if stats.shieldRegenDelayMod and stats.shieldRegenDelayMod ~= 0 then
                    local effDelayMod = ModuleEffects.resolveRiggedStat(def, "shieldRegenDelayMod", stats.shieldRegenDelayMod, rigs, eff, buildCtx)
                    build.shieldRegenDelayMult = Inventory.applyShieldRegenDelayMod(build.shieldRegenDelayMult, effDelayMod)
                end
                build.maxArmorBonus = build.maxArmorBonus + (ModuleEffects.resolveRiggedStat(def, "maxArmor", stats.maxArmor, rigs, eff, buildCtx) or 0)
                build.maxBatteryBonus = build.maxBatteryBonus + (ModuleEffects.resolveRiggedStat(def, "maxBattery", stats.maxBattery, rigs, eff, buildCtx) or 0)
                build.batteryRechargeBonus = build.batteryRechargeBonus + (ModuleEffects.resolveRiggedStat(def, "batteryRecharge", stats.batteryRecharge, rigs, eff, buildCtx) or 0)
                build.thrustBonus = build.thrustBonus + (ModuleEffects.resolveRiggedStat(def, "thrust", stats.thrust, rigs, eff, buildCtx) or 0)
                build.boostThrustBonus = build.boostThrustBonus + (ModuleEffects.resolveRiggedStat(def, "boostThrust", stats.boostThrust, rigs, eff, buildCtx) or 0)
                build.boostDurationBonus = build.boostDurationBonus + (ModuleEffects.resolveRiggedStat(def, "boostDuration", stats.boostDuration, rigs, eff, buildCtx) or 0)
                build.boostCostBase = build.boostCostBase + (ModuleEffects.resolveRiggedStat(def, "boostCost", stats.boostCost, rigs, eff, buildCtx) or 0)
                build.thrustBatteryCostBonus = build.thrustBatteryCostBonus + (ModuleEffects.resolveRiggedStat(def, "thrustBatteryCost", stats.thrustBatteryCost, rigs, eff, buildCtx) or 0)
                build.turnSpeedBonus = build.turnSpeedBonus + (ModuleEffects.resolveRiggedStat(def, "turnSpeed", stats.turnSpeed, rigs, eff, buildCtx) or 0)
                build.brakeBonus = build.brakeBonus + (ModuleEffects.resolveRiggedStat(def, "brake", stats.brake, rigs, eff, buildCtx) or 0)
            end

            ModuleEffects.accumulateShipEffects(build, def, rigs, eff, buildCtx)

            if ModulesData.isWeaponCategory(slot.slotType) or ModulesData.isWeaponCategory(def.category) or def.fireMode ~= nil then
                local mCfg = newWeaponConfig(def, mod, slot, overloadPenalty, extraPenalty, rigs, buildCtx)

                if slot.slotType == "secondary_weapon" then
                    build.secondaryWeaponModules[#build.secondaryWeaponModules + 1] = mCfg
                else
                    build.primaryWeaponModules[#build.primaryWeaponModules + 1] = mCfg
                end
                build.weaponModules[#build.weaponModules + 1] = mCfg

                local wCfg = def.weaponIndex and build.weapons[def.weaponIndex] or nil
                if wCfg then
                    wCfg.installed = true
                    wCfg.fireMode = wCfg.fireMode or mCfg.fireMode
                    wCfg.projectileStyle = wCfg.projectileStyle or mCfg.projectileStyle
                    wCfg.impactStyle = wCfg.impactStyle or mCfg.impactStyle
                    wCfg.fireSfx = wCfg.fireSfx or mCfg.fireSfx
                    wCfg.impactSfx = wCfg.impactSfx or mCfg.impactSfx
                    wCfg.fireInterval = wCfg.fireInterval or mCfg.fireInterval
                    if wCfg.beamDuration == nil then wCfg.beamDuration = mCfg.beamDuration end
                    if wCfg.beamTickInterval == nil then wCfg.beamTickInterval = mCfg.beamTickInterval end
                    wCfg.damage = wCfg.damage or mCfg.damage
                    wCfg.shotCount = wCfg.shotCount or mCfg.shotCount
                    wCfg.burstCount = wCfg.burstCount or mCfg.burstCount
                    wCfg.burstInterval = wCfg.burstInterval or mCfg.burstInterval
                    wCfg.ejectAnglesDeg = wCfg.ejectAnglesDeg or mCfg.ejectAnglesDeg
                    wCfg.ejectBend = wCfg.ejectBend or mCfg.ejectBend
                    wCfg.spreadDeg = wCfg.spreadDeg or mCfg.spreadDeg
                    if wCfg.angleInaccuracy == nil then wCfg.angleInaccuracy = mCfg.angleInaccuracy end
                    if wCfg.targetScatterRadius == nil then wCfg.targetScatterRadius = mCfg.targetScatterRadius end
                    wCfg.projectileSpeed = wCfg.projectileSpeed or mCfg.projectileSpeed
                    wCfg.projectileRange = wCfg.projectileRange or mCfg.projectileRange
                    wCfg.blastRadius = wCfg.blastRadius or mCfg.blastRadius
                    wCfg.batteryCost = wCfg.batteryCost + mCfg.batteryCost
                end

                local sustainDrain = (mCfg.spinUp and mCfg.spinUp.drainPerSec or 0)
                    + (mCfg.kineticBarrier and mCfg.kineticBarrier.drainPerSec or 0)
                local shotCost = math.max(
                    (mCfg.batteryCost or 0) + (mCfg.charge and mCfg.charge.extraBatteryCost or 0),
                    sustainDrain
                )
                if shotCost > build.maxWeaponBatteryCost then
                    build.maxWeaponBatteryCost = shotCost
                    build.maxWeaponBatteryName = ModulesData.getName(def)
                end
            end
        end
    end

    build.maxShield = build.noShield and 0 or (baseShield + build.maxShieldBonus)
    build.shieldRegen = build.noShield and 0 or ((baseShieldRegen + build.shieldRegenBonus) * (build.shieldRegenMult or 1.0))
    build.shieldRegenBatteryCost = build.noShield and 0 or ((baseShieldRegenBatteryCost + build.shieldRegenBatteryCostBonus) * (build.shieldRegenBatteryCostMult or 1.0))
    build.shieldRegenDelay = baseShieldRegenDelay * build.shieldRegenDelayMult
    build.maxArmor = baseArmor + build.maxArmorBonus
    build.maxHull = math.max(1, math.floor(baseHull + (build.maxHullBonus or 0) + 0.5))
    build.maxBattery = baseBattery + build.maxBatteryBonus
    build.usableMaxBattery = math.max(0, build.maxBattery - (build.batteryReserve or 0))
    build.batteryRecharge = (baseRecharge + build.batteryRechargeBonus) * build.batteryRechargeMult
    build.totalWeight = baseWeight + build.moduleWeight
    wStatus, wRatio, wPct, wWarnLimit, wMaxLimit = Inventory.evaluateWeightStatus(build.totalWeight, baseWeight)
    build.weightStatus = wStatus
    build.weightRatio = wRatio
    build.weightPct = wPct
    build.weightWarnLimit = wWarnLimit
    build.weightMaxLimit = wMaxLimit
    build.thrust = baseThrust + build.thrustBonus
    build.boostThrust = build.disableBoost and 0 or (baseBoostThrust + build.boostThrustBonus)
    build.boostDuration = build.disableBoost and 0 or math.max(0, baseBoostDuration + build.boostDurationBonus)
    build.turnSpeed = math.max(0, baseTurnSpeed + build.turnSpeedBonus)
    build.brake = math.max(0, baseBrake + build.brakeBonus)
    build.maxSpeed = Inventory.computeSpeed(build.thrust, build.totalWeight)
    build.boostSpeed = build.disableBoost and 0 or Inventory.computeSpeed(build.boostThrust, build.totalWeight)
    build.acceleration = Inventory.computeAcceleration(build.thrust, build.totalWeight)
    build.boostAcceleration = build.disableBoost and 0 or Inventory.computeAcceleration(build.boostThrust, build.totalWeight)
    build.boostCost = build.disableBoost and 0 or math.floor((baseBoostCost + build.boostCostBase) + 0.5)
    if not build.disableBoost and build.boostCost > 0 then
        build.boostCost = math.max(0, math.floor(build.boostCost + build.boostCostBonus + 0.5))
    end
    build.thrustBatteryCost = math.max(0, baseThrustBatteryCost + build.thrustBatteryCostBonus)
    local boostNetDrain = build.disableBoost and 0 or math.max(0, (build.boostCost or 0) - (build.batteryRecharge or 0))
    local boostPeakRaw = boostNetDrain * (build.boostDuration or 0)
    build.boostPeakBatteryCost = boostPeakRaw > 1e-9 and math.ceil(boostPeakRaw - 1e-9) or 0
    build.maxSingleActionBatteryCost = math.max(build.maxWeaponBatteryCost, build.boostPeakBatteryCost)
    if build.boostPeakBatteryCost > build.maxWeaponBatteryCost then
        build.maxPartBatteryCost = build.boostPeakBatteryCost
        build.maxPartBatteryName = I18n.t("inventory.booster")
    else
        build.maxPartBatteryCost = build.maxWeaponBatteryCost
        build.maxPartBatteryName = build.maxWeaponBatteryName
    end

    if chassis and chassis.applySpecialEffect then
        chassis.applySpecialEffect(build, self)
    end

    wStatus, wRatio, wPct, wWarnLimit, wMaxLimit = Inventory.evaluateWeightStatus(build.totalWeight, build.chassisWeight)
    overloadPenalty, overloadPenaltyPct = Inventory.computeWeightOverloadPenalty(wStatus, wPct)
    overloadExcessPct = (wStatus == "overload" or wStatus == "blocked") and math.max(0, wPct - warnBasePct) or 0
    build.weightStatus = wStatus
    build.weightRatio = wRatio
    build.weightPct = wPct
    build.weightWarnLimit = wWarnLimit
    build.weightMaxLimit = wMaxLimit
    build.overloadExcessPct = overloadExcessPct
    build.overloadPenalty = overloadPenalty
    build.overloadPenaltyPct = overloadPenaltyPct

    return build
end

function Inventory:validateLoadout(feverActive)
    local build = self:computeBuild(feverActive)
    local warnings = {}
    local primaryWeaponCount = self:countByCategory("primary_weapon")
    local secondaryWeaponCount = self:countByCategory("secondary_weapon")
    local weaponCount = primaryWeaponCount + secondaryWeaponCount
    local defenseCount = self:countByCategory("defense")
    local thrusterCount = self:countByCategory("thruster")
    local generatorCount = self:countByCategory("generator")

    if self.chassis and self.chassis.locked then
        warnings[#warnings + 1] = {
            code = "locked_chassis",
            message = I18n.t("inventory.warn.lockedChassis"),
        }
    end
    if primaryWeaponCount < 1 then
        warnings[#warnings + 1] = {
            code = "missing_primary_weapon",
            message = I18n.t("inventory.warn.missingPrimary"),
        }
    end
    if thrusterCount < 1 then
        warnings[#warnings + 1] = {
            code = "missing_thruster",
            message = I18n.t("inventory.warn.missingThruster"),
        }
    end
    if generatorCount < 1 then
        warnings[#warnings + 1] = {
            code = "missing_generator",
            message = I18n.t("inventory.warn.missingGenerator"),
        }
    end
    if thrusterCount >= 1 and (build.maxSpeed or 0) <= 0 then
        warnings[#warnings + 1] = {
            code = "overweight",
            message = I18n.t("inventory.warn.overweight", build.thrust or 0, build.totalWeight or 0),
        }
    end
    if build.weightStatus == "blocked" then
        warnings[#warnings + 1] = {
            code = "weight_overload_blocked",
            message = I18n.t("inventory.warn.overloadBlocked",
                math.floor((build.totalWeight or 0) + 0.5),
                math.floor((build.weightMaxLimit or 0) + 0.5),
                build.overloadExcessPct or 0),
        }
    end

    local usableMaxBat = build.usableMaxBattery ~= nil and build.usableMaxBattery or build.maxBattery
    if (build.maxWeaponBatteryCost or 0) > usableMaxBat then
        warnings[#warnings + 1] = {
            code = "weapon_battery_exceeded",
            message = I18n.t("inventory.warn.weaponBattery",
                build.maxWeaponBatteryName or I18n.t("inventory.weaponFallback"),
                Units.formatEnergy(build.maxWeaponBatteryCost, { decimals = 0 }),
                Units.formatEnergy(usableMaxBat, { decimals = 0 })),
        }
    end
    if not build.disableBoost and (build.boostPeakBatteryCost or 0) > usableMaxBat then
        warnings[#warnings + 1] = {
            code = "boost_battery_exceeded",
            message = I18n.t("inventory.warn.boostBattery",
                build.boostDuration or 0,
                Units.formatEnergy(build.boostPeakBatteryCost, { decimals = 0 }),
                Units.formatEnergy(usableMaxBat, { decimals = 0 })),
        }
    end

    local summary = {
        build = build,
        primaryWeaponCount = primaryWeaponCount,
        secondaryWeaponCount = secondaryWeaponCount,
        weaponCount = weaponCount,
        defenseCount = defenseCount,
        thrusterCount = thrusterCount,
        generatorCount = generatorCount,
        usedSlots = build.usedSlots,
        totalSlots = build.totalSlots,
        totalWeight = build.totalWeight,
        chassisWeight = build.chassisWeight,
        weightStatus = build.weightStatus,
        weightRatio = build.weightRatio,
        weightPct = build.weightPct,
        weightWarnLimit = build.weightWarnLimit,
        weightMaxLimit = build.weightMaxLimit,
        overloadExcessPct = build.overloadExcessPct,
        overloadPenalty = build.overloadPenalty,
        overloadPenaltyPct = build.overloadPenaltyPct,
        maxBattery = build.maxBattery,
        batteryRecharge = build.batteryRecharge,
        shieldRegen = build.shieldRegen,
        shieldRegenBatteryCost = build.shieldRegenBatteryCost,
        shieldRegenDelay = build.shieldRegenDelay,
        boostDuration = build.boostDuration,
        turnSpeed = build.turnSpeed,
        brake = build.brake,
        boostCost = build.boostCost,
        boostPeakBatteryCost = build.boostPeakBatteryCost,
        thrustBatteryCost = build.thrustBatteryCost,
        maxWeaponBatteryCost = build.maxWeaponBatteryCost,
        maxWeaponBatteryName = build.maxWeaponBatteryName,
        maxSingleActionBatteryCost = build.maxSingleActionBatteryCost,
        maxPartBatteryCost = build.maxPartBatteryCost,
        maxPartBatteryName = build.maxPartBatteryName,
    }
    return #warnings == 0, warnings, summary
end

function Inventory:clone()
    local copy = Inventory.new({
        chassisId = self.chassisId,
        metaPoints = self.metaPoints,
    })

    for _, slot in ipairs(self.slots) do
        local mod = slot.module
        if mod then
            local newMod = copy:createModule(mod.defId, { rarity = mod.rarity })
            copy:equipModule(slot.id, newMod)
            for i = 1, (mod.maxSockets or 0) do
                local rig = mod.sockets[i]
                if rig then
                    local newRig = copy:createRig(rig.defId, { rarity = rig.rarity })
                    copy:equipRig(newMod, i, newRig)
                end
            end
        end
    end

    for _, rig in ipairs(self.rigs or {}) do
        copy:addRig(rig.defId, { rarity = rig.rarity })
    end

    return copy
end

-- Create a default valid starter loadout with required modules equipped:
-- primary_weapon_1 = spread turret, thruster_1 = small drift thruster, generator_1 = core generator.
function Inventory.newStarter(opts)
    local inv = Inventory.new({
        chassisId = opts and opts.chassisId or ChassisData.DEFAULT_ID,
        metaPoints = opts and opts.metaPoints or 0,
    })
    if not (inv.chassis and inv.chassis.locked) then
        inv:equipModule("primary_weapon_1", "spread turret")
        inv:equipModule("thruster_1", "small drift thruster")
        inv:equipModule("generator_1", "core generator")
    end
    return inv
end

function Inventory:serializeLoadout()
    local lines = {
        "format=hardpoints_v1",
        "chassis=" .. tostring(self.chassisId or ChassisData.DEFAULT_ID),
    }
    for _, slot in ipairs(self.slots) do
        local mod = slot.module
        if mod then
            lines[#lines + 1] = string.format("slot=%s,%s", slot.id, mod.defId)
        end
    end
    return table.concat(lines, "\n")
end

function Inventory.deserializeLoadout(str)
    if type(str) ~= "string" or str == "" then
        return nil, "empty"
    end
    local formatTag = str:match("format=([%w_%-]+)")
    if formatTag ~= "hardpoints_v1" then
        return nil, "legacy_format"
    end
    local chassisId = str:match("chassis=([%w_%-]+)")
    local chassis = chassisId and ChassisData.byId[chassisId] or nil
    if not chassis or chassis.locked then
        return nil, "invalid_chassis"
    end

    local inv = Inventory.new({ chassisId = chassis.id })
    for line in str:gmatch("[^\r\n]+") do
        local slotId, defId = line:match("^slot=([%w_%-]+),([^,]+)$")
        if slotId and defId then
            if not ModulesData.get(defId) then
                return nil, "unknown_module"
            end
            local ok, reason = inv:equipModule(slotId, defId)
            if not ok then
                return nil, reason or "equip_failed"
            end
        end
    end

    local valid = inv:validateLoadout(false)
    if not valid then
        return nil, "invalid_loadout"
    end
    return inv
end

return Inventory
