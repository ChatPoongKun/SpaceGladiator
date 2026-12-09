local Deps = require("src.core.deps")
local MathUtil = require("src.core.math_util")
local Bosses = require("src.combat.bosses")
local clamp = MathUtil.clamp
local tau = 2 * math.pi

return function(Enemies, deps)
Deps.check("enemies_render", deps, { "deathPalettes" })
local deathPalettes = deps.deathPalettes

-- Opaque vertex-colored gradient meshes for enemy hulls (cached lazily on first draw).
local hullMeshes
local enemyAimGlowMesh, enemyAimCoreMesh, enemyAimMeshesTried
local spearScale = 0.28

local function addAimQuad(verts, v1, v2, v3, v4)
    verts[#verts + 1] = v1
    verts[#verts + 1] = v2
    verts[#verts + 1] = v3
    verts[#verts + 1] = v1
    verts[#verts + 1] = v3
    verts[#verts + 1] = v4
end

local function buildFeatheredAimLineMesh(coreHalfFrac, taper, fadePower, segments)
    if not (love and love.graphics and love.graphics.newMesh) then return nil end
    local verts = {}
    for i = 0, segments - 1 do
        local t0 = i / segments
        local t1 = (i + 1) / segments
        local w0 = 1 - taper * t0
        local w1 = 1 - taper * t1
        local a0 = (1 - t0) ^ fadePower
        local a1 = (1 - t1) ^ fadePower

        if coreHalfFrac <= 0 then
            local t0Top = { t0, -w0, t0, 0, 1, 1, 1, 0 }
            local t0Mid = { t0, 0, t0, 0.5, 1, 1, 1, a0 }
            local t0Bot = { t0, w0, t0, 1, 1, 1, 1, 0 }
            local t1Top = { t1, -w1, t1, 0, 1, 1, 1, 0 }
            local t1Mid = { t1, 0, t1, 0.5, 1, 1, 1, a1 }
            local t1Bot = { t1, w1, t1, 1, 1, 1, 1, 0 }
            addAimQuad(verts, t0Top, t0Mid, t1Mid, t1Top)
            addAimQuad(verts, t0Mid, t0Bot, t1Bot, t1Mid)
        else
            local cw0, cw1 = w0 * coreHalfFrac, w1 * coreHalfFrac
            local ot0 = { t0, -w0, t0, 0, 1, 1, 1, 0 }
            local it0 = { t0, -cw0, t0, 0.35, 1, 1, 1, a0 }
            local ib0 = { t0, cw0, t0, 0.65, 1, 1, 1, a0 }
            local ob0 = { t0, w0, t0, 1, 1, 1, 1, 0 }
            local ot1 = { t1, -w1, t1, 0, 1, 1, 1, 0 }
            local it1 = { t1, -cw1, t1, 0.35, 1, 1, 1, a1 }
            local ib1 = { t1, cw1, t1, 0.65, 1, 1, 1, a1 }
            local ob1 = { t1, w1, t1, 1, 1, 1, 1, 0 }
            addAimQuad(verts, ot0, it0, it1, ot1)
            addAimQuad(verts, it0, ib0, ib1, it1)
            addAimQuad(verts, ib0, ob0, ob1, ib1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

local function getEnemyAimMeshes()
    if not enemyAimMeshesTried then
        enemyAimMeshesTried = true
        enemyAimGlowMesh = buildFeatheredAimLineMesh(0, 0.35, 1.45, 16)
        enemyAimCoreMesh = buildFeatheredAimLineMesh(0.45, 0.45, 1.35, 16)
    end
    return enemyAimGlowMesh, enemyAimCoreMesh
end

local function drawGradientAimLine(g, sx, sy, angle, length, glowWidth, coreWidth, glowColor, coreColor, glowAlpha, coreAlpha)
    local glowMesh, coreMesh = getEnemyAimMeshes()
    g.push("all")
    g.translate(sx, sy)
    g.rotate(angle)
    if glowMesh and coreMesh then
        g.setBlendMode("add")
        g.setColor(glowColor[1], glowColor[2], glowColor[3], glowAlpha)
        g.draw(glowMesh, 0, 0, 0, length, glowWidth)
        g.setBlendMode("alpha")
        g.setColor(coreColor[1], coreColor[2], coreColor[3], coreAlpha)
        g.draw(coreMesh, 0, 0, 0, length, coreWidth)
    else
        local segments = 16
        for i = 0, segments - 1 do
            local t0 = i / segments
            local t1 = (i + 1) / segments
            local fade = (1 - (t0 + t1) * 0.5) ^ 1.4
            local x0, x1 = length * t0, length * t1
            g.setBlendMode("add")
            g.setLineWidth(glowWidth)
            g.setColor(glowColor[1], glowColor[2], glowColor[3], glowAlpha * fade)
            g.line(x0, 0, x1, 0)
            g.setBlendMode("alpha")
            g.setLineWidth(coreWidth)
            g.setColor(coreColor[1], coreColor[2], coreColor[3], coreAlpha * fade)
            g.line(x0, 0, x1, 0)
        end
    end
    g.pop()
end

local function vtx(x, y, c)
    return { x, y, 0, 0, c[1], c[2], c[3], 1 }
end

local function vtxA(x, y, c)
    return { x, y, 0, 0, c[1], c[2], c[3], c[4] == nil and 1 or c[4] }
end

local function fanMesh(g, cx, cy, cc, rim, rc)
    local verts = { vtx(cx, cy, cc) }
    for i = 1, #rim, 2 do
        verts[#verts + 1] = vtx(rim[i], rim[i + 1], rc)
    end
    verts[#verts + 1] = vtx(rim[1], rim[2], rc)
    return g.newMesh(verts, "fan", "static")
end

local function circleMesh(g, cx, cy, r, segments, cc, rc)
    local verts = { vtx(cx, cy, cc) }
    local step = 2 * math.pi / segments
    for i = 0, segments do
        local a = i * step
        verts[#verts + 1] = vtx(cx + math.cos(a) * r, cy + math.sin(a) * r, rc)
    end
    return g.newMesh(verts, "fan", "static")
end

local function radialGlowMesh(g, cx, cy, r, segments, cc, rc)
    local verts = { vtxA(cx, cy, cc) }
    local step = 2 * math.pi / segments
    for i = 0, segments do
        local a = i * step
        verts[#verts + 1] = vtxA(cx + math.cos(a) * r, cy + math.sin(a) * r, rc)
    end
    return g.newMesh(verts, "fan", "static")
end

local function gradPolyMesh(g, pointsAndColors)
    local verts = {}
    local cx, cy, cr, cg, cb = 0, 0, 0, 0, 0
    local n = #pointsAndColors
    for i = 1, n do
        local p = pointsAndColors[i]
        cx, cy = cx + p[1], cy + p[2]
        cr, cg, cb = cr + p[3][1], cg + p[3][2], cb + p[3][3]
    end
    verts[1] = { cx / n, cy / n, 0, 0, cr / n, cg / n, cb / n, 1 }
    for i = 1, n do
        local p = pointsAndColors[i]
        verts[#verts + 1] = vtx(p[1], p[2], p[3])
    end
    verts[#verts + 1] = vtx(pointsAndColors[1][1], pointsAndColors[1][2], pointsAndColors[1][3])
    return g.newMesh(verts, "fan", "static")
end

local function pushTri(verts, p1, c1, p2, c2, p3, c3)
    verts[#verts + 1] = vtxA(p1[1], p1[2], c1)
    verts[#verts + 1] = vtxA(p2[1], p2[2], c2)
    verts[#verts + 1] = vtxA(p3[1], p3[2], c3)
end

local function pushQuad(verts, p1, c1, p2, c2, p3, c3, p4, c4)
    pushTri(verts, p1, c1, p2, c2, p3, c3)
    pushTri(verts, p1, c1, p3, c3, p4, c4)
end

local function buildSpearMesh(g, p0y, p1x, p1y, p2x, p2y, p3x, p3y, notchR, notchY, colorAtY)
    local function evalCubic(t, a, b, c, d)
        local u = 1 - t
        return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
    end

    local function bezierXAtY(targetY)
        if targetY <= p0y then return 0 end
        if targetY >= p3y then return p3x end
        local lo, hi = 0, 1
        for _ = 1, 12 do
            local mid = (lo + hi) * 0.5
            if evalCubic(mid, p0y, p1y, p2y, p3y) < targetY then
                lo = mid
            else
                hi = mid
            end
        end
        return evalCubic((lo + hi) * 0.5, 0, p1x, p2x, p3x)
    end

    local verts = {}
    local notchTop = notchY - notchR
    local upperSlices, notchSlices, tailSlices = 8, 6, 3

    for side = -1, 1, 2 do
        -- 1. Upper concave blade (y: p0y -> notchTop)
        for i = 0, upperSlices - 1 do
            local y0 = p0y + (notchTop - p0y) * (i / upperSlices)
            local y1 = p0y + (notchTop - p0y) * ((i + 1) / upperSlices)
            local x0, x1 = bezierXAtY(y0) * side, bezierXAtY(y1) * side
            local c0, c1 = colorAtY(y0), colorAtY(y1)
            pushQuad(verts, { 0, y0 }, c0, { x0, y0 }, c0, { x1, y1 }, c1, { 0, y1 }, c1)
        end

        -- 2. Rear crescent notch flank (a: -pi/2 -> 0)
        for i = 0, notchSlices - 1 do
            local a0 = -math.pi * 0.5 + (math.pi * 0.5) * (i / notchSlices)
            local a1 = -math.pi * 0.5 + (math.pi * 0.5) * ((i + 1) / notchSlices)
            local ax0, ay0 = notchR * math.cos(a0) * side, notchY + notchR * math.sin(a0)
            local ax1, ay1 = notchR * math.cos(a1) * side, notchY + notchR * math.sin(a1)
            local bx0, bx1 = bezierXAtY(ay0) * side, bezierXAtY(ay1) * side
            local c0, c1 = colorAtY(ay0), colorAtY(ay1)
            pushQuad(verts, { ax0, ay0 }, c0, { bx0, ay0 }, c0, { bx1, ay1 }, c1, { ax1, ay1 }, c1)
        end

        -- 3. Wingtip tail (y: notchY -> p3y)
        local corner = { notchR * side, notchY }
        local cc = colorAtY(notchY)
        for i = 0, tailSlices - 1 do
            local y0 = notchY + (p3y - notchY) * (i / tailSlices)
            local y1 = notchY + (p3y - notchY) * ((i + 1) / tailSlices)
            local x0, x1 = bezierXAtY(y0) * side, bezierXAtY(y1) * side
            pushTri(verts, corner, cc, { x0, y0 }, colorAtY(y0), { x1, y1 }, colorAtY(y1))
        end
    end

    return g.newMesh(verts, "triangles", "static")
end

local function buildSpearTrailMesh(g)
    local topColor = { 1.0, 0.471, 0.278, 0.82 }
    local botColor = { 0.851, 0.149, 0.306, 0.0 }
    local verts = {}
    pushQuad(verts, { -0.5, 0 }, topColor, { 0.5, 0 }, topColor, { 0.5, 1 }, botColor, { -0.5, 1 }, botColor)
    return g.newMesh(verts, "triangles", "static")
end

local function buildSpearPlumeMesh(g)
    local cTop = { 1.0, 0.969, 0.839, 0.95 }
    local cMid = { 1.0, 0.431, 0.251, 0.65 }
    local cTip = { 1.0, 0.165, 0.333, 0.0 }
    local verts = {}
    pushQuad(verts, { -1, 0 }, cTop, { 1, 0 }, cTop, { 0.55, 0.45 }, cMid, { -0.55, 0.45 }, cMid)
    pushTri(verts, { -0.55, 0.45 }, cMid, { 0.55, 0.45 }, cMid, { 0, 1 }, cTip)
    return g.newMesh(verts, "triangles", "static")
end

local function getHullMeshes(g)
    if hullMeshes then return hullMeshes end
    if not g.newMesh then return nil end

    -- Kind 1: WEDGE (SPEAR — Nova Drift flat-gradient concave spearhead)
    local s = spearScale
    local backingColor = { 0.729, 0.176, 0.275, 0.88 }
    local function spearBodyColor(y)
        local t = math.max(0, math.min(1, (y - (-68 * s)) / (104 * s)))
        if t <= 0.48 then
            local k = t / 0.48
            return { 1.0, 1.0 - 0.090 * k, 1.0 - 0.180 * k, 1.0 }
        end
        local k = (t - 0.48) / 0.52
        return { 1.0, 0.910 - 0.322 * k, 0.820 - 0.349 * k, 1.0 }
    end

    -- Kind 2: EQUILATERAL (BOLTTHROWER — Nova Drift orchid-pink serrated pincer-jaws)
    -- Kind 3: OBTUSE (RAZOR SPECTRE — flat sleek crimson Spectre Lance)

    hullMeshes = {
        [1] = {
            bloom = radialGlowMesh(g, 0, -0.5, 22, 24, { 1.0, 0.420, 0.290, 0.22 }, { 1.0, 0.420, 0.290, 0.0 }),
            backing = buildSpearMesh(g, -73 * s, 11 * s, -30 * s, 24 * s, 4 * s, 37 * s, 39 * s, 15 * s, 29 * s,
                function() return backingColor end),
            body = buildSpearMesh(g, -68 * s, 10 * s, -27 * s, 22 * s, 5 * s, 33.5 * s, 36 * s, 15 * s, 26.5 * s,
                spearBodyColor),
            orbHalo = radialGlowMesh(g, 0, 31 * s, 7.5 * s, 18, { 1.0, 0.439, 0.302, 0.62 }, { 1.0, 0.439, 0.302, 0.0 }),
            orb = circleMesh(g, 0, 31 * s, 5.0 * s, 16, { 1.0, 0.992, 0.961 }, { 1.0, 0.955, 0.895 }),
            trailUnit = buildSpearTrailMesh(g),
            plumeUnit = buildSpearPlumeMesh(g),
        },
        [2] = {
            bloom = radialGlowMesh(g, 0, -2, 30, 24, { 1.0, 0.294, 0.596, 0.24 }, { 1.0, 0.294, 0.596, 0.0 }),
        },
        [3] = {
            bloom = radialGlowMesh(g, 0, 0, 38, 28, { 1.0, 0.169, 0.227, 0.26 }, { 1.0, 0.169, 0.227, 0.0 }),
        },
        [4] = {
            bloom = radialGlowMesh(g, 0, 0, 34, 24, { 0.82, 0.34, 1.0, 0.24 }, { 0.82, 0.34, 1.0, 0.0 }),
        },
    }
    return hullMeshes
end

local BOLT_JAW_RIGHT_RAIL = { 4.4, -23.5, 7.4, -19.8, 8.4, 6.0, 4.4, 9.0 }
local BOLT_JAW_LEFT_RAIL = { -4.4, -23.5, -4.4, 9.0, -8.4, 6.0, -7.4, -19.8 }
local BOLT_JAW_RIGHT_TEETH = {
    { 4.6, -22.2, 4.6, -18.0, 2.6, -19.0, 2.6, -21.2 },
    { 4.6, -15.6, 4.6, -11.4, 2.4, -12.4, 2.4, -14.6 },
    { 4.6, -9.0, 4.6, -4.8, 2.4, -5.8, 2.4, -8.0 },
    { 4.6, -2.4, 4.6, 1.8, 2.4, 0.8, 2.4, -1.4 },
}
local BOLT_JAW_LEFT_TEETH = {
    { -4.6, -22.2, -2.6, -21.2, -2.6, -19.0, -4.6, -18.0 },
    { -4.6, -15.6, -2.4, -14.6, -2.4, -12.4, -4.6, -11.4 },
    { -4.6, -9.0, -2.4, -8.0, -2.4, -5.8, -4.6, -4.8 },
    { -4.6, -2.4, -2.4, -1.4, -2.4, 0.8, -4.6, 1.8 },
}
local BOLT_JAW_RIGHT_OUTLINE = {
    4.4, -23.5, 7.4, -19.8, 8.4, 6.0, 4.4, 9.0,
    4.4, 1.8, 2.4, 0.8, 2.4, -1.4, 4.4, -2.4,
    4.4, -4.8, 2.4, -5.8, 2.4, -8.0, 4.4, -9.0,
    4.4, -11.4, 2.4, -12.4, 2.4, -14.6, 4.4, -15.6,
    4.4, -18.0, 2.6, -19.0, 2.6, -21.2, 4.4, -22.2,
}
local BOLT_JAW_LEFT_OUTLINE = {
    -4.4, -23.5, -4.4, -22.2, -2.6, -21.2, -2.6, -19.0,
    -4.4, -18.0, -4.4, -15.6, -2.4, -14.6, -2.4, -12.4,
    -4.4, -11.4, -4.4, -9.0, -2.4, -8.0, -2.4, -5.8,
    -4.4, -4.8, -4.4, -2.4, -2.4, -1.4, -2.4, 0.8,
    -4.4, 1.8, -4.4, 9.0, -8.4, 6.0, -7.4, -19.8,
}
local BOLT_TAIL_RIGHT = { 9.6, 3.8, 19.0, 15.6, 14.0, 22.0, 7.0, 17.8, 5.2, 10.6 }
local BOLT_TAIL_LEFT = { -9.6, 3.8, -5.2, 10.6, -7.0, 17.8, -14.0, 22.0, -19.0, 15.6 }
local BOLT_BRIDGE = { -2.8, 11.0, 2.8, 11.0, 4.6, 19.6, -4.6, 19.6 }

local function drawBoltthrowerPlates(g, mode)
    if mode == "fill" then
        g.polygon("fill", BOLT_JAW_LEFT_RAIL)
        for _, tooth in ipairs(BOLT_JAW_LEFT_TEETH) do
            g.polygon("fill", tooth)
        end
        g.polygon("fill", BOLT_JAW_RIGHT_RAIL)
        for _, tooth in ipairs(BOLT_JAW_RIGHT_TEETH) do
            g.polygon("fill", tooth)
        end
    else
        g.polygon("line", BOLT_JAW_LEFT_OUTLINE)
        g.polygon("line", BOLT_JAW_RIGHT_OUTLINE)
    end
    g.polygon(mode, BOLT_TAIL_LEFT)
    g.polygon(mode, BOLT_TAIL_RIGHT)
    g.polygon(mode, BOLT_BRIDGE)
end

local OBTUSE_CORE_OUTLINE = {
    0, -7.4, 9.2, -0.6, 8.4, 4.2, 3.8, 9.0,
    0, 6.6, -3.8, 9.0, -8.4, 4.2, -9.2, -0.6,
}
local OBTUSE_CORE_FILLS = {
    { 0, -7.4, 9.2, -0.6, 8.4, 4.2, 6.1, 6.6, -6.1, 6.6, -8.4, 4.2, -9.2, -0.6 },
    { 0, 6.6, 6.1, 6.6, 3.8, 9.0 },
    { -6.1, 6.6, 0, 6.6, -3.8, 9.0 },
}
local OBTUSE_COWL_RIGHT_OUTLINE = { 1.5, -12.5, 7.2, -10.8, 33.5, 4.8, 24.2, 9.6, 11.8, 5.8, 11.4, -1.0, 1.5, -9.4 }
local OBTUSE_COWL_RIGHT_FILLS = {
    { 1.5, -12.5, 7.2, -10.8, 20.35, -3.0, 11.4, -1.0, 1.5, -9.4 },
    { 20.35, -3.0, 33.5, 4.8, 24.2, 9.6, 11.8, 5.8, 11.4, -1.0 },
}
local OBTUSE_COWL_LEFT_OUTLINE = { -1.5, -12.5, -1.5, -9.4, -11.4, -1.0, -11.8, 5.8, -24.2, 9.6, -33.5, 4.8, -7.2, -10.8 }
local OBTUSE_COWL_LEFT_FILLS = {
    { -1.5, -12.5, -1.5, -9.4, -11.4, -1.0, -20.35, -3.0, -7.2, -10.8 },
    { -20.35, -3.0, -11.4, -1.0, -11.8, 5.8, -24.2, 9.6, -33.5, 4.8 },
}

local function drawObtuseSpectrePlates(g, mode)
    if mode == "fill" then
        for _, part in ipairs(OBTUSE_CORE_FILLS) do
            g.polygon("fill", part)
        end
        for _, part in ipairs(OBTUSE_COWL_LEFT_FILLS) do
            g.polygon("fill", part)
        end
        for _, part in ipairs(OBTUSE_COWL_RIGHT_FILLS) do
            g.polygon("fill", part)
        end
    else
        g.polygon("line", OBTUSE_CORE_OUTLINE)
        g.polygon("line", OBTUSE_COWL_LEFT_OUTLINE)
        g.polygon("line", OBTUSE_COWL_RIGHT_OUTLINE)
    end
end

-- Nova Drift enemy hull renderer (SPEAR, BOLTTHROWER, CRIMSON SPECTRE).
-- Drawn in local space centered at (0, 0), nose pointing up (-Y).
function Enemies.drawHull(kind, aimed, time, opts)
    local g = love.graphics
    local t = time or 0
    local pulse = 0.86 + 0.14 * math.sin(t * 7.2)
    local thrust = opts and opts.thrust or 0
    local flicker = 1 + math.sin(t * 48) * 0.14
    local meshes = getHullMeshes(g)

    if kind == 1 then
        -- WEDGE: SPEAR (Nova Drift flat-gradient concave spearhead + rear notch core orb)
        local s = spearScale
        local bloomPulse = aimed and 1.15 or (0.85 + 0.15 * pulse)
        if meshes then
            g.setColor(1, 1, 1, bloomPulse)
            g.draw(meshes[1].bloom)
        else
            g.setColor(1, 0.420, 0.290, 0.14 * bloomPulse)
            g.circle("fill", 0, -0.5, 19)
        end

        if thrust > 0.05 then
            local len = (9 + 11 * thrust) * flicker
            if meshes then
                g.setColor(1, 1, 1, thrust)
                g.draw(meshes[1].trailUnit, -33 * s, 34 * s, 0, 3 * s, len)
                g.draw(meshes[1].trailUnit, 33 * s, 34 * s, 0, 3 * s, len)
                g.draw(meshes[1].plumeUnit, 0, 28 * s, 0, 7 * s, len)
            else
                g.setColor(1, 0.471, 0.278, 0.65 * thrust)
                g.rectangle("fill", -34.5 * s, 34 * s, 3 * s, len * 0.7)
                g.rectangle("fill", 31.5 * s, 34 * s, 3 * s, len * 0.7)
                g.setColor(1, 0.431, 0.251, 0.72 * thrust)
                g.polygon("fill", -7 * s, 28 * s, 0, 28 * s + len, 7 * s, 28 * s)
                g.setColor(1, 0.969, 0.839, 0.92 * thrust)
                g.polygon("fill", -3 * s, 28 * s, 0, 28 * s + len * 0.5, 3 * s, 28 * s)
            end
        end

        if meshes then
            g.setColor(1, aimed and 1.15 or 1, aimed and 1.15 or 1, 1)
            g.draw(meshes[1].backing)
            g.setColor(1, 1, 1, 1)
            g.draw(meshes[1].body)
            g.setColor(1, 1, 1, aimed and 1 or (0.75 + 0.25 * pulse))
            g.draw(meshes[1].orbHalo)
            g.setColor(1, 1, 1, 1)
            g.draw(meshes[1].orb)
        else
            g.setColor(0.729, 0.176, 0.275, 0.88)
            g.polygon("fill", 0, -73 * s, 37 * s, 39 * s, 15 * s, 29 * s, 0, 14 * s, -15 * s, 29 * s, -37 * s, 39 * s)
            g.setColor(1, 0.86, 0.76, 1)
            g.polygon("fill", 0, -68 * s, 18 * s, 12 * s, -18 * s, 12 * s)
            g.polygon("fill", -18 * s, 12 * s, -33.5 * s, 36 * s, -15 * s, 26.5 * s, 0, 11.5 * s)
            g.polygon("fill", 18 * s, 12 * s, 33.5 * s, 36 * s, 15 * s, 26.5 * s, 0, 11.5 * s)
            g.setColor(1, 0.439, 0.302, 0.55)
            g.circle("fill", 0, 31 * s, 7.5 * s)
            g.setColor(1, 0.992, 0.961, 1)
            g.circle("fill", 0, 31 * s, 5.0 * s)
        end

    elseif kind == 2 then
        -- EQUILATERAL: BOLTTHROWER (serrated orchid-pink pincer-jaws + swept tail stabilizers)
        g.push("all")

        if thrust > 0.05 then
            local len = (8 + 6 * thrust) * flicker
            for _, side in ipairs({ -1, 1 }) do
                local nx = side * 4.8
                g.setColor(1.0, 0.294, 0.596, 0.72 * thrust)
                g.polygon("fill", nx - 2.6, 18.5, nx, 18.5 + len, nx + 2.6, 18.5)
                g.setColor(1.0, 0.90, 0.98, 0.92 * thrust)
                g.polygon("fill", nx - 1.1, 18.5, nx, 18.5 + len * 0.55, nx + 1.1, 18.5)
            end
        end

        -- 1. Soft additive outer magenta-pink bloom (#ff4b98).
        local bloomPulse = aimed and 1.18 or (0.88 + 0.12 * pulse)
        if meshes and meshes[2] and meshes[2].bloom then
            g.setColor(1, 1, 1, bloomPulse)
            g.draw(meshes[2].bloom)
        else
            g.setColor(1.0, 0.294, 0.596, 0.18 * bloomPulse)
            g.circle("fill", 0, -2, 26)
        end

        g.setBlendMode("add")
        g.setLineJoin("bevel")
        local br, bg, bb = 1.0, aimed and 0.42 or 0.294, aimed and 0.52 or 0.596
        for _, layer in ipairs({
            { width = 7.5, alpha = 0.08 },
            { width = 4.2, alpha = 0.16 },
            { width = 2.0, alpha = 0.28 },
        }) do
            g.setColor(br, bg, bb, layer.alpha * bloomPulse)
            g.setLineWidth(layer.width)
            drawBoltthrowerPlates(g, "line")
        end

        -- Subtle pulsing laser charge filament down the open serrated jaw channel.
        g.setLineWidth(1.4)
        g.setColor(1.0, 0.65, 0.92, (aimed and 0.55 or 0.32) * pulse)
        g.line(0, -19, 0, 3)
        g.setBlendMode("alpha")

        -- 2. Luminous pastel orchid-pink / rose solid plates.
        g.setColor(0.961, 0.839, 1.0, 1)
        g.polygon("fill", BOLT_JAW_LEFT_RAIL)
        for _, tooth in ipairs(BOLT_JAW_LEFT_TEETH) do
            g.polygon("fill", tooth)
        end
        g.polygon("fill", BOLT_JAW_RIGHT_RAIL)
        for _, tooth in ipairs(BOLT_JAW_RIGHT_TEETH) do
            g.polygon("fill", tooth)
        end

        g.setColor(1.0, 0.863, 0.961, 1)
        g.polygon("fill", BOLT_TAIL_LEFT)
        g.polygon("fill", BOLT_TAIL_RIGHT)
        g.polygon("fill", BOLT_BRIDGE)

        -- 3. Crisp anti-aliased edge highlight.
        g.setLineWidth(0.75)
        g.setColor(1.0, 0.96, 1.0, aimed and 0.95 or 0.78)
        drawBoltthrowerPlates(g, "line")

        g.pop()

    elseif kind == 3 then
        -- OBTUSE: RAZOR SPECTRE (flat sleek crimson Spectre Lance in Nova Drift tone)
        g.push("all")

        if thrust > 0.05 then
            local len = (9 + 6 * thrust) * flicker
            for _, spec in ipairs({ { -14.0, 6.8, 0.72 }, { 0, 7.8, 1.0 }, { 14.0, 6.8, 0.72 } }) do
                local nx, ny, s = spec[1], spec[2], spec[3]
                g.setColor(1.0, 0.24, 0.26, 0.74 * s * thrust)
                g.polygon("fill", nx - 3.4 * s, ny, nx, ny + len * s, nx + 3.4 * s, ny)
                g.setColor(1.0, 0.90, 0.88, 0.92 * s * thrust)
                g.polygon("fill", nx - 1.4 * s, ny, nx, ny + len * 0.55 * s, nx + 1.4 * s, ny)
            end
        end

        -- 1. Soft additive crimson-red outer bloom (#ff2b3a).
        local bloomPulse = aimed and 1.18 or (0.88 + 0.12 * pulse)
        if meshes and meshes[3] and meshes[3].bloom then
            g.setColor(1, 1, 1, bloomPulse)
            g.draw(meshes[3].bloom)
        else
            g.setColor(1.0, 0.169, 0.227, 0.20 * bloomPulse)
            g.circle("fill", 0, 0, 32)
        end

        g.setBlendMode("add")
        g.setLineJoin("bevel")
        local br, bg, bb = 1.0, aimed and 0.30 or 0.169, aimed and 0.26 or 0.227
        for _, layer in ipairs({
            { width = 8.5, alpha = 0.09 },
            { width = 4.8, alpha = 0.18 },
            { width = 2.2, alpha = 0.32 },
        }) do
            g.setColor(br, bg, bb, layer.alpha * bloomPulse)
            g.setLineWidth(layer.width)
            drawObtuseSpectrePlates(g, "line")
        end

        g.push()
        g.scale(1.04)
        g.setColor(br, bg, bb, 0.06 * bloomPulse)
        drawObtuseSpectrePlates(g, "fill")
        g.pop()
        g.setBlendMode("alpha")

        -- 2. Luminous red-tone solid plates: wide cowls (#ff9c98) + faceted center core (#ffcdc9).
        g.setColor(1.0, 0.612, 0.596, 1)
        for _, part in ipairs(OBTUSE_COWL_LEFT_FILLS) do
            g.polygon("fill", part)
        end
        for _, part in ipairs(OBTUSE_COWL_RIGHT_FILLS) do
            g.polygon("fill", part)
        end

        g.setColor(1.0, 0.804, 0.788, 1)
        for _, part in ipairs(OBTUSE_CORE_FILLS) do
            g.polygon("fill", part)
        end

        -- 3. Crisp anti-aliased edge highlight.
        g.setLineWidth(0.8)
        g.setColor(1.0, 0.910, 0.902, aimed and 0.96 or 0.84)
        drawObtuseSpectrePlates(g, "line")

        g.pop()
    else
        -- SPINNER: VIOLET GYRE (dark amethyst octagon + 4 rotating crimson-violet diamond petals + bright core)
        local bloomPulse = 0.86 + 0.14 * pulse
        if meshes and meshes[4] then
            g.setColor(1, 1, 1, bloomPulse)
            g.draw(meshes[4].bloom)
        else
            g.setColor(0.82, 0.34, 1.0, 0.16 * bloomPulse)
            g.circle("fill", 0, 0, 28)
        end

        g.push("all")
        g.setLineJoin("bevel")
        local spin = t * 1.6
        g.rotate(spin)

        g.setBlendMode("add")
        for _, layer in ipairs({
            { width = 6.5, alpha = 0.10 },
            { width = 3.2, alpha = 0.22 },
        }) do
            g.setColor(0.86, 0.34, 1.0, layer.alpha * bloomPulse)
            g.setLineWidth(layer.width)
            for petal = 0, 3 do
                g.push()
                g.rotate(petal * math.pi * 0.5)
                g.polygon("line", 0, -22, 6.2, -9.5, 0, -5.2, -6.2, -9.5)
                g.pop()
            end
        end
        g.setBlendMode("alpha")

        -- Dark amethyst octagonal core chassis
        g.setColor(0.20, 0.08, 0.30, 1)
        g.polygon("fill", 0, -13, 9.2, -9.2, 13, 0, 9.2, 9.2, 0, 13, -9.2, 9.2, -13, 0, -9.2, -9.2)
        g.setLineWidth(1.0)
        g.setColor(0.92, 0.56, 1.0, 0.9)
        g.polygon("line", 0, -13, 9.2, -9.2, 13, 0, 9.2, 9.2, 0, 13, -9.2, 9.2, -13, 0, -9.2, -9.2)

        -- 4 crimson-violet petals
        for petal = 0, 3 do
            g.push()
            g.rotate(petal * math.pi * 0.5)
            g.setColor(0.86, 0.32, 0.92, 1)
            g.polygon("fill", 0, -22, 6.2, -9.5, 0, -5.2, -6.2, -9.5)
            g.setLineWidth(0.9)
            g.setColor(1.0, 0.84, 0.98, 0.92)
            g.polygon("line", 0, -22, 6.2, -9.5, 0, -5.2, -6.2, -9.5)
            g.pop()
        end

        -- Inner coral-magenta emitter ring and white-lavender core
        g.setLineWidth(1.4)
        g.setColor(1.0, 0.44, 0.86, 0.92 * pulse)
        g.circle("line", 0, 0, 7.2)
        g.setColor(0.98, 0.92, 1.0, 1)
        g.circle("fill", 0, 0, 3.6)

        g.pop()
    end
end

local function chargeNoise(idx, tick)
    local v = math.sin(idx * 12.9898 + tick * 78.233) * 43758.5453
    return (v - math.floor(v)) * 2 - 1
end

local function drawBoltthrowerLaserCharge(g, tel, time, seedOffset)
    local isLock = tel.kind == "laser_lock"
    local p = math.max(0, math.min(1, tel.progress or 0))
    local intensity = isLock and (0.82 + 0.18 * p) or (0.30 + 0.50 * p)
    local rate = isLock and 38 or 24
    local tick = math.floor((time or 0) * rate) + (seedOffset or 0) * 13

    g.push("all")
    g.setBlendMode("add")
    g.setLineJoin("bevel")

    -- 1. Central core buildup inside Boltthrower's serrated jaw channel (0, -7).
    local coreY = -7
    g.setColor(1.0, 0.26, 0.62, 0.30 * intensity)
    g.circle("fill", 0, coreY, 6.0 + 6.0 * intensity)
    g.setColor(1.0, 0.58, 0.86, 0.78 * intensity)
    g.circle("fill", 0, coreY, 2.8 + 2.6 * intensity)
    local coreR = 1.4 + 1.6 * intensity + chargeNoise(1, tick) * 0.35
    g.setColor(1.0, 0.97, 1.0, 0.98)
    g.circle("fill", 0, coreY, math.max(1.0, coreR))

    -- 2. Crackling center rail bolt (6-segment jagged arc from y=5 to y=-22.5).
    local amp = 1.6 + 2.4 * intensity
    local railPts = { 0, 5 }
    for s = 1, 5 do
        local fy = 5 + (-27.5) * (s / 6)
        local fx = chargeNoise(10 + s, tick) * amp
        railPts[#railPts + 1] = fx
        railPts[#railPts + 1] = fy
    end
    railPts[#railPts + 1] = chargeNoise(19, tick) * 0.8
    railPts[#railPts + 1] = -22.5
    g.setLineWidth(3.2)
    g.setColor(1.0, 0.28, 0.64, 0.48 * intensity)
    g.line(railPts)
    g.setLineWidth(1.2)
    g.setColor(1.0, 0.96, 1.0, 0.95 * intensity)
    g.line(railPts)

    -- 3. Cross-jaw crackling sparks snapping from teeth into center channel.
    local jawYs = { -18, -12, -5, 1 }
    for idx, jy in ipairs(jawYs) do
        local side = ((idx + tick) % 2 == 0) and 1 or -1
        local startX = side * 3.8
        local midX = startX * 0.45 + chargeNoise(30 + idx, tick) * 1.4
        local midY = jy + chargeNoise(40 + idx, tick) * 1.8
        local endX = chargeNoise(50 + idx, tick) * 1.2
        local endY = coreY + (jy - coreY) * 0.35
        g.setLineWidth(2.0)
        g.setColor(1.0, 0.32, 0.68, 0.42 * intensity)
        g.line(startX, jy, midX, midY, endX, endY)
        g.setLineWidth(0.9)
        g.setColor(1.0, 0.95, 1.0, 0.88 * intensity)
        g.line(startX, jy, midX, midY, endX, endY)
    end

    if isLock then
        for a = 1, 2 do
            local side = a == 1 and -1 or 1
            local mx1 = side * (1.5 + math.abs(chargeNoise(60 + a, tick)) * 2.5)
            local mx2 = chargeNoise(70 + a, tick) * 3.4
            g.setLineWidth(2.4)
            g.setColor(1.0, 0.30, 0.68, 0.55)
            g.line(0, -18, mx1, -23.5, mx2, -29.0)
            g.setLineWidth(1.0)
            g.setColor(1.0, 0.98, 1.0, 0.95)
            g.line(0, -18, mx1, -23.5, mx2, -29.0)
        end
    end

    -- 4. Collapsing charge ring centered in the channel.
    local ringR = 14.0 - 10.0 * p
    g.setLineWidth(1.1)
    g.setColor(1.0, 0.72, 0.94, (0.35 + 0.55 * p))
    g.circle("line", 0, coreY, ringR)

    g.pop()
end

local function drawTelegraph(g, enemy, time)
    local tel = enemy.telegraph
    if not tel then return end
    local p = tel.progress or 0
    local t = time or 0
    if tel.kind == "laser_track" or tel.kind == "laser_lock" then
        local angle = tel.angle or (enemy.angle - math.pi / 2)
        local dx, dy = math.cos(angle), math.sin(angle)
        local muzzle = (enemy.radius or 24) * 0.72
        local sx, sy = enemy.x + dx * muzzle, enemy.y + dy * muzzle
        local charge = tel.kind == "laser_track"
            and clamp(p, 0, 1) * 0.65
            or (0.65 + clamp(p, 0, 1) * 0.35)
        local strength = charge ^ 1.25
        drawGradientAimLine(g, sx, sy, angle, 720,
            3.2 + 3.6 * charge, 1.0 + 0.75 * charge,
            { 1.0, 0.24, 0.62 },
            { 1.0, 0.54 + 0.42 * charge, 0.78 + 0.20 * charge },
            0.06 + 0.40 * strength,
            0.10 + 0.85 * strength)
    elseif tel.kind == "dive" then
        local dx, dy = tel.dirX or math.sin(enemy.angle), tel.dirY or -math.cos(enemy.angle)
        local offset = (enemy.radius or 16) + 2
        local sx, sy = enemy.x + dx * offset, enemy.y + dy * offset
        local intensity = 0.28 + 0.72 * clamp(p, 0, 1)
        drawGradientAimLine(g, sx, sy, math.atan2(dy, dx), 300,
            3.6, 1.25,
            { 1.0, 0.36, 0.20 }, { 1.0, 0.76, 0.48 },
            0.28 * intensity, 0.68 * intensity)
    elseif tel.kind == "salvo" then
        local aim = tel.angle or (enemy.angle - math.pi / 2)
        local dx, dy = math.cos(aim), math.sin(aim)
        local r = (enemy.radius or 16) + 12 - 7 * clamp(p, 0, 1)
        local alpha = 0.35 + 0.55 * clamp(p, 0, 1)
        g.setLineWidth(1.5)
        g.setColor(1.0, 0.74, 0.28, alpha)
        g.arc("line", "open", enemy.x, enemy.y, r, aim - math.rad(42), aim + math.rad(42))
        local tipR = r + 7
        g.setLineWidth(1.4)
        g.setColor(1.0, 0.90, 0.62, alpha)
        g.line(enemy.x + dx * (r - 2), enemy.y + dy * (r - 2),
            enemy.x + dx * tipR, enemy.y + dy * tipR)
    elseif tel.kind == "curtain" then
        local ringR = 26 - 16 * p
        g.setLineWidth(1.8)
        g.setColor(1.0, 0.80, 0.26, 0.55 + 0.35 * p)
        g.circle("line", enemy.x, enemy.y, ringR)
        local aim = tel.angle or (enemy.angle - math.pi / 2)
        g.setLineWidth(1.4)
        g.setColor(1.0, 0.78, 0.24, 0.28 + 0.32 * p)
        g.arc("line", "open", enemy.x, enemy.y, (enemy.radius or 28) + 14, aim - math.rad(36), aim + math.rad(36))
    elseif tel.kind == "spiral" then
        local baseA = (tel.angle or 0) + (time or 0) * 4.5
        local r1, r2 = (enemy.radius or 22) * 0.6, (enemy.radius or 22) + 16 - 6 * p
        g.setLineWidth(1.6)
        g.setColor(0.86, 0.42, 1.0, 0.48 + 0.42 * p)
        for arm = 0, 3 do
            local a = baseA + arm * (math.pi * 0.5)
            g.line(enemy.x + math.cos(a) * r1, enemy.y + math.sin(a) * r1,
                enemy.x + math.cos(a) * r2, enemy.y + math.sin(a) * r2)
        end
    elseif tel.kind == "ring" then
        local r = (enemy.radius or 22) + 18 - 10 * p
        g.setLineWidth(1.5)
        g.setColor(0.86, 0.42, 1.0, 0.45 + 0.45 * p)
        for seg = 0, 7 do
            local a0 = (time or 0) * 2.5 + seg * (tau / 8)
            g.arc("line", "open", enemy.x, enemy.y, r, a0, a0 + tau / 14)
        end
    end
end

function Enemies:draw(time)
    local g = love.graphics
    g.push("all")
    for _, burst in ipairs(self.deathBursts or {}) do
        local p = math.max(0, math.min(1, burst.age / burst.duration))
        local fade = 1 - p
        local radius = 6 + burst.maxRadius * (1 - fade * fade)
        local c = burst.color
        g.setColor(c[1], c[2], c[3], 0.28 * fade)
        g.circle("fill", burst.x, burst.y, radius * 0.72)
        g.setColor(1, 0.96, 0.86, 0.85 * fade * fade)
        g.circle("fill", burst.x, burst.y, math.max(2, burst.maxRadius * 0.28 * fade))
        g.setLineWidth(2.4 * fade + 0.6)
        g.setColor(c[1], c[2], c[3], 0.92 * fade)
        g.circle("line", burst.x, burst.y, radius)
    end
    for _, pt in ipairs(self.deathParticles or {}) do
        local p = math.max(0, math.min(1, pt.age / pt.lifetime))
        local alpha = 1 - p * p
        local s = pt.size * (1 - 0.45 * p)
        if pt.shape == "shard" then
            g.push()
            g.translate(pt.x, pt.y)
            g.rotate(pt.angle)
            g.setColor(pt.r, pt.g, pt.b, 0.92 * alpha)
            g.polygon("fill", -s, -s * 0.55, s * 1.15, 0, -s * 0.45, s * 0.85)
            g.setColor(1, 0.95, 0.84, 0.65 * alpha)
            g.setLineWidth(0.8)
            g.polygon("line", -s, -s * 0.55, s * 1.15, 0, -s * 0.45, s * 0.85)
            g.pop()
        else
            local spd = math.sqrt(pt.vx * pt.vx + pt.vy * pt.vy)
            local tail = math.min(14, 3 + spd * 0.045)
            local dx, dy = spd > 1e-4 and pt.vx / spd or 1, spd > 1e-4 and pt.vy / spd or 0
            g.setLineWidth(math.max(1.1, s * 0.75))
            g.setColor(pt.r, pt.g, pt.b, 0.95 * alpha)
            g.line(pt.x, pt.y, pt.x - dx * tail, pt.y - dy * tail)
            g.setColor(1, 0.97, 0.88, 0.9 * alpha)
            g.circle("fill", pt.x, pt.y, math.max(1, s * 0.42))
        end
    end
    if self.bosses then
        self.bosses:draw(time)
    end
    for _, enemy in ipairs(self.items) do
        if not Enemies.isIntangible(enemy) then
            drawTelegraph(g, enemy, time)
        end
    end
    for idx, enemy in ipairs(self.items) do
        if enemy.phase == "warping" then
            local dur = enemy.warpDuration or Enemies.warpDuration
            local p = clamp(1 - (enemy.phaseRemaining or 0) / math.max(1e-4, dur), 0, 1)
            local palette = deathPalettes[enemy.kind] or deathPalettes[1]
            local c = palette[1]
            local ringR = 58 - (58 - (enemy.radius or 20)) * p
            g.setLineWidth(1.6 + 1.4 * p)
            g.setColor(c[1], c[2], c[3], 0.35 + 0.55 * p)
            for seg = 0, 3 do
                local a0 = (time or 0) * 3.8 + seg * (math.pi * 0.5)
                g.arc("line", "open", enemy.x, enemy.y, ringR, a0, a0 + math.pi * 0.34)
            end
            local dR = ringR * 0.72
            g.push()
            g.translate(enemy.x, enemy.y)
            g.rotate(-(time or 0) * 2.4)
            g.setLineWidth(1.1)
            g.setColor(1, 0.92, 0.96, 0.30 + 0.55 * p)
            g.polygon("line", 0, -dR, dR, 0, 0, dR, -dR, 0)
            g.pop()

            local def = Enemies.types[enemy.kind]
            if def and def.vertices then
                local sc = 0.45 + 0.55 * p
                g.push()
                g.translate(enemy.x, enemy.y)
                g.rotate(enemy.angle)
                g.scale(sc, sc)
                g.setColor(c[1], c[2], c[3], 0.14 + 0.28 * p)
                g.polygon("fill", def.vertices)
                g.setLineWidth(1.3)
                g.setColor(1, 0.95, 0.92, 0.38 + 0.55 * p)
                g.polygon("line", def.vertices)
                g.pop()
            end
            if p > 0.70 then
                local flash = (p - 0.70) / 0.30
                g.setColor(1, 0.96, 0.92, 0.75 * flash)
                g.circle("fill", enemy.x, enemy.y, 4 + 10 * flash)
            end
        elseif enemy.phase == "edge_warning" then
            local view = self.view
            local ix = clamp(enemy.x, view.left + 22, view.right - 22)
            local iy = clamp(enemy.y, view.top + 22, view.bottom - 22)
            local dx, dy = math.sin(enemy.angle), -math.cos(enemy.angle)
            local px, py = -dy, dx
            local dur = enemy.edgeWarningDuration or Enemies.edgeWarningDuration
            local p = clamp(1 - (enemy.phaseRemaining or 0) / math.max(1e-4, dur), 0, 1)
            local pulse = 0.55 + 0.45 * math.sin((time or 0) * 24)
            g.setLineWidth(1.3)
            g.setColor(1.0, 0.34, 0.24, (0.30 + 0.30 * p) * pulse)
            for d = 14, 74, 20 do
                g.line(ix + dx * d, iy + dy * d, ix + dx * (d + 11), iy + dy * (d + 11))
            end
            local tipX, tipY = ix + dx * 10, iy + dy * 10
            g.setLineWidth(2.2)
            g.setColor(1.0, 0.48, 0.28, (0.65 + 0.35 * p) * pulse)
            g.line(tipX - dx * 12 + px * 9, tipY - dy * 12 + py * 9, tipX, tipY, tipX - dx * 12 - px * 9, tipY - dy * 12 - py * 9)
            local backX, backY = ix - dx * 2, iy - dy * 2
            g.setLineWidth(1.5)
            g.setColor(1.0, 0.85, 0.55, 0.70 * pulse)
            g.line(backX - dx * 8 + px * 6, backY - dy * 8 + py * 6, backX, backY, backX - dx * 8 - px * 6, backY - dy * 8 - py * 6)
        else
            local thrust = 0
            if enemy.diving then
                thrust = 1.45
            elseif enemy.accelerating then
                thrust = 1
            elseif enemy.speed then
                local spd = enemy:speed()
                if spd > 18 then thrust = math.min(0.6, spd / math.max(1, enemy.maxSpeed or 200)) end
            end
            g.push()
            g.translate(enemy.x, enemy.y)
            g.rotate(enemy.angle)
            Enemies.drawHull(enemy.kind, enemy.aimed, time, { thrust = thrust })
            if enemy.kind == 2 and enemy.telegraph
                and (enemy.telegraph.kind == "laser_track" or enemy.telegraph.kind == "laser_lock") then
                drawBoltthrowerLaserCharge(g, enemy.telegraph, time, idx)
            end
            if (enemy.hitFlash or 0) > 0 then
                local flashAlpha = math.min(1, enemy.hitFlash / 0.09)
                local r = (enemy.radius or 20) * 1.15
                g.setColor(1, 0.96, 0.88, 0.42 * flashAlpha)
                g.circle("fill", 0, 0, r * 0.85)
                g.setLineWidth(2.0)
                g.setColor(1, 1, 1, 0.85 * flashAlpha)
                g.circle("line", 0, 0, r)
            end
            if (enemy.empTimer or 0) > 0 then
                local er = (enemy.radius or 20) + 5
                local pulse = 0.55 + 0.45 * math.sin((time or 0) * 32 + idx * 1.7)
                g.setBlendMode("add")
                g.setLineWidth(1.5)
                g.setColor(0.32, 0.90, 1.0, 0.72 * pulse)
                g.circle("line", 0, 0, er)
                for arc = 0, 2 do
                    local a0 = (time or 0) * 7.5 + arc * (tau / 3) + idx
                    g.setLineWidth(1.8)
                    g.setColor(0.65, 0.96, 1.0, 0.85 * pulse)
                    g.arc("line", "open", 0, 0, er + 3, a0, a0 + 0.7)
                end
                g.setBlendMode("alpha")
            end
            g.pop()
            if enemy.hp and enemy.maxHp and enemy.hp > 0 and enemy.hp < enemy.maxHp then
                local ratio = math.max(0, math.min(1, enemy.hp / enemy.maxHp))
                local bw = enemy.kind == 3 and 44 or ((enemy.kind == 2 or enemy.kind == 4) and 32 or 24)
                local bh = 3.5
                local bx = enemy.x - bw * 0.5
                local by = enemy.y - (enemy.radius or 20) - 10
                g.setColor(0.03, 0.04, 0.08, 0.82)
                g.rectangle("fill", bx - 1, by - 1, bw + 2, bh + 2, 1.5, 1.5)
                if enemy.kind == 4 then
                    g.setColor(0.84, 0.34 + 0.30 * ratio, 1.0, 0.95)
                else
                    local fillG = enemy.kind == 3 and (0.45 + 0.35 * ratio) or (0.24 + 0.36 * ratio)
                    local fillB = enemy.kind == 3 and 0.20 or 0.28
                    g.setColor(1.0, fillG, fillB, 0.95)
                end
                g.rectangle("fill", bx, by, math.max(2, bw * ratio), bh, 1, 1)
                g.setColor(1, 1, 1, 0.25)
                g.setLineWidth(0.7)
                g.rectangle("line", bx - 1, by - 1, bw + 2, bh + 2, 1.5, 1.5)
            end
        end
    end
    g.pop()
    self.fire:draw()
end

end
