local Deps = require("src.core.deps")
local I18n = require("src.core.i18n")
local ChassisData = require("src.data.chassis_data")
local ModulesData = require("src.data.modules_data")
local Rarity = require("src.data.rarity")
local Theme = require("src.ui.theme")
local PartSpecView = require("src.ui.part_spec_view")
local Widgets = require("src.ui.widgets")

local P = Theme.menuPalette
local pointInRect = Widgets.pointInRect
local drawModuleArtOrFallback = PartSpecView.drawModuleArtOrFallback
local drawSocketDiamonds = PartSpecView.drawSocketDiamonds
local drawColoredSegments = PartSpecView.drawColoredSegments
local getModuleQuickSummary = PartSpecView.getModuleQuickSummary
local buildPartSpecRows = PartSpecView.buildPartSpecRows

return function(ArmoryUI, ctx)
Deps.check("armory_panels", ctx, {
    "LEFT_OVERVIEW_TOP_RECT", "LEFT_OVERVIEW_BRIEF_RECT",
    "LEFT_PARTS_LIST_RECT", "LEFT_PARTS_SPEC_RECT",
    "ASSEMBLY_GROUPS", "compareByHm", "drawGlassPlane",
    "drawChevron", "pushItemTransform", "drawButtonElevationShadow",
})
local LEFT_OVERVIEW_TOP_RECT = ctx.LEFT_OVERVIEW_TOP_RECT
local LEFT_OVERVIEW_BRIEF_RECT = ctx.LEFT_OVERVIEW_BRIEF_RECT
local LEFT_PARTS_LIST_RECT = ctx.LEFT_PARTS_LIST_RECT
local LEFT_PARTS_SPEC_RECT = ctx.LEFT_PARTS_SPEC_RECT
local ASSEMBLY_GROUPS = ctx.ASSEMBLY_GROUPS
local compareByHm = ctx.compareByHm
local drawGlassPlane = ctx.drawGlassPlane
local drawChevron = ctx.drawChevron
local pushItemTransform = ctx.pushItemTransform
local drawButtonElevationShadow = ctx.drawButtonElevationShadow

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
        table.sort(elevated, compareByHm)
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
        table.sort(elevated, compareByHm)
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

    local isEquippedInspect = (inspectItem ~= nil and inspectItem.slotId ~= nil)
    local overloadPenalty = 0
    local overloadBadgeText = nil
    local overloadBadgeCol = nil
    if isEquippedInspect and validationSummary and (validationSummary.overloadPenalty or 0) > 0 then
        overloadPenalty = validationSummary.overloadPenalty
        overloadBadgeText = string.format("OVERLOAD -%d%%", validationSummary.overloadPenaltyPct or 0)
        local isDanger = ArmoryUI.getWeightOverloadTone(validationSummary.weightStatus, validationSummary.weightPct) == "danger"
        overloadBadgeCol = isDanger and c.dangerBright or c.warningBright
    end

    local stripBottomY = PartSpecView.drawStatTagStrip(inspectDef, px + 10, headY + 51, pw - 20, fMicro, {
        overloadBadgeText = overloadBadgeText,
        overloadBadgeCol = overloadBadgeCol,
    })
    Theme.setColor(c.accent, 0.10)
    g.setLineWidth(1)
    g.line(px + 10, stripBottomY + 4.5, px + pw - 10, stripBottomY + 4.5)

    local specRows = buildPartSpecRows(inspectDef, overloadPenalty, isComparing and equippedDef or nil)
    PartSpecView.drawSpecRows(specRows, px + 10, stripBottomY + 8, pw - 20, py + ph - 6, fSpec, {
        minRowH = 14,
        maxRowH = 22,
    })
end

end
