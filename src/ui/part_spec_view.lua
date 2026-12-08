-- Shared Part/Rig Spec builder & renderer used by both ArmoryUI and TechTreeUI.
-- Keeps module/rig stat formatting, tag pills, and visual iconography in a single source of truth.

local I18n = require("src.core.i18n")
local Units = require("src.core.units")
local ModulesData = require("src.data.modules_data")
local RigsData = require("src.data.rigs_data")
local Rarity = require("src.data.rarity")
local Theme = require("src.ui.theme")

local PartSpecView = {}

local P = Theme.menuPalette
local imageCache = {}

--------------------------------------------------------------------------------
-- 1. Formatting & Low-level Drawing Helpers
--------------------------------------------------------------------------------

function PartSpecView.formatNum(val, decimals)
    local n = tonumber(val) or 0
    if math.abs(n) < 1e-6 then n = 0 end
    if decimals and decimals > 0 then
        return string.format("%." .. decimals .. "f", n)
    end
    if math.abs(n - math.floor(n + 0.5)) < 1e-6 then
        return tostring(math.floor(n + 0.5))
    end
    return string.format("%.1f", n)
end

function PartSpecView.formatCompactFloat(val)
    local n = tonumber(val) or 0
    if math.abs(n) < 1e-6 then return "0" end
    if math.abs(n - math.floor(n + 0.5)) < 1e-4 then
        return tostring(math.floor(n + 0.5))
    end
    if math.abs(n * 10 - math.floor(n * 10 + 0.5)) < 1e-3 then
        return string.format("%.1f", n)
    end
    return string.format("%.2f", n)
end

function PartSpecView.findEffectByType(def, effectType)
    local effs = def and def.effects
    if type(effs) ~= "table" then return nil end
    if effs[effectType] then
        return effs[effectType]
    end
    for _, effDef in ipairs(effs) do
        if type(effDef) == "table" and effDef.type == effectType then
            return effDef
        end
    end
    return nil
end

function PartSpecView.getDefImage(def)
    if not (love and love.graphics and def and def.image) then
        return nil
    end
    local path = def.image
    local cached = imageCache[path]
    if cached ~= nil then
        return cached or nil
    end
    local ok, img = pcall(love.graphics.newImage, path)
    if ok and img then
        img:setFilter("linear", "linear")
        imageCache[path] = img
        return img
    end
    imageCache[path] = false
    return nil
end

function PartSpecView.drawDiamond(cx, cy, r)
    love.graphics.polygon("fill", cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
end

function PartSpecView.drawHollowDiamond(cx, cy, r)
    love.graphics.polygon("line", cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
end

function PartSpecView.drawSocketDiamonds(startX, cy, count, col, alpha, spacing, radius)
    local g = love.graphics
    local step = spacing or 9
    local r = radius or 2.8
    local a = alpha or 0.90
    g.setLineWidth(1.1)
    for i = 1, (count or 0) do
        local sx = startX + (i - 1) * step
        g.setColor(0.03, 0.07, 0.12, 0.85 * a)
        PartSpecView.drawDiamond(sx, cy, r)
        g.setColor(col[1], col[2], col[3], a)
        PartSpecView.drawHollowDiamond(sx, cy, r)
    end
end

function PartSpecView.drawModuleArtOrFallback(g, def, cx, cy, boxSize, zoomBoost, rc)
    local img = PartSpecView.getDefImage(def)
    if img then
        local iw, ih = img:getDimensions()
        local sc = math.min((boxSize - 6) / iw, (boxSize - 6) / ih) * (zoomBoost or 1)
        g.setColor(1, 1, 1, 0.98)
        g.draw(img, cx, cy, 0, sc, sc, iw * 0.5, ih * 0.5)
        return
    end
    local r = math.max(5, boxSize * 0.28) * (zoomBoost or 1)
    local col = rc or P.iceBright
    g.setColor(col[1], col[2], col[3], 0.20)
    local cat = def and def.category or ""
    if cat == "primary_weapon" then
        g.polygon("fill", cx, cy - r, cx + r * 0.8, cy + r * 0.75, cx - r * 0.8, cy + r * 0.75)
        g.setColor(col[1], col[2], col[3], 0.88)
        g.polygon("line", cx, cy - r, cx + r * 0.8, cy + r * 0.75, cx - r * 0.8, cy + r * 0.75)
    elseif cat == "secondary_weapon" then
        g.polygon("fill", cx, cy - r, cx + r * 0.95, cy, cx, cy + r, cx - r * 0.95, cy)
        g.setColor(col[1], col[2], col[3], 0.88)
        g.polygon("line", cx, cy - r, cx + r * 0.95, cy, cx, cy + r, cx - r * 0.95, cy)
    elseif cat == "defense" then
        local h = r * 0.866
        g.polygon("fill", cx - r * 0.5, cy - h, cx + r * 0.5, cy - h, cx + r, cy, cx + r * 0.5, cy + h, cx - r * 0.5, cy + h, cx - r, cy)
        g.setColor(col[1], col[2], col[3], 0.88)
        g.polygon("line", cx - r * 0.5, cy - h, cx + r * 0.5, cy - h, cx + r, cy, cx + r * 0.5, cy + h, cx - r * 0.5, cy + h, cx - r, cy)
    elseif cat == "thruster" then
        g.polygon("fill", cx, cy - r, cx + r, cy + r * 0.75, cx, cy + r * 0.25, cx - r, cy + r * 0.75)
        g.setColor(col[1], col[2], col[3], 0.88)
        g.polygon("line", cx, cy - r, cx + r, cy + r * 0.75, cx, cy + r * 0.25, cx - r, cy + r * 0.75)
    else
        g.circle("fill", cx, cy, r * 0.78)
        g.setColor(col[1], col[2], col[3], 0.90)
        g.circle("line", cx, cy, r * 0.92)
    end
end

function PartSpecView.drawColoredSegments(segments, x, y, maxW, align, defaultCol, defaultAlpha, font)
    local g = love.graphics
    local totalW = 0
    for _, seg in ipairs(segments) do
        totalW = totalW + font:getWidth(seg.text)
    end
    local curX = (align == "right") and (x + maxW - totalW) or x
    for _, seg in ipairs(segments) do
        local col = seg.color or defaultCol
        local a = seg.alpha ~= nil and seg.alpha or defaultAlpha
        g.setColor(col[1], col[2], col[3], a)
        g.print(seg.text, math.floor(curX + 0.5), y)
        curX = curX + font:getWidth(seg.text)
    end
end

--------------------------------------------------------------------------------
-- 2. Module & Rig Spec Row Builders
--------------------------------------------------------------------------------

local formatNum = PartSpecView.formatNum
local formatCompactFloat = PartSpecView.formatCompactFloat
local findEffectByType = PartSpecView.findEffectByType

function PartSpecView.getModuleQuickSummary(def)
    if not def then return "" end
    local cat = def.category
    local s = def.stats or {}
    if ModulesData.isWeaponCategory(cat) then
        local db = findEffectByType(def, "droneBay")
        if db then
            return string.format("DRONES %d  ·  -%s GJ/s", db.maxCount or 3, Units.formatEnergyNumber(s.passiveBatteryDrain or 0))
        end
        local kb = findEffectByType(def, "kineticBarrier")
        if kb then
            local drain = def.barrierDrainPerSec or kb.drainPerSec or 0
            return string.format("ARC %d°  ·  %s GJ/s", def.barrierArcDeg or kb.halfAngleDeg or 60, Units.formatEnergyNumber(drain))
        end
        local su = findEffectByType(def, "spinUp")
        if su then
            local drain = def.spinUpDrainPerSec or su.drainPerSec or 0
            return string.format("DMG %d  ·  %s GJ/s", def.damage or 0, Units.formatEnergyNumber(drain))
        end
        local dec = findEffectByType(def, "decoy")
        if dec then
            return string.format("DECOY %ss  ·  %s GJ", formatNum(dec.duration or 8), Units.formatEnergyNumber(def.baseBatteryCost or 0, 0))
        end
        local charge = findEffectByType(def, "charge")
        if charge then
            return string.format("CHG %d~%d  ·  %s GJ", def.damage or 0, math.floor((def.damage or 0) * (charge.damageMultMax or 1) + 0.5), Units.formatEnergyNumber(def.baseBatteryCost or 0, 0))
        end
        local ammo = findEffectByType(def, "ammo")
        if ammo then
            return string.format("DMG %d x%d  ·  %s GJ", def.damage or 0, ammo.max or 1, Units.formatEnergyNumber(def.baseBatteryCost or 0, 0))
        end
        if (def.beamDuration or 0) > 0 then
            return string.format("DMG %d  ·  %s GJ", def.damage or 0, Units.formatEnergyNumber(def.baseBatteryCost or 0, 0))
        elseif (def.burstCount or 1) > 1 then
            return string.format("DMG %dx%d  ·  %s GJ", def.damage or 0, def.burstCount or 1, Units.formatEnergyNumber(def.baseBatteryCost or 0, 0))
        else
            local base = string.format("DMG %dx%d  ·  %s GJ", def.damage or 0, def.shotCount or 1, Units.formatEnergyNumber(def.baseBatteryCost or 0, 0))
            local effIntercept = findEffectByType(def, "interceptProjectiles")
            if effIntercept and effIntercept.enabled ~= false then
                base = base .. "  ·  INTERCEPT"
            end
            return base
        end
    elseif cat == "defense" then
        local parts = {}
        if (s.maxShield or 0) > 0 then
            parts[#parts + 1] = string.format("SHIELD +%d  ·  REGEN +%d/s", s.maxShield or 0, s.shieldRegen or 0)
        end
        if (s.maxArmor or 0) > 0 then
            parts[#parts + 1] = string.format("ARMOR +%d", s.maxArmor or 0)
        end
        if (s.maxHull or 0) > 0 then
            parts[#parts + 1] = string.format("HULL +%d", s.maxHull or 0)
        end
        local drVal = s.damageReduction or (type(findEffectByType(def, "damageReduction")) == "number" and findEffectByType(def, "damageReduction")) or nil
        if drVal and drVal > 0 then
            parts[#parts + 1] = string.format("DR %d%%", math.floor(drVal * 100 + 0.5))
        end
        local rec = findEffectByType(def, "damageRecovery")
        if rec then
            parts[#parts + 1] = string.format("REC %d%%", math.floor((rec.ratio or 0) * 100 + 0.5))
        end
        local bsh = findEffectByType(def, "onBoostShieldRegen")
        if bsh then
            parts[#parts + 1] = string.format("BOOST SH +%d/s", bsh.rate or 0)
        end
        return table.concat(parts, "  ·  ")
    elseif cat == "thruster" then
        if findEffectByType(def, "phaseShift") then
            return string.format("THR +%d  ·  PHASE BLINK", s.thrust or 0)
        elseif findEffectByType(def, "disableBoost") then
            return string.format("THR +%d  ·  NO BOOST", s.thrust or 0)
        end
        return string.format("THR +%d  ·  BOOST +%d", s.thrust or 0, s.boostThrust or 0)
    elseif cat == "generator" then
        if findEffectByType(def, "decelEnergy") then
            return string.format("+%s GJ  ·  DECEL GAIN", Units.formatEnergyNumber(s.maxBattery or 0, 0))
        elseif findEffectByType(def, "overdrive") then
            return string.format("+%s GJ  ·  OVERDRIVE %ss", Units.formatEnergyNumber(s.maxBattery or 0, 0), formatNum(findEffectByType(def, "overdrive").maxDuration or 2))
        end
        return string.format("+%s GJ  ·  +%s GJ/s", Units.formatEnergyNumber(s.maxBattery or 0, 0), Units.formatEnergyNumber(s.batteryRecharge or 0))
    end
    return ""
end

function PartSpecView.buildPartSpecRows(def, overloadPenalty, compareDef)
    if not def then return {} end
    local c = Theme.colors
    local cat = def.category
    local s = def.stats or {}
    local rows = {}
    local ovPen = tonumber(overloadPenalty) or 0

    local hasCmp = (compareDef ~= nil and compareDef.id ~= def.id and compareDef.category == def.category)
    local cmpS = (hasCmp and compareDef.stats) or {}

    local function eff(statKey, val)
        return ModulesData.applyOverloadPenalty(def, statKey, val, ovPen)
    end

    local function tagCol(statKey)
        local tagId = ModulesData.getModuleStatTag(def, statKey)
        return tagId and ModulesData.getStatTagColor(tagId) or nil
    end

    local function kSeg(text, statKey)
        local col = statKey and tagCol(statKey) or nil
        if col then
            return { text = text, color = col, alpha = 0.86 }
        end
        return { text = text, color = c.textMuted, alpha = 0.92 }
    end

    local function vSeg(text, statKey)
        local col = statKey and tagCol(statKey) or nil
        if col then
            return { text = text, color = col, alpha = 0.98 }
        end
        return { text = text }
    end

    local function sepSeg(text)
        return { text = text, color = c.textMuted, alpha = 0.78 }
    end

    local function deltaSeg(newVal, oldVal, opts)
        if not hasCmp or newVal == nil or oldVal == nil then return nil end
        local diff = newVal - oldVal
        if math.abs(diff) < 1e-4 then return nil end
        opts = opts or {}
        local improved
        if opts.lowerBetter then
            improved = (diff < 0)
        else
            improved = (diff > 0)
        end
        local col = improved and { 0.35, 0.85, 1.0 } or { 1.0, 0.39, 0.39 }
        local sign = diff > 0 and "+" or "-"
        local absStr = opts.commas and Units.formatWithCommas(math.abs(diff), opts.decimals) or formatNum(math.abs(diff), opts.decimals)
        return { text = string.format(" (%s%s%s)", sign, absStr, opts.unit or ""), color = col, alpha = 0.98 }
    end

    local function plainRow(label, value, extraSeg)
        local vSegs = { { text = value } }
        if extraSeg then vSegs[#vSegs + 1] = extraSeg end
        return {
            kSegments = { kSeg(label) },
            vSegments = vSegs,
        }
    end

    local wtDelta = deltaSeg(def.weight or 0, hasCmp and (compareDef.weight or 0) or nil, { lowerBetter = true, unit = " t" })
    local weightRow = plainRow(I18n.t("spec.part.weightSlot"),
        I18n.t("spec.part.weightSlotVal", def.weight or 0), wtDelta)

    if ModulesData.isWeaponCategory(cat) then
        local damage = eff("damage", def.damage or 0)
        local shotCount = eff("shotCount", def.shotCount or 1)
        local burstCount = eff("burstCount", def.burstCount or 1)
        local interval = eff("fireInterval", def.fireInterval or 0)
        local rof = interval > 0 and (1 / interval) or 0
        local continuousDrainKey = nil
        local continuousDrainRaw = 0
        if (def.spinUpDrainPerSec or 0) > 0 then
            continuousDrainKey = "spinUpDrainPerSec"
            continuousDrainRaw = def.spinUpDrainPerSec
        elseif (def.barrierDrainPerSec or 0) > 0 then
            continuousDrainKey = "barrierDrainPerSec"
            continuousDrainRaw = def.barrierDrainPerSec
        end
        local enRow
        if continuousDrainKey then
            local drainVal = math.floor((eff(continuousDrainKey, continuousDrainRaw) or 0) + 0.5)
            local cmpDrain = nil
            if hasCmp then
                cmpDrain = compareDef[continuousDrainKey]
                    or compareDef.spinUpDrainPerSec
                    or compareDef.barrierDrainPerSec
                    or compareDef.baseBatteryCost
                    or 0
            end
            local enSegs = { vSeg(Units.formatEnergyRate(drainVal, { decimals = 0 }), continuousDrainKey) }
            local enDelta = deltaSeg(drainVal, cmpDrain, { lowerBetter = true, commas = true, unit = " GJ/s" })
            if enDelta then enSegs[#enSegs + 1] = enDelta end
            enRow = {
                kSegments = { kSeg(I18n.t("spec.part.enCost"), continuousDrainKey) },
                vSegments = enSegs,
            }
        else
            local enCost = math.floor((eff("baseBatteryCost", def.baseBatteryCost or 0) or 0) + 0.5)
            local enSegs = { vSeg(Units.formatEnergy(enCost, { decimals = 0 }), "baseBatteryCost") }
            local enDelta = deltaSeg(enCost, hasCmp and (compareDef.baseBatteryCost or 0) or nil, { lowerBetter = true, commas = true, unit = " GJ" })
            if enDelta then enSegs[#enSegs + 1] = enDelta end
            enRow = {
                kSegments = { kSeg(I18n.t("spec.part.enCost"), "baseBatteryCost") },
                vSegments = enSegs,
            }
        end

        if (def.beamDuration or 0) > 0 and (def.beamTickInterval or 0) > 0 then
            local beamTick = eff("beamTickInterval", def.beamTickInterval)
            local beamDur = eff("beamDuration", def.beamDuration)
            local accStr
            if (def.targetScatterRadius or 0) > 0 then
                accStr = I18n.t("spec.part.scatterError", Units.formatKm(def.targetScatterRadius))
            elseif (def.angleInaccuracy or 0) > 0 then
                accStr = I18n.t("spec.part.accuracyPct",
                    math.floor((1 - def.angleInaccuracy) * 100 + 0.5),
                    formatNum(def.angleInaccuracy * 100))
            else
                accStr = I18n.t("spec.part.accuracy100")
            end
            rows = {
                {
                    kSegments = { kSeg(I18n.t("spec.part.dmg"), "damage"), kSeg(" / "), kSeg(I18n.t("spec.part.tick"), "beamTickInterval"), kSeg(" / "), kSeg(I18n.t("spec.part.dur"), "beamDuration") },
                    vSegments = {
                        vSeg(formatNum(damage), "damage"),
                        sepSeg(" / "),
                        vSeg(formatCompactFloat(beamTick) .. "s", "beamTickInterval"),
                        sepSeg(" ("),
                        vSeg(formatCompactFloat(beamDur) .. "s", "beamDuration"),
                        sepSeg(")"),
                    },
                },
                {
                    kSegments = { kSeg(I18n.t("spec.part.fireInterval"), "fireInterval"), kSeg(" / "), kSeg(I18n.t("spec.part.beams"), "shotCount") },
                    vSegments = {
                        vSeg(string.format("%.2fs (%.1f/s)", interval, rof), "fireInterval"),
                        sepSeg(" / "),
                        vSeg(I18n.t("spec.part.shotsCount", shotCount), "shotCount"),
                    },
                },
                plainRow(I18n.t("spec.part.accuracySpread"), accStr),
                enRow,
                weightRow,
            }
        elseif (def.blastRadius or 0) > 0 or burstCount > 1 then
            local projSpeed = eff("projectileSpeed", def.projectileSpeed or 0)
            local projRange = eff("projectileRange", def.projectileRange or 0)
            local blastRadius = eff("blastRadius", def.blastRadius or 0)
            rows = {
                {
                    kSegments = { kSeg(I18n.t("spec.part.dmg"), "damage"), kSeg(" / "), kSeg(I18n.t("spec.part.bursts"), "burstCount") },
                    vSegments = {
                        vSeg(formatNum(damage), "damage"),
                        sepSeg(" x "),
                        vSeg(I18n.t("spec.part.burstVal", burstCount), "burstCount"),
                    },
                },
                {
                    kSegments = { kSeg(I18n.t("spec.part.fireInterval"), "fireInterval"), kSeg(" / "), kSeg(I18n.t("spec.part.projSpeed"), "projectileSpeed") },
                    vSegments = {
                        vSeg(string.format("%.2fs (%.1f/s)", interval, rof), "fireInterval"),
                        sepSeg(" / "),
                        vSeg(Units.formatKmPerSec(projSpeed), "projectileSpeed"),
                    },
                },
                {
                    kSegments = { kSeg(I18n.t("spec.part.range"), "projectileRange"), kSeg(" / "), kSeg(I18n.t("spec.part.blastRadius"), "blastRadius") },
                    vSegments = {
                        vSeg(Units.formatKm(projRange), "projectileRange"),
                        sepSeg(" / "),
                        vSeg(Units.formatKm(blastRadius), "blastRadius"),
                    },
                },
                enRow,
                weightRow,
            }
        else
            local projSpeed = eff("projectileSpeed", def.projectileSpeed or 0)
            local projRange = eff("projectileRange", def.projectileRange or 0)
            local accPct = math.floor((1 - (def.angleInaccuracy or 0)) * 100 + 0.5)
            rows = {
                {
                    kSegments = { kSeg(I18n.t("spec.part.dmg"), "damage"), kSeg(" / "), kSeg(I18n.t("spec.part.shots"), "shotCount") },
                    vSegments = {
                        vSeg(formatNum(damage), "damage"),
                        sepSeg(" x "),
                        vSeg(I18n.t("spec.part.shotsCount", shotCount), "shotCount"),
                    },
                },
                {
                    kSegments = { kSeg(I18n.t("spec.part.fireInterval"), "fireInterval"), kSeg(" / "), kSeg(I18n.t("spec.part.projSpeed"), "projectileSpeed") },
                    vSegments = {
                        vSeg(string.format("%.2fs (%.1f/s)", interval, rof), "fireInterval"),
                        sepSeg(" / "),
                        vSeg(Units.formatKmPerSec(projSpeed), "projectileSpeed"),
                    },
                },
                {
                    kSegments = { kSeg(I18n.t("spec.part.range"), "projectileRange"), kSeg(I18n.t("spec.part.rangeAcc")) },
                    vSegments = {
                        vSeg(Units.formatKm(projRange), "projectileRange"),
                        sepSeg(" / "),
                        vSeg(string.format("%d%%", accPct)),
                    },
                },
                enRow,
                weightRow,
            }
        end
        local effCharge = findEffectByType(def, "charge")
        if effCharge then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.chargeTime"),
                string.format("%ss (x%s DMG)", formatCompactFloat(effCharge.maxTime or 1.5), formatCompactFloat(effCharge.damageMultMax or 1))))
        end
        local effPierce = findEffectByType(def, "pierce")
        if effPierce and (effPierce.count or 0) > 0 then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.pierce"), tostring(effPierce.count)))
        end
        local effAmmo = findEffectByType(def, "ammo")
        if effAmmo then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.ammoCap"),
                string.format("%d (%s %ss)", effAmmo.max or 1, I18n.t("spec.part.ammoRecharge"), formatCompactFloat(effAmmo.rechargeInterval or 1))))
        end
        local effEmp = findEffectByType(def, "emp")
        if effEmp and (effEmp.duration or 0) > 0 then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.empDuration"), formatCompactFloat(effEmp.duration) .. "s"))
        end
        local effIntercept = findEffectByType(def, "interceptProjectiles")
        if effIntercept and effIntercept.enabled ~= false then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.interceptBullets"), I18n.t("spec.part.interceptBulletsVal")))
        end
        local effDrone = findEffectByType(def, "droneBay")
        if effDrone then
            rows = {
                plainRow(I18n.t("spec.part.droneCount"), string.format("%d (%ss)", effDrone.maxCount or 3, formatCompactFloat(effDrone.spawnInterval or 5))),
                plainRow(I18n.t("spec.part.droneArmor"), formatNum(effDrone.armor or 180)),
                plainRow(I18n.t("spec.part.dmg"), string.format("%d (%ss)", effDrone.damage or 0, formatCompactFloat(effDrone.fireInterval or 1))),
                weightRow,
            }
        end
        local effDecoy = findEffectByType(def, "decoy")
        if effDecoy then
            rows = {
                plainRow(I18n.t("spec.part.decoyDuration"), formatCompactFloat(effDecoy.duration or 8) .. "s"),
                plainRow(I18n.t("spec.part.decoyArmor"), formatNum(effDecoy.armor or 350)),
                plainRow(I18n.t("spec.part.decoyDamage"), I18n.t("spec.part.decoyDamageVal", formatNum(math.floor((effDecoy.damageMult or 0.5) * 100 + 0.5)))),
                enRow,
                weightRow,
            }
        end
        if (s.batteryReserve or 0) > 0 then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.batteryReserve"), "-" .. Units.formatEnergy(s.batteryReserve)))
        end
        if (s.passiveBatteryDrain or 0) > 0 then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.passiveDrain"), Units.formatEnergyRate(s.passiveBatteryDrain)))
        end
    elseif cat == "defense" then
        if (s.maxShield or 0) > 0 then
            local maxShield = eff("maxShield", s.maxShield)
            local shieldRegen = eff("shieldRegen", s.shieldRegen or 0)
            local drain = eff("shieldRegenBatteryCost", s.shieldRegenBatteryCost or 0) or 0
            local delayMod = eff("shieldRegenDelayMod", s.shieldRegenDelayMod or 0)
            local delayTag
            if delayMod < 0 then
                delayTag = I18n.t("spec.part.delayNeg", formatNum(-delayMod * 100))
            elseif delayMod > 0 then
                delayTag = I18n.t("spec.part.delayPos", formatNum(delayMod * 100))
            else
                delayTag = I18n.t("spec.part.delayBase")
            end
            local shDelta = deltaSeg(maxShield, hasCmp and (cmpS.maxShield or 0) or nil)
            local shSegs = { vSeg("+" .. formatNum(maxShield), "maxShield") }
            if shDelta then shSegs[#shSegs + 1] = shDelta end
            rows = {
                {
                    kSegments = { kSeg(I18n.t("spec.part.shieldCap"), "maxShield") },
                    vSegments = shSegs,
                },
                {
                    kSegments = { kSeg(I18n.t("spec.part.shieldRegen"), "shieldRegen"), kSeg(" / "), kSeg(I18n.t("spec.part.delay"), "shieldRegenDelayMod") },
                    vSegments = {
                        vSeg(string.format("+%s /s", formatNum(shieldRegen)), "shieldRegen"),
                        sepSeg("  ("),
                        vSeg(delayTag, "shieldRegenDelayMod"),
                        sepSeg(")"),
                    },
                },
                {
                    kSegments = { kSeg(I18n.t("spec.part.regenDrain"), "shieldRegenBatteryCost") },
                    vSegments = { vSeg(Units.formatEnergyRate(drain, { decimals = (drain % 1 ~= 0) and 1 or 0 }), "shieldRegenBatteryCost") },
                },
                weightRow,
            }
        else
            rows = {}
            if (s.maxArmor or 0) > 0 or (s.maxHull or 0) <= 0 then
                local maxArmor = eff("maxArmor", s.maxArmor or 0)
                local arDelta = deltaSeg(maxArmor, hasCmp and (cmpS.maxArmor or 0) or nil)
                local arSegs = { vSeg("+" .. formatNum(maxArmor), "maxArmor") }
                if arDelta then arSegs[#arSegs + 1] = arDelta end
                rows[#rows + 1] = {
                    kSegments = { kSeg(I18n.t("spec.part.armorCap"), "maxArmor") },
                    vSegments = arSegs,
                }
            end
            if (s.maxHull or 0) > 0 then
                rows[#rows + 1] = plainRow(I18n.t("spec.part.hullCap"), "+" .. formatNum(s.maxHull))
            end
            rows[#rows + 1] = weightRow
        end
        local effDrVal = s.damageReduction or (type(findEffectByType(def, "damageReduction")) == "number" and findEffectByType(def, "damageReduction")) or nil
        if effDrVal and effDrVal > 0 then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.dmgReduction"), formatNum(effDrVal * 100) .. "%"))
        end
        local effRec = findEffectByType(def, "damageRecovery")
        if effRec then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.dmgRecovery"),
                string.format("%d%% / %ss", math.floor((effRec.ratio or 0) * 100 + 0.5), formatCompactFloat(effRec.duration or 4))))
        end
        local effHullRegen = findEffectByType(def, "onHullHitArmorRegen")
        if effHullRegen then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.hullArmorRegen"),
                string.format("%d%% / %ss", math.floor((effHullRegen.percent or 0) * 100 + 0.5), formatCompactFloat(effHullRegen.duration or 4))))
        end
        local effBoostSh = findEffectByType(def, "onBoostShieldRegen")
        if effBoostSh then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.boostShieldRegen"),
                string.format("+%s/s (%ss)", formatNum(effBoostSh.rate or 100), formatCompactFloat(effBoostSh.duration or 0.5))))
        end
    elseif cat == "thruster" then
        local thrustVal = eff("thrust", s.thrust or 0)
        local boostThrustVal = eff("boostThrust", s.boostThrust or 0)
        local boostDurVal = eff("boostDuration", s.boostDuration or 0)
        local turnSpeedVal = eff("turnSpeed", s.turnSpeed or 0)
        local brakeVal = eff("brake", s.brake or 0)
        local accelDrain = eff("thrustBatteryCost", s.thrustBatteryCost or 0) or 0
        local boostCost = math.floor((eff("boostCost", s.boostCost or 0) or 0) + 0.5)
        rows = {
            {
                kSegments = { kSeg(I18n.t("spec.part.cruise"), "thrust"), kSeg(" / "), kSeg(I18n.t("spec.part.boostThrust"), "boostThrust") },
                vSegments = {
                    vSeg("+" .. formatNum(thrustVal), "thrust"),
                    sepSeg("  /  "),
                    vSeg("+" .. formatNum(boostThrustVal), "boostThrust"),
                },
            },
            {
                kSegments = { kSeg(I18n.t("spec.part.turnSpeed"), "turnSpeed"), kSeg(" / "), kSeg(I18n.t("spec.part.brake"), "brake") },
                vSegments = {
                    vSeg(Units.formatTurnRate(turnSpeedVal, true), "turnSpeed"),
                    sepSeg("  /  "),
                    vSeg(Units.formatBrakeRate(brakeVal, true), "brake"),
                },
            },
            {
                kSegments = { kSeg(I18n.t("spec.part.boostDur"), "boostDuration") },
                vSegments = {
                    vSeg(string.format("%ss", formatNum(boostDurVal, 2)), "boostDuration"),
                },
            },
            {
                kSegments = { kSeg(I18n.t("spec.part.accel"), "thrustBatteryCost"), kSeg(" / "), kSeg(I18n.t("spec.part.boost"), "boostCost") },
                vSegments = {
                    vSeg(Units.formatEnergyRate(accelDrain, { decimals = (accelDrain % 1 ~= 0) and 1 or 0 }), "thrustBatteryCost"),
                    sepSeg("  /  "),
                    vSeg(Units.formatEnergyRate(boostCost, { decimals = 0 }), "boostCost"),
                },
            },
            weightRow,
        }
        local effPhase = findEffectByType(def, "phaseShift")
        if effPhase then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.phaseDist"),
                string.format("%s (%ss)", Units.formatKm(effPhase.distance or 100), formatCompactFloat(effPhase.duration or 0.1))))
        end
        local effFlame = findEffectByType(def, "boostFlame")
        if effFlame then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.flameDmg"),
                string.format("%d / %ss", effFlame.damage or 10, formatCompactFloat(effFlame.tickInterval or 0.1))))
        end
        if findEffectByType(def, "disableBoost") then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.boostDisabled"), I18n.t("spec.part.disabledVal")))
        end
    else
        local maxBatVal = eff("maxBattery", s.maxBattery or 0)
        local rechargeVal = eff("batteryRecharge", s.batteryRecharge or 0)
        rows = {
            {
                kSegments = { kSeg(I18n.t("spec.part.maxEnergy"), "maxBattery") },
                vSegments = { vSeg("+" .. Units.formatEnergy(maxBatVal), "maxBattery") },
            },
            {
                kSegments = { kSeg(I18n.t("spec.part.enRecharge"), "batteryRecharge") },
                vSegments = { vSeg("+" .. Units.formatEnergyRate(rechargeVal), "batteryRecharge") },
            },
            weightRow,
        }
        local effKinetic = findEffectByType(def, "decelEnergy")
        if effKinetic then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.decelEnergy"),
                string.format("+%d%% decel", math.floor((effKinetic.ratio or 1) * 100 + 0.5))))
        end
        local effOd = findEffectByType(def, "overdrive")
        if effOd then
            table.insert(rows, #rows, plainRow(I18n.t("spec.part.overdriveDur"),
                string.format("%ss (-%d%%/tag)", formatCompactFloat(effOd.maxDuration or 2), math.floor((effOd.recoveryPenalty or 0.5) * 100 + 0.5))))
        end
    end
    return rows
end

-- Builds spec rows from a Rig definition (supports current mockup fields and future modifiers schema).
function PartSpecView.buildRigSpecRows(rigDef)
    local rows = {}
    if not rigDef then return rows end
    local c = Theme.colors

    local targetKey = "techTree.cat." .. tostring(rigDef.target or "any")
    local targetLabel = I18n.t(targetKey)
    if targetLabel == targetKey then
        targetLabel = string.upper(tostring(rigDef.target or "any"))
    end
    rows[#rows + 1] = {
        kSegments = { { text = I18n.t("techTree.spec.rigTarget"), color = c.textMuted, alpha = 0.92 } },
        vSegments = { { text = targetLabel, color = P.iceBright, alpha = 0.96 } },
    }

    local specList = (type(rigDef.specRows) == "table" and #rigDef.specRows > 0) and rigDef.specRows
        or ((type(rigDef.modifiers) == "table" and #rigDef.modifiers > 0) and rigDef.modifiers or nil)
    if specList then
        for _, mod in ipairs(specList) do
            if type(mod) == "table" then
                local label = (mod.labelEn or mod.labelKo) and I18n.pick(mod.labelEn or mod.label, mod.labelKo or mod.label)
                    or mod.label or mod.stat or "MOD"
                local val = tonumber(mod.value)
                local valStr
                if mod.text ~= nil then
                    valStr = tostring(mod.text)
                elseif mod.op == "percent" then
                    val = val or 0
                    valStr = string.format("%s%s%%", val >= 0 and "+" or "", formatCompactFloat(val))
                elseif mod.op == "mult" then
                    val = val or 1
                    valStr = string.format("x%s", formatCompactFloat(val))
                else
                    val = val or 0
                    valStr = string.format("%s%s", val >= 0 and "+" or "", formatCompactFloat(val))
                end
                local isNeg = mod.isNegative or (val ~= nil and val < 0 and not mod.invertColor)
                local vCol = isNeg and { 1.00, 0.42, 0.42 } or { 0.36, 0.94, 0.72 }
                rows[#rows + 1] = {
                    kSegments = { { text = tostring(label), color = c.textMuted, alpha = 0.92 } },
                    vSegments = { { text = valStr, color = vCol, alpha = 0.98 } },
                }
            end
        end
    end

    return rows
end

--------------------------------------------------------------------------------
-- 3. Reusable Composite Renderers (Armory & TechTree)
--------------------------------------------------------------------------------

function PartSpecView.drawModuleHeader(def, x, y, w, fonts, opts)
    if not def then return y end
    opts = opts or {}
    local g = love.graphics
    local c = Theme.colors
    local fRow = fonts.row13 or fonts.row or g.getFont()
    local fMicro = fonts.micro10 or fonts.micro or fRow

    local artSize = opts.artSize or 38
    local rarity = opts.rarity or def.rarity or "NORMAL"
    local rc = Rarity.getColor(rarity)

    local ax, ay = x, y
    g.setColor(0.02, 0.045, 0.08, 0.72)
    g.rectangle("fill", ax, ay, artSize, artSize)
    Theme.setColor(c.accent, 0.22)
    g.setLineWidth(1)
    g.rectangle("line", ax + 0.5, ay + 0.5, artSize - 1, artSize - 1)
    g.setColor(rc[1], rc[2], rc[3], 0.92)
    g.rectangle("fill", ax, ay, 2.5, artSize)

    PartSpecView.drawModuleArtOrFallback(g, def, ax + artSize * 0.5, ay + artSize * 0.5, artSize - 2, 1, rc)

    local tx = ax + artSize + 10
    local nameW = math.max(40, w - artSize - 10)
    g.setFont(fRow)
    Theme.setColor(c.textHero, 0.98)
    g.printf(ModulesData.getName(def), tx, ay + 1, nameW, "left")

    local catInfo = ModulesData.categoryById[def.category]
    local tag = catInfo and catInfo.tag or "MOD"
    local subY = ay + math.max(20, fRow:getHeight() + 4)
    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.92)
    g.print(tag, tx, subY)

    local sockStartX = tx + fMicro:getWidth(tag) + 10
    local sockY = subY + fMicro:getHeight() * 0.5
    local sockCount = def.maxSockets or 0
    if sockCount > 0 then
        PartSpecView.drawSocketDiamonds(sockStartX, sockY, sockCount, rc, 0.90, 9, 2.6)
    end

    if opts.showRarity then
        local rText = string.format("[%s]", Rarity.getLabel(rarity))
        g.setColor(rc[1], rc[2], rc[3], 0.94)
        g.printf(rText, tx, subY, nameW, "right")
    end

    return y + artSize + (opts.bottomGap or 6)
end

function PartSpecView.drawStatTagStrip(def, x, y, maxW, fMicro, opts)
    if not def then return y end
    opts = opts or {}
    local g = love.graphics
    local activeTags = ModulesData.getModuleActiveTags(def)

    local pillH = opts.pillH or 17
    local pillGap = opts.pillGap or 5
    local lineGap = opts.lineGap or 3
    local curX, curY = x, y

    local overloadBadgeW = 0
    local overloadBadgeText = opts.overloadBadgeText
    if overloadBadgeText and overloadBadgeText ~= "" then
        g.setFont(fMicro)
        overloadBadgeW = fMicro:getWidth(overloadBadgeText) + 6
    end

    g.setFont(fMicro)
    for _, tagId in ipairs(activeTags) do
        local tagDef = ModulesData.getStatTagDef(tagId)
        if tagDef then
            local tCol = tagDef.color
            local shortText = tagDef.short or tagDef.name
            local pillW = math.ceil(14 + fMicro:getWidth(shortText) + 7)
            local availW = (curY == y and overloadBadgeW > 0) and (maxW - overloadBadgeW) or maxW
            if curX > x and (curX + pillW) > (x + availW) then
                curX = x
                curY = curY + pillH + lineGap
            end

            g.setColor(tCol[1] * 0.18, tCol[2] * 0.18, tCol[3] * 0.18, 0.72)
            g.rectangle("fill", curX, curY, pillW, pillH, 2, 2)
            g.setColor(tCol[1], tCol[2], tCol[3], 0.62)
            g.setLineWidth(1)
            g.rectangle("line", curX + 0.5, curY + 0.5, pillW - 1, pillH - 1, 2, 2)
            g.setColor(tCol[1], tCol[2], tCol[3], 0.98)
            PartSpecView.drawDiamond(curX + 7.5, curY + pillH * 0.5, 2.2)
            g.print(shortText, curX + 14, curY + math.floor((pillH - fMicro:getHeight()) * 0.5))

            curX = curX + pillW + pillGap
        end
    end

    if overloadBadgeText and overloadBadgeText ~= "" then
        local badgeCol = opts.overloadBadgeCol or Theme.colors.warningBright
        g.setFont(fMicro)
        g.setColor(badgeCol[1], badgeCol[2], badgeCol[3], 0.96)
        g.printf(overloadBadgeText, x, y + math.floor((pillH - fMicro:getHeight()) * 0.5), maxW, "right")
    end

    if #activeTags > 0 or (overloadBadgeText and overloadBadgeText ~= "") then
        return curY + pillH
    end
    return y
end

function PartSpecView.drawSpecRows(rows, x, y, w, maxBottomY, fSpec, opts)
    if not rows or #rows == 0 then return y end
    opts = opts or {}
    local g = love.graphics
    local c = Theme.colors
    local fontH = fSpec:getHeight()
    local minRowH = opts.minRowH or (fontH + 4)
    local maxRowH = opts.maxRowH or 22

    local availH = math.max(0, (maxBottomY or (y + #rows * maxRowH)) - y)
    local rowH = opts.fixedRowH or math.min(maxRowH, math.max(minRowH, math.floor(availH / math.max(1, #rows))))
    local textPadY = math.floor((rowH - fontH) * 0.5)

    g.setFont(fSpec)
    local curY = y
    local drawn = 0
    for idx, row in ipairs(rows) do
        if maxBottomY and (curY + rowH) > maxBottomY then
            local rem = #rows - drawn
            if rem > 0 and (curY + fontH) <= maxBottomY then
                Theme.setColor(c.textMuted, 0.78)
                g.printf(string.format("+%d more", rem), x, curY, w, "right")
                curY = curY + fontH + 2
            end
            break
        end
        PartSpecView.drawColoredSegments(row.kSegments, x, curY + textPadY, w, "left", c.textMuted, 0.92, fSpec)
        PartSpecView.drawColoredSegments(row.vSegments, x, curY + textPadY, w, "right", c.textHero, 0.96, fSpec)
        if idx < #rows and opts.dividers ~= false then
            g.setColor(1, 1, 1, 0.045)
            g.setLineWidth(1)
            g.line(x, curY + rowH - 0.5, x + w, curY + rowH - 0.5)
        end
        curY = curY + rowH
        drawn = drawn + 1
    end
    return curY
end

function PartSpecView.drawCompactRigCard(rigDef, x, y, w, maxBottomY, fonts)
    if not rigDef then return y end
    local g = love.graphics
    local c = Theme.colors
    local fRow = fonts.row13 or fonts.row or g.getFont()
    local fSpec = fonts.spec12 or fonts.spec or fRow
    local fMicro = fonts.micro10 or fonts.micro or fSpec

    local pad = 8
    local rarity = rigDef.rarity or "NORMAL"
    local rc = Rarity.getColor(rarity)
    local rigRows = PartSpecView.buildRigSpecRows(rigDef)
    local desc = RigsData.getDescription(rigDef)

    local innerW = w - pad * 2
    local titleH = fRow:getHeight()
    local rowH = fSpec:getHeight() + 4
    local rowsH = #rigRows * rowH
    local descLines = {}
    if desc and desc ~= "" then
        local _, wrapped = fSpec:getWrap(desc, innerW)
        for i = 1, math.min(2, #wrapped) do
            descLines[i] = wrapped[i]
        end
    end
    local descH = (#descLines > 0) and (#descLines * (fSpec:getHeight() + 2) + 4) or 0
    local cardH = pad + titleH + 6 + rowsH + descH + pad

    if maxBottomY and (y + cardH) > maxBottomY then
        -- Trim description if tight
        descLines = {}
        descH = 0
        cardH = pad + titleH + 6 + rowsH + pad
        if (y + cardH) > maxBottomY then
            return y
        end
    end

    g.setColor(0.024, 0.055, 0.095, 0.62)
    g.rectangle("fill", x, y, w, cardH, 2, 2)
    g.setColor(rc[1], rc[2], rc[3], 0.38)
    g.setLineWidth(1)
    g.rectangle("line", x + 0.5, y + 0.5, w - 1, cardH - 1, 2, 2)
    g.setColor(rc[1], rc[2], rc[3], 0.90)
    g.rectangle("fill", x, y, 2.5, cardH)

    local curY = y + pad
    g.setFont(fRow)
    Theme.setColor(c.textHero, 0.96)
    g.printf(RigsData.getName(rigDef), x + pad + 2, curY, innerW - 64, "left")

    g.setFont(fMicro)
    g.setColor(rc[1], rc[2], rc[3], 0.94)
    g.printf(string.format("[%s]", Rarity.getLabel(rarity)), x + pad, curY + 2, innerW, "right")
    curY = curY + titleH + 6

    curY = PartSpecView.drawSpecRows(rigRows, x + pad + 2, curY, innerW - 2, y + cardH - pad, fSpec, {
        fixedRowH = rowH,
        dividers = false,
    })

    if #descLines > 0 then
        curY = curY + 2
        g.setFont(fSpec)
        Theme.setColor(c.textPrimary, 0.86)
        for _, line in ipairs(descLines) do
            g.print(line, x + pad + 2, curY)
            curY = curY + fSpec:getHeight() + 2
        end
    end

    return y + cardH + 6
end

return PartSpecView
