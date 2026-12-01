-- Shared UI theme tokens, easing functions, and reusable gradient mesh helpers.
-- Keeps the title screen and modal menus (pause, settings, results) visually cohesive.

local Theme = {}

Theme.colors = {
    bgDeep              = { 0.012, 0.021, 0.045 },
    bgOverlay           = { 0.010, 0.018, 0.040 },
    panelBg             = { 0.035, 0.061, 0.100 },
    panelBorder         = { 0.23,  0.40,  0.47  },
    panelBorderGlow     = { 0.36,  0.86,  0.82  },

    accent              = { 0.36,  0.86,  0.82  },
    accentBright        = { 0.56,  0.97,  0.94  },
    accentSoft          = { 0.18,  0.56,  0.64  },
    accentCool          = { 0.42,  0.74,  0.96  },

    textHero            = { 0.95,  0.99,  1.00  },
    textPrimary         = { 0.88,  0.95,  0.98  },
    textHeading         = { 0.85,  0.94,  0.97  },
    textSecondary       = { 0.66,  0.78,  0.83  },
    textMuted           = { 0.56,  0.70,  0.78  },
    rowText             = { 0.70,  0.80,  0.85  },

    headingBg           = { 0.065, 0.150, 0.190 },
    headingText         = { 0.55,  0.91,  0.89  },

    buttonBg            = { 0.066, 0.130, 0.180 },
    buttonBorder        = { 0.25,  0.43,  0.49  },
    buttonSelectedBg    = { 0.12,  0.32,  0.34  },
    buttonValue         = { 0.58,  0.80,  0.86  },
    buttonSelectedValue = { 0.46,  0.95,  0.90  },

    danger              = { 0.88,  0.26,  0.28  },
    dangerBright        = { 1.00,  0.44,  0.42  },
    dangerBg            = { 0.16,  0.045, 0.060 },
    dangerSelectedBg    = { 0.34,  0.085, 0.105 },
    dangerBorder        = { 0.62,  0.21,  0.24  },
    dangerText          = { 0.96,  0.66,  0.66  },
    dangerSelectedText  = { 1.00,  0.92,  0.92  },

    warning             = { 1.00,  0.56,  0.16  },
    warningBright       = { 1.00,  0.72,  0.34  },
    warningBg           = { 0.17,  0.075, 0.018 },
    warningText         = { 1.00,  0.86,  0.66  },
}

Theme.menuPalette = {
    iceWhite   = { 0.94, 0.99, 1.00 },
    iceBright  = { 0.74, 0.90, 1.00 },
    iceGlow    = { 0.36, 0.74, 1.00 },
    iceDeep    = { 0.16, 0.44, 0.76 },
    plateDark  = { 0.028, 0.050, 0.088 },
    plateLeft  = { 0.095, 0.205, 0.330 },
    railLine   = { 0.56, 0.72, 0.86 },
    idleText   = { 0.60, 0.70, 0.80 },
    idleIcon   = { 0.54, 0.66, 0.78 },
}

Theme.SOFT_GAUSS_Y = {
    { 0.00, 0.00 },
    { 0.14, 0.04 },
    { 0.26, 0.18 },
    { 0.38, 0.54 },
    { 0.50, 1.00 },
    { 0.62, 0.54 },
    { 0.74, 0.18 },
    { 0.86, 0.04 },
    { 1.00, 0.00 },
}

function Theme.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function Theme.lerp(a, b, t)
    return a + (b - a) * t
end

function Theme.expLerp(current, target, speed, dt)
    if not dt or dt <= 0 then return current end
    local factor = 1 - math.exp(-speed * dt)
    return current + (target - current) * factor
end

function Theme.easeOutCubic(t)
    t = Theme.clamp(t, 0, 1)
    local inv = 1 - t
    return 1 - inv * inv * inv
end

function Theme.easeOutQuart(t)
    t = Theme.clamp(t, 0, 1)
    local inv = 1 - t
    return 1 - inv * inv * inv * inv
end

function Theme.easeInCubic(t)
    t = Theme.clamp(t, 0, 1)
    return t * t * t
end

function Theme.smoothstep(edge0, edge1, x)
    if edge1 == edge0 then return x < edge0 and 0 or 1 end
    local t = Theme.clamp((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)
end

function Theme.setColor(c, alpha)
    love.graphics.setColor(c[1], c[2], c[3], alpha == nil and 1 or alpha)
end

-- Creates a normalized [0..1]x[0..1] gradient Mesh from color stops:
-- stops = { { pos = 0..1, r, g, b, a }, ... }
-- horizontal = true builds left->right gradient; false builds top->bottom.
function Theme.createGradientMesh(stops, horizontal)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    local verts = {}
    for _, s in ipairs(stops) do
        local p = Theme.clamp(s.pos or 0, 0, 1)
        local r, g, b, a = s[1] or 0, s[2] or 0, s[3] or 0, s[4] == nil and 1 or s[4]
        if horizontal then
            verts[#verts + 1] = { p, 0, p, 0, r, g, b, a }
            verts[#verts + 1] = { p, 1, p, 1, r, g, b, a }
        else
            verts[#verts + 1] = { 0, p, 0, p, r, g, b, a }
            verts[#verts + 1] = { 1, p, 1, p, r, g, b, a }
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "strip", "static")
    if ok then return mesh end
    return nil
end

function Theme.drawGradientRect(mesh, x, y, w, h, alpha)
    if not mesh or w <= 0 or h <= 0 then return end
    local g = love.graphics
    g.setColor(1, 1, 1, alpha == nil and 1 or alpha)
    g.draw(mesh, x, y, 0, w, h)
end

-- Creates a soft 2D radial/elliptical gradient fan mesh centered at (0, 0) with radius 1,
-- so atmospheric halos behind text have zero visible rectangular seams on any edge.
function Theme.createRadialGradientMesh(r, g, b, centerAlpha, midAlpha, segments)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    segments = math.max(16, segments or 36)
    local verts = {
        { 0, 0, 0.5, 0.5, r, g, b, centerAlpha or 0.45 },
    }
    for i = 0, segments do
        local ang = (i / segments) * math.pi * 2
        local cx, cy = math.cos(ang), math.sin(ang)
        verts[#verts + 1] = { cx, cy, 0.5 + cx * 0.5, 0.5 + cy * 0.5, r, g, b, 0 }
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "fan", "static")
    if ok then return mesh end
    return nil
end

Theme.SOFT_GAUSS_Y = {
    { 0.00, 0.00 },
    { 0.14, 0.04 },
    { 0.26, 0.18 },
    { 0.38, 0.54 },
    { 0.50, 1.00 },
    { 0.62, 0.54 },
    { 0.74, 0.18 },
    { 0.86, 0.04 },
    { 1.00, 0.00 },
}

-- Creates a normalized [0..1]x[0..1] 2D soft-feathered optical beam mesh.
function Theme.createSoftBeam2DMesh(xStops, yProfile, transpose)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    yProfile = yProfile or Theme.SOFT_GAUSS_Y
    local verts = {}
    local function pushVert(u, v, s, mult)
        local a = (s[4] == nil and 1 or s[4]) * mult
        local x = transpose and v or u
        local y = transpose and u or v
        verts[#verts + 1] = { x, y, x, y, s[1] or 0, s[2] or 0, s[3] or 0, a }
    end
    for ix = 1, #xStops - 1 do
        local s0, s1 = xStops[ix], xStops[ix + 1]
        local u0 = Theme.clamp(s0.pos or 0, 0, 1)
        local u1 = Theme.clamp(s1.pos or 0, 0, 1)
        for iy = 1, #yProfile - 1 do
            local v0, m0 = yProfile[iy][1], yProfile[iy][2]
            local v1, m1 = yProfile[iy + 1][1], yProfile[iy + 1][2]
            pushVert(u0, v0, s0, m0)
            pushVert(u1, v0, s1, m0)
            pushVert(u1, v1, s1, m1)
            pushVert(u0, v0, s0, m0)
            pushVert(u1, v1, s1, m1)
            pushVert(u0, v1, s0, m1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

-- Creates a multi-ring Gaussian radial glow mesh centered at (0, 0) with radius 1.
function Theme.createSoftRadialMesh(r, g, b, centerAlpha, segments)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    segments = math.max(16, segments or 40)
    centerAlpha = centerAlpha or 0.85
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
    local function pushRingVert(radius, mult)
        local a = centerAlpha * mult
        return function(cosA, sinA)
            local x, y = cosA * radius, sinA * radius
            verts[#verts + 1] = { x, y, 0.5 + x * 0.5, 0.5 + y * 0.5, r, g, b, a }
        end
    end
    for i = 0, segments - 1 do
        local a0 = (i / segments) * math.pi * 2
        local a1 = ((i + 1) / segments) * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        local r1, m1 = rings[2][1], rings[2][2]
        verts[#verts + 1] = { 0, 0, 0.5, 0.5, r, g, b, centerAlpha }
        pushRingVert(r1, m1)(c0, s0)
        pushRingVert(r1, m1)(c1, s1)
        for k = 2, #rings - 1 do
            local rIn, mIn = rings[k][1], rings[k][2]
            local rOut, mOut = rings[k + 1][1], rings[k + 1][2]
            local vIn = pushRingVert(rIn, mIn)
            local vOut = pushRingVert(rOut, mOut)
            vIn(c0, s0); vOut(c0, s0); vOut(c1, s1)
            vIn(c0, s0); vOut(c1, s1); vIn(c1, s1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

function Theme.drawRadialHalo(mesh, cx, cy, rx, ry, alpha)
    if not mesh or rx <= 0 or ry <= 0 then return end
    local g = love.graphics
    g.setColor(1, 1, 1, alpha == nil and 1 or alpha)
    g.draw(mesh, cx, cy, 0, rx, ry)
end

function Theme.createSoftBeam2DMesh(xStops, yProfile, transpose)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    yProfile = yProfile or Theme.SOFT_GAUSS_Y
    local verts = {}
    local function pushVert(u, v, s, mult)
        local a = (s[4] == nil and 1 or s[4]) * mult
        local x = transpose and v or u
        local y = transpose and u or v
        verts[#verts + 1] = { x, y, x, y, s[1] or 0, s[2] or 0, s[3] or 0, a }
    end
    for ix = 1, #xStops - 1 do
        local s0, s1 = xStops[ix], xStops[ix + 1]
        local u0 = Theme.clamp(s0.pos or 0, 0, 1)
        local u1 = Theme.clamp(s1.pos or 0, 0, 1)
        for iy = 1, #yProfile - 1 do
            local v0, m0 = yProfile[iy][1], yProfile[iy][2]
            local v1, m1 = yProfile[iy + 1][1], yProfile[iy + 1][2]
            pushVert(u0, v0, s0, m0)
            pushVert(u1, v0, s1, m0)
            pushVert(u1, v1, s1, m1)
            pushVert(u0, v0, s0, m0)
            pushVert(u1, v1, s1, m1)
            pushVert(u0, v1, s0, m1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

function Theme.createSoftRadialMesh(r, g, b, centerAlpha, segments)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    segments = math.max(16, segments or 40)
    centerAlpha = centerAlpha or 0.85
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
    local function pushRingVert(radius, mult)
        local a = centerAlpha * mult
        return function(cosA, sinA)
            local x, y = cosA * radius, sinA * radius
            verts[#verts + 1] = { x, y, 0.5 + x * 0.5, 0.5 + y * 0.5, r, g, b, a }
        end
    end
    for i = 0, segments - 1 do
        local a0 = (i / segments) * math.pi * 2
        local a1 = ((i + 1) / segments) * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        -- Inner core triangle
        local r1, m1 = rings[2][1], rings[2][2]
        verts[#verts + 1] = { 0, 0, 0.5, 0.5, r, g, b, centerAlpha }
        pushRingVert(r1, m1)(c0, s0)
        pushRingVert(r1, m1)(c1, s1)
        -- Outer Gaussian falloff rings
        for k = 2, #rings - 1 do
            local rIn, mIn = rings[k][1], rings[k][2]
            local rOut, mOut = rings[k + 1][1], rings[k + 1][2]
            local vIn = pushRingVert(rIn, mIn)
            local vOut = pushRingVert(rOut, mOut)
            vIn(c0, s0); vOut(c0, s0); vOut(c1, s1)
            vIn(c0, s0); vOut(c1, s1); vIn(c1, s1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

function Theme.createMenuLightMeshes()
    local p = Theme.menuPalette
    local streakStops = {
        { pos = 0.00, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.00 },
        { pos = 0.25, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.22 },
        { pos = 0.50, 0.96,         0.99,         1.00,         1.00 },
        { pos = 0.75, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.22 },
        { pos = 1.00, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.00 },
    }
    return {
        flareHalo = Theme.createSoftRadialMesh(p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.85, 40),
        flareCore = Theme.createSoftRadialMesh(0.95, 0.99, 1.00, 1.00, 32),
        horizStreak = Theme.createSoftBeam2DMesh(streakStops, Theme.SOFT_GAUSS_Y, false),
        vertStreak = Theme.createSoftBeam2DMesh(streakStops, Theme.SOFT_GAUSS_Y, true),
    }
end

function Theme.drawMenuLightFlare(lightMeshes, x, y, opts)
    if not lightMeshes then return end
    opts = opts or {}
    local g = love.graphics
    local manageBlend = (opts.manageBlend ~= false)
    local prevBlend, prevAlphaMode
    if manageBlend then
        prevBlend, prevAlphaMode = g.getBlendMode()
        g.setBlendMode("add")
    end

    local haloRx = opts.haloRx or 22
    local haloRy = opts.haloRy or 10.5
    local outerAlpha = opts.outerAlpha == nil and 0.52 or opts.outerAlpha
    local innerRx = opts.innerRx or 10.5
    local innerRy = opts.innerRy or 6.2
    local innerAlpha = opts.innerAlpha == nil and 0.72 or opts.innerAlpha
    local coreRx = opts.coreRx or 4.6
    local coreRy = opts.coreRy or 3.0
    local coreAlpha = opts.coreAlpha == nil and 0.95 or opts.coreAlpha
    local horizW = opts.horizW or 72
    local horizH = opts.horizH or 4.0
    local horizAlpha = opts.horizAlpha == nil and 0.78 or opts.horizAlpha
    local vertW = opts.vertW or 2.6
    local vertH = opts.vertH or 19
    local vertAlpha = opts.vertAlpha == nil and 0.62 or opts.vertAlpha

    if outerAlpha > 0 then
        Theme.drawRadialHalo(lightMeshes.flareHalo, x, y, haloRx, haloRy, outerAlpha)
    end
    if innerAlpha > 0 then
        Theme.drawRadialHalo(lightMeshes.flareHalo, x, y, innerRx, innerRy, innerAlpha)
    end
    if coreAlpha > 0 then
        Theme.drawRadialHalo(lightMeshes.flareCore, x, y, coreRx, coreRy, coreAlpha)
    end
    if horizW > 0 and horizH > 0 and horizAlpha > 0 then
        Theme.drawGradientRect(lightMeshes.horizStreak, x - horizW * 0.5, y - horizH * 0.5, horizW, horizH, horizAlpha)
    end
    if vertW > 0 and vertH > 0 and vertAlpha > 0 then
        Theme.drawGradientRect(lightMeshes.vertStreak, x - vertW * 0.5, y - vertH * 0.5, vertW, vertH, vertAlpha)
    end

    if manageBlend then
        g.setBlendMode(prevBlend, prevAlphaMode)
    end
end

return Theme
