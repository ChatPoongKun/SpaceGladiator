-- Chassis-driven Grid Inventory (e.g. 5x3 triangle for Striker MK-I).
-- Pure Lua logic (no LÖVE graphics dependency) so it can be unit-tested cleanly.
-- Handles module & support chip placement, rotation, socket activation,
-- derived build stats, sortie validation, cloning, and loadout serialization.

local ChassisData = require("src.data.chassis_data")
local ModulesData = require("src.data.modules_data")
local ChipsData = require("src.data.chips_data")
local Rarity = require("src.data.rarity")

local Inventory = {}
Inventory.__index = Inventory
Inventory.DEFAULT_ROTATION_UNLOCKED = false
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

local function cellKey(r, c)
    return r .. "," .. c
end

local function canonicalCategory(category)
    if category == "battery" then
        return "generator"
    end
    return category
end

-- Duplicate parts in the same non-generator category add +50% battery usage per
-- extra part on every module in that category (2 -> +50%, 3 -> +100%, 4 -> +150%).
function Inventory.getDuplicateBatteryPenalty(category, count)
    local cat = canonicalCategory(category)
    local n = math.floor(tonumber(count) or 0)
    if cat == "generator" or n <= 1 then
        return 1.0, 0
    end
    local addPct = (n - 1) * 50
    return 1.0 + 0.5 * (n - 1), addPct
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

local function initGridForChassis(self, chassis)
    self.chassisId = chassis.id
    self.chassis = chassis
    self.rows = chassis.grid.rows
    self.cols = chassis.grid.cols
    self.mask = chassis.grid.mask
    self.gridSize = math.max(self.rows, self.cols)
    self.unlocked = {}
    self.cells = {}
    self.placed = {}
    self.placedChips = {}
    self.pendingRewards = {}

    for r = 1, self.rows do
        self.cells[r] = {}
        self.unlocked[r] = {}
        for c = 1, self.cols do
            self.unlocked[r][c] = (self.mask[r] and self.mask[r][c] == 1) or false
        end
    end
end

function Inventory.normalizeRotation(rot)
    if type(rot) == "boolean" then
        return rot and 1 or 0
    end
    local n = math.floor(tonumber(rot) or 0)
    return ((n % 4) + 4) % 4
end

-- Returns rotated 0-indexed cell coordinates {{dr, dc}, ...}, bounding width w,
-- and bounding height h for a module/chip instance or its definition.
-- Preserves cell ordering so index i maps directly to socket i on modules.
function Inventory.getShapeCells(itemOrDef, rotation)
    local def = (itemOrDef and itemOrDef.def) or itemOrDef
    if not def then return {}, 0, 0 end

    local rot
    if rotation ~= nil then
        rot = Inventory.normalizeRotation(rotation)
    elseif itemOrDef.rotation ~= nil then
        rot = Inventory.normalizeRotation(itemOrDef.rotation)
    else
        rot = Inventory.normalizeRotation(itemOrDef.rotated)
    end

    local cells = {}
    if def.shape and #def.shape > 0 then
        for i, coord in ipairs(def.shape) do
            cells[i] = { coord[1], coord[2] }
        end
    else
        local baseW = def.w or 1
        local baseH = def.h or 1
        for dr = 0, baseH - 1 do
            for dc = 0, baseW - 1 do
                cells[#cells + 1] = { dr, dc }
            end
        end
    end

    for _ = 1, rot do
        local maxR = 0
        for _, coord in ipairs(cells) do
            if coord[1] > maxR then maxR = coord[1] end
        end
        for _, coord in ipairs(cells) do
            local nr = coord[2]
            local nc = maxR - coord[1]
            coord[1], coord[2] = nr, nc
        end
        local minR, minC = math.huge, math.huge
        for _, coord in ipairs(cells) do
            if coord[1] < minR then minR = coord[1] end
            if coord[2] < minC then minC = coord[2] end
        end
        for _, coord in ipairs(cells) do
            coord[1] = coord[1] - minR
            coord[2] = coord[2] - minC
        end
    end

    local maxR, maxC = 0, 0
    for _, coord in ipairs(cells) do
        if coord[1] > maxR then maxR = coord[1] end
        if coord[2] > maxC then maxC = coord[2] end
    end
    return cells, maxC + 1, maxR + 1
end

function Inventory.new(opts)
    opts = opts or {}
    local chassis = ChassisData.get(opts.chassisId or ChassisData.DEFAULT_ID)
    local rotationUnlocked
    if opts.rotationUnlocked ~= nil then
        rotationUnlocked = opts.rotationUnlocked == true
    else
        rotationUnlocked = Inventory.DEFAULT_ROTATION_UNLOCKED
    end
    local self = setmetatable({
        nextId = 1,
        metaPoints = opts.metaPoints or 0,
        expandCost = opts.expandCost or 100,
        rotationUnlocked = rotationUnlocked,
    }, Inventory)

    initGridForChassis(self, chassis)

    if opts.unlockedCells then
        for _, coord in ipairs(opts.unlockedCells) do
            local r, c = coord[1], coord[2]
            if self:isValidCell(r, c) then
                self.unlocked[r][c] = true
            end
        end
    end

    return self
end

function Inventory:setChassis(chassisId)
    local chassis = ChassisData.get(chassisId)
    initGridForChassis(self, chassis)
    return chassis
end

function Inventory:isValidCell(r, c)
    if not r or not c or r < 1 or r > self.rows or c < 1 or c > self.cols then
        return false
    end
    return self.mask[r] ~= nil and self.mask[r][c] == 1
end

function Inventory:isUnlocked(r, c)
    if not self:isValidCell(r, c) or not self.unlocked[r] then
        return false
    end
    return self.unlocked[r][c] == true
end

function Inventory:unlockedCellCount()
    local count = 0
    for r = 1, self.rows do
        for c = 1, self.cols do
            if self:isUnlocked(r, c) then count = count + 1 end
        end
    end
    return count
end

function Inventory:maxCellCount()
    local count = 0
    for r = 1, self.rows do
        for c = 1, self.cols do
            if self:isValidCell(r, c) then count = count + 1 end
        end
    end
    return count
end

function Inventory:canUnlockCell(r, c)
    if not self:isValidCell(r, c) then
        return false, "outside_chassis"
    end
    if self:isUnlocked(r, c) then
        return false, "already_unlocked"
    end
    local neighbors = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }
    for _, d in ipairs(neighbors) do
        if self:isUnlocked(r + d[1], c + d[2]) then
            return true
        end
    end
    return false, "not_adjacent"
end

function Inventory:expandableCells()
    local result = {}
    for r = 1, self.rows do
        for c = 1, self.cols do
            if self:canUnlockCell(r, c) then
                result[#result + 1] = { r = r, c = c }
            end
        end
    end
    return result
end

function Inventory:unlockCell(r, c)
    local ok, reason = self:canUnlockCell(r, c)
    if not ok then return false, reason end
    self.unlocked[r][c] = true
    return true
end

function Inventory:createModule(defId, opts)
    local def = ModulesData.get(defId)
    assert(def, "Unknown module id: " .. tostring(defId))
    local _, w, h = Inventory.getShapeCells(def, 0)
    local mod = {
        kind = "module",
        id = self.nextId,
        defId = def.id,
        def = def,
        rarity = Rarity.normalize((opts and opts.rarity) or def.rarity),
        w = w,
        h = h,
        rotation = 0,
        rotated = false,
        row = nil,
        col = nil,
        disabled = false,
        maxSockets = def.maxSockets,
        sockets = {},
    }
    self.nextId = self.nextId + 1
    return mod
end

function Inventory:createChip(chipId, opts)
    local def = ChipsData.get(chipId)
    assert(def, "Unknown chip id: " .. tostring(chipId))
    local _, w, h = Inventory.getShapeCells(def, 0)
    local chip = {
        kind = "chip",
        id = self.nextId,
        defId = def.id,
        def = def,
        rarity = Rarity.normalize((opts and opts.rarity) or def.rarity),
        w = w,
        h = h,
        rotation = 0,
        rotated = false,
        row = nil,
        col = nil,
    }
    self.nextId = self.nextId + 1
    return chip
end

function Inventory:addPendingModule(defId, opts)
    local mod = type(defId) == "table" and defId or self:createModule(defId, opts)
    self.pendingRewards[#self.pendingRewards + 1] = mod
    return mod
end

function Inventory:addPendingChip(chipId, opts)
    local chip = type(chipId) == "table" and chipId or self:createChip(chipId, opts)
    self.pendingRewards[#self.pendingRewards + 1] = chip
    return chip
end

function Inventory:addPendingItem(item)
    if not item then return nil end
    for i = 1, #self.pendingRewards do
        if self.pendingRewards[i] == item then return item end
    end
    self.pendingRewards[#self.pendingRewards + 1] = item
    return item
end

function Inventory:removePendingItem(item)
    return removeFromList(self.pendingRewards, item)
end

function Inventory:pendingCount()
    return #self.pendingRewards
end

function Inventory:discardPendingRewards()
    local discarded = #self.pendingRewards
    self.pendingRewards = {}
    return discarded
end

function Inventory:moduleDimensions(item, rotation)
    local _, w, h = Inventory.getShapeCells(item, rotation)
    return w, h
end

function Inventory:getItemCells(item, row, col, rotation)
    local r0 = row or item.row
    local c0 = col or item.col
    if not r0 or not c0 then return {} end
    local shapeCells = Inventory.getShapeCells(item, rotation)
    local result = {}
    for i, coord in ipairs(shapeCells) do
        result[i] = { r = r0 + coord[1], c = c0 + coord[2] }
    end
    return result
end

function Inventory:getSocketAtGridCell(mod, r, c)
    if not mod or mod.kind ~= "module" or not mod.row or not mod.col then
        return nil
    end
    local shapeCells = Inventory.getShapeCells(mod, mod.rotation)
    for i, coord in ipairs(shapeCells) do
        if mod.row + coord[1] == r and mod.col + coord[2] == c then
            if i <= (mod.maxSockets or 0) then
                return i
            end
        end
    end
    return nil
end

function Inventory:findEquippedChip(chip)
    if not chip then return nil, nil end
    for _, mod in ipairs(self.placed) do
        for i = 1, mod.maxSockets do
            if mod.sockets[i] == chip then
                return mod, i
            end
        end
    end
    return nil, nil
end

function Inventory:canPlace(item, row, col, rotation)
    if not item or not row or not col then return false, "invalid_item" end
    if self.chassis and self.chassis.locked then return false, "locked_chassis" end
    local rot = rotation ~= nil and Inventory.normalizeRotation(rotation) or (item.rotation or 0)
    if not self.rotationUnlocked and rot ~= 0 then
        return false, "rotation_locked"
    end
    local shapeCells = Inventory.getShapeCells(item, rot)
    if #shapeCells == 0 then return false, "invalid_shape" end
    for _, coord in ipairs(shapeCells) do
        local r, c = row + coord[1], col + coord[2]
        if not self:isUnlocked(r, c) then
            return false, "locked_or_out_of_bounds"
        end
        local occupant = self.cells[r][c]
        if occupant and occupant ~= item then
            return false, "occupied"
        end
    end
    return true
end

function Inventory:removeItem(item, toPending)
    if not item or not item.row then return false end
    for r = 1, self.rows do
        for c = 1, self.cols do
            if self.cells[r][c] == item then
                self.cells[r][c] = nil
            end
        end
    end
    item.row, item.col = nil, nil
    if item.kind == "chip" then
        removeFromList(self.placedChips, item)
    else
        removeFromList(self.placed, item)
    end
    if toPending == true then
        self:addPendingItem(item)
    end
    return true
end

function Inventory:removeModule(mod, toPending)
    return self:removeItem(mod, toPending)
end

function Inventory:placeItem(item, row, col, rotation)
    if not item then return false, "invalid_item" end
    local rot = rotation ~= nil and Inventory.normalizeRotation(rotation) or (item.rotation or 0)
    local ok, reason = self:canPlace(item, row, col, rot)
    if not ok then return false, reason end

    if item.row then
        self:removeItem(item, false)
    else
        removeFromList(self.pendingRewards, item)
        if item.kind == "chip" then
            local hostMod, hostIdx = self:findEquippedChip(item)
            if hostMod and hostIdx then
                hostMod.sockets[hostIdx] = nil
            end
        end
    end

    local shapeCells, w, h = Inventory.getShapeCells(item, rot)
    item.rotation = rot
    item.rotated = (rot % 2 == 1)
    item.w, item.h = w, h
    item.row, item.col = row, col
    for _, coord in ipairs(shapeCells) do
        self.cells[row + coord[1]][col + coord[2]] = item
    end
    if item.kind == "chip" then
        self.placedChips[#self.placedChips + 1] = item
    else
        self.placed[#self.placed + 1] = item
    end
    return true
end

function Inventory:placeModule(mod, row, col, rotation)
    return self:placeItem(mod, row, col, rotation)
end

function Inventory:rotateItem(item, steps)
    if not item then return false, "invalid_item" end
    if not self.rotationUnlocked then return false, "rotation_locked" end
    local nextRot = Inventory.normalizeRotation((item.rotation or 0) + (steps or 1))
    if not item.row then
        local _, w, h = Inventory.getShapeCells(item, nextRot)
        item.rotation = nextRot
        item.rotated = (nextRot % 2 == 1)
        item.w, item.h = w, h
        return true
    end
    return self:placeItem(item, item.row, item.col, nextRot)
end

function Inventory:rotateModule(mod, steps)
    return self:rotateItem(mod, steps)
end

function Inventory:equippedSocketCount(mod)
    if not mod then return 0 end
    local count = 0
    for i = 1, (mod.maxSockets or 0) do
        if mod.sockets[i] then count = count + 1 end
    end
    return count
end

function Inventory:equipChip(mod, socketIndex, chip)
    if not mod or not chip then return false, "invalid_args" end
    if socketIndex < 1 or socketIndex > mod.maxSockets then
        return false, "invalid_socket"
    end
    if not ChipsData.isCompatible(chip.def, mod.def) then
        return false, "incompatible_target"
    end
    local previous = mod.sockets[socketIndex]
    if previous == chip then
        return true, nil
    end

    removeFromList(self.pendingRewards, chip)
    if chip.row then
        self:removeItem(chip, false)
    else
        local oldMod, oldIdx = self:findEquippedChip(chip)
        if oldMod and oldIdx then
            oldMod.sockets[oldIdx] = nil
        end
    end

    mod.sockets[socketIndex] = chip
    return true, previous
end

function Inventory:unequipChip(mod, socketIndex)
    if not mod then return nil end
    local chip = mod.sockets[socketIndex]
    if not chip then return nil end
    mod.sockets[socketIndex] = nil
    return chip
end

function Inventory.isWeaponModule(item)
    return item ~= nil and item.kind == "module" and item.def ~= nil and item.def.category == "weapon"
end

function Inventory:countByCategory(category, excludeMod)
    local target = (category == "battery") and "generator" or category
    local count = 0
    for _, mod in ipairs(self.placed) do
        if mod ~= excludeMod and mod.def then
            local cat = (mod.def.category == "battery") and "generator" or mod.def.category
            if cat == target and not (cat == "weapon" and mod.disabled) then
                count = count + 1
            end
        end
    end
    return count
end

function Inventory:activeWeaponCount(excludeMod)
    return self:countByCategory("weapon", excludeMod)
end

function Inventory:totalWeaponCount(excludeItem)
    local count = 0
    for _, mod in ipairs(self.placed) do
        if mod ~= excludeItem and Inventory.isWeaponModule(mod) then
            count = count + 1
        end
    end
    for _, item in ipairs(self.pendingRewards) do
        if item ~= excludeItem and Inventory.isWeaponModule(item) then
            count = count + 1
        end
    end
    return count
end

function Inventory:canDisableWeapon(mod)
    if not Inventory.isWeaponModule(mod) or not mod.row then
        return false, "not_placed_weapon"
    end
    if mod.disabled then
        return true
    end
    if self:activeWeaponCount(mod) < 1 then
        return false, "last_active_weapon"
    end
    return true
end

function Inventory:toggleWeaponEnabled(mod)
    if not Inventory.isWeaponModule(mod) or not mod.row then
        return false, "not_placed_weapon"
    end
    if mod.disabled then
        mod.disabled = false
        return true, true
    end
    local ok, reason = self:canDisableWeapon(mod)
    if not ok then
        return false, reason
    end
    mod.disabled = true
    return true, false
end

function Inventory:canDiscardItem(item)
    if not item then return false, "invalid_item" end
    if Inventory.isWeaponModule(item) and not item.disabled and item.row then
        if self:activeWeaponCount(item) < 1 then
            return false, "last_active_weapon"
        end
    end
    return true
end

function Inventory:discardItem(item)
    local ok, reason = self:canDiscardItem(item)
    if not ok then return false, reason end
    if item.row then
        self:removeItem(item, false)
    else
        self:removePendingItem(item)
    end
    return true
end

function Inventory:getActiveChips(mod)
    local result = {}
    if not mod then return result end
    for i = 1, (mod.maxSockets or 0) do
        if mod.sockets[i] then
            result[#result + 1] = mod.sockets[i]
        end
    end
    return result
end

function Inventory:getPartPeakBatteryCost(mod, feverActive)
    if not mod or not mod.def then return 0 end
    local def = mod.def
    local fireCost = def.baseBatteryCost or 0
    local activationCost = (def.stats and def.stats.boostCost) or 0

    local activeChips = self:getActiveChips(mod)
    local nonFeverBatteryMult = 1.0
    local chipFireAdd = 0
    local boostCostAdd = 0
    local triggerCost = 0
    for _, chip in ipairs(activeChips) do
        local m = chip.def and chip.def.modifiers
        if m then
            if m.nonFeverBatteryMult and not feverActive then
                nonFeverBatteryMult = nonFeverBatteryMult * m.nonFeverBatteryMult
            end
            if m.batteryCost then
                chipFireAdd = chipFireAdd + m.batteryCost
            end
            if m.boostCostAdd then
                boostCostAdd = boostCostAdd + m.boostCostAdd
            end
            if m.hitTriggerBattery then
                triggerCost = math.max(triggerCost, m.hitTriggerBattery)
            end
        end
    end

    if def.weaponIndex and chipFireAdd > 0 then
        fireCost = fireCost + math.floor(chipFireAdd * nonFeverBatteryMult + 0.5)
    end
    if activationCost > 0 then
        local rate = activationCost + boostCostAdd
        local dur = (def.stats and def.stats.boostDuration) or 0
        local raw = rate * dur
        activationCost = raw > 1e-9 and math.ceil(raw - 1e-9) or 0
    end
    return math.max(fireCost, activationCost, triggerCost)
end

local function newWeaponConfig(def, mod, overloadPenalty)
    local function pen(key, val)
        if def and val ~= nil then
            return ModulesData.applyOverloadPenalty(def, key, val, overloadPenalty)
        end
        return val
    end
    return {
        moduleId = mod and mod.id or nil,
        defId = def and def.id or nil,
        name = def and def.name or nil,
        weaponIndex = def and def.weaponIndex or nil,
        fireMode = def and def.fireMode or nil,
        projectileStyle = def and def.projectileStyle or nil,
        impactStyle = def and def.impactStyle or nil,
        fireSfx = def and def.fireSfx or nil,
        impactSfx = def and def.impactSfx or nil,
        fireInterval = def and pen("fireInterval", def.fireInterval) or nil,
        beamDuration = def and pen("beamDuration", def.beamDuration) or nil,
        beamTickInterval = def and pen("beamTickInterval", def.beamTickInterval) or nil,
        damage = def and pen("damage", def.damage) or nil,
        shotCount = def and pen("shotCount", def.shotCount) or nil,
        burstCount = def and pen("burstCount", def.burstCount) or nil,
        burstInterval = def and def.burstInterval or nil,
        ejectAnglesDeg = def and def.ejectAnglesDeg or nil,
        ejectBend = def and def.ejectBend or nil,
        spreadDeg = def and def.spreadDeg or nil,
        angleInaccuracy = def and def.angleInaccuracy or nil,
        targetScatterRadius = def and def.targetScatterRadius or nil,
        projectileSpeed = def and pen("projectileSpeed", def.projectileSpeed) or nil,
        projectileRange = def and pen("projectileRange", def.projectileRange) or nil,
        blastRadius = def and pen("blastRadius", def.blastRadius) or nil,
        installed = mod ~= nil,
        extraCount = 0,
        extraSpreadDeg = 0,
        extraBurst = 0,
        damageMult = 1.0,
        cooldownMult = 1.0,
        manualCooldownMult = 1.0,
        batteryCost = (def and ModulesData.applyOverloadPenalty(def, "baseBatteryCost", def.baseBatteryCost or 0, overloadPenalty)) or 0,
        bounces = 0,
        homing = false,
        homingTurnRate = 0,
        areaMult = 1.0,
        triggerOnDodge = false,
        autoBatteryZero = false,
        triggerOnWrap = false,
        wrapTriggerCooldown = 1.5,
        triggerOnHit = false,
        hitTriggerBattery = 0,
        radialCount = 0,
    }
end

local function applyWeaponChipModifiers(targetCfg, m, chipScale)
    if m.extraCount then
        targetCfg.extraCount = targetCfg.extraCount + math.floor(m.extraCount * chipScale + 0.5)
    end
    if m.extraSpreadDeg then
        targetCfg.extraSpreadDeg = targetCfg.extraSpreadDeg + m.extraSpreadDeg
    end
    if m.extraBurst then
        targetCfg.extraBurst = targetCfg.extraBurst + math.floor(m.extraBurst * chipScale + 0.5)
    end
    if m.damageMult then
        targetCfg.damageMult = targetCfg.damageMult * m.damageMult
    end
    if m.cooldownMult then
        targetCfg.cooldownMult = targetCfg.cooldownMult * m.cooldownMult
    end
    if m.manualCooldownMult then
        targetCfg.manualCooldownMult = targetCfg.manualCooldownMult * m.manualCooldownMult
    end
    if m.bounces then
        targetCfg.bounces = targetCfg.bounces + math.floor(m.bounces * chipScale + 0.5)
    end
    if m.homing then
        targetCfg.homing = true
        targetCfg.homingTurnRate = math.max(targetCfg.homingTurnRate, (m.homingTurnRate or 4.0) * chipScale)
    end
    if m.areaMult then
        local bonus = (m.areaMult - 1.0) * chipScale
        targetCfg.areaMult = targetCfg.areaMult * (1.0 + bonus)
    end
    if m.triggerOnDodge then
        targetCfg.triggerOnDodge = true
        if m.autoBatteryZero then targetCfg.autoBatteryZero = true end
    end
    if m.triggerOnWrap then
        targetCfg.triggerOnWrap = true
        targetCfg.wrapTriggerCooldown = math.min(targetCfg.wrapTriggerCooldown, m.wrapTriggerCooldown or 1.5)
    end
    if m.triggerOnHit then
        targetCfg.triggerOnHit = true
        targetCfg.hitTriggerBattery = math.max(targetCfg.hitTriggerBattery, m.hitTriggerBattery or 150)
        targetCfg.radialCount = math.max(targetCfg.radialCount, math.floor((m.radialCount or 6) * chipScale + 0.5))
    end
end

-- Theoretical sustained DPS of one weapon config against a single target,
-- assuming unlimited battery. Spread pellets (shotCount + extraCount) fan out,
-- so only one per volley is counted as hitting the target. Mirrors Turret:fire:
-- 1 hit per volley x burst count x beam ticks, damage x damageMult,
-- cadence = fireInterval x cooldownMult x manualCooldownMult (min 0.02s).
-- Excludes bounces, AoE multi-hits and trigger chips (dodge/wrap/hit).
function Inventory.computeWeaponDps(cfg)
    if not cfg then return 0 end
    local def = cfg.weaponIndex and ModulesData.getByWeaponIndex(cfg.weaponIndex) or nil
    local function pick(key, fallback)
        if cfg[key] ~= nil then return cfg[key] end
        if def and def[key] ~= nil then return def[key] end
        return fallback
    end
    local interval = pick("fireInterval", 0)
    if interval <= 0 then return 0 end
    interval = math.max(0.02, interval * (cfg.cooldownMult or 1) * (cfg.manualCooldownMult or 1))
    local damage = math.max(0.1, pick("damage", 0) * (cfg.damageMult or 1))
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
        total = total + Inventory.computeWeaponDps(cfg)
    end
    return total
end

-- Compute full derived ship + weapon build from the selected chassis, all
-- currently placed modules, and their equipped support chips.
function Inventory:computeBuild(feverActive)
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
    local baseWrapBonusSpeed = base.wrapBonusSpeed or 0
    local baseBrake = base.brake or 0

    local build = {
        fromChassis = true,
        chassisId = chassis and chassis.id or self.chassisId,
        chassis = chassis,
        specialEffect = chassis and chassis.specialEffect or nil,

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
        wrapBonusSpeed = baseWrapBonusSpeed,
        turnSpeed = base.turnSpeed or 4.5,
        brake = baseBrake,

        -- Additive bonus view (module contribution over chassis base)
        maxShieldBonus = 0,
        shieldRegenBonus = 0,
        shieldRegenBatteryCostBonus = 0,
        shieldRegenDelayMult = 1.0,
        maxArmorBonus = 0,
        maxBatteryBonus = 0,
        batteryRechargeBonus = 0,
        batteryRechargeMult = 1.0,
        thrustBonus = 0,
        boostThrustBonus = 0,
        boostDurationBonus = 0,
        boostCostBase = 0,
        boostCostBonus = 0,
        thrustBatteryCostBonus = 0,
        wrapBonusSpeedAdd = 0,
        wrapSpeedMult = 1.0,
        wrapInvulnDuration = 0,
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
        weapons = {},
        weaponModules = {},
    }

    for w = 1, 3 do
        local cfg = newWeaponConfig(nil, nil)
        cfg.weaponIndex = w
        build.weapons[w] = cfg
    end

    local categoryCounts = {}
    local categoryHasBatteryUsage = {
        weapon = true,
        thruster = true,
    }
    for _, mod in ipairs(self.placed) do
        local def = mod.def
        if def then
            build.moduleWeight = build.moduleWeight + (def.weight or (def.stats and def.stats.weight) or 0)
        end
        local isDisabledWeapon = Inventory.isWeaponModule(mod) and mod.disabled == true
        if not isDisabledWeapon and def and def.category then
            local cat = canonicalCategory(def.category)
            categoryCounts[cat] = (categoryCounts[cat] or 0) + 1
            local s = def.stats
            if (def.baseBatteryCost or 0) > 0
                or (s and ((s.boostCost or 0) > 0 or (s.thrustBatteryCost or 0) > 0 or (s.shieldRegenBatteryCost or 0) > 0)) then
                categoryHasBatteryUsage[cat] = true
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

    build.categoryCounts = categoryCounts
    build.categoryPenalties = {}
    build.duplicateCautions = {}

    local function eff(def, key, val)
        return ModulesData.applyOverloadPenalty(def, key, val, overloadPenalty)
    end

    for _, mod in ipairs(self.placed) do
        local def = mod.def
        local isDisabledWeapon = Inventory.isWeaponModule(mod) and mod.disabled == true
        if not isDisabledWeapon and def then
            local cat = canonicalCategory(def.category)
            local catMult = Inventory.getDuplicateBatteryPenalty(cat, categoryCounts[cat])
            local _, catAddPct = Inventory.getDuplicateBatteryPenalty(cat, categoryCounts[cat])

            local stats = def.stats
            if stats then
                build.maxShieldBonus = build.maxShieldBonus + (eff(def, "maxShield", stats.maxShield) or 0)
                build.shieldRegenBonus = build.shieldRegenBonus + (eff(def, "shieldRegen", stats.shieldRegen) or 0)
                build.shieldRegenBatteryCostBonus = build.shieldRegenBatteryCostBonus + (eff(def, "shieldRegenBatteryCost", stats.shieldRegenBatteryCost) or 0) * catMult
                if stats.shieldRegenDelayMod and stats.shieldRegenDelayMod ~= 0 then
                    local effDelayMod = eff(def, "shieldRegenDelayMod", stats.shieldRegenDelayMod)
                    build.shieldRegenDelayMult = Inventory.applyShieldRegenDelayMod(build.shieldRegenDelayMult, effDelayMod)
                end
                build.maxArmorBonus = build.maxArmorBonus + (eff(def, "maxArmor", stats.maxArmor) or 0)
                build.maxBatteryBonus = build.maxBatteryBonus + (eff(def, "maxBattery", stats.maxBattery) or 0)
                build.batteryRechargeBonus = build.batteryRechargeBonus + (eff(def, "batteryRecharge", stats.batteryRecharge) or 0)
                build.thrustBonus = build.thrustBonus + (eff(def, "thrust", stats.thrust) or 0)
                build.boostThrustBonus = build.boostThrustBonus + (eff(def, "boostThrust", stats.boostThrust) or 0)
                build.boostDurationBonus = build.boostDurationBonus + (eff(def, "boostDuration", stats.boostDuration) or 0)
                build.boostCostBase = build.boostCostBase + (eff(def, "boostCost", stats.boostCost) or 0) * catMult
                build.thrustBatteryCostBonus = build.thrustBatteryCostBonus + (eff(def, "thrustBatteryCost", stats.thrustBatteryCost) or 0) * catMult
                build.wrapBonusSpeedAdd = build.wrapBonusSpeedAdd + (eff(def, "wrapBonusSpeed", stats.wrapBonusSpeed) or 0)
                build.brakeBonus = build.brakeBonus + (eff(def, "brake", stats.brake) or 0)
            end

            local activeChips = self:getActiveChips(mod)
            local chipScale = 1.0
            local nonFeverBatteryMult = 1.0
            for _, chip in ipairs(activeChips) do
                local m = chip.def.modifiers
                if m.feverChipMult and feverActive then
                    chipScale = chipScale * m.feverChipMult
                end
                if m.nonFeverBatteryMult and not feverActive then
                    nonFeverBatteryMult = nonFeverBatteryMult * m.nonFeverBatteryMult
                end
            end

            local wCfg = def.weaponIndex and build.weapons[def.weaponIndex] or nil
            local mCfg = nil
            if wCfg then
                mCfg = newWeaponConfig(def, mod, overloadPenalty)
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
                build.weaponModules[#build.weaponModules + 1] = mCfg
            end

            local moduleBatteryAdd = 0
            for _, chip in ipairs(activeChips) do
                local m = chip.def.modifiers
                if m.noShield then build.noShield = true end
                if m.scoreMult then
                    local bonus = (m.scoreMult - 1.0) * chipScale
                    build.scoreMultiplier = build.scoreMultiplier * (1.0 + bonus)
                end
                if m.onDodgeBattery then
                    build.onDodgeBattery = build.onDodgeBattery + math.floor(m.onDodgeBattery * chipScale + 0.5)
                end
                if m.rechargeMult then
                    build.batteryRechargeMult = build.batteryRechargeMult * m.rechargeMult
                end
                if m.shockwaveOnHit then
                    build.shockwaveOnHit = true
                    build.shockwaveRadius = math.max(build.shockwaveRadius, (m.shockwaveRadius or 180) * chipScale)
                    build.shockwaveCooldown = math.min(build.shockwaveCooldown, m.shockwaveCooldown or 4.0)
                end
                if m.wrapSpeedMult then
                    local bonus = (m.wrapSpeedMult - 1.0) * chipScale
                    build.wrapSpeedMult = build.wrapSpeedMult * (1.0 + bonus)
                end
                if m.wrapInvuln then
                    build.wrapInvulnDuration = math.max(build.wrapInvulnDuration, m.wrapInvuln * chipScale)
                end
                if m.boostCostAdd then
                    categoryHasBatteryUsage[cat] = true
                    build.boostCostBonus = build.boostCostBonus + m.boostCostAdd * catMult
                end
                if m.shieldRegenDelayMod and m.shieldRegenDelayMod ~= 0 then
                    build.shieldRegenDelayMult = Inventory.applyShieldRegenDelayMod(build.shieldRegenDelayMult, m.shieldRegenDelayMod * chipScale)
                end

                if wCfg and mCfg then
                    applyWeaponChipModifiers(wCfg, m, chipScale)
                    applyWeaponChipModifiers(mCfg, m, chipScale)
                    if m.batteryCost then
                        moduleBatteryAdd = moduleBatteryAdd + m.batteryCost
                    end
                end
            end

            if wCfg and mCfg then
                local scaledBatteryAdd = moduleBatteryAdd > 0
                    and math.floor(moduleBatteryAdd * nonFeverBatteryMult + 0.5)
                    or 0
                local baseWeaponCost = eff(def, "baseBatteryCost", def.baseBatteryCost or 0)
                local rawWeaponCost = baseWeaponCost + scaledBatteryAdd
                mCfg.baseBatteryCostBeforePenalty = rawWeaponCost
                mCfg.batteryPenaltyPct = catAddPct
                mCfg.batteryCost = math.floor(rawWeaponCost * catMult + 0.5)
                if mCfg.triggerOnHit and (mCfg.hitTriggerBattery or 0) > 0 then
                    mCfg.hitTriggerBattery = math.floor(mCfg.hitTriggerBattery * catMult + 0.5)
                    wCfg.hitTriggerBattery = math.max(wCfg.hitTriggerBattery or 0, mCfg.hitTriggerBattery)
                end
                wCfg.batteryCost = wCfg.batteryCost + mCfg.batteryCost
            end

            if mCfg then
                local shotCost = math.max(mCfg.batteryCost or 0, mCfg.triggerOnHit and (mCfg.hitTriggerBattery or 0) or 0)
                if shotCost > build.maxWeaponBatteryCost then
                    build.maxWeaponBatteryCost = shotCost
                    build.maxWeaponBatteryName = def.name
                end
            end
        end
    end

    for _, catDef in ipairs(ModulesData.categories) do
        local cat = canonicalCategory(catDef.id)
        local count = categoryCounts[cat] or 0
        if cat ~= "generator" and count >= 2 and categoryHasBatteryUsage[cat] then
            local mult, addPct = Inventory.getDuplicateBatteryPenalty(cat, count)
            local label = ModulesData.getCategoryLabel(cat)
            build.categoryPenalties[cat] = {
                category = cat,
                label = label,
                count = count,
                addPct = addPct,
                mult = mult,
            }
            build.duplicateCautions[#build.duplicateCautions + 1] = {
                code = "duplicate_category_" .. cat,
                category = cat,
                label = label,
                count = count,
                addPct = addPct,
                mult = mult,
                message = string.format("%s %d개 장착: 각 모듈 배터리 사용량 +%d%%", label, count, addPct),
            }
        end
    end

    build.maxShield = build.noShield and 0 or (baseShield + build.maxShieldBonus)
    build.shieldRegen = build.noShield and 0 or (baseShieldRegen + build.shieldRegenBonus)
    build.shieldRegenBatteryCost = build.noShield and 0 or (baseShieldRegenBatteryCost + build.shieldRegenBatteryCostBonus)
    build.shieldRegenDelay = baseShieldRegenDelay * build.shieldRegenDelayMult
    build.maxArmor = baseArmor + build.maxArmorBonus
    build.maxBattery = baseBattery + build.maxBatteryBonus
    build.batteryRecharge = (baseRecharge + build.batteryRechargeBonus) * build.batteryRechargeMult
    build.totalWeight = baseWeight + build.moduleWeight
    local wStatus, wRatio, wPct, wWarnLimit, wMaxLimit = Inventory.evaluateWeightStatus(build.totalWeight, baseWeight)
    build.weightStatus = wStatus
    build.weightRatio = wRatio
    build.weightPct = wPct
    build.weightWarnLimit = wWarnLimit
    build.weightMaxLimit = wMaxLimit
    build.thrust = baseThrust + build.thrustBonus
    build.boostThrust = baseBoostThrust + build.boostThrustBonus
    build.boostDuration = math.max(0, baseBoostDuration + build.boostDurationBonus)
    build.brake = math.max(0, baseBrake + build.brakeBonus)
    build.maxSpeed = Inventory.computeSpeed(build.thrust, build.totalWeight)
    build.boostSpeed = Inventory.computeSpeed(build.boostThrust, build.totalWeight)
    build.acceleration = Inventory.computeAcceleration(build.thrust, build.totalWeight)
    build.boostAcceleration = Inventory.computeAcceleration(build.boostThrust, build.totalWeight)
    build.boostCost = math.floor((baseBoostCost + build.boostCostBase) + 0.5)
    if build.boostCost > 0 then
        build.boostCost = math.max(0, math.floor(build.boostCost + build.boostCostBonus + 0.5))
    end
    build.thrustBatteryCost = baseThrustBatteryCost + build.thrustBatteryCostBonus
    build.wrapBonusSpeed = (baseWrapBonusSpeed + build.wrapBonusSpeedAdd) * build.wrapSpeedMult
    local boostNetDrain = math.max(0, (build.boostCost or 0) - (build.batteryRecharge or 0))
    local boostPeakRaw = boostNetDrain * (build.boostDuration or 0)
    build.boostPeakBatteryCost = boostPeakRaw > 1e-9 and math.ceil(boostPeakRaw - 1e-9) or 0
    build.maxSingleActionBatteryCost = math.max(build.maxWeaponBatteryCost, build.boostPeakBatteryCost)
    if build.boostPeakBatteryCost > build.maxWeaponBatteryCost then
        build.maxPartBatteryCost = build.boostPeakBatteryCost
        build.maxPartBatteryName = "부스터"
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
    local weaponCount = self:countByCategory("weapon")
    local thrusterCount = self:countByCategory("thruster")
    local generatorCount = self:countByCategory("generator")

    if self.chassis and self.chassis.locked then
        warnings[#warnings + 1] = {
            code = "locked_chassis",
            message = "해금되지 않은 섀시입니다.",
        }
    end
    if weaponCount < 1 then
        warnings[#warnings + 1] = {
            code = "missing_weapon",
            message = "무기 모듈을 최소 1개 이상 장착해야 합니다.",
        }
    end
    if thrusterCount < 1 then
        warnings[#warnings + 1] = {
            code = "missing_thruster",
            message = "추진기 모듈을 최소 1개 이상 장착해야 합니다.",
        }
    end
    if generatorCount < 1 then
        warnings[#warnings + 1] = {
            code = "missing_generator",
            message = "제너레이터 모듈을 최소 1개 이상 장착해야 합니다.",
        }
    end
    if thrusterCount >= 1 and (build.maxSpeed or 0) <= 0 then
        warnings[#warnings + 1] = {
            code = "overweight",
            message = string.format("추진력(%d)이 부족하여 이동할 수 없습니다. (총 무게: %d)",
                build.thrust or 0, build.totalWeight or 0),
        }
    end
    if build.weightStatus == "blocked" then
        warnings[#warnings + 1] = {
            code = "weight_overload_blocked",
            message = string.format("과적으로 인해 출격할 수 없습니다. (총 무게 %dt / 한계 %dt, 과적 %d%%)",
                math.floor((build.totalWeight or 0) + 0.5),
                math.floor((build.weightMaxLimit or 0) + 0.5),
                build.overloadExcessPct or 0),
        }
    end

    if (build.maxWeaponBatteryCost or 0) > build.maxBattery then
        warnings[#warnings + 1] = {
            code = "weapon_battery_exceeded",
            message = string.format("%s의 1회 발사 배터리(%d)가 배터리 총량(%d)을 초과했습니다.",
                build.maxWeaponBatteryName or "무기", build.maxWeaponBatteryCost, build.maxBattery),
        }
    end
    if (build.boostPeakBatteryCost or 0) > build.maxBattery then
        warnings[#warnings + 1] = {
            code = "boost_battery_exceeded",
            message = string.format("부스터 최대 지속(%.2fs) 필요 배터리(%d)가 배터리 총량(%d)을 초과했습니다.",
                build.boostDuration or 0, build.boostPeakBatteryCost, build.maxBattery),
        }
    end

    local summary = {
        build = build,
        weaponCount = weaponCount,
        thrusterCount = thrusterCount,
        generatorCount = generatorCount,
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
        brake = build.brake,
        boostCost = build.boostCost,
        boostPeakBatteryCost = build.boostPeakBatteryCost,
        thrustBatteryCost = build.thrustBatteryCost,
        maxWeaponBatteryCost = build.maxWeaponBatteryCost,
        maxWeaponBatteryName = build.maxWeaponBatteryName,
        maxSingleActionBatteryCost = build.maxSingleActionBatteryCost,
        maxPartBatteryCost = build.maxPartBatteryCost,
        maxPartBatteryName = build.maxPartBatteryName,
        cautions = build.duplicateCautions or {},
        categoryPenalties = build.categoryPenalties or {},
    }
    return #warnings == 0, warnings, summary
end

function Inventory:clone()
    local copy = Inventory.new({
        chassisId = self.chassisId,
        rotationUnlocked = self.rotationUnlocked,
    })
    for r = 1, self.rows do
        for c = 1, self.cols do
            copy.unlocked[r][c] = self.unlocked[r][c] == true
        end
    end

    for _, mod in ipairs(self.placed) do
        local newMod = copy:createModule(mod.defId, { rarity = mod.rarity })
        newMod.disabled = mod.disabled == true
        copy:placeItem(newMod, mod.row, mod.col, mod.rotation)
        for i = 1, (mod.maxSockets or 0) do
            local chip = mod.sockets[i]
            if chip then
                local newChip = copy:createChip(chip.defId, { rarity = chip.rarity })
                copy:equipChip(newMod, i, newChip)
            end
        end
    end

    for _, chip in ipairs(self.placedChips) do
        local newChip = copy:createChip(chip.defId, { rarity = chip.rarity })
        copy:placeItem(newChip, chip.row, chip.col, chip.rotation)
    end

    for _, item in ipairs(self.pendingRewards) do
        if item.kind == "chip" then
            copy:addPendingChip(item.defId, { rarity = item.rarity })
        else
            copy:addPendingModule(item.defId, { rarity = item.rarity })
        end
    end

    return copy
end

-- Create a default valid starter loadout on the Striker MK-I 5x3 triangle grid:
-- projectile (1x2) at (1,3), battery/generator (1x2) at (2,2), thruster (1x1) at (3,3).
function Inventory.newStarter(opts)
    local inv = Inventory.new({
        chassisId = opts and opts.chassisId or ChassisData.DEFAULT_ID,
        metaPoints = opts and opts.metaPoints or 0,
        expandCost = opts and opts.expandCost or 100,
    })
    if not (inv.chassis and inv.chassis.locked) then
        local proj = inv:createModule("spread turret")
        inv:placeModule(proj, 1, 3, 0)
        local gen = inv:createModule("core generator")
        inv:placeModule(gen, 2, 2, 0)
        local thr = inv:createModule("small drift thruster")
        inv:placeModule(thr, 3, 3, 0)
    end
    return inv
end

function Inventory:serializeLoadout()
    local lines = {
        "chassis=" .. tostring(self.chassisId or ChassisData.DEFAULT_ID),
    }
    for idx, mod in ipairs(self.placed) do
        lines[#lines + 1] = string.format("mod=%s,%d,%d,%d,%d",
            mod.defId, mod.row or 1, mod.col or 1, mod.rotation or 0, mod.disabled and 1 or 0)
        for s = 1, (mod.maxSockets or 0) do
            local chip = mod.sockets[s]
            if chip then
                lines[#lines + 1] = string.format("chip=%d,%d,%s", idx, s, chip.defId)
            end
        end
    end
    for _, chip in ipairs(self.placedChips) do
        lines[#lines + 1] = string.format("gridchip=%s,%d,%d,%d",
            chip.defId, chip.row or 1, chip.col or 1, chip.rotation or 0)
    end
    return table.concat(lines, "\n")
end

function Inventory.deserializeLoadout(str)
    if type(str) ~= "string" or str == "" then
        return nil, "empty"
    end
    local chassisId = str:match("chassis=([%w_%-]+)")
    local chassis = chassisId and ChassisData.byId[chassisId] or nil
    if not chassis or chassis.locked then
        return nil, "invalid_chassis"
    end

    local inv = Inventory.new({ chassisId = chassis.id })
    local placedMods = {}

    for line in str:gmatch("[^\r\n]+") do
        local defId, rStr, cStr, rotStr, disStr = line:match("^mod=([^,]+),(%d+),(%d+),(%d+),(%d+)$")
        if defId then
            if not ModulesData.get(defId) then return nil, "unknown_module" end
            local mod = inv:createModule(defId)
            mod.disabled = (tonumber(disStr) == 1)
            local ok, reason = inv:placeItem(mod, tonumber(rStr), tonumber(cStr), tonumber(rotStr))
            if not ok then return nil, reason or "place_failed" end
            placedMods[#placedMods + 1] = mod
        else
            local modIdxStr, sockStr, chipId = line:match("^chip=(%d+),(%d+),([%w_%-]+)$")
            if modIdxStr then
                local host = placedMods[tonumber(modIdxStr)]
                if not host or not ChipsData.get(chipId) then return nil, "invalid_chip" end
                local chip = inv:createChip(chipId)
                local ok, reason = inv:equipChip(host, tonumber(sockStr), chip)
                if not ok then return nil, reason or "equip_failed" end
            else
                local gChipId, grStr, gcStr, gRotStr = line:match("^gridchip=([%w_%-]+),(%d+),(%d+),(%d+)$")
                if gChipId then
                    if not ChipsData.get(gChipId) then return nil, "unknown_chip" end
                    local chip = inv:createChip(gChipId)
                    local ok, reason = inv:placeItem(chip, tonumber(grStr), tonumber(gcStr), tonumber(gRotStr))
                    if not ok then return nil, reason or "chip_place_failed" end
                end
            end
        end
    end

    local valid = inv:validateLoadout(false)
    if not valid then
        return nil, "invalid_loadout"
    end
    return inv
end

function Inventory:serializeUnlockedCells()
    local parts = {}
    for r = 1, self.rows do
        for c = 1, self.cols do
            if self:isUnlocked(r, c) then
                parts[#parts + 1] = cellKey(r, c)
            end
        end
    end
    return table.concat(parts, ";")
end

function Inventory:loadUnlockedCells(str)
    if not str or str == "" then return end
    for rStr, cStr in string.gmatch(str, "(%d+),(%d+)") do
        local r, c = tonumber(rStr), tonumber(cStr)
        if r and c and self:isValidCell(r, c) then
            self.unlocked[r][c] = true
        end
    end
end

return Inventory
