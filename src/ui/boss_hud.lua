local Theme = require("src.ui.theme")
local I18n = require("src.core.i18n")

local BossHud = {}
BossHud.__index = BossHud

local BAR_W = 480
local BAR_H = 11
local BAR_Y = 38
local INTRO_DURATION = 2.2

function BossHud.new()
    return setmetatable({
        alpha = 1.0,
        trailRatio = 1.0,
        activeBossRef = nil,
        introTimer = 0,
    }, BossHud)
end

function BossHud:reset()
    self.alpha = 1.0
    self.trailRatio = 1.0
    self.activeBossRef = nil
    self.introTimer = 0
end

function BossHud:update(dt, bosses, ship, camera, width, height)
    if not dt or dt <= 0 then return end
    local boss = bosses and bosses.getPrimaryBoss and bosses:getPrimaryBoss() or nil
    if not boss then
        self.activeBossRef = nil
        self.introTimer = 0
        return
    end

    local state = boss.getHudState and boss:getHudState() or nil
    if self.activeBossRef ~= boss then
        self.activeBossRef = boss
        self.introTimer = INTRO_DURATION
        self.trailRatio = state and state.maxHp > 0 and (state.hp / state.maxHp) or 1.0
    end

    if self.introTimer > 0 then
        self.introTimer = math.max(0, self.introTimer - dt)
    end

    local targetRatio = state and state.maxHp > 0 and Theme.clamp(state.hp / state.maxHp, 0, 1) or 0
    if targetRatio > self.trailRatio then
        self.trailRatio = targetRatio
    else
        self.trailRatio = Theme.expLerp(self.trailRatio, targetRatio, 3.2, dt)
    end

    local targetAlpha = 0.94
    if ship and camera and camera.worldToScreen and width and height then
        local _, sy = camera:worldToScreen(ship.x, ship.y, width, height)
        if sy < 125 then
            targetAlpha = 0.32
        end
    end
    self.alpha = Theme.expLerp(self.alpha, targetAlpha, 10, dt)
end

local function drawPartStrip(g, state, cx, y, alpha, fonts)
    local parts = state.parts
    if not parts or #parts == 0 then return end
    local font = fonts.menuSmall or fonts.menuBody
    g.setFont(font)

    local count = #parts
    local chipW = count >= 4 and 128 or 158
    local chipH = 20
    local gap = 8
    local totalW = count * chipW + (count - 1) * gap
    local startX = cx - totalW * 0.5
    local acc = state.accentColor or { 1.0, 0.58, 0.24 }

    for i, p in ipairs(parts) do
        local x = startX + (i - 1) * (chipW + gap)
        local broken = p.destroyed == true
        local ratio = (not broken and (p.maxHp or 0) > 0) and Theme.clamp((p.hp or 0) / p.maxHp, 0, 1) or 0

        g.setColor(0.025, 0.042, 0.072, (broken and 0.45 or 0.82) * alpha)
        g.rectangle("fill", x, y, chipW, chipH, 4, 4)

        if not broken and ratio > 0 then
            g.setColor(acc[1], acc[2], acc[3], 0.28 * alpha)
            g.rectangle("fill", x + 1, y + chipH - 4, math.max(2, (chipW - 2) * ratio), 3, 1, 1)
        end

        g.setLineWidth(1.0)
        if broken then
            g.setColor(0.42, 0.28, 0.28, 0.48 * alpha)
        else
            g.setColor(acc[1], acc[2], acc[3], 0.72 * alpha)
        end
        g.rectangle("line", x, y, chipW, chipH, 4, 4)

        if broken then
            g.setColor(0.62, 0.54, 0.56, 0.60 * alpha)
        else
            g.setColor(0.90, 0.96, 1.0, 0.95 * alpha)
        end
        local statusTxt = broken and (state.gimmickType == "citadel" and I18n.t("boss.status.overloaded") or I18n.t("boss.status.destroyed")) or ""
        local label = statusTxt ~= "" and (p.label .. " [" .. statusTxt .. "]") or p.label
        g.printf(label, x + 4, y + 3, chipW - 8, "center")
    end
end

function BossHud:draw(bosses, fonts, width, height, time)
    if not bosses or not bosses.getPrimaryBoss then return end
    local boss = bosses:getPrimaryBoss()
    if not boss or not boss.getHudState then return end
    local state = boss:getHudState()
    if not state then return end

    local g = love.graphics
    local alpha = Theme.clamp(self.alpha or 0.94, 0, 1)
    local cx = math.floor(width * 0.5)
    local barX = cx - math.floor(BAR_W * 0.5)
    local barY = BAR_Y
    local acc = state.accentColor or { 1.0, 0.58, 0.24 }
    local hpFrac = (state.maxHp or 0) > 0 and Theme.clamp((state.hp or 0) / state.maxHp, 0, 1) or 0
    local trailFrac = math.max(hpFrac, Theme.clamp(self.trailRatio or hpFrac, 0, 1))

    g.push("all")
    g.setShader()
    g.setScissor()
    g.setBlendMode("alpha")

    -- Boss name & state pill above bar
    local nameFont = fonts.menuBody or fonts.menuButton
    local subFont = fonts.menuSmall or nameFont
    g.setFont(nameFont)
    g.setColor(0.96, 0.98, 1.0, 0.96 * alpha)
    g.print(state.name or "BOSS", barX, barY - 19)

    if state.stateLabel then
        g.setFont(subFont)
        g.setColor(acc[1], acc[2], acc[3], 0.92 * alpha)
        g.printf(state.stateLabel, barX, barY - 17, BAR_W, "right")
    end

    -- Main boss HP bar backing + delayed trail + foreground fill + phase notches
    g.setColor(0.020, 0.036, 0.064, 0.86 * alpha)
    g.rectangle("fill", barX - 2, barY - 2, BAR_W + 4, BAR_H + 4, 4, 4)

    if trailFrac > 0.001 then
        g.setColor(1.0, 0.90, 0.68, 0.45 * alpha)
        g.rectangle("fill", barX, barY, BAR_W * trailFrac, BAR_H, 2, 2)
    end
    if hpFrac > 0.001 then
        g.setColor(acc[1], acc[2], acc[3], 0.92 * alpha)
        g.rectangle("fill", barX, barY, math.max(3, BAR_W * hpFrac), BAR_H, 2, 2)
        g.setColor(1, 1, 1, 0.30 * alpha)
        g.rectangle("fill", barX, barY, math.max(3, BAR_W * hpFrac), 3, 1, 1)
    end

    g.setLineWidth(1.2)
    g.setColor(acc[1], acc[2], acc[3], 0.78 * alpha)
    g.rectangle("line", barX - 2, barY - 2, BAR_W + 4, BAR_H + 4, 4, 4)

    for _, m in ipairs(state.phaseMarkers or {}) do
        local mx = barX + BAR_W * m
        g.setLineWidth(1.4)
        g.setColor(0.95, 0.98, 1.0, 0.65 * alpha)
        g.line(mx, barY - 2, mx, barY + BAR_H + 2)
    end

    -- Gimmick status strip below HP bar
    drawPartStrip(g, state, cx, barY + BAR_H + 7, alpha, fonts)

    -- Intro warning banner (first 2.2s)
    if (self.introTimer or 0) > 0 then
        local elapsed = INTRO_DURATION - self.introTimer
        local fadeIn = Theme.clamp(elapsed / 0.28, 0, 1)
        local fadeOut = Theme.clamp(self.introTimer / 0.45, 0, 1)
        local bannerAlpha = math.min(fadeIn, fadeOut)
        local pulse = 0.65 + 0.35 * math.sin((time or 0) * 14)
        local bw, bh = 540, 74
        local bx, by = cx - bw * 0.5, 148

        g.setColor(0.06, 0.02, 0.04, 0.86 * bannerAlpha)
        g.rectangle("fill", bx, by, bw, bh, 8, 8)
        g.setLineWidth(1.8)
        g.setColor(acc[1], acc[2], acc[3], 0.88 * pulse * bannerAlpha)
        g.rectangle("line", bx, by, bw, bh, 8, 8)

        g.setFont(subFont)
        g.setColor(1.0, 0.38, 0.28, 0.95 * pulse * bannerAlpha)
        g.printf("WARNING  //  HOSTILE CAPITAL SIGNATURE DETECTED", bx + 12, by + 10, bw - 24, "center")

        g.setFont(fonts.menuButton or nameFont)
        g.setColor(0.98, 0.99, 1.0, bannerAlpha)
        g.printf(state.name or "BOSS", bx + 12, by + 27, bw - 24, "center")

        if state.subtitle then
            g.setFont(subFont)
            g.setColor(acc[1], acc[2], acc[3], 0.92 * bannerAlpha)
            g.printf(state.subtitle, bx + 12, by + 51, bw - 24, "center")
        end
    end

    g.pop()
end

return BossHud
