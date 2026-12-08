-- Armored Core VI-inspired Holo-Glass Armory screen for assembling the player's ship.
-- Layout (1280x720 virtual canvas):
--   Left column (376px):
--     - Overview mode: CHASSIS switcher + AC6 grouped assembly tree (UNIT / FRAME / INNER) + PART BRIEF
--     - Part Select mode: Back/slot stepper + currently equipped bar + candidate part cards + PART SPEC
--   Center stage (unobstructed hangar):
--     - Large hero ship silhouette, calibration gantry, diegetic hardpoint callout pin, module description glass panel
--   Right column (392px):
--     - Persistent AC6 SHIP SPEC (4-section telemetry, live delta bars, EN/Mass meters, sortie status)

local Display = require("src.core.display")
local I18n = require("src.core.i18n")
local Fonts = require("src.core.fonts")
local Units = require("src.core.units")
local ChassisData = require("src.data.chassis_data")
local ModulesData = require("src.data.modules_data")
local Rarity = require("src.data.rarity")
local Inventory = require("src.progression.inventory")
local Ship = require("src.combat.ship")
local Theme = require("src.ui.theme")
local Sfx = require("src.audio.sfx")
local ArmoryFX = require("src.ui.armory_fx")
local TechTree = require("src.progression.tech_tree")
local TechTreeUI = require("src.ui.tech_tree_ui")

local ArmoryUI = {}
ArmoryUI.__index = ArmoryUI

local P = Theme.menuPalette

local LEFT_PANEL_RECT          = { x = 24,  y = 82,  w = 376, h = 568 }
local RIGHT_PANEL_RECT         = { x = 864, y = 82,  w = 392, h = 568 }
local LEFT_OVERVIEW_TOP_RECT   = { x = 24,  y = 82,  w = 376, h = 444 }
local LEFT_OVERVIEW_BRIEF_RECT = { x = 24,  y = 532, w = 376, h = 118 }
local LEFT_PARTS_LIST_RECT     = { x = 24,  y = 82,  w = 376, h = 336 }
local LEFT_PARTS_SPEC_RECT     = { x = 24,  y = 424, w = 376, h = 226 }

ArmoryUI.LEFT_PANEL_RECT = LEFT_PANEL_RECT
ArmoryUI.RIGHT_PANEL_RECT = RIGHT_PANEL_RECT
ArmoryUI.WEIGHT_OVERLOAD_DANGER_PCT = 250
ArmoryUI.TEXT_LINE_HEIGHT = 1.35

local function getWrappedTextHeight(font, lineCount)
    local n = math.max(1, lineCount or 1)
    local h = font:getHeight()
    local lh = (font.getLineHeight and font:getLineHeight()) or 1
    return (n - 1) * (h * lh) + h
end

-- Returns "normal" (<=200%), "warning" (orange, 201%..250%), or "danger" (red, >250% or blocked).
function ArmoryUI.getWeightOverloadTone(weightStatus, weightPct)
    if weightStatus == "blocked" then
        return "danger"
    elseif weightStatus == "overload" then
        if (tonumber(weightPct) or 0) > ArmoryUI.WEIGHT_OVERLOAD_DANGER_PCT then
            return "danger"
        end
        return "warning"
    end
    return "normal"
end

local ASSEMBLY_GROUPS = {
    { id = "UNIT",  label = "ARMAMENT", slotTypes = { "primary_weapon", "secondary_weapon" } },
    { id = "FRAME", label = "DEFENSE",  slotTypes = { "defense" } },
    { id = "INNER", label = "INTERNAL", slotTypes = { "thruster", "generator" } },
}

local SHIP_CALLOUT_ANCHORS = {
    primary_weapon   = { ox = 0,   oy = -68, lx = 84,  ly = -102, align = "left" },
    secondary_weapon = { ox = 60,  oy = 12,  lx = 104, ly = 42,   align = "left" },
    defense          = { ox = -60, oy = -14, lx = -104, ly = -44, align = "right" },
    thruster         = { ox = 0,   oy = 76,  lx = 84,  ly = 112,  align = "left" },
    generator        = { ox = 20,  oy = 14,  lx = 98,  ly = -14,  align = "left" },
}

local imageCache = {}

local function getDefImage(def)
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

local function pointInRect(px, py, x, y, w, h)
    return px >= x and px <= x + w and py >= y and py <= y + h
end

local function formatNum(val, decimals)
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

local function formatCompactFloat(val)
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

local function formatStatValue(val, opts)
    opts = opts or {}
    if opts.format then
        return opts.format(val)
    end
    local n = (tonumber(val) or 0) * (opts.scale or 1)
    if math.abs(n) < 1e-6 then n = 0 end
    local numStr = opts.commas and Units.formatWithCommas(n, opts.decimals) or formatNum(n, opts.decimals)
    if opts.signed and n > 0 then
        numStr = "+" .. numStr
    end
    return numStr .. (opts.unit or "")
end

-- Vector geometric primitives (avoids missing glyphs in DriftMenu.ttf)
local function drawModuleArtOrFallback(g, def, cx, cy, boxSize, zoomBoost, rc)
    local img = getDefImage(def)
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

local function drawDiamond(cx, cy, r)
    love.graphics.polygon("fill", cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
end

local function drawHollowDiamond(cx, cy, r)
    love.graphics.polygon("line", cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
end

local function drawDeltaTriangle(cx, cy, size, up)
    local g = love.graphics
    if up then
        g.polygon("fill", cx, cy - size * 0.72, cx + size * 0.72, cy + size * 0.52, cx - size * 0.72, cy + size * 0.52)
    else
        g.polygon("fill", cx, cy + size * 0.72, cx + size * 0.72, cy - size * 0.52, cx - size * 0.72, cy - size * 0.52)
    end
end

local function drawChevron(cx, cy, size, dir)
    local g = love.graphics
    local s = size
    if dir < 0 then
        g.line(cx + s * 0.4, cy - s * 0.75, cx - s * 0.45, cy, cx + s * 0.4, cy + s * 0.75)
    else
        g.line(cx - s * 0.4, cy - s * 0.75, cx + s * 0.45, cy, cx - s * 0.4, cy + s * 0.75)
    end
end

local function drawStatusMark(cx, cy, r, ok)
    local g = love.graphics
    if ok then
        g.circle("fill", cx, cy, r * 0.72)
    else
        g.setLineWidth(1.5)
        g.line(cx - r * 0.65, cy - r * 0.65, cx + r * 0.65, cy + r * 0.65)
        g.line(cx + r * 0.65, cy - r * 0.65, cx - r * 0.65, cy + r * 0.65)
    end
end

local function drawWarningTriangle(cx, cy, r)
    love.graphics.polygon("fill", cx, cy - r, cx + r * 0.95, cy + r * 0.75, cx - r * 0.95, cy + r * 0.75)
end

local function drawSocketDiamonds(startX, cy, count, col, alpha, spacing, radius)
    local g = love.graphics
    local step = spacing or 9
    local r = radius or 2.8
    local a = alpha or 0.90
    g.setLineWidth(1.1)
    for i = 1, (count or 0) do
        local sx = startX + (i - 1) * step
        g.setColor(0.03, 0.07, 0.12, 0.85 * a)
        drawDiamond(sx, cy, r)
        g.setColor(col[1], col[2], col[3], a)
        drawHollowDiamond(sx, cy, r)
    end
end

local function pushItemTransform(x, y, w, h, hm, opts)
    if not hm or hm <= 0.002 then return false end
    opts = opts or {}
    local g = love.graphics
    local cx = x + w * 0.5
    local cy = y + h * 0.5
    local scale = 1 + (opts.scaleAmp or 0.022) * hm
    local glideX = (opts.glideX or 0) * hm
    local liftY = (opts.liftY or 0) * hm
    local shearX = (opts.shearX or 0) * hm
    g.push()
    g.translate(cx + glideX, cy + liftY)
    g.scale(scale, scale)
    if shearX ~= 0 then
        g.shear(shearX, 0)
    end
    g.translate(-cx, -cy)
    return true
end

local function drawButtonElevationShadow(x, y, w, h, hm)
    if not hm or hm <= 0.02 then return end
    local g = love.graphics
    g.setColor(0.004, 0.010, 0.022, 0.24 * hm)
    g.rectangle("fill", x - 3 * hm, y + 6 * hm, w + 6 * hm, h + 4 * hm, 3, 3)
    g.setColor(0.004, 0.010, 0.022, 0.36 * hm)
    g.rectangle("fill", x - 1 * hm, y + 3 * hm, w + 2 * hm, h + 2 * hm, 2, 2)
end

local function drawKeycap(x, y, w, h, label, font, alpha)
    local g = love.graphics
    local c = Theme.colors
    g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.76 * alpha)
    g.rectangle("fill", x, y, w, h, 2, 2)
    Theme.setColor(P.iceGlow, 0.42 * alpha)
    g.setLineWidth(1)
    g.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 2, 2)
    g.setFont(font)
    Theme.setColor(P.iceWhite, 0.92 * alpha)
    local tw = font:getWidth(label)
    local th = font:getHeight()
    g.print(label, math.floor(x + (w - tw) * 0.5 + 0.5), math.floor(y + (h - th) * 0.5 + 0.5))
end

local function drawGlassPlane(self, x, y, w, h, title, rightText, rightColor)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local chamfer = 10

    if self._frostedActive then
        if m and m.planeFill then
            Theme.drawGradientRect(m.planeFill, x, y, w, h, 1)
        end
    else
        if m and m.planeFillFallback then
            Theme.drawGradientRect(m.planeFillFallback, x, y, w, h, 1)
        else
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.72)
            g.rectangle("fill", x, y, w, h)
        end
    end

    -- Top & bottom hairlines with subtle bottom-right chamfer matching frosted shader
    Theme.setColor(P.iceBright, 0.44)
    g.setLineWidth(1)
    g.line(x, y + 0.5, x + w, y + 0.5)
    Theme.setColor(P.railLine, 0.22)
    g.line(x, y + h - 0.5, x + w - chamfer, y + h - 0.5, x + w - 0.5, y + h - chamfer)
    Theme.setColor(P.railLine, 0.14)
    g.line(x + 0.5, y, x + 0.5, y + h)
    g.line(x + w - 0.5, y, x + w - 0.5, y + h - chamfer)

    -- TitleScreen-inspired stepped top-left flange & crisp right corner tip
    Theme.setColor(P.iceGlow, 0.18)
    g.polygon("fill", x + 1, y + 1, x + 52, y + 1, x + 48, y + 4.5, x + 1, y + 4.5)
    g.setLineWidth(1.5)
    Theme.setColor(P.iceWhite, 0.88)
    g.line(x, y + 0.5, x + 14, y + 0.5)
    Theme.setColor(P.iceBright, 0.62)
    g.line(x + w - 10, y + 0.5, x + w, y + 0.5)

    local hdrH = 28
    if m and m.planeHdrWash then
        Theme.drawGradientRect(m.planeHdrWash, x, y + 1, w, hdrH - 1, 1)
    end
    Theme.setColor(P.railLine, 0.22)
    g.setLineWidth(1)
    g.line(x, y + hdrH, x + w, y + hdrH)

    if m and m.lightMeshes then
        Theme.drawMenuLightFlare(m.lightMeshes, x + 2, y + 1, {
            haloRx = 14, haloRy = 6, outerAlpha = 0.36,
            innerRx = 6, innerRy = 3.5, innerAlpha = 0.54,
            coreRx = 2.6, coreRy = 1.8, coreAlpha = 0.78,
            horizW = 36, horizH = 2.2, horizAlpha = 0.46,
            vertW = 1.6, vertH = 12, vertAlpha = 0.40,
        })
    end

    local fMicro = self.localFonts.micro10
    g.setFont(fMicro)
    Theme.setColor(P.iceBright, 0.96)
    g.print(title, x + 10, y + math.floor((hdrH - fMicro:getHeight()) * 0.5))
    if rightText and rightText ~= "" then
        if rightColor then
            g.setColor(rightColor[1], rightColor[2], rightColor[3], 0.92)
        else
            Theme.setColor(c.textMuted, 0.90)
        end
        g.printf(rightText, x + 10, y + math.floor((hdrH - fMicro:getHeight()) * 0.5), w - 20, "right")
    end
end

local function drawColoredSegments(segments, x, y, maxW, align, defaultCol, defaultAlpha, font)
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

local function findEffectByType(def, effectType)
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

local function getModuleQuickSummary(def)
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

local function buildPartSpecRows(def, overloadPenalty, compareDef)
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
        -- Generic weapon effect spec rows (charge, pierce, ammo, emp, drone_bay, decoy, batteryReserve, passiveDrain)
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

function ArmoryUI.new()
    return setmetatable({
        time = 0,
        openTime = 0,
        viewMode = "overview",
        activeCategory = "primary_weapon",
        selectedSlotId = nil,
        selectedPartIndex = 1,
        slotScroll = 0,
        slotScrollTarget = 0,
        slotMaxScroll = 0,
        slotListRect = nil,
        catalogScroll = 0,
        catalogScrollTarget = 0,
        catalogMaxScroll = 0,
        catalogListRect = nil,
        _wheelScrollCooldown = 0,
        _autoScrollHoveredKey = nil,
        chassisIndex = 1,
        chassisDrafts = {},
        baselineInventory = nil,
        hoveredCatalogDef = nil,
        hoveredSlotId = nil,
        hoveredUnequip = false,
        hoveredRegionIndex = nil,
        mouseX = Display.VIRTUAL_WIDTH * 0.5,
        mouseY = Display.VIRTUAL_HEIGHT * 0.5,
        parallaxX = 0,
        parallaxY = 0,
        targetParallaxX = 0,
        targetParallaxY = 0,
        panelHoverMix = { left = 0, right = 0 },
        panelLocalCursor = { left = { 0, 0 }, right = { 0, 0 } },
        itemHoverMix = {},
        _hoveredItemKeys = {},
        panelTransforms = { left = nil, right = nil },
        _drawMouseX = 0,
        _drawMouseY = 0,
        _activeRegionSpace = "screen",
        _activeCanvasTransform = nil,
        _backdropCaptured = false,
        _frostedActive = false,
        fx = ArmoryFX.new(),
        staticFrame = nil,
        hitRegions = {},
        exitModal = nil,
        specMode = "full",
        localFonts = nil,
        localFontScale = nil,
        localFontId = nil,
        meshes = nil,
        simCache = nil,
        techTree = TechTree.new(),
        techTreeUI = nil,
        techTreeProgress = 0,
        techTreeMix = 0,
        lastAssemblyMode = "overview",
    }, ArmoryUI)
end

function ArmoryUI:_ensureFonts(fallbackFonts)
    local scale = math.max(1, Display.fontDpiScale())
    local fontId = Fonts.getFont()
    if self.localFonts and self.localFontScale == scale and self.localFontId == fontId then
        return self.localFonts
    end
    self.localFontScale = scale
    self.localFontId = fontId
    local function mk(size, fb)
        local ok, f = pcall(Fonts.newUIFont, size, scale, fontId)
        if ok and f then
            if f.setLineHeight then
                f:setLineHeight(ArmoryUI.TEXT_LINE_HEIGHT)
            end
            return f
        end
        return fb
    end
    local fb = fallbackFonts or {}
    self.localFonts = {
        micro10 = mk(10, fb.titleMicro or fb.menuSmall),
        spec12  = mk(12, fb.menuSmall or fb.menuBody),
        row13   = mk(13, fb.menuBody or fb.menuSmall),
        title21 = mk(21, fb.titlePrimary or fb.menuTitle),
    }
    return self.localFonts
end

function ArmoryUI:_ensureMeshes()
    if self.meshes then return self.meshes end
    local deep = Theme.colors.bgDeep
    local danger = Theme.colors.danger
    local lightMeshes = Theme.createMenuLightMeshes()
    self.meshes = {
        lightMeshes = lightMeshes,
        leftScrim = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.86 },
            { pos = 0.62, deep[1], deep[2], deep[3], 0.56 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.00 },
        }, true),
        rightScrim = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.00 },
            { pos = 0.36, deep[1], deep[2], deep[3], 0.58 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.86 },
        }, true),
        centerHalo = Theme.createRadialGradientMesh(P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.17, nil, 40),
        planeFill = Theme.createGradientMesh({
            { pos = 0.00, P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.18 },
            { pos = 1.00, P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.06 },
        }, false),
        planeFillFallback = Theme.createGradientMesh({
            { pos = 0.00, P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.78 },
            { pos = 1.00, P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.58 },
        }, false),
        planeHdrWash = Theme.createGradientMesh({
            { pos = 0.00, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.18 },
            { pos = 0.85, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.00 },
            { pos = 1.00, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.00 },
        }, true),
        rowWash = Theme.createGradientMesh({
            { pos = 0.00, P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.76 },
            { pos = 0.45, P.iceGlow[1],   P.iceGlow[2],   P.iceGlow[3],   0.18 },
            { pos = 1.00, P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.08 },
        }, true),
        fadingRule = Theme.createGradientMesh({
            { pos = 0.00, P.railLine[1], P.railLine[2], P.railLine[3], 0.00 },
            { pos = 0.10, P.railLine[1], P.railLine[2], P.railLine[3], 0.28 },
            { pos = 0.90, P.railLine[1], P.railLine[2], P.railLine[3], 0.28 },
            { pos = 1.00, P.railLine[1], P.railLine[2], P.railLine[3], 0.00 },
        }, true),
        sortieWash = Theme.createGradientMesh({
            { pos = 0.00, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.36 },
            { pos = 1.00, P.iceDeep[1], P.iceDeep[2], P.iceDeep[3], 0.14 },
        }, true),
        dangerWash = Theme.createGradientMesh({
            { pos = 0.00, danger[1], danger[2], danger[3], 0.38 },
            { pos = 1.00, danger[1], danger[2], danger[3], 0.10 },
        }, true),
    }
    return self.meshes
end

function ArmoryUI:_syncSlotSelection(inv, preferredSlotId)
    local slot = preferredSlotId and inv:getSlot(preferredSlotId) or nil
    if not slot and self.selectedSlotId then
        slot = inv:getSlot(self.selectedSlotId)
    end
    if not slot then
        slot = inv:findFirstSlotForCategory(self.activeCategory, false) or (inv.slots and inv.slots[1])
    end
    if slot then
        self.selectedSlotId = slot.id
        self.activeCategory = slot.slotType
    else
        self.selectedSlotId = nil
    end
    return slot
end

function ArmoryUI:open(sourceInventory)
    local base = sourceInventory and sourceInventory:clone() or Inventory.newStarter()
    self.baselineInventory = base:clone()
    self.chassisDrafts = {}
    self.chassisDrafts[base.chassisId] = base:clone()

    local ch = ChassisData.get(base.chassisId)
    self.chassisIndex = (ch and ch.index) or 1
    self.viewMode = "overview"
    self.lastAssemblyMode = "overview"
    self.techTreeProgress = 0
    self.techTreeMix = 0
    if not self.techTreeUI then
        self.techTreeUI = TechTreeUI.new(self.techTree)
    end
    self.techTree:ensureChassisInit(base.chassisId)
    self.techTreeUI:onEnter(base.chassisId)
    self.activeCategory = "primary_weapon"
    self.selectedSlotId = nil
    self.selectedPartIndex = 1
    self:_syncSlotSelection(base)
    self.slotScroll = 0
    self.slotScrollTarget = 0
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.hoveredCatalogDef = nil
    self.hoveredSlotId = nil
    self.hoveredUnequip = false
    self.hoveredRegionIndex = nil
    self.exitModal = nil
    self.simCache = nil
    self.openTime = 0
    self.panelHoverMix = { left = 0, right = 0 }
    self.panelLocalCursor = { left = { 0, 0 }, right = { 0, 0 } }
    self.itemHoverMix = {}
    self._hoveredItemKeys = {}
    self:_updateTransforms(0)
    return base
end

function ArmoryUI:activeInventory(inv)
    local ch = ChassisData.list[self.chassisIndex] or ChassisData.getUnlockedDefault()
    if inv and inv.chassisId == ch.id then
        self.chassisDrafts[ch.id] = inv
        return inv
    end
    if self.chassisDrafts[ch.id] then
        return self.chassisDrafts[ch.id]
    end
    local draft = Inventory.new({ chassisId = ch.id })
    self.chassisDrafts[ch.id] = draft
    return draft
end

function ArmoryUI:switchChassis(inv, dir)
    if inv then
        self.chassisDrafts[inv.chassisId] = inv
    end
    local wasTechTree = (self.viewMode == "techtree")
    self.viewMode = wasTechTree and "techtree" or "overview"
    self.hoveredCatalogDef = nil
    self.hoveredSlotId = nil
    self.hoveredUnequip = false
    self.simCache = nil
    self.slotScroll = 0
    self.slotScrollTarget = 0
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.chassisIndex = ChassisData.nextIndex(self.chassisIndex, dir)
    local ch = ChassisData.list[self.chassisIndex]
    local nextInv = self.chassisDrafts[ch.id]
    if not nextInv then
        nextInv = Inventory.new({ chassisId = ch.id })
        self.chassisDrafts[ch.id] = nextInv
    end
    self.selectedSlotId = nil
    self:_syncSlotSelection(nextInv)
    if wasTechTree and self.techTreeUI then
        self.techTreeUI:onChassisChanged(ch.id)
    end
    Sfx.play("ui_click")
    return nextInv
end

function ArmoryUI:setViewMode(inv, nextMode)
    local activeInv = self:activeInventory(inv)
    if nextMode == self.viewMode then
        return activeInv
    end
    if self.viewMode ~= "techtree" then
        self.lastAssemblyMode = self.viewMode
    end
    self.viewMode = nextMode
    if nextMode == "techtree" then
        if not self.techTreeUI then
            self.techTreeUI = TechTreeUI.new(self.techTree)
        end
        self.techTreeUI:onEnter(activeInv.chassisId)
    else
        if self.techTreeUI then
            self.techTreeUI:cancelHold()
            self.techTreeUI.isPanning = false
        end
    end
    Sfx.play("ui_click")
    return activeInv
end

function ArmoryUI:_enterPartSelect(inv, slot)
    if not slot then return end
    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    if ch and ch.locked then
        Sfx.play("ui_error")
        return
    end
    self.selectedSlotId = slot.id
    self.activeCategory = slot.slotType
    self.viewMode = "parts"
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.hoveredCatalogDef = nil
    self.hoveredUnequip = false
    self.selectedPartIndex = 1
    local defs = ModulesData.getByCategory(slot.slotType)
    if slot.module then
        for i, d in ipairs(defs) do
            if d.id == slot.module.defId then
                self.selectedPartIndex = i
                break
            end
        end
    end
    self.simCache = nil
    Sfx.play("ui_click")
end

function ArmoryUI:_stepSlot(inv, dir)
    local slots = inv.slots or {}
    if #slots == 0 then return end
    local curIdx = 1
    for i, s in ipairs(slots) do
        if s.id == self.selectedSlotId then
            curIdx = i
            break
        end
    end
    local nextIdx = ((curIdx - 1 + (dir < 0 and -1 or 1)) % #slots) + 1
    local nextSlot = slots[nextIdx]
    self.selectedSlotId = nextSlot.id
    self.activeCategory = nextSlot.slotType
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.hoveredCatalogDef = nil
    self.hoveredUnequip = false
    self.selectedPartIndex = 1
    self.simCache = nil
    Sfx.play("ui_hover")
end

function ArmoryUI:addRegion(x, y, w, h, action)
    self.hitRegions[#self.hitRegions + 1] = {
        x = x,
        y = y,
        w = w,
        h = h,
        action = action,
        space = self._activeRegionSpace or "screen",
    }
end

function ArmoryUI:_updateTransforms(dt)
    local vw, vh = Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT
    local mx = self.mouseX or (vw * 0.5)
    local my = self.mouseY or (vh * 0.5)
    local nx = Theme.clamp((mx / vw) * 2 - 1, -1, 1)
    local ny = Theme.clamp((my / vh) * 2 - 1, -1, 1)
    self.targetParallaxX = -nx
    self.targetParallaxY = -ny

    if dt and dt > 0 then
        self.parallaxX = Theme.expLerp(self.parallaxX, self.targetParallaxX, 6.0, dt)
        self.parallaxY = Theme.expLerp(self.parallaxY, self.targetParallaxY, 6.0, dt)
    end

    local pad = 6
    local leftHover = (not self.exitModal) and pointInRect(mx, my,
        LEFT_PANEL_RECT.x - pad, LEFT_PANEL_RECT.y - pad,
        LEFT_PANEL_RECT.w + pad * 2, LEFT_PANEL_RECT.h + pad * 2)
    local rightHover = (not self.exitModal) and pointInRect(mx, my,
        RIGHT_PANEL_RECT.x - pad, RIGHT_PANEL_RECT.y - pad,
        RIGHT_PANEL_RECT.w + pad * 2, RIGHT_PANEL_RECT.h + pad * 2)

    local targetL = leftHover and 1 or 0
    local targetR = rightHover and 1 or 0
    local targetLocLX, targetLocLY = 0, 0
    if leftHover then
        targetLocLX = Theme.clamp(((mx - LEFT_PANEL_RECT.x) / LEFT_PANEL_RECT.w) * 2 - 1, -1, 1)
        targetLocLY = Theme.clamp(((my - LEFT_PANEL_RECT.y) / LEFT_PANEL_RECT.h) * 2 - 1, -1, 1)
    end
    local targetLocRX, targetLocRY = 0, 0
    if rightHover then
        targetLocRX = Theme.clamp(((mx - RIGHT_PANEL_RECT.x) / RIGHT_PANEL_RECT.w) * 2 - 1, -1, 1)
        targetLocRY = Theme.clamp(((my - RIGHT_PANEL_RECT.y) / RIGHT_PANEL_RECT.h) * 2 - 1, -1, 1)
    end

    if dt and dt > 0 then
        self.panelHoverMix.left = Theme.expLerp(self.panelHoverMix.left or 0, targetL, 10.0, dt)
        self.panelHoverMix.right = Theme.expLerp(self.panelHoverMix.right or 0, targetR, 10.0, dt)
        self.panelLocalCursor.left[1] = Theme.expLerp(self.panelLocalCursor.left[1] or 0, targetLocLX, 9.0, dt)
        self.panelLocalCursor.left[2] = Theme.expLerp(self.panelLocalCursor.left[2] or 0, targetLocLY, 9.0, dt)
        self.panelLocalCursor.right[1] = Theme.expLerp(self.panelLocalCursor.right[1] or 0, targetLocRX, 9.0, dt)
        self.panelLocalCursor.right[2] = Theme.expLerp(self.panelLocalCursor.right[2] or 0, targetLocRY, 9.0, dt)
    end

    local introP = Theme.clamp((self.openTime or 0) / math.max(0.01, ArmoryFX.CONFIG.introDuration), 0, 1)
    self.panelTransforms.left = ArmoryFX.computePanelTransform("left", LEFT_PANEL_RECT, {
        hoverMix = self.panelHoverMix.left or 0,
        introP = introP,
        parallaxX = self.parallaxX,
        parallaxY = self.parallaxY,
        localNx = self.panelLocalCursor.left[1] or 0,
        localNy = self.panelLocalCursor.left[2] or 0,
    })
    self.panelTransforms.right = ArmoryFX.computePanelTransform("right", RIGHT_PANEL_RECT, {
        hoverMix = self.panelHoverMix.right or 0,
        introP = introP,
        parallaxX = self.parallaxX,
        parallaxY = self.parallaxY,
        localNx = self.panelLocalCursor.right[1] or 0,
        localNy = self.panelLocalCursor.right[2] or 0,
    })
end

function ArmoryUI:_itemHover(key, isHovered)
    if isHovered then
        self._hoveredItemKeys[key] = true
    end
    local v = self.itemHoverMix[key]
    if v == nil then
        return isHovered and 1 or 0
    end
    return v
end

function ArmoryUI:_getStaticFrame()
    if self.staticFrame then
        return self.staticFrame
    end
    local neutralOpts = {
        hoverMix = 0,
        introP = 1,
        parallaxX = 0,
        parallaxY = 0,
        localNx = 0,
        localNy = 0,
    }
    local tLeft = ArmoryFX.computePanelTransform("left", LEFT_PANEL_RECT, neutralOpts)
    local tRight = ArmoryFX.computePanelTransform("right", RIGHT_PANEL_RECT, neutralOpts)

    local lineGap = 8
    local topLineVY = LEFT_PANEL_RECT.y - lineGap
    local botLineVY = LEFT_PANEL_RECT.y + LEFT_PANEL_RECT.h + lineGap

    local lt0x, lt0y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x, topLineVY)
    local lt1x, lt1y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x + LEFT_PANEL_RECT.w, topLineVY)
    local rt0x, rt0y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x, topLineVY)
    local rt1x, rt1y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w, topLineVY)

    local lb0x, lb0y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x, botLineVY)
    local lb1x, lb1y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x + LEFT_PANEL_RECT.w, botLineVY)
    local rb0x, rb0y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x, botLineVY)
    local rb1x, rb1y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w, botLineVY)

    local midTopY = math.floor((lt1y + rt0y) * 0.5) + 0.5
    local dyLT = midTopY - lt1y
    local dyRT = midTopY - rt0y
    local topPts = { lt0x, lt0y + dyLT, lt1x, midTopY, rt0x, midTopY, rt1x, rt1y + dyRT }

    local midBotY = math.floor((lb1y + rb0y) * 0.5) + 0.5
    local dyLB = midBotY - lb1y
    local dyRB = midBotY - rb0y
    local botPts = { lb0x, lb0y + dyLB, lb1x, midBotY, rb0x, midBotY, rb1x, rb1y + dyRB }

    self.staticFrame = {
        leftTransform = tLeft,
        rightTransform = tRight,
        topLineVY = topLineVY,
        botLineVY = botLineVY,
        midTopY = midTopY,
        midBotY = midBotY,
        leftInnerX = lt1x,
        rightInnerX = rt0x,
        leftTopSlope = (lt1y - lt0y) / (lt1x - lt0x),
        rightTopSlope = (rt1y - rt0y) / (rt1x - rt0x),
        rightBotSlope = (rb1y - rb0y) / (rb1x - rb0x),
        topPts = topPts,
        botPts = botPts,
    }
    return self.staticFrame
end

function ArmoryUI:_screenToPanel(space, sx, sy)
    if space == "left" and self.panelTransforms.left and self._frostedActive then
        return ArmoryFX.unprojectPoint(self.panelTransforms.left, sx, sy)
    elseif space == "right" and self.panelTransforms.right and self._frostedActive then
        return ArmoryFX.unprojectPoint(self.panelTransforms.right, sx, sy)
    elseif space == "rightStatic" and self._frostedActive then
        return ArmoryFX.unprojectPoint(self:_getStaticFrame().rightTransform, sx, sy)
    end
    return sx, sy
end

function ArmoryUI:_applyListScissor(listX, listY, listW, listH, padX, padY)
    local g = love.graphics
    padX = padX or 0
    padY = padY or 0
    if self._activeCanvasTransform then
        local ct = self._activeCanvasTransform
        g.intersectScissor(
            (listX - padX - ct.ox) * ct.scale,
            (listY - padY - ct.oy) * ct.scale,
            (listW + padX * 2) * ct.scale,
            (listH + padY * 2) * ct.scale
        )
    else
        local sx, sy, sw, sh = Display.virtualRectToWindow(listX - padX, listY - padY, listW + padX * 2, listH + padY * 2)
        g.intersectScissor(sx, sy, sw, sh)
    end
end

function ArmoryUI:_ensureHoveredVisible(scrollKey, targetKey, maxScroll, listY, listH, itemY, itemH, itemKey)
    if (self._wheelScrollCooldown or 0) > 0 or (maxScroll or 0) <= 0 then
        return
    end
    local curScroll = self[scrollKey] or 0
    local overflowTop = listY - itemY
    local overflowBot = (itemY + itemH) - (listY + listH)
    if overflowTop > 0.05 then
        self[targetKey] = Theme.clamp(curScroll - overflowTop, 0, maxScroll)
    elseif overflowBot > 0.05 then
        self[targetKey] = Theme.clamp(curScroll + overflowBot, 0, maxScroll)
    elseif self._autoScrollHoveredKey ~= itemKey then
        self[targetKey] = curScroll
    end
    self._autoScrollHoveredKey = itemKey
end

function ArmoryUI:getBackgroundParallax()
    local cfg = ArmoryFX.CONFIG
    return (self.parallaxX or 0) * cfg.bgParallaxX, (self.parallaxY or 0) * cfg.bgParallaxY
end

function ArmoryUI:beginBackdropCapture(vpW, vpH)
    if not self.fx then return false end
    local canvas = self.fx:ensureBackdropCanvas(vpW, vpH)
    if not canvas then return false end
    local g = love.graphics
    g.push("all")
    g.setCanvas(canvas)
    g.origin()
    g.setScissor()
    g.clear(0.010, 0.018, 0.040, 1)
    self._backdropCaptured = true
    return true
end

function ArmoryUI:endBackdropCapture()
    if self._backdropCaptured then
        love.graphics.pop()
    end
end

function ArmoryUI:update(dt)
    if dt and dt > 0 then
        self.time = self.time + dt
        self.openTime = self.openTime + dt
        self._wheelScrollCooldown = math.max(0, (self._wheelScrollCooldown or 0) - dt)
        self:_updateTransforms(dt)

        local targetProgress = (self.viewMode == "techtree") and 1 or 0
        local curProgress = self.techTreeProgress or 0
        local rate = dt / 0.42
        if curProgress < targetProgress then
            curProgress = math.min(targetProgress, curProgress + rate)
        elseif curProgress > targetProgress then
            curProgress = math.max(targetProgress, curProgress - rate)
        end
        self.techTreeProgress = curProgress
        self.techTreeMix = Theme.easeInCubic(curProgress)
        if self.techTreeUI then
            local ch = ChassisData.list[self.chassisIndex] or ChassisData.getUnlockedDefault()
            self.techTreeUI:update(dt, ch and ch.id or ChassisData.DEFAULT_ID, self.viewMode == "techtree" and not self.exitModal)
        end

        for _, pair in ipairs({
            { "slotScroll", "slotScrollTarget", "slotMaxScroll" },
            { "catalogScroll", "catalogScrollTarget", "catalogMaxScroll" },
        }) do
            local sKey, tKey, mKey = pair[1], pair[2], pair[3]
            local maxS = self[mKey] or 0
            local target = Theme.clamp(self[tKey] or 0, 0, maxS)
            self[tKey] = target
            local cur = self[sKey] or 0
            if math.abs(target - cur) <= 0.35 then
                self[sKey] = target
            else
                self[sKey] = Theme.clamp(Theme.expLerp(cur, target, 24, dt), 0, maxS)
            end
        end

        local hovered = self._hoveredItemKeys or {}
        for k in pairs(hovered) do
            local cur = self.itemHoverMix[k] or 0
            self.itemHoverMix[k] = Theme.expLerp(cur, 1, 15, dt)
        end
        for k, cur in pairs(self.itemHoverMix) do
            if not hovered[k] then
                local nxt = Theme.expLerp(cur, 0, 11, dt)
                if nxt < 0.002 then
                    self.itemHoverMix[k] = nil
                else
                    self.itemHoverMix[k] = nxt
                end
            end
        end
    end
end

function ArmoryUI:_buildCatalogModules()
    return ModulesData.getByCategory(self.activeCategory)
end

function ArmoryUI:_extractMetrics(inv, build)
    local weaponCount = 0
    local fireRate = 0
    local totalSockets = 0

    for _, slot in ipairs(inv.slots or {}) do
        local mod = slot.module
        if mod and mod.def then
            totalSockets = totalSockets + (mod.maxSockets or mod.def.maxSockets or 0)
            if Inventory.isWeaponModule(mod) then
                weaponCount = weaponCount + 1
                local iv = mod.def.fireInterval or 0
                if iv > 0 then fireRate = fireRate + 1 / iv end
            end
        end
    end
    if build and build.weaponModules then
        weaponCount = #build.weaponModules
        fireRate = 0
        for _, mCfg in ipairs(build.weaponModules) do
            local iv = mCfg.fireInterval or 0
            if iv > 0 then
                fireRate = fireRate + 1 / iv
            end
        end
    end

    local continuousDrain = (build.thrustBatteryCost or 0) + (build.shieldRegenBatteryCost or 0) + (build.passiveBatteryDrain or 0)
    local recharge = build.batteryRecharge or 0
    return {
        maxHull = build.maxHull or 0,
        maxArmor = build.maxArmor or 0,
        maxShield = build.maxShield or 0,
        shieldRegen = build.shieldRegen or 0,
        shieldRegenDelay = build.shieldRegenDelay or Inventory.BASE_SHIELD_REGEN_DELAY,
        weaponCount = weaponCount,
        fireRate = fireRate,
        maxDps = Inventory.computeBuildDps(build),
        maxWeaponBatteryCost = build.maxWeaponBatteryCost or 0,
        totalSockets = totalSockets,
        maxSpeed = build.maxSpeed or 0,
        boostSpeed = build.boostSpeed or 0,
        boostDuration = build.boostDuration or 0,
        turnSpeed = build.turnSpeed or 0,
        brake = build.brake or 0,
        thrust = build.thrust or 0,
        maxBattery = build.usableMaxBattery or build.maxBattery or 0,
        batteryRecharge = recharge,
        boostCost = build.boostCost or 0,
        continuousDrain = continuousDrain,
        netSupply = recharge - continuousDrain,
        peakCost = build.maxSingleActionBatteryCost or 0,
        totalWeight = build.totalWeight or 0,
        chassisWeight = build.chassisWeight or 0,
        weightStatus = build.weightStatus or "normal",
        weightPct = build.weightPct or 0,
        weightWarnLimit = build.weightWarnLimit or 0,
        weightMaxLimit = build.weightMaxLimit or 0,
        usedSlots = inv:equippedSlotCount(),
        totalSlots = inv:totalSlotCount(),
    }
end

function ArmoryUI:_computeCompareMetrics(activeInv)
    if self.viewMode ~= "parts" then return nil end
    local ch = activeInv.chassis or ChassisData.get(activeInv.chassisId)
    if ch and ch.locked then return nil end

    local selectedSlot = self.selectedSlotId and activeInv:getSlot(self.selectedSlotId) or nil
    if not selectedSlot then return nil end

    local simMode, simTargetDef = nil, nil
    if self.hoveredUnequip and selectedSlot.module then
        simMode = "unequip"
    elseif self.hoveredCatalogDef and self.hoveredCatalogDef.category == selectedSlot.slotType then
        local currentDefId = selectedSlot.module and selectedSlot.module.defId or nil
        if currentDefId ~= self.hoveredCatalogDef.id then
            simMode = "equip"
            simTargetDef = self.hoveredCatalogDef
        end
    end

    if not simMode then
        return nil
    end

    local sigParts = { tostring(activeInv.chassisId or "") }
    for _, slot in ipairs(activeInv.slots or {}) do
        sigParts[#sigParts + 1] = slot.id .. "=" .. tostring(slot.module and slot.module.defId or "")
    end
    local simKey = simMode .. ":" .. selectedSlot.id .. ":" .. tostring(simTargetDef and simTargetDef.id or "none")
    local fullKey = table.concat(sigParts, ";") .. "|" .. simKey

    if self.simCache and self.simCache.key == fullKey then
        return self.simCache.metrics
    end

    local simInv = activeInv:clone()
    if simMode == "unequip" then
        simInv:unequipModule(selectedSlot.id)
    else
        simInv:equipModule(selectedSlot.id, simTargetDef.id)
    end
    local simBuild = simInv:computeBuild(false)
    local metrics = self:_extractMetrics(simInv, simBuild)
    self.simCache = { key = fullKey, metrics = metrics }
    return metrics
end

function ArmoryUI:_drawHeader(inv, fonts, width, isValid)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local sf = self:_getStaticFrame()

    -- Static concave top divider line & glowing corner joint nodes
    Theme.setColor(P.railLine, 0.28)
    g.setLineWidth(1)
    g.line((table.unpack or unpack)(sf.topPts))
    if m and m.lightMeshes and m.lightMeshes.flareHalo then
        g.setBlendMode("add")
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.leftInnerX, sf.midTopY, 5, 5, 0.48)
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.rightInnerX, sf.midTopY, 5, 5, 0.48)
        g.setBlendMode("alpha")
    end
    Theme.setColor(P.iceWhite, 0.88)
    g.circle("fill", sf.leftInnerX, sf.midTopY, 1.4)
    g.circle("fill", sf.rightInnerX, sf.midTopY, 1.4)

    -- Tilted top-left ARMORY title aligned with the top-left panel slope
    do
        local fTitle = self.localFonts.title21
        local titleText = "ARMORY"
        local titleW = fTitle:getWidth(titleText) + 8
        local titleH = fTitle:getHeight()
        local titleX = LEFT_PANEL_RECT.x
        local titleY = sf.topLineVY - 8 - titleH

        local function drawHeaderTitleContent()
            g.setFont(fTitle)
            Theme.setColor(P.iceWhite, 0.96)
            g.print(titleText, titleX, titleY)
        end

        if self._frostedActive and self.fx then
            local margin = 12
            local ox, oy = titleX - margin, titleY - margin
            local cw, ch = titleW + margin * 2, titleH + margin * 2
            local canvas, pScale = self.fx:ensureAuxCanvas("headerTitleCanvas", cw, ch)
            if canvas then
                g.push("all")
                g.setCanvas(canvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(-ox, -oy)
                drawHeaderTitleContent()
                g.pop()
                self.fx:drawPerspectiveCanvas(sf.leftTransform, canvas, ox, oy, cw, ch, 1)
            else
                drawHeaderTitleContent()
            end
        else
            g.push()
            g.translate(titleX, titleY + titleH)
            g.shear(0, sf.leftTopSlope)
            g.translate(-titleX, -(titleY + titleH))
            drawHeaderTitleContent()
            g.pop()
        end
    end

    -- Tilted Save & Exit CTA aligned with the top-right panel slope
    local exitW, exitH = 168, 32
    local exitX = RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w - exitW
    local exitY = sf.topLineVY - 6 - exitH

    local function drawExitButtonContent(hmExit)
        local pushedExit = pushItemTransform(exitX, exitY, exitW, exitH, hmExit, { scaleAmp = 0.036 })
        if isValid then
            if m and m.sortieWash then
                Theme.drawGradientRect(m.sortieWash, exitX, exitY, exitW, exitH, Theme.lerp(0.92, 1.30, hmExit))
            end
            Theme.setColor(hmExit > 0.2 and P.iceWhite or P.iceBright, Theme.lerp(0.72, 0.98, hmExit))
            g.setLineWidth(1)
            g.rectangle("line", exitX + 0.5, exitY + 0.5, exitW - 1, exitH - 1, 2, 2)
            Theme.setColor(P.iceWhite, 0.98)
            g.rectangle("fill", exitX, exitY, 3, exitH)
            if m and m.lightMeshes then
                Theme.drawMenuLightFlare(m.lightMeshes, exitX + 1.5, exitY + exitH * 0.5, {
                    haloRx = 14, haloRy = 14, outerAlpha = 0.34 + 0.26 * hmExit,
                    innerRx = 6, innerRy = 8, innerAlpha = 0.50 + 0.25 * hmExit,
                    coreRx = 2.6, coreRy = 3.5, coreAlpha = 0.72 + 0.22 * hmExit,
                    horizW = 24, horizH = 2.0, horizAlpha = 0.36 + 0.26 * hmExit,
                    vertW = 2.0, vertH = 26, vertAlpha = 0.52 + 0.25 * hmExit,
                })
            end
        else
            if m and m.dangerWash then
                Theme.drawGradientRect(m.dangerWash, exitX, exitY, exitW, exitH, Theme.lerp(0.95, 1.25, hmExit))
            end
            Theme.setColor(c.dangerBright, Theme.lerp(0.78, 0.98, hmExit))
            g.setLineWidth(1)
            g.rectangle("line", exitX + 0.5, exitY + 0.5, exitW - 1, exitH - 1, 2, 2)
            Theme.setColor(c.dangerBright, 0.98)
            g.rectangle("fill", exitX, exitY, 3, exitH)
        end
        g.setFont(fSpec)
        Theme.setColor(isValid and P.iceWhite or c.dangerSelectedText, 1)
        local exitLabel = isValid and I18n.t("armory.btn.saveExit") or I18n.t("armory.btn.cannotSortie")
        g.printf(exitLabel, exitX + 4, exitY + math.floor((exitH - fSpec:getHeight()) * 0.5), exitW - 4, "center")
        if pushedExit then g.pop() end
    end

    if self._frostedActive and self.fx then
        local mx, my = self:_screenToPanel("rightStatic", self.mouseX, self.mouseY)
        local hoverExit = (not self.exitModal) and pointInRect(mx, my, exitX, exitY, exitW, exitH)
        local hmExit = self:_itemHover("btn:exit", hoverExit)

        local margin = 20
        local ox, oy = exitX - margin, exitY - margin
        local cw, ch = exitW + margin * 2, exitH + margin * 2
        local canvas, pScale = self.fx:ensureAuxCanvas("headerActionCanvas", cw, ch)
        if canvas then
            g.push("all")
            g.setCanvas(canvas)
            g.origin()
            g.setScissor()
            g.clear(0, 0, 0, 0)
            g.scale(pScale, pScale)
            g.translate(-ox, -oy)
            drawExitButtonContent(hmExit)
            g.pop()
            self.fx:drawPerspectiveCanvas(sf.rightTransform, canvas, ox, oy, cw, ch, 1)
        else
            drawExitButtonContent(hmExit)
        end

        local prevSpace = self._activeRegionSpace
        self._activeRegionSpace = "rightStatic"
        self:addRegion(exitX, exitY, exitW, exitH, { type = "saveAndExit" })
        self._activeRegionSpace = prevSpace
    else
        local hoverExit = (not self.exitModal) and pointInRect(self._drawMouseX, self._drawMouseY, exitX, exitY, exitW, exitH)
        local hmExit = self:_itemHover("btn:exit", hoverExit)
        g.push()
        g.translate(exitX + exitW, exitY + exitH)
        g.shear(0, sf.rightTopSlope)
        g.translate(-(exitX + exitW), -(exitY + exitH))
        drawExitButtonContent(hmExit)
        g.pop()
        self:addRegion(exitX, exitY, exitW, exitH, { type = "saveAndExit" })
    end

    -- Top-center Dual Mode Tabs ([ ASSEMBLY ] | [ TECH TREE ]) aligned along midTopY
    do
        local isTech = (self.viewMode == "techtree")
        local unlockedCnt = self.techTree and inv and self.techTree:getUnlockedCount(inv.chassisId) or 0
        local techLabel = I18n.t("armory.tab.techTree")
        if unlockedCnt > 0 then
            techLabel = string.format("%s  ◈ %d", techLabel, unlockedCnt)
        end
        local tabs = {
            { id = "assembly", mode = self.lastAssemblyMode or "overview", label = I18n.t("armory.tab.assembly"), active = not isTech },
            { id = "techtree", mode = "techtree", label = techLabel, active = isTech },
        }
        g.setFont(fSpec)
        local tabH = 28
        local tabGap = 10
        local totalTabW = 0
        for i, tab in ipairs(tabs) do
            tab.w = math.max(134, fSpec:getWidth(tab.label) + 32)
            totalTabW = totalTabW + tab.w + (i < #tabs and tabGap or 0)
        end
        local centerMidX = (sf.leftInnerX + sf.rightInnerX) * 0.5
        local curTabX = math.floor(centerMidX - totalTabW * 0.5)
        local tabY = math.floor(sf.midTopY - tabH - 6)

        for _, tab in ipairs(tabs) do
            local hover = (not self.exitModal) and pointInRect(self._drawMouseX, self._drawMouseY, curTabX, tabY, tab.w, tabH)
            local hm = self:_itemHover("tab:" .. tab.id, hover)
            local pushed = pushItemTransform(curTabX, tabY, tab.w, tabH, hm, { scaleAmp = 0.032 })

            if tab.active then
                if m and m.sortieWash then
                    Theme.drawGradientRect(m.sortieWash, curTabX, tabY, tab.w, tabH, Theme.lerp(0.95, 1.25, hm))
                else
                    g.setColor(P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.88)
                    g.rectangle("fill", curTabX, tabY, tab.w, tabH, 2, 2)
                end
                Theme.setColor(P.iceWhite, Theme.lerp(0.82, 0.98, hm))
            else
                g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], Theme.lerp(0.68, 0.88, hm))
                g.rectangle("fill", curTabX, tabY, tab.w, tabH, 2, 2)
                Theme.setColor(hm > 0.2 and P.iceBright or P.railLine, Theme.lerp(0.32, 0.78, hm))
            end

            g.setLineWidth(1)
            g.rectangle("line", curTabX + 0.5, tabY + 0.5, tab.w - 1, tabH - 1, 2, 2)

            if tab.active then
                Theme.setColor(P.iceWhite, 0.98)
                g.rectangle("fill", curTabX, tabY, 3, tabH)
                if m and m.lightMeshes then
                    Theme.drawMenuLightFlare(m.lightMeshes, curTabX + 1.5, tabY + tabH * 0.5, {
                        haloRx = 12, haloRy = 12, outerAlpha = 0.34,
                        innerRx = 5, innerRy = 6, innerAlpha = 0.50,
                        coreRx = 2.2, coreRy = 2.8, coreAlpha = 0.75,
                        horizW = 20, horizH = 1.6, horizAlpha = 0.36,
                        vertW = 1.6, vertH = 22, vertAlpha = 0.48,
                    })
                end
            end

            g.setFont(fSpec)
            Theme.setColor(tab.active and P.iceWhite or (hm > 0.2 and P.iceBright or c.textMuted), tab.active and 1 or 0.92)
            g.printf(tab.label, curTabX + 3, tabY + math.floor((tabH - fSpec:getHeight()) * 0.5), tab.w - 3, "center")

            if pushed then g.pop() end
            self:addRegion(curTabX, tabY, tab.w, tabH, { type = "switchModeTab", mode = tab.mode })
            curTabX = curTabX + tab.w + tabGap
        end

        -- Compact centered chassis switcher visible while inside Tech Tree
        local progress = self.techTreeProgress or 0
        if progress > 0.35 and inv then
            local swAlpha = Theme.smoothstep(0.35, 0.92, progress)
            local ch = inv.chassis or ChassisData.get(inv.chassisId)
            local swW, swH = 310, 28
            local swX = math.floor(centerMidX - swW * 0.5)
            local swY = math.floor(sf.midTopY + 10)
            local navW, navH = 24, 20
            local prevX = swX + 6
            local nextX = swX + swW - 6 - navW
            local navY = swY + math.floor((swH - navH) * 0.5)

            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.78 * swAlpha)
            g.rectangle("fill", swX, swY, swW, swH, 2, 2)
            Theme.setColor(P.iceGlow, 0.32 * swAlpha)
            g.setLineWidth(1)
            g.rectangle("line", swX + 0.5, swY + 0.5, swW - 1, swH - 1, 2, 2)

            for _, nav in ipairs({ { x = prevX, dir = -1 }, { x = nextX, dir = 1 } }) do
                local hover = (not self.exitModal) and pointInRect(self._drawMouseX, self._drawMouseY, nav.x, navY, navW, navH)
                local hmNav = self:_itemHover("techChassis" .. (nav.dir < 0 and "Prev" or "Next"), hover)
                local pushed = pushItemTransform(nav.x, navY, navW, navH, hmNav, { scaleAmp = 0.06 })
                if hmNav > 0.02 then
                    Theme.setColor(P.iceGlow, 0.25 * hmNav * swAlpha)
                    g.rectangle("fill", nav.x, navY, navW, navH, 2, 2)
                end
                Theme.setColor(hmNav > 0.2 and P.iceBright or P.iceGlow, Theme.lerp(0.32, 0.92, hmNav) * swAlpha)
                g.rectangle("line", nav.x + 0.5, navY + 0.5, navW - 1, navH - 1, 2, 2)
                Theme.setColor(P.iceWhite, 0.94 * swAlpha)
                g.setLineWidth(1.4)
                drawChevron(nav.x + navW * 0.5, navY + navH * 0.5, 4.0, nav.dir)
                if pushed then g.pop() end
                self:addRegion(nav.x, navY, navW, navH, { type = "switchChassis", dir = nav.dir })
            end

            local titleStr = string.format("%s · %s  (%02d/%02d)", ch.code or "STR", ChassisData.getName(ch), self.chassisIndex, #ChassisData.list)
            g.setFont(fMicro)
            Theme.setColor(ch.locked and c.textMuted or P.iceWhite, 0.95 * swAlpha)
            g.printf(titleStr, swX + navW + 10, swY + math.floor((swH - fMicro:getHeight()) * 0.5), swW - (navW + 10) * 2, "center")
        end
    end
end

function ArmoryUI:_drawOverviewLeft(inv, summary)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = LEFT_OVERVIEW_TOP_RECT.x, LEFT_OVERVIEW_TOP_RECT.y, LEFT_OVERVIEW_TOP_RECT.w, LEFT_OVERVIEW_TOP_RECT.h
    local ch = inv.chassis or ChassisData.get(inv.chassisId)

    drawGlassPlane(self, px, py, pw, ph, "ASSEMBLY", nil)

    -- 1. AC6 Chassis Selector Strip inside top of Assembly column
    local swY, swH = py + 32, 34
    local navW, navH = 26, 24
    local prevX, nextX = px + 10, px + pw - 10 - navW
    local navY = swY + math.floor((swH - navH) * 0.5)

    g.setColor(0.024, 0.055, 0.095, 0.65)
    g.rectangle("fill", px + 8, swY, pw - 16, swH, 2, 2)
    Theme.setColor(c.accent, 0.24)
    g.setLineWidth(1)
    g.rectangle("line", px + 8.5, swY + 0.5, pw - 17, swH - 1, 2, 2)

    local mx, my = self._drawMouseX, self._drawMouseY
    for _, nav in ipairs({ { x = prevX, dir = -1 }, { x = nextX, dir = 1 } }) do
        local hover = (not self.exitModal) and pointInRect(mx, my, nav.x, navY, navW, navH)
        local hmNav = self:_itemHover("btn:chassis" .. (nav.dir < 0 and "Prev" or "Next"), hover)
        local pushed = pushItemTransform(nav.x, navY, navW, navH, hmNav, { scaleAmp = 0.06 })
        if hmNav > 0.02 then
            Theme.setColor(P.iceGlow, 0.28 * hmNav)
            g.rectangle("fill", nav.x, navY, navW, navH, 2, 2)
        end
        Theme.setColor(hmNav > 0.2 and P.iceBright or P.iceGlow, Theme.lerp(0.34, 0.94, hmNav))
        g.setLineWidth(1)
        g.rectangle("line", nav.x + 0.5, navY + 0.5, navW - 1, navH - 1, 2, 2)
        Theme.setColor(hmNav > 0.2 and P.iceWhite or P.iceBright, 0.96)
        g.setLineWidth(1.5)
        drawChevron(nav.x + navW * 0.5, navY + navH * 0.5, 4.5, nav.dir)
        if pushed then g.pop() end
        self:addRegion(nav.x, navY, navW, navH, { type = "switchChassis", dir = nav.dir })
    end

    local nameStr = ChassisData.getName(ch)
    local idxStr = string.format("%02d/%02d", self.chassisIndex, #ChassisData.list)
    g.setFont(fMicro)
    local iw = fMicro:getWidth(idxStr)
    g.setFont(fRow)
    local nw = fRow:getWidth(nameStr)
    local gapText = 8
    local totalTitleW = nw + gapText + iw
    local tx = math.floor(px + (pw - totalTitleW) * 0.5)

    g.setFont(fRow)
    Theme.setColor(ch.locked and c.textMuted or c.textHero, 0.98)
    g.print(nameStr, tx, swY + math.floor((swH - fRow:getHeight()) * 0.5))
    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.86)
    g.print(idxStr, tx + nw + gapText, swY + math.floor((swH - fMicro:getHeight()) * 0.5))

    -- 2. AC6 Grouped Assembly Slot Tree (UNIT / FRAME / INNER)
    local listX, listY = px + 8, swY + swH + 8
    local listW, listH = pw - 16, (py + ph - 6) - listY
    self.slotListRect = { x = listX, y = listY, w = listW, h = listH }

    local reqCounts = {
        primary_weapon = summary and summary.primaryWeaponCount or inv:countByCategory("primary_weapon"),
        thruster = summary and summary.thrusterCount or inv:countByCategory("thruster"),
        generator = summary and summary.generatorCount or inv:countByCategory("generator"),
    }

    local items = {}
    for _, grp in ipairs(ASSEMBLY_GROUPS) do
        local groupSlots = {}
        for _, slot in ipairs(inv.slots or {}) do
            for _, st in ipairs(grp.slotTypes) do
                if slot.slotType == st then
                    groupSlots[#groupSlots + 1] = slot
                    break
                end
            end
        end
        if #groupSlots > 0 then
            items[#items + 1] = { kind = "group", id = grp.id, label = grp.label }
            for _, s in ipairs(groupSlots) do
                items[#items + 1] = { kind = "slot", slot = s }
            end
        end
    end

    local grpH, rowH, rowGap = 22, 42, 4
    local totalH = 0
    for _, item in ipairs(items) do
        totalH = totalH + (item.kind == "group" and grpH or (rowH + rowGap))
    end
    self.slotMaxScroll = math.max(0, totalH - listH)
    self.slotScroll = Theme.clamp(self.slotScroll, 0, self.slotMaxScroll)
    self.slotScrollTarget = Theme.clamp(self.slotScrollTarget or 0, 0, self.slotMaxScroll)

    g.push("all")
    self:_applyListScissor(listX, listY, listW, listH, 18, 4)

    local drawY = listY - self.slotScroll
    local inList = pointInRect(self._drawMouseX, self._drawMouseY, listX, listY, listW, listH)
    local elevated = {}
    local anyHovered = false

    local function drawSlotRow(slot, rowY, hm)
        local mod = slot.module
        local def = mod and mod.def or nil
        local isMissingReq = (not ch.locked) and slot.required and (reqCounts[slot.slotType] or 0) < 1 and mod == nil
        local isEquipped = (mod ~= nil and def ~= nil)
        local pushed = pushItemTransform(listX, rowY, listW, rowH, hm, {
            scaleAmp = 0.048,
            glideX = 5.5,
            liftY = -1.5,
            shearX = -0.018,
        })

        if not self._frostedActive and hm > 0.02 then
            drawButtonElevationShadow(listX, rowY, listW, rowH, hm)
        end

        if isMissingReq then
            g.setColor(0.14, 0.04, 0.05, 0.56)
            g.rectangle("fill", listX, rowY, listW, rowH, 2, 2)
        else
            local bgAlpha = self._frostedActive and Theme.lerp(0.52, 0.32, hm) or Theme.lerp(0.52, 0.72, hm)
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], bgAlpha)
            g.rectangle("fill", listX, rowY, listW, rowH, 2, 2)
        end

        if hm > 0.05 then
            g.setBlendMode("add")
            Theme.setColor(P.iceGlow, 0.32 * hm)
            g.setLineWidth(2.6)
            g.rectangle("line", listX + 0.5, rowY + 0.5, listW - 1, rowH - 1, 2, 2)
            g.setBlendMode("alpha")
        end

        local borderCol = (hm > 0.2) and P.iceBright or (isMissingReq and c.dangerBright or P.railLine)
        local borderAlpha = (hm > 0.02)
            and Theme.lerp(0.22, 0.96, hm)
            or (isMissingReq and 0.60 or 0.22)
        Theme.setColor(borderCol, borderAlpha)
        g.setLineWidth(1 + 0.6 * hm)
        g.rectangle("line", listX + 0.5, rowY + 0.5, listW - 1, rowH - 1, 2, 2)

        if hm > 0.05 then
            Theme.setColor(P.iceWhite, 0.60 * hm)
            g.setLineWidth(1)
            g.line(listX + 2, rowY + 1, listX + listW - 2, rowY + 1)
        end

        -- Left indicator bar: silver + optical glow for ALL equipped slots
        if isEquipped then
            g.setColor(0.84, 0.90, 0.96, 0.96)
            g.rectangle("fill", listX, rowY, 3.5, rowH)
            g.setColor(0.96, 0.99, 1.00, 0.90)
            g.rectangle("fill", listX + 2.3, rowY + 1, 1.2, rowH - 2)
            if m and m.lightMeshes then
                local flAlpha = 0.62
                Theme.drawMenuLightFlare(m.lightMeshes, listX + 1.5, rowY + rowH * 0.5, {
                    haloRx = 14, haloRy = 16, outerAlpha = 0.30 * flAlpha,
                    innerRx = 6, innerRy = 8, innerAlpha = 0.45 * flAlpha,
                    coreRx = 2.4, coreRy = 3.2, coreAlpha = 0.68 * flAlpha,
                    horizW = 20, horizH = 2.0, horizAlpha = 0.34 * flAlpha,
                    vertW = 2.0, vertH = 24, vertAlpha = 0.48 * flAlpha,
                })
            end
        elseif isMissingReq then
            Theme.setColor(c.dangerBright, 0.92)
            g.rectangle("fill", listX, rowY, 3, rowH)
        end

        -- Left slot badge + thumbnail
        local tagW = 42
        g.setColor(0.032, 0.075, 0.132, 0.78)
        g.rectangle("fill", listX + 8, rowY + 6, tagW, rowH - 12, 2, 2)
        g.setFont(fMicro)
        Theme.setColor((hm > 0.3) and P.iceWhite or P.iceBright, 0.95)
        g.printf(slot.tag, listX + 8, rowY + math.floor((rowH - fMicro:getHeight()) * 0.5), tagW, "center")

        local artX, artY, artSz = listX + tagW + 14, rowY + 7, 28
        g.setColor(0.018, 0.040, 0.072, 0.86)
        g.rectangle("fill", artX, artY, artSz, artSz, 2, 2)
        Theme.setColor(P.iceGlow, Theme.lerp(0.22, 0.55, hm))
        g.rectangle("line", artX + 0.5, artY + 0.5, artSz - 1, artSz - 1, 2, 2)

        local infoX = artX + artSz + 10
        if mod and def then
            local rc = Rarity.getColor(mod.rarity or def.rarity)
            drawModuleArtOrFallback(g, def, artX + artSz * 0.5, artY + artSz * 0.5, artSz, 1 + 0.08 * hm, rc)
            g.setFont(fRow)
            Theme.setColor(P.iceWhite, 0.98)
            g.print(ModulesData.getName(def), infoX, rowY + math.floor((rowH - fRow:getHeight()) * 0.5))

            -- Weight & sockets on right
            g.setFont(fMicro)
            Theme.setColor(c.textMuted, 0.90)
            g.printf(string.format("%dt", def.weight or 0), listX, rowY + 7, listW - 22, "right")
            local sockCount = mod.maxSockets or def.maxSockets or 0
            if sockCount > 0 then
                local sockStartX = listX + listW - 24 - (sockCount - 1) * 7
                drawSocketDiamonds(sockStartX, rowY + 27, sockCount, rc, 0.88, 7, 2.2)
            end
        else
            g.setFont(fSpec)
            if ch.locked then
                Theme.setColor(c.textMuted, 0.55)
                g.print("LOCKED", infoX, rowY + math.floor((rowH - fSpec:getHeight()) * 0.5))
            elseif isMissingReq then
                Theme.setColor(c.dangerText, 0.95)
                g.print(I18n.t("armory.status.required"), infoX, rowY + math.floor((rowH - fSpec:getHeight()) * 0.5))
            else
                Theme.setColor(c.textMuted, 0.65)
                g.print(I18n.t("armory.status.none"), infoX, rowY + math.floor((rowH - fSpec:getHeight()) * 0.5))
            end
        end

        if not ch.locked then
            Theme.setColor((hm > 0.2) and P.iceBright or c.textMuted, (hm > 0.2) and 0.95 or 0.45)
            g.setLineWidth(1.4)
            drawChevron(listX + listW - 10 + hm * 1.5, rowY + rowH * 0.5, 4.0, 1)
        end

        if pushed then g.pop() end
    end

    for _, item in ipairs(items) do
        if item.kind == "group" then
            if drawY + grpH >= listY and drawY <= listY + listH then
                g.setFont(fMicro)
                Theme.setColor(P.iceBright, 0.92)
                g.print(item.id, listX + 4, drawY + 5)
                Theme.setColor(P.railLine, 0.24)
                g.setLineWidth(1)
                g.line(listX + 2, drawY + grpH - 2.5, listX + listW - 2, drawY + grpH - 2.5)
            end
            drawY = drawY + grpH
        else
            local slot = item.slot
            if drawY + rowH >= listY and drawY <= listY + listH then
                local isHovered = (not self.exitModal) and inList and pointInRect(self._drawMouseX, self._drawMouseY, listX, drawY, listW, rowH)
                if isHovered then
                    anyHovered = true
                    self:_ensureHoveredVisible("slotScroll", "slotScrollTarget", self.slotMaxScroll, listY, listH, drawY, rowH, "slot:" .. slot.id)
                end
                local hm = self:_itemHover("slot:" .. slot.id, isHovered)
                if hm > 0.02 then
                    local entry = {
                        slot = slot,
                        y = drawY,
                        hm = hm,
                        listX = listX,
                        listY = listY,
                        listW = listW,
                        listH = listH,
                        rowH = rowH,
                        drawFn = function(e)
                            drawSlotRow(e.slot, e.y, e.hm)
                        end,
                    }
                    if self._frostedActive and self._elevatedLeftCards then
                        self._elevatedLeftCards[#self._elevatedLeftCards + 1] = entry
                    else
                        elevated[#elevated + 1] = entry
                    end
                else
                    drawSlotRow(slot, drawY, hm)
                end

                local visTop = math.max(listY, drawY)
                local visBot = math.min(drawY + rowH, listY + listH)
                if visBot > visTop then
                    self:addRegion(listX, visTop, listW, visBot - visTop, {
                        type = "overviewSlot",
                        slotId = slot.id,
                        slot = slot,
                    })
                end
            end
            drawY = drawY + rowH + rowGap
        end
    end

    if not anyHovered then
        self._autoScrollHoveredKey = nil
    end

    if #elevated > 0 then
        table.sort(elevated, function(a, b) return a.hm < b.hm end)
        for _, entry in ipairs(elevated) do
            drawSlotRow(entry.slot, entry.y, entry.hm)
        end
    end
    g.pop()

    if self.slotMaxScroll > 0 then
        local trackX = px + pw - 5
        local thumbH = math.max(24, listH * (listH / totalH))
        local thumbY = listY + (listH - thumbH) * (self.slotScroll / self.slotMaxScroll)
        g.setColor(0.10, 0.20, 0.28, 0.45)
        g.rectangle("fill", trackX, listY, 3, listH)
        Theme.setColor(c.accent, 0.72)
        g.rectangle("fill", trackX, thumbY, 3, thumbH)
    end
end

function ArmoryUI:_drawOverviewBrief(inv, summary)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = LEFT_OVERVIEW_BRIEF_RECT.x, LEFT_OVERVIEW_BRIEF_RECT.y, LEFT_OVERVIEW_BRIEF_RECT.w, LEFT_OVERVIEW_BRIEF_RECT.h
    local inspectSlotId = self.hoveredSlotId or self.selectedSlotId
    local slot = inspectSlotId and inv:getSlot(inspectSlotId) or nil
    local mod = slot and slot.module or nil
    local def = mod and mod.def or nil

    local rightTag = slot and string.format("[%s] %s", slot.tag, ChassisData.getSlotLabel(slot)) or ""
    drawGlassPlane(self, px, py, pw, ph, "PART BRIEF", rightTag, c.accentBright)

    if not def then
        g.setFont(fSpec)
        Theme.setColor(c.textMuted, 0.85)
        local ch = inv.chassis or ChassisData.get(inv.chassisId)
        local msg = (ch and ch.locked)
            and I18n.t("armory.brief.locked")
            or I18n.t("armory.brief.empty")
        g.printf(msg, px + 14, py + 58, pw - 28, "center")
        return
    end

    local rc = Rarity.getColor(mod.rarity or def.rarity)
    local ax, ay, artSz = px + 12, py + 34, 36
    g.setColor(0.02, 0.045, 0.08, 0.75)
    g.rectangle("fill", ax, ay, artSz, artSz, 2, 2)
    g.setColor(rc[1], rc[2], rc[3], 0.90)
    g.rectangle("fill", ax, ay, 2.5, artSz)
    drawModuleArtOrFallback(g, def, ax + artSz * 0.5, ay + artSz * 0.5, artSz, 1, rc)

    local tx = ax + artSz + 10
    g.setFont(fRow)
    Theme.setColor(c.textHero, 0.98)
    g.print(ModulesData.getName(def), tx, ay + math.floor((artSz - fRow:getHeight()) * 0.5))

    local sockCount = def.maxSockets or 0
    if sockCount > 0 then
        drawSocketDiamonds(px + pw - 14 - (sockCount - 1) * 9, ay + 18, sockCount, rc, 0.90, 9, 2.6)
    end

    local ovPen = (summary and summary.overloadPenalty) or 0
    local rows = buildPartSpecRows(def, ovPen)
    local ry = py + 76
    local rH = 18
    g.setFont(fSpec)
    for i = 1, math.min(2, #rows) do
        local row = rows[i]
        drawColoredSegments(row.kSegments, px + 12, ry, pw - 24, "left", c.textMuted, 0.92, fSpec)
        drawColoredSegments(row.vSegments, px + 12, ry, pw - 24, "right", c.textHero, 0.96, fSpec)
        ry = ry + rH
    end
end

function ArmoryUI:_drawPartSelectList(inv)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = LEFT_PARTS_LIST_RECT.x, LEFT_PARTS_LIST_RECT.y, LEFT_PARTS_LIST_RECT.w, LEFT_PARTS_LIST_RECT.h
    local slot = self:_syncSlotSelection(inv)
    local slotType = slot and slot.slotType or self.activeCategory
    local defs = ModulesData.getByCategory(slotType)

    drawGlassPlane(self, px, py, pw, ph, "PART SELECT", I18n.t("armory.parts.unitsCount", #defs), c.textMuted)

    -- Sub-header bar: Back button + Slot label + Quick slot stepper (< / >)
    local subY, subH = py + 30, 30
    local backW = 94
    local backX = px + 8
    local mx, my = self._drawMouseX, self._drawMouseY
    local hoverBack = (not self.exitModal) and pointInRect(mx, my, backX, subY + 2, backW, subH - 4)
    local hmBack = self:_itemHover("btn:back", hoverBack)
    local pushedBack = pushItemTransform(backX, subY + 2, backW, subH - 4, hmBack, { scaleAmp = 0.045 })
    g.setColor(
        Theme.lerp(P.plateDark[1], P.plateLeft[1], hmBack),
        Theme.lerp(P.plateDark[2], P.plateLeft[2], hmBack),
        Theme.lerp(P.plateDark[3], P.plateLeft[3], hmBack),
        Theme.lerp(0.76, 0.94, hmBack)
    )
    g.rectangle("fill", backX, subY + 2, backW, subH - 4, 2, 2)
    Theme.setColor(hmBack > 0.2 and P.iceBright or P.iceGlow, Theme.lerp(0.38, 0.92, hmBack))
    g.setLineWidth(1)
    g.rectangle("line", backX + 0.5, subY + 2.5, backW - 1, subH - 5, 2, 2)
    Theme.setColor(P.iceBright, 0.96)
    g.setLineWidth(1.4)
    drawChevron(backX + 12, subY + subH * 0.5, 4.2, -1)
    g.setFont(fMicro)
    Theme.setColor(P.iceWhite, 0.96)
    g.print("ASSEMBLY", backX + 22, subY + math.floor((subH - fMicro:getHeight()) * 0.5))
    if pushedBack then g.pop() end
    self:addRegion(backX, subY + 2, backW, subH - 4, { type = "backToOverview" })

    -- Quick slot stepper on right
    local stepW, stepH = 22, subH - 4
    local nextSX = px + pw - 8 - stepW
    local prevSX = nextSX - 4 - stepW
    for _, st in ipairs({ { x = prevSX, dir = -1 }, { x = nextSX, dir = 1 } }) do
        local h = (not self.exitModal) and pointInRect(mx, my, st.x, subY + 2, stepW, stepH)
        local hmSt = self:_itemHover("btn:step" .. (st.dir < 0 and "Prev" or "Next"), h)
        local pushedSt = pushItemTransform(st.x, subY + 2, stepW, stepH, hmSt, { scaleAmp = 0.06 })
        g.setColor(
            Theme.lerp(P.plateDark[1], P.plateLeft[1], hmSt),
            Theme.lerp(P.plateDark[2], P.plateLeft[2], hmSt),
            Theme.lerp(P.plateDark[3], P.plateLeft[3], hmSt),
            Theme.lerp(0.72, 0.92, hmSt)
        )
        g.rectangle("fill", st.x, subY + 2, stepW, stepH, 2, 2)
        Theme.setColor(hmSt > 0.2 and P.iceBright or P.iceGlow, Theme.lerp(0.34, 0.92, hmSt))
        g.rectangle("line", st.x + 0.5, subY + 2.5, stepW - 1, stepH - 1, 2, 2)
        Theme.setColor(hmSt > 0.2 and P.iceWhite or P.iceBright, 0.95)
        drawChevron(st.x + stepW * 0.5, subY + subH * 0.5, 3.8, st.dir)
        if pushedSt then g.pop() end
        self:addRegion(st.x, subY + 2, stepW, stepH, { type = "stepSlot", dir = st.dir })
    end

    if slot then
        g.setFont(fSpec)
        Theme.setColor(P.iceBright, 0.98)
        local slotTitle = string.format("[%s] %s", slot.tag, ChassisData.getSlotLabel(slot))
        g.printf(slotTitle, backX + backW + 6, subY + math.floor((subH - fSpec:getHeight()) * 0.5),
            prevSX - (backX + backW + 12), "center")
    end

    -- Currently equipped strip
    local eqY, eqH = subY + subH + 4, 30
    g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.68)
    g.rectangle("fill", px + 8, eqY, pw - 16, eqH, 2, 2)
    Theme.setColor(P.railLine, 0.22)
    g.rectangle("line", px + 8.5, eqY + 0.5, pw - 17, eqH - 1, 2, 2)

    local curMod = slot and slot.module or nil
    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.88)
    g.print("EQUIPPED", px + 16, eqY + math.floor((eqH - fMicro:getHeight()) * 0.5))
    g.setFont(fSpec)
    if curMod and curMod.def then
        Theme.setColor(P.iceWhite, 0.96)
        g.print(ModulesData.getName(curMod.def), px + 76, eqY + math.floor((eqH - fSpec:getHeight()) * 0.5))

        local unW, unH = 74, 22
        local unX, unY = px + pw - 12 - unW, eqY + math.floor((eqH - unH) * 0.5)
        local hUn = (not self.exitModal) and pointInRect(mx, my, unX, unY, unW, unH)
        local hmUn = self:_itemHover("btn:unequip", hUn)
        local pushedUn = pushItemTransform(unX, unY, unW, unH, hmUn, { scaleAmp = 0.05 })
        g.setColor(Theme.lerp(0.14, 0.34, hmUn), 0.05, 0.07, 0.88)
        g.rectangle("fill", unX, unY, unW, unH, 2, 2)
        Theme.setColor(hmUn > 0.2 and c.dangerBright or c.dangerBorder, 0.88)
        g.rectangle("line", unX + 0.5, unY + 0.5, unW - 1, unH - 1, 2, 2)
        g.setFont(fMicro)
        Theme.setColor(c.dangerSelectedText, 0.98)
        g.printf(I18n.t("armory.parts.unequip"), unX, unY + math.floor((unH - fMicro:getHeight()) * 0.5), unW, "center")
        if pushedUn then g.pop() end
        self:addRegion(unX, unY, unW, unH, { type = "unequipSelectedSlot" })
    else
        Theme.setColor(c.textMuted, 0.65)
        g.print(I18n.t("armory.parts.empty"), px + 76, eqY + math.floor((eqH - fSpec:getHeight()) * 0.5))
    end

    -- Candidate part cards list
    local listX, listY = px + 8, eqY + eqH + 6
    local listW, listH = pw - 16, (py + ph - 6) - (eqY + eqH + 6)
    self.catalogListRect = { x = listX, y = listY, w = listW, h = listH }

    if #defs == 0 then
        self.catalogMaxScroll = 0
        self.catalogScroll = 0
        self.catalogScrollTarget = 0
        g.setFont(fSpec)
        Theme.setColor(c.textSecondary, 0.90)
        local emptyTitle = (slotType == "secondary_weapon")
            and I18n.t("armory.parts.noSecondary")
            or I18n.t("armory.parts.noCategory")
        g.printf(emptyTitle, listX + 12, listY + 86, listW - 24, "center")
        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.80)
        local emptySub = (slotType == "secondary_weapon")
            and I18n.t("armory.parts.noSecondarySub")
            or I18n.t("armory.parts.noCategorySub")
        g.printf(emptySub, listX + 12, listY + 110, listW - 24, "center")
        return
    end

    local eqCounts = {}
    for _, s in ipairs(inv.slots or {}) do
        if s.module then
            eqCounts[s.module.defId] = (eqCounts[s.module.defId] or 0) + 1
        end
    end

    local cardH, cardGap = 58, 6
    local step = cardH + cardGap
    local totalH = #defs * step
    self.catalogMaxScroll = math.max(0, totalH - listH)
    self.catalogScroll = Theme.clamp(self.catalogScroll, 0, self.catalogMaxScroll)
    self.catalogScrollTarget = Theme.clamp(self.catalogScrollTarget or 0, 0, self.catalogMaxScroll)

    g.push("all")
    self:_applyListScissor(listX, listY, listW, listH, 18, 4)

    local drawY = listY - self.catalogScroll
    local inList = pointInRect(self._drawMouseX, self._drawMouseY, listX, listY, listW, listH)
    local elevated = {}
    local anyHovered = false

    local function drawPartCard(idx, def, cardY, hm)
        local rc = Rarity.getColor(def.rarity)
        local isEqHere = curMod ~= nil and curMod.defId == def.id
        local isKeySel = (self.selectedPartIndex == idx)
        local focus = math.max(isEqHere and 0.90 or 0, hm)
        local pushed = pushItemTransform(listX, cardY, listW, cardH, hm, {
            scaleAmp = 0.048,
            glideX = 5.5,
            liftY = -1.5,
            shearX = -0.018,
        })

        if not self._frostedActive and hm > 0.02 then
            drawButtonElevationShadow(listX, cardY, listW, cardH, hm)
        end

        if self._frostedActive and hm > 0.02 then
            local bgAlpha = Theme.lerp(0.52, 0.32, hm)
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], bgAlpha)
            g.rectangle("fill", listX, cardY, listW, cardH, 2, 2)
            if isEqHere and m and m.rowWash then
                Theme.drawGradientRect(m.rowWash, listX, cardY, listW, cardH, Theme.lerp(0.65, 0.36, hm))
            end
        elseif focus > 0.02 then
            if m and m.rowWash then
                Theme.drawGradientRect(m.rowWash, listX, cardY, listW, cardH, Theme.lerp(0.85, 1.28, focus))
            end
        else
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.56)
            g.rectangle("fill", listX, cardY, listW, cardH, 2, 2)
        end

        if hm > 0.05 then
            g.setBlendMode("add")
            Theme.setColor(P.iceGlow, 0.32 * hm)
            g.setLineWidth(2.6)
            g.rectangle("line", listX + 0.5, cardY + 0.5, listW - 1, cardH - 1, 2, 2)
            g.setBlendMode("alpha")
        end

        local bCol = (isEqHere or hm > 0.2) and P.iceBright or P.railLine
        local bAlpha = isEqHere and 0.94 or (hm > 0.05 and Theme.lerp(0.24, 0.95, hm) or (isKeySel and 0.48 or 0.20))
        Theme.setColor(bCol, bAlpha)
        g.setLineWidth((isEqHere and 1.3 or 1) + 0.5 * hm)
        g.rectangle("line", listX + 0.5, cardY + 0.5, listW - 1, cardH - 1, 2, 2)

        if hm > 0.05 then
            Theme.setColor(P.iceWhite, 0.55 * hm)
            g.setLineWidth(1)
            g.line(listX + 2, cardY + 1, listX + listW - 2, cardY + 1)
        end

        if isEqHere then
            g.setColor(1.00, 0.76, 0.28, 0.98)
            g.rectangle("fill", listX, cardY, 3.5, cardH)
        else
            g.setColor(rc[1], rc[2], rc[3], Theme.lerp(0.48, 0.96, hm))
            g.rectangle("fill", listX, cardY + 4, 2.5 + hm * 1.4, cardH - 8)
        end

        if m and m.lightMeshes and (isEqHere or hm > 0.12) then
            local flAlpha = math.max(isEqHere and 0.55 or 0, hm * 0.85)
            Theme.drawMenuLightFlare(m.lightMeshes, listX + 1.5, cardY + cardH * 0.5, {
                haloRx = 14, haloRy = 18, outerAlpha = 0.30 * flAlpha,
                innerRx = 6, innerRy = 9, innerAlpha = 0.45 * flAlpha,
                coreRx = 2.4, coreRy = 3.2, coreAlpha = 0.68 * flAlpha,
                horizW = 22, horizH = 2.0, horizAlpha = 0.34 * flAlpha,
                vertW = 2.0, vertH = 26, vertAlpha = 0.48 * flAlpha,
            })
        end

        -- Artwork box
        local ax, ay, artSz = listX + 10, cardY + 9, 40
        g.setColor(0.015, 0.036, 0.068, 0.88)
        g.rectangle("fill", ax, ay, artSz, artSz, 2, 2)
        Theme.setColor(P.iceGlow, Theme.lerp(0.24, 0.58, hm))
        g.rectangle("line", ax + 0.5, ay + 0.5, artSz - 1, artSz - 1, 2, 2)
        drawModuleArtOrFallback(g, def, ax + artSz * 0.5, ay + artSz * 0.5, artSz, 1 + 0.09 * hm, rc)

        -- Name + quick telemetry + weight + sockets
        local infoX = ax + artSz + 10
        local eq = eqCounts[def.id] or 0
        local hasBadge = isEqHere or eq > 0
        if hasBadge then
            g.setFont(fMicro)
            local badgeStr = isEqHere and "EQUIPPED" or ("x" .. eq)
            local bw = math.max(24, fMicro:getWidth(badgeStr) + 10)
            local bx = infoX
            g.setColor(isEqHere and 0.14 or 0.06, isEqHere and 0.24 or 0.16, isEqHere and 0.12 or 0.24, 0.72)
            g.rectangle("fill", bx, cardY + 6, bw, 14, 2, 2)
            Theme.setColor(isEqHere and { 1.00, 0.78, 0.34 } or P.iceBright, 0.95)
            g.printf(badgeStr, bx, cardY + 7, bw, "center")
        end

        g.setFont(fRow)
        Theme.setColor((hm > 0.2 or isEqHere) and P.iceWhite or c.textPrimary, 0.98)
        g.print(ModulesData.getName(def), infoX, cardY + (hasBadge and 21 or 13))

        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.88)
        g.print(getModuleQuickSummary(def), infoX, cardY + (hasBadge and 40 or 34))

        -- Right weight & sockets
        Theme.setColor(P.iceWhite, 0.92)
        g.printf(string.format("%dt", def.weight or 0), listX, cardY + 9, listW - 10, "right")
        local sockCount = def.maxSockets or 0
        if sockCount > 0 then
            drawSocketDiamonds(listX + listW - 12 - (sockCount - 1) * 8, cardY + 42, sockCount, rc, 0.88, 8, 2.5)
        end

        if pushed then g.pop() end
    end

    for idx, def in ipairs(defs) do
        if drawY + cardH >= listY and drawY <= listY + listH then
            local isHovered = (not self.exitModal) and inList and pointInRect(self._drawMouseX, self._drawMouseY, listX, drawY, listW, cardH)
            if isHovered then
                anyHovered = true
                self:_ensureHoveredVisible("catalogScroll", "catalogScrollTarget", self.catalogMaxScroll, listY, listH, drawY, cardH, "part:" .. def.id)
            end
            local hm = self:_itemHover("part:" .. def.id, isHovered)
            if hm > 0.02 then
                local entry = {
                    idx = idx,
                    def = def,
                    y = drawY,
                    hm = hm,
                    listX = listX,
                    listY = listY,
                    listW = listW,
                    listH = listH,
                    rowH = cardH,
                    drawFn = function(e)
                        drawPartCard(e.idx, e.def, e.y, e.hm)
                    end,
                }
                if self._frostedActive and self._elevatedLeftCards then
                    self._elevatedLeftCards[#self._elevatedLeftCards + 1] = entry
                else
                    elevated[#elevated + 1] = entry
                end
            else
                drawPartCard(idx, def, drawY, hm)
            end

            local visTop = math.max(listY, drawY)
            local visBot = math.min(drawY + cardH, listY + listH)
            if visBot > visTop then
                self:addRegion(listX, visTop, listW, visBot - visTop, {
                    type = "catalogItem",
                    def = def,
                    index = idx,
                })
            end
        end
        drawY = drawY + step
    end

    if not anyHovered then
        self._autoScrollHoveredKey = nil
    end

    if #elevated > 0 then
        table.sort(elevated, function(a, b) return a.hm < b.hm end)
        for _, entry in ipairs(elevated) do
            drawPartCard(entry.idx, entry.def, entry.y, entry.hm)
        end
    end
    g.pop()

    if self.catalogMaxScroll > 0 then
        local trackX = px + pw - 5
        local thumbH = math.max(24, listH * (listH / totalH))
        local thumbY = listY + (listH - thumbH) * (self.catalogScroll / self.catalogMaxScroll)
        g.setColor(0.10, 0.20, 0.28, 0.45)
        g.rectangle("fill", trackX, listY, 3, listH)
        Theme.setColor(c.accent, 0.72)
        g.rectangle("fill", trackX, thumbY, 3, thumbH)
    end
end

function ArmoryUI:_drawPartSpecPanel(inv, validationSummary)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = LEFT_PARTS_SPEC_RECT.x, LEFT_PARTS_SPEC_RECT.y, LEFT_PARTS_SPEC_RECT.w, LEFT_PARTS_SPEC_RECT.h
    local slot = self:_syncSlotSelection(inv)
    local equippedMod = slot and slot.module or nil
    local equippedDef = equippedMod and equippedMod.def or nil

    local inspectItem = nil
    local inspectDef = self.hoveredCatalogDef
    if not inspectDef then
        local defs = ModulesData.getByCategory(slot and slot.slotType or self.activeCategory)
        if equippedDef then
            inspectItem = equippedMod
            inspectDef = equippedDef
        elseif defs[self.selectedPartIndex] then
            inspectDef = defs[self.selectedPartIndex]
        else
            inspectDef = defs[1]
        end
    elseif equippedMod and equippedDef and equippedDef.id == inspectDef.id then
        inspectItem = equippedMod
    end

    local isComparing = (inspectDef ~= nil and equippedDef ~= nil and inspectDef.id ~= equippedDef.id)
    local rarity = (inspectItem and inspectItem.rarity) or (inspectDef and inspectDef.rarity) or "NORMAL"
    local rc = Rarity.getColor(rarity)
    local rightHeader = isComparing
        and I18n.t("armory.spec.compareTag", Rarity.getLabel(rarity))
        or string.format("[%s]", Rarity.getLabel(rarity))

    drawGlassPlane(self, px, py, pw, ph, "PART SPEC", rightHeader, isComparing and { 0.35, 0.85, 1.0 } or rc)

    if not inspectDef then
        g.setFont(fSpec)
        Theme.setColor(c.textMuted, 0.78)
        g.printf(I18n.t("armory.spec.noPart"), px + 14, py + 106, pw - 28, "center")
        return
    end

    local headY = py + 32
    local artSize = 40
    local ax, ay = px + 10, headY + 2
    g.setColor(0.02, 0.045, 0.08, 0.72)
    g.rectangle("fill", ax, ay, artSize, artSize)
    Theme.setColor(c.accent, 0.22)
    g.setLineWidth(1)
    g.rectangle("line", ax + 0.5, ay + 0.5, artSize - 1, artSize - 1)
    g.setColor(rc[1], rc[2], rc[3], 0.92)
    g.rectangle("fill", ax, ay, 2.5, artSize)

    drawModuleArtOrFallback(g, inspectDef, ax + artSize * 0.5, ay + artSize * 0.5, artSize - 2, 1, rc)

    local tx = ax + artSize + 12
    g.setFont(fRow)
    Theme.setColor(c.textHero, 0.98)
    g.print(ModulesData.getName(inspectDef), tx, ay + 2)

    local catInfo = ModulesData.categoryById[inspectDef.category]
    local tag = catInfo and catInfo.tag or "MOD"
    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.92)
    g.print(tag, tx, ay + 22)

    local sockStartX = tx + fMicro:getWidth(tag) + 12
    local sockY = ay + 22 + fMicro:getHeight() * 0.5
    local sockCount = inspectDef.maxSockets or 0
    drawSocketDiamonds(sockStartX, sockY, sockCount, rc, 0.90, 9, 2.8)

    Theme.setColor(c.accent, 0.14)
    g.setLineWidth(1)
    g.line(px + 10, headY + 46.5, px + pw - 10, headY + 46.5)

    local activeTags = ModulesData.getModuleActiveTags(inspectDef)
    local legendX0 = px + 10
    local legendY = headY + 51
    local maxStripW = pw - 20
    local pillH = 17
    local pillGap = 5
    local lineGap = 3
    local curX, curY = legendX0, legendY

    local isEquippedInspect = (inspectItem ~= nil and inspectItem.slotId ~= nil)
    local overloadPenalty = 0
    local overloadBadgeW = 0
    local overloadBadgeText = nil
    if isEquippedInspect and validationSummary and (validationSummary.overloadPenalty or 0) > 0 then
        overloadPenalty = validationSummary.overloadPenalty
        overloadBadgeText = string.format("OVERLOAD -%d%%", validationSummary.overloadPenaltyPct or 0)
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
            local availW = (curY == legendY and overloadBadgeW > 0) and (maxStripW - overloadBadgeW) or maxStripW
            if curX > legendX0 and (curX + pillW) > (legendX0 + availW) then
                curX = legendX0
                curY = curY + pillH + lineGap
            end

            g.setColor(tCol[1] * 0.18, tCol[2] * 0.18, tCol[3] * 0.18, 0.72)
            g.rectangle("fill", curX, curY, pillW, pillH, 2, 2)
            g.setColor(tCol[1], tCol[2], tCol[3], 0.62)
            g.setLineWidth(1)
            g.rectangle("line", curX + 0.5, curY + 0.5, pillW - 1, pillH - 1, 2, 2)
            g.setColor(tCol[1], tCol[2], tCol[3], 0.98)
            drawDiamond(curX + 7.5, curY + pillH * 0.5, 2.2)
            g.print(shortText, curX + 14, curY + math.floor((pillH - fMicro:getHeight()) * 0.5))

            curX = curX + pillW + pillGap
        end
    end

    if overloadBadgeText then
        local isDanger = ArmoryUI.getWeightOverloadTone(validationSummary.weightStatus, validationSummary.weightPct) == "danger"
        local badgeCol = isDanger and c.dangerBright or c.warningBright
        g.setFont(fMicro)
        g.setColor(badgeCol[1], badgeCol[2], badgeCol[3], 0.96)
        g.printf(overloadBadgeText, legendX0, legendY + math.floor((pillH - fMicro:getHeight()) * 0.5), maxStripW, "right")
    end

    local stripBottomY = (#activeTags > 0) and (curY + pillH) or legendY
    Theme.setColor(c.accent, 0.10)
    g.setLineWidth(1)
    g.line(px + 10, stripBottomY + 4.5, px + pw - 10, stripBottomY + 4.5)

    local specRows = buildPartSpecRows(inspectDef, overloadPenalty, isComparing and equippedDef or nil)
    local rowY = stripBottomY + 8
    local rowH = math.min(22, math.floor((py + ph - 6 - rowY) / math.max(1, #specRows)))
    local textPadY = math.floor((rowH - fSpec:getHeight()) * 0.5)
    g.setFont(fSpec)
    for idx, row in ipairs(specRows) do
        drawColoredSegments(row.kSegments, px + 10, rowY + textPadY, pw - 20, "left", c.textMuted, 0.92, fSpec)
        drawColoredSegments(row.vSegments, px + 10, rowY + textPadY, pw - 20, "right", c.textHero, 0.96, fSpec)
        if idx < #specRows then
            g.setColor(1, 1, 1, 0.045)
            g.setLineWidth(1)
            g.line(px + 10, rowY + rowH - 0.5, px + pw - 10, rowY + rowH - 0.5)
        end
        rowY = rowY + rowH
    end
end

function ArmoryUI:_getInspectedModuleDef(inv)
    local ch = inv and (inv.chassis or ChassisData.get(inv.chassisId)) or nil
    if ch and ch.locked then
        return nil
    end
    if self.viewMode == "parts" then
        local slot = self:_syncSlotSelection(inv)
        local inspectDef = self.hoveredCatalogDef
        if not inspectDef then
            local defs = ModulesData.getByCategory(slot and slot.slotType or self.activeCategory)
            local equippedDef = slot and slot.module and slot.module.def or nil
            if equippedDef then
                inspectDef = equippedDef
            elseif defs[self.selectedPartIndex] then
                inspectDef = defs[self.selectedPartIndex]
            else
                inspectDef = defs[1]
            end
        end
        return inspectDef
    end
    local inspectSlotId = self.hoveredSlotId or self.selectedSlotId
    local slot = inspectSlotId and inv:getSlot(inspectSlotId) or nil
    return slot and slot.module and slot.module.def or nil
end

function ArmoryUI:_drawCenterHangar(inv, summary, hangarAlpha)
    local a = hangarAlpha == nil and 1 or hangarAlpha
    if a <= 0.01 then return end
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13
    local cfg = ArmoryFX.CONFIG

    local cpx = (self.parallaxX or 0) * cfg.centerParallaxX
    local cpy = (self.parallaxY or 0) * cfg.centerParallaxY

    local sf = self:_getStaticFrame()
    local px, pw = 412, 440
    local py = math.floor(sf.midTopY + 8)
    local ph = math.floor(sf.midBotY - 8) - py
    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    local shipCx = px + pw * 0.5
    local shipCy = math.floor(py + ph * 0.5)

    g.push("all")
    g.translate(cpx, cpy)

    -- Subtle corner rangefinder L-brackets framing the unobstructed hangar bay
    local br = 14
    Theme.setColor(P.iceGlow, 0.34 * a)
    g.setLineWidth(1.2)
    g.line(px, py + br, px, py, px + br, py)
    g.line(px + pw - br, py, px + pw, py, px + pw, py + br)
    g.line(px, py + ph - br, px, py + ph, px + br, py + ph)
    g.line(px + pw - br, py + ph, px + pw, py + ph, px + pw, py + ph - br)

    -- Top-left hangar telemetry stamp
    g.setFont(fMicro)
    Theme.setColor(P.iceBright, 0.86 * a)
    g.print(string.format("HANGAR BAY // %s", ch.code or "STR-01"), px + 10, py + 8)

    -- Ambient halo + AC6 calibration rings + TitleScreen dotted telemetry arc
    if m and m.centerHalo then
        Theme.drawRadialHalo(m.centerHalo, shipCx, shipCy, 215, 205, 0.92 * a)
    end

    g.setLineWidth(1)
    Theme.setColor(P.iceGlow, 0.18 * a)
    local ringSegs = 60
    for i = 0, ringSegs - 1 do
        local a0 = (i / ringSegs) * math.pi * 2
        local a1 = a0 + (math.pi * 2 / ringSegs) * 0.35
        g.arc("line", "open", shipCx, shipCy, 178, a0, a1)
    end
    Theme.setColor(P.railLine, 0.14 * a)
    g.circle("line", shipCx, shipCy, 140)

    -- Rotating dotted telemetry ring (cohesive with TitleScreen)
    local dotCount = 72
    local arcR = 160
    local rot = self.time * 0.045
    for i = 0, dotCount - 1 do
        local ang = (i / dotCount) * (math.pi * 2) + rot
        local cosA, sinA = math.cos(ang), math.sin(ang)
        if i % 6 == 0 then
            Theme.setColor(P.iceBright, 0.38 * a)
            g.circle("fill", shipCx + cosA * arcR, shipCy + sinA * arcR, 1.35)
        else
            Theme.setColor(P.railLine, 0.18 * a)
            g.circle("fill", shipCx + cosA * arcR, shipCy + sinA * arcR, 0.85)
        end
    end

    Theme.setColor(P.iceBright, 0.45 * a)
    g.line(shipCx, shipCy - 190, shipCx, shipCy - 180)
    g.line(shipCx, shipCy + 180, shipCx, shipCy + 190)
    g.line(shipCx - 190, shipCy, shipCx - 180, shipCy)
    g.line(shipCx + 180, shipCy, shipCx + 190, shipCy)

    -- Hand off ship silhouette to TechTreeUI as soon as techTreeProgress leaves 0
    if (self.techTreeProgress or 0) <= 0 then
        Ship.drawChassis(ch.id, shipCx, shipCy + 6, 0, 6.2, self.time, { locked = ch.locked })
    end

    if ch.locked then
        local bw, bh = 232, 34
        local bx, by = math.floor(shipCx - bw * 0.5), math.floor(shipCy - bh * 0.5)
        g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.90 * a)
        g.rectangle("fill", bx, by, bw, bh)
        Theme.setColor(P.iceGlow, 0.50 * a)
        g.setLineWidth(1)
        g.line(bx, by + 0.5, bx + bw, by + 0.5)
        Theme.setColor(P.railLine, 0.28 * a)
        g.line(bx, by + bh - 0.5, bx + bw, by + bh - 0.5)
        g.setFont(fSpec)
        Theme.setColor(P.iceBright, 0.96 * a)
        g.printf("LOCKED // ???", bx, by + math.floor((bh - fSpec:getHeight()) * 0.5), bw, "center")
    elseif a > 0.15 then
        -- Diegetic hardpoint callout pin for hovered or selected slot
        local focusSlotId = self.hoveredSlotId or self.selectedSlotId
        local focusSlot = focusSlotId and inv:getSlot(focusSlotId) or nil
        if focusSlot then
            local anchor = SHIP_CALLOUT_ANCHORS[focusSlot.slotType] or SHIP_CALLOUT_ANCHORS.primary_weapon
            local ax = shipCx + anchor.ox
            local ay = shipCy + anchor.oy
            local lx = shipCx + anchor.lx
            local ly = shipCy + anchor.ly
            local mod = focusSlot.module
            local def = mod and mod.def or nil
            local modName = (def and ModulesData.getName(def)) or "EMPTY"

            g.setFont(fMicro)
            local titleStr = string.format("[%s] %s", focusSlot.tag, ChassisData.getSlotLabel(focusSlot))
            local boxW = math.max(118, math.max(fMicro:getWidth(titleStr), fSpec:getWidth(modName)) + 18)
            local boxH = 38
            local bx = (anchor.align == "right") and (lx - boxW) or lx
            local by = ly - boxH * 0.5

            Theme.setColor(P.iceBright, 0.82 * a)
            g.setLineWidth(1.2)
            g.line(ax, ay, lx + (anchor.align == "right" and 12 or -12), ly, lx, ly)
            if m and m.lightMeshes then
                Theme.drawMenuLightFlare(m.lightMeshes, ax, ay, {
                    haloRx = 10, haloRy = 10, outerAlpha = 0.48 * a,
                    innerRx = 4.5, innerRy = 4.5, innerAlpha = 0.68 * a,
                    coreRx = 2.0, coreRy = 2.0, coreAlpha = 0.90 * a,
                    horizW = 20, horizH = 1.8, horizAlpha = 0.45 * a,
                    vertW = 1.8, vertH = 20, vertAlpha = 0.45 * a,
                })
            end
            Theme.setColor(P.iceWhite, 0.95 * a)
            drawDiamond(ax, ay, 3.0)

            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.86 * a)
            g.rectangle("fill", bx, by, boxW, boxH, 2, 2)
            Theme.setColor(P.iceBright, 0.68 * a)
            g.setLineWidth(1)
            g.rectangle("line", bx + 0.5, by + 0.5, boxW - 1, boxH - 1, 2, 2)
            Theme.setColor(P.iceWhite, 0.94 * a)
            g.rectangle("fill", anchor.align == "right" and (bx + boxW - 2.5) or bx, by, 2.5, boxH)

            g.setFont(fMicro)
            Theme.setColor(P.iceBright, 0.95 * a)
            g.print(titleStr, bx + 8, by + 4)
            g.setFont(fSpec)
            Theme.setColor(def and P.iceWhite or c.textMuted, 0.96 * a)
            g.print(modName, bx + 8, by + 19)
        end
    end

    -- Borderless translucent glass module description panel
    local inspectDef = self:_getInspectedModuleDef(inv)
    local desc = inspectDef and ModulesData.getDescription(inspectDef) or ""
    if inspectDef and desc ~= "" and a > 0.05 then
        local padX, padY = 18, 10
        local bw = pw
        local textW = bw - padX * 2
        local lines = nil
        if fSpec.getWrap then
            local _, wrapped = fSpec:getWrap(desc, textW)
            lines = wrapped
        end
        local lineCount = (lines and #lines > 0) and #lines or 1
        local titleH = fMicro:getHeight() + 6
        local bodyH = getWrappedTextHeight(fSpec, lineCount)
        local bh = math.max(56, padY * 2 + titleH + bodyH)
        local bx = px
        local by = py + ph - 6 - bh

        if self._frostedActive and self.fx then
            self.fx:drawBorderlessGlass(bx, by, bw, bh, cpx, cpy, a, 6)
        else
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.56 * a)
            g.rectangle("fill", bx, by, bw, bh, 6, 6)
        end

        local startY = by + math.floor((bh - (titleH + bodyH)) * 0.5)
        g.setFont(fMicro)
        Theme.setColor(P.iceBright, 0.86 * a)
        g.print(ModulesData.getName(inspectDef), bx + padX, startY)

        g.setFont(fSpec)
        Theme.setColor(P.iceWhite, 0.94 * a)
        g.printf(desc, bx + padX, startY + titleH, textW, "left")
    end

    g.pop()
end

function ArmoryUI.resolveStatDelta(curVal, simVal, opts)
    opts = opts or {}
    local hasSim = (simVal ~= nil)
    local diff = hasSim and (simVal - curVal) or 0
    local displayScale = opts.scale or 1
    local eps = opts.epsilon or ((opts.decimals and opts.decimals >= 2) and 0.005 or 0.05)
    local changed = hasSim and math.abs(diff * displayScale) > eps
    local improved = false
    if changed then
        if opts.lowerBetter then
            improved = (diff < 0)
        else
            improved = (diff > 0)
        end
    end
    local triUp = false
    if changed then
        if opts.compareInvertTriangle then
            triUp = (diff < 0)
        else
            triUp = (diff > 0)
        end
    end
    return {
        hasSim = hasSim,
        diff = diff,
        changed = changed,
        improved = improved,
        triUp = triUp,
    }
end

function ArmoryUI:_drawACStatRow(x, y, w, rowH, label, curVal, simVal, maxScale, opts)
    local g = love.graphics
    local c = Theme.colors
    opts = opts or {}
    local fSpec = self.localFonts.spec12
    local delta = ArmoryUI.resolveStatDelta(curVal, simVal, opts)
    local hasSim = delta.hasSim
    local changed = delta.changed
    local improved = delta.improved

    if changed then
        g.setColor(0.24, 0.76, 0.96, 0.07)
        g.rectangle("fill", x, y, w, rowH)
    end

    local textAlpha = (hasSim and not changed) and 0.48 or 0.96
    local textY = y + math.floor((rowH - fSpec:getHeight()) * 0.5)

    g.setFont(fSpec)
    Theme.setColor(c.textSecondary, textAlpha)
    g.print(label, x, textY)

    local barX, barW = x + 120, 60
    local barY = y + math.floor(rowH * 0.5) - 1
    g.setColor(0.45, 0.68, 0.78, hasSim and not changed and 0.08 or 0.15)
    g.rectangle("fill", barX, barY, barW, 3)

    local pCur = Theme.clamp(math.max(0, curVal) / math.max(1, maxScale), 0, 1)
    local pSim = hasSim and Theme.clamp(math.max(0, simVal) / math.max(1, maxScale), 0, 1) or pCur
    local pMin = math.min(pCur, pSim)
    if pMin > 0 then
        g.setColor(0.84, 0.94, 0.98, hasSim and not changed and 0.36 or 0.76)
        g.rectangle("fill", barX, barY, barW * pMin, 3)
    end
    if changed then
        local segStart = barX + barW * pMin
        local segW = math.max(2, barW * math.abs(pSim - pCur))
        if improved then
            g.setColor(0.35, 0.85, 1.0, 0.98)
        else
            g.setColor(1.0, 0.39, 0.39, 0.98)
        end
        g.rectangle("fill", segStart, barY, segW, 3)
    end

    if hasSim then
        local curStr = opts.compareFormat and opts.compareFormat(curVal) or formatStatValue(curVal, opts)
        local simStr = opts.compareFormat and opts.compareFormat(simVal) or formatStatValue(simVal, opts)
        Theme.setColor(c.textHero, textAlpha)
        g.printf(curStr, x + 184, textY, 82, "right")

        local simX = x + 270
        g.setColor(0.36, 0.52, 0.60, changed and 0.95 or 0.50)
        g.setLineWidth(1.2)
        drawChevron(simX + 6, y + rowH * 0.5, 3.2, 1)

        if changed then
            if improved then
                g.setColor(0.35, 0.85, 1.0, 1.0)
            else
                g.setColor(1.0, 0.39, 0.39, 1.0)
            end
            g.printf(simStr, simX + 12, textY, 78, "right")
            drawDeltaTriangle(simX + 96, y + rowH * 0.5, 4.2, delta.triUp)
        else
            Theme.setColor(c.textMuted, 0.48)
            g.printf(simStr, simX + 12, textY, 78, "right")
        end
    else
        Theme.setColor(c.textHero, textAlpha)
        g.printf(formatStatValue(curVal, opts), x + 184, textY, 82, "right")
        if opts.note then
            Theme.setColor(c.textMuted, 0.86)
            g.printf(opts.note(curVal), x + 272, textY, w - 272, "left")
        end
    end

    g.setColor(1, 1, 1, 0.03)
    g.setLineWidth(1)
    g.line(x, y + rowH - 0.5, x + w, y + rowH - 0.5)
end

local function drawMeterPreviewText(font, x, y, w, curStr, simStr, curColor, simColor, rowCy)
    local g = love.graphics
    local simW = font:getWidth(simStr)
    local curW = font:getWidth(curStr)
    local chevW = 14
    local simX = x + w - simW
    local chevCx = simX - chevW * 0.5
    local curX = simX - chevW - curW

    g.setFont(font)
    g.setColor(curColor[1], curColor[2], curColor[3], curColor[4] or 0.60)
    g.print(curStr, curX, y)
    g.setColor(0.36, 0.52, 0.60, 0.95)
    g.setLineWidth(1.2)
    drawChevron(chevCx, rowCy, 3.2, 1)
    g.setColor(simColor[1], simColor[2], simColor[3], simColor[4] or 1.0)
    g.print(simStr, simX, y)
end

local function drawMeterPreviewDelta(x, y, w, h, curFrac, simFrac, improved)
    local g = love.graphics
    if math.abs(simFrac - curFrac) < 1e-4 then return end
    local segStart = x + w * math.min(curFrac, simFrac)
    local segW = math.max(2, w * math.abs(simFrac - curFrac))
    if simFrac < curFrac then
        g.setColor(0.02, 0.05, 0.08, 0.70)
        g.rectangle("fill", segStart, y, segW, h)
    end
    if improved then
        g.setColor(0.35, 0.85, 1.0, simFrac < curFrac and 0.55 or 0.98)
    else
        g.setColor(1.0, 0.39, 0.39, simFrac < curFrac and 0.55 or 0.98)
    end
    if simFrac < curFrac then
        g.setLineWidth(1)
        g.rectangle("line", segStart + 0.5, y + 0.5, segW - 1, h - 1)
    else
        g.rectangle("fill", segStart, y, segW, h)
    end
end

function ArmoryUI:_drawShipSpecPanel(inv, isValid, summary)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12

    local px, py, pw, ph = RIGHT_PANEL_RECT.x, RIGHT_PANEL_RECT.y, RIGHT_PANEL_RECT.w, RIGHT_PANEL_RECT.h
    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    local build = summary.build or inv:computeBuild(false)
    local cur = self:_extractMetrics(inv, build)
    local sim = self:_computeCompareMetrics(inv)

    drawGlassPlane(self, px, py, pw, ph, "SHIP SPEC", nil)

    if sim then
        g.setFont(fMicro)
        g.setColor(0.35, 0.85, 1.0, 0.96)
        g.printf("COMPARE", px + 10, py + math.floor((28 - fMicro:getHeight()) * 0.5), pw - 20, "right")
    end

    local sx, sw = px + 10, pw - 20
    local isFull = (self.specMode ~= "compact")
    local curY = isFull and (py + 38) or (py + 42)
    local rowH = isFull and 20 or 34
    local secGap = isFull and 22 or 36

    local dpsPeak = math.max(cur.maxDps or 0, (sim and sim.maxDps) or 0)
    local dpsScale = math.max(1000, math.ceil(dpsPeak / 1000 - 1e-9) * 1000)

    local sections
    if isFull then
        sections = {
            {
                title = I18n.t("spec.sec.defenseFull"),
                rows = {
                    { I18n.t("spec.row.hull"), "maxHull", 6 },
                    { I18n.t("spec.row.armor"), "maxArmor", 2400 },
                    { I18n.t("spec.row.shield"), "maxShield", 1500 },
                    { I18n.t("spec.row.shieldRegen"), "shieldRegen", 200, { decimals = 1, unit = "/s" } },
                    { I18n.t("spec.row.shieldDelay"), "shieldRegenDelay", 4, { decimals = 2, unit = "s", lowerBetter = true } },
                },
            },
            {
                title = I18n.t("spec.sec.firepowerFull"),
                rows = {
                    { I18n.t("spec.row.weapons"), "weaponCount", 5 },
                    { I18n.t("spec.row.fireRate"), "fireRate", 12, { decimals = 1, unit = "/s" } },
                    { I18n.t("spec.row.maxDps"), "maxDps", dpsScale },
                    { I18n.t("spec.row.weaponPeakEn"), "maxWeaponBatteryCost", 200, { lowerBetter = true, commas = true, unit = " GJ" } },
                },
            },
            {
                title = I18n.t("spec.sec.mobilityFull"),
                rows = {
                    { I18n.t("spec.row.cruiseSpeed"), "maxSpeed", 600, { scale = Units.KM_PER_PX, unit = " km/s" } },
                    { I18n.t("spec.row.boostSpeed"), "boostSpeed", 3000, { scale = Units.KM_PER_PX, unit = " km/s" } },
                    { I18n.t("spec.row.boostDuration"), "boostDuration", 1.5, { decimals = 2, unit = "s" } },
                    { I18n.t("spec.row.turnSpeed"), "turnSpeed", 10, {
                        epsilon = 0.05,
                        format = Units.formatTurnRate,
                        note = Units.formatTurnNote,
                        compareFormat = function(v) return Units.formatMs(Units.turnSpeedToFlipMs(v)) end,
                        compareInvertTriangle = true,
                    } },
                    { I18n.t("spec.row.brake"), "brake", 10, {
                        epsilon = 0.05,
                        format = Units.formatBrakeRate,
                        note = Units.formatBrakeNote,
                        compareFormat = function(v) return Units.formatMs(Units.brakeToDecel90Ms(v)) end,
                        compareInvertTriangle = true,
                    } },
                    { I18n.t("spec.row.thrust"), "thrust", 1050 },
                },
            },
            {
                title = I18n.t("spec.sec.energyFull"),
                rows = {
                    { I18n.t("spec.row.maxEnergy"), "maxBattery", 3000, { commas = true, unit = " GJ" } },
                    { I18n.t("spec.row.netSupply"), "netSupply", 300, { decimals = 1, commas = true, unit = " GJ/s", signed = true } },
                    { I18n.t("spec.row.boostCost"), "boostCost", 1000, { lowerBetter = true, commas = true, unit = " GJ/s" } },
                },
            },
        }
    else
        sections = {
            {
                title = I18n.t("spec.sec.defenseShort"),
                rows = {
                    { I18n.t("spec.row.armor"), "maxArmor", 2400 },
                    { I18n.t("spec.row.shield"), "maxShield", 1500 },
                },
            },
            {
                title = I18n.t("spec.sec.firepowerShort"),
                rows = {
                    { I18n.t("spec.row.fireRate"), "fireRate", 12, { decimals = 1, unit = "/s" } },
                    { I18n.t("spec.row.maxDps"), "maxDps", dpsScale },
                },
            },
            {
                title = I18n.t("spec.sec.mobilityShort"),
                rows = {
                    { I18n.t("spec.row.cruiseSpeed"), "maxSpeed", 600, { scale = Units.KM_PER_PX, unit = " km/s" } },
                    { I18n.t("spec.row.boostSpeed"), "boostSpeed", 3000, { scale = Units.KM_PER_PX, unit = " km/s" } },
                },
            },
            {
                title = I18n.t("spec.sec.energyShort"),
                rows = {
                    { I18n.t("spec.row.maxEnergy"), "maxBattery", 3000, { commas = true, unit = " GJ" } },
                    { I18n.t("spec.row.netSupply"), "netSupply", 300, { decimals = 1, commas = true, unit = " GJ/s", signed = true } },
                    { I18n.t("spec.row.boostCost"), "boostCost", 1000, { lowerBetter = true, commas = true, unit = " GJ/s" } },
                },
            },
        }
    end

    for sIdx, sec in ipairs(sections) do
        g.setFont(fMicro)
        Theme.setColor(P.iceBright, 0.90)
        g.print(sec.title, sx, curY)
        curY = curY + 15
        Theme.setColor(P.railLine, 0.22)
        g.setLineWidth(1)
        g.line(sx, curY + 0.5, sx + sw, curY + 0.5)
        curY = curY + 5

        for _, rDef in ipairs(sec.rows) do
            local key = rDef[2]
            self:_drawACStatRow(sx, curY, sw, rowH, rDef[1], cur[key], sim and sim[key] or nil, rDef[3], rDef[4])
            curY = curY + rowH
        end

        if sIdx < #sections then
            curY = curY + secGap
        end
    end
end

function ArmoryUI:_drawBottomReadinessDeck(inv, isValid, summary)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local sf = self:_getStaticFrame()

    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    local build = summary.build or inv:computeBuild(false)
    local cur = self:_extractMetrics(inv, build)
    local sim = self:_computeCompareMetrics(inv)

    local dx = math.floor(sf.leftInnerX + 14)
    local dw = math.floor(sf.rightInnerX - sf.leftInnerX - 28)
    local gap = 24
    local colW = math.floor((dw - gap) * 0.5)
    local x1 = dx
    local x2 = dx + colW + gap
    local w2 = dw - colW - gap

    local mY = math.floor(sf.midBotY + 8)
    local barY = mY + 18

    -- Top Row Left: CAPACITOR
    local peakCost = cur.peakCost
    local maxBat = cur.maxBattery
    local enShortage = peakCost > maxBat
    local peakFrac = maxBat > 0 and math.min(1, peakCost / maxBat) or (peakCost > 0 and 1 or 0)

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.95)
    g.print("CAPACITOR", x1, mY)
    local peakText = string.format("%s / %s GJ", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(maxBat, 0))
    local simPeak = sim and sim.peakCost or nil
    local simMaxBat = sim and sim.maxBattery or nil
    local peakChanged = sim ~= nil and (simPeak ~= peakCost or simMaxBat ~= maxBat)
    local simEnShortage, simPeakFrac, peakImproved = false, peakFrac, false
    if peakChanged then
        simEnShortage = simPeak > simMaxBat
        simPeakFrac = simMaxBat > 0 and math.min(1, simPeak / simMaxBat) or (simPeak > 0 and 1 or 0)
        local curRatio = maxBat > 0 and (peakCost / maxBat) or (peakCost > 0 and math.huge or 0)
        local simRatio = simMaxBat > 0 and (simPeak / simMaxBat) or (simPeak > 0 and math.huge or 0)
        peakImproved = simRatio < curRatio or (simRatio == curRatio and simMaxBat > maxBat)
    end
    g.setFont(fSpec)
    if peakChanged then
        local curCol = enShortage and { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 0.70 }
            or { c.textHero[1], c.textHero[2], c.textHero[3], 0.55 }
        local simCol
        if simEnShortage then
            simCol = { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 1.0 }
        elseif peakImproved then
            simCol = { 0.35, 0.85, 1.0, 1.0 }
        else
            simCol = { 1.0, 0.39, 0.39, 1.0 }
        end
        local curPeakText = string.format("%s / %s", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(maxBat, 0))
        local simPeakText = string.format("%s / %s GJ", Units.formatEnergyNumber(simPeak, 0), Units.formatEnergyNumber(simMaxBat, 0))
        drawMeterPreviewText(fSpec, x1, mY - 1, colW, curPeakText,
            simPeakText, curCol, simCol,
            mY - 1 + fSpec:getHeight() * 0.5)
    else
        if enShortage then
            Theme.setColor(c.dangerBright, 0.98)
        else
            Theme.setColor(c.textHero, 0.96)
        end
        g.printf(peakText, x1, mY - 1, colW, "right")
    end

    g.setColor(0.43, 0.66, 0.75, 0.16)
    g.rectangle("fill", x1, barY, colW, 5)
    if enShortage then
        Theme.setColor(c.dangerBright, 0.95)
    elseif peakFrac > 0.75 then
        g.setColor(1.0, 0.82, 0.40, 0.95)
    else
        Theme.setColor(c.accentBright, 0.92)
    end
    g.rectangle("fill", x1, barY, colW * peakFrac, 5)
    if peakChanged then
        drawMeterPreviewDelta(x1, barY, colW, 5, peakFrac, simPeakFrac, peakImproved)
    end
    g.setColor(1, 1, 1, 0.90)
    g.rectangle("fill", x1 + colW - 2, barY - 2, 2, 9)

    -- Top Row Right: TOTAL MASS
    local weightStatus = summary.weightStatus or "normal"
    local weightBlocked = (weightStatus == "blocked")
    local weightOverload = (weightStatus == "overload")
    local weightPct = summary.weightPct or 0
    local weightDanger = ArmoryUI.getWeightOverloadTone(weightStatus, weightPct) == "danger"
    local weightMaxLimit = summary.weightMaxLimit or 0
    local slotFrac = cur.totalSlots > 0 and math.min(1, cur.usedSlots / cur.totalSlots) or 0
    local massFrac = weightMaxLimit > 0 and math.min(1, cur.totalWeight / weightMaxLimit) or slotFrac

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.95)
    g.print("TOTAL MASS", x2, mY)
    g.setFont(fSpec)
    local massChanged = sim ~= nil and sim.totalWeight ~= cur.totalWeight
    local simMassFrac, massImproved = massFrac, false
    if massChanged then
        local simMaxLimit = sim.weightMaxLimit or weightMaxLimit
        local simSlotFrac = sim.totalSlots > 0 and math.min(1, sim.usedSlots / sim.totalSlots) or 0
        simMassFrac = simMaxLimit > 0 and math.min(1, sim.totalWeight / simMaxLimit) or simSlotFrac
        massImproved = sim.totalWeight < cur.totalWeight

        local curCol
        if weightDanger then
            curCol = { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 0.70 }
        elseif weightOverload then
            curCol = { c.warningBright[1], c.warningBright[2], c.warningBright[3], 0.70 }
        else
            curCol = { c.textHero[1], c.textHero[2], c.textHero[3], 0.55 }
        end
        local simStatus = sim.weightStatus or "normal"
        local simTone = ArmoryUI.getWeightOverloadTone(simStatus, sim.weightPct)
        local simCol
        if simStatus == "blocked" then
            simCol = { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 1.0 }
        elseif massImproved then
            simCol = { 0.35, 0.85, 1.0, 1.0 }
        elseif simTone == "danger" then
            simCol = { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 1.0 }
        elseif simTone == "warning" then
            simCol = { c.warningBright[1], c.warningBright[2], c.warningBright[3], 1.0 }
        else
            simCol = { 1.0, 0.39, 0.39, 1.0 }
        end
        local curStr = string.format("%d", cur.totalWeight)
        local simStr = simMaxLimit > 0
            and string.format("%d t (%d%%)", sim.totalWeight, sim.weightPct or 0)
            or string.format("%d t", sim.totalWeight)
        drawMeterPreviewText(fSpec, x2, mY - 1, w2, curStr, simStr, curCol, simCol,
            mY - 1 + fSpec:getHeight() * 0.5)
    else
        if weightDanger then
            Theme.setColor(c.dangerBright, 0.98)
        elseif weightOverload then
            Theme.setColor(c.warningBright, 0.98)
        else
            Theme.setColor(c.textHero, 0.96)
        end
        local massText = weightMaxLimit > 0
            and string.format("%d t (%d%%)", cur.totalWeight, weightPct)
            or string.format("%d t", cur.totalWeight)
        g.printf(massText, x2, mY - 1, w2, "right")
    end

    g.setColor(0.43, 0.66, 0.75, 0.16)
    g.rectangle("fill", x2, barY, w2, 5)
    if weightDanger then
        Theme.setColor(c.dangerBright, 0.95)
    elseif weightOverload then
        Theme.setColor(c.warning, 0.95)
    else
        Theme.setColor(c.accent, 0.88)
    end
    g.rectangle("fill", x2, barY, w2 * massFrac, 5)
    if massChanged then
        drawMeterPreviewDelta(x2, barY, w2, 5, massFrac, simMassFrac, massImproved)
    end
    if weightMaxLimit > 0 then
        local warnTickX = x2 + math.floor(w2 * (2 / 3) + 0.5) - 1
        Theme.setColor(c.warningBright, 0.85)
        g.rectangle("fill", warnTickX, barY - 2, 2, 9)
        Theme.setColor(c.dangerBright, 0.90)
        g.rectangle("fill", x2 + w2 - 2, barY - 2, 2, 9)
    end

    -- Bottom Row: Mandatory checks & Sortie Status Tag
    local stY = barY + 12
    local reqItems = {
        { label = "MAIN", ok = (summary.primaryWeaponCount or 0) >= 1, step = 54 },
        { label = "THR",  ok = (summary.thrusterCount or 0) >= 1,      step = 48 },
        { label = "GEN",  ok = (summary.generatorCount or 0) >= 1,     step = 48 },
    }
    local rx = dx
    local checkCy = stY + 15
    g.setFont(fMicro)
    for _, req in ipairs(reqItems) do
        local col = req.ok and c.accentBright or c.dangerBright
        g.setColor(col[1], col[2], col[3], 0.96)
        drawStatusMark(rx + 4, checkCy, 4.0, req.ok)
        g.print(req.label, rx + 12, checkCy - fMicro:getHeight() * 0.5)
        rx = rx + (req.step or 50)
    end

    local flagText, flagCol
    if ch.locked then
        flagText, flagCol = "CHASSIS LOCKED", c.dangerBright
    elseif not isValid then
        if weightBlocked then
            flagText = "OVERLOAD BLOCKED"
        elseif enShortage then
            flagText = "GJ SHORTFALL"
        else
            flagText = "REQ MISSING"
        end
        flagCol = c.dangerBright
    elseif weightOverload then
        flagText, flagCol = "OVERBURDENED", weightDanger and c.dangerBright or c.warning
    else
        flagText, flagCol = "SORTIE STANDBY", c.accentBright
    end
    local flagW = math.max(116, fMicro:getWidth(flagText) + 18)
    local flagH = 22
    local flagX, flagY = dx + dw - flagW, stY + 4
    g.setColor(flagCol[1] * 0.20, flagCol[2] * 0.20, flagCol[3] * 0.20, 0.65)
    g.rectangle("fill", flagX, flagY, flagW, flagH)
    g.setColor(flagCol[1], flagCol[2], flagCol[3], 0.68)
    g.setLineWidth(1)
    g.rectangle("line", flagX + 0.5, flagY + 0.5, flagW - 1, flagH - 1)
    g.setColor(flagCol[1], flagCol[2], flagCol[3], 0.98)
    g.printf(flagText, flagX, flagY + math.floor((flagH - fMicro:getHeight()) * 0.5), flagW, "center")
end

function ArmoryUI:_drawFooter(inv, width)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local sf = self:_getStaticFrame()

    -- Static concave bottom divider line & glowing corner joint nodes
    Theme.setColor(P.railLine, 0.28)
    g.setLineWidth(1)
    g.line((table.unpack or unpack)(sf.botPts))
    if m and m.lightMeshes and m.lightMeshes.flareHalo then
        g.setBlendMode("add")
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.leftInnerX, sf.midBotY, 4.5, 4.5, 0.48)
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.rightInnerX, sf.midBotY, 4.5, 4.5, 0.48)
        g.setBlendMode("alpha")
    end
    Theme.setColor(P.iceWhite, 0.86)
    g.circle("fill", sf.leftInnerX, sf.midBotY, 1.35)
    g.circle("fill", sf.rightInnerX, sf.midBotY, 1.35)

    local guides
    if self.viewMode == "techtree" then
        guides = {
            { key = "LMB", label = I18n.t("techTree.guide.hold") },
            { key = "DRAG", label = I18n.t("techTree.guide.pan") },
            { key = "WHEEL", label = I18n.t("techTree.guide.zoom") },
            { key = "F", label = I18n.t("techTree.guide.fit") },
            { key = "C", label = I18n.t("armory.guide.assembly") },
            { key = "ESC", label = I18n.t("armory.guide.back") },
        }
    elseif self.viewMode == "parts" then
        guides = {
            { key = "LMB", label = I18n.t("armory.guide.equip") },
            { key = "RMB/ESC", label = I18n.t("armory.guide.back") },
            { key = "TAB", label = I18n.t("armory.guide.spec") },
            { key = "C", label = I18n.t("armory.guide.techTree") },
        }
    else
        guides = {
            { key = "LMB", label = I18n.t("armory.guide.openSlot") },
            { key = "RMB", label = I18n.t("armory.guide.unequip") },
            { key = "TAB", label = I18n.t("armory.guide.spec") },
            { key = "C", label = I18n.t("armory.guide.techTree") },
            { key = "ESC", label = I18n.t("armory.guide.exit") },
        }
    end

    local totalW = 0
    for i, item in ipairs(guides) do
        local kw = math.max(22, fMicro:getWidth(item.key) + 10)
        local lw = fMicro:getWidth(item.label)
        item.kw = kw
        item.lw = lw
        totalW = totalW + kw + 5 + lw + (i < #guides and 14 or 0)
    end

    local rightEdge = RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w
    local gx0 = rightEdge - totalW
    local ky = sf.botLineVY + 6

    local function drawGuidesContent()
        local gx = gx0
        for _, item in ipairs(guides) do
            drawKeycap(gx, ky, item.kw, 16, item.key, fMicro, 0.92)
            g.setFont(fMicro)
            Theme.setColor(c.textMuted, 0.90)
            g.print(item.label, gx + item.kw + 5, ky + math.floor((16 - fMicro:getHeight()) * 0.5))
            gx = gx + item.kw + 5 + item.lw + 14
        end
    end

    if self._frostedActive and self.fx then
        local margin = 12
        local ox = math.min(RIGHT_PANEL_RECT.x, gx0) - margin
        local oy = ky - margin
        local cw = rightEdge - ox + margin
        local ch = 16 + margin * 2
        local canvas, pScale = self.fx:ensureAuxCanvas("footerGuideCanvas", cw, ch)
        if canvas then
            g.push("all")
            g.setCanvas(canvas)
            g.origin()
            g.setScissor()
            g.clear(0, 0, 0, 0)
            g.scale(pScale, pScale)
            g.translate(-ox, -oy)
            drawGuidesContent()
            g.pop()
            self.fx:drawPerspectiveCanvas(sf.rightTransform, canvas, ox, oy, cw, ch, 1)
        else
            drawGuidesContent()
        end
    else
        g.push()
        g.translate(rightEdge, ky)
        g.shear(0, sf.rightBotSlope)
        g.translate(-rightEdge, -ky)
        drawGuidesContent()
        g.pop()
    end
end

function ArmoryUI:_drawExitModal(width, height)
    if not self.exitModal then return end
    local g = love.graphics
    local c = Theme.colors
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13
    local ox, oy, ow, oh = Display.virtualOverscanBounds()

    g.setColor(0.01, 0.015, 0.03, 0.80)
    g.rectangle("fill", math.min(0, ox), math.min(0, oy), math.max(width, ow), math.max(height, oh))

    local mw, mh = 520, 248
    local mx = math.floor((width - mw) * 0.5)
    local my = math.floor((height - mh) * 0.5)

    g.setColor(0.035, 0.025, 0.042, 0.96)
    g.rectangle("fill", mx, my, mw, mh)
    Theme.setColor(c.dangerBright, 0.90)
    g.setLineWidth(1.5)
    g.line(mx, my + 0.5, mx + mw, my + 0.5)
    Theme.setColor(c.danger, 0.45)
    g.setLineWidth(1)
    g.line(mx, my + mh - 0.5, mx + mw, my + mh - 0.5)

    g.setColor(c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 0.95)
    drawWarningTriangle(mx + 30, my + 30, 8)

    g.setFont(fRow)
    Theme.setColor(c.dangerText, 1)
    g.print(I18n.t("armory.modal.title"), mx + 50, my + 21)

    g.setFont(fSpec)
    Theme.setColor(c.textPrimary, 0.94)
    local y = my + 62
    for i = 1, math.min(4, #(self.exitModal.warnings or {})) do
        g.print("· " .. self.exitModal.warnings[i].message, mx + 24, y)
        y = y + 24
    end

    local btnY = my + mh - 52
    local btnW = 216
    local stayX = mx + 26
    local revertX = mx + mw - btnW - 26

    local hoverStay = pointInRect(self._drawMouseX, self._drawMouseY, stayX, btnY, btnW, 34)
    local hmStay = self:_itemHover("btn:modalStay", hoverStay)
    local pushedStay = pushItemTransform(stayX, btnY, btnW, 34, hmStay, { scaleAmp = 0.032 })
    g.setColor(
        Theme.lerp(P.plateDark[1], P.plateLeft[1], hmStay),
        Theme.lerp(P.plateDark[2], P.plateLeft[2], hmStay),
        Theme.lerp(P.plateDark[3], P.plateLeft[3], hmStay),
        0.92
    )
    g.rectangle("fill", stayX, btnY, btnW, 34)
    Theme.setColor(hmStay > 0.2 and P.iceBright or P.iceGlow, 0.88)
    g.setLineWidth(1)
    g.rectangle("line", stayX + 0.5, btnY + 0.5, btnW - 1, 33)
    Theme.setColor(P.iceWhite, 0.96)
    g.rectangle("fill", stayX, btnY, 3, 34)
    g.setFont(fSpec)
    Theme.setColor(P.iceWhite, 1)
    g.printf(I18n.t("armory.modal.stay"), stayX, btnY + math.floor((34 - fSpec:getHeight()) * 0.5), btnW, "center")
    if pushedStay then g.pop() end
    self:addRegion(stayX, btnY, btnW, 34, { type = "modalStay" })

    local hoverRevert = pointInRect(self._drawMouseX, self._drawMouseY, revertX, btnY, btnW, 34)
    local hmRev = self:_itemHover("btn:modalRevert", hoverRevert)
    local pushedRev = pushItemTransform(revertX, btnY, btnW, 34, hmRev, { scaleAmp = 0.032 })
    Theme.setColor(hmRev > 0.2 and c.dangerSelectedBg or c.dangerBg, 0.96)
    g.rectangle("fill", revertX, btnY, btnW, 34)
    Theme.setColor(hmRev > 0.2 and c.dangerBright or c.dangerBorder, 0.92)
    g.setLineWidth(1)
    g.rectangle("line", revertX + 0.5, btnY + 0.5, btnW - 1, 33)
    Theme.setColor(c.dangerBright, 0.96)
    g.rectangle("fill", revertX, btnY, 3, 34)
    Theme.setColor(c.dangerSelectedText, 1)
    g.printf(I18n.t("armory.modal.revertExit"), revertX, btnY + math.floor((34 - fSpec:getHeight()) * 0.5), btnW, "center")
    if pushedRev then g.pop() end
    self:addRegion(revertX, btnY, btnW, 34, { type = "modalRevertExit" })
end

function ArmoryUI:draw(inv, fonts, width, height)
    self:_ensureFonts(fonts)
    local m = self:_ensureMeshes()
    self._hoveredItemKeys = {}
    self:_updateTransforms(0)

    local activeInv = self:activeInventory(inv)
    self:_syncSlotSelection(activeInv)
    local isValid, _, summary = activeInv:validateLoadout(false)
    local g = love.graphics
    self.hitRegions = {}

    local _, _, vpW, vpH = Display.viewportRect()
    local fxReady = self.fx ~= nil and self.fx:ensureReady(
        vpW, vpH,
        LEFT_PANEL_RECT.w, LEFT_PANEL_RECT.h,
        RIGHT_PANEL_RECT.w, RIGHT_PANEL_RECT.h
    )

    g.push("all")

    -- 1. Backdrop + Daemon X Machina technical grid + Gaussian blur pass
    if fxReady and self._backdropCaptured then
        g.push("all")
        g.setCanvas(self.fx.backdropCanvas)
        g.origin()
        g.setScissor()
        g.scale(vpW / width, vpH / height)
        self.fx:drawBackdropGrid(width, height, self.time, self.parallaxX, self.parallaxY, m.lightMeshes)
        g.pop()

        self.fx:blurBackdrop()

        g.push("all")
        g.setBlendMode("alpha")
        g.setColor(1, 1, 1, 1)
        g.draw(self.fx.backdropCanvas, 0, 0, 0, width / vpW, height / vpH)
        g.pop()
        self._backdropCaptured = false
    else
        self.fx:drawBackdropGrid(width, height, self.time, self.parallaxX, self.parallaxY, m.lightMeshes)
        if fxReady then
            g.push("all")
            g.setCanvas(self.fx.backdropCanvas)
            g.origin()
            g.setScissor()
            g.clear(0.010, 0.018, 0.040, 1)
            g.scale(vpW / width, vpH / height)
            self.fx:drawBackdropGrid(width, height, self.time, self.parallaxX, self.parallaxY, m.lightMeshes)
            g.pop()
            self.fx:blurBackdrop()
        end
    end

    -- 2. Center Hangar & Tech Tree transition layer
    self._frostedActive = fxReady
    local rawProgress = self.techTreeProgress or 0
    local easedT = self.techTreeMix or 0
    local assemblyAlpha = 1 - Theme.smoothstep(0.0, 0.58, rawProgress)

    if assemblyAlpha > 0.01 then
        self:_drawCenterHangar(activeInv, summary, assemblyAlpha)
    end

    if rawProgress > 0 and self.techTreeUI then
        local sf = self:_getStaticFrame()
        local hpy = math.floor(sf.midTopY + 8)
        local hph = math.floor(sf.midBotY - 8) - hpy
        local hangarShipX = 632 + (self.parallaxX or 0) * ArmoryFX.CONFIG.centerParallaxX
        local hangarShipY = math.floor(hpy + hph * 0.5) + 6 + (self.parallaxY or 0) * ArmoryFX.CONFIG.centerParallaxY
        self.techTreeUI:draw(
            activeInv,
            easedT,
            rawProgress,
            self.fx,
            fxReady,
            self.localFonts,
            m,
            self.parallaxX,
            self.parallaxY,
            self.panelTransforms.right,
            self.panelLocalCursor.right,
            hangarShipX,
            hangarShipY,
            sf,
            self.panelTransforms.left,
            self.panelLocalCursor.left
        )
    end

    -- 3. Tilted Frosted-Glass Side Panels (fade out smoothly when entering Tech Tree)
    if assemblyAlpha > 0.01 then
        if fxReady then
            local cfg = ArmoryFX.CONFIG
            local margin = cfg.canvasMargin
            local pScale = self.fx.panelCanvasScale or 1

            -- Left Wing Frosted Panes
            local tLeft = self.panelTransforms.left
            local curLeft = self.panelLocalCursor.left
            if self.viewMode == "parts" then
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_PARTS_LIST_RECT, curLeft, self.time, assemblyAlpha)
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_PARTS_SPEC_RECT, curLeft, self.time, assemblyAlpha)
            else
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_OVERVIEW_TOP_RECT, curLeft, self.time, assemblyAlpha)
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_OVERVIEW_BRIEF_RECT, curLeft, self.time, assemblyAlpha)
            end

            -- Left Wing UI Content -> Offscreen Canvas -> Perspective Composite
            do
                local ox = LEFT_PANEL_RECT.x - margin
                local oy = LEFT_PANEL_RECT.y - margin
                local cw = LEFT_PANEL_RECT.w + margin * 2
                local ch = LEFT_PANEL_RECT.h + margin * 2
                self._activeRegionSpace = "left"
                self._activeCanvasTransform = { ox = ox, oy = oy, scale = pScale }
                self._drawMouseX, self._drawMouseY = self:_screenToPanel("left", self.mouseX, self.mouseY)
                self._elevatedLeftCards = {}

                g.push("all")
                g.setCanvas(self.fx.leftCanvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(-ox, -oy)
                if self.viewMode == "parts" then
                    self:_drawPartSelectList(activeInv)
                    self:_drawPartSpecPanel(activeInv, summary)
                else
                    self:_drawOverviewLeft(activeInv, summary)
                    self:_drawOverviewBrief(activeInv, summary)
                end
                g.pop()

                self.fx:drawPerspectiveCanvas(tLeft, self.fx.leftCanvas, ox, oy, cw, ch, assemblyAlpha)

                if self._elevatedLeftCards and #self._elevatedLeftCards > 0 then
                    local elevList = self._elevatedLeftCards
                    table.sort(elevList, function(a, b) return a.hm < b.hm end)
                    local maxHm = elevList[#elevList].hm
                    self.fx:blurLeftCanvas(maxHm)

                    for _, e in ipairs(elevList) do
                        local sc = 1 + 0.048 * e.hm
                        local ew = e.listW * sc
                        local eh = e.rowH * sc
                        local ex = e.listX + e.listW * 0.5 + 5.5 * e.hm - ew * 0.5
                        local ey = e.y + e.rowH * 0.5 - 1.5 * e.hm - eh * 0.5
                        local clipTop = e.listY - 4
                        local clipBot = e.listY + e.listH + 4
                        local cy0 = math.max(clipTop, ey)
                        local cy1 = math.min(clipBot, ey + eh)
                        if cy1 > cy0 then
                            self.fx:drawPerspectiveCardBlurBackdrop(
                                tLeft,
                                { x = ex, y = cy0, w = ew, h = cy1 - cy0 },
                                ox, oy, cw, ch,
                                e.hm * assemblyAlpha, -0.018 * e.hm
                            )
                        end
                    end

                    if self.fx.elevatedCanvas then
                        local e0 = elevList[1]
                        g.push("all")
                        g.setCanvas(self.fx.elevatedCanvas)
                        g.origin()
                        g.setScissor()
                        g.clear(0, 0, 0, 0)
                        g.scale(pScale, pScale)
                        g.translate(-ox, -oy)
                        self:_applyListScissor(e0.listX, e0.listY, e0.listW, e0.listH, 18, 4)
                        for _, e in ipairs(elevList) do
                            e.drawFn(e)
                        end
                        g.pop()

                        self.fx:drawPerspectiveCanvas(tLeft, self.fx.elevatedCanvas, ox, oy, cw, ch, assemblyAlpha)
                    end
                end
                self._elevatedLeftCards = nil
            end

            -- Right Wing Frosted Pane
            local tRight = self.panelTransforms.right
            local curRight = self.panelLocalCursor.right
            self.fx:drawPerspectiveGlassPane(tRight, RIGHT_PANEL_RECT, curRight, self.time, assemblyAlpha)

            -- Right Wing UI Content -> Offscreen Canvas -> Perspective Composite
            do
                local ox = RIGHT_PANEL_RECT.x - margin
                local oy = RIGHT_PANEL_RECT.y - margin
                local cw = RIGHT_PANEL_RECT.w + margin * 2
                local ch = RIGHT_PANEL_RECT.h + margin * 2
                self._activeRegionSpace = "right"
                self._activeCanvasTransform = { ox = ox, oy = oy, scale = pScale }
                self._drawMouseX, self._drawMouseY = self:_screenToPanel("right", self.mouseX, self.mouseY)

                g.push("all")
                g.setCanvas(self.fx.rightCanvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(-ox, -oy)
                self:_drawShipSpecPanel(activeInv, isValid, summary)
                g.pop()

                self.fx:drawPerspectiveCanvas(tRight, self.fx.rightCanvas, ox, oy, cw, ch, assemblyAlpha)
            end

            self._activeRegionSpace = "screen"
            self._activeCanvasTransform = nil
            self._drawMouseX, self._drawMouseY = self.mouseX, self.mouseY
        elseif assemblyAlpha > 0.35 then
            self._activeRegionSpace = "screen"
            self._activeCanvasTransform = nil
            self._drawMouseX, self._drawMouseY = self.mouseX, self.mouseY
            if self.viewMode == "parts" then
                self:_drawPartSelectList(activeInv)
                self:_drawPartSpecPanel(activeInv, summary)
            else
                self:_drawOverviewLeft(activeInv, summary)
                self:_drawOverviewBrief(activeInv, summary)
            end
            self:_drawShipSpecPanel(activeInv, isValid, summary)
        end
    end

    -- 4. Header, Footer & Modal in screen space
    self._activeRegionSpace = "screen"
    self._activeCanvasTransform = nil
    self._drawMouseX, self._drawMouseY = self.mouseX, self.mouseY
    self:_drawHeader(activeInv, fonts, width, isValid)
    self:_drawFooter(activeInv, width)
    if assemblyAlpha > 0.01 then
        if fxReady and assemblyAlpha < 0.99 then
            local deckY = math.floor(self:_getStaticFrame().midBotY)
            local deckH = math.max(80, height - deckY)
            local deckCanvas, pScale = self.fx:ensureAuxCanvas("bottomDeckCanvas", width, deckH)
            if deckCanvas then
                g.push("all")
                g.setCanvas(deckCanvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(0, -deckY)
                self:_drawBottomReadinessDeck(activeInv, isValid, summary)
                g.pop()

                g.push("all")
                g.setBlendMode("alpha", "premultiplied")
                g.setColor(assemblyAlpha, assemblyAlpha, assemblyAlpha, assemblyAlpha)
                g.draw(deckCanvas, 0, deckY, 0, 1 / pScale, 1 / pScale)
                g.pop()
            else
                self:_drawBottomReadinessDeck(activeInv, isValid, summary)
            end
        else
            self:_drawBottomReadinessDeck(activeInv, isValid, summary)
        end
    end
    self:_drawExitModal(width, height)
    g.pop()
    return activeInv
end

function ArmoryUI:tryExit(inv)
    local activeInv = self:activeInventory(inv)
    local isValid, warnings = activeInv:validateLoadout(false)
    if isValid then
        Sfx.play("ui_click")
        return activeInv, "saveAndExit"
    end
    Sfx.play("ui_error")
    self.exitModal = { warnings = warnings }
    return activeInv, nil
end

function ArmoryUI:mousemoved(inv, x, y)
    if math.abs(x - (self.mouseX or x)) > 0.5 or math.abs(y - (self.mouseY or y)) > 0.5 then
        self._wheelScrollCooldown = 0
    end
    self.mouseX, self.mouseY = x, y
    self:_updateTransforms(0)

    if self.exitModal then
        self.hoveredCatalogDef = nil
        self.hoveredSlotId = nil
        self.hoveredUnequip = false
        return
    end

    local foundIdx = nil
    local foundCatalogDef = nil
    local foundSlotId = nil
    local foundUnequip = false
    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        local lx, ly = self:_screenToPanel(r.space, x, y)
        if pointInRect(lx, ly, r.x, r.y, r.w, r.h) then
            foundIdx = i
            if r.action then
                if r.action.type == "catalogItem" then
                    foundCatalogDef = r.action.def
                    self.selectedPartIndex = r.action.index or self.selectedPartIndex
                elseif r.action.type == "overviewSlot" then
                    foundSlotId = r.action.slotId
                elseif r.action.type == "unequipSelectedSlot" then
                    foundUnequip = true
                end
            end
            break
        end
    end
    if foundIdx and foundIdx ~= self.hoveredRegionIndex then
        Sfx.play("ui_hover")
    end
    self.hoveredRegionIndex = foundIdx
    self.hoveredCatalogDef = foundCatalogDef
    self.hoveredSlotId = foundSlotId
    self.hoveredUnequip = foundUnequip

    if self.viewMode == "techtree" and self.techTreeUI then
        self.techTreeUI:mousemoved(x, y)
    end
end

function ArmoryUI:mousepressed(inv, x, y, button)
    self.mouseX, self.mouseY = x, y
    local activeInv = self:activeInventory(inv)

    if self.exitModal then
        if button == 2 then
            self.exitModal = nil
            Sfx.play("ui_click")
            return activeInv, nil
        end
        if button == 1 then
            for i = #self.hitRegions, 1, -1 do
                local r = self.hitRegions[i]
                local lx, ly = self:_screenToPanel(r.space, x, y)
                if pointInRect(lx, ly, r.x, r.y, r.w, r.h) and r.action then
                    if r.action.type == "modalStay" then
                        self.exitModal = nil
                        Sfx.play("ui_click")
                        return activeInv, nil
                    elseif r.action.type == "modalRevertExit" then
                        self.exitModal = nil
                        Sfx.play("ui_click")
                        return self.baselineInventory:clone(), "cancelExit"
                    end
                end
            end
        end
        return activeInv, nil
    end

    if self.viewMode == "techtree" then
        if button == 1 then
            for i = #self.hitRegions, 1, -1 do
                local r = self.hitRegions[i]
                local lx, ly = self:_screenToPanel(r.space, x, y)
                if pointInRect(lx, ly, r.x, r.y, r.w, r.h) and r.action then
                    local a = r.action
                    if a.type == "saveAndExit" then
                        return self:tryExit(activeInv)
                    elseif a.type == "switchModeTab" then
                        return self:setViewMode(activeInv, a.mode), nil
                    elseif a.type == "switchChassis" then
                        local nextInv = self:switchChassis(activeInv, a.dir)
                        return nextInv, "chassisChanged"
                    end
                end
            end
        end
        if self.techTreeUI then
            self.techTreeUI:mousepressed(activeInv.chassisId, x, y, button)
        end
        return activeInv, nil
    end

    if button == 2 then
        if self.viewMode == "parts" then
            self.viewMode = "overview"
            self.hoveredCatalogDef = nil
            self.hoveredUnequip = false
            self.simCache = nil
            Sfx.play("ui_click")
            return activeInv, nil
        end
        for i = #self.hitRegions, 1, -1 do
            local r = self.hitRegions[i]
            local lx, ly = self:_screenToPanel(r.space, x, y)
            if pointInRect(lx, ly, r.x, r.y, r.w, r.h) and r.action and r.action.type == "overviewSlot" then
                local slot = r.action.slot
                if slot and slot.module then
                    if activeInv.chassis and activeInv.chassis.locked then
                        Sfx.play("ui_error")
                        return activeInv, nil
                    end
                    activeInv:unequipModule(slot.id)
                    self.selectedSlotId = slot.id
                    self.activeCategory = slot.slotType
                    self.simCache = nil
                    Sfx.play("ui_click")
                    return activeInv, "changed"
                end
                return activeInv, nil
            end
        end
        return activeInv, nil
    end

    if button ~= 1 then return activeInv, nil end

    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        local lx, ly = self:_screenToPanel(r.space, x, y)
        if pointInRect(lx, ly, r.x, r.y, r.w, r.h) then
            local a = r.action
            if a.type == "saveAndExit" then
                return self:tryExit(activeInv)
            elseif a.type == "switchModeTab" then
                return self:setViewMode(activeInv, a.mode), nil
            elseif a.type == "resetStarter" then
                local resetInv = Inventory.newStarter({ chassisId = ChassisData.DEFAULT_ID })
                self.chassisDrafts[resetInv.chassisId] = resetInv
                self.chassisIndex = ChassisData.get(resetInv.chassisId).index or 1
                self.viewMode = "overview"
                self.selectedSlotId = nil
                self:_syncSlotSelection(resetInv)
                self.hoveredCatalogDef = nil
                self.hoveredSlotId = nil
                self.hoveredUnequip = false
                self.simCache = nil
                Sfx.play("ui_equip")
                return resetInv, "changed"
            elseif a.type == "toggleSpecMode" then
                self.specMode = (self.specMode == "full") and "compact" or "full"
                Sfx.play("ui_click")
                return activeInv, nil
            elseif a.type == "switchChassis" then
                local nextInv = self:switchChassis(activeInv, a.dir)
                return nextInv, "chassisChanged"
            elseif a.type == "overviewSlot" then
                self.selectedSlotId = a.slotId
                if a.slot then
                    self.activeCategory = a.slot.slotType
                end
                self:_enterPartSelect(activeInv, a.slot)
                return activeInv, nil
            elseif a.type == "backToOverview" then
                self.viewMode = "overview"
                self.hoveredCatalogDef = nil
                self.hoveredUnequip = false
                self.simCache = nil
                Sfx.play("ui_click")
                return activeInv, nil
            elseif a.type == "stepSlot" then
                self:_stepSlot(activeInv, a.dir)
                return activeInv, nil
            elseif a.type == "unequipSelectedSlot" then
                if activeInv.chassis and activeInv.chassis.locked then
                    Sfx.play("ui_error")
                    return activeInv, nil
                end
                if self.selectedSlotId and activeInv:unequipModule(self.selectedSlotId) then
                    self.hoveredUnequip = false
                    self.simCache = nil
                    Sfx.play("ui_click")
                    return activeInv, "changed"
                end
                return activeInv, nil
            elseif a.type == "catalogItem" then
                if activeInv.chassis and activeInv.chassis.locked then
                    Sfx.play("ui_error")
                    return activeInv, nil
                end
                local targetSlot = self.selectedSlotId and activeInv:getSlot(self.selectedSlotId) or nil
                if targetSlot and targetSlot.slotType == a.def.category then
                    local ok = activeInv:equipModule(targetSlot.id, a.def.id)
                    if ok then
                        self.selectedPartIndex = a.index or self.selectedPartIndex
                        self.simCache = nil
                        Sfx.play("ui_equip")
                        return activeInv, "changed"
                    end
                end
                Sfx.play("ui_error")
                return activeInv, nil
            end
        end
    end

    return activeInv, nil
end

function ArmoryUI:mousereleased(inv, x, y, button)
    self.mouseX, self.mouseY = x, y
    if self.techTreeUI then
        self.techTreeUI:mousereleased(x, y, button)
    end
    return self:activeInventory(inv), nil
end

function ArmoryUI:wheelmoved(x, y, wx, wy)
    if self.exitModal then return end
    if self.viewMode == "techtree" and self.techTreeUI then
        self.techTreeUI:wheelmoved(x, y, wx, wy)
        return
    end
    local lx, ly = self:_screenToPanel("left", self.mouseX, self.mouseY)
    if self.viewMode == "parts" and self.catalogListRect then
        if pointInRect(lx, ly,
                self.catalogListRect.x, self.catalogListRect.y,
                self.catalogListRect.w, self.catalogListRect.h) then
            self.catalogScroll = Theme.clamp(self.catalogScroll - (wy or 0) * 44, 0, self.catalogMaxScroll)
            self.catalogScrollTarget = self.catalogScroll
            self._wheelScrollCooldown = 0.14
            self._autoScrollHoveredKey = nil
        end
    elseif self.viewMode == "overview" and self.slotListRect then
        if pointInRect(lx, ly,
                self.slotListRect.x, self.slotListRect.y,
                self.slotListRect.w, self.slotListRect.h) then
            self.slotScroll = Theme.clamp(self.slotScroll - (wy or 0) * 44, 0, self.slotMaxScroll)
            self.slotScrollTarget = self.slotScroll
            self._wheelScrollCooldown = 0.14
            self._autoScrollHoveredKey = nil
        end
    end
end

function ArmoryUI:keypressed(inv, key)
    local activeInv = self:activeInventory(inv)
    if self.exitModal then
        if key == "escape" or key == "return" or key == "kpenter" then
            self.exitModal = nil
            Sfx.play("ui_click")
        end
        return activeInv, nil
    end

    if key == "c" then
        local nextMode = (self.viewMode == "techtree") and (self.lastAssemblyMode or "overview") or "techtree"
        self:setViewMode(activeInv, nextMode)
        return activeInv, nil
    end

    if self.viewMode == "techtree" then
        if key == "escape" then
            self:setViewMode(activeInv, self.lastAssemblyMode or "overview")
            return activeInv, nil
        elseif key == "left" then
            local nextInv = self:switchChassis(activeInv, -1)
            return nextInv, "chassisChanged"
        elseif key == "right" then
            local nextInv = self:switchChassis(activeInv, 1)
            return nextInv, "chassisChanged"
        elseif key == "f" and self.techTreeUI then
            self.techTreeUI:fitView(false)
            Sfx.play("ui_click")
            return activeInv, nil
        end
        return activeInv, nil
    end

    if key == "tab" then
        self.specMode = (self.specMode == "full") and "compact" or "full"
        Sfx.play("ui_click")
        return activeInv, nil
    end

    if self.viewMode == "parts" then
        local slot = self:_syncSlotSelection(activeInv)
        local defs = ModulesData.getByCategory(slot and slot.slotType or self.activeCategory)
        if key == "escape" then
            self.viewMode = "overview"
            self.hoveredCatalogDef = nil
            self.hoveredUnequip = false
            self.simCache = nil
            Sfx.play("ui_click")
            return activeInv, nil
        elseif key == "left" then
            self:_stepSlot(activeInv, -1)
            return activeInv, nil
        elseif key == "right" then
            self:_stepSlot(activeInv, 1)
            return activeInv, nil
        elseif key == "up" and #defs > 0 then
            self.selectedPartIndex = ((self.selectedPartIndex - 2) % #defs) + 1
            self.hoveredCatalogDef = nil
            self.simCache = nil
            Sfx.play("ui_hover")
            return activeInv, nil
        elseif key == "down" and #defs > 0 then
            self.selectedPartIndex = (self.selectedPartIndex % #defs) + 1
            self.hoveredCatalogDef = nil
            self.simCache = nil
            Sfx.play("ui_hover")
            return activeInv, nil
        elseif (key == "return" or key == "kpenter") and #defs > 0 then
            local def = self.hoveredCatalogDef or defs[self.selectedPartIndex]
            if def and slot and slot.slotType == def.category then
                if activeInv:equipModule(slot.id, def.id) then
                    self.simCache = nil
                    Sfx.play("ui_equip")
                    return activeInv, "changed"
                end
            end
            return activeInv, nil
        end
    else
        if key == "escape" then
            return self:tryExit(activeInv)
        elseif key == "left" then
            local nextInv = self:switchChassis(activeInv, -1)
            return nextInv, "chassisChanged"
        elseif key == "right" then
            local nextInv = self:switchChassis(activeInv, 1)
            return nextInv, "chassisChanged"
        elseif key == "up" then
            self:_stepSlot(activeInv, -1)
            return activeInv, nil
        elseif key == "down" then
            self:_stepSlot(activeInv, 1)
            return activeInv, nil
        elseif key == "return" or key == "kpenter" then
            local slot = self:_syncSlotSelection(activeInv)
            if slot then
                self:_enterPartSelect(activeInv, slot)
            end
            return activeInv, nil
        end
    end

    return activeInv, nil
end

return ArmoryUI
