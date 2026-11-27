-- Minimal, ultra-thin wave-motion Fever gauge matching the title screen's
-- bottom-left menu visual language (glacier ice-blue hairline rails,
-- 2D Gaussian-feathered optical plumes, and pinpoint starburst tip flare).

local Theme = require("src.ui.theme")

local FeverBar = {}
FeverBar.__index = FeverBar

FeverBar.BAR_WIDTH = 248
FeverBar.WING_WIDTH = 20
FeverBar.BAR_Y = 18

local SEGMENTS = 24
local Y_BANDS = {
    { frac = -1.00, mult = 0.00 },
    { frac = -0.44, mult = 0.34 },
    { frac =  0.00, mult = 1.00 },
    { frac =  0.44, mult = 0.34 },
    { frac =  1.00, mult = 0.00 },
}
local VERTS_PER_RIBBON = SEGMENTS * (#Y_BANDS - 1) * 6

local PALETTE = {
    -- Title-screen bottom-left menu palette (glacier ice-blue)
    iceWhite    = { 0.94, 0.99, 1.00 },
    iceBright   = { 0.74, 0.90, 1.00 },
    iceGlow     = { 0.36, 0.74, 1.00 },
    iceDeep     = { 0.16, 0.44, 0.76 },
    railLine    = { 0.56, 0.72, 0.86 },

    -- Fever active (radiant platinum-gold)
    feverWhite  = { 1.00, 0.97, 0.86 },
    feverBright = { 1.00, 0.88, 0.48 },
    feverGlow   = { 1.00, 0.72, 0.24 },
    feverDeep   = { 0.84, 0.42, 0.12 },

    -- Fever low-sustain warning (coral-rose)
    warnWhite   = { 1.00, 0.88, 0.90 },
    warnBright  = { 1.00, 0.50, 0.60 },
    warnGlow    = { 0.98, 0.30, 0.44 },
    warnDeep    = { 0.70, 0.14, 0.26 },

    -- Cooldown deactivated overlay (frosted desaturated slate)
    cdVeil      = { 0.04, 0.07, 0.11 },
    cdSlate     = { 0.46, 0.56, 0.66 },
    cdCore      = { 0.70, 0.80, 0.90 },
}

local function lerpColor(out, a, b, t)
    out[1] = Theme.lerp(a[1], b[1], t)
    out[2] = Theme.lerp(a[2], b[2], t)
    out[3] = Theme.lerp(a[3], b[3], t)
    return out
end

local function createSoftRadialMesh(centerAlpha, segments)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    segments = math.max(16, segments or 36)
    centerAlpha = centerAlpha or 1.0
    local rings = {
        { 0.00, 1.00 },
        { 0.16, 0.84 },
        { 0.32, 0.56 },
        { 0.50, 0.28 },
        { 0.68, 0.10 },
        { 0.85, 0.025 },
        { 1.00, 0.00 },
    }
    local verts = {}
    local function pushRingVert(radius, mult, cosA, sinA)
        local x, y = cosA * radius, sinA * radius
        verts[#verts + 1] = { x, y, 0.5 + x * 0.5, 0.5 + y * 0.5, 1, 1, 1, centerAlpha * mult }
    end
    for i = 0, segments - 1 do
        local a0 = (i / segments) * math.pi * 2
        local a1 = ((i + 1) / segments) * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        local r1, m1 = rings[2][1], rings[2][2]
        verts[#verts + 1] = { 0, 0, 0.5, 0.5, 1, 1, 1, centerAlpha }
        pushRingVert(r1, m1, c0, s0)
        pushRingVert(r1, m1, c1, s1)
        for k = 2, #rings - 1 do
            local rIn, mIn = rings[k][1], rings[k][2]
            local rOut, mOut = rings[k + 1][1], rings[k + 1][2]
            pushRingVert(rIn, mIn, c0, s0)
            pushRingVert(rOut, mOut, c0, s0)
            pushRingVert(rOut, mOut, c1, s1)
            pushRingVert(rIn, mIn, c0, s0)
            pushRingVert(rOut, mOut, c1, s1)
            pushRingVert(rIn, mIn, c1, s1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

local function createVertStreakMesh()
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    local xProfile = {
        { 0.00, 0.00 },
        { 0.18, 0.08 },
        { 0.36, 0.46 },
        { 0.50, 1.00 },
        { 0.64, 0.46 },
        { 0.82, 0.08 },
        { 1.00, 0.00 },
    }
    local yStops = {
        { 0.00, 0.00 },
        { 0.25, 0.24 },
        { 0.50, 1.00 },
        { 0.75, 0.24 },
        { 1.00, 0.00 },
    }
    local verts = {}
    local function pushV(u, v, a)
        verts[#verts + 1] = { u, v, u, v, 1, 1, 1, a }
    end
    for iy = 1, #yStops - 1 do
        local v0, ay0 = yStops[iy][1], yStops[iy][2]
        local v1, ay1 = yStops[iy + 1][1], yStops[iy + 1][2]
        for ix = 1, #xProfile - 1 do
            local u0, ax0 = xProfile[ix][1], xProfile[ix][2]
            local u1, ax1 = xProfile[ix + 1][1], xProfile[ix + 1][2]
            pushV(u0, v0, ax0 * ay0)
            pushV(u1, v0, ax1 * ay0)
            pushV(u1, v1, ax1 * ay1)
            pushV(u0, v0, ax0 * ay0)
            pushV(u1, v1, ax1 * ay1)
            pushV(u0, v1, ax0 * ay1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

local function buildMeshes()
    local rail = PALETTE.railLine
    local ribbonVerts = {}
    for i = 1, VERTS_PER_RIBBON do
        ribbonVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 1 }
    end
    local ribbonMesh = nil
    if love and love.graphics and love.graphics.newMesh then
        local ok, m = pcall(love.graphics.newMesh, VERTS_PER_RIBBON, "triangles", "stream")
        if ok then ribbonMesh = m end
    end
    return {
        railFadeLeft = Theme.createGradientMesh({
            { pos = 0.00, rail[1], rail[2], rail[3], 0.00 },
            { pos = 0.28, rail[1], rail[2], rail[3], 0.08 },
            { pos = 0.70, rail[1], rail[2], rail[3], 0.24 },
            { pos = 1.00, rail[1], rail[2], rail[3], 0.34 },
        }, true),
        railFadeRight = Theme.createGradientMesh({
            { pos = 0.00, rail[1], rail[2], rail[3], 0.34 },
            { pos = 0.30, rail[1], rail[2], rail[3], 0.24 },
            { pos = 0.72, rail[1], rail[2], rail[3], 0.08 },
            { pos = 1.00, rail[1], rail[2], rail[3], 0.00 },
        }, true),
        flareHalo = createSoftRadialMesh(0.88, 36),
        flareCore = createSoftRadialMesh(1.00, 28),
        vertStreak = createVertStreakMesh(),
        ribbonMesh = ribbonMesh,
        ribbonVerts = ribbonVerts,
    }
end

function FeverBar.new()
    local self = setmetatable({
        meshes = buildMeshes(),
        time = 0,
        displayFill = 0,
        fillVel = 0,
        prevTargetFill = 0,
        surgeEnergy = 0,
        surgePos = 1.2,
        displayCd = 0,
        activeMix = 0,
        warnMix = 0,
        cooldownMix = 0,
        -- Scratch buffers to avoid per-frame allocations
        colDeep = { 0, 0, 0 },
        colGlow = { 0, 0, 0 },
        colBright = { 0, 0, 0 },
        colWhite = { 0, 0, 0 },
        sampleX = {},
        sampleY = {},
        sampleAlpha = {},
        sampleThick = {},
    }, FeverBar)
    return self
end

function FeverBar:reset()
    self.time = 0
    self.displayFill = 0
    self.fillVel = 0
    self.prevTargetFill = 0
    self.surgeEnergy = 0
    self.surgePos = 1.2
    self.displayCd = 0
    self.activeMix = 0
    self.warnMix = 0
    self.cooldownMix = 0
end

function FeverBar:update(dt, gladiator)
    if not dt or dt <= 0 then return end
    self.time = self.time + dt

    local targetFill = 0
    local targetActive = 0
    local targetWarn = 0
    local targetCd = 0

    if gladiator then
        if gladiator.feverActive then
            local rate = gladiator:feverAverageRate()
            targetFill = Theme.clamp(rate / math.max(1e-6, gladiator.feverSustainRate or 50), 0, 1)
            targetActive = 1
            if (gladiator.feverDuration or 0) >= (gladiator.feverMinDuration or 5)
                and rate < (gladiator.feverSustainRate or 50) then
                targetWarn = 1
            end
        elseif (gladiator.feverCooldown or 0) > 0 then
            targetCd = Theme.clamp(gladiator.feverCooldown / math.max(1e-6, gladiator.feverCooldownDuration or 5), 0, 1)
        else
            local recent = gladiator:recentPoints()
            targetFill = Theme.clamp(recent / math.max(1e-6, gladiator.feverThreshold or 30), 0, 1)
        end
    end

    if targetFill > self.prevTargetFill + 0.015 then
        local delta = targetFill - self.prevTargetFill
        self.surgeEnergy = math.min(1.0, self.surgeEnergy + math.min(0.85, delta * 2.4))
        if self.surgePos >= 0.85 or self.surgeEnergy < 0.2 then
            self.surgePos = 0
        end
    end
    self.prevTargetFill = targetFill
    self.surgePos = math.min(1.3, self.surgePos + dt * 1.9)
    self.surgeEnergy = self.surgeEnergy * math.exp(-3.2 * dt)

    -- 2nd-order fluid wave spring so rises and falls flow smoothly without stepping
    local omega = 9.0
    local zeta = 0.84
    local remaining = dt
    while remaining > 0 do
        local step = math.min(remaining, 1 / 60)
        local acc = omega * omega * (targetFill - self.displayFill) - 2 * zeta * omega * self.fillVel
        self.fillVel = self.fillVel + acc * step
        self.displayFill = self.displayFill + self.fillVel * step
        if self.displayFill < 0 then
            self.displayFill = 0
            if self.fillVel < 0 then self.fillVel = 0 end
        elseif self.displayFill > 1 then
            self.displayFill = 1
            if self.fillVel > 0 then self.fillVel = 0 end
        end
        remaining = remaining - step
    end

    if targetCd > 0 and self.displayCd <= 0.001 then
        self.displayCd = targetCd
    elseif targetCd <= 0 then
        self.displayCd = Theme.expLerp(self.displayCd, 0, 18, dt)
    else
        self.displayCd = Theme.expLerp(self.displayCd, targetCd, 16, dt)
    end

    self.activeMix = Theme.expLerp(self.activeMix, targetActive, 7, dt)
    self.warnMix = Theme.expLerp(self.warnMix, targetWarn, 9, dt)
    self.cooldownMix = Theme.expLerp(self.cooldownMix, targetCd > 0 and 1 or 0, 12, dt)
end

function FeverBar:_computeWaveSpine(x0, y0, spanW, waveAmp, endFadeStart)
    local sx, sy, sa, st = self.sampleX, self.sampleY, self.sampleAlpha, self.sampleThick
    local t = self.time
    local surgePos = self.surgePos
    local surgeEnergy = self.surgeEnergy
    for i = 0, SEGMENTS do
        local u = i / SEGMENTS
        local taper = Theme.smoothstep(0, 0.14, u)
        local crest = math.exp(-((u - surgePos) * 5.2) ^ 2) * surgeEnergy
        local wave1 = math.sin(u * 9.5 - t * 5.8) * (0.45 + 0.55 * waveAmp)
        local wave2 = math.sin(u * 17.0 - t * 9.2) * 0.25 * waveAmp
        local dy = taper * (wave1 * 0.95 + wave2) - taper * crest * 0.65
        local xFade = Theme.smoothstep(0, 0.05, u) * (1 - Theme.smoothstep(endFadeStart, 1.0, u))
        sx[i + 1] = x0 + spanW * u
        sy[i + 1] = y0 + dy
        sa[i + 1] = xFade * (1 + crest * 0.55)
        st[i + 1] = 1 + crest * 0.38
    end
    return sx[SEGMENTS + 1], sy[SEGMENTS + 1]
end

function FeverBar:_drawRibbonPass(halfH, col, alpha)
    local m = self.meshes
    local mesh = m.ribbonMesh
    local verts = m.ribbonVerts
    if not mesh or not verts then return end

    local sx, sy, sa, st = self.sampleX, self.sampleY, self.sampleAlpha, self.sampleThick
    local r, gr, b = col[1], col[2], col[3]
    local bandCount = #Y_BANDS
    local idx = 0

    local function pushVertex(x, y, a)
        idx = idx + 1
        local v = verts[idx]
        v[1], v[2] = x, y
        v[5], v[6], v[7], v[8] = r, gr, b, math.min(1, a)
    end

    for i = 1, SEGMENTS do
        local x0, y0, a0, t0 = sx[i], sy[i], sa[i], st[i]
        local x1, y1, a1, t1 = sx[i + 1], sy[i + 1], sa[i + 1], st[i + 1]
        for band = 1, bandCount - 1 do
            local bTop = Y_BANDS[band]
            local bBot = Y_BANDS[band + 1]
            local dy0Top = bTop.frac * halfH * t0
            local dy0Bot = bBot.frac * halfH * t0
            local dy1Top = bTop.frac * halfH * t1
            local dy1Bot = bBot.frac * halfH * t1
            local al0Top = alpha * a0 * bTop.mult
            local al0Bot = alpha * a0 * bBot.mult
            local al1Top = alpha * a1 * bTop.mult
            local al1Bot = alpha * a1 * bBot.mult

            pushVertex(x0, y0 + dy0Top, al0Top)
            pushVertex(x1, y1 + dy1Top, al1Top)
            pushVertex(x1, y1 + dy1Bot, al1Bot)

            pushVertex(x0, y0 + dy0Top, al0Top)
            pushVertex(x1, y1 + dy1Bot, al1Bot)
            pushVertex(x0, y0 + dy0Bot, al0Bot)
        end
    end

    mesh:setVertices(verts, 1, idx)
    mesh:setDrawRange(1, idx)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(mesh)
end

function FeverBar:draw(gladiator, width, _height)
    if not gladiator then return end
    local g = love.graphics
    local m = self.meshes
    local p = PALETTE

    local barW = FeverBar.BAR_WIDTH
    local wingW = FeverBar.WING_WIDTH
    local barX = math.floor(width * 0.5 - barW * 0.5)
    local barY = FeverBar.BAR_Y

    local isCooldown = (gladiator.feverCooldown or 0) > 0 and not gladiator.feverActive
    local cdRatio = 0
    if isCooldown then
        cdRatio = self.displayCd > 0.001 and self.displayCd
            or Theme.clamp(gladiator.feverCooldown / math.max(1e-6, gladiator.feverCooldownDuration or 5), 0, 1)
    end

    local fill = self.displayFill
    if gladiator.feverActive and fill <= 0.001 then
        fill = Theme.clamp(gladiator:feverAverageRate() / math.max(1e-6, gladiator.feverSustainRate or 50), 0, 1)
    elseif not isCooldown and not gladiator.feverActive and fill <= 0.001 and gladiator.recentPoints then
        local instant = gladiator:recentPoints() / math.max(1e-6, gladiator.feverThreshold or 30)
        if instant > 0 and self.time == 0 then
            fill = Theme.clamp(instant, 0, 1)
        end
    end

    local actMix = gladiator.feverActive and math.max(self.activeMix, 0.85) or self.activeMix
    local warnMix = self.warnMix
    if gladiator.feverActive and (gladiator.feverDuration or 0) >= (gladiator.feverMinDuration or 5)
        and gladiator:feverAverageRate() < (gladiator.feverSustainRate or 50) then
        warnMix = math.max(warnMix, 0.85)
    end

    g.push("all")
    local prevBlend, prevAlphaMode = g.getBlendMode()

    -- 1. Minimal hairline telemetry rail with fading wings & anchor pips
    local railAlpha = isCooldown and 0.16 or (0.28 + 0.10 * actMix)
    Theme.drawGradientRect(m.railFadeLeft, barX - wingW, barY - 0.5, wingW, 1, railAlpha * 3.0)
    Theme.drawGradientRect(m.railFadeRight, barX + barW, barY - 0.5, wingW, 1, railAlpha * 3.0)

    g.setLineWidth(1)
    Theme.setColor(p.railLine, railAlpha)
    g.line(barX, barY, barX + barW, barY)

    -- Anchor pips echoing title_screen.lua rail joints
    if not isCooldown then
        g.setBlendMode("add")
        if m.flareHalo then
            g.setColor(p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.34)
            g.draw(m.flareHalo, barX, barY, 0, 4.0, 4.0)
            g.setColor(p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.28)
            g.draw(m.flareHalo, barX + barW, barY, 0, 4.0, 4.0)
        end
        g.setBlendMode(prevBlend, prevAlphaMode)
        Theme.setColor(p.iceBright, 0.72)
    else
        Theme.setColor(p.cdSlate, 0.38)
    end
    g.circle("fill", barX, barY, 1.15)
    g.circle("fill", barX + barW, barY, 1.15)

    -- 2. Ultra-thin wave-rippling glowing ribbon (charging & Fever active)
    if not isCooldown and fill > 0.004 then
        lerpColor(self.colDeep, p.iceDeep, p.feverDeep, actMix)
        lerpColor(self.colGlow, p.iceGlow, p.feverGlow, actMix)
        lerpColor(self.colBright, p.iceBright, p.feverBright, actMix)
        lerpColor(self.colWhite, p.iceWhite, p.feverWhite, actMix)
        if warnMix > 0.005 then
            lerpColor(self.colDeep, self.colDeep, p.warnDeep, warnMix)
            lerpColor(self.colGlow, self.colGlow, p.warnGlow, warnMix)
            lerpColor(self.colBright, self.colBright, p.warnBright, warnMix)
            lerpColor(self.colWhite, self.colWhite, p.warnWhite, warnMix)
        end

        local breathe = actMix > 0.5
            and (0.82 + 0.18 * math.sin(self.time * 13.0))
            or (0.88 + 0.12 * math.sin(self.time * 3.0))
        local waveAmp = Theme.clamp(math.abs(self.fillVel) * 0.85 + self.surgeEnergy * 0.75 + actMix * 0.35, 0, 1.25)
        local fillW = math.max(4, barW * fill)
        local tipFade = Theme.smoothstep(0, 0.06, fill)

        local tipX, tipY = self:_computeWaveSpine(barX, barY, fillW, waveAmp, 0.88)

        g.setBlendMode("add")
        self:_drawRibbonPass(6.0 + 3.0 * actMix, self.colDeep, 0.32 * breathe)
        self:_drawRibbonPass(2.4 + 1.0 * actMix, self.colGlow, 0.62 * breathe)

        -- Razor-thin bright core filament
        self:_computeWaveSpine(barX, barY, fillW, waveAmp, 0.96)
        self:_drawRibbonPass(0.95 + 0.25 * actMix, self.colWhite, 0.96)

        -- Leading-edge pinpoint optical starburst flare
        if tipFade > 0.01 then
            local haloRx = 13 + 7 * actMix
            local haloRy = 6 + 3 * actMix
            if m.flareHalo then
                g.setColor(self.colGlow[1], self.colGlow[2], self.colGlow[3], (0.58 + 0.24 * actMix) * breathe * tipFade)
                g.draw(m.flareHalo, tipX, tipY, 0, haloRx, haloRy)
            end
            if m.flareCore then
                g.setColor(self.colWhite[1], self.colWhite[2], self.colWhite[3], 0.94 * tipFade)
                g.draw(m.flareCore, tipX, tipY, 0, 4.2, 2.6)
            end
            if m.vertStreak then
                g.setColor(self.colBright[1], self.colBright[2], self.colBright[3], 0.62 * breathe * tipFade)
                g.draw(m.vertStreak, tipX - 1.1, tipY - (5 + 3 * actMix), 0, 2.2, 10 + 6 * actMix)
            end
        end
        g.setBlendMode(prevBlend, prevAlphaMode)
    end

    -- 3. Cooldown deactivated frosted overlay shrinking across the same single bar
    if isCooldown then
        g.setColor(p.cdVeil[1], p.cdVeil[2], p.cdVeil[3], 0.72)
        g.rectangle("fill", barX, barY - 1.0, barW, 2.0, 1, 1)

        if cdRatio > 0.004 then
            local ovW = math.max(3, barW * cdRatio)
            local blink = 0.18 + 0.82 * (0.5 + 0.5 * math.sin(self.time * 13.5))

            self:_computeWaveSpine(barX, barY, ovW, 0.08, 0.90)
            g.setBlendMode("add")
            self:_drawRibbonPass(2.6, p.cdSlate, 0.26 * blink)
            g.setBlendMode(prevBlend, prevAlphaMode)

            g.setColor(p.cdSlate[1], p.cdSlate[2], p.cdSlate[3], 0.72 * blink)
            g.rectangle("fill", barX, barY - 1.0, ovW, 2.0, 1, 1)

            g.setColor(p.cdCore[1], p.cdCore[2], p.cdCore[3], 0.48 * blink)
            g.rectangle("fill", barX + 0.5, barY - 0.4, math.max(1, ovW - 1), 0.8, 0.4, 0.4)

            g.setColor(p.cdCore[1], p.cdCore[2], p.cdCore[3], 0.62 * blink)
            g.circle("fill", barX + ovW, barY, 1.1)
        end
    end

    g.pop()
end

return FeverBar
