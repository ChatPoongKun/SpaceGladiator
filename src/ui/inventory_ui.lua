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
local Sfx = require("src.audio.sfx")

local InventoryUI = {}
InventoryUI.__index = InventoryUI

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

local function drawDiamond(cx, cy, r)
    love.graphics.polygon("fill", cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
end

local function drawHollowDiamond(cx, cy, r)
    love.graphics.polygon("line", cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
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

local function drawKeycap(x, y, w, h, label, font, alpha)
    local g = love.graphics
    local c = Theme.colors
    g.setColor(0.045, 0.105, 0.165, 0.65 * alpha)
    g.rectangle("fill", x, y, w, h, 2, 2)
    Theme.setColor(c.accent, 0.36 * alpha)
    g.setLineWidth(1)
    g.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 2, 2)
    g.setFont(font)
    Theme.setColor(c.textHero, 0.90 * alpha)
    local tw = font:getWidth(label)
    local th = font:getHeight()
    g.print(label, math.floor(x + (w - tw) * 0.5 + 0.5), math.floor(y + (h - th) * 0.5 + 0.5))
end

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

    local px, py, pw, ph = 24, 66, 440, 614
    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    local headerRight = string.format("%s %s · %d/%d",
        ch.code or "STR-01", ChassisData.getName(ch), inv:equippedSlotCount(), inv:totalSlotCount())

    drawGlassPlane(self, px, py, pw, ph, "HARDPOINTS & SOCKETS", headerRight, c.accentBright)

    local slots = inv.slots or {}
    local listX, listY = px + 10, py + 36
    local listW = pw - 20
    local listH = ph - 46
    local gap = 7
    local rowH = math.min(62, math.floor((listH - math.max(0, #slots - 1) * gap) / math.max(1, #slots)))

    for idx, slot in ipairs(slots) do
        local ry = listY + (idx - 1) * (rowH + gap)
        local mod = slot.module
        local def = mod and mod.def or nil
        local isSelected = (self.selectedSlotId == slot.id)
        local isHovered = pointInRect(self.mouseX, self.mouseY, listX, ry, listW, rowH)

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
        local tagX = listX + 10
        local topY = ry + 6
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
            g.rectangle("fill", hintX, topY - 1, hintW, 13, 2, 2)
            Theme.setColor(c.accentBright, 0.86)
            g.printf(slot.inputHint, hintX, topY, hintW, "center")
        end

        if mod and def then
            Theme.setColor(c.textMuted, 0.90)
            g.printf(string.format("%dt", def.weight or 0), listX + 8, topY, listW - 18, "right")
        else
            Theme.setColor(c.textMuted, 0.55)
            g.printf("EMPTY", listX + 8, topY, listW - 18, "right")
        end

        -- Module row + clickable sockets
        local botY = ry + 24
        if mod and def then
            local rc = Rarity.getColor(mod.rarity or def.rarity)
            local iconSz = 24
            drawModuleIconOrFallback(g, def, listX + 10 + iconSz * 0.5, botY + iconSz * 0.5, iconSz, rc)
            local textX = listX + 10 + iconSz + 8
            g.setColor(rc[1], rc[2], rc[3], 0.95)
            drawDiamond(textX + 3, botY + 12, 2.5)
            g.setFont(fRow)
            Theme.setColor(c.textHero, 0.98)
            g.print(ModulesData.getName(def), textX + 10, botY + math.floor((24 - fRow:getHeight()) * 0.5))

            self:addRegion(listX, ry, listW, rowH, { type = "selectSlot", slotId = slot.id })

            -- Socket buttons on the right
            local maxSock = mod.maxSockets or 0
            local sockBtnSize = 22
            local sockGap = 5
            local totalSockW = maxSock * sockBtnSize + math.max(0, maxSock - 1) * sockGap
            local sockX0 = listX + listW - 10 - totalSockW
            local sockY = botY + math.floor((24 - sockBtnSize) * 0.5)
            for sIdx = 1, maxSock do
                local sx = sockX0 + (sIdx - 1) * (sockBtnSize + sockGap)
                local rig = mod.sockets and mod.sockets[sIdx] or nil
                local isSockSel = isSelected and (self.selectedSocketIndex == sIdx)
                local isSockHover = pointInRect(self.mouseX, self.mouseY, sx, sockY, sockBtnSize, sockBtnSize)

                if rig then
                    local rigCol = Rarity.getColor(rig.rarity or (rig.def and rig.def.rarity))
                    g.setColor(rigCol[1] * 0.24, rigCol[2] * 0.24, rigCol[3] * 0.24, 0.85)
                    g.rectangle("fill", sx, sockY, sockBtnSize, sockBtnSize, 2, 2)
                    g.setColor(rigCol[1], rigCol[2], rigCol[3], isSockSel and 1.0 or (isSockHover and 0.92 or 0.72))
                    g.setLineWidth(isSockSel and 1.5 or 1)
                    g.rectangle("line", sx + 0.5, sockY + 0.5, sockBtnSize - 1, sockBtnSize - 1, 2, 2)
                    drawDiamond(sx + sockBtnSize * 0.5, sockY + sockBtnSize * 0.5, 4.5)
                else
                    g.setColor(0.03, 0.08, 0.14, isSockSel and 0.90 or 0.65)
                    g.rectangle("fill", sx, sockY, sockBtnSize, sockBtnSize, 2, 2)
                    Theme.setColor(isSockSel and c.accentBright or (isSockHover and c.accentBright or c.accent),
                        isSockSel and 0.95 or (isSockHover and 0.72 or 0.35))
                    g.setLineWidth(isSockSel and 1.5 or 1)
                    g.rectangle("line", sx + 0.5, sockY + 0.5, sockBtnSize - 1, sockBtnSize - 1, 2, 2)
                    drawHollowDiamond(sx + sockBtnSize * 0.5, sockY + sockBtnSize * 0.5, 4.2)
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
            g.print(I18n.t("inv.unequipped"), listX + 10, botY + 4)
            self:addRegion(listX, ry, listW, rowH, { type = "selectSlot", slotId = slot.id })
        end
    end
end

function InventoryUI:_drawRigBayPanel(inv, selectedSlot)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13

    local px, py, pw, ph = 480, 66, 368, 614
    drawGlassPlane(self, px, py, pw, ph, "RIG BAY // MOCKUP", I18n.t("inv.rigBayTag"), c.accentBright)

    local sx, sw = px + 12, pw - 24
    local curY = py + 38

    local mod = selectedSlot and selectedSlot.module or nil
    local def = mod and mod.def or nil

    -- 1. Selected Module & Sockets Detail
    g.setFont(fMicro)
    Theme.setColor(c.accent, 0.90)
    g.print("SELECTED MODULE SOCKETS", sx, curY)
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
                    g.setColor(rigCol[1], rigCol[2], rigCol[3], 0.95)
                    drawDiamond(sx + 16, curY + rowH * 0.5, 4.0)
                    g.setFont(fSpec)
                    Theme.setColor(c.textHero, 0.98)
                    g.print(RigsData.getName(rig.def), sx + 28, curY + 5)
                    g.setFont(fMicro)
                    Theme.setColor(c.textMuted, 0.85)
                    g.print(I18n.t("inv.socketNum", sIdx, RigsData.getDescription(rig.def)), sx + 28, curY + 21)

                    -- Unequip button
                    local unW, unH = 56, 22
                    local unX, unY = sx + sw - unW - 6, curY + math.floor((rowH - unH) * 0.5)
                    local hoverUn = pointInRect(self.mouseX, self.mouseY, unX, unY, unW, unH)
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

    -- 2. Held Rigs Mockup Tray
    local trayY = math.max(curY + 10, py + 318)
    g.setFont(fMicro)
    Theme.setColor(c.accent, 0.90)
    g.print(I18n.t("inv.heldRigsHeader"), sx, trayY)
    Theme.setColor(c.textMuted, 0.86)
    g.printf(I18n.t("inv.heldRigsCount", #(inv.rigs or {})), sx, trayY, sw, "right")
    trayY = trayY + 15
    Theme.setColor(c.accent, 0.18)
    g.setLineWidth(1)
    g.line(sx, trayY, sx + sw, trayY)
    trayY = trayY + 6

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.80)
    g.print(I18n.t("inv.heldRigsHint"), sx, trayY)
    trayY = trayY + 18

    local rigs = inv.rigs or {}
    if #rigs == 0 then
        g.setColor(0.02, 0.048, 0.085, 0.55)
        g.rectangle("fill", sx, trayY, sw, 66, 2, 2)
        Theme.setColor(c.accent, 0.18)
        g.rectangle("line", sx + 0.5, trayY + 0.5, sw - 1, 65, 2, 2)
        g.setFont(fSpec)
        Theme.setColor(c.textMuted, 0.84)
        g.printf(I18n.t("inv.noRigs"), sx, trayY + 16, sw, "center")
        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.65)
        g.printf(I18n.t("inv.noRigsHint"), sx + 8, trayY + 38, sw - 16, "center")
        return
    end

    local rigRowH = 44
    local rigGap = 6
    local maxTrayBottom = py + ph - 10
    for idx, rig in ipairs(rigs) do
        local ry = trayY + (idx - 1) * (rigRowH + rigGap)
        if ry + rigRowH > maxTrayBottom then break end
        local rDef = rig.def or RigsData.get(rig.defId)
        local rc = Rarity.getColor(rig.rarity or (rDef and rDef.rarity))
        local isHover = pointInRect(self.mouseX, self.mouseY, sx, ry, sw, rigRowH)

        if isHover then
            if m and m.rowWash then
                Theme.drawGradientRect(m.rowWash, sx, ry, sw, rigRowH, 1.0)
            end
            g.setColor(rc[1], rc[2], rc[3], 0.85)
            g.rectangle("fill", sx, ry, 2.5, rigRowH)
        else
            g.setColor(0.025, 0.058, 0.098, 0.58)
            g.rectangle("fill", sx, ry, sw, rigRowH, 2, 2)
            g.setColor(rc[1], rc[2], rc[3], 0.35)
            g.rectangle("fill", sx, ry + 4, 2, rigRowH - 8)
        end
        Theme.setColor(isHover and c.accentBright or c.accent, isHover and 0.72 or 0.22)
        g.setLineWidth(1)
        g.rectangle("line", sx + 0.5, ry + 0.5, sw - 1, rigRowH - 1, 2, 2)

        g.setColor(rc[1], rc[2], rc[3], 0.95)
        drawDiamond(sx + 16, ry + rigRowH * 0.5, 4.0)

        g.setFont(fRow)
        Theme.setColor(isHover and c.textHero or c.textPrimary, 0.98)
        g.print(rDef and RigsData.getName(rDef) or rig.defId, sx + 28, ry + 5)

        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.86)
        g.print(rDef and RigsData.getDescription(rDef) or "", sx + 28, ry + 24)

        local tagStr = I18n.t("inv.mountRig")
        local tagW = 48
        local tagX, tagY = sx + sw - tagW - 8, ry + math.floor((rigRowH - 20) * 0.5)
        g.setColor(0.06, 0.18, 0.26, isHover and 0.88 or 0.55)
        g.rectangle("fill", tagX, tagY, tagW, 20, 2, 2)
        Theme.setColor(c.accentBright, isHover and 0.95 or 0.55)
        g.rectangle("line", tagX + 0.5, tagY + 0.5, tagW - 1, 19, 2, 2)
        Theme.setColor(c.textHero, 0.96)
        g.printf(tagStr, tagX, tagY + math.floor((20 - fMicro:getHeight()) * 0.5), tagW, "center")

        self:addRegion(sx, ry, sw, rigRowH, { type = "equipRig", rig = rig })
    end
end

function InventoryUI:_drawSpecRow(x, y, w, rowH, label, curVal, maxScale, opts)
    local g = love.graphics
    local c = Theme.colors
    opts = opts or {}
    local fSpec = self.localFonts.spec12
    local textY = y + math.floor((rowH - fSpec:getHeight()) * 0.5)

    g.setFont(fSpec)
    Theme.setColor(c.textSecondary, 0.94)
    g.print(label, x, textY)

    local barX, barW = x + 120, 60
    local barY = y + math.floor(rowH * 0.5) - 1
    g.setColor(0.45, 0.68, 0.78, 0.15)
    g.rectangle("fill", barX, barY, barW, 3)

    local pCur = Theme.clamp(math.max(0, curVal) / math.max(1, maxScale), 0, 1)
    if pCur > 0 then
        g.setColor(0.84, 0.94, 0.98, 0.80)
        g.rectangle("fill", barX, barY, barW * pCur, 3)
    end

    Theme.setColor(c.textHero, 0.96)
    g.printf(formatStatValue(curVal, opts), x + 184, textY, 82, "right")
    if opts.note then
        Theme.setColor(c.textMuted, 0.86)
        g.printf(opts.note(curVal), x + 272, textY, w - 272, "left")
    end

    g.setColor(1, 1, 1, 0.03)
    g.setLineWidth(1)
    g.line(x, y + rowH - 0.5, x + w, y + rowH - 0.5)
end

function InventoryUI:_drawShipSpecPanel(inv, feverActive)
    local g = love.graphics
    local c = Theme.colors
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12

    local px, py, pw, ph = 864, 66, 392, 614
    local isValid, _, summary = inv:validateLoadout(feverActive)
    local build = summary.build or inv:computeBuild(feverActive)

    drawGlassPlane(self, px, py, pw, ph, "SHIP SPEC", feverActive and "FEVER ACTIVE" or "READ-ONLY",
        feverActive and c.warningBright or c.textMuted)

    local fireRate = 0
    for _, mCfg in ipairs(build.weaponModules or {}) do
        local iv = mCfg.fireInterval or 0
        if iv > 0 then fireRate = fireRate + 1 / iv end
    end
    local continuousDrain = (build.thrustBatteryCost or 0) + (build.shieldRegenBatteryCost or 0)
    local recharge = build.batteryRecharge or 0
    local cur = {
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
        maxBattery = build.maxBattery or 0,
        netSupply = recharge - continuousDrain,
        boostCost = build.boostCost or 0,
        peakCost = build.maxSingleActionBatteryCost or 0,
        totalWeight = build.totalWeight or 0,
        usedSlots = inv:equippedSlotCount(),
        totalSlots = inv:totalSlotCount(),
    }
    local dpsScale = math.max(1000, math.ceil((cur.maxDps or 0) / 1000 - 1e-9) * 1000)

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
                { I18n.t("spec.row.shieldDelay"), "shieldRegenDelay", 4, { decimals = 2, unit = "s" } },
            },
        },
        {
            title = I18n.t("spec.sec.firepowerFull"),
            rows = {
                { I18n.t("spec.row.weapons"), "weaponCount", 5 },
                { I18n.t("spec.row.fireRate"), "fireRate", 12, { decimals = 1, unit = "/s" } },
                { I18n.t("spec.row.maxDps"), "maxDps", dpsScale },
                { I18n.t("spec.row.weaponPeakEn"), "maxWeaponBatteryCost", 200, { commas = true, unit = " GJ" } },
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
                    note = Units.formatTurnNote,
                } },
                { I18n.t("spec.row.brake"), "brake", 10, {
                    format = Units.formatBrakeRate,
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
                { I18n.t("spec.row.boostCost"), "boostCost", 1000, { commas = true, unit = " GJ/s" } },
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
            self:_drawSpecRow(sx, curY, sw, rowH, rDef[1], cur[rDef[2]], rDef[3], rDef[4])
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
    local maxBat = cur.maxBattery
    local enShortage = peakCost > maxBat
    local peakFrac = maxBat > 0 and math.min(1, peakCost / maxBat) or (peakCost > 0 and 1 or 0)
    local m1Y = deckY + 10
    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.95)
    g.print("PEAK LOAD / CAPACITOR", sx, m1Y)
    g.setFont(fSpec)
    Theme.setColor(enShortage and c.dangerBright or c.textHero, 0.96)
    g.printf(string.format("%s / %s GJ", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(maxBat, 0)), sx, m1Y - 1, sw, "right")

    local bar1Y = m1Y + 18
    g.setColor(0.43, 0.66, 0.75, 0.16)
    g.rectangle("fill", sx, bar1Y, sw, 5)
    Theme.setColor(enShortage and c.dangerBright or c.accentBright, 0.92)
    g.rectangle("fill", sx, bar1Y, sw * peakFrac, 5)

    local m2Y = deckY + 50
    local weightStatus = summary.weightStatus or "normal"
    local weightBlocked = (weightStatus == "blocked")
    local weightOverload = (weightStatus == "overload")
    local weightPct = summary.weightPct or 0
    local weightMaxLimit = summary.weightMaxLimit or 0
    local massFrac = weightMaxLimit > 0 and math.min(1, cur.totalWeight / weightMaxLimit) or 0

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.95)
    g.print("TOTAL MASS / HARDPOINTS", sx, m2Y)
    g.setFont(fSpec)
    Theme.setColor(weightBlocked and c.dangerBright or (weightOverload and c.warningBright or c.textHero), 0.96)
    g.printf(string.format("%d t (%d%%)  /  %d · %d", cur.totalWeight, weightPct, cur.usedSlots, cur.totalSlots),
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
            summary.overloadExcessPct or 0, summary.overloadPenaltyPct or 0), sx, penY)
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
    local selectedSlot = self:_syncSelection(inv)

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
    self:_drawShipSpecPanel(inv, feverActive)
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
                Sfx.play("ui_click")
                return nil
            elseif a.type == "selectSocket" then
                self.selectedSlotId = a.slotId
                self.selectedSocketIndex = a.socketIndex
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
                local targetIdx = self.selectedSocketIndex or 1
                if mod.sockets and mod.sockets[targetIdx] then
                    for sIdx = 1, (mod.maxSockets or 0) do
                        if not mod.sockets[sIdx] then
                            targetIdx = sIdx
                            break
                        end
                    end
                end
                local ok = inv:equipRig(mod, targetIdx, a.rig)
                if ok then
                    self.selectedSocketIndex = targetIdx
                    Sfx.play("ui_equip")
                    self.messageKey = "inv.msg.equipped"
                    self.messageArgDef = a.rig.def or a.rig.defId
                    return "changed"
                end
                Sfx.play("ui_error")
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

function InventoryUI:keypressed(inv, key)
    return nil
end

return InventoryUI
