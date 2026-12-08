local Arena = require("src.core.arena")

return function(Ship)

local boostFailPuffMesh, boostFailPuffMeshTried = nil, false

local function boostFailHash(idx)
    local v = math.sin(idx * 12.9898 + 78.233) * 43758.5453
    return v - math.floor(v)
end

local function getBoostFailPuffMesh()
    if boostFailPuffMeshTried then
        return boostFailPuffMesh
    end
    boostFailPuffMeshTried = true
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    local segments = 28
    local rings = {
        { 0.00, 1.00 },
        { 0.16, 0.86 },
        { 0.32, 0.62 },
        { 0.50, 0.34 },
        { 0.68, 0.14 },
        { 0.84, 0.035 },
        { 1.00, 0.00 },
    }
    local verts = {}
    local function pushRingVert(radius, alpha, cosA, sinA)
        local x, y = cosA * radius, sinA * radius
        verts[#verts + 1] = { x, y, 0.5 + x * 0.5, 0.5 + y * 0.5, 1, 1, 1, alpha }
    end
    for i = 0, segments - 1 do
        local a0 = (i / segments) * math.pi * 2
        local a1 = ((i + 1) / segments) * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        local r1, a1Ring = rings[2][1], rings[2][2]
        verts[#verts + 1] = { 0, 0, 0.5, 0.5, 1, 1, 1, 1 }
        pushRingVert(r1, a1Ring, c0, s0)
        pushRingVert(r1, a1Ring, c1, s1)
        for k = 2, #rings - 1 do
            local rIn, aIn = rings[k][1], rings[k][2]
            local rOut, aOut = rings[k + 1][1], rings[k + 1][2]
            pushRingVert(rIn, aIn, c0, s0)
            pushRingVert(rOut, aOut, c0, s0)
            pushRingVert(rOut, aOut, c1, s1)
            pushRingVert(rIn, aIn, c0, s0)
            pushRingVert(rOut, aOut, c1, s1)
            pushRingVert(rIn, aIn, c1, s1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then
        boostFailPuffMesh = mesh
    end
    return boostFailPuffMesh
end

local function drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedOffset, ease, spec)
    g.setBlendMode(spec.blend)
    g.setColor(spec.r, spec.g, spec.b, spec.a)
    local grow = spec.growStart + ease * spec.growSpan
    for i = 1, spec.count do
        local s = seedOffset + i * 19
        local h1 = boostFailHash(s + 1)
        local h2 = boostFailHash(s + 2)
        local h3 = boostFailHash(s + 3)
        local h4 = boostFailHash(s + 4)
        local h5 = boostFailHash(s + 5)
        local ang = rearAngle + (h1 * 2 - 1) * spec.halfSpread
        local dist = (spec.distMin + h2 * spec.distJitter) + ease * (spec.travelMin + h3 * spec.travelJitter)
        local px = ox + math.cos(ang) * dist
        local py = oy + math.sin(ang) * dist
        local rx = (spec.rxMin + h4 * spec.rxJitter) * grow
        local ry = rx * (spec.aspectMin + h5 * spec.aspectJitter)
        local rot = ang + (h2 - 0.5) * 0.9
        if puffMesh then
            g.draw(puffMesh, px, py, rot, rx, ry)
        else
            g.ellipse("fill", px, py, rx * 0.55, ry * 0.55)
        end
    end
end

function Ship:drawBoostPulse()
    local totalBoost = (self.boostHold or 0) + (self.boostFalloff or 0)
    if totalBoost > 0 and (self.boostRemaining or 0) > 0 and self.boostOriginX and self.boostOriginY then
        local age = totalBoost - self.boostRemaining
        if age >= 0 and age < 0.20 then
            local g = love.graphics
            local flash = 1 - age / 0.20
            g.setColor(0.38, 0.83, 1, flash * 0.55)
            g.setLineWidth(1 + flash * 2)
            g.circle("line", self.boostOriginX, self.boostOriginY, 22 + age * 260)
        end
    end
    if (self.boostFailTimer or 0) > 0 then
        local dur = self.boostFailDuration or Ship.boostFailDuration
        local failAge = dur - self.boostFailTimer
        local pulseDur = 0.44
        if failAge >= 0 and failAge < pulseDur then
            local g = love.graphics
            local p = failAge / pulseDur
            local ease = 1 - (1 - p) * (1 - p)
            local fade = (1 - p) ^ 1.35
            local coreFade = (1 - p) ^ 2.1
            local rearAngle = (self.boostFailAngle or self.angle or 0) + math.pi * 0.5
            local ox, oy = self.boostFailOriginX or self.x, self.boostFailOriginY or self.y
            local seedBase = (self.boostFailSeed or 0) * 29
            local puffMesh = getBoostFailPuffMesh()
            g.push("all")
            drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedBase + 100, ease, {
                blend = "alpha", count = 8, halfSpread = 0.95,
                distMin = 16, distJitter = 18, travelMin = 46, travelJitter = 30,
                rxMin = 24, rxJitter = 14, aspectMin = 0.72, aspectJitter = 0.34,
                growStart = 0.55, growSpan = 0.85,
                r = 0.36, g = 0.06, b = 0.07, a = 0.36 * fade,
            })
            drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedBase + 300, ease, {
                blend = "add", count = 12, halfSpread = 1.08,
                distMin = 18, distJitter = 22, travelMin = 52, travelJitter = 38,
                rxMin = 22, rxJitter = 18, aspectMin = 0.68, aspectJitter = 0.34,
                growStart = 0.50, growSpan = 0.95,
                r = 0.96, g = 0.15, b = 0.12, a = 0.24 * fade,
            })
            drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedBase + 600, ease, {
                blend = "add", count = 5, halfSpread = 0.65,
                distMin = 12, distJitter = 12, travelMin = 28, travelJitter = 18,
                rxMin = 18, rxJitter = 10, aspectMin = 0.75, aspectJitter = 0.28,
                growStart = 0.55, growSpan = 0.55,
                r = 1.00, g = 0.46, b = 0.20, a = 0.34 * coreFade,
            })
            g.pop()
        end
    end
end

local function blendWhite(r, g, b, amount)
    return r + (1 - r) * amount, g + (1 - g) * amount, b + (1 - b) * amount
end

local function setBlendedColor(g, r, gg, b, a, flash, alpha)
    local br, bg, bb = blendWhite(r, gg, b, flash)
    g.setColor(br, bg, bb, a * alpha)
end

local SERAPH_CENTER_OUTLINE = {
    0, -24.5, 3.4, -22.5, 7.6, -3.5, 4.6, 4.5, 4.2, 16.5, 1.8, 17.5,
    0, 15.2, -1.8, 17.5, -4.2, 16.5, -4.6, 4.5, -7.6, -3.5, -3.4, -22.5,
}
local SERAPH_CENTER_FILLS = {
    { 0, -24.5, 3.4, -22.5, 7.6, -3.5, 4.6, 4.5, -4.6, 4.5, -7.6, -3.5, -3.4, -22.5 },
    { -4.6, 4.5, 4.6, 4.5, 4.2, 15.2, -4.2, 15.2 },
    { 0, 15.2, 4.2, 15.2, 4.2, 16.5, 1.8, 17.5 },
    { -4.2, 15.2, 0, 15.2, -1.8, 17.5, -4.2, 16.5 },
}
local SERAPH_WING_RIGHT = { 9.8, -1.8, 22.5, 11.8, 20.2, 15.5, 7.0, 13.0, 6.4, 5.2 }
local SERAPH_WING_LEFT = { -9.8, -1.8, -6.4, 5.2, -7.0, 13.0, -20.2, 15.5, -22.5, 11.8 }

local function drawSeraphPlates(g, mode)
    if mode == "fill" then
        for _, part in ipairs(SERAPH_CENTER_FILLS) do
            g.polygon("fill", part)
        end
    else
        g.polygon("line", SERAPH_CENTER_OUTLINE)
    end
    g.polygon(mode, SERAPH_WING_LEFT)
    g.polygon(mode, SERAPH_WING_RIGHT)
end

local shipRadialGlowMesh = nil
local shipRadialGlowTried = false

local function getShipRadialGlowMesh(g)
    if shipRadialGlowMesh or shipRadialGlowTried then
        return shipRadialGlowMesh
    end
    shipRadialGlowTried = true
    if not (g and g.newMesh) then return nil end
    local segs = 40
    local rings = {
        { 0.00, 1.00 },
        { 0.16, 0.86 },
        { 0.32, 0.60 },
        { 0.48, 0.34 },
        { 0.64, 0.15 },
        { 0.78, 0.055 },
        { 0.90, 0.014 },
        { 1.00, 0.00 },
    }
    local verts = {}
    local function pushV(r, a, c, s)
        local x, y = c * r, s * r
        verts[#verts + 1] = { x, y, 0.5 + x * 0.5, 0.5 + y * 0.5, 1, 1, 1, a }
    end
    for i = 0, segs - 1 do
        local a0 = (i / segs) * math.pi * 2
        local a1 = ((i + 1) / segs) * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        verts[#verts + 1] = { 0, 0, 0.5, 0.5, 1, 1, 1, 1.0 }
        pushV(rings[2][1], rings[2][2], c0, s0)
        pushV(rings[2][1], rings[2][2], c1, s1)
        for k = 2, #rings - 1 do
            local rIn, aIn = rings[k][1], rings[k][2]
            local rOut, aOut = rings[k + 1][1], rings[k + 1][2]
            pushV(rIn, aIn, c0, s0)
            pushV(rOut, aOut, c0, s0)
            pushV(rOut, aOut, c1, s1)
            pushV(rIn, aIn, c0, s0)
            pushV(rOut, aOut, c1, s1)
            pushV(rIn, aIn, c1, s1)
        end
    end
    local ok, mesh = pcall(g.newMesh, verts, "triangles", "static")
    if ok then shipRadialGlowMesh = mesh end
    return shipRadialGlowMesh
end

local shipSilhouetteGlowCanvas = nil
local shipSilhouetteGlowTried = false
local SHIP_GLOW_CANVAS_SIZE = 192
local SHIP_GLOW_SUPERSAMPLE = 2

local SHIP_BLUR_SHADER_CODE = [[
extern vec2 u_dir;
extern float u_radius;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    // 13-tap Gaussian blur producing smooth, banding-free contour bloom
    float w0 = 0.1450;
    float w1 = 0.1325;
    float w2 = 0.1060;
    float w3 = 0.0755;
    float w4 = 0.0480;
    float w5 = 0.0275;
    float w6 = 0.0140;
    vec2 stepUv = u_dir * u_radius;
    float a = Texel(tex, tc).a * w0;
    a += (Texel(tex, tc + stepUv * 1.0).a + Texel(tex, tc - stepUv * 1.0).a) * w1;
    a += (Texel(tex, tc + stepUv * 2.0).a + Texel(tex, tc - stepUv * 2.0).a) * w2;
    a += (Texel(tex, tc + stepUv * 3.0).a + Texel(tex, tc - stepUv * 3.0).a) * w3;
    a += (Texel(tex, tc + stepUv * 4.0).a + Texel(tex, tc - stepUv * 4.0).a) * w4;
    a += (Texel(tex, tc + stepUv * 5.0).a + Texel(tex, tc - stepUv * 5.0).a) * w5;
    a += (Texel(tex, tc + stepUv * 6.0).a + Texel(tex, tc - stepUv * 6.0).a) * w6;
    return vec4(1.0, 1.0, 1.0, clamp(a*0.92, 0.0, 1.0)) * color;
}
]]

local function getShipSilhouetteGlowCanvas(g)
    if shipSilhouetteGlowCanvas or shipSilhouetteGlowTried then
        return shipSilhouetteGlowCanvas
    end
    shipSilhouetteGlowTried = true
    if not (g and g.newCanvas and g.newShader and g.setCanvas) then
        return nil
    end

    local sz = SHIP_GLOW_CANVAS_SIZE
    local half = sz * 0.5
    local okS, shader = pcall(g.newShader, SHIP_BLUR_SHADER_CODE)
    if not okS or not shader then return nil end

    local ok1, srcCanvas = pcall(g.newCanvas, sz, sz)
    local ok2, tmpCanvas = pcall(g.newCanvas, sz, sz)
    local ok3, tightCanvas = pcall(g.newCanvas, sz, sz)
    local ok4, wideCanvas = pcall(g.newCanvas, sz, sz)
    local ok5, finalCanvas = pcall(g.newCanvas, sz, sz)
    if not (ok1 and ok2 and ok3 and ok4 and ok5 and srcCanvas and tmpCanvas and tightCanvas and wideCanvas and finalCanvas) then
        if srcCanvas and srcCanvas.release then srcCanvas:release() end
        if tmpCanvas and tmpCanvas.release then tmpCanvas:release() end
        if tightCanvas and tightCanvas.release then tightCanvas:release() end
        if wideCanvas and wideCanvas.release then wideCanvas:release() end
        if finalCanvas and finalCanvas.release then finalCanvas:release() end
        if shader.release then shader:release() end
        return nil
    end

    local prevCanvas = g.getCanvas and g.getCanvas() or nil
    g.push("all")
    g.reset()

    -- Step 1: Render thin crisp white ship contour + subtle plate base onto offscreen canvas
    g.setCanvas(srcCanvas)
    g.clear(0, 0, 0, 0)
    g.push()
    g.translate(half, half)
    g.scale(SHIP_GLOW_SUPERSAMPLE, SHIP_GLOW_SUPERSAMPLE)
    g.setLineJoin("bevel")
    g.setColor(1, 1, 1, 0.28)
    drawSeraphPlates(g, "fill")
    g.setColor(1, 1, 1, 1.0)
    g.setLineWidth(2.5)
    drawSeraphPlates(g, "line")
    g.pop()

    local invSz = 1 / sz
    local function runSeparableBlur(inputCanvas, outputCanvas, radiusPx)
        g.setShader(shader)
        g.setBlendMode("replace", "premultiplied")
        g.setColor(1, 1, 1, 1)

        -- Horizontal pass
        g.setCanvas(tmpCanvas)
        g.clear(0, 0, 0, 0)
        shader:send("u_dir", { invSz, 0 })
        shader:send("u_radius", radiusPx)
        g.draw(inputCanvas, 0, 0)

        -- Vertical pass
        g.setCanvas(outputCanvas)
        g.clear(0, 0, 0, 0)
        shader:send("u_dir", { 0, invSz })
        shader:send("u_radius", radiusPx)
        g.draw(tmpCanvas, 0, 0)

        g.setShader()
    end

    -- Step 2: Bake tight inner contour glow + wide smooth outer atmospheric bloom
    runSeparableBlur(srcCanvas, tightCanvas, 1.15)
    runSeparableBlur(srcCanvas, wideCanvas, 2.8)
    runSeparableBlur(wideCanvas, wideCanvas, 2.4)

    -- Step 3: Composite both into final pure-white alpha glow sprite
    g.setCanvas(finalCanvas)
    g.clear(0, 0, 0, 0)
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 0.92)
    g.draw(tightCanvas, 0, 0)
    g.setColor(1, 1, 1, 0.78)
    g.draw(wideCanvas, 0, 0)

    g.setCanvas(prevCanvas)
    g.pop()

    -- Release temporary bake resources
    if srcCanvas.release then srcCanvas:release() end
    if tmpCanvas.release then tmpCanvas:release() end
    if tightCanvas.release then tightCanvas:release() end
    if wideCanvas.release then wideCanvas:release() end
    if shader.release then shader:release() end

    if finalCanvas.setFilter then
        finalCanvas:setFilter("linear", "linear")
    end
    shipSilhouetteGlowCanvas = finalCanvas
    return shipSilhouetteGlowCanvas
end

local kineticBarrierMesh = nil
local kineticBarrierVerts = nil
local KB_ANG_SEGS = 32
-- Smooth radial gradient from blurry transparent back (frac=0) to sleek bright front rim (frac=1)
local KB_RAD_STOPS = {
    { frac = 0.00, alpha = 0.00, r = 0.14, g = 0.62, b = 1.00 },
    { frac = 0.28, alpha = 0.06, r = 0.18, g = 0.72, b = 1.00 },
    { frac = 0.55, alpha = 0.19, r = 0.26, g = 0.82, b = 1.00 },
    { frac = 0.78, alpha = 0.42, r = 0.44, g = 0.90, b = 1.00 },
    { frac = 0.93, alpha = 0.78, r = 0.76, g = 0.97, b = 1.00 },
    { frac = 1.00, alpha = 0.98, r = 0.98, g = 1.00, b = 1.00 },
    { frac = 1.06, alpha = 0.00, r = 0.98, g = 1.00, b = 1.00 },
}

local function drawKineticBarrierGradient(g, cx, cy, bRadius, centerAngle, halfArc, pulse, shipDrawAlpha)
    if not (g and g.newMesh) then return false end
    local numStops = #KB_RAD_STOPS
    local vertCount = KB_ANG_SEGS * (numStops - 1) * 6
    if not kineticBarrierMesh then
        kineticBarrierVerts = {}
        for i = 1, vertCount do
            kineticBarrierVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 0 }
        end
        local ok, m = pcall(g.newMesh, vertCount, "triangles", "stream")
        if ok then kineticBarrierMesh = m end
    end
    if not kineticBarrierMesh or not kineticBarrierVerts then return false end

    local backDepth = 18
    local rInner = bRadius - backDepth
    local a0 = centerAngle - halfArc
    local a1 = centerAngle + halfArc
    local idx = 0

    local function sampleVert(u, stop)
        local ang = a0 + (a1 - a0) * u
        local rad = rInner + backDepth * stop.frac
        -- Smooth angular feathering at the two tips of the barrier arc
        local edge = math.min(u, 1 - u)
        local angFade = math.min(1, edge / 0.14)
        angFade = angFade * angFade * (3 - 2 * angFade)
        local a = stop.alpha * angFade * pulse * shipDrawAlpha
        return cx + math.cos(ang) * rad, cy + math.sin(ang) * rad, stop.r, stop.g, stop.b, a
    end

    local function pushV(x, y, r, gr, b, a)
        idx = idx + 1
        local v = kineticBarrierVerts[idx]
        v[1], v[2] = x, y
        v[5], v[6], v[7], v[8] = r, gr, b, a
    end

    for i = 0, KB_ANG_SEGS - 1 do
        local u0 = i / KB_ANG_SEGS
        local u1 = (i + 1) / KB_ANG_SEGS
        for si = 1, numStops - 1 do
            local s0 = KB_RAD_STOPS[si]
            local s1 = KB_RAD_STOPS[si + 1]
            local x00, y00, r00, g00, b00, a00 = sampleVert(u0, s0)
            local x10, y10, r10, g10, b10, a10 = sampleVert(u1, s0)
            local x01, y01, r01, g01, b01, a01 = sampleVert(u0, s1)
            local x11, y11, r11, g11, b11, a11 = sampleVert(u1, s1)
            pushV(x00, y00, r00, g00, b00, a00)
            pushV(x10, y10, r10, g10, b10, a10)
            pushV(x11, y11, r11, g11, b11, a11)
            pushV(x00, y00, r00, g00, b00, a00)
            pushV(x11, y11, r11, g11, b11, a11)
            pushV(x01, y01, r01, g01, b01, a01)
        end
    end

    kineticBarrierMesh:setVertices(kineticBarrierVerts, 1, idx)
    kineticBarrierMesh:setDrawRange(1, idx)
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 1)
    g.draw(kineticBarrierMesh)
    g.setBlendMode("alpha")
    return true
end

local shieldRingMesh = nil
local shieldRingVerts = nil
local SHIELD_ANG_SEGS = 48
-- Compact inward-facing gradient hugging the outer shield rim without covering the ship hull
local SHIELD_RAD_STOPS = {
    { frac = 0.00, alpha = 0.00, r = 0.14, g = 0.54, b = 1.00 },
    { frac = 0.34, alpha = 0.07, r = 0.20, g = 0.66, b = 1.00 },
    { frac = 0.68, alpha = 0.22, r = 0.34, g = 0.78, b = 1.00 },
    { frac = 0.90, alpha = 0.56, r = 0.54, g = 0.90, b = 1.00 },
    { frac = 1.00, alpha = 0.88, r = 0.78, g = 0.96, b = 1.00 },
    { frac = 1.08, alpha = 0.00, r = 0.78, g = 0.96, b = 1.00 },
}

local function drawShieldRingGradient(g, cx, cy, radius, shipDrawAlpha)
    if not (g and g.newMesh) then return false end
    local numStops = #SHIELD_RAD_STOPS
    local vertCount = SHIELD_ANG_SEGS * (numStops - 1) * 6
    if not shieldRingMesh then
        shieldRingVerts = {}
        for i = 1, vertCount do
            shieldRingVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 0 }
        end
        local ok, m = pcall(g.newMesh, vertCount, "triangles", "stream")
        if ok then shieldRingMesh = m end
    end
    if not shieldRingMesh or not shieldRingVerts then return false end

    local inwardDepth = math.min(9.5, radius * 0.32)
    local rInner = radius - inwardDepth
    local tau = math.pi * 2
    local idx = 0

    local function pushV(x, y, r, gr, b, a)
        idx = idx + 1
        local v = shieldRingVerts[idx]
        v[1], v[2] = x, y
        v[5], v[6], v[7], v[8] = r, gr, b, a
    end

    for i = 0, SHIELD_ANG_SEGS - 1 do
        local a0 = (i / SHIELD_ANG_SEGS) * tau
        local a1 = ((i + 1) / SHIELD_ANG_SEGS) * tau
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        for si = 1, numStops - 1 do
            local st0 = SHIELD_RAD_STOPS[si]
            local st1 = SHIELD_RAD_STOPS[si + 1]
            local r0 = rInner + inwardDepth * st0.frac
            local r1 = rInner + inwardDepth * st1.frac
            local al0 = st0.alpha * shipDrawAlpha
            local al1 = st1.alpha * shipDrawAlpha
            pushV(cx + c0 * r0, cy + s0 * r0, st0.r, st0.g, st0.b, al0)
            pushV(cx + c1 * r0, cy + s1 * r0, st0.r, st0.g, st0.b, al0)
            pushV(cx + c1 * r1, cy + s1 * r1, st1.r, st1.g, st1.b, al1)
            pushV(cx + c0 * r0, cy + s0 * r0, st0.r, st0.g, st0.b, al0)
            pushV(cx + c1 * r1, cy + s1 * r1, st1.r, st1.g, st1.b, al1)
            pushV(cx + c0 * r1, cy + s0 * r1, st1.r, st1.g, st1.b, al1)
        end
    end

    shieldRingMesh:setVertices(shieldRingVerts, 1, idx)
    shieldRingMesh:setDrawRange(1, idx)
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 1)
    g.draw(shieldRingMesh)
    g.setBlendMode("alpha")
    return true
end

local afterburnerMesh = nil
local afterburnerVerts = nil
local AB_LEN_SEGS = 20
local AB_CROSS_BANDS = {
    { frac = -1.00, mult = 0.00 },
    { frac = -0.50, mult = 0.30 },
    { frac =  0.00, mult = 1.00 },
    { frac =  0.50, mult = 0.30 },
    { frac =  1.00, mult = 0.00 },
}

local function drawAfterburnerPlumeMesh(g, rootY, length, maxHalfW, t, intensity, rCore, gCore, bCore, rMid, gMid, bMid, rTail, gTail, bTail)
    if not (g and g.newMesh) then return false end
    local bandCount = #AB_CROSS_BANDS
    local vertCount = AB_LEN_SEGS * (bandCount - 1) * 6
    if not afterburnerMesh then
        afterburnerVerts = {}
        for i = 1, vertCount do
            afterburnerVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 0 }
        end
        local ok, m = pcall(g.newMesh, vertCount, "triangles", "stream")
        if ok then afterburnerMesh = m end
    end
    if not afterburnerMesh or not afterburnerVerts then return false end

    local sx, sy, sw, sa, sr, sg, sb = {}, {}, {}, {}, {}, {}, {}
    for i = 0, AB_LEN_SEGS do
        local u = i / AB_LEN_SEGS
        -- Anchored smoothly inside the rear engine bay (u=0 -> rootY) and tapering softly to tip
        local entryFade = math.min(1, u / 0.08)
        local tailFade = (1 - u) ^ 1.55
        -- Slight expansion right out of nozzle then smooth taper
        local widthProfile = (0.36 + 0.64 * math.sin(math.min(1, u * 1.45) * math.pi * 0.5)) * ((1 - u) ^ 0.72)
        local sway = (math.sin(u * 9.5 - t * 28) * 0.65 + math.sin(u * 17.0 - t * 41) * 0.35) * (maxHalfW * 0.22) * u
        sx[i + 1] = sway
        sy[i + 1] = rootY + length * u
        sw[i + 1] = maxHalfW * math.max(0.05, widthProfile)
        sa[i + 1] = intensity * (0.25 + 0.75 * entryFade) * tailFade
        if u < 0.35 then
            local m = u / 0.35
            sr[i + 1] = rCore + (rMid - rCore) * m
            sg[i + 1] = gCore + (gMid - gCore) * m
            sb[i + 1] = bCore + (bMid - bCore) * m
        else
            local m = (u - 0.35) / 0.65
            sr[i + 1] = rMid + (rTail - rMid) * m
            sg[i + 1] = gMid + (gTail - gMid) * m
            sb[i + 1] = bMid + (bTail - bMid) * m
        end
    end

    local idx = 0
    local function pushV(x, y, r, gr, b, a)
        idx = idx + 1
        local v = afterburnerVerts[idx]
        v[1], v[2] = x, y
        v[5], v[6], v[7], v[8] = r, gr, b, math.min(1, a)
    end

    for i = 1, AB_LEN_SEGS do
        local x0, y0, w0, a0 = sx[i], sy[i], sw[i], sa[i]
        local x1, y1, w1, a1 = sx[i + 1], sy[i + 1], sw[i + 1], sa[i + 1]
        local r0, g0, b0 = sr[i], sg[i], sb[i]
        local r1, g1, b1 = sr[i + 1], sg[i + 1], sb[i + 1]
        for bi = 1, bandCount - 1 do
            local cb0 = AB_CROSS_BANDS[bi]
            local cb1 = AB_CROSS_BANDS[bi + 1]
            pushV(x0 + cb0.frac * w0, y0, r0, g0, b0, a0 * cb0.mult)
            pushV(x1 + cb0.frac * w1, y1, r1, g1, b1, a1 * cb0.mult)
            pushV(x1 + cb1.frac * w1, y1, r1, g1, b1, a1 * cb1.mult)
            pushV(x0 + cb0.frac * w0, y0, r0, g0, b0, a0 * cb0.mult)
            pushV(x1 + cb1.frac * w1, y1, r1, g1, b1, a1 * cb1.mult)
            pushV(x0 + cb1.frac * w0, y0, r0, g0, b0, a0 * cb1.mult)
        end
    end

    afterburnerMesh:setVertices(afterburnerVerts, 1, idx)
    afterburnerMesh:setDrawRange(1, idx)
    g.setColor(1, 1, 1, 1)
    g.draw(afterburnerMesh)
    return true
end

local function blendColor(r1, g1, b1, r2, g2, b2, amount)
    return r1 + (r2 - r1) * amount, g1 + (g2 - g1) * amount, b1 + (b2 - b1) * amount
end

function Ship.drawChassis(chassisId, x, y, angle, scale, time, opts)
    opts = opts or {}
    local g = love.graphics
    local t = time or 0
    local pulse = 0.86 + 0.14 * math.sin(t * 6.5)
    local blinkAlpha = opts.blinkAlpha or opts.alpha or 1
    local blinkFlash = opts.blinkFlash or 0
    local odMix = opts.overdriveMix or 0
    local tint = opts.tint
    local tintR = tint and (tint[1] ~= nil and tint[1] or tint.r) or nil
    local tintG = tint and (tint[2] ~= nil and tint[2] or tint.g) or nil
    local tintB = tint and (tint[3] ~= nil and tint[3] or tint.b) or nil
    local tintMix = tint and (tint[4] ~= nil and tint[4] or (tint.mix ~= nil and tint.mix or 0.65)) or 0
    local hasTint = tintR ~= nil and tintG ~= nil and tintB ~= nil
    local locked = opts.locked == true
    local drawScale = scale or 1

    g.push("all")
    g.translate(x, y)
    g.rotate(angle or 0)
    if drawScale ~= 1 then
        g.scale(drawScale, drawScale)
    end
    g.setLineJoin("bevel")

    if locked then
        -- Dark mystery silhouette for locked ??? chassis
        g.setColor(0.05, 0.08, 0.13, 0.92 * blinkAlpha)
        drawSeraphPlates(g, "fill")
        g.setLineWidth(1.2 / math.max(1, drawScale * 0.45))
        g.setColor(0.32, 0.56, 0.70, 0.72 * blinkAlpha)
        drawSeraphPlates(g, "line")
        g.pop()
        return
    end

    local function applyFXColor(r, gr, b, a, flashScale)
        local cr, cg, cb = blendWhite(r, gr, b, blinkFlash * (flashScale or 1))
        if hasTint then
            cr, cg, cb = blendColor(cr, cg, cb, tintR, tintG, tintB, tintMix)
        end
        if odMix > 0 then
            cr, cg, cb = blendColor(cr, cg, cb, 1.0, 0.16, 0.14, odMix)
        end
        g.setColor(cr, cg, cb, a * blinkAlpha)
    end

    -- 1. True contour-following sky-cyan outer bloom (#38dcff) baked from thin ship edges via 2-pass Gaussian blur.
    g.setBlendMode("add", "premultiplied")
    local bloomPulse = 0.92 + 0.08 * pulse
    local glowCanvas = getShipSilhouetteGlowCanvas(g)
    if glowCanvas then
        local invScale = 1 / SHIP_GLOW_SUPERSAMPLE
        local halfSz = SHIP_GLOW_CANVAS_SIZE * 0.5
        applyFXColor(0.220, 0.863, 1.0, math.min(1, 0.96 * bloomPulse + 0.32 * blinkFlash), 1)
        g.draw(glowCanvas, 0, 0, 0, invScale, invScale, halfSz, halfSz)
    else
        local glowMesh = getShipRadialGlowMesh(g)
        if glowMesh then
            applyFXColor(0.220, 0.863, 1.0, (0.45 * bloomPulse + 0.16 * blinkFlash), 1)
            g.draw(glowMesh, 0, 1, 0, 28, 33)
        end
    end
    g.setBlendMode("alpha")

    -- 2. Luminous solid plates: ice-white center spear (#edfaff) + pale-cyan delta wings (#d6f6ff).
    applyFXColor(0.929, 0.980, 1.0, 1, 0.75)
    for _, part in ipairs(SERAPH_CENTER_FILLS) do
        g.polygon("fill", part)
    end
    applyFXColor(0.839, 0.965, 1.0, 1, 0.75)
    g.polygon("fill", SERAPH_WING_LEFT)
    g.polygon("fill", SERAPH_WING_RIGHT)

    -- 3. Crisp anti-aliased edge highlight around all 3 plates.
    g.setLineWidth(0.75 + blinkFlash * 0.5)
    applyFXColor(1, 1, 1, 0.76, 1)
    drawSeraphPlates(g, "line")

    g.pop()
end

function Ship:draw(time)
    local g = love.graphics
    local t = time or 0
    local speed = self:speed()
    local boost = self.boostLevel
    local blinkAlpha, blinkFlash = self:invulnBlinkAlpha()

    local odMix = 0
    if self.overdriveActive then
        odMix = 0.30 + 0.65 * (0.5 + 0.5 * math.sin(t * 28))
    elseif self.overdriveExhausted then
        odMix = 0.15 + 0.35 * (0.5 + 0.5 * math.sin(t * 10))
    end

    local shipDrawAlpha = blinkAlpha
    local ps = self.phaseShiftState
    if ps and ps.active and (ps.duration or 0) > 0 then
        local p = math.max(0, math.min(1, (ps.elapsed or 0) / ps.duration))
        local outAlpha = (1 - p) ^ 1.8
        local inAlpha = p ^ 0.75
        shipDrawAlpha = blinkAlpha * inAlpha

        g.push("all")
        -- Fading-out ghost at departure origin + arrival ring
        if outAlpha > 0.01 then
            Ship.drawChassis(self.chassisId or "striker", ps.originX, ps.originY, ps.angle or self.angle, 1, t, {
                blinkAlpha = outAlpha * blinkAlpha,
                blinkFlash = (1 - p) * 0.5,
                tint = { 0.45, 0.92, 1.0, 0.55 },
            })
            g.setBlendMode("add")
            g.setLineWidth(2.2)
            g.setColor(0.38, 0.88, 1.0, 0.65 * outAlpha)
            g.circle("line", ps.originX, ps.originY, 18 + p * 26)
        end
        -- Phase rift streaks connecting origin and destination (skip across arena wrap)
        local dxPS = (ps.targetX or self.x) - ps.originX
        local dyPS = (ps.targetY or self.y) - ps.originY
        if dxPS * dxPS + dyPS * dyPS <= 320 * 320 then
            g.setBlendMode("add")
            local px, py = -dyPS, dxPS
            local len = math.max(1, math.sqrt(dxPS * dxPS + dyPS * dyPS))
            px, py = px / len, py / len
            for k = -2, 2 do
                local off = k * 5.5
                g.setLineWidth(k == 0 and 2.6 or 1.2)
                g.setColor(0.45, 0.92, 1.0, (k == 0 and 0.65 or 0.35) * (1 - p * 0.7))
                g.line(ps.originX + px * off, ps.originY + py * off,
                    self.x + px * off, self.y + py * off)
            end
        end
        -- Arrival fade-in ring
        g.setBlendMode("add")
        g.setLineWidth(1.8)
        g.setColor(0.65, 0.96, 1.0, 0.70 * (1 - p))
        g.circle("line", self.x, self.y, 34 * (1 - p * 0.55))
        g.pop()
    end

    g.push("all")
    if self:hasShield() then
        local radius = self:hitRadius()
        if not drawShieldRingGradient(g, self.x, self.y, radius, shipDrawAlpha) then
            g.setLineWidth(1.4)
            g.setColor(0.51, 0.88, 1, 0.84 * shipDrawAlpha)
            g.circle("line", self.x, self.y, radius)
        end
        g.setBlendMode("add")
        g.setLineWidth(1.2)
        g.setColor(0.85, 0.98, 1, 0.42 * shipDrawAlpha)
        g.arc("line", "open", self.x, self.y, radius, self.angle - math.pi * 0.75, self.angle - math.pi * 0.25)
        g.setBlendMode("alpha")
    end
    if odMix > 0.05 then
        local odRadius = self:hitRadius() + 5
        g.setBlendMode("add")
        g.setLineWidth(self.overdriveActive and 3.0 or 1.8)
        g.setColor(1.0, 0.16, 0.14, (self.overdriveActive and 0.75 or 0.45) * odMix)
        g.circle("line", self.x, self.y, odRadius)
        g.setBlendMode("alpha")
    end
    if speed > 4 then
        -- The small marker shows momentum, independently of the ship's nose.
        local dx, dy = self.vx / speed, self.vy / speed
        local length = 36 + speed / math.max(1, self.maxSpeed) * 30
        local x, y = self.x + dx * length, self.y + dy * length
        g.setLineWidth(1)
        g.setColor(0.40, 0.85, 0.92, 0.23 * shipDrawAlpha)
        g.line(self.x + dx * 29, self.y + dy * 29, x, y)
        g.circle("line", x, y, 3)
    end

    if self.directionalBarrier and self.directionalBarrier.active then
        local b = self.directionalBarrier
        local bRadius = self:hitRadius() + (Ship.kineticBarrierRadiusOffset or 18)
        local centerAngle = (b.angle or self.angle) - math.pi * 0.5
        local halfArc = b.halfAngleRad or math.rad(12)
        local pulse = 0.88 + 0.12 * math.sin(t * 16)
        if not drawKineticBarrierGradient(g, self.x, self.y, bRadius, centerAngle, halfArc, pulse, shipDrawAlpha) then
            g.setBlendMode("add")
            g.setLineWidth(2.4)
            g.setColor(0.78, 0.98, 1.0, 0.92 * pulse * shipDrawAlpha)
            g.arc("line", "open", self.x, self.y, bRadius, centerAngle - halfArc, centerAngle + halfArc)
            g.setBlendMode("alpha")
        end
    end

    if (self.evadeFlashTimer or 0) > 0 then
        local frac = math.max(0, math.min(1, self.evadeFlashTimer / 0.20))
        g.setBlendMode("add")
        g.setColor(0.55, 0.92, 1.0, 0.45 * frac)
        g.setLineWidth(2.2)
        g.circle("line", self.x, self.y, self:hitRadius() + 6 + (1 - frac) * 14)
        g.setBlendMode("alpha")
    end

    if self.braking and speed > 1 then
        local brakeRadius = self:hitRadius() + 7
        local pulse = 0.78 + math.sin(t * 18) * 0.22
        g.setColor(1.0, 0.58, 0.18, 0.25 * pulse * shipDrawAlpha)
        g.setLineWidth(4.5)
        g.arc("line", "open", self.x, self.y, brakeRadius, t * 2, t * 2 + 4.5)
        g.setColor(1.0, 0.78, 0.30, (0.70 + math.sin(t * 18) * 0.18) * shipDrawAlpha)
        g.setLineWidth(2.2)
        g.arc("line", "open", self.x, self.y, brakeRadius, t * 2, t * 2 + 4.5)
    end

    g.push()
    g.translate(self.x, self.y)
    g.rotate(self.angle)

    -- Twin thrusters aligned with the Delta Seraph tail tabs (x = +-3.0, y = 16.8).
    if boost > 0 and not (ps and ps.active) then
        local bf = self.boostFlame
        local flameScale = (bf and bf.visualScale) or 1.0
        local baseLen = (bf and bf.length and bf.length > 0) and (bf.length - 12) or (86 * flameScale)
        local trail = (baseLen + math.sin(t * 96) * 14 * flameScale) * boost
        if bf and (bf.damage or 0) > 0 then
            g.setBlendMode("add")
            local plumeW = math.max(18, (bf.width or 30) * 0.75)
            local plumeLen = trail + 14
            local rootY = 11.5
            local glowMesh = getShipRadialGlowMesh(g)
            if glowMesh then
                -- Soft volumetric heat bloom bridging the rear engine housing and exhaust jet
                g.setColor(1.0, 0.44, 0.12, 0.42 * boost * shipDrawAlpha)
                g.draw(glowMesh, 0, rootY + plumeLen * 0.34, 0, plumeW * 1.15, plumeLen * 0.62)
                g.setColor(1.0, 0.82, 0.46, 0.65 * boost * shipDrawAlpha)
                g.draw(glowMesh, 0, rootY + 4, 0, 11, 14)
            end
            if drawAfterburnerPlumeMesh(g, rootY, plumeLen, plumeW * 0.95, t, 0.68 * boost * shipDrawAlpha,
                1.0, 0.78, 0.36, 1.0, 0.42, 0.12, 0.92, 0.16, 0.05) then
                drawAfterburnerPlumeMesh(g, rootY, plumeLen * 0.72, plumeW * 0.46, t * 1.15, 0.92 * boost * shipDrawAlpha,
                    1.0, 0.98, 0.90, 1.0, 0.84, 0.42, 1.0, 0.46, 0.14)
            else
                g.setColor(1.0, 0.52, 0.16, boost * 0.65 * shipDrawAlpha)
                g.ellipse("fill", 0, rootY + plumeLen * 0.42, plumeW * 0.55, plumeLen * 0.52)
            end
            g.setBlendMode("alpha")
        else
            g.setColor(0.14, 0.57, 1, boost * 0.20 * shipDrawAlpha)
            g.ellipse("fill", 0, 22 + trail * 0.30, 15, 13 + trail * 0.62)
            for _, side in ipairs({ -1, 1 }) do
                local nx = side * 3.0
                g.setColor(0.20, 0.72, 1, boost * 0.88 * shipDrawAlpha)
                g.polygon("fill", nx - 3.6, 16.8, nx, 22 + trail, nx + 3.6, 16.8)
                g.setColor(0.82, 0.99, 1, boost * shipDrawAlpha)
                g.polygon("fill", nx - 1.8, 16.8, nx, 19 + trail * 0.56, nx + 1.8, 16.8)
                g.setColor(0.48, 0.90, 1, boost * 0.65 * shipDrawAlpha)
                g.setLineWidth(1.6)
                g.line(side * 10, 18, side * 11, 25 + trail * 0.66)
            end
        end
    elseif self.accelerating then
        local flame = 23 + math.sin(t * 57) * 5 + math.sin(t * 31) * 3
        g.setColor(0.18, 0.74, 1, 0.14 * shipDrawAlpha)
        g.ellipse("fill", 0, 22 + flame * 0.25, 12, flame * 0.75 + 7)
        for _, side in ipairs({ -1, 1 }) do
            local nx = side * 3.0
            g.setColor(0.16, 0.62, 1, 0.78 * shipDrawAlpha)
            g.polygon("fill", nx - 2.6, 16.8, nx, 17 + flame, nx + 2.6, 16.8)
            g.setColor(0.48, 0.96, 1, 0.92 * shipDrawAlpha)
            g.polygon("fill", nx - 1.7, 16.8, nx, 17 + flame * 0.68, nx + 1.7, 16.8)
            g.setColor(0.96, 1, 1, shipDrawAlpha)
            g.polygon("fill", nx - 1.0, 16.8, nx, 16 + flame * 0.42, nx + 1.0, 16.8)
        end
    end
    if (self.boostFailTimer or 0) > 0 then
        local dur = self.boostFailDuration or Ship.boostFailDuration
        local failFrac = math.max(0, math.min(1, self.boostFailTimer / dur))
        local failAge = math.max(0, dur - self.boostFailTimer)
        local stutter = 0.40 + 0.60 * (0.5 + 0.5 * math.sin(failAge * 44))
        local sputterAlpha = failFrac * stutter * blinkAlpha
        local coneLen = (30 + 26 * stutter) * (0.35 + 0.65 * failFrac)
        local prevBlend, prevAlphaMode = g.getBlendMode()
        g.setBlendMode("add")

        -- Ship perimeter power-fault flicker ring so the misfire reads around the whole silhouette
        local faultRadius = self:hitRadius() + 3
        g.setLineWidth(4.5 * failFrac)
        g.setColor(1.0, 0.14, 0.16, 0.35 * sputterAlpha)
        g.circle("line", 0, 0, faultRadius)
        g.setLineWidth(1.8 * failFrac)
        g.setColor(1.0, 0.48, 0.36, 0.78 * sputterAlpha)
        g.circle("line", 0, 0, faultRadius)

        -- Rear crimson backfire bloom and sputtering nozzle cones + side vent streaks
        g.setColor(1.0, 0.14, 0.12, 0.38 * sputterAlpha)
        g.ellipse("fill", 0, 26 + coneLen * 0.35, 20 * (0.5 + 0.5 * failFrac), 16 + coneLen * 0.55)
        for _, side in ipairs({ -1, 1 }) do
            local nx = side * 3.2
            g.setColor(0.98, 0.16, 0.12, 0.86 * sputterAlpha)
            g.polygon("fill", nx - 5.2, 16.8, nx, 18 + coneLen, nx + 5.2, 16.8)
            g.setColor(1.0, 0.48, 0.22, 0.94 * sputterAlpha)
            g.polygon("fill", nx - 3.0, 16.8, nx, 17.5 + coneLen * 0.72, nx + 3.0, 16.8)
            g.setColor(1.0, 0.90, 0.72, 0.96 * sputterAlpha)
            g.polygon("fill", nx - 1.4, 16.8, nx, 17.0 + coneLen * 0.42, nx + 1.4, 16.8)
            g.setLineWidth(2.2)
            g.setColor(1.0, 0.36, 0.20, 0.78 * sputterAlpha)
            g.line(side * 11, 18, side * 14, 24 + coneLen * 0.45)
        end

        -- 12 fast-bursting streaking sparks with drag-eased travel
        local seedBase = (self.boostFailSeed or 0) * 17
        local sparkAlpha = (failFrac ^ 1.15) * blinkAlpha
        local u = failAge / dur
        local travelFrac = (1 - (1 - u) * (1 - u)) * 0.65
        local streakLen = 8 + 10 * failFrac
        for i = 1, 12 do
            local h1 = (math.sin((seedBase + i * 11) * 12.9898) * 43758.5453) % 1
            local h2 = (math.sin((seedBase + i * 11 + 3) * 78.233) * 43758.5453) % 1
            local h3 = (math.sin((seedBase + i * 11 + 5) * 37.719) * 43758.5453) % 1
            local side = (i % 2 == 0) and 1 or -1
            local spread = (h1 * 2 - 1) * 0.95
            local spd = 110 + h2 * 130
            local dist = spd * dur * travelFrac
            local dxS, dyS = math.sin(spread), math.cos(spread)
            local sx = side * 3.2 + dxS * dist
            local sy = 17.5 + dyS * dist
            local rad = 1.8 + h3 * 1.6
            g.setLineWidth(rad * 1.1)
            g.setColor(1.0, 0.30, 0.16, 0.68 * sparkAlpha)
            g.line(sx - dxS * streakLen, sy - dyS * streakLen, sx, sy)
            g.setColor(0.98, 0.24, 0.16, 0.48 * sparkAlpha)
            g.circle("fill", sx, sy, rad * 2.5)
            g.setColor(1.0, 0.78, 0.46, 0.96 * sparkAlpha)
            g.circle("fill", sx, sy, rad)
        end
        g.setBlendMode(prevBlend, prevAlphaMode)
    end
    g.pop()

    Ship.drawChassis(self.chassisId or "striker", self.x, self.y, self.angle, 1, t, {
        blinkAlpha = shipDrawAlpha,
        blinkFlash = blinkFlash,
        overdriveMix = odMix,
    })

    g.pop()
end

function Ship:drawDestruction()
    local phase = (self.destructionAge or 0) / self.destructionDuration
    if phase >= 1 then return end
    local g = love.graphics
    local fade = 1 - phase
    local radius = 15 + 62 * phase
    g.setColor(1, 0.37, 0.14, fade * 0.24)
    g.circle("fill", self.x, self.y, radius * 0.6)
    g.setColor(1, 0.91, 0.73, fade * fade)
    g.circle("fill", self.x, self.y, 20 * fade)
    g.setColor(1, 0.59, 0.27, fade)
    g.setLineWidth(1.5 + 2 * fade)
    g.circle("line", self.x, self.y, radius)
    for i = 0, 11 do
        local angle = i * math.pi / 6
        local dx, dy = math.cos(angle), math.sin(angle)
        local reach = radius * (i % 2 == 0 and 0.84 or 1.06)
        g.line(self.x + dx * reach * 0.68, self.y + dy * reach * 0.68,
            self.x + dx * reach, self.y + dy * reach)
    end
end

end
