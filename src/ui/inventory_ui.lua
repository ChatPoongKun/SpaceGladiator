-- Read-only Combat Loadout Inspection & Mockup Rig Socketing Overlay (Tab / I).
-- Modules cannot be swapped during a run (Armory only). Players can inspect
-- all equipped hardpoint modules, view full derived ship telemetry, and test
-- socketing/unsocketing mockup Rigs onto module sockets.

local Display = require("src.core.display")
local I18n = require("src.core.i18n")
local Fonts = require("src.core.fonts")
local Units = require("src.core.units")
local ChassisData = require("src.data.chassis_data")
local ModulesData = require("src.data.modules_data")
local RigsData = require("src.data.rigs_data")
local Rarity = require("src.data.rarity")
local Inventory = require("src.progression.inventory")
local Theme = require("src.ui.theme")
local PartSpecView = require("src.ui.part_spec_view")
local Widgets = require("src.ui.widgets")
local Sfx = require("src.audio.sfx")

local InventoryUI = {}
InventoryUI.__index = InventoryUI

local getDefImage = PartSpecView.getDefImage

local function drawModuleIconOrFallback(g, def, cx, cy, boxSize, rc)
    local img = getDefImage(def)
    if img then
        local iw, ih = img:getDimensions()
        local sc = math.min(boxSize / iw, boxSize / ih)
        g.setColor(1, 1, 1, 0.98)
        g.draw(img, cx, cy, 0, sc, sc, iw * 0.5, ih * 0.5)
        return
    end
    local r = math.max(4, boxSize * 0.34)
    local col = rc or { 0.45, 0.88, 1.0 }
    g.setColor(col[1], col[2], col[3], 0.25)
    g.circle("fill", cx, cy, r)
    g.setColor(col[1], col[2], col[3], 0.90)
    g.circle("line", cx, cy, r)
end

local pointInRect = Widgets.pointInRect
local formatNum = PartSpecView.formatNum
local formatStatValue = Widgets.formatStatValue
local drawDiamond = PartSpecView.drawDiamond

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

local function drawSocketDiamonds(x, cy, count, color, alpha, step, r)
    local g = love.graphics
    count = count or 0
    if count <= 0 then return end
    step = step or 9
    r = r or 2.8
    g.setColor(color[1], color[2], color[3], alpha or 0.90)
    for i = 1, count do
        drawDiamond(x + (i - 1) * step, cy, r)
    end
end

local function resolveStatDelta(curVal, simVal, opts)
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

local function extractShipMetrics(inv, build)
    local fireRate = 0
    for _, mCfg in ipairs(build.weaponModules or {}) do
        local iv = mCfg.fireInterval or 0
        if iv > 0 then fireRate = fireRate + 1 / iv end
    end
    local continuousDrain = (build.thrustBatteryCost or 0) + (build.shieldRegenBatteryCost or 0) + (build.passiveBatteryDrain or 0)
    local recharge = build.batteryRecharge or 0
    local totalMaxBattery = build.maxBattery or 0
    local batteryReserve = build.batteryReserve or 0
    local usableMaxBattery = (build.usableMaxBattery ~= nil) and build.usableMaxBattery or math.max(0, totalMaxBattery - batteryReserve)
    return {
        maxHull = build.maxHull or 0,
        maxArmor = build.maxArmor or 0,
        maxShield = build.maxShield or 0,
        shieldRegen = build.shieldRegen or 0,
        shieldRegenDelay = build.shieldRegenDelay or Inventory.BASE_SHIELD_REGEN_DELAY,
        weaponCount = #(build.weaponModules or {}),
        fireRate = fireRate,
        maxDps = Inventory.computeBuildDps(build),
        maxWeaponBatteryCost = build.maxWeaponBatteryCost or 0,
        maxSpeed = build.maxSpeed or 0,
        boostSpeed = build.boostSpeed or 0,
        boostDuration = build.boostDuration or 0,
        turnSpeed = build.turnSpeed or 0,
        brake = build.brake or 0,
        thrust = build.thrust or 0,
        totalMaxBattery = totalMaxBattery,
        batteryReserve = batteryReserve,
        usableMaxBattery = usableMaxBattery,
        maxBattery = usableMaxBattery,
        netSupply = recharge - continuousDrain,
        boostCost = build.boostCost or 0,
        peakCost = build.maxSingleActionBatteryCost or 0,
        totalWeight = build.totalWeight or 0,
        usedSlots = inv:equippedSlotCount(),
        totalSlots = inv:totalSlotCount(),
    }
end

local drawStatusMark = Widgets.drawStatusMark
local drawKeycap = Widgets.drawKeycap

local function drawGlassPlane(self, x, y, w, h, title, rightText, rightColor)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes

    if m and m.planeFill then
        Theme.drawGradientRect(m.planeFill, x, y, w, h, 1)
    else
        g.setColor(0.028, 0.062, 0.104, 0.62)
        g.rectangle("fill", x, y, w, h)
    end

    Theme.setColor(c.accent, 0.30)
    g.setLineWidth(1)
    g.line(x, y + 0.5, x + w, y + 0.5)
    Theme.setColor(c.accent, 0.14)
    g.line(x, y + h - 0.5, x + w, y + h - 0.5)

    g.setLineWidth(2)
    Theme.setColor(c.accentBright, 0.92)
    g.line(x, y + 0.5, x + 7, y + 0.5)
    Theme.setColor(c.accentBright, 0.55)
    g.line(x + w - 7, y + 0.5, x + w, y + 0.5)

    local hdrH = 28
    if m and m.planeHdrWash then
        Theme.drawGradientRect(m.planeHdrWash, x, y + 1, w, hdrH - 1, 1)
    end
    Theme.setColor(c.accent, 0.16)
    g.setLineWidth(1)
    g.line(x, y + hdrH, x + w, y + hdrH)

    local fMicro = self.localFonts.micro10
    g.setFont(fMicro)
    Theme.setColor(c.accentBright, 0.94)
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

function InventoryUI.new()
    return setmetatable({
        selectedSlotId = nil,
        selectedSocketIndex = 1,
        mouseX = 0,
        mouseY = 0,
        messageKey = "inv.msg.default",
        messageArgDef = nil,
        hitRegions = {},
        hoveredIndex = nil,
        localFonts = nil,
        localFontScale = nil,
        localFontId = nil,
        meshes = nil,
        rigScroll = 0,
        rigMaxScroll = 0,
        rigFilterMode = "all",
        rigTrayRect = nil,
        hoveredInspect = nil,
        hoveredPreviewAction = nil,
    }, InventoryUI)
end

function InventoryUI:_getMessage()
    local key = self.messageKey or "inv.msg.default"
    if self.messageArgDef ~= nil then
        local rigName = RigsData.getName(self.messageArgDef)
        if rigName == "" then rigName = I18n.t("inv.rigFallback") end
        return I18n.t(key, rigName)
    end
    return I18n.t(key)
end

function InventoryUI:hasWarningPopup()
    return false
end

function InventoryUI:dismissWarningPopup()
end

function InventoryUI:_ensureFonts(fallbackFonts)
    local scale = math.max(1, Display.fontDpiScale())
    local fontId = Fonts.getFont()
    if self.localFonts and self.localFontScale == scale and self.localFontId == fontId then
        return self.localFonts
    end
    self.localFontScale = scale
    self.localFontId = fontId
    local function mk(size, fb)
        local ok, f = pcall(Fonts.newUIFont, size, scale, fontId)
        if ok and f then return f end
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

function InventoryUI:_ensureMeshes()
    if self.meshes then return self.meshes end
    local deep = Theme.colors.bgDeep
    local acc = Theme.colors.accent
    self.meshes = {
        leftScrim = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.84 },
            { pos = 0.65, deep[1], deep[2], deep[3], 0.56 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.00 },
        }, true),
        rightScrim = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.00 },
            { pos = 0.35, deep[1], deep[2], deep[3], 0.58 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.86 },
        }, true),
        planeFill = Theme.createGradientMesh({
            { pos = 0.00, 0.032, 0.070, 0.118, 0.72 },
            { pos = 1.00, 0.018, 0.042, 0.076, 0.54 },
        }, false),
        planeHdrWash = Theme.createGradientMesh({
            { pos = 0.00, acc[1], acc[2], acc[3], 0.14 },
            { pos = 0.85, acc[1], acc[2], acc[3], 0.00 },
            { pos = 1.00, acc[1], acc[2], acc[3], 0.00 },
        }, true),
        rowWash = Theme.createGradientMesh({
            { pos = 0.00, acc[1], acc[2], acc[3], 0.18 },
            { pos = 0.85, acc[1], acc[2], acc[3], 0.02 },
            { pos = 1.00, acc[1], acc[2], acc[3], 0.00 },
        }, true),
        fadingRule = Theme.createGradientMesh({
            { pos = 0.00, acc[1], acc[2], acc[3], 0.00 },
            { pos = 0.10, acc[1], acc[2], acc[3], 0.24 },
            { pos = 0.90, acc[1], acc[2], acc[3], 0.24 },
            { pos = 1.00, acc[1], acc[2], acc[3], 0.00 },
        }, true),
        sortieWash = Theme.createGradientMesh({
            { pos = 0.00, acc[1], acc[2], acc[3], 0.34 },
            { pos = 1.00, acc[1], acc[2], acc[3], 0.10 },
        }, true),
    }
    return self.meshes
end

function InventoryUI:addRegion(x, y, w, h, action)
    self.hitRegions[#self.hitRegions + 1] = { x = x, y = y, w = w, h = h, action = action }
end

function InventoryUI:_syncSelection(inv)
    if not inv or not inv.slots then return nil end
    local slot = self.selectedSlotId and inv:getSlot(self.selectedSlotId) or nil
    if not slot or not slot.module then
        for _, s in ipairs(inv.slots) do
            if s.module then
                slot = s
                break
            end
        end
    end
    if not slot then
        slot = inv.slots[1]
    end
    self.selectedSlotId = slot and slot.id or nil
    local maxSock = (slot and slot.module and slot.module.maxSockets) or 0
    if maxSock < 1 then
        self.selectedSocketIndex = 1
    else
        self.selectedSocketIndex = Theme.clamp(self.selectedSocketIndex or 1, 1, maxSock)
    end
    return slot
end

function InventoryUI:_drawHeader(width)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fTitle = self.localFonts.title21
    local fSpec = self.localFonts.spec12

    Theme.setColor(c.accentBright, 0.88)
    drawDiamond(28, 20, 2.8)
    g.setFont(fMicro)
    g.print("TACTICAL STATUS // LOADOUT & RIGS", 37, 14)

    g.setFont(fTitle)
    Theme.setColor(c.textHero, 0.98)
    g.print(I18n.t("inv.title"), 24, 26)

    Theme.setColor(c.accent, 0.22)
    g.setLineWidth(1)
    g.line(24, 55.5, width - 24, 55.5)

    local closeW, closeH = 144, 32
    local closeX, closeY = width - 24 - closeW, 14

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.86)
    g.printf(I18n.t("inv.readOnlyNote"), 24, 24, closeX - 42, "right")

    local hoverClose = pointInRect(self.mouseX, self.mouseY, closeX, closeY, closeW, closeH)
    if m and m.sortieWash then
        Theme.drawGradientRect(m.sortieWash, closeX, closeY, closeW, closeH, hoverClose and 1.25 or 0.90)
    end
    Theme.setColor(hoverClose and c.accentBright or c.accent, hoverClose and 0.98 or 0.72)
    g.setLineWidth(1)
    g.rectangle("line", closeX + 0.5, closeY + 0.5, closeW - 1, closeH - 1)
    Theme.setColor(c.accentBright, 0.98)
    g.rectangle("fill", closeX, closeY, 3, closeH)
    g.setFont(fSpec)
    Theme.setColor(c.textHero, 1)
    g.printf(I18n.t("inv.returnBattle"), closeX + 4, closeY + math.floor((closeH - fSpec:getHeight()) * 0.5), closeW - 4, "center")
    self:addRegion(closeX, closeY, closeW, closeH, { type = "close" })
end

function InventoryUI:_drawHardpointsPanel(inv)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = 24, 66, 440, 368
    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    local headerRight = string.format("%s %s · %d/%d",
        ch.code or "STR-01", ChassisData.getName(ch), inv:equippedSlotCount(), inv:totalSlotCount())

    drawGlassPlane(self, px, py, pw, ph, "HARDPOINTS & SOCKETS", headerRight, c.accentBright)

    local slots = inv.slots or {}
    local listX, listY = px + 10, py + 34
    local listW = pw - 20
    local listH = ph - 42
    local gap = 5
    local rowH = math.min(50, math.floor((listH - math.max(0, #slots - 1) * gap) / math.max(1, #slots)))

    for idx, slot in ipairs(slots) do
        local ry = listY + (idx - 1) * (rowH + gap)
        local mod = slot.module
        local def = mod and mod.def or nil
        local isSelected = (self.selectedSlotId == slot.id)
        local isHovered = pointInRect(self.mouseX, self.mouseY, listX, ry, listW, rowH)

        if isHovered and mod and def then
            self.hoveredInspect = { kind = "module", slot = slot, mod = mod, def = def }
        end

        if isSelected then
            g.setColor(0.06, 0.17, 0.24, 0.82)
        elseif isHovered then
            g.setColor(0.05, 0.13, 0.20, 0.68)
        else
            g.setColor(0.025, 0.058, 0.098, 0.55)
        end
        g.rectangle("fill", listX, ry, listW, rowH, 2, 2)

        Theme.setColor(isSelected and c.accentBright or (isHovered and c.accentBright or c.accent),
            isSelected and 0.92 or (isHovered and 0.65 or 0.26))
        g.setLineWidth(isSelected and 1.3 or 1)
        g.rectangle("line", listX + 0.5, ry + 0.5, listW - 1, rowH - 1, 2, 2)

        if isSelected then
            Theme.setColor(c.accentBright, 0.98)
            g.rectangle("fill", listX, ry, 3, rowH)
        elseif mod and def then
            local rc = Rarity.getColor(mod.rarity or def.rarity)
            g.setColor(rc[1], rc[2], rc[3], 0.85)
            g.rectangle("fill", listX, ry, 2.5, rowH)
        end

        -- Slot label & weight
        g.setFont(fMicro)
        local tagX = listX + 9
        local topY = ry + 3
        local slotLabel = ChassisData.getSlotLabel(slot)
        Theme.setColor(isSelected and c.accentBright or c.accent, 0.92)
        g.print(slot.tag, tagX, topY)
        local afterTagX = tagX + fMicro:getWidth(slot.tag) + 6
        Theme.setColor(c.textMuted, 0.90)
        g.print(slotLabel, afterTagX, topY)

        if slot.inputHint then
            local hintX = afterTagX + fMicro:getWidth(slotLabel) + 6
            local hintW = fMicro:getWidth(slot.inputHint) + 6
            g.setColor(0.07, 0.18, 0.25, 0.65)
            g.rectangle("fill", hintX, topY - 1, hintW, 12, 2, 2)
            Theme.setColor(c.accentBright, 0.86)
            g.printf(slot.inputHint, hintX, topY, hintW, "center")
        end

        if mod and def then
            Theme.setColor(c.textMuted, 0.90)
            g.printf(string.format("%dt", def.weight or 0), listX + 8, topY, listW - 16, "right")
        else
            Theme.setColor(c.textMuted, 0.55)
            g.printf(I18n.t("inv.empty"), listX + 8, topY, listW - 16, "right")
        end

        -- Module row + clickable sockets
        local botY = ry + math.max(16, math.floor(rowH * 0.44))
        local botH = math.max(18, rowH - (botY - ry) - 2)
        if mod and def then
            local rc = Rarity.getColor(mod.rarity or def.rarity)
            local iconSz = math.min(20, botH)
            drawModuleIconOrFallback(g, def, listX + 10 + iconSz * 0.5, botY + botH * 0.5, iconSz, rc)
            local textX = listX + 10 + iconSz + 7
            g.setColor(rc[1], rc[2], rc[3], 0.95)
            drawDiamond(textX + 3, botY + botH * 0.5, 2.3)

            local maxSock = mod.maxSockets or 0
            local sockBtnSize = math.min(19, botH)
            local sockGap = 4
            local totalSockW = maxSock * sockBtnSize + math.max(0, maxSock - 1) * sockGap
            local sockX0 = listX + listW - 8 - totalSockW
            local sockY = botY + math.floor((botH - sockBtnSize) * 0.5)

            g.setFont(fRow)
            Theme.setColor(c.textHero, 0.98)
            local maxModNameW = math.max(60, sockX0 - (textX + 10) - 8)
            local modName = ModulesData.getName(def)
            if fRow:getWidth(modName) > maxModNameW then
                g.setFont(fSpec)
            end
            g.print(modName, textX + 10, botY + math.floor((botH - g.getFont():getHeight()) * 0.5))

            self:addRegion(listX, ry, listW, rowH, { type = "selectSlot", slotId = slot.id })

            -- Socket buttons on the right
            for sIdx = 1, maxSock do
                local sx = sockX0 + (sIdx - 1) * (sockBtnSize + sockGap)
                local rig = mod.sockets and mod.sockets[sIdx] or nil
                local isSockSel = isSelected and (self.selectedSocketIndex == sIdx)
                local isSockHover = pointInRect(self.mouseX, self.mouseY, sx, sockY, sockBtnSize, sockBtnSize)

                if isSockHover and rig and rig.def then
                    self.hoveredInspect = { kind = "rig", rig = rig, def = rig.def }
                end

                if rig then
                    local rigCol = Rarity.getColor(rig.rarity or (rig.def and rig.def.rarity))
                    g.setColor(rigCol[1] * 0.24, rigCol[2] * 0.24, rigCol[3] * 0.24, 0.85)
                    g.rectangle("fill", sx, sockY, sockBtnSize, sockBtnSize, 2, 2)
                    g.setColor(rigCol[1], rigCol[2], rigCol[3], isSockSel and 1.0 or (isSockHover and 0.92 or 0.72))
                    g.setLineWidth(isSockSel and 1.5 or 1)
                    g.rectangle("line", sx + 0.5, sockY + 0.5, sockBtnSize - 1, sockBtnSize - 1, 2, 2)
                    drawDiamond(sx + sockBtnSize * 0.5, sockY + sockBtnSize * 0.5, 4.0)
                else
                    g.setColor(0.03, 0.08, 0.14, isSockSel and 0.90 or 0.65)
                    g.rectangle("fill", sx, sockY, sockBtnSize, sockBtnSize, 2, 2)
                    Theme.setColor(isSockSel and c.accentBright or (isSockHover and c.accentBright or c.accent),
                        isSockSel and 0.95 or (isSockHover and 0.72 or 0.35))
                    g.setLineWidth(isSockSel and 1.5 or 1)
                    g.rectangle("line", sx + 0.5, sockY + 0.5, sockBtnSize - 1, sockBtnSize - 1, 2, 2)
                    drawHollowDiamond(sx + sockBtnSize * 0.5, sockY + sockBtnSize * 0.5, 3.8)
                end

                self:addRegion(sx, sockY, sockBtnSize, sockBtnSize, {
                    type = "selectSocket",
                    slotId = slot.id,
                    socketIndex = sIdx,
                })
            end
        else
            g.setFont(fSpec)
            Theme.setColor(c.textMuted, 0.62)
            g.print(I18n.t("inv.unequipped"), listX + 10, botY + math.floor((botH - fSpec:getHeight()) * 0.5))
            self:addRegion(listX, ry, listW, rowH, { type = "selectSlot", slotId = slot.id })
        end
    end
end

local RIG_TARGET_LABELS = {
    any = { en = "ANY", ko = "공용" },
    weapon = { en = "WPN", ko = "무장" },
    primary_weapon = { en = "PRI", ko = "주무장" },
    secondary_weapon = { en = "SEC", ko = "보조무장" },
    booster = { en = "BST", ko = "부스터" },
    shield = { en = "SHD", ko = "쉴드" },
    armor = { en = "ARM", ko = "장갑" },
    reactor = { en = "RCT", ko = "리액터" },
    engine = { en = "ENG", ko = "엔진" },
}

local function getRigTargetTag(rDef)
    local target = (rDef and rDef.target) or "any"
    local entry = RIG_TARGET_LABELS[target]
    if entry then
        return I18n.pick(entry.en, entry.ko)
    end
    return string.upper(tostring(target))
end

local function trimTextToWidth(font, text, maxW)
    if not text or text == "" then return "" end
    if not font or not font.getWidth or maxW <= 0 or font:getWidth(text) <= maxW then
        return text
    end
    local ellipsis = "..."
    local ellW = font:getWidth(ellipsis)
    if ellW >= maxW then return "" end
    local len = #text
    local out = text
    while #out > 0 do
        -- Trim one UTF-8 codepoint from the end cleanly
        local i = #out
        while i > 1 and (string.byte(out, i) >= 0x80 and string.byte(out, i) < 0xC0) do
            i = i - 1
        end
        out = string.sub(out, 1, i - 1)
        if font:getWidth(out) + ellW <= maxW then
            return out .. ellipsis
        end
    end
    return ""
end

function InventoryUI:getVisibleRigs(inv, selectedMod)
    local rigs = (inv and inv.rigs) or {}
    local compatList = {}
    local incompatList = {}
    for _, rig in ipairs(rigs) do
        local rDef = rig.def or RigsData.get(rig.defId)
        local isCompat = selectedMod ~= nil and selectedMod.def ~= nil
            and RigsData.isCompatible(rDef, selectedMod.def)
        local entry = { rig = rig, def = rDef, compatible = isCompat }
        if isCompat then
            compatList[#compatList + 1] = entry
        else
            incompatList[#incompatList + 1] = entry
        end
    end
    local out = {}
    for _, e in ipairs(compatList) do
        out[#out + 1] = e
    end
    if self.rigFilterMode ~= "compatible" or not selectedMod then
        for _, e in ipairs(incompatList) do
            out[#out + 1] = e
        end
    end
    return out, #compatList, #rigs
end

function InventoryUI:_drawRigBayPanel(inv, selectedSlot)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = 480, 66, 368, 614
    drawGlassPlane(self, px, py, pw, ph, "RIG BAY", I18n.t("inv.rigBayTag"), c.accentBright)

    local sx, sw = px + 12, pw - 24
    local curY = py + 38

    local mod = selectedSlot and selectedSlot.module or nil
    local def = mod and mod.def or nil

    -- 1. Selected Module & Sockets Detail
    g.setFont(fMicro)
    Theme.setColor(c.accent, 0.90)
    g.print(I18n.t("inv.selectedSockets"), sx, curY)
    if selectedSlot then
        Theme.setColor(c.textMuted, 0.86)
        g.printf(string.format("[%s] %s", selectedSlot.tag, ChassisData.getSlotLabel(selectedSlot)), sx, curY, sw, "right")
    end
    curY = curY + 15
    Theme.setColor(c.accent, 0.18)
    g.setLineWidth(1)
    g.line(sx, curY, sx + sw, curY)
    curY = curY + 8

    if mod and def then
        local rc = Rarity.getColor(mod.rarity or def.rarity)
        local headH = 42
        g.setColor(0.025, 0.055, 0.095, 0.72)
        g.rectangle("fill", sx, curY, sw, headH, 2, 2)
        g.setColor(rc[1], rc[2], rc[3], 0.92)
        g.rectangle("fill", sx, curY, 2.5, headH)

        drawModuleIconOrFallback(g, def, sx + 24, curY + headH * 0.5, 30, rc)
        local textX = sx + 46
        g.setFont(fRow)
        Theme.setColor(c.textHero, 0.98)
        g.print(ModulesData.getName(def), textX, curY + 6)
        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.88)
        g.print(I18n.t("inv.socketUsage",
            def.weight or 0, inv:equippedSocketCount(mod), mod.maxSockets or 0), textX, curY + 23)
        curY = curY + headH + 10

        local maxSock = mod.maxSockets or 0
        if maxSock <= 0 then
            g.setFont(fSpec)
            Theme.setColor(c.textMuted, 0.76)
            g.print(I18n.t("inv.noSockets"), sx, curY + 6)
            curY = curY + 34
        else
            for sIdx = 1, maxSock do
                local rowH = 38
                local isSockSel = (self.selectedSocketIndex == sIdx)
                local isHover = pointInRect(self.mouseX, self.mouseY, sx, curY, sw, rowH)
                local rig = mod.sockets and mod.sockets[sIdx] or nil

                if isSockSel then
                    g.setColor(0.06, 0.17, 0.24, 0.82)
                elseif isHover then
                    g.setColor(0.05, 0.13, 0.20, 0.68)
                else
                    g.setColor(0.025, 0.055, 0.095, 0.55)
                end
                g.rectangle("fill", sx, curY, sw, rowH, 2, 2)
                Theme.setColor(isSockSel and c.accentBright or c.accent, isSockSel and 0.92 or 0.28)
                g.setLineWidth(isSockSel and 1.3 or 1)
                g.rectangle("line", sx + 0.5, curY + 0.5, sw - 1, rowH - 1, 2, 2)

                if rig and rig.def then
                    local rigCol = Rarity.getColor(rig.rarity or rig.def.rarity)
                    local unW, unH = 56, 22
                    local unX, unY = sx + sw - unW - 6, curY + math.floor((rowH - unH) * 0.5)
                    local maxTextW = unX - (sx + 28) - 8
                    g.setColor(rigCol[1], rigCol[2], rigCol[3], 0.95)
                    drawDiamond(sx + 16, curY + rowH * 0.5, 4.0)
                    g.setFont(fSpec)
                    Theme.setColor(c.textHero, 0.98)
                    g.print(trimTextToWidth(fSpec, RigsData.getName(rig.def), maxTextW), sx + 28, curY + 5)
                    g.setFont(fMicro)
                    Theme.setColor(c.textMuted, 0.85)
                    local descLine = I18n.t("inv.socketNum", sIdx, RigsData.getDescription(rig.def))
                    g.print(trimTextToWidth(fMicro, descLine, maxTextW), sx + 28, curY + 21)

                    -- Unequip button
                    local hoverUn = pointInRect(self.mouseX, self.mouseY, unX, unY, unW, unH)
                    if isHover then
                        self.hoveredInspect = { kind = "rig", rig = rig, def = rig.def }
                    end
                    if hoverUn then
                        self.hoveredPreviewAction = {
                            type = "unequipSocket",
                            slotId = selectedSlot.id,
                            socketIndex = sIdx,
                        }
                    end
                    g.setColor(hoverUn and 0.30 or 0.14, 0.06, 0.08, 0.85)
                    g.rectangle("fill", unX, unY, unW, unH, 2, 2)
                    Theme.setColor(hoverUn and c.dangerBright or c.dangerBorder, 0.85)
                    g.rectangle("line", unX + 0.5, unY + 0.5, unW - 1, unH - 1, 2, 2)
                    g.setFont(fMicro)
                    Theme.setColor(c.dangerSelectedText, 0.96)
                    g.printf(I18n.t("inv.socketRemove"), unX, unY + math.floor((unH - fMicro:getHeight()) * 0.5), unW, "center")

                    self:addRegion(sx, curY, sw, rowH, {
                        type = "selectSocket",
                        slotId = selectedSlot.id,
                        socketIndex = sIdx,
                    })
                    self:addRegion(unX, unY, unW, unH, {
                        type = "unequipSocket",
                        slotId = selectedSlot.id,
                        socketIndex = sIdx,
                    })
                else
                    Theme.setColor(isSockSel and c.accentBright or c.accent, 0.72)
                    g.setLineWidth(1.1)
                    drawHollowDiamond(sx + 16, curY + rowH * 0.5, 4.0)
                    g.setFont(fSpec)
                    Theme.setColor(c.textMuted, 0.82)
                    g.print(I18n.t("inv.socketEmpty", sIdx), sx + 28, curY + math.floor((rowH - fSpec:getHeight()) * 0.5))
                    self:addRegion(sx, curY, sw, rowH, {
                        type = "selectSocket",
                        slotId = selectedSlot.id,
                        socketIndex = sIdx,
                    })
                end
                curY = curY + rowH + 6
            end
        end
    else
        g.setFont(fSpec)
        Theme.setColor(c.textMuted, 0.75)
        g.print(I18n.t("inv.emptySlotPrompt"), sx, curY + 8)
        curY = curY + 40
    end

    -- 2. Scrollable Held Rigs Tray (compatible rigs sorted first + All/Fit filter toggle)
    local entries, compatCount, totalRigs = self:getVisibleRigs(inv, mod)
    local trayY = math.max(curY + 8, py + 292)
    g.setFont(fMicro)
    Theme.setColor(c.accent, 0.90)
    g.print(I18n.t("inv.heldRigsHeader"), sx, trayY + 2)

    local filtAllLabel = I18n.t("inv.filterAll", totalRigs)
    local filtFitLabel = I18n.t("inv.filterCompat", compatCount)
    local btnH = 16
    local fitW = math.max(48, fMicro:getWidth(filtFitLabel) + 12)
    local allW = math.max(48, fMicro:getWidth(filtAllLabel) + 12)
    local fitX = sx + sw - fitW
    local allX = fitX - allW - 4
    local btnY = trayY

    local function drawFilterBtn(bx, bw, label, active, mode)
        local hov = pointInRect(self.mouseX, self.mouseY, bx, btnY, bw, btnH)
        if active then
            g.setColor(0.08, 0.24, 0.34, 0.92)
        elseif hov then
            g.setColor(0.05, 0.14, 0.22, 0.78)
        else
            g.setColor(0.02, 0.05, 0.09, 0.62)
        end
        g.rectangle("fill", bx, btnY, bw, btnH, 2, 2)
        Theme.setColor(active and c.accentBright or c.accent, active and 0.95 or (hov and 0.65 or 0.28))
        g.setLineWidth(1)
        g.rectangle("line", bx + 0.5, btnY + 0.5, bw - 1, btnH - 1, 2, 2)
        g.setFont(fMicro)
        Theme.setColor(active and c.textHero or c.textMuted, 0.95)
        g.printf(label, bx, btnY + math.floor((btnH - fMicro:getHeight()) * 0.5), bw, "center")
        self:addRegion(bx, btnY, bw, btnH, { type = "setRigFilter", mode = mode })
    end

    drawFilterBtn(allX, allW, filtAllLabel, self.rigFilterMode ~= "compatible", "all")
    drawFilterBtn(fitX, fitW, filtFitLabel, self.rigFilterMode == "compatible", "compatible")

    trayY = trayY + 19
    Theme.setColor(c.accent, 0.18)
    g.setLineWidth(1)
    g.line(sx, trayY, sx + sw, trayY)
    trayY = trayY + 5

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.80)
    g.print(I18n.t("inv.heldRigsHint"), sx, trayY)
    trayY = trayY + 17

    local maxTrayBottom = py + ph - 10
    local trayH = math.max(40, maxTrayBottom - trayY)
    self.rigTrayRect = { x = sx, y = trayY, w = sw, h = trayH }

    if #entries == 0 then
        self.rigScroll = 0
        self.rigMaxScroll = 0
        g.setColor(0.02, 0.048, 0.085, 0.55)
        g.rectangle("fill", sx, trayY, sw, 66, 2, 2)
        Theme.setColor(c.accent, 0.18)
        g.rectangle("line", sx + 0.5, trayY + 0.5, sw - 1, 65, 2, 2)
        g.setFont(fSpec)
        Theme.setColor(c.textMuted, 0.84)
        local emptyMsg = (totalRigs > 0 and self.rigFilterMode == "compatible")
            and I18n.t("inv.noCompatRigs")
            or I18n.t("inv.noRigs")
        g.printf(emptyMsg, sx, trayY + 16, sw, "center")
        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.65)
        g.printf(I18n.t("inv.noRigsHint"), sx + 8, trayY + 38, sw - 16, "center")
        return
    end

    local rigRowH = 44
    local rigGap = 6
    local contentH = #entries * rigRowH + math.max(0, #entries - 1) * rigGap
    self.rigMaxScroll = math.max(0, contentH - trayH)
    self.rigScroll = Theme.clamp(self.rigScroll or 0, 0, self.rigMaxScroll)

    local barW = self.rigMaxScroll > 0 and 8 or 0
    local rowW = sw - (barW > 0 and (barW + 4) or 0)

    local prevScissor = g.getScissor and { g.getScissor() } or nil
    if g.setScissor then
        local vx, vy, vw, vh = Display.virtualRectToWindow(sx, trayY, sw, trayH)
        g.setScissor(math.floor(vx), math.floor(vy), math.max(1, math.ceil(vw)), math.max(1, math.ceil(vh)))
    end

    local mouseInTray = pointInRect(self.mouseX, self.mouseY, sx, trayY, rowW, trayH)
    for idx, entry in ipairs(entries) do
        local rig = entry.rig
        local rDef = entry.def
        local isCompat = entry.compatible
        local ry = trayY + (idx - 1) * (rigRowH + rigGap) - self.rigScroll
        if ry + rigRowH >= trayY and ry <= maxTrayBottom then
            local rc = Rarity.getColor(rig.rarity or (rDef and rDef.rarity))
            local isHover = mouseInTray and pointInRect(self.mouseX, self.mouseY, sx, ry, rowW, rigRowH)
            if isHover and rDef then
                self.hoveredInspect = { kind = "rig", rig = rig, def = rDef }
                if isCompat and selectedSlot and mod and (mod.maxSockets or 0) >= 1 then
                    self.hoveredPreviewAction = {
                        type = "equipRig",
                        rig = rig,
                        slotId = selectedSlot.id,
                    }
                end
            end
            local dim = isCompat and 1.0 or 0.52

            if isHover and isCompat then
                if m and m.rowWash then
                    Theme.drawGradientRect(m.rowWash, sx, ry, rowW, rigRowH, 1.0)
                end
                g.setColor(rc[1], rc[2], rc[3], 0.85)
                g.rectangle("fill", sx, ry, 2.5, rigRowH)
            else
                g.setColor(0.025, 0.058, 0.098, isCompat and 0.58 or 0.36)
                g.rectangle("fill", sx, ry, rowW, rigRowH, 2, 2)
                g.setColor(rc[1], rc[2], rc[3], (isCompat and 0.42 or 0.20))
                g.rectangle("fill", sx, ry + 4, 2, rigRowH - 8)
            end
            Theme.setColor(isHover and c.accentBright or c.accent,
                isHover and (isCompat and 0.72 or 0.35) or (isCompat and 0.24 or 0.12))
            g.setLineWidth(1)
            g.rectangle("line", sx + 0.5, ry + 0.5, rowW - 1, rigRowH - 1, 2, 2)

            g.setColor(rc[1], rc[2], rc[3], 0.95 * dim)
            drawDiamond(sx + 16, ry + rigRowH * 0.5, 4.0)

            local tagW = 48
            local tagX, tagY = sx + rowW - tagW - 6, ry + math.floor((rigRowH - 20) * 0.5)
            local targetBadge = "[" .. getRigTargetTag(rDef) .. "]"
            local maxNameW = tagX - (sx + 28) - 8
            local rigName = rDef and RigsData.getName(rDef) or rig.defId

            g.setFont(fMicro)
            local badgeW = fMicro:getWidth(targetBadge) + 6
            g.setFont(fRow)
            Theme.setColor((isHover and isCompat) and c.textHero or c.textPrimary, 0.98 * dim)
            local clippedName = trimTextToWidth(fRow, rigName, math.max(40, maxNameW - badgeW))
            g.print(clippedName, sx + 28, ry + 5)

            local nameW = fRow:getWidth(clippedName)
            g.setFont(fMicro)
            Theme.setColor(isCompat and c.accentBright or c.textMuted, isCompat and 0.78 or 0.55)
            g.print(targetBadge, sx + 28 + nameW + 5, ry + 7)

            g.setFont(fMicro)
            Theme.setColor(c.textMuted, 0.86 * dim)
            local desc = rDef and RigsData.getDescription(rDef) or ""
            g.print(trimTextToWidth(fMicro, desc, maxNameW), sx + 28, ry + 24)

            if isCompat then
                g.setColor(0.06, 0.18, 0.26, isHover and 0.88 or 0.55)
                g.rectangle("fill", tagX, tagY, tagW, 20, 2, 2)
                Theme.setColor(c.accentBright, isHover and 0.95 or 0.55)
                g.rectangle("line", tagX + 0.5, tagY + 0.5, tagW - 1, 19, 2, 2)
                Theme.setColor(c.textHero, 0.96)
                g.printf(I18n.t("inv.mountRig"), tagX, tagY + math.floor((20 - fMicro:getHeight()) * 0.5), tagW, "center")
            else
                g.setColor(0.05, 0.07, 0.10, 0.45)
                g.rectangle("fill", tagX, tagY, tagW, 20, 2, 2)
                Theme.setColor(c.textMuted, 0.30)
                g.rectangle("line", tagX + 0.5, tagY + 0.5, tagW - 1, 19, 2, 2)
                Theme.setColor(c.textMuted, 0.55)
                g.printf(I18n.t("inv.incompatibleRig"), tagX, tagY + math.floor((20 - fMicro:getHeight()) * 0.5), tagW, "center")
            end

            local hitTop = math.max(trayY, ry)
            local hitBot = math.min(maxTrayBottom, ry + rigRowH)
            if hitBot > hitTop then
                self:addRegion(sx, hitTop, rowW, hitBot - hitTop, { type = "equipRig", rig = rig })
            end
        end
    end

    if g.setScissor then
        if prevScissor and prevScissor[1] then
            g.setScissor(prevScissor[1], prevScissor[2], prevScissor[3], prevScissor[4])
        else
            g.setScissor()
        end
    end

    -- Scrollbar track + thumb when list overflows
    if self.rigMaxScroll > 0 then
        local barX = sx + sw - barW
        g.setColor(0.04, 0.09, 0.14, 0.65)
        g.rectangle("fill", barX + 2, trayY, 4, trayH, 2, 2)
        local thumbRatio = Theme.clamp(trayH / contentH, 0.12, 1)
        local thumbH = math.max(24, math.floor(trayH * thumbRatio))
        local scrollFrac = self.rigScroll / math.max(1, self.rigMaxScroll)
        local thumbY = trayY + math.floor((trayH - thumbH) * scrollFrac)
        Theme.setColor(c.accentBright, 0.72)
        g.rectangle("fill", barX + 1, thumbY, 6, thumbH, 3, 3)
    end
end

function InventoryUI:_resolveTargetSocketIndex(mod)
    local targetIdx = self.selectedSocketIndex or 1
    local maxSock = (mod and mod.maxSockets) or 0
    if maxSock < 1 then return 1 end
    targetIdx = Theme.clamp(targetIdx, 1, maxSock)
    if mod.sockets and mod.sockets[targetIdx] then
        for sIdx = 1, maxSock do
            if not mod.sockets[sIdx] then
                return sIdx
            end
        end
    end
    return targetIdx
end

function InventoryUI:_computePreviewMetrics(inv, feverActive)
    local act = self.hoveredPreviewAction
    if not act or not inv then return nil, nil end
    local simInv = inv:clone()
    if act.type == "equipRig" and act.rig and act.slotId then
        local simSlot = simInv:getSlot(act.slotId)
        local simMod = simSlot and simSlot.module or nil
        if not simMod or (simMod.maxSockets or 0) < 1 then
            return nil, nil
        end
        local targetIdx = self:_resolveTargetSocketIndex(simMod)
        local simRig = simInv:createRig(act.rig.defId, { rarity = act.rig.rarity })
        local ok = simInv:equipRig(simMod, targetIdx, simRig)
        if not ok then
            return nil, nil
        end
    elseif act.type == "unequipSocket" and act.slotId and act.socketIndex then
        local removed = simInv:unequipRig(act.slotId, act.socketIndex, true)
        if not removed then
            return nil, nil
        end
    else
        return nil, nil
    end

    local _, _, simSummary = simInv:validateLoadout(feverActive)
    local simBuild = (simSummary and simSummary.build) or simInv:computeBuild(feverActive)
    return extractShipMetrics(simInv, simBuild), simSummary
end

function InventoryUI:_drawInspectSpecPanel(inv, selectedSlot, validationSummary)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = 24, 444, 440, 236
    local inspect = self.hoveredInspect
    if not inspect and selectedSlot and selectedSlot.module and selectedSlot.module.def then
        inspect = {
            kind = "module",
            slot = selectedSlot,
            mod = selectedSlot.module,
            def = selectedSlot.module.def,
        }
    end

    if inspect and inspect.kind == "rig" and inspect.def then
        local rDef = inspect.def
        local rig = inspect.rig
        local rarity = (rig and rig.rarity) or rDef.rarity or "NORMAL"
        local rc = Rarity.getColor(rarity)
        local rightHeader = string.format("[%s] [%s]", getRigTargetTag(rDef), Rarity.getLabel(rarity))
        drawGlassPlane(self, px, py, pw, ph, "RIG SPEC", rightHeader, rc)

        local sx, sw = px + 10, pw - 20
        local headY = py + 32
        local artSize = 34
        g.setColor(0.02, 0.045, 0.08, 0.72)
        g.rectangle("fill", sx, headY + 2, artSize, artSize)
        Theme.setColor(c.accent, 0.22)
        g.setLineWidth(1)
        g.rectangle("line", sx + 0.5, headY + 2.5, artSize - 1, artSize - 1)
        g.setColor(rc[1], rc[2], rc[3], 0.92)
        g.rectangle("fill", sx, headY + 2, 2.5, artSize)
        drawDiamond(sx + artSize * 0.5 + 1, headY + 2 + artSize * 0.5, 7.5)

        local tx = sx + artSize + 10
        g.setFont(fRow)
        Theme.setColor(c.textHero, 0.98)
        g.print(RigsData.getName(rDef), tx, headY + 3)

        local selMod = selectedSlot and selectedSlot.module or nil
        local isCompat = selMod and selMod.def and RigsData.isCompatible(rDef, selMod.def)
        g.setFont(fMicro)
        if selMod and selMod.def then
            if isCompat then
                g.setColor(0.35, 0.85, 1.0, 0.94)
            else
                g.setColor(1.0, 0.45, 0.42, 0.90)
            end
            local compatTxt = isCompat
                and I18n.pick("COMPATIBLE WITH SELECTED MODULE", "선택한 모듈에 장착 가능")
                or I18n.pick("INCOMPATIBLE WITH SELECTED MODULE", "선택한 모듈에 장착 불가")
            g.print(compatTxt, tx, headY + 21)
        else
            Theme.setColor(c.textMuted, 0.88)
            g.print("RIG // " .. getRigTargetTag(rDef), tx, headY + 21)
        end

        Theme.setColor(c.accent, 0.14)
        g.setLineWidth(1)
        g.line(sx, headY + 41.5, sx + sw, headY + 41.5)

        local curY = headY + 46
        local maxBottom = py + ph - 8
        local rigRows = PartSpecView.buildRigSpecRows(rDef)
        local desc = RigsData.getDescription(rDef)
        local descH = 0
        local wrappedDesc = nil
        if desc and desc ~= "" and fSpec.getWrap then
            local _, lines = fSpec:getWrap(desc, sw)
            if lines and #lines > 0 then
                wrappedDesc = lines
                descH = math.min(3, #lines) * (fSpec:getHeight() + 2) + 8
            end
        end

        if rigRows and #rigRows > 0 then
            curY = PartSpecView.drawSpecRows(rigRows, sx, curY, sw, maxBottom - descH, fSpec, {
                minRowH = 15,
                maxRowH = 21,
            })
        end

        if wrappedDesc and curY + fSpec:getHeight() <= maxBottom then
            curY = curY + 4
            g.setFont(fSpec)
            Theme.setColor(c.textPrimary, 0.88)
            for i = 1, math.min(3, #wrappedDesc) do
                if curY + fSpec:getHeight() > maxBottom then break end
                g.print(wrappedDesc[i], sx, curY)
                curY = curY + fSpec:getHeight() + 2
            end
        end
        return
    end

    if inspect and inspect.kind == "module" and inspect.def then
        local mod = inspect.mod
        local def = inspect.def
        local rarity = (mod and mod.rarity) or def.rarity or "NORMAL"
        local rc = Rarity.getColor(rarity)
        drawGlassPlane(self, px, py, pw, ph, "PART SPEC", string.format("[%s]", Rarity.getLabel(rarity)), rc)

        local sx, sw = px + 10, pw - 20
        local headY = py + 32
        local artSize = 36
        g.setColor(0.02, 0.045, 0.08, 0.72)
        g.rectangle("fill", sx, headY + 2, artSize, artSize)
        Theme.setColor(c.accent, 0.22)
        g.setLineWidth(1)
        g.rectangle("line", sx + 0.5, headY + 2.5, artSize - 1, artSize - 1)
        g.setColor(rc[1], rc[2], rc[3], 0.92)
        g.rectangle("fill", sx, headY + 2, 2.5, artSize)
        drawModuleIconOrFallback(g, def, sx + artSize * 0.5, headY + 2 + artSize * 0.5, artSize - 4, rc)

        local tx = sx + artSize + 10
        g.setFont(fRow)
        Theme.setColor(c.textHero, 0.98)
        g.print(ModulesData.getName(def), tx, headY + 3)

        local catInfo = ModulesData.categoryById[def.category]
        local tag = catInfo and catInfo.tag or "MOD"
        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.92)
        g.print(tag, tx, headY + 22)

        local sockStartX = tx + fMicro:getWidth(tag) + 12
        local sockY = headY + 22 + fMicro:getHeight() * 0.5
        drawSocketDiamonds(sockStartX, sockY, (mod and mod.maxSockets) or def.maxSockets or 0, rc, 0.90, 9, 2.8)

        Theme.setColor(c.accent, 0.14)
        g.setLineWidth(1)
        g.line(sx, headY + 42.5, sx + sw, headY + 42.5)

        local overloadPenalty = 0
        local overloadBadgeText = nil
        local overloadBadgeCol = nil
        if validationSummary and (validationSummary.overloadPenalty or 0) > 0 then
            overloadPenalty = validationSummary.overloadPenalty
            overloadBadgeText = string.format("OVERLOAD -%d%%", validationSummary.overloadPenaltyPct or 0)
            overloadBadgeCol = (validationSummary.weightStatus == "blocked") and c.dangerBright or c.warningBright
        end

        local stripBottomY = PartSpecView.drawStatTagStrip(def, sx, headY + 46, sw, fMicro, {
            overloadBadgeText = overloadBadgeText,
            overloadBadgeCol = overloadBadgeCol,
        })
        Theme.setColor(c.accent, 0.10)
        g.setLineWidth(1)
        g.line(sx, stripBottomY + 4.5, sx + sw, stripBottomY + 4.5)

        local specRows = PartSpecView.buildPartSpecRows(def, overloadPenalty, nil)
        PartSpecView.drawSpecRows(specRows, sx, stripBottomY + 7, sw, py + ph - 6, fSpec, {
            minRowH = 14,
            maxRowH = 21,
        })
        return
    end

    drawGlassPlane(self, px, py, pw, ph, "PART SPEC", nil)
    g.setFont(fSpec)
    Theme.setColor(c.textMuted, 0.78)
    g.printf(I18n.t("inv.emptySlotPrompt"), px + 14, py + 104, pw - 28, "center")
end

function InventoryUI:_drawSpecRow(x, y, w, rowH, label, curVal, simVal, maxScale, opts)
    local g = love.graphics
    local c = Theme.colors
    opts = opts or {}
    local fSpec = self.localFonts.spec12
    local delta = resolveStatDelta(curVal, simVal, opts)
    local hasSim = delta.hasSim
    local changed = delta.changed
    local improved = delta.improved

    if changed then
        g.setColor(0.24, 0.76, 0.96, 0.08)
        g.rectangle("fill", x, y, w, rowH)
    end

    local textAlpha = (hasSim and not changed) and 0.48 or 0.96
    local textY = y + math.floor((rowH - fSpec:getHeight()) * 0.5)

    g.setFont(fSpec)
    Theme.setColor(c.textSecondary, textAlpha)
    g.print(label, x, textY)

    local barX, barW = x + 120, 60
    local barY = y + math.floor(rowH * 0.5) - 1
    g.setColor(0.45, 0.68, 0.78, (hasSim and not changed) and 0.08 or 0.15)
    g.rectangle("fill", barX, barY, barW, 3)

    local pCur = Theme.clamp(math.max(0, curVal) / math.max(1, maxScale), 0, 1)
    local pSim = hasSim and Theme.clamp(math.max(0, simVal) / math.max(1, maxScale), 0, 1) or pCur
    local pMin = math.min(pCur, pSim)
    if pMin > 0 then
        g.setColor(0.84, 0.94, 0.98, (hasSim and not changed) and 0.36 or 0.78)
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
    if opts.reserveVal and opts.reserveVal > 0 and opts.totalCapVal and opts.totalCapVal > 0 then
        local pTotal = Theme.clamp(opts.totalCapVal / math.max(1, maxScale), 0, 1)
        local pEnd = math.max(pCur, pTotal)
        local pStart = Theme.clamp(math.max(0, opts.totalCapVal - opts.reserveVal) / math.max(1, maxScale), 0, pEnd)
        if pEnd > pStart then
            local rw = math.max(2, barW * (pEnd - pStart))
            local rx = barX + barW * pStart
            g.setColor(0.56, 0.31, 0.31, (hasSim and not changed) and 0.45 or 0.88)
            g.rectangle("fill", rx, barY, rw, 3)
            g.setColor(0.92, 0.48, 0.48, (hasSim and not changed) and 0.45 or 0.92)
            g.rectangle("fill", rx, barY - 1, 1, 5)
        end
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
            if opts.noteColor then
                g.setColor(opts.noteColor[1], opts.noteColor[2], opts.noteColor[3], opts.noteColor[4] or 0.90)
            else
                Theme.setColor(c.textMuted, 0.86)
            end
            g.printf(opts.note(curVal), x + 272, textY, w - 272, "left")
        end
    end

    g.setColor(1, 1, 1, 0.03)
    g.setLineWidth(1)
    g.line(x, y + rowH - 0.5, x + w, y + rowH - 0.5)
end

function InventoryUI:_drawShipSpecPanel(inv, feverActive, isValid, summary)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12

    local px, py, pw, ph = 864, 66, 392, 614
    if not summary then
        isValid, _, summary = inv:validateLoadout(feverActive)
    end
    local build = summary.build or inv:computeBuild(feverActive)
    local cur = extractShipMetrics(inv, build)
    local sim, simSummary = self:_computePreviewMetrics(inv, feverActive)

    local rightTag = sim and "COMPARE" or (feverActive and "FEVER ACTIVE" or "LIVE TELEMETRY")
    local rightCol = sim and { 0.35, 0.85, 1.0 } or (feverActive and c.warningBright or c.textMuted)
    drawGlassPlane(self, px, py, pw, ph, "SHIP SPEC", rightTag, rightCol)

    local dpsPeak = math.max(cur.maxDps or 0, (sim and sim.maxDps) or 0)
    local dpsScale = math.max(1000, math.ceil(dpsPeak / 1000 - 1e-9) * 1000)

    local sx, sw = px + 10, pw - 20
    local curY = py + 34
    local rowH = 18
    local secGap = 6

    local sections = {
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
                { I18n.t("spec.row.weaponPeakEn"), "maxWeaponBatteryCost", 200, { commas = true, unit = " GJ", lowerBetter = true } },
            },
        },
        {
            title = I18n.t("spec.sec.mobilityFull"),
            rows = {
                { I18n.t("spec.row.cruiseSpeed"), "maxSpeed", 600, { scale = Units.KM_PER_PX, unit = " km/s" } },
                { I18n.t("spec.row.boostSpeed"), "boostSpeed", 3000, { scale = Units.KM_PER_PX, unit = " km/s" } },
                { I18n.t("spec.row.boostDuration"), "boostDuration", 1.5, { decimals = 2, unit = "s" } },
                { I18n.t("spec.row.turnSpeed"), "turnSpeed", 10, {
                    format = Units.formatTurnRate,
                    compareFormat = Units.formatTurnNote,
                    note = Units.formatTurnNote,
                } },
                { I18n.t("spec.row.brake"), "brake", 10, {
                    format = Units.formatBrakeRate,
                    compareFormat = Units.formatBrakeNote,
                    note = Units.formatBrakeNote,
                } },
                { I18n.t("spec.row.thrust"), "thrust", 1050 },
            },
        },
        {
            title = I18n.t("spec.sec.energyFull"),
            rows = {
                { I18n.t("spec.row.maxEnergy"), "maxBattery", 3000, { commas = true, unit = " GJ" } },
                { I18n.t("spec.row.netSupply"), "netSupply", 300, { decimals = 1, commas = true, unit = " GJ/s", signed = true } },
                { I18n.t("spec.row.boostCost"), "boostCost", 1000, { commas = true, unit = " GJ/s", lowerBetter = true } },
            },
        },
    }

    for sIdx, sec in ipairs(sections) do
        g.setFont(fMicro)
        Theme.setColor(c.accent, 0.90)
        g.print(sec.title, sx, curY)
        curY = curY + 14
        Theme.setColor(c.accent, 0.20)
        g.setLineWidth(1)
        g.line(sx, curY + 0.5, sx + sw, curY + 0.5)
        curY = curY + 3

        for _, rDef in ipairs(sec.rows) do
            local key = rDef[2]
            local rowOpts = rDef[4]
            if key == "maxBattery" and ((cur.batteryReserve or 0) > 0 or (sim and (sim.batteryReserve or 0) > 0)) then
                local effReserve = (sim and sim.batteryReserve) or cur.batteryReserve or 0
                local effTotal = (sim and sim.totalMaxBattery) or cur.totalMaxBattery or cur.maxBattery or 0
                local baseOpts = rowOpts or {}
                rowOpts = {
                    commas = baseOpts.commas,
                    unit = baseOpts.unit,
                    reserveVal = effReserve,
                    totalCapVal = effTotal,
                    noteColor = { 0.94, 0.54, 0.52, 0.92 },
                    note = (cur.batteryReserve or 0) > 0 and function()
                        return string.format("(-%s)", Units.formatEnergyNumber(cur.batteryReserve, 0))
                    end or nil,
                }
            end
            self:_drawSpecRow(sx, curY, sw, rowH, rDef[1], cur[key], sim and sim[key] or nil, rDef[3], rowOpts)
            curY = curY + rowH
        end

        if sIdx < #sections then
            curY = curY + secGap
        end
    end

    -- Bottom Load Deck
    local deckY = py + ph - 136
    g.setColor(0.015, 0.035, 0.062, 0.65)
    g.rectangle("fill", px, deckY, pw, 136)
    Theme.setColor(c.accent, 0.24)
    g.setLineWidth(1)
    g.line(px, deckY + 0.5, px + pw, deckY + 0.5)

    local peakCost = cur.peakCost
    local totalMaxBat = cur.totalMaxBattery or cur.maxBattery or 0
    local reserve = cur.batteryReserve or 0
    local usableMaxBat = cur.usableMaxBattery ~= nil and cur.usableMaxBattery or math.max(0, totalMaxBat - reserve)
    local simPeakCost = sim and sim.peakCost or nil
    local simTotalMaxBat = sim and (sim.totalMaxBattery or sim.maxBattery or 0) or nil
    local simReserve = sim and (sim.batteryReserve or 0) or nil
    local simUsableMaxBat = sim and (sim.usableMaxBattery ~= nil and sim.usableMaxBattery or math.max(0, (simTotalMaxBat or 0) - (simReserve or 0))) or nil
    local peakChanged = sim ~= nil and (
        math.abs(simPeakCost - peakCost) > 0.5
        or math.abs(simUsableMaxBat - usableMaxBat) > 0.5
        or math.abs(simReserve - reserve) > 0.5
        or math.abs(simTotalMaxBat - totalMaxBat) > 0.5
    )
    local effPeak = simPeakCost or peakCost
    local effTotalBat = simTotalMaxBat or totalMaxBat
    local effReserve = simReserve ~= nil and simReserve or reserve
    local effUsableBat = simUsableMaxBat ~= nil and simUsableMaxBat or usableMaxBat
    local enShortage = effPeak > effUsableBat
    local peakFrac = effTotalBat > 0 and math.min(1, effPeak / effTotalBat) or (effPeak > 0 and 1 or 0)
    local usableUsageFrac = effUsableBat > 0 and (effPeak / effUsableBat) or (effPeak > 0 and math.huge or 0)
    local reserveFrac = effTotalBat > 0 and math.min(1, effReserve / effTotalBat) or 0

    local m1Y = deckY + 10
    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.95)
    g.print("PEAK LOAD / CAPACITOR", sx, m1Y)
    g.setFont(fSpec)
    if peakChanged then
        local curShortage = peakCost > usableMaxBat
        local curRatio = usableMaxBat > 0 and (peakCost / usableMaxBat) or (peakCost > 0 and math.huge or 0)
        local simRatio = effUsableBat > 0 and (effPeak / effUsableBat) or (effPeak > 0 and math.huge or 0)
        local better = (not enShortage and curShortage)
            or (enShortage == curShortage and (simRatio < curRatio or (simRatio == curRatio and effUsableBat > usableMaxBat)))
        if enShortage then
            Theme.setColor(c.dangerBright, 0.98)
        elseif better then
            g.setColor(0.35, 0.85, 1.0, 0.98)
        else
            g.setColor(1.0, 0.39, 0.39, 0.98)
        end
        local simSuffix = effReserve > 0
            and string.format("%s/%s GJ (-%s)", Units.formatEnergyNumber(effPeak, 0), Units.formatEnergyNumber(effUsableBat, 0), Units.formatEnergyNumber(effReserve, 0))
            or string.format("%s/%s GJ", Units.formatEnergyNumber(effPeak, 0), Units.formatEnergyNumber(effUsableBat, 0))
        g.printf(string.format("%s/%s > %s",
            Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(usableMaxBat, 0), simSuffix),
            sx, m1Y - 1, sw, "right")
    else
        Theme.setColor(enShortage and c.dangerBright or c.textHero, 0.96)
        local peakLabel = effReserve > 0
            and string.format("%s / %s GJ (-%s)", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(usableMaxBat, 0), Units.formatEnergyNumber(effReserve, 0))
            or string.format("%s / %s GJ", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(usableMaxBat, 0))
        g.printf(peakLabel, sx, m1Y - 1, sw, "right")
    end

    local bar1Y = m1Y + 18
    g.setColor(0.43, 0.66, 0.75, 0.16)
    g.rectangle("fill", sx, bar1Y, sw, 5)
    -- Right-anchored reserved energy zone (locked/unusable capacitor portion)
    if reserveFrac > 1e-4 then
        local rw = math.max(2, sw * reserveFrac)
        local rx = sx + sw - rw
        g.setColor(0.46, 0.31, 0.31, 0.84)
        g.rectangle("fill", rx, bar1Y, rw, 5)
        g.setColor(0.88, 0.44, 0.46, 0.45)
        g.setLineWidth(1)
        for tx = rx + 4, sx + sw - 2, 6 do
            g.line(tx, bar1Y + 5, math.min(sx + sw, tx + 3), bar1Y)
        end
        g.setColor(0.90, 0.44, 0.46, enShortage and 0.96 or 0.72)
        g.rectangle("line", rx + 0.5, bar1Y + 0.5, math.max(1, rw - 1), 4)
    end
    if enShortage then
        Theme.setColor(c.dangerBright, 0.95)
    elseif usableUsageFrac > 0.75 then
        g.setColor(1.0, 0.82, 0.40, 0.95)
    else
        Theme.setColor(c.accentBright, 0.92)
    end
    g.rectangle("fill", sx, bar1Y, sw * peakFrac, 5)
    if reserveFrac > 1e-4 then
        local limX = sx + sw - math.max(2, sw * reserveFrac)
        if enShortage then
            g.setColor(1.0, 0.32, 0.32, 0.98)
        else
            g.setColor(0.96, 0.56, 0.52, 0.95)
        end
        g.rectangle("fill", limX - 1, bar1Y - 2, 2, 9)
    end
    g.setColor(1, 1, 1, 0.85)
    g.rectangle("fill", sx + sw - 2, bar1Y - 2, 2, 9)

    local m2Y = deckY + 50
    local activeSummary = simSummary or summary
    local weightStatus = activeSummary.weightStatus or "normal"
    local weightBlocked = (weightStatus == "blocked")
    local weightOverload = (weightStatus == "overload")
    local weightPct = activeSummary.weightPct or 0
    local weightMaxLimit = activeSummary.weightMaxLimit or 0
    local effWeight = (sim and sim.totalWeight) or cur.totalWeight
    local massFrac = weightMaxLimit > 0 and math.min(1, effWeight / weightMaxLimit) or 0

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.95)
    g.print("TOTAL MASS / HARDPOINTS", sx, m2Y)
    g.setFont(fSpec)
    Theme.setColor(weightBlocked and c.dangerBright or (weightOverload and c.warningBright or c.textHero), 0.96)
    g.printf(string.format("%d t (%d%%)  /  %d · %d", effWeight, weightPct, cur.usedSlots, cur.totalSlots),
        sx, m2Y - 1, sw, "right")

    local bar2Y = m2Y + 18
    g.setColor(0.43, 0.66, 0.75, 0.16)
    g.rectangle("fill", sx, bar2Y, sw, 5)
    Theme.setColor(weightBlocked and c.dangerBright or (weightOverload and c.warning or c.accent), 0.88)
    g.rectangle("fill", sx, bar2Y, sw * massFrac, 5)

    local stY = deckY + 86
    Theme.setColor(c.accent, 0.14)
    g.setLineWidth(1)
    g.line(sx, stY, sx + sw, stY)
    local reqItems = {
        { label = "PRI", ok = (summary.primaryWeaponCount or 0) >= 1 },
        { label = "THR", ok = (summary.thrusterCount or 0) >= 1 },
        { label = "GEN", ok = (summary.generatorCount or 0) >= 1 },
    }
    local rx = sx
    g.setFont(fMicro)
    for _, req in ipairs(reqItems) do
        local col = req.ok and c.accentBright or c.dangerBright
        g.setColor(col[1], col[2], col[3], 0.96)
        drawStatusMark(rx + 4, stY + 14, 4.2, req.ok)
        g.print(req.label, rx + 12, stY + 14 - fMicro:getHeight() * 0.5)
        rx = rx + 50
    end

    local flagText = isValid and "COMBAT READY" or "CHECK LOADOUT"
    local flagCol = isValid and c.accentBright or c.warningBright
    local flagW = math.max(114, fMicro:getWidth(flagText) + 16)
    local flagH = 18
    local flagX, flagY = sx + sw - flagW, stY + 5
    g.setColor(flagCol[1] * 0.20, flagCol[2] * 0.20, flagCol[3] * 0.20, 0.65)
    g.rectangle("fill", flagX, flagY, flagW, flagH)
    g.setColor(flagCol[1], flagCol[2], flagCol[3], 0.68)
    g.rectangle("line", flagX + 0.5, flagY + 0.5, flagW - 1, flagH - 1)
    g.setColor(flagCol[1], flagCol[2], flagCol[3], 0.98)
    g.printf(flagText, flagX, flagY + math.floor((flagH - fMicro:getHeight()) * 0.5), flagW, "center")

    local penY = deckY + 113
    g.setFont(fMicro)
    if weightOverload or weightBlocked then
        Theme.setColor(weightBlocked and c.dangerBright or c.warningBright, 0.98)
        g.print(I18n.t("inv.overloadFooter",
            activeSummary.overloadExcessPct or 0, activeSummary.overloadPenaltyPct or 0), sx, penY)
    else
        Theme.setColor(c.textMuted, 0.60)
        g.print("SYSTEM NOMINAL", sx, penY)
    end
end

function InventoryUI:_drawFooter(width)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10

    local fy = 690
    if m and m.fadingRule then
        Theme.drawGradientRect(m.fadingRule, 24, fy, width - 48, 1, 1)
    else
        Theme.setColor(c.accent, 0.16)
        g.line(24, fy + 0.5, width - 24, fy + 0.5)
    end

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.88)
    g.print(self:_getMessage(), 24, fy + 7)

    local guides = {
        { key = "LMB", label = I18n.t("inv.guide.selectMount") },
        { key = "RMB", label = I18n.t("inv.guide.unequip") },
        { key = "WHEEL", label = I18n.t("inv.guide.scroll") },
        { key = "TAB/ESC", label = I18n.t("inv.guide.close") },
    }
    local totalW = 0
    for i, item in ipairs(guides) do
        local kw = math.max(22, fMicro:getWidth(item.key) + 10)
        local lw = fMicro:getWidth(item.label)
        item.kw = kw
        item.lw = lw
        totalW = totalW + kw + 5 + lw + (i < #guides and 14 or 0)
    end

    local gx = width - 24 - totalW
    local ky = fy + 5
    for _, item in ipairs(guides) do
        drawKeycap(gx, ky, item.kw, 16, item.key, fMicro, 0.92)
        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.90)
        g.print(item.label, gx + item.kw + 5, ky + math.floor((16 - fMicro:getHeight()) * 0.5))
        gx = gx + item.kw + 5 + item.lw + 14
    end
end

function InventoryUI:draw(inv, fonts, width, height, feverActive)
    self:_ensureFonts(fonts)
    local m = self:_ensureMeshes()
    self.hitRegions = {}
    self.hoveredInspect = nil
    self.hoveredPreviewAction = nil
    local selectedSlot = self:_syncSelection(inv)
    local isValid, _, summary = inv:validateLoadout(feverActive)

    local g = love.graphics
    g.push("all")
    local ox, oy, ow, oh = Display.virtualOverscanBounds()
    g.setColor(0.012, 0.022, 0.044, 0.84)
    g.rectangle("fill", math.min(0, ox), math.min(0, oy), math.max(width, ow), math.max(height, oh))

    if m.leftScrim then
        Theme.drawGradientRect(m.leftScrim, math.min(0, ox), math.min(0, oy), 460 - math.min(0, ox), math.max(height, oh), 1)
    end
    if m.rightScrim then
        local rStart = 760
        Theme.drawGradientRect(m.rightScrim, rStart, math.min(0, oy), math.max(width, ox + ow) - rStart, math.max(height, oh), 1)
    end

    self:_drawHeader(width)
    self:_drawHardpointsPanel(inv)
    self:_drawRigBayPanel(inv, selectedSlot)
    self:_drawInspectSpecPanel(inv, selectedSlot, summary)
    self:_drawShipSpecPanel(inv, feverActive, isValid, summary)
    self:_drawFooter(width)
    g.pop()
end

function InventoryUI:mousemoved(x, y)
    self.mouseX, self.mouseY = x, y
    local found = nil
    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        if pointInRect(x, y, r.x, r.y, r.w, r.h) then
            found = i
            break
        end
    end
    if found and found ~= self.hoveredIndex then
        Sfx.play("ui_hover")
    end
    self.hoveredIndex = found
end

function InventoryUI:mousepressed(inv, x, y, button)
    self.mouseX, self.mouseY = x, y
    if button == 2 then
        for i = #self.hitRegions, 1, -1 do
            local r = self.hitRegions[i]
            if pointInRect(x, y, r.x, r.y, r.w, r.h) and r.action and r.action.type == "selectSocket" then
                local removed = inv:unequipRig(r.action.slotId, r.action.socketIndex, true)
                self.selectedSlotId = r.action.slotId
                self.selectedSocketIndex = r.action.socketIndex
                if removed then
                    Sfx.play("ui_click")
                    self.messageKey = "inv.msg.removed"
                    self.messageArgDef = removed.def or removed.defId
                    return "changed"
                end
                return nil
            end
        end
        return nil
    end

    if button ~= 1 then return nil end

    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        if pointInRect(x, y, r.x, r.y, r.w, r.h) then
            local a = r.action
            if a.type == "close" then
                Sfx.play("ui_click")
                return "close"
            elseif a.type == "selectSlot" then
                self.selectedSlotId = a.slotId
                self.selectedSocketIndex = 1
                self.rigScroll = 0
                Sfx.play("ui_click")
                return nil
            elseif a.type == "selectSocket" then
                self.selectedSlotId = a.slotId
                self.selectedSocketIndex = a.socketIndex
                Sfx.play("ui_click")
                return nil
            elseif a.type == "setRigFilter" then
                self.rigFilterMode = (a.mode == "compatible") and "compatible" or "all"
                self.rigScroll = 0
                Sfx.play("ui_click")
                return nil
            elseif a.type == "unequipSocket" then
                local removed = inv:unequipRig(a.slotId, a.socketIndex, true)
                if removed then
                    Sfx.play("ui_click")
                    self.messageKey = "inv.msg.removed"
                    self.messageArgDef = removed.def or removed.defId
                    return "changed"
                end
                return nil
            elseif a.type == "equipRig" then
                local slot = self:_syncSelection(inv)
                local mod = slot and slot.module or nil
                if not mod or (mod.maxSockets or 0) < 1 then
                    Sfx.play("ui_error")
                    self.messageKey = "inv.msg.selectSocketModule"
                    self.messageArgDef = nil
                    return nil
                end
                local targetIdx = self:_resolveTargetSocketIndex(mod)
                local ok, reason = inv:equipRig(mod, targetIdx, a.rig)
                if ok then
                    self.selectedSocketIndex = targetIdx
                    Sfx.play("ui_equip")
                    self.messageKey = "inv.msg.equipped"
                    self.messageArgDef = a.rig.def or a.rig.defId
                    return "changed"
                end
                Sfx.play("ui_error")
                if reason == "incompatible_target" or reason == "incompatible" then
                    self.messageKey = "inv.msg.incompatible"
                    self.messageArgDef = a.rig.def or a.rig.defId
                end
                return nil
            end
        end
    end

    return nil
end

function InventoryUI:mousereleased(inv, x, y, button)
    self.mouseX, self.mouseY = x, y
    return nil
end

function InventoryUI:wheelmoved(x, y, wx, wy)
    self.mouseX, self.mouseY = x or self.mouseX, y or self.mouseY
    if not wy or wy == 0 or (self.rigMaxScroll or 0) <= 0 then
        return
    end
    self.rigScroll = Theme.clamp((self.rigScroll or 0) - wy * 52, 0, self.rigMaxScroll)
end

function InventoryUI:keypressed(inv, key)
    if key == "down" or key == "s" then
        self.rigScroll = Theme.clamp((self.rigScroll or 0) + 50, 0, self.rigMaxScroll or 0)
    elseif key == "up" or key == "w" then
        self.rigScroll = Theme.clamp((self.rigScroll or 0) - 50, 0, self.rigMaxScroll or 0)
    elseif key == "pagedown" then
        self.rigScroll = Theme.clamp((self.rigScroll or 0) + 180, 0, self.rigMaxScroll or 0)
    elseif key == "pageup" then
        self.rigScroll = Theme.clamp((self.rigScroll or 0) - 180, 0, self.rigMaxScroll or 0)
    elseif key == "f" then
        self.rigFilterMode = (self.rigFilterMode == "compatible") and "all" or "compatible"
        self.rigScroll = 0
        Sfx.play("ui_click")
    end
    return nil
end

return InventoryUI
