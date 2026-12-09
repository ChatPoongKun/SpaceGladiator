local Deps = require("src.core.deps")
local I18n = require("src.core.i18n")
local Units = require("src.core.units")
local ChassisData = require("src.data.chassis_data")
local Ship = require("src.combat.ship")
local Theme = require("src.ui.theme")
local Widgets = require("src.ui.widgets")

local P = Theme.menuPalette
local formatStatValue = Widgets.formatStatValue
local drawStatusMark = Widgets.drawStatusMark

return function(ArmoryUI, ctx)
Deps.check("armory_spec", ctx, {
    "RIGHT_PANEL_RECT", "drawGlassPlane", "drawChevron", "drawDeltaTriangle",
})
local RIGHT_PANEL_RECT = ctx.RIGHT_PANEL_RECT
local drawGlassPlane = ctx.drawGlassPlane
local drawChevron = ctx.drawChevron
local drawDeltaTriangle = ctx.drawDeltaTriangle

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

local function formatOverloadPenaltyValue(weightStatus, penaltyPct)
    if weightStatus ~= "overload" and weightStatus ~= "blocked" then
        return "0%"
    end
    if weightStatus == "blocked" then
        return string.format("-%d%%", math.max(100, penaltyPct or 100))
    end
    local pct = penaltyPct or 0
    if pct <= 0 then
        return "-<1%"
    end
    return string.format("-%d%%", pct)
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

local function drawReservedBarZone(x, y, w, h, reserveFrac, shortage)
    if not reserveFrac or reserveFrac <= 1e-4 then return end
    local g = love.graphics
    local frac = math.max(0, math.min(1, reserveFrac))
    local rw = math.max(2, w * frac)
    local rx = x + w - rw
    g.setColor(0.46, 0.31, 0.31, 0.84)
    g.rectangle("fill", rx, y, rw, h)
    g.setColor(0.88, 0.44, 0.46, 0.45)
    g.setLineWidth(1)
    for tx = rx + 4, x + w - 2, 6 do
        g.line(tx, y + h, math.min(x + w, tx + 3), y)
    end
    g.setColor(0.90, 0.44, 0.46, shortage and 0.96 or 0.72)
    g.rectangle("line", rx + 0.5, y + 0.5, math.max(1, rw - 1), math.max(1, h - 1))
    if shortage then
        g.setColor(1.0, 0.32, 0.32, 0.98)
    else
        g.setColor(0.96, 0.56, 0.52, 0.95)
    end
    g.rectangle("fill", rx - 1, y - 2, 2, h + 4)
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
            self:_drawACStatRow(sx, curY, sw, rowH, rDef[1], cur[key], sim and sim[key] or nil, rDef[3], rowOpts)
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

    local mY = math.floor(sf.midBotY + 5)
    local barY = mY + 18

    -- Top Row Left: CAPACITOR (peak load vs usable capacity, with reserved energy locked from the right)
    local peakCost = cur.peakCost
    local totalMaxBat = cur.totalMaxBattery or cur.maxBattery or 0
    local reserve = cur.batteryReserve or 0
    local usableMaxBat = cur.usableMaxBattery ~= nil and cur.usableMaxBattery or math.max(0, totalMaxBat - reserve)
    local enShortage = peakCost > usableMaxBat
    local peakBarFrac = totalMaxBat > 0 and math.min(1, peakCost / totalMaxBat) or (peakCost > 0 and 1 or 0)
    local usableUsageFrac = usableMaxBat > 0 and (peakCost / usableMaxBat) or (peakCost > 0 and math.huge or 0)
    local reserveFrac = totalMaxBat > 0 and math.min(1, reserve / totalMaxBat) or 0

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.95)
    g.print("CAPACITOR", x1, mY)
    local peakText = reserve > 0
        and string.format("%s / %s GJ (-%s)", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(usableMaxBat, 0), Units.formatEnergyNumber(reserve, 0))
        or string.format("%s / %s GJ", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(usableMaxBat, 0))

    local simPeak = sim and sim.peakCost or nil
    local simTotalMaxBat = sim and (sim.totalMaxBattery or sim.maxBattery or 0) or nil
    local simReserve = sim and (sim.batteryReserve or 0) or nil
    local simUsableMaxBat = sim and (sim.usableMaxBattery ~= nil and sim.usableMaxBattery or math.max(0, (simTotalMaxBat or 0) - (simReserve or 0))) or nil
    local peakChanged = sim ~= nil and (simPeak ~= peakCost or simUsableMaxBat ~= usableMaxBat or simReserve ~= reserve or simTotalMaxBat ~= totalMaxBat)
    local simEnShortage, simPeakBarFrac, simReserveFrac, peakImproved = false, peakBarFrac, reserveFrac, false
    if peakChanged then
        simEnShortage = simPeak > simUsableMaxBat
        simPeakBarFrac = simTotalMaxBat > 0 and math.min(1, simPeak / simTotalMaxBat) or (simPeak > 0 and 1 or 0)
        simReserveFrac = simTotalMaxBat > 0 and math.min(1, simReserve / simTotalMaxBat) or 0
        local curRatio = usableMaxBat > 0 and (peakCost / usableMaxBat) or (peakCost > 0 and math.huge or 0)
        local simRatio = simUsableMaxBat > 0 and (simPeak / simUsableMaxBat) or (simPeak > 0 and math.huge or 0)
        peakImproved = (not simEnShortage and enShortage)
            or (simEnShortage == enShortage and (simRatio < curRatio or (simRatio == curRatio and simUsableMaxBat > usableMaxBat)))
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
        local curPeakText = string.format("%s/%s", Units.formatEnergyNumber(peakCost, 0), Units.formatEnergyNumber(usableMaxBat, 0))
        local simPeakText = simReserve > 0
            and string.format("%s/%s GJ (-%s)", Units.formatEnergyNumber(simPeak, 0), Units.formatEnergyNumber(simUsableMaxBat, 0), Units.formatEnergyNumber(simReserve, 0))
            or string.format("%s/%s GJ", Units.formatEnergyNumber(simPeak, 0), Units.formatEnergyNumber(simUsableMaxBat, 0))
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
    local effReserveFrac = peakChanged and simReserveFrac or reserveFrac
    local effShortage = peakChanged and simEnShortage or enShortage
    if effReserveFrac > 0 then
        drawReservedBarZone(x1, barY, colW, 5, effReserveFrac, effShortage)
    end
    if enShortage then
        Theme.setColor(c.dangerBright, 0.95)
    elseif usableUsageFrac > 0.75 then
        g.setColor(1.0, 0.82, 0.40, 0.95)
    else
        Theme.setColor(c.accentBright, 0.92)
    end
    g.rectangle("fill", x1, barY, colW * peakBarFrac, 5)
    if peakChanged then
        drawMeterPreviewDelta(x1, barY, colW, 5, peakBarFrac, simPeakBarFrac, peakImproved)
    end
    -- Re-draw the usable-limit tick on top so overlap into reserved zone is unmistakable
    if effReserveFrac > 0 then
        local limX = x1 + colW - math.max(2, colW * effReserveFrac)
        if effShortage then
            g.setColor(1.0, 0.32, 0.32, 0.98)
        else
            g.setColor(0.96, 0.56, 0.52, 0.95)
        end
        g.rectangle("fill", limX - 1, barY - 2, 2, 9)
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

    -- Penalty sub-line under TOTAL MASS gauge (shown when overloaded/blocked or previewed)
    local curOverloaded = (weightOverload or weightBlocked)
    local curPenPct = cur.overloadPenaltyPct or summary.overloadPenaltyPct or 0
    local simStatus = sim and (sim.weightStatus or "normal") or nil
    local simOverloaded = (simStatus == "overload" or simStatus == "blocked")
    local simPenPct = sim and (sim.overloadPenaltyPct or 0) or 0
    if curOverloaded or simOverloaded then
        local penY = barY + 9
        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.90)
        g.print(I18n.t("armory.mass.penaltyLabel"), x2, penY)

        local penChanged = sim ~= nil and (simOverloaded ~= curOverloaded or simPenPct ~= curPenPct or simStatus ~= weightStatus)
        if penChanged then
            local curPenStr = formatOverloadPenaltyValue(weightStatus, curPenPct)
            local simPenStr = formatOverloadPenaltyValue(simStatus, simPenPct)
            local curCol
            if weightDanger then
                curCol = { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 0.70 }
            elseif weightOverload then
                curCol = { c.warningBright[1], c.warningBright[2], c.warningBright[3], 0.70 }
            else
                curCol = { c.textHero[1], c.textHero[2], c.textHero[3], 0.55 }
            end
            local penImproved = (not simOverloaded and curOverloaded)
                or (weightBlocked and simStatus ~= "blocked")
                or (simOverloaded and curOverloaded and simPenPct < curPenPct)
            local simTone = ArmoryUI.getWeightOverloadTone(simStatus, sim.weightPct)
            local simCol
            if simStatus == "blocked" then
                simCol = { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 1.0 }
            elseif penImproved then
                simCol = { 0.35, 0.85, 1.0, 1.0 }
            elseif simTone == "danger" then
                simCol = { c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 1.0 }
            elseif simTone == "warning" then
                simCol = { c.warningBright[1], c.warningBright[2], c.warningBright[3], 1.0 }
            else
                simCol = { 1.0, 0.39, 0.39, 1.0 }
            end
            drawMeterPreviewText(fMicro, x2, penY, w2, curPenStr, simPenStr, curCol, simCol,
                penY + fMicro:getHeight() * 0.5)
        else
            if weightBlocked then
                Theme.setColor(c.dangerBright, 0.98)
            elseif weightDanger then
                Theme.setColor(c.dangerBright, 0.98)
            else
                Theme.setColor(c.warningBright, 0.98)
            end
            local penValStr = formatOverloadPenaltyValue(weightStatus, curPenPct)
            local penText = weightBlocked
                and I18n.t("armory.mass.penaltyBlocked", penValStr)
                or penValStr
            g.printf(penText, x2, penY, w2, "right")
        end
    end

    -- Bottom Row: Mandatory checks & Sortie Status Tag
    local stY = barY + 22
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

end
