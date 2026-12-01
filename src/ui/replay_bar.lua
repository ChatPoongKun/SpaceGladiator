-- Minimal, ultra-thin wave-motion Replay progress bar matching the title screen's
-- bottom-left menu visual language (glacier ice-blue hairline rail, subtle
-- FeverBar-style wave ribbon for elapsed playback, and recycled title-menu
-- optical starburst light marking the current playback position).

local Theme = require("src.ui.theme")

local ReplayBar = {}
ReplayBar.__index = ReplayBar

ReplayBar.BAR_MARGIN_X = 48
ReplayBar.WING_WIDTH = 24
ReplayBar.BAR_BOTTOM_OFFSET = 14

local SEGMENTS = 72
local Y_BANDS = {
    { frac = -1.00, mult = 0.00 },
    { frac = -0.44, mult = 0.34 },
    { frac =  0.00, mult = 1.00 },
    { frac =  0.44, mult = 0.34 },
    { frac =  1.00, mult = 0.00 },
}
local VERTS_PER_RIBBON = SEGMENTS * (#Y_BANDS - 1) * 6

local function buildMeshes()
    local p = Theme.menuPalette
    local rail = p.railLine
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
        light = Theme.createMenuLightMeshes(),
        ribbonMesh = ribbonMesh,
        ribbonVerts = ribbonVerts,
    }
end

function ReplayBar.new()
    return setmetatable({
        meshes = buildMeshes(),
        time = 0,
        sampleX = {},
        sampleY = {},
        sampleAlpha = {},
        sampleThick = {},
    }, ReplayBar)
end

function ReplayBar:_ensureMeshes()
    if love and love.graphics and love.graphics.newMesh then
        if not (self.meshes and self.meshes.ribbonMesh) then
            self.meshes = buildMeshes()
        end
    end
end

function ReplayBar:reset()
    self.time = 0
end

function ReplayBar:update(dt, playing)
    if not dt or dt <= 0 then return end
    self.time = self.time + dt * (playing == false and 0.35 or 1.0)
end

function ReplayBar:getBarBounds(width, height)
    local barX = ReplayBar.BAR_MARGIN_X
    local barY = height - ReplayBar.BAR_BOTTOM_OFFSET
    local barW = math.max(1, width - ReplayBar.BAR_MARGIN_X * 2)
    return barX, barY, barW, ReplayBar.WING_WIDTH
end

function ReplayBar:_computeWaveSpine(x0, y0, fillW, endFadeStart)
    local sx, sy, sa, st = self.sampleX, self.sampleY, self.sampleAlpha, self.sampleThick
    local t = self.time
    local leftFadeSpan = math.min(14, math.max(1, fillW * 0.25))
    local tipStart = math.max(0, fillW - 22)
    for i = 0, SEGMENTS do
        local u = i / SEGMENTS
        local dist = u * fillW
        local startTaper = Theme.smoothstep(0, 28, dist)
        local tipTaper = 1 - 0.55 * Theme.smoothstep(tipStart, fillW, dist)
        local wave1 = math.sin(dist * 0.048 - t * 4.8) * 0.85
        local wave2 = math.sin(dist * 0.105 - t * 7.8) * 0.32
        local dy = startTaper * tipTaper * (wave1 + wave2)
        local leftFade = Theme.smoothstep(0, leftFadeSpan, dist)
        local rightFade = (endFadeStart < 1.0) and (1 - Theme.smoothstep(endFadeStart, 1.0, u)) or 1.0
        local shimmer = 0.90 + 0.10 * math.sin(dist * 0.032 - t * 3.6)
        sx[i + 1] = x0 + dist
        sy[i + 1] = y0 + dy
        sa[i + 1] = leftFade * rightFade * shimmer
        st[i + 1] = 1.0 + 0.12 * (0.5 + 0.5 * math.sin(dist * 0.055 - t * 5.4))
    end
    return sx[SEGMENTS + 1], sy[SEGMENTS + 1]
end

function ReplayBar:_drawRibbonPass(halfH, col, alpha)
    local m = self.meshes
    local mesh = m and m.ribbonMesh
    local verts = m and m.ribbonVerts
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

function ReplayBar:draw(progress, width, height, playing)
    self:_ensureMeshes()
    local g = love.graphics
    local m = self.meshes
    local p = Theme.menuPalette

    progress = Theme.clamp(progress or 0, 0, 1)
    local barX, barY, barW, wingW = self:getBarBounds(width, height)
    local fillW = barW * progress
    local breathe = 0.88 + 0.12 * math.sin(self.time * 2.8)

    g.push("all")
    local prevBlend, prevAlphaMode = g.getBlendMode()

    -- 1. Minimal hairline rail with fading wings & endpoint anchor pips
    Theme.drawGradientRect(m.railFadeLeft, barX - wingW, barY - 0.5, wingW, 1, 0.28 * 3.0)
    Theme.drawGradientRect(m.railFadeRight, barX + barW, barY - 0.5, wingW, 1, 0.28 * 3.0)

    g.setLineWidth(1)
    Theme.setColor(p.railLine, 0.28)
    g.line(barX, barY, barX + barW, barY)

    if m.light and m.light.flareHalo then
        g.setBlendMode("add")
        Theme.drawRadialHalo(m.light.flareHalo, barX, barY, 4.0, 4.0, 0.34)
        Theme.drawRadialHalo(m.light.flareHalo, barX + barW, barY, 4.0, 4.0, 0.26)
        g.setBlendMode(prevBlend, prevAlphaMode)
    end
    Theme.setColor(p.iceBright, 0.72)
    g.circle("fill", barX, barY, 1.15)
    g.circle("fill", barX + barW, barY, 1.15)

    -- 2. Subtle wave-rippling ribbon across the elapsed portion
    local tipX, tipY = barX + fillW, barY
    if fillW > 1.5 then
        tipX, tipY = self:_computeWaveSpine(barX, barY, fillW, 0.94)

        g.setBlendMode("add")
        self:_drawRibbonPass(5.2, p.iceDeep, 0.30 * breathe)
        self:_drawRibbonPass(2.1, p.iceGlow, 0.60 * breathe)

        self:_computeWaveSpine(barX, barY, fillW, 0.985)
        self:_drawRibbonPass(0.90, p.iceWhite, 0.94)
        g.setBlendMode(prevBlend, prevAlphaMode)
    end

    -- 3. Traveling title-menu starburst light marking the current playback position
    local playBoost = (playing == false) and 0.82 or 1.0
    Theme.drawMenuLightFlare(m.light, tipX, tipY, {
        haloRx = 22,
        haloRy = 10.5,
        outerAlpha = 0.52 * breathe * playBoost,
        innerRx = 10.5,
        innerRy = 6.2,
        innerAlpha = 0.72 * breathe * playBoost,
        coreRx = 4.6,
        coreRy = 3.0,
        coreAlpha = 0.95 * playBoost,
        horizW = 72,
        horizH = 4.0,
        horizAlpha = 0.78 * breathe * playBoost,
        vertW = 2.6,
        vertH = 19,
        vertAlpha = 0.62 * breathe * playBoost,
    })

    g.pop()
end

return ReplayBar
