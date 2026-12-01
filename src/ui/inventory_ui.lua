-- Interactive Hangar / Chassis Grid Inventory Overlay for LÖVE.
-- All items (modules and support chips) are drawn in their actual grid shapes
-- and moved/equipped via click-and-drop. Pressing R while holding an item
-- rotates it 90 degrees clockwise. No separate permanent stash exists: stage-end
-- rewards appear in a temporary tray and are discarded if not placed into the
-- main chassis inventory before advancing to the next stage.

local Display = require("src.core.display")
local Units = require("src.core.units")
local Inventory = require("src.progression.inventory")
local ChipsData = require("src.data.chips_data")
local Rarity = require("src.data.rarity")
local Sfx = require("src.audio.sfx")

local InventoryUI = {}
InventoryUI.__index = InventoryUI

local imageCache = {}

local function getItemImage(item)
    if not (love and love.graphics and item and item.def and item.def.image) then
        return nil
    end
    local path = item.def.image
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

local targetShortTag = {
    weapon = "WPN",
    defense = "DEF",
    battery = "BAT",
    thruster = "THR",
    any = "ANY",
}

local targetKoreanLabel = {
    weapon = "무기 모듈",
    defense = "방호 모듈",
    battery = "제너레이터 모듈",
    generator = "제너레이터 모듈",
    thruster = "추진기 모듈",
    any = "모든 모듈",
}

local function getItemRarity(item)
    return Rarity.normalize(item and (item.rarity or (item.def and item.def.rarity)))
end

local function getItemRarityColor(item)
    return Rarity.getColor(getItemRarity(item))
end

local function compactDisplayName(name)
    local s = string.gsub(name or "", "%s*%b()", "")
    return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function fitText(font, text, maxW)
    if not text or text == "" or not font or font:getWidth(text) <= maxW then
        return text or ""
    end
    local dots = ".."
    local len = #text
    while len > 0 do
        len = len - 1
        while len > 0 do
            local b = string.byte(text, len + 1)
            if not b or b < 128 or b >= 192 then break end
            len = len - 1
        end
        local sub = string.sub(text, 1, len) .. dots
        if font:getWidth(sub) <= maxW then
            return sub
        end
    end
    return dots
end

function InventoryUI.new()
    return setmetatable({
        selectedItem = nil,
        selectedModule = nil,
        dragging = nil,
        mouseX = 0,
        mouseY = 0,
        message = "아이템을 클릭·드래그해 격자에 배치하세요. (무기 우클릭: 활성/비활성)",
        hitRegions = {},
        hoveredIndex = nil,
        hoveredItem = nil,
        gridRect = nil,
        pendingTrayRect = nil,
        discardRect = nil,
        warningPopup = nil,
        warningModalRect = nil,
        warningConfirmRect = nil,
    }, InventoryUI)
end

function InventoryUI:showWarningPopup(message, title)
    self.warningPopup = {
        title = title or "경고",
        message = message or "최소 하나의 무기는 사용해야 합니다.",
    }
end

function InventoryUI:dismissWarningPopup()
    self.warningPopup = nil
    self.warningModalRect = nil
    self.warningConfirmRect = nil
end

function InventoryUI:hasWarningPopup()
    return self.warningPopup ~= nil
end

function InventoryUI:tryToggleWeapon(inv, mod)
    if not mod or not Inventory.isWeaponModule(mod) then return nil end
    local ok, stateOrReason = inv:toggleWeaponEnabled(mod)
    if ok then
        self.selectedItem = mod
        self.selectedModule = mod
        Sfx.play("ui_click")
        if stateOrReason then
            self.message = mod.def.name .. "을(를) 활성화했습니다."
        else
            self.message = mod.def.name .. "을(를) 비활성화했습니다."
        end
        return "changed"
    elseif stateOrReason == "last_active_weapon" then
        Sfx.play("ui_error")
        self:showWarningPopup("최소 하나의 무기는 사용해야 합니다.")
        self.message = "최소 하나의 무기는 사용해야 합니다."
    end
    return nil
end

local function pointInRect(px, py, x, y, w, h)
    return px >= x and px <= x + w and py >= y and py <= y + h
end

function InventoryUI:addRegion(x, y, w, h, action)
    self.hitRegions[#self.hitRegions + 1] = { x = x, y = y, w = w, h = h, action = action }
end

function InventoryUI:cancelDrag(inv)
    local d = self.dragging
    if not d then return false end
    self.dragging = nil
    local item = d.item
    if d.origin == "grid" then
        inv:placeItem(item, d.origRow, d.origCol, d.origRotation)
    elseif d.origin == "socket" then
        inv:equipChip(d.origMod, d.origSocketIndex, item)
    elseif d.origin == "tray" then
        local rot = Inventory.normalizeRotation(d.origRotation)
        local _, w, h = Inventory.getShapeCells(item, rot)
        item.rotation = rot
        item.rotated = (rot % 2 == 1)
        item.w, item.h = w, h
        inv:addPendingItem(item)
    end
    return true
end

function InventoryUI:startDrag(inv, item, origin, x, y, extra)
    if self.dragging then
        self:cancelDrag(inv)
    end
    extra = extra or {}
    local origRow, origCol = item.row, item.col
    local origRotation = item.rotation or 0
    local origMod, origSocketIndex = extra.mod, extra.socketIndex

    if origin == "grid" then
        inv:removeItem(item, false)
    elseif origin == "socket" then
        inv:unequipChip(origMod, origSocketIndex)
    elseif origin == "tray" then
        inv:removePendingItem(item)
    end

    self.dragging = {
        item = item,
        kind = item.kind,
        origin = origin,
        origRow = origRow,
        origCol = origCol,
        origRotation = origRotation,
        origMod = origMod,
        origSocketIndex = origSocketIndex,
        startX = x,
        startY = y,
        moved = false,
        rotated = false,
        sticky = false,
        rotation = origRotation,
    }
    self.selectedItem = item
    if item.kind == "module" then
        self.selectedModule = item
    end
    Sfx.play("ui_click")
end

-- Computes the grid cell (r, c) directly under pixel (px, py)
function InventoryUI:pixelToDirectCell(px, py)
    local gr = self.gridRect
    if not gr then return nil, nil end
    local step = gr.cellSize + gr.gap
    local spanW = gr.spanW or gr.span
    local spanH = gr.spanH or gr.span
    if not pointInRect(px, py, gr.x - 4, gr.y - 4, spanW + 8, spanH + 8) then
        return nil, nil
    end
    local col = math.floor((px - gr.x) / step) + 1
    local row = math.floor((py - gr.y) / step) + 1
    local rows = gr.rows or gr.gridSize
    local cols = gr.cols or gr.gridSize
    if row < 1 or row > rows or col < 1 or col > cols then
        return nil, nil
    end
    return row, col
end

-- Computes the snapped top-left grid cell (row, col) for a dragged item centered at (px, py)
function InventoryUI:computeSnappedOrigin(item, rotation, px, py)
    local gr = self.gridRect
    if not gr then return nil, nil end
    local _, w, h = Inventory.getShapeCells(item, rotation)
    local step = gr.cellSize + gr.gap
    local itemW = w * gr.cellSize + (w - 1) * gr.gap
    local itemH = h * gr.cellSize + (h - 1) * gr.gap
    local spanW = gr.spanW or gr.span
    local spanH = gr.spanH or gr.span
    local margin = gr.cellSize * 0.65
    if not pointInRect(px, py, gr.x - margin, gr.y - margin, spanW + margin * 2, spanH + margin * 2) then
        return nil, nil
    end
    local topLeftX = px - itemW * 0.5
    local topLeftY = py - itemH * 0.5
    local col = math.floor((topLeftX - gr.x + step * 0.5) / step) + 1
    local row = math.floor((topLeftY - gr.y + step * 0.5) / step) + 1
    return row, col
end

local function isPointOverShape(item, originX, originY, cellSize, gap, mx, my, rotation)
    local step = cellSize + gap
    local rot = Inventory.normalizeRotation(rotation ~= nil and rotation or item.rotation)
    local shapeCells = Inventory.getShapeCells(item, rot)
    for _, coord in ipairs(shapeCells) do
        local cx = originX + coord[2] * step
        local cy = originY + coord[1] * step
        if pointInRect(mx, my, cx, cy, cellSize, cellSize) then
            return true
        end
    end
    return false
end

-- Draws any item (module or support chip) as its visual grid cell shape
-- with grid-proportioned artwork rotated to match the item's orientation.
-- Slot/socket overlays are hidden by default so the artwork stays prominent,
-- and are revealed when hovered (opts.showSlots = true).
local function drawItemGridShape(inv, item, originX, originY, cellSize, gap, fonts, opts)
    opts = opts or {}
    local g = love.graphics
    local step = cellSize + gap
    local rot = Inventory.normalizeRotation(opts.rotation ~= nil and opts.rotation or item.rotation)
    local shapeCells, bw, bh = Inventory.getShapeCells(item, rot)
    local col = getItemRarityColor(item)
    local alpha = opts.alpha or 1.0
    local isSel = opts.selected == true
    local isHovered = opts.hovered == true
    local isDisabled = opts.disabled == true
    local showSlots = opts.showSlots == true
    local compact = cellSize < 42
    local img = getItemImage(item)

    -- Build lookup for cell adjacency so multi-cell modules look cohesive.
    local occupied = {}
    for _, coord in ipairs(shapeCells) do
        occupied[coord[1] .. "," .. coord[2]] = true
    end

    -- 1. Draw clean dark backing so detailed artwork stands out clearly
    local backScale = isDisabled and 0.03 or 0.09
    local backScaleMain = isDisabled and 0.035 or 0.10
    for _, coord in ipairs(shapeCells) do
        local dr, dc = coord[1], coord[2]
        local cx = originX + dc * step + 1
        local cy = originY + dr * step + 1
        local cw = cellSize - 2
        local ch = cellSize - 2

        if occupied[dr .. "," .. (dc + 1)] then
            g.setColor(0.03 + col[1] * backScale, 0.04 + col[2] * backScale, 0.06 + col[3] * backScale, 0.94 * alpha)
            g.rectangle("fill", cx + cw - 2, cy + 2, gap + 6, ch - 4)
        end
        if occupied[(dr + 1) .. "," .. dc] then
            g.setColor(0.03 + col[1] * backScale, 0.04 + col[2] * backScale, 0.06 + col[3] * backScale, 0.94 * alpha)
            g.rectangle("fill", cx + 2, cy + ch - 2, cw - 4, gap + 6)
        end

        g.setColor(0.03 + col[1] * backScaleMain, 0.04 + col[2] * backScaleMain, 0.06 + col[3] * backScaleMain, 0.95 * alpha)
        g.rectangle("fill", cx, cy, cw, ch, 6, 6)
    end

    -- 2. Draw grid-sized item artwork rotated to match orientation (darkened when disabled)
    local totalW = bw * cellSize + (bw - 1) * gap
    local totalH = bh * cellSize + (bh - 1) * gap
    if img then
        local pad = compact and 1 or 2
        local drawW = math.max(4, totalW - pad * 2)
        local drawH = math.max(4, totalH - pad * 2)
        local imgW, imgH = img:getDimensions()
        local targetW, targetH = drawW, drawH
        if rot % 2 == 1 then
            targetW, targetH = drawH, drawW
        end
        local centerX = originX + totalW * 0.5
        local centerY = originY + totalH * 0.5

        if isDisabled then
            g.setColor(0.28, 0.30, 0.34, 0.88 * alpha)
        else
            g.setColor(1, 1, 1, alpha)
        end
        g.draw(img, centerX, centerY, rot * (math.pi * 0.5),
            targetW / imgW, targetH / imgH, imgW * 0.5, imgH * 0.5)
    elseif item.kind == "chip" then
        -- Fallback diamond motif when artwork isn't available (e.g. headless mode)
        local cx = originX + 2
        local cy = originY + 2
        local cw, ch = cellSize - 4, cellSize - 4
        local midX, midY = cx + cw * 0.5, cy + ch * 0.5
        local dR = math.min(cw, ch) * 0.34
        g.setColor(col[1], col[2], col[3], 0.26 * alpha)
        g.polygon("fill", midX, midY - dR, midX + dR, midY, midX, midY + dR, midX - dR, midY)
        g.setColor(col[1], col[2], col[3], 0.85 * alpha)
        g.setLineWidth(1.2)
        g.polygon("line", midX, midY - dR, midX + dR, midY, midX, midY + dR, midX - dR, midY)
    end

    if isDisabled then
        for _, coord in ipairs(shapeCells) do
            local cx = originX + coord[2] * step + 1
            local cy = originY + coord[1] * step + 1
            g.setColor(0.02, 0.03, 0.05, 0.50 * alpha)
            g.rectangle("fill", cx, cy, cellSize - 2, cellSize - 2, 6, 6)
        end
    end

    -- 3. Draw per-cell grid dividers only when slot overlay is visible;
    --    keep a clean unobtrusive outer frame at rest.
    if showSlots then
        for _, coord in ipairs(shapeCells) do
            local dr, dc = coord[1], coord[2]
            local cx = originX + dc * step + 2
            local cy = originY + dr * step + 2
            local cw = cellSize - 4
            local ch = cellSize - 4

            local divDim = isDisabled and 0.45 or 1.0
            g.setColor(col[1] * divDim, col[2] * divDim, col[3] * divDim, (isSel and 0.58 or 0.34) * alpha)
            g.setLineWidth(1.0)
            g.rectangle("line", cx, cy, cw, ch, 6, 6)
        end
    end

    if isDisabled then
        g.setColor(0.36, 0.40, 0.46, (isSel and 0.85 or (isHovered and 0.72 or 0.52)) * alpha)
    else
        g.setColor(col[1], col[2], col[3], (isSel and 0.96 or (isHovered and 0.86 or 0.68)) * alpha)
    end
    g.setLineWidth(isSel and 2.2 or (isHovered and 1.8 or 1.2))
    g.rectangle("line", originX + 1.5, originY + 1.5, totalW - 3, totalH - 3, 6, 6)

    if isDisabled and not compact then
        local badgeW, badgeH = 38, 16
        local bx = originX + math.floor((totalW - badgeW) * 0.5)
        local by = originY + math.floor((totalH - badgeH) * 0.5)
        g.setColor(0.04, 0.05, 0.08, 0.86 * alpha)
        g.rectangle("fill", bx, by, badgeW, badgeH, 4, 4)
        g.setColor(0.62, 0.66, 0.74, 0.85 * alpha)
        g.setLineWidth(1.0)
        g.rectangle("line", bx, by, badgeW, badgeH, 4, 4)
        g.setFont(fonts.small)
        g.setColor(0.78, 0.82, 0.88, 0.95 * alpha)
        g.printf("OFF", bx, by + 2, badgeW, "center")
    end

    -- 4. Labels / tags (shown only on hover or when artwork is missing)
    if showSlots or not img then
        if item.kind == "chip" then
            if not compact then
                local cx = originX + 2
                local cy = originY + 2
                local cw = cellSize - 4
                local ch = cellSize - 4
                g.setColor(0.02, 0.05, 0.09, 0.68 * alpha)
                g.rectangle("fill", cx + 3, cy + ch - 18, cw - 6, 15, 3, 3)
                g.setFont(fonts.small)
                g.setColor(col[1], col[2], col[3], 0.98 * alpha)
                g.printf(targetShortTag[item.def.target] or "ANY", cx + 3, cy + ch - 17, cw - 6, "center")
            end
        else
            if not compact and shapeCells[1] then
                local cx = originX + shapeCells[1][2] * step + 4
                local cy = originY + shapeCells[1][1] * step + 4
                local badgeFont = fonts.menuSmall or fonts.menuBody or fonts.small
                local rarityLabel = Rarity.getLabel(getItemRarity(item))
                local badgeW = math.min(cellSize - 8, math.max(44, badgeFont:getWidth(rarityLabel) + 12))
                g.setColor(0.02, 0.05, 0.09, 0.78 * alpha)
                g.rectangle("fill", cx, cy, badgeW, 17, 3, 3)
                g.setFont(badgeFont)
                g.setColor(col[1], col[2], col[3], 0.98 * alpha)
                g.printf(rarityLabel, cx + 2, cy + 1, badgeW - 4, "center")
            end
        end
    end

    -- 5. For modules, draw per-cell sockets only on hover so the artwork
    --    remains unobstructed at rest, and keep the hover overlay semi-transparent.
    if item.kind == "module" and showSlots then
        local centers = {}
        for i, coord in ipairs(shapeCells) do
            local cx = originX + coord[2] * step + cellSize * 0.5
            local cy = originY + coord[1] * step + cellSize * (compact and 0.50 or 0.56)
            centers[i] = { cx, cy }
        end

        local rSock = compact and math.max(4.0, cellSize * 0.20) or 11.5
        for i = 1, (item.maxSockets or 0) do
            local p = centers[i]
            if p then
                local chip = item.sockets[i]
                g.setColor(0.02, 0.05, 0.09, 0.56 * alpha)
                g.circle("fill", p[1], p[2], rSock + 1.2)

                if chip then
                    local cc = getItemRarityColor(chip)
                    local chipImg = not compact and getItemImage(chip) or nil
                    if chipImg then
                        local cW, cH = chipImg:getDimensions()
                        local side = rSock * 1.48
                        g.setColor(1, 1, 1, 0.96 * alpha)
                        g.draw(chipImg, p[1], p[2], 0, side / cW, side / cH, cW * 0.5, cH * 0.5)
                    else
                        g.setColor(cc[1], cc[2], cc[3], 0.92 * alpha)
                        g.circle("fill", p[1], p[2], rSock)
                    end
                else
                    g.setColor(0.04, 0.08, 0.13, 0.62 * alpha)
                    g.circle("fill", p[1], p[2], rSock)
                end

                g.setColor(0.45, 0.92, 1.0, 0.92 * alpha)
                g.setLineWidth(compact and 1.1 or 1.5)
                g.circle("line", p[1], p[2], rSock)

                if not compact and chip and not getItemImage(chip) then
                    g.setFont(fonts.small)
                    g.setColor(0.05, 0.08, 0.12, alpha)
                    g.printf(string.upper(string.sub(chip.def.id or "?", 1, 2)), p[1] - 12, p[2] - 6, 24, "center")
                end
            end
        end
    end
end

function InventoryUI:draw(inv, fonts, width, height, feverActive, opts)
    opts = opts or {}
    local stageEndMode = opts.stageEndMode == true
    local returnTarget = opts.returnTarget or "playing"
    local g = love.graphics
    self.hitRegions = {}

    g.push("all")
    local ox, oy, ow, oh = Display.virtualOverscanBounds()
    g.setColor(0.015, 0.025, 0.050, 0.92)
    g.rectangle("fill", math.min(0, ox), math.min(0, oy), math.max(width, ow), math.max(height, oh))

    local panelW = math.min(1100, width - 48)
    local panelH = math.min(684, height - 44)
    local px = math.floor((width - panelW) / 2)
    local py = math.floor((height - panelH) / 2)

    g.setColor(0.032, 0.058, 0.092, 0.98)
    g.rectangle("fill", px, py, panelW, panelH, 10, 10)
    g.setColor(0.32, 0.72, 0.84, 0.55)
    g.setLineWidth(1.5)
    g.rectangle("line", px, py, panelW, panelH, 10, 10)

    -- Header
    g.setFont(fonts.menuTitle)
    g.setColor(0.88, 0.96, 1.0, 1)
    local titleText = stageEndMode and "스테이지 장비 배치" or "함선 격자 정비소"
    g.print(titleText, px + 24, py + 14)

    g.setFont(fonts.menuBody)
    g.setColor(0.62, 0.84, 0.92, 1)
    local chassisName = (inv.chassis and inv.chassis.name) or "함선"
    local rotHint = inv.rotationUnlocked and " · 클릭 유지+R 회전" or ""
    local cellInfo = string.format("%s  ·  슬롯 %d / %d  ·  드래그 배치%s",
        chassisName, inv:unlockedCellCount(), inv:maxCellCount(), rotHint)
    g.print(cellInfo, px + 26, py + 56)

    -- Close / Proceed button
    local closeLabel = "전투 복귀"
    local closeW = 136
    if returnTarget == "warpSelect" or returnTarget == "nextStage" or stageEndMode then
        closeLabel = inv:pendingCount() > 0 and "미배치 포기·전장 복귀" or "전장으로 복귀"
        closeW = inv:pendingCount() > 0 and 196 or 152
    end
    local closeX, closeY, closeH = px + panelW - closeW - 22, py + 18, 36
    if returnTarget == "warpSelect" or returnTarget == "nextStage" or stageEndMode then
        g.setColor(inv:pendingCount() > 0 and 0.28 or 0.14, inv:pendingCount() > 0 and 0.18 or 0.30, 0.16, 0.96)
        g.rectangle("fill", closeX, closeY, closeW, closeH, 6, 6)
        g.setColor(inv:pendingCount() > 0 and 1.0 or 0.46, inv:pendingCount() > 0 and 0.72 or 0.94, inv:pendingCount() > 0 and 0.36 or 0.68, 0.92)
    else
        g.setColor(0.14, 0.24, 0.32, 0.95)
        g.rectangle("fill", closeX, closeY, closeW, closeH, 6, 6)
        g.setColor(0.45, 0.86, 0.95, 0.8)
    end
    g.rectangle("line", closeX, closeY, closeW, closeH, 6, 6)
    g.setFont(fonts.menuBody)
    g.setColor(0.95, 0.98, 1, 1)
    g.printf(closeLabel, closeX, closeY + 9, closeW, "center")
    self:addRegion(closeX, closeY, closeW, closeH, { type = "close" })

    -- Left: Chassis Grid
    local rows = inv.rows or inv.gridSize or 3
    local cols = inv.cols or inv.gridSize or 5
    local gap = 6
    local maxGridH = panelH - 180
    local maxGridW = 440
    local cellSize = math.min(72,
        math.floor((maxGridH - (rows - 1) * gap) / rows),
        math.floor((maxGridW - (cols - 1) * gap) / cols))
    local step = cellSize + gap
    local gridW = cols * cellSize + (cols - 1) * gap
    local gridH = rows * cellSize + (rows - 1) * gap
    local gridSpan = gridW
    local gx = px + 28 + math.floor((maxGridW - gridW) * 0.5)
    local gy = py + 94 + math.floor((maxGridH - gridH) * 0.35)
    self.gridRect = {
        x = gx, y = gy, span = gridSpan, spanW = gridW, spanH = gridH,
        cellSize = cellSize, gap = gap, rows = rows, cols = cols, gridSize = math.max(rows, cols),
    }

    for r = 1, rows do
        for c = 1, cols do
            local cx = gx + (c - 1) * step
            local cy = gy + (r - 1) * step
            if inv:isValidCell(r, c) then
                if inv:isUnlocked(r, c) then
                    g.setColor(0.065, 0.135, 0.205, 0.96)
                    g.rectangle("fill", cx, cy, cellSize, cellSize, 6, 6)
                    g.setColor(0.36, 0.78, 0.92, 0.55)
                    g.setLineWidth(1.2)
                    g.rectangle("line", cx, cy, cellSize, cellSize, 6, 6)
                elseif inv:canUnlockCell(r, c) then
                    g.setColor(0.12, 0.14, 0.08, 0.68)
                    g.rectangle("fill", cx, cy, cellSize, cellSize, 6, 6)
                    g.setColor(0.96, 0.76, 0.34, 0.78)
                    g.setLineWidth(1.2)
                    g.rectangle("line", cx, cy, cellSize, cellSize, 6, 6)
                    g.setFont(fonts.small)
                    g.setColor(1.0, 0.84, 0.44, 0.95)
                    g.printf("+ OPEN", cx, cy + cellSize * 0.40, cellSize, "center")
                    self:addRegion(cx, cy, cellSize, cellSize, { type = "unlockCell", r = r, c = c })
                else
                    g.setColor(0.03, 0.05, 0.08, 0.55)
                    g.rectangle("fill", cx, cy, cellSize, cellSize, 6, 6)
                    g.setColor(0.22, 0.30, 0.38, 0.35)
                    g.rectangle("line", cx, cy, cellSize, cellSize, 6, 6)
                end
            end
        end
    end

    -- Faint ghost at original cell(s) when dragging from grid
    if self.dragging and self.dragging.origin == "grid" and self.dragging.origRow then
        local origCells = Inventory.getShapeCells(self.dragging.item, self.dragging.origRotation)
        for _, coord in ipairs(origCells) do
            local cx = gx + (self.dragging.origCol + coord[2] - 1) * step + 3
            local cy = gy + (self.dragging.origRow + coord[1] - 1) * step + 3
            g.setColor(0.65, 0.88, 1.0, 0.14)
            g.rectangle("fill", cx, cy, cellSize - 6, cellSize - 6, 5, 5)
            g.setColor(0.65, 0.88, 1.0, 0.38)
            g.setLineWidth(1.2)
            g.rectangle("line", cx, cy, cellSize - 6, cellSize - 6, 5, 5)
        end
    end

    -- Draw placed modules on the diamond grid
    for _, mod in ipairs(inv.placed) do
        local ox = gx + (mod.col - 1) * step
        local oy = gy + (mod.row - 1) * step
        local isHovered = (not self.warningPopup) and isPointOverShape(mod, ox, oy, cellSize, gap, self.mouseX, self.mouseY)
        local showSlots = isHovered and not (self.dragging and self.dragging.kind == "module")
        drawItemGridShape(inv, mod, ox, oy, cellSize, gap, fonts, {
            selected = (self.selectedItem == mod),
            hovered = isHovered,
            disabled = (mod.disabled == true),
            showSlots = showSlots,
        })

        local shapeCells = Inventory.getShapeCells(mod, mod.rotation)
        -- Register per-cell module pickup regions
        for _, coord in ipairs(shapeCells) do
            local cx = ox + coord[2] * step
            local cy = oy + coord[1] * step
            self:addRegion(cx, cy, cellSize, cellSize, { type = "placedModule", mod = mod, item = mod })
        end
        -- Register equipped chip socket regions ON TOP of module cells so clicking
        -- directly on an equipped chip picks up that chip!
        for i, coord in ipairs(shapeCells) do
            if i <= (mod.maxSockets or 0) and mod.sockets[i] then
                local sx = ox + coord[2] * step + cellSize * 0.5
                local sy = oy + coord[1] * step + cellSize * 0.56
                local rSock = 14
                self:addRegion(sx - rSock, sy - rSock, rSock * 2, rSock * 2, {
                    type = "equippedChip",
                    mod = mod,
                    socketIndex = i,
                    chip = mod.sockets[i],
                    item = mod.sockets[i],
                })
            end
        end
    end

    -- Draw placed support chips stored directly on diamond grid cells
    for _, chip in ipairs(inv.placedChips) do
        local ox = gx + (chip.col - 1) * step
        local oy = gy + (chip.row - 1) * step
        local isHovered = not self.dragging and isPointOverShape(chip, ox, oy, cellSize, gap, self.mouseX, self.mouseY)
        drawItemGridShape(inv, chip, ox, oy, cellSize, gap, fonts, {
            selected = (self.selectedItem == chip),
            hovered = isHovered,
            showSlots = isHovered,
        })
        local shapeCells = Inventory.getShapeCells(chip, chip.rotation)
        for _, coord in ipairs(shapeCells) do
            local cx = ox + coord[2] * step
            local cy = oy + coord[1] * step
            self:addRegion(cx, cy, cellSize, cellSize, { type = "placedChip", chip = chip, item = chip })
        end
    end

    -- Draw drop-preview highlight on the grid when dragging
    if self.dragging then
        local d = self.dragging
        local handledSocketPreview = false
        if d.kind == "chip" then
            local dr, dc = self:pixelToDirectCell(self.mouseX, self.mouseY)
            if dr and dc then
                local occ = inv.cells[dr][dc]
                if occ and occ.kind == "module" then
                    local sIdx = inv:getSocketAtGridCell(occ, dr, dc)
                    if sIdx then
                        handledSocketPreview = true
                        local compatible = ChipsData.isCompatible(d.item.def, occ.def)
                        local sx = gx + (dc - 1) * step + cellSize * 0.5
                        local sy = gy + (dr - 1) * step + cellSize * 0.56
                        if compatible then
                            g.setColor(0.36, 1.0, 0.68, 0.34)
                            g.circle("fill", sx, sy, 22)
                            g.setColor(0.45, 1.0, 0.72, 0.98)
                            g.setLineWidth(2.6)
                            g.circle("line", sx, sy, 22)
                        else
                            g.setColor(1.0, 0.32, 0.36, 0.32)
                            g.circle("fill", sx, sy, 22)
                            g.setColor(1.0, 0.38, 0.42, 0.98)
                            g.setLineWidth(2.6)
                            g.circle("line", sx, sy, 22)
                        end
                    end
                end
            end
        end

        if not handledSocketPreview then
            local snapR, snapC = self:computeSnappedOrigin(d.item, d.rotation, self.mouseX, self.mouseY)
            if snapR and snapC then
                local valid = inv:canPlace(d.item, snapR, snapC, d.rotation)
                local shapeCells = Inventory.getShapeCells(d.item, d.rotation)
                for _, coord in ipairs(shapeCells) do
                    local tr, tc = snapR + coord[1], snapC + coord[2]
                    if tr >= 1 and tr <= rows and tc >= 1 and tc <= cols then
                        local cx = gx + (tc - 1) * step
                        local cy = gy + (tr - 1) * step
                        if valid then
                            g.setColor(0.32, 0.96, 0.68, 0.30)
                            g.rectangle("fill", cx + 2, cy + 2, cellSize - 4, cellSize - 4, 6, 6)
                            g.setColor(0.42, 1.0, 0.74, 0.95)
                            g.setLineWidth(2.2)
                            g.rectangle("line", cx + 2, cy + 2, cellSize - 4, cellSize - 4, 6, 6)
                        else
                            g.setColor(1.0, 0.28, 0.32, 0.30)
                            g.rectangle("fill", cx + 2, cy + 2, cellSize - 4, cellSize - 4, 6, 6)
                            g.setColor(1.0, 0.38, 0.42, 0.95)
                            g.setLineWidth(2.2)
                            g.rectangle("line", cx + 2, cy + 2, cellSize - 4, cellSize - 4, 6, 6)
                        end
                    end
                end
            end
        end
    end

    -- Right Panel: Inspector + (Stage Reward Tray OR Build Summary) + Discard Zone
    local rx = px + 28 + maxGridW + 24
    local rw = px + panelW - rx - 22
    local curY = py + 94

    -- 1. Inspector box
    local inspectItem = (self.dragging and self.dragging.item) or self.hoveredItem or self.selectedItem
    local inspectH = 132
    g.setColor(0.05, 0.09, 0.14, 0.96)
    g.rectangle("fill", rx, curY, rw, inspectH, 8, 8)
    g.setColor(0.28, 0.56, 0.68, 0.55)
    g.setLineWidth(1.2)
    g.rectangle("line", rx, curY, rw, inspectH, 8, 8)

    g.setFont(fonts.menuBody)
    if inspectItem then
        local rot = (self.dragging and self.dragging.item == inspectItem) and self.dragging.rotation or inspectItem.rotation
        local _, iw, ih = Inventory.getShapeCells(inspectItem, rot)
        local textX = rx + 12
        local textW = rw - 24
        local thumbImg = getItemImage(inspectItem)
        local ic = getItemRarityColor(inspectItem)
        local rarityLabel = Rarity.getLabel(getItemRarity(inspectItem))
        if thumbImg then
            local boxSize = 72
            local bx, by = rx + 12, curY + 10
            g.setColor(0.03, 0.06, 0.10, 0.96)
            g.rectangle("fill", bx, by, boxSize, boxSize, 6, 6)
            g.setColor(ic[1], ic[2], ic[3], 0.72)
            g.setLineWidth(1.2)
            g.rectangle("line", bx, by, boxSize, boxSize, 6, 6)
            local imgW, imgH = thumbImg:getDimensions()
            local scale = math.min((boxSize - 8) / imgW, (boxSize - 8) / imgH)
            g.setColor(1, 1, 1, 0.98)
            g.draw(thumbImg, bx + boxSize * 0.5, by + boxSize * 0.5, 0, scale, scale, imgW * 0.5, imgH * 0.5)
            textX = bx + boxSize + 12
            textW = rx + rw - textX - 12
        end
        g.setColor(ic[1], ic[2], ic[3], 1)
        if inspectItem.kind == "module" then
            local statusSuffix = ""
            if Inventory.isWeaponModule(inspectItem) and inspectItem.row then
                statusSuffix = inspectItem.disabled and " · [비활성]" or " · [활성]"
            end
            g.print(string.format("[%s] %s (%dx%d) · 무게 %d · 소켓 %d/%d%s",
                rarityLabel, inspectItem.def.name, iw, ih, inspectItem.def.weight or 0, inv:equippedSocketCount(inspectItem), inspectItem.maxSockets, statusSuffix),
                textX, curY + 10)
        else
            local targetTxt = targetKoreanLabel[inspectItem.def.target] or inspectItem.def.target
            g.print(string.format("[%s] %s (1x1 칩) · 대상: %s",
                rarityLabel, inspectItem.def.name, targetTxt), textX, curY + 10)
        end
        g.setColor(0.70, 0.84, 0.90, 0.95)
        g.printf(inspectItem.def.description, textX, curY + 36, textW, "left")

        if self.selectedModule and self.selectedModule.row and not self.dragging then
            local btnY = curY + 92
            local btns = {}
            if inv.rotationUnlocked then
                btns[#btns + 1] = { label = "회전 (R)", action = { type = "rotateSelected" } }
            end
            if Inventory.isWeaponModule(self.selectedModule) then
                btns[#btns + 1] = {
                    label = self.selectedModule.disabled and "활성화 (우클릭)" or "비활성화 (우클릭)",
                    action = { type = "toggleSelectedWeapon" },
                }
            end
            if #btns > 0 then
                local bw = math.floor((rw - 24 - (#btns - 1) * 8) / #btns)
                for i, b in ipairs(btns) do
                    local bx = rx + 12 + (i - 1) * (bw + 8)
                    g.setColor(0.12, 0.22, 0.30, 0.95)
                    g.rectangle("fill", bx, btnY, bw, 30, 5, 5)
                    g.setColor(0.42, 0.80, 0.92, 0.78)
                    g.rectangle("line", bx, btnY, bw, 30, 5, 5)
                    g.setFont(fonts.menuBody)
                    g.setColor(0.92, 0.97, 1, 1)
                    g.printf(b.label, bx, btnY + 6, bw, "center")
                    self:addRegion(bx, btnY, bw, 30, b.action)
                end
            end
        end
    else
        g.setColor(0.62, 0.74, 0.82, 0.95)
        g.printf("모듈이나 서포트 칩을 클릭·드래그해 기체 격자에 배치하세요.", rx + 12, curY + 46, rw - 24, "center")
    end

    curY = curY + inspectH + 14

    -- Reserve bottom area for Discard Drop Zone + footer
    local discardH = 54
    local discardY = py + panelH - 46 - discardH
    local middleH = discardY - curY - 12

    -- 2. Middle Box: Stage Reward Tray (stage-end only) OR Build Summary (during combat)
    if stageEndMode then
        self.pendingTrayRect = { x = rx, y = curY, w = rw, h = middleH }
        local overTray = self.dragging and pointInRect(self.mouseX, self.mouseY, rx, curY, rw, middleH)

        g.setColor(overTray and 0.14 or 0.05, overTray and 0.13 or 0.08, overTray and 0.06 or 0.12, 0.96)
        g.rectangle("fill", rx, curY, rw, middleH, 8, 8)
        g.setColor(1.0, 0.78, 0.34, overTray and 0.95 or 0.58)
        g.setLineWidth(overTray and 2.2 or 1.3)
        g.rectangle("line", rx, curY, rw, middleH, 8, 8)

        g.setFont(fonts.menuBody)
        g.setColor(1.0, 0.86, 0.44, 1)
        g.print("스테이지 획득 장비 (" .. #inv.pendingRewards .. ")", rx + 12, curY + 10)
        g.setColor(0.96, 0.62, 0.44, 0.95)
        g.printf("미배치 시 다음 스테이지에서 소멸", rx + 12, curY + 10, rw - 24, "right")

        local trayInnerY = curY + 38
        if #inv.pendingRewards == 0 then
            g.setColor(0.56, 0.86, 0.72, 0.92)
            g.printf("획득한 장비를 모두 인벤토리에 배치했습니다!", rx + 16, curY + middleH * 0.46, rw - 32, "center")
        else
            -- Render every pending item in its actual visual grid shape!
            local miniCell = 26
            local miniGap = 3
            local padX, padY = 12, 8
            local cursorX = rx + padX
            local cursorY = trayInnerY
            local rowMaxH = 0

            for _, item in ipairs(inv.pendingRewards) do
                local _, iw, ih = Inventory.getShapeCells(item, item.rotation)
                local shapeW = iw * miniCell + (iw - 1) * miniGap
                local shapeH = ih * miniCell + (ih - 1) * miniGap
                local cardW = math.max(108, shapeW + 24)
                local cardH = math.max(76, shapeH + 34)

                if cursorX + cardW > rx + rw - padX then
                    cursorX = rx + padX
                    cursorY = cursorY + rowMaxH + padY
                    rowMaxH = 0
                end

                if cursorY + cardH <= curY + middleH - 6 then
                    local ic = getItemRarityColor(item)
                    local isSel = (self.selectedItem == item)
                    g.setColor(0.035, 0.060, 0.098, 0.96)
                    g.rectangle("fill", cursorX, cursorY, cardW, cardH, 6, 6)
                    g.setColor(ic[1], ic[2], ic[3], isSel and 0.95 or 0.65)
                    g.setLineWidth(isSel and 2.0 or 1.2)
                    g.rectangle("line", cursorX, cursorY, cardW, cardH, 6, 6)

                    local drawX = cursorX + math.floor((cardW - shapeW) * 0.5)
                    local drawY = cursorY + 8
                    local cardHovered = not self.dragging and pointInRect(self.mouseX, self.mouseY, cursorX, cursorY, cardW, cardH)
                    drawItemGridShape(inv, item, drawX, drawY, miniCell, miniGap, fonts, {
                        selected = isSel,
                        hovered = cardHovered,
                        showSlots = cardHovered,
                    })

                    local labelFont = fonts.menuSmall or fonts.menuBody or fonts.small
                    g.setFont(labelFont)
                    g.setColor(ic[1], ic[2], ic[3], 0.98)
                    local label = fitText(labelFont, compactDisplayName(item.def.name), cardW - 10)
                    g.printf(label, cursorX + 5, cursorY + cardH - 19, cardW - 10, "center")

                    self:addRegion(cursorX, cursorY, cardW, cardH, { type = "pendingItem", item = item })
                    cursorX = cursorX + cardW + 8
                    if cardH > rowMaxH then rowMaxH = cardH end
                end
            end
        end
    else
        self.pendingTrayRect = nil
        g.setColor(0.042, 0.075, 0.115, 0.95)
        g.rectangle("fill", rx, curY, rw, middleH, 8, 8)
        g.setColor(0.28, 0.56, 0.70, 0.48)
        g.setLineWidth(1.2)
        g.rectangle("line", rx, curY, rw, middleH, 8, 8)

        local build = inv:computeBuild(feverActive)
        g.setFont(fonts.menuBody)
        g.setColor(0.75, 0.92, 0.98, 1)
        g.print("장착 스펙 요약 (별도 보관함 없음)", rx + 14, curY + 12)

        local lines = {
            string.format("· 배치 모듈: %d개 (활성 무기: %d개)  · 보관 칩: %d개", #inv.placed, #build.weaponModules, #inv.placedChips),
            string.format("· 실드 보너스: +%d   · 장갑 보너스: +%d", build.maxShieldBonus, build.maxArmorBonus),
            string.format("· 배터리 보너스: +%d   · 점수 배율: x%.2f", build.maxBatteryBonus, build.scoreMultiplier),
            string.format("· 최대속력: %s   · 부스터 속력: %s   · 총 무게: %d", Units.formatKmPerSec(build.maxSpeed or 0), Units.formatKmPerSec(build.boostSpeed or 0), build.totalWeight or 0),
            string.format("· 부스트 지속: %.2fs   · 브레이크: %.1f", build.boostDuration or 0, build.brake or 0),
        }
        g.setColor(0.84, 0.92, 0.96, 0.95)
        for i, line in ipairs(lines) do
            g.print(line, rx + 14, curY + 42 + (i - 1) * 24)
        end

        local cautions = build.duplicateCautions or {}
        if #cautions > 0 then
            local cautionText = "주의: " .. cautions[1].message
            if #cautions > 1 then
                cautionText = cautionText .. string.format(" (외 %d건)", #cautions - 1)
            end
            g.setColor(1.0, 0.78, 0.28, 0.98)
            g.print(cautionText, rx + 14, curY + 164)
        end

        g.setColor(0.62, 0.80, 0.88, 0.90)
        local helpY = #cautions > 0 and (curY + 194) or (curY + 172)
        if helpY + 70 < curY + middleH then
            g.print("조작 안내", rx + 14, helpY)
            g.print("· 좌클릭 드래그: 모듈·칩 이동 및 소켓 장착", rx + 14, helpY + 24)
            if inv.rotationUnlocked then
                g.print("· 클릭 유지 + R: 아이템 90도 회전", rx + 14, helpY + 46)
                g.print("· 무기 우클릭: 활성/비활성 전환  /  +OPEN: 격자 확장", rx + 14, helpY + 68)
            else
                g.print("· 무기 우클릭: 활성/비활성 전환  /  모듈 회전: 추후 해금", rx + 14, helpY + 46)
            end
        end
    end

    -- 3. Discard Drop Zone
    self.discardRect = { x = rx, y = discardY, w = rw, h = discardH }
    local overDiscard = self.dragging and pointInRect(self.mouseX, self.mouseY, rx, discardY, rw, discardH)
    g.setColor(overDiscard and 0.34 or 0.12, overDiscard and 0.08 or 0.05, overDiscard and 0.10 or 0.07, 0.95)
    g.rectangle("fill", rx, discardY, rw, discardH, 8, 8)
    g.setColor(1.0, 0.36, 0.42, overDiscard and 0.98 or 0.50)
    g.setLineWidth(overDiscard and 2.2 or 1.2)
    g.rectangle("line", rx, discardY, rw, discardH, 8, 8)
    g.setFont(fonts.menuBody)
    g.setColor(overDiscard and 1.0 or 0.88, overDiscard and 0.88 or 0.62, overDiscard and 0.88 or 0.66, 0.96)
    local discardLabel = overDiscard and "마우스를 놓아 이 장비를 폐기합니다" or "장비 폐기 구역 (여기에 드롭해 버리기)"
    g.printf(discardLabel, rx + 10, discardY + 17, rw - 20, "center")

    -- Footer status bar
    local build = inv:computeBuild(feverActive)
    g.setFont(fonts.menuBody)
    g.setColor(0.84, 0.93, 0.98, 1)
    g.print(self.message, px + 26, py + panelH - 34)
    g.setFont(fonts.small)
    g.setColor(0.60, 0.82, 0.90, 0.9)
    local summary = string.format("SHIELD +%d  ARMOR +%d  BATT +%d  SCORE x%.1f",
        build.maxShieldBonus, build.maxArmorBonus, build.maxBatteryBonus, build.scoreMultiplier)
    g.printf(summary, px + panelW - 360, py + panelH - 30, 336, "right")

    -- 4. Floating Dragged Item (drawn on top of everything, at full grid scale!)
    if self.dragging then
        local d = self.dragging
        local _, dw, dh = Inventory.getShapeCells(d.item, d.rotation)
        local itemW = dw * cellSize + (dw - 1) * gap
        local itemH = dh * cellSize + (dh - 1) * gap
        local drawX = self.mouseX - itemW * 0.5
        local drawY = self.mouseY - itemH * 0.5
        drawItemGridShape(inv, d.item, drawX, drawY, cellSize, gap, fonts, {
            rotation = d.rotation,
            selected = true,
            disabled = (d.item.disabled == true),
            alpha = 0.92,
        })
        if inv.rotationUnlocked then
            g.setFont(fonts.small)
            local tipW = 86
            local tipX = self.mouseX - tipW * 0.5
            local tipY = drawY + itemH + 6
            g.setColor(0.04, 0.08, 0.14, 0.92)
            g.rectangle("fill", tipX, tipY, tipW, 18, 4, 4)
            g.setColor(0.50, 0.92, 1.0, 0.85)
            g.setLineWidth(1)
            g.rectangle("line", tipX, tipY, tipW, 18, 4, 4)
            g.setColor(0.92, 0.98, 1.0, 1)
            g.printf("R: ROTATE", tipX, tipY + 3, tipW, "center")
        end
    end

    -- 5. Modal Warning Popup (blocks underlying interaction until dismissed)
    if self.warningPopup then
        g.setColor(0.01, 0.015, 0.03, 0.72)
        g.rectangle("fill", math.min(0, ox), math.min(0, oy), math.max(width, ow), math.max(height, oh))

        local mw, mh = math.min(460, width - 64), 192
        local mx = math.floor((width - mw) * 0.5)
        local my = math.floor((height - mh) * 0.5)
        self.warningModalRect = { x = mx, y = my, w = mw, h = mh }

        g.setColor(0.06, 0.04, 0.065, 0.98)
        g.rectangle("fill", mx, my, mw, mh, 10, 10)
        g.setColor(1.0, 0.44, 0.36, 0.95)
        g.setLineWidth(2.0)
        g.rectangle("line", mx, my, mw, mh, 10, 10)

        -- Header bar & warning icon
        local iconX, iconY = mx + 34, my + 32
        g.setColor(1.0, 0.38, 0.32, 0.22)
        g.circle("fill", iconX, iconY, 14)
        g.setColor(1.0, 0.56, 0.38, 0.95)
        g.setLineWidth(1.6)
        g.circle("line", iconX, iconY, 14)
        g.setFont(fonts.menuButton or fonts.menuBody)
        g.setColor(1.0, 0.86, 0.52, 1)
        g.printf("!", iconX - 10, iconY - 11, 20, "center")

        g.setFont(fonts.menuButton or fonts.menuBody)
        g.setColor(1.0, 0.76, 0.46, 1)
        g.print(self.warningPopup.title or "경고", mx + 58, my + 21)

        g.setColor(1.0, 0.46, 0.38, 0.35)
        g.setLineWidth(1.0)
        g.line(mx + 18, my + 56, mx + mw - 18, my + 56)

        g.setFont(fonts.menuBody)
        g.setColor(0.95, 0.97, 1.0, 1)
        g.printf(self.warningPopup.message, mx + 24, my + 74, mw - 48, "center")

        local btnW, btnH = 132, 36
        local btnX = mx + math.floor((mw - btnW) * 0.5)
        local btnY = my + mh - btnH - 20
        self.warningConfirmRect = { x = btnX, y = btnY, w = btnW, h = btnH }
        local hoverBtn = pointInRect(self.mouseX, self.mouseY, btnX, btnY, btnW, btnH)

        g.setColor(hoverBtn and 0.42 or 0.28, hoverBtn and 0.16 or 0.12, hoverBtn and 0.18 or 0.14, 0.98)
        g.rectangle("fill", btnX, btnY, btnW, btnH, 6, 6)
        g.setColor(1.0, hoverBtn and 0.68 or 0.52, hoverBtn and 0.54 or 0.42, 0.95)
        g.setLineWidth(hoverBtn and 1.8 or 1.3)
        g.rectangle("line", btnX, btnY, btnW, btnH, 6, 6)
        g.setFont(fonts.menuBody)
        g.setColor(1.0, 0.96, 0.94, 1)
        g.printf("확인", btnX, btnY + 9, btnW, "center")
    else
        self.warningModalRect = nil
        self.warningConfirmRect = nil
    end

    g.pop()
end

function InventoryUI:finishDrop(inv, x, y, opts)
    opts = opts or {}
    local stageEndMode = opts.stageEndMode == true
    local d = self.dragging
    if not d then return nil end

    local item = d.item
    self.dragging = nil

    -- 1. Check Discard Drop Zone
    if self.discardRect and pointInRect(x, y, self.discardRect.x, self.discardRect.y, self.discardRect.w, self.discardRect.h) then
        if Inventory.isWeaponModule(item) then
            local isLastActive = (d.origin == "grid" and not item.disabled and inv:activeWeaponCount() < 1)
            local isLastWeapon = (inv:activeWeaponCount() < 1 and inv:totalWeaponCount(item) < 1)
            if isLastActive or isLastWeapon then
                self.dragging = d
                self:cancelDrag(inv)
                Sfx.play("ui_error")
                self:showWarningPopup("최소 하나의 무기는 사용해야 합니다.")
                self.message = "최소 하나의 무기는 사용해야 합니다."
                return nil
            end
        end
        -- If discarding a module during stage-end that has chips socketed, return chips to temporary tray
        if item.kind == "module" and stageEndMode then
            for i = 1, (item.maxSockets or 0) do
                if item.sockets[i] then
                    inv:addPendingItem(item.sockets[i])
                    item.sockets[i] = nil
                end
            end
        end
        if self.selectedItem == item then self.selectedItem = nil end
        if self.selectedModule == item then self.selectedModule = nil end
        Sfx.play("ui_click")
        self.message = item.def.name .. "을(를) 폐기했습니다."
        return "changed"
    end

    -- 2. Check Temporary Stage Reward Tray (stage-end mode only)
    if stageEndMode and self.pendingTrayRect and pointInRect(x, y,
            self.pendingTrayRect.x, self.pendingTrayRect.y,
            self.pendingTrayRect.w, self.pendingTrayRect.h) then
        if d.origin == "grid" and Inventory.isWeaponModule(item) and not item.disabled
            and inv:activeWeaponCount() < 1 and inv:totalWeaponCount(item) < 1 then
            self.dragging = d
            self:cancelDrag(inv)
            Sfx.play("ui_error")
            self:showWarningPopup("최소 하나의 무기는 사용해야 합니다.")
            self.message = "최소 하나의 무기는 사용해야 합니다."
            return nil
        end
        local rot = Inventory.normalizeRotation(d.rotation)
        local _, w, h = Inventory.getShapeCells(item, rot)
        item.rotation = rot
        item.rotated = (rot % 2 == 1)
        item.w, item.h = w, h
        inv:addPendingItem(item)
        Sfx.play("ui_click")
        self.message = item.def.name .. "을(를) 임시 트레이에 두었습니다. (출격 시 미배치 장비 소멸)"
        return "changed"
    end

    -- 3. If dragging a Support Chip, first check drop onto a placed module's socket cell
    if d.kind == "chip" then
        local dr, dc = self:pixelToDirectCell(x, y)
        if dr and dc then
            local occ = inv.cells[dr][dc]
            if occ and occ.kind == "module" then
                local sIdx = inv:getSocketAtGridCell(occ, dr, dc)
                if sIdx then
                    local ok, prevOrReason = inv:equipChip(occ, sIdx, item)
                    if ok then
                        local prevChip = prevOrReason
                        if prevChip then
                            -- Place displaced chip cleanly without any hidden stash
                            if d.origin == "grid" and inv:canPlace(prevChip, d.origRow, d.origCol, 0) then
                                inv:placeItem(prevChip, d.origRow, d.origCol, 0)
                            elseif d.origin == "socket" and ChipsData.isCompatible(prevChip.def, d.origMod.def) then
                                inv:equipChip(d.origMod, d.origSocketIndex, prevChip)
                            elseif stageEndMode then
                                inv:addPendingItem(prevChip)
                            else
                                -- Hold displaced chip on cursor so player can place it in a free cell or discard it
                                self.dragging = {
                                    item = prevChip,
                                    kind = "chip",
                                    origin = "tray",
                                    origRow = nil,
                                    origCol = nil,
                                    origRotation = 0,
                                    startX = x,
                                    startY = y,
                                    moved = true,
                                    rotated = false,
                                    sticky = true,
                                    rotation = 0,
                                }
                            end
                        end
                        self.selectedItem = occ
                        self.selectedModule = occ
                        Sfx.play("ui_equip")
                        self.message = item.def.name .. " 장착 완료! (" .. occ.def.name .. " 소켓 #" .. sIdx .. ")"
                        return "changed"
                    else
                        -- Incompatible module: restore chip to origin
                        self.dragging = d
                        self:cancelDrag(inv)
                        Sfx.play("ui_error")
                        self.message = "장착 불가: 대상 카테고리가 일치하지 않습니다."
                        return nil
                    end
                end
            end
        end
    end

    -- 4. Check snapped grid placement (works for both modules and 1x1 support chips!)
    local snapR, snapC = self:computeSnappedOrigin(item, d.rotation, x, y)
    if snapR and snapC then
        local ok, reason = inv:placeItem(item, snapR, snapC, d.rotation)
        if ok then
            self.selectedItem = item
            if item.kind == "module" then
                self.selectedModule = item
            end
            Sfx.play("ui_equip")
            if item.kind == "chip" then
                self.message = item.def.name .. " 칩을 격자 칸에 보관했습니다."
            else
                self.message = item.def.name .. " 배치 완료!"
            end
            return "changed"
        else
            self.dragging = d
            self:cancelDrag(inv)
            Sfx.play("ui_error")
            self.message = "배치 불가: 공간이 부족하거나 잠긴 칸입니다 (" .. tostring(reason) .. ")"
            return nil
        end
    end

    -- 5. Dropped outside any valid zone -> restore to origin safely
    self.dragging = d
    self:cancelDrag(inv)
    Sfx.play("ui_error")
    self.message = "유효한 격자 위치에 놓아주세요. (폐기하려면 우측 하단 폐기 구역에 드롭)"
    return nil
end

function InventoryUI:mousepressed(inv, x, y, button, opts)
    self.mouseX, self.mouseY = x, y

    if self.warningPopup then
        if button == 2 then
            self:dismissWarningPopup()
            Sfx.play("ui_click")
            return nil
        end
        if button == 1 then
            local r = self.warningConfirmRect
            local m = self.warningModalRect
            if (r and pointInRect(x, y, r.x, r.y, r.w, r.h))
                or (not r)
                or (m and not pointInRect(x, y, m.x, m.y, m.w, m.h)) then
                self:dismissWarningPopup()
                Sfx.play("ui_click")
            end
        end
        return nil
    end

    -- Right-click cancels active drag, or toggles weapon module active/disabled state
    if button == 2 then
        if self:cancelDrag(inv) then
            Sfx.play("ui_click")
            self.message = "이동을 취소했습니다."
            return nil
        end
        local dr, dc = self:pixelToDirectCell(x, y)
        local target = (dr and dc and inv.cells[dr]) and inv.cells[dr][dc] or nil
        if target and Inventory.isWeaponModule(target) then
            return self:tryToggleWeapon(inv, target)
        end
        return nil
    end
    if button ~= 1 then return nil end

    -- If already holding an item (sticky click-and-drop mode), drop it now!
    if self.dragging then
        return self:finishDrop(inv, x, y, opts)
    end

    -- Iterate in reverse so top-most elements win
    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        if pointInRect(x, y, r.x, r.y, r.w, r.h) then
            local a = r.action
            if a.type == "close" then
                Sfx.play("ui_click")
                return "close"
            elseif a.type == "unlockCell" then
                local ok = inv:unlockCell(a.r, a.c)
                if ok then
                    Sfx.play("ui_equip")
                    self.message = string.format("그리드 (%d,%d) 칸을 확장했습니다!", a.r, a.c)
                    return "changed"
                end
            elseif a.type == "equippedChip" then
                self:startDrag(inv, a.chip, "socket", x, y, { mod = a.mod, socketIndex = a.socketIndex })
                self.message = a.chip.def.name .. " 드래그 중 — 다른 소켓이나 빈 격자에 놓으세요."
                return nil
            elseif a.type == "placedModule" then
                self:startDrag(inv, a.mod, "grid", x, y)
                self.message = inv.rotationUnlocked
                    and (a.mod.def.name .. " 드래그 중 — 원하는 위치에 놓으세요. (R: 회전)")
                    or (a.mod.def.name .. " 드래그 중 — 원하는 위치에 놓으세요.")
                return nil
            elseif a.type == "placedChip" then
                self:startDrag(inv, a.chip, "grid", x, y)
                self.message = a.chip.def.name .. " 드래그 중 — 모듈 소켓 또는 빈 칸에 놓으세요."
                return nil
            elseif a.type == "pendingItem" then
                self:startDrag(inv, a.item, "tray", x, y)
                self.message = inv.rotationUnlocked
                    and (a.item.def.name .. " 획득 배치 중 — 격자에 놓으세요. (R: 회전)")
                    or (a.item.def.name .. " 획득 배치 중 — 격자에 놓으세요.")
                return nil
            elseif a.type == "rotateSelected" and self.selectedModule then
                if not inv.rotationUnlocked then
                    Sfx.play("ui_error")
                    self.message = "모듈 회전 기능은 추후 업그레이드로 해금됩니다."
                elseif inv:rotateModule(self.selectedModule) then
                    Sfx.play("ui_equip")
                    self.message = self.selectedModule.def.name .. " 회전 완료"
                    return "changed"
                else
                    Sfx.play("ui_error")
                    self.message = "현재 위치에서는 회전할 공간이 부족합니다. 드래그하며 R을 눌러보세요."
                end
                return nil
            elseif a.type == "toggleSelectedWeapon" and self.selectedModule then
                return self:tryToggleWeapon(inv, self.selectedModule)
            end
        end
    end
    return nil
end

function InventoryUI:mousereleased(inv, x, y, button, opts)
    self.mouseX, self.mouseY = x, y
    if self.warningPopup then return nil end
    if button ~= 1 or not self.dragging then return nil end
    local d = self.dragging

    if d.moved or d.rotated then
        return self:finishDrop(inv, x, y, opts)
    end

    -- Quick click without dragging:
    -- For tray items, enter sticky pickup mode so click -> move -> R -> click works too!
    if d.origin == "tray" then
        d.sticky = true
        self.message = inv.rotationUnlocked
            and (d.item.def.name .. " 집어듦 — 격자 위치를 클릭해 배치하세요. (R: 회전, 우클릭: 취소)")
            or (d.item.def.name .. " 집어듦 — 격자 위치를 클릭해 배치하세요. (우클릭: 취소)")
        return nil
    end

    -- Quick tap on an already placed item: restore cleanly and keep it selected in inspector
    self:cancelDrag(inv)
    self.message = inv.rotationUnlocked
        and (d.item.def.name .. " 선택됨 (드래그해 이동하거나 R로 회전)")
        or (d.item.def.name .. " 선택됨 (드래그해 이동)")
    return nil
end

function InventoryUI:keypressed(inv, key)
    if self.warningPopup then
        if key == "escape" or key == "return" or key == "kpenter" or key == "space" then
            self:dismissWarningPopup()
            Sfx.play("ui_click")
        end
        return nil
    end
    if key == "r" then
        if not inv.rotationUnlocked then
            return nil
        end
        if self.dragging then
            self.dragging.rotation = (self.dragging.rotation + 1) % 4
            self.dragging.rotated = true
            Sfx.play("ui_hover")
            self.message = string.format("%s 회전 (%d도)", self.dragging.item.def.name, self.dragging.rotation * 90)
            return nil
        elseif self.selectedModule and self.selectedModule.row then
            if inv:rotateModule(self.selectedModule) then
                Sfx.play("ui_equip")
                self.message = self.selectedModule.def.name .. " 회전 완료"
                return "changed"
            else
                Sfx.play("ui_error")
                self.message = "현재 위치에서는 회전할 공간이 부족합니다. 클릭·드래그 상태에서 R을 눌러 회전하세요."
            end
        end
    end
    return nil
end

function InventoryUI:mousemoved(x, y)
    self.mouseX, self.mouseY = x, y
    if self.warningPopup then
        self.hoveredIndex = nil
        self.hoveredItem = nil
        return
    end
    if self.dragging then
        local dx = x - self.dragging.startX
        local dy = y - self.dragging.startY
        if dx * dx + dy * dy > 36 then
            self.dragging.moved = true
        end
        return
    end

    local found, foundItem = nil, nil
    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        if pointInRect(x, y, r.x, r.y, r.w, r.h) then
            found = i
            foundItem = r.action and r.action.item or nil
            break
        end
    end
    if found and found ~= self.hoveredIndex then
        Sfx.play("ui_hover")
    end
    self.hoveredIndex = found
    self.hoveredItem = foundItem
end

return InventoryUI
