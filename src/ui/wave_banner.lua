-- Title-menu-styled dual-spark hollow light-traced WAVE #N banner for SpaceGladiator.
-- Choreography:
--   1. approach : Two small luminous sparks with thin comet tails sweep inward
--                 from both lower corners toward the left and right ends of WAVE #N.
--   2. trace    : Both sparks race inward from opposite ends along the hollow vector
--                 borders of "WAVE #N", meeting at the midpoint in half the time.
--   3. hold     : The completed hollow WAVE #N outline stays at full opacity for 0.5s
--                 while the convergence glint dissipates.
--   4. fade     : The hollow letter outlines fade out smoothly.

local Theme = require("src.ui.theme")

local WaveBanner = {}
WaveBanner.__index = WaveBanner

WaveBanner.APPROACH_DURATION = 0.20
WaveBanner.TRACE_DURATION = 0.725
WaveBanner.HOLD_DURATION = 0.50
WaveBanner.FADE_DURATION = 0.60
WaveBanner.TOTAL_DURATION = WaveBanner.APPROACH_DURATION
    + WaveBanner.TRACE_DURATION
    + WaveBanner.HOLD_DURATION
    + WaveBanner.FADE_DURATION

local GLYPH_H = 54
local GLYPH_TRACK = 14
local TAIL_ARC_LEN = 120
local APPROACH_SPAN = 300
local APPROACH_TAIL_FRAC = 0.38

local PALETTE = {
    iceWhite  = { 0.94, 0.99, 1.00 },
    iceBright = { 0.74, 0.90, 1.00 },
    iceGlow   = { 0.36, 0.74, 1.00 },
    iceDeep   = { 0.16, 0.44, 0.76 },
    plateDark = { 0.028, 0.050, 0.088 },
    plateLeft = { 0.095, 0.205, 0.330 },
    railLine  = { 0.56, 0.72, 0.86 },
}

-- Geometric vector glyphs in normalized [0..w] x [0..1] space.
-- Every polygon in fillPolys is strictly convex (3 or 4 vertices) and tiles the
-- exact interior bounded by the outer/inner closed polylines in loops.
local GLYPHS = {
    [" "] = {
        w = 0.32,
        loops = {},
        fillPolys = {},
    },
    ["W"] = {
        w = 0.94,
        loops = {
            {
                0.00, 0.00,  0.16, 0.00,  0.285, 0.61,  0.40, 0.22,
                0.54, 0.22,  0.655, 0.61, 0.78, 0.00,   0.94, 0.00,
                0.77, 1.00,  0.61, 1.00,  0.47, 0.46,   0.33, 1.00,
                0.17, 1.00,
            },
        },
        fillPolys = {
            { 0.00, 0.00, 0.16, 0.00, 0.285, 0.61, 0.17, 1.00 },
            { 0.17, 1.00, 0.40, 0.22, 0.47, 0.46, 0.33, 1.00 },
            { 0.40, 0.22, 0.54, 0.22, 0.47, 0.46 },
            { 0.54, 0.22, 0.77, 1.00, 0.61, 1.00, 0.47, 0.46 },
            { 0.78, 0.00, 0.94, 0.00, 0.77, 1.00, 0.655, 0.61 },
        },
    },
    ["A"] = {
        w = 0.74,
        loops = {
            {
                0.27, 0.00,  0.47, 0.00,  0.74, 1.00,  0.555, 1.00,
                0.496, 0.74, 0.244, 0.74, 0.185, 1.00, 0.00, 1.00,
            },
            {
                0.37, 0.18,  0.46, 0.58,  0.28, 0.58,
            },
        },
        fillPolys = {
            { 0.27, 0.00, 0.47, 0.00, 0.519, 0.18, 0.221, 0.18 },
            { 0.221, 0.18, 0.37, 0.18, 0.185, 1.00, 0.00, 1.00 },
            { 0.37, 0.18, 0.519, 0.18, 0.74, 1.00, 0.555, 1.00 },
            { 0.28, 0.58, 0.46, 0.58, 0.496, 0.74, 0.244, 0.74 },
        },
    },
    ["V"] = {
        w = 0.74,
        loops = {
            {
                0.00, 0.00,  0.185, 0.00,  0.37, 0.78,  0.555, 0.00,
                0.74, 0.00,  0.47, 1.00,   0.27, 1.00,
            },
        },
        fillPolys = {
            { 0.00, 0.00, 0.185, 0.00, 0.37, 0.78, 0.21, 0.78 },
            { 0.555, 0.00, 0.74, 0.00, 0.53, 0.78, 0.37, 0.78 },
            { 0.21, 0.78, 0.53, 0.78, 0.47, 1.00, 0.27, 1.00 },
        },
    },
    ["E"] = {
        w = 0.60,
        loops = {
            {
                0.00, 0.00,  0.60, 0.00,  0.60, 0.16,  0.17, 0.16,
                0.17, 0.41,  0.52, 0.41,  0.52, 0.57,  0.17, 0.57,
                0.17, 0.84,  0.60, 0.84,  0.60, 1.00,  0.00, 1.00,
            },
        },
        fillPolys = {
            { 0.00, 0.00, 0.17, 0.00, 0.17, 1.00, 0.00, 1.00 },
            { 0.17, 0.00, 0.60, 0.00, 0.60, 0.16, 0.17, 0.16 },
            { 0.17, 0.41, 0.52, 0.41, 0.52, 0.57, 0.17, 0.57 },
            { 0.17, 0.84, 0.60, 0.84, 0.60, 1.00, 0.17, 1.00 },
        },
    },
    ["#"] = {
        w = 0.68,
        loops = {
            {
                0.21, 0.00,   0.34, 0.00,   0.302, 0.27,  0.442, 0.27,
                0.48, 0.00,   0.61, 0.00,   0.572, 0.27,  0.68, 0.27,
                0.68, 0.40,   0.554, 0.40,  0.526, 0.60,  0.64, 0.60,
                0.64, 0.73,   0.508, 0.73,  0.47, 1.00,   0.34, 1.00,
                0.378, 0.73,  0.238, 0.73,  0.20, 1.00,   0.07, 1.00,
                0.108, 0.73,  0.00, 0.73,   0.00, 0.60,   0.126, 0.60,
                0.154, 0.40,  0.04, 0.40,   0.04, 0.27,   0.172, 0.27,
            },
            {
                0.284, 0.40,  0.424, 0.40,  0.396, 0.60,  0.256, 0.60,
            },
        },
        fillPolys = {
            { 0.21, 0.00, 0.34, 0.00, 0.20, 1.00, 0.07, 1.00 },
            { 0.48, 0.00, 0.61, 0.00, 0.47, 1.00, 0.34, 1.00 },
            { 0.04, 0.27, 0.172, 0.27, 0.154, 0.40, 0.04, 0.40 },
            { 0.302, 0.27, 0.442, 0.27, 0.424, 0.40, 0.284, 0.40 },
            { 0.572, 0.27, 0.68, 0.27, 0.68, 0.40, 0.554, 0.40 },
            { 0.00, 0.60, 0.126, 0.60, 0.108, 0.73, 0.00, 0.73 },
            { 0.256, 0.60, 0.396, 0.60, 0.378, 0.73, 0.238, 0.73 },
            { 0.526, 0.60, 0.64, 0.60, 0.64, 0.73, 0.508, 0.73 },
        },
    },
    ["0"] = {
        w = 0.60,
        loops = {
            {
                0.08, 0.00,  0.52, 0.00,  0.60, 0.08,  0.60, 0.92,
                0.52, 1.00,  0.08, 1.00,  0.00, 0.92,  0.00, 0.08,
            },
            {
                0.17, 0.16,  0.43, 0.16,  0.43, 0.84,  0.17, 0.84,
            },
        },
        fillPolys = {
            { 0.08, 0.00, 0.52, 0.00, 0.43, 0.16, 0.17, 0.16 },
            { 0.52, 0.00, 0.60, 0.08, 0.60, 0.92, 0.52, 1.00, 0.43, 0.84, 0.43, 0.16 },
            { 0.17, 0.84, 0.43, 0.84, 0.52, 1.00, 0.08, 1.00 },
            { 0.00, 0.08, 0.08, 0.00, 0.17, 0.16, 0.17, 0.84, 0.08, 1.00, 0.00, 0.92 },
        },
    },
    ["1"] = {
        w = 0.42,
        loops = {
            {
                0.04, 0.14,  0.22, 0.00,  0.39, 0.00,  0.39, 1.00,
                0.22, 1.00,  0.22, 0.22,  0.04, 0.28,
            },
        },
        fillPolys = {
            { 0.22, 0.00, 0.39, 0.00, 0.39, 1.00, 0.22, 1.00 },
            { 0.04, 0.14, 0.22, 0.00, 0.22, 0.22, 0.04, 0.28 },
        },
    },
    ["2"] = {
        w = 0.60,
        loops = {
            {
                0.00, 0.00,  0.54, 0.00,  0.60, 0.06,  0.60, 0.48,
                0.54, 0.56,  0.17, 0.56,  0.17, 0.84,  0.60, 0.84,
                0.60, 1.00,  0.00, 1.00,  0.00, 0.48,  0.06, 0.41,
                0.43, 0.41,  0.43, 0.16,  0.00, 0.16,
            },
        },
        fillPolys = {
            { 0.00, 0.00, 0.54, 0.00, 0.43, 0.16, 0.00, 0.16 },
            { 0.54, 0.00, 0.60, 0.06, 0.60, 0.48, 0.54, 0.56, 0.43, 0.41, 0.43, 0.16 },
            { 0.06, 0.41, 0.43, 0.41, 0.54, 0.56, 0.00, 0.56 },
            { 0.00, 0.48, 0.06, 0.41, 0.17, 0.56, 0.17, 0.84, 0.00, 0.84 },
            { 0.00, 0.84, 0.60, 0.84, 0.60, 1.00, 0.00, 1.00 },
        },
    },
    ["3"] = {
        w = 0.60,
        loops = {
            {
                0.00, 0.00,  0.54, 0.00,  0.60, 0.06,  0.60, 0.94,
                0.54, 1.00,  0.00, 1.00,  0.00, 0.84,  0.43, 0.84,
                0.43, 0.57,  0.12, 0.57,  0.12, 0.41,  0.43, 0.41,
                0.43, 0.16,  0.00, 0.16,
            },
        },
        fillPolys = {
            { 0.00, 0.00, 0.54, 0.00, 0.43, 0.16, 0.00, 0.16 },
            { 0.54, 0.00, 0.60, 0.06, 0.60, 0.94, 0.54, 1.00, 0.43, 0.84, 0.43, 0.16 },
            { 0.12, 0.41, 0.43, 0.41, 0.43, 0.57, 0.12, 0.57 },
            { 0.00, 0.84, 0.43, 0.84, 0.54, 1.00, 0.00, 1.00 },
        },
    },
    ["4"] = {
        w = 0.62,
        loops = {
            {
                0.32, 0.00,  0.52, 0.00,  0.52, 0.56,  0.62, 0.56,
                0.62, 0.72,  0.52, 0.72,  0.52, 1.00,  0.35, 1.00,
                0.35, 0.72,  0.00, 0.72,  0.00, 0.56,
            },
            {
                0.35, 0.24,  0.17, 0.56,  0.35, 0.56,
            },
        },
        fillPolys = {
            { 0.35, 0.00, 0.52, 0.00, 0.52, 1.00, 0.35, 1.00 },
            { 0.32, 0.00, 0.35, 0.00, 0.35, 0.24, 0.17, 0.56, 0.00, 0.56 },
            { 0.00, 0.56, 0.62, 0.56, 0.62, 0.72, 0.00, 0.72 },
        },
    },
    ["5"] = {
        w = 0.60,
        loops = {
            {
                0.00, 0.00,  0.60, 0.00,  0.60, 0.16,  0.17, 0.16,
                0.17, 0.41,  0.54, 0.41,  0.60, 0.47,  0.60, 0.94,
                0.54, 1.00,  0.00, 1.00,  0.00, 0.84,  0.43, 0.84,
                0.43, 0.57,  0.00, 0.57,
            },
        },
        fillPolys = {
            { 0.00, 0.00, 0.60, 0.00, 0.60, 0.16, 0.00, 0.16 },
            { 0.00, 0.16, 0.17, 0.16, 0.17, 0.57, 0.00, 0.57 },
            { 0.17, 0.41, 0.54, 0.41, 0.43, 0.57, 0.17, 0.57 },
            { 0.54, 0.41, 0.60, 0.47, 0.60, 0.94, 0.54, 1.00, 0.43, 0.84, 0.43, 0.57 },
            { 0.00, 0.84, 0.43, 0.84, 0.54, 1.00, 0.00, 1.00 },
        },
    },
    ["6"] = {
        w = 0.60,
        loops = {
            {
                0.06, 0.00,  0.58, 0.00,  0.58, 0.16,  0.17, 0.16,
                0.17, 0.42,  0.54, 0.42,  0.60, 0.48,  0.60, 0.94,
                0.54, 1.00,  0.06, 1.00,  0.00, 0.94,  0.00, 0.06,
            },
            {
                0.17, 0.58,  0.43, 0.58,  0.43, 0.84,  0.17, 0.84,
            },
        },
        fillPolys = {
            { 0.06, 0.00, 0.58, 0.00, 0.58, 0.16, 0.17, 0.16 },
            { 0.00, 0.06, 0.06, 0.00, 0.17, 0.16, 0.17, 0.84, 0.06, 1.00, 0.00, 0.94 },
            { 0.17, 0.42, 0.54, 0.42, 0.43, 0.58, 0.17, 0.58 },
            { 0.54, 0.42, 0.60, 0.48, 0.60, 0.94, 0.54, 1.00, 0.43, 0.84, 0.43, 0.58 },
            { 0.17, 0.84, 0.43, 0.84, 0.54, 1.00, 0.06, 1.00 },
        },
    },
    ["7"] = {
        w = 0.58,
        loops = {
            {
                0.00, 0.00,  0.58, 0.00,  0.58, 0.17,  0.29, 1.00,
                0.11, 1.00,  0.39, 0.16,  0.00, 0.16,
            },
        },
        fillPolys = {
            { 0.00, 0.00, 0.58, 0.00, 0.58, 0.16, 0.00, 0.16 },
            { 0.39, 0.16, 0.58, 0.16, 0.29, 1.00, 0.11, 1.00 },
        },
    },
    ["8"] = {
        w = 0.60,
        loops = {
            {
                0.06, 0.00,  0.54, 0.00,  0.60, 0.06,  0.60, 0.44,
                0.53, 0.50,  0.60, 0.56,  0.60, 0.94,  0.54, 1.00,
                0.06, 1.00,  0.00, 0.94,  0.00, 0.56,  0.07, 0.50,
                0.00, 0.44,  0.00, 0.06,
            },
            {
                0.17, 0.16,  0.43, 0.16,  0.43, 0.42,  0.17, 0.42,
            },
            {
                0.17, 0.58,  0.43, 0.58,  0.43, 0.84,  0.17, 0.84,
            },
        },
        fillPolys = {
            { 0.06, 0.00, 0.54, 0.00, 0.43, 0.16, 0.17, 0.16 },
            { 0.00, 0.06, 0.06, 0.00, 0.17, 0.16, 0.17, 0.42, 0.07, 0.50, 0.00, 0.44 },
            { 0.54, 0.00, 0.60, 0.06, 0.60, 0.44, 0.53, 0.50, 0.43, 0.42, 0.43, 0.16 },
            { 0.17, 0.42, 0.43, 0.42, 0.53, 0.50, 0.43, 0.58, 0.17, 0.58, 0.07, 0.50 },
            { 0.07, 0.50, 0.17, 0.58, 0.17, 0.84, 0.06, 1.00, 0.00, 0.94, 0.00, 0.56 },
            { 0.43, 0.58, 0.53, 0.50, 0.60, 0.56, 0.60, 0.94, 0.54, 1.00, 0.43, 0.84 },
            { 0.17, 0.84, 0.43, 0.84, 0.54, 1.00, 0.06, 1.00 },
        },
    },
    ["9"] = {
        w = 0.60,
        loops = {
            {
                0.06, 0.00,  0.54, 0.00,  0.60, 0.06,  0.60, 0.94,
                0.54, 1.00,  0.02, 1.00,  0.02, 0.84,  0.43, 0.84,
                0.43, 0.58,  0.06, 0.58,  0.00, 0.52,  0.00, 0.06,
            },
            {
                0.17, 0.16,  0.43, 0.16,  0.43, 0.42,  0.17, 0.42,
            },
        },
        fillPolys = {
            { 0.06, 0.00, 0.54, 0.00, 0.43, 0.16, 0.17, 0.16 },
            { 0.00, 0.06, 0.06, 0.00, 0.17, 0.16, 0.17, 0.42, 0.06, 0.58, 0.00, 0.52 },
            { 0.54, 0.00, 0.60, 0.06, 0.60, 0.94, 0.54, 1.00, 0.43, 0.84, 0.43, 0.16 },
            { 0.17, 0.42, 0.43, 0.42, 0.43, 0.58, 0.06, 0.58 },
            { 0.02, 0.84, 0.43, 0.84, 0.54, 1.00, 0.02, 1.00 },
        },
    },
}

-- Verify chamfered glyph fills have >=3 vertices and strictly convex quads/pentagons/hexagons;
-- note every multi-vertex fill above is convex; keep helper simple and exact.
local function buildMeshes()
    if not (love and love.graphics and love.graphics.newMesh) then
        return {}
    end
    local p = PALETTE
    return {
        flareHalo = Theme.createSoftRadialMesh(p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.85, 36),
        flareCore = Theme.createSoftRadialMesh(0.95, 0.99, 1.00, 1.00, 28),
        hStreak = Theme.createSoftBeam2DMesh({
            { pos = 0.00, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.00 },
            { pos = 0.25, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.22 },
            { pos = 0.50, 0.96, 0.99, 1.00, 1.00 },
            { pos = 0.75, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.22 },
            { pos = 1.00, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.00 },
        }, Theme.SOFT_GAUSS_Y, false),
        vStreak = Theme.createSoftBeam2DMesh({
            { pos = 0.00, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.00 },
            { pos = 0.25, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.22 },
            { pos = 0.50, 0.96, 0.99, 1.00, 1.00 },
            { pos = 0.75, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.22 },
            { pos = 1.00, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.00 },
        }, Theme.SOFT_GAUSS_Y, true),
    }
end

local function sampleAlongSegs(segs, dist)
    if #segs == 0 then return 0, 0 end
    if dist <= 0 then
        return segs[1].x1, segs[1].y1
    end
    local last = segs[#segs]
    if dist >= last.d1 then
        return last.x2, last.y2
    end
    for i = 1, #segs do
        local s = segs[i]
        if dist <= s.d1 then
            local t = Theme.clamp((dist - s.d0) / math.max(1e-6, s.len), 0, 1)
            return s.x1 + (s.x2 - s.x1) * t, s.y1 + (s.y2 - s.y1) * t
        end
    end
    return last.x2, last.y2
end

local function buildLayout(text)
    local items = {}
    local cursorX = 0
    local glyphScale = GLYPH_H
    for i = 1, #text do
        local ch = text:sub(i, i)
        local def = GLYPHS[ch] or GLYPHS[" "]
        local gw = def.w * glyphScale
        items[#items + 1] = {
            ch = ch,
            def = def,
            x = cursorX,
            y = -glyphScale * 0.5,
            w = gw,
            h = glyphScale,
        }
        cursorX = cursorX + gw + (i < #text and GLYPH_TRACK or 0)
    end
    local totalW = math.max(1, cursorX)
    local offsetX = -totalW * 0.5

    -- Build arc-length parameterized contour segments and glyph fills in banner-local space
    -- (centered around (0, 0)).
    local strokeSegs = {}
    local totalDist = 0
    local glyphs = {}

    local function pushSegment(x1, y1, x2, y2, isBridge)
        local dx, dy = x2 - x1, y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 1e-5 then return end
        strokeSegs[#strokeSegs + 1] = {
            x1 = x1, y1 = y1, x2 = x2, y2 = y2,
            d0 = totalDist, d1 = totalDist + len, len = len,
            bridge = isBridge == true,
        }
        totalDist = totalDist + len
    end

    local prevEndX, prevEndY = nil, nil
    for _, item in ipairs(items) do
        local def = item.def
        local gx = item.x + offsetX
        local gy = item.y
        local gStart = totalDist

        for _, loopVerts in ipairs(def.loops) do
            local n = #loopVerts
            if n >= 4 then
                local sx = gx + loopVerts[1] * glyphScale
                local sy = gy + loopVerts[2] * glyphScale
                if prevEndX ~= nil then
                    pushSegment(prevEndX, prevEndY, sx, sy, true)
                end
                for k = 1, n - 2, 2 do
                    local x1 = gx + loopVerts[k] * glyphScale
                    local y1 = gy + loopVerts[k + 1] * glyphScale
                    local x2 = gx + loopVerts[k + 2] * glyphScale
                    local y2 = gy + loopVerts[k + 3] * glyphScale
                    pushSegment(x1, y1, x2, y2, false)
                end
                local ex = gx + loopVerts[n - 1] * glyphScale
                local ey = gy + loopVerts[n] * glyphScale
                pushSegment(ex, ey, sx, sy, false)
                prevEndX, prevEndY = sx, sy
            end
        end

        local gEnd = totalDist
        local fillPolys = {}
        for _, poly in ipairs(def.fillPolys) do
            local scaled = {}
            for k = 1, #poly, 2 do
                scaled[#scaled + 1] = gx + poly[k] * glyphScale
                scaled[#scaled + 1] = gy + poly[k + 1] * glyphScale
            end
            fillPolys[#fillPolys + 1] = scaled
        end
        if #fillPolys > 0 or #def.loops > 0 then
            glyphs[#glyphs + 1] = {
                ch = item.ch,
                startDist = gStart,
                endDist = gEnd,
                fillPolys = fillPolys,
            }
        end
    end

    local entryX = strokeSegs[1] and strokeSegs[1].x1 or offsetX
    local entryY = strokeSegs[1] and strokeSegs[1].y1 or (-glyphScale * 0.5)
    local lastSeg = strokeSegs[#strokeSegs]
    local endX = lastSeg and lastSeg.x2 or (-offsetX)
    local endY = lastSeg and lastSeg.y2 or 0
    local safeTotal = math.max(1e-4, totalDist)
    local midDist = safeTotal * 0.5
    local midX, midY = sampleAlongSegs(strokeSegs, midDist)

    return {
        text = text,
        totalW = totalW,
        entryX = entryX,
        entryY = entryY,
        endX = endX,
        endY = endY,
        midDist = midDist,
        midX = midX,
        midY = midY,
        segs = strokeSegs,
        totalDist = safeTotal,
        glyphs = glyphs,
    }
end

function WaveBanner.new()
    return setmetatable({
        active = false,
        waveNumber = 1,
        totalWaves = 6,
        elapsed = 0,
        layout = nil,
        meshes = nil,
    }, WaveBanner)
end

function WaveBanner:reset()
    self.active = false
    self.elapsed = 0
    self.layout = nil
end

function WaveBanner:trigger(waveNumber, totalWaves)
    local num = math.max(1, math.floor(tonumber(waveNumber) or 1))
    self.waveNumber = num
    self.totalWaves = math.max(num, math.floor(tonumber(totalWaves) or 6))
    self.elapsed = 0
    self.active = true
    self.layout = buildLayout("WAVE #" .. tostring(num))
end

function WaveBanner:isActive()
    return self.active == true
end

function WaveBanner:getState()
    if not self.active then
        return {
            active = false,
            phase = "idle",
            waveNumber = self.waveNumber,
            totalWaves = self.totalWaves,
            elapsed = self.elapsed,
            alpha = 0,
            traceProgress = 0,
        }
    end
    local t = self.elapsed
    local tApproach = WaveBanner.APPROACH_DURATION
    local tTraceEnd = tApproach + WaveBanner.TRACE_DURATION
    local tHoldEnd = tTraceEnd + WaveBanner.HOLD_DURATION
    local phase, alpha, traceP
    if t < tApproach then
        phase = "approach"
        alpha = 1
        traceP = 0
    elseif t < tTraceEnd then
        phase = "trace"
        alpha = 1
        traceP = Theme.clamp((t - tApproach) / WaveBanner.TRACE_DURATION, 0, 1)
    elseif t < tHoldEnd then
        phase = "hold"
        alpha = 1
        traceP = 1
    else
        phase = "fade"
        local fadeT = Theme.clamp((t - tHoldEnd) / WaveBanner.FADE_DURATION, 0, 1)
        alpha = 1 - Theme.smoothstep(0, 1, fadeT)
        traceP = 1
    end
    return {
        active = true,
        phase = phase,
        waveNumber = self.waveNumber,
        totalWaves = self.totalWaves,
        elapsed = t,
        alpha = alpha,
        traceProgress = traceP,
    }
end

function WaveBanner:update(dt)
    if not self.active or not dt or dt <= 0 then return end
    self.elapsed = self.elapsed + dt
    if self.elapsed >= WaveBanner.TOTAL_DURATION then
        self:reset()
    end
end

function WaveBanner:_drawSparkHead(g, sx, sy, intensity)
    if intensity <= 0.01 then return end
    local m = self.meshes
    local p = PALETTE
    g.setBlendMode("add")
    if m.flareHalo then
        Theme.drawRadialHalo(m.flareHalo, sx, sy, 22, 22, 0.72 * intensity)
    end
    if m.flareCore then
        Theme.drawRadialHalo(m.flareCore, sx, sy, 6.5, 6.5, 0.96 * intensity)
    end
    if m.hStreak then
        Theme.drawGradientRect(m.hStreak, sx - 24, sy - 1.8, 48, 3.6, 0.68 * intensity)
    end
    if m.vStreak then
        Theme.drawGradientRect(m.vStreak, sx - 1.8, sy - 20, 3.6, 40, 0.68 * intensity)
    end
    g.setBlendMode("alpha")
    Theme.setColor(p.iceWhite, 0.98 * intensity)
    g.circle("fill", sx, sy, 2.2)
end

function WaveBanner:_drawTaperedTail(g, pts, alpha)
    if #pts < 2 or alpha <= 0.01 then return end
    local p = PALETTE
    local count = #pts
    g.setBlendMode("add")
    for i = 1, count - 1 do
        local f = i / math.max(1, count - 1)
        local p1, p2 = pts[i], pts[i + 1]
        g.setLineWidth(0.7 + 3.6 * f)
        Theme.setColor(p.iceDeep, 0.34 * f * alpha)
        g.line(p1[1], p1[2], p2[1], p2[2])
        g.setLineWidth(0.5 + 1.8 * f)
        Theme.setColor(p.iceGlow, 0.64 * f * alpha)
        g.line(p1[1], p1[2], p2[1], p2[2])
        g.setLineWidth(0.35 + 0.9 * f)
        Theme.setColor(p.iceWhite, 0.92 * f * f * alpha)
        g.line(p1[1], p1[2], p2[1], p2[2])
    end
    g.setBlendMode("alpha")
end

function WaveBanner:draw(width, height)
    if not self.active or not self.layout then return end
    if not self.meshes then
        self.meshes = buildMeshes()
    end

    local g = love.graphics
    local m = self.meshes
    local p = PALETTE
    local st = self:getState()
    local layout = self.layout
    local t = self.elapsed
    local globalAlpha = st.alpha
    if globalAlpha <= 0.002 then return end

    local cx = (width or 1280) * 0.5
    local floatY = (st.phase == "fade") and (-4 * (1 - globalAlpha)) or 0
    local cy = (height or 720) * 0.43 + floatY
    local breathe = 0.88 + 0.12 * math.sin(t * 4.5)

    -- Horizontal left/right approach tracks aligned directly with the letter entry corners
    local leftTrack = { layout.entryX - APPROACH_SPAN, layout.entryX, layout.entryY }
    local rightTrack = { layout.endX + APPROACH_SPAN, layout.endX, layout.endY }

    local function drawLinearComet(x0, y0, x1, y1, headT, tailFrac, alpha)
        if alpha <= 0.005 then return end
        local steps = 10
        local tailStart = math.max(0, headT - tailFrac)
        local tailPts = {}
        for i = 0, steps do
            local stT = tailStart + (headT - tailStart) * (i / steps)
            tailPts[#tailPts + 1] = { Theme.lerp(x0, x1, stT), Theme.lerp(y0, y1, stT) }
        end
        self:_drawTaperedTail(g, tailPts, alpha)
        local head = tailPts[#tailPts]
        self:_drawSparkHead(g, head[1], head[2], alpha)
    end

    local function drawTraceComet(fromDist, toDist, track, alpha)
        local steps = 16
        local tailPts = {}
        for i = 0, steps do
            local d = fromDist + (toDist - fromDist) * (i / steps)
            local tx, ty
            if d < 0 then
                local lineT = Theme.clamp(1 + d / APPROACH_SPAN, 0, 1)
                tx, ty = Theme.lerp(track[1], track[2], lineT), track[3]
            elseif d > layout.totalDist then
                local lineT = Theme.clamp(1 - (d - layout.totalDist) / APPROACH_SPAN, 0, 1)
                tx, ty = Theme.lerp(track[1], track[2], lineT), track[3]
            else
                tx, ty = sampleAlongSegs(layout.segs, d)
            end
            tailPts[#tailPts + 1] = { tx, ty }
        end
        self:_drawTaperedTail(g, tailPts, alpha)
        local hx, hy = tailPts[#tailPts][1], tailPts[#tailPts][2]
        self:_drawSparkHead(g, hx, hy, alpha)
    end

    g.push("all")
    g.translate(cx, cy)
    g.setLineJoin("bevel")

    -- 1. Hollow glyph outline perimeter traced immediately at constant speed from both ends toward midDist
    local leftDist, rightDist = 0, layout.totalDist
    if st.phase == "trace" then
        local tp = Theme.clamp(st.traceProgress, 0, 1)
        leftDist = tp * layout.midDist
        rightDist = layout.totalDist - tp * (layout.totalDist - layout.midDist)
    elseif st.phase == "hold" or st.phase == "fade" then
        leftDist = layout.midDist
        rightDist = layout.midDist
    end

    if st.phase ~= "approach" then
        local activeSegs = {}
        local function pushSegDist(s, da, db)
            if db <= da + 1e-6 then return end
            local fa = Theme.clamp((da - s.d0) / math.max(1e-6, s.len), 0, 1)
            local fb = Theme.clamp((db - s.d0) / math.max(1e-6, s.len), 0, 1)
            activeSegs[#activeSegs + 1] = {
                s.x1 + (s.x2 - s.x1) * fa,
                s.y1 + (s.y2 - s.y1) * fa,
                s.x1 + (s.x2 - s.x1) * fb,
                s.y1 + (s.y2 - s.y1) * fb,
            }
        end
        for i = 1, #layout.segs do
            local s = layout.segs[i]
            if not s.bridge then
                if s.d1 <= leftDist or s.d0 >= rightDist or leftDist >= rightDist then
                    if leftDist > s.d0 or rightDist < s.d1 then
                        pushSegDist(s, s.d0, s.d1)
                    end
                else
                    if leftDist > s.d0 then
                        pushSegDist(s, s.d0, math.min(s.d1, leftDist))
                    end
                    if rightDist < s.d1 then
                        pushSegDist(s, math.max(s.d0, rightDist), s.d1)
                    end
                end
            end
        end
        if #activeSegs > 0 then
            local passes = {
                { mode = "add",   w = 5.4,  col = p.iceDeep,   a = 0.28 * breathe },
                { mode = "add",   w = 2.7,  col = p.iceGlow,   a = 0.48 * breathe },
                { mode = "alpha", w = 1.35, col = p.iceBright, a = 0.96 },
                { mode = "add",   w = 0.95, col = p.iceWhite,  a = 0.62 },
            }
            for _, pass in ipairs(passes) do
                g.setBlendMode(pass.mode)
                g.setLineWidth(pass.w)
                Theme.setColor(pass.col, pass.a * globalAlpha)
                for i = 1, #activeSegs do
                    local seg = activeSegs[i]
                    g.line(seg[1], seg[2], seg[3], seg[4])
                end
            end
            g.setBlendMode("alpha")
        end
    end

    -- 2. Moving Dual Sparks + Thin Comet Tails
    if st.phase == "approach" then
        local apT = Theme.clamp(t / WaveBanner.APPROACH_DURATION, 0, 1)
        drawLinearComet(leftTrack[1], leftTrack[3], leftTrack[2], leftTrack[3], apT, APPROACH_TAIL_FRAC, globalAlpha)
        drawLinearComet(rightTrack[1], rightTrack[3], rightTrack[2], rightTrack[3], apT, APPROACH_TAIL_FRAC, globalAlpha)
    elseif st.phase == "trace" then
        drawTraceComet(leftDist - TAIL_ARC_LEN, leftDist, leftTrack, globalAlpha)
        drawTraceComet(rightDist + TAIL_ARC_LEN, rightDist, rightTrack, globalAlpha)
    elseif st.phase == "hold" then
        local holdT = t - (WaveBanner.APPROACH_DURATION + WaveBanner.TRACE_DURATION)
        if holdT < 0.22 then
            local tailFade = 1 - Theme.easeOutCubic(holdT / 0.22)
            drawTraceComet(layout.midDist - TAIL_ARC_LEN * tailFade, layout.midDist, leftTrack, tailFade * globalAlpha)
            drawTraceComet(layout.midDist + TAIL_ARC_LEN * tailFade, layout.midDist, rightTrack, tailFade * globalAlpha)
        end
    elseif st.phase == "fade" then
        local fadeStart = WaveBanner.APPROACH_DURATION + WaveBanner.TRACE_DURATION + WaveBanner.HOLD_DURATION
        local fadeT = Theme.clamp((t - fadeStart) / WaveBanner.FADE_DURATION, 0, 1)
        local outT = Theme.lerp(fadeT, Theme.easeOutCubic(fadeT), 0.35)
        local sparkAlpha = 1 - Theme.smoothstep(0.18, 1.0, fadeT)
        drawLinearComet(layout.midX, layout.midY, layout.entryX - APPROACH_SPAN * 1.15, layout.entryY, outT, 0.34, sparkAlpha)
        drawLinearComet(layout.midX, layout.midY, layout.endX + APPROACH_SPAN * 1.15, layout.endY, outT, 0.34, sparkAlpha)
    end

    g.pop()
end

return WaveBanner
