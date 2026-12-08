local Deps = require("src.core.deps")

return function(deps)
Deps.check("hud_shaders", deps, { "clamp", "fillRoundedArcCell", "setBrightColor", "setColor" })
local clamp = deps.clamp
local fillRoundedArcCell = deps.fillRoundedArcCell
local setBrightColor = deps.setBrightColor
local setColor = deps.setColor

local ARC_CLOUD_SHADER_CODE = [[
extern number u_time;
extern number u_center;
extern number u_halfWidth;
extern number u_litStart;
extern number u_litEnd;
extern number u_endFeather;
extern number u_arcLenPx;
extern number u_radSpanPx;
extern number u_barV;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float sum = 0.0;
    float amp = 0.52;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 4; i++) {
        sum += amp * vnoise(p);
        p = rot * p * 2.04 + vec2(13.7, 29.3);
        amp *= 0.5;
    }
    return sum;
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    float du = (tc.x - u_center) / max(u_halfWidth, 0.001);
    float dv = tc.y < u_barV
        ? (tc.y - u_barV) / max(u_barV, 0.001)
        : (tc.y - u_barV) / max(1.0 - u_barV, 0.001);

    vec2 cloudP = vec2((tc.x - u_center) * u_arcLenPx * 0.055, (tc.y - u_barV) * u_radSpanPx * 0.145);
    vec2 drift1 = vec2(-u_time * 0.34, u_time * 0.18);
    vec2 drift2 = vec2(u_time * 0.21, -u_time * 0.27);

    float warpA = fbm(cloudP * 0.85 + drift1) - 0.5;
    float warpB = fbm(cloudP * 0.95 + vec2(4.2, 7.1) + drift2) - 0.5;
    vec2 warped = vec2(du + warpA * 0.65, dv + warpB * 0.55);

    float r2 = dot(warped, warped);
    float envelope = exp(-r2 * 1.75);
    float billow = fbm(cloudP * 1.35 + vec2(warpA * 1.35, warpB * 1.10) + drift1 * 0.65);

    float wisp = smoothstep(0.16, 0.82, billow * 0.72 + envelope * 0.58) * envelope;
    float mist = envelope * (0.35 + 0.65 * billow);

    float radEdgeMask = smoothstep(0.0, 0.28, tc.y) * smoothstep(1.0, 0.65, tc.y);
    float litMask = smoothstep(u_litStart - u_endFeather * 0.45, u_litStart + u_endFeather, tc.x)
                  * smoothstep(u_litEnd + u_endFeather * 0.45, u_litEnd - u_endFeather, tc.x);
    float arcTailMask = smoothstep(1.65, 0.85, abs(du));

    float density = (wisp * 0.78 + mist * 0.34) * radEdgeMask * litMask * arcTailMask;
    vec3 outerVapor = mix(color.rgb, vec3(1.0), 0.14);
    vec3 innerPuff = mix(color.rgb, vec3(1.0), 0.72);
    vec3 rgb = mix(outerVapor, innerPuff, clamp(wisp * 1.15, 0.0, 1.0));
    return vec4(rgb, clamp(density, 0.0, 1.0) * color.a);
}
]]

local arcCloudShaderInitTried = false
local arcCloudShader = nil

local function getArcCloudShader()
    if arcCloudShaderInitTried then
        return arcCloudShader
    end
    arcCloudShaderInitTried = true
    if love and love.graphics and love.graphics.newShader then
        local ok, shader = pcall(love.graphics.newShader, ARC_CLOUD_SHADER_CODE)
        if ok and shader then
            arcCloudShader = shader
        end
    end
    return arcCloudShader
end

local arcCloudMesh = nil
local arcCloudMeshCapacity = 0
local arcCloudMeshVertices = {}

local function ensureArcCloudMesh(g, count)
    if not arcCloudMesh or count > arcCloudMeshCapacity then
        arcCloudMeshCapacity = math.max(128, count)
        arcCloudMesh = g.newMesh(arcCloudMeshCapacity, "strip", "stream")
    end
end

local function setArcCloudVertex(index, vx, vy, u, v)
    local vert = arcCloudMeshVertices[index]
    if not vert then
        vert = { 0, 0, 0, 0, 1, 1, 1, 1 }
        arcCloudMeshVertices[index] = vert
    end
    vert[1], vert[2], vert[3], vert[4] = vx, vy, u, v
end

local function drawArcCloud(g, x, y, radius, healthStart, healthSweep, litStartA, litEndA, color, alpha, time, centerFrac, halfWidth, strength, rInPad, rOutPad)
    if alpha <= 1e-4 or (strength or 0) <= 1e-4 or radius <= 0 then return end
    local litSpanA = (litEndA or 0) - (litStartA or 0)
    if litSpanA <= 1e-4 then return end

    local litFracStart = (litStartA - healthStart) / healthSweep
    local litFracEnd = (litEndA - healthStart) / healthSweep
    local litFracSpan = litFracEnd - litFracStart
    local litScale = clamp(litFracSpan / 0.08, 0, 1)
    if litScale <= 1e-4 then return end

    local winStartFrac = centerFrac - halfWidth * 1.85
    local winEndFrac = centerFrac + halfWidth * 1.85
    if winEndFrac < litFracStart - 0.06 or winStartFrac > litFracEnd + 0.06 then return end

    local inPad = rInPad or 5.5
    local outPad = rOutPad or 13.5
    local rIn = math.max(1, radius - inPad)
    local rOut = radius + outPad
    local radSpanPx = rOut - rIn
    local barV = (radius - rIn) / radSpanPx

    local endPadA = math.min(0.045, litSpanA * 0.35)
    local stripA0 = math.max(litStartA - endPadA, healthStart + winStartFrac * healthSweep)
    local stripA1 = math.min(litEndA + endPadA, healthStart + winEndFrac * healthSweep)
    if stripA1 <= stripA0 + 1e-4 then return end

    local prevBlend, prevAlphaMode = g.getBlendMode()
    local prevShader = g.getShader and g.getShader() or nil
    local shader = getArcCloudShader()

    if shader and g.setShader then
        local steps = clamp(math.ceil((stripA1 - stripA0) * radius / 3.0), 16, 64)
        local idx = 0
        for i = 0, steps do
            local ang = stripA0 + (stripA1 - stripA0) * (i / steps)
            local u = (ang - healthStart) / healthSweep
            local c, s = math.cos(ang), math.sin(ang)
            idx = idx + 1
            setArcCloudVertex(idx, x + c * rOut, y + s * rOut, u, 1.0)
            idx = idx + 1
            setArcCloudVertex(idx, x + c * rIn, y + s * rIn, u, 0.0)
        end
        ensureArcCloudMesh(g, idx)
        for k = idx + 1, #arcCloudMeshVertices do
            arcCloudMeshVertices[k] = nil
        end
        arcCloudMesh:setVertices(arcCloudMeshVertices, 1, idx)
        arcCloudMesh:setDrawRange(1, idx)

        if shader.send then
            local endFeather = math.min(0.055, math.max(0.008, litFracSpan * 0.42))
            shader:send("u_time", time or 0)
            shader:send("u_center", centerFrac)
            shader:send("u_halfWidth", halfWidth)
            shader:send("u_litStart", litFracStart)
            shader:send("u_litEnd", litFracEnd)
            shader:send("u_endFeather", endFeather)
            shader:send("u_arcLenPx", healthSweep * radius)
            shader:send("u_radSpanPx", radSpanPx)
            shader:send("u_barV", barV)
        end
        g.setBlendMode("add")
        g.setShader(shader)
        g.setColor(color[1], color[2], color[3], strength * alpha * litScale)
        g.draw(arcCloudMesh)
        g.setShader(prevShader)
        g.setBlendMode(prevBlend, prevAlphaMode)
    else
        g.setBlendMode("add")
        local puffCount = 7
        local t = time or 0
        local centerShift = (outPad - inPad) * 0.28
        local radialJitter = math.min(3.0, radSpanPx * 0.22)
        local puffBaseSize = math.min(5.0, radSpanPx * 0.36)
        for k = 1, puffCount do
            local frac = (k - (puffCount + 1) * 0.5) / ((puffCount - 1) * 0.5)
            local puffAng = stripA0 + (stripA1 - stripA0) * ((k - 0.5) / puffCount)
            local puffR = radius + centerShift + math.sin(t * 1.9 + k * 1.7) * radialJitter
            local env = math.exp(-frac * frac * 1.4)
            local puffSize = (puffBaseSize + (puffBaseSize * 0.6) * env) * (0.85 + 0.15 * math.cos(t * 1.4 + k))
            local px = x + math.cos(puffAng) * puffR
            local py = y + math.sin(puffAng) * puffR
            setBrightColor(g, color, 0.35 * env, 0.08 * strength * env * alpha * litScale)
            g.circle("fill", px, py, puffSize * 1.7, 14)
            setBrightColor(g, color, 0.65 * env, 0.14 * strength * env * alpha * litScale)
            g.circle("fill", px, py, puffSize, 14)
        end
        g.setBlendMode(prevBlend, prevAlphaMode)
    end
end

local HULL_STEEL_SHADER_CODE = [[
extern number u_halfT;
extern number u_heat;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float lugHeight(vec2 pPx) {
    float cellSize = 3.55;
    vec2 gp = pPx / cellSize;
    vec2 cid = floor(gp);
    vec2 loc = fract(gp) - 0.5;
    float parity = mod(cid.x + cid.y, 2.0);
    float cs = 0.70710678;
    float sn = parity < 0.5 ? 0.70710678 : -0.70710678;
    vec2 r = vec2(loc.x * cs - loc.y * sn, loc.x * sn + loc.y * cs);
    float ax = abs(r.x) / 0.45;
    if (ax >= 1.0) return 0.0;
    float halfW = 0.185 * (1.0 - ax * ax);
    float ay = abs(r.y) / max(halfW, 0.001);
    if (ay >= 1.0) return 0.0;
    return smoothstep(0.0, 0.75, clamp(1.0 - ay * ay, 0.0, 1.0)) * (1.0 - 0.35 * ax * ax);
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 p = tc;
    float patina = 0.65 * vnoise(p * 0.16) + 0.35 * vnoise(p * 0.38 + vec2(3.1, 7.4));
    float brush = vnoise(vec2(p.x * 0.26, p.y * 1.45)) - 0.5;

    vec2 lightDir = vec2(-0.70710678, 0.70710678);
    float hC = lugHeight(p);
    float hL = lugHeight(p + lightDir * 0.33);
    float hR = lugHeight(p - lightDir * 0.33);
    float hShadow = lugHeight(p + lightDir * 0.62);

    float slope = hR - hL;
    float litFace = clamp(slope * 1.45, 0.0, 1.0);
    float darkFace = clamp(-slope * 1.35, 0.0, 1.0);
    float castShadow = clamp((hShadow - hC) * 1.15, 0.0, 1.0);

    vec3 rawSteel = vec3(0.45, 0.47, 0.50) * (0.72 + 0.46 * patina) + vec3(brush * 0.07);
    vec3 rgb = mix(rawSteel, color.rgb * (0.55 + 0.35 * patina), 0.18);

    rgb *= (1.0 - 0.72 * castShadow);
    rgb = mix(rgb, vec3(0.72, 0.75, 0.79), hC * 0.48);
    rgb *= (1.0 - 0.52 * darkFace);
    rgb += vec3(0.95, 0.97, 1.0) * (litFace * 0.58 + hC * hC * 0.16);

    float vNorm = clamp(p.y / max(u_halfT, 0.001), -1.0, 1.0);
    if (vNorm > 0.66) {
        rgb += vec3(0.14) * ((vNorm - 0.66) / 0.34);
    } else if (vNorm < -0.58) {
        rgb *= 1.0 - 0.34 * ((-0.58 - vNorm) / 0.42);
    }

    rgb = mix(rgb, mix(color.rgb, vec3(1.0), 0.32), clamp(u_heat, 0.0, 1.0) * 0.65);
    return vec4(clamp(rgb, 0.0, 1.0), color.a);
}
]]

local hullSteelShaderInitTried = false
local hullSteelShader = nil

local function getHullSteelShader()
    if hullSteelShaderInitTried then
        return hullSteelShader
    end
    hullSteelShaderInitTried = true
    if love and love.graphics and love.graphics.newShader then
        local ok, shader = pcall(love.graphics.newShader, HULL_STEEL_SHADER_CODE)
        if ok and shader then
            hullSteelShader = shader
        end
    end
    return hullSteelShader
end

local hullSteelMesh = nil
local hullSteelMeshCapacity = 0
local hullSteelMeshVertices = {}

local function ensureHullSteelMesh(g, count)
    if not hullSteelMesh or count > hullSteelMeshCapacity then
        hullSteelMeshCapacity = math.max(128, count)
        hullSteelMesh = g.newMesh(hullSteelMeshCapacity, "strip", "stream")
    end
end

local function setHullSteelVertex(index, vx, vy, u, v)
    local vert = hullSteelMeshVertices[index]
    if not vert then
        vert = { 0, 0, 0, 0, 1, 1, 1, 1 }
        hullSteelMeshVertices[index] = vert
    end
    vert[1], vert[2], vert[3], vert[4] = vx, vy, u, v
end

local function drawHullSteelCell(g, cell, drawColor, halfT, alpha, heat)
    if not cell or cell.n < 2 then return end
    local shader = getHullSteelShader()
    if shader and g.setShader and cell.arcPx and cell.radHalf then
        local count = cell.n * 2
        local ox, oy, ix, iy = cell.ox, cell.oy, cell.ix, cell.iy
        local arcPx, radHalf = cell.arcPx, cell.radHalf
        for k = 1, cell.n do
            setHullSteelVertex(k * 2 - 1, ox[k], oy[k], arcPx[k], radHalf[k])
            setHullSteelVertex(k * 2, ix[k], iy[k], arcPx[k], -radHalf[k])
        end
        ensureHullSteelMesh(g, count)
        for k = count + 1, #hullSteelMeshVertices do
            hullSteelMeshVertices[k] = nil
        end
        hullSteelMesh:setVertices(hullSteelMeshVertices, 1, count)
        hullSteelMesh:setDrawRange(1, count)

        local prevShader = g.getShader and g.getShader() or nil
        if shader.send then
            shader:send("u_halfT", halfT)
            shader:send("u_heat", heat or 0)
        end
        g.setShader(shader)
        g.setColor(drawColor[1], drawColor[2], drawColor[3], 0.94 * alpha)
        g.draw(hullSteelMesh)
        g.setShader(prevShader)
    else
        g.setColor(0.46, 0.48, 0.52, 0.92 * alpha)
        fillRoundedArcCell(g, cell)
    end
end

return {
    drawArcCloud = drawArcCloud,
    drawHullSteelCell = drawHullSteelCell,
}
end
