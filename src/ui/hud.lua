local Units = require("src.core.units")
local ModulesData = require("src.data.modules_data")
local Companions = require("src.combat.companions")
local Hud = {}
Hud.__index = Hud
local pi = math.pi
local tau = pi * 2
local cyan = {0.43, 0.87, 0.95}
local dim = {0.56, 0.77, 0.82}
local amber = {1.00, 0.72, 0.30}
local amberCore = {1.00, 0.90, 0.62}
local white = {1, 1, 1}
local armorRegenGlow = {1.0, 0.86, 0.44}

local primaryElectric = {
    base = {0.14, 0.76, 1.00},
    mid = {0.46, 0.93, 1.00},
    core = {0.90, 0.99, 1.00},
}
local secondaryElectric = {
    base = {1.00, 0.64, 0.14},
    mid = {1.00, 0.84, 0.38},
    core = {1.00, 0.97, 0.80},
}

-- HUD 불투명도 및 근접 페이드 설정 (필요 시 수치 조정)
Hud.BASE_ALPHA = 0.80            -- 기본 불투명도 (80%)
Hud.PROXIMITY_ALPHA = 0.10       -- 개체 근접 시 최소 불투명도 (10%)
Hud.RADIUS = 86                  -- 원형 HUD 외곽 반지름 (px, 점선 테두리 포함)
Hud.BOTTOM_OFFSET = 108          -- 화면 하단에서 HUD 중심까지 거리 (px)
Hud.PROXIMITY_INNER_MARGIN = 18  -- HUD 외곽에서 이 거리 이내면 최소 불투명도 도달 (px)
Hud.PROXIMITY_OUTER_MARGIN = 96  -- HUD 외곽에서 이 거리부터 서서히 투명화 시작 (px)
Hud.FADE_SPEED = 12              -- 불투명도 전환 속도

-- 외곽 반원 무기 쿨다운 / 충전 게이지 설정
Hud.WEAPON_COOLDOWN_THRESHOLD = 1.0
Hud.WEAPON_RING_BASE_RADIUS = 84
Hud.WEAPON_RING_STEP = 7.0
Hud.WEAPON_RING_THICKNESS = 4.0
Hud.WEAPON_HALF_GAP_DEG = 6
Hud.WEAPON_FLASH_DURATION = 0.36

-- 글래스 비네트 배경 (A안): 중심은 투명, 가장자리만 어둡게
Hud.VIGNETTE_RADIUS = 90

-- 바깥 테두리 (D안): 점선 링 + 상단 얇은 아크 + 포인터
Hud.BORDER_DOT_RADIUS = 84
Hud.BORDER_DOT_SPACING = 2.6      -- 점선 간격 (px)
Hud.BORDER_ARC_RADIUS = 80

-- 상단 체력 원형 아크 (A안, 외곽 -> 내부: 실드 / 장갑 / 선체)
Hud.RING_OUTER_RADIUS = 72
Hud.RING_STEP = 10
Hud.HULL_RING_EXTRA_STEP = 2      -- 아머와 헐 사이 추가 간격 (px)
Hud.RING_THICKNESS = 5.0          -- 실드 / 장갑 칸 두께 (px)
Hud.HULL_RING_THICKNESS = 7.0     -- 선체(헐) 칸 두께 (실드/장갑보다 두껍게)
Hud.RING_CORNER_RADIUS = 1.0      -- 실드 / 장갑 칸 모서리 라운딩 반지름 (px)
Hud.HULL_CORNER_RADIUS = 1.2      -- 선체(헐) 칸 모서리 라운딩 반지름 (px)
Hud.RING_GAP = math.rad(3.5)      -- 실드 / 장갑 세그먼트 간 간격
Hud.HULL_RING_GAP = math.rad(9.0) -- 선체(헐) 세그먼트 간 간격 (눈에 잘 띄게)
Hud.TRACK_ALPHA = 0.16            -- 빈 세그먼트 트랙 불투명도
Hud.NEON_BLOOM_SIZE = 5.5         -- 기본 셀 외곽 빛번짐 확산 거리 (px)
Hud.NEON_BLOOM_ALPHA = 0.36       -- 기본 셀 외곽 빛번짐 강도
Hud.SHIELD_OUTWARD_BLOOM = 15.5   -- 실드 외부 방향 추가 빛번짐 확산 거리 (px)
Hud.SHIELD_OUTWARD_ALPHA = 0.56   -- 실드 외부 방향 빛번짐 강도

-- 하단 속도 눈금 스케일 (A안, 좌 -> 우)
Hud.VELOCITY_TICKS = 25
Hud.VELOCITY_TICK_OUTER = 79

-- 중앙 커패시터 도트 매트릭스 (D안)
Hud.CAPACITOR_COLUMNS = 24                 -- 360도 방사형 컬럼 수
Hud.CAPACITOR_ROW_RADII = {21, 27, 33}     -- 안쪽 -> 바깥 도트 행 반지름
Hud.CAPACITOR_DOT_RADII = {1.3, 1.6, 1.9}  -- 행별 도트 크기
Hud.CAPACITOR_ROWS = #Hud.CAPACITOR_ROW_RADII
Hud.CAPACITOR_INNER_RADIUS = Hud.CAPACITOR_ROW_RADII[1]
Hud.CAPACITOR_HUB_RADIUS = 14

local resources = {
    {"shield", "maxShield", "S", cyan, 100},
    {"armor", "maxArmor", "A", {0.91, 0.83, 0.64}, 100},
    {"hull", "maxHull", "H", {0.95, 0.54, 0.43}, 1},
}

local function clamp(value, lo, hi)
    return math.max(lo, math.min(hi, value))
end

local function fraction(value, maximum)
    if not maximum or maximum <= 0 then return 0 end
    return clamp((value or 0) / maximum, 0, 1)
end

local function setColor(g, color, a)
    g.setColor(color[1], color[2], color[3], a)
end

local function setBrightColor(g, color, whiteMix, a)
    local r = color[1] + (1 - color[1]) * whiteMix
    local gr = color[2] + (1 - color[2]) * whiteMix
    local b = color[3] + (1 - color[3]) * whiteMix
    g.setColor(r, gr, b, a)
end

local function radialLine(g, x, y, r0, r1, angle)
    local c, s = math.cos(angle), math.sin(angle)
    g.line(x + c * r0, y + s * r0, x + c * r1, y + s * r1)
end

-- Build outer/inner boundary samples and closed perimeter for a curved rounded-rectangle cell.
local function buildRoundedArcCell(x, y, radius, a0, a1, thickness, cornerRadius, outwardExtra)
    local span = a1 - a0
    if span <= 1e-4 or thickness <= 0 or radius <= 0 then return nil end
    local halfT = thickness * 0.5
    local arcLen = span * radius
    local cr = clamp(cornerRadius or (halfT * 0.85), 0.05, math.min(halfT * 0.92, arcLen * 0.44))
    local capAngle = cr / radius
    local capSteps = 5
    local midSteps = 10
    local outExtra = outwardExtra or 0

    local ox, oy, ix, iy, capWeight, arcPx, radHalf = {}, {}, {}, {}, {}, {}, {}
    local n = 0
    local function addSample(a, h, w)
        n = n + 1
        local c, s = math.cos(a), math.sin(a)
        local rOut = radius + h + outExtra * (0.28 + 0.72 * w)
        local rIn = math.max(1, radius - h)
        ox[n], oy[n] = x + c * rOut, y + s * rOut
        ix[n], iy[n] = x + c * rIn, y + s * rIn
        capWeight[n] = w
        arcPx[n] = (a - a0) * radius
        radHalf[n] = h
    end

    local flatHalf = halfT - cr
    for s = 0, capSteps do
        local theta = (s / capSteps) * (pi * 0.5)
        local u = cr * (1 - math.cos(theta))
        local w = math.sin(theta)
        local h = flatHalf + cr * w
        addSample(a0 + u / radius, h, w)
    end
    local midA0 = a0 + capAngle
    local midA1 = a1 - capAngle
    local midSpan = math.max(0, midA1 - midA0)
    for s = 1, midSteps - 1 do
        addSample(midA0 + midSpan * (s / midSteps), halfT, 1)
    end
    for s = 0, capSteps do
        local theta = (s / capSteps) * (pi * 0.5)
        local u = cr * (1 - math.sin(theta))
        local w = math.cos(theta)
        local h = flatHalf + cr * w
        addSample(a1 - u / radius, h, w)
    end

    local contour = {}
    for k = 1, n do
        contour[#contour + 1] = ox[k]
        contour[#contour + 1] = oy[k]
    end
    for k = n, 1, -1 do
        contour[#contour + 1] = ix[k]
        contour[#contour + 1] = iy[k]
    end
    contour[#contour + 1] = ox[1]
    contour[#contour + 1] = oy[1]
    if n >= 2 then
        contour[#contour + 1] = ox[2]
        contour[#contour + 1] = oy[2]
    end
    return { n = n, ox = ox, oy = oy, ix = ix, iy = iy, capWeight = capWeight, arcPx = arcPx, radHalf = radHalf, contour = contour }
end

local cellMesh = nil
local cellMeshCapacity = 0
local cellMeshVertices = {}

local function ensureCellMesh(g, count)
    if not cellMesh or count > cellMeshCapacity then
        cellMeshCapacity = math.max(128, count)
        cellMesh = g.newMesh(cellMeshCapacity, "strip", "stream")
    end
end

local function setMeshVertex(index, vx, vy, r, gr, b, a)
    local v = cellMeshVertices[index]
    if not v then
        v = { 0, 0, 0, 0, 1, 1, 1, 1 }
        cellMeshVertices[index] = v
    end
    v[1], v[2] = vx, vy
    v[5], v[6], v[7], v[8] = r, gr, b, a
end

local function drawCellMesh(g, count)
    ensureCellMesh(g, count)
    for k = count + 1, #cellMeshVertices do
        cellMeshVertices[k] = nil
    end
    cellMesh:setVertices(cellMeshVertices, 1, count)
    cellMesh:setDrawRange(1, count)
    g.draw(cellMesh)
end

local function fillRoundedArcCell(g, cell)
    if not cell or cell.n < 2 then return end
    local count = cell.n * 2
    local ox, oy, ix, iy = cell.ox, cell.oy, cell.ix, cell.iy
    for k = 1, cell.n do
        setMeshVertex(k * 2 - 1, ox[k], oy[k], 1, 1, 1, 1)
        setMeshVertex(k * 2, ix[k], iy[k], 1, 1, 1, 1)
    end
    drawCellMesh(g, count)
end

-- Draw a smooth hardware-interpolated gradient ring between two concentric cell contours.
local function drawBloomBand(g, innerCell, outerCell, color, whiteMix, inAlphaOut, inAlphaIn, outAlphaOut, outAlphaIn)
    if not innerCell or not outerCell or innerCell.n ~= outerCell.n or innerCell.n < 2 then return end
    local r = color[1] + (1 - color[1]) * whiteMix
    local gr = color[2] + (1 - color[2]) * whiteMix
    local b = color[3] + (1 - color[3]) * whiteMix
    local n = innerCell.n
    local idx = 0

    local function pushPair(x1, y1, a1, x2, y2, a2)
        idx = idx + 1
        setMeshVertex(idx, x1, y1, r, gr, b, a1)
        idx = idx + 1
        setMeshVertex(idx, x2, y2, r, gr, b, a2)
    end

    -- Outer arc (k = 1 .. n): faces outward away from HUD center
    for k = 1, n do
        local w = innerCell.capWeight[k] or 1
        local ia = inAlphaIn + (inAlphaOut - inAlphaIn) * (0.35 + 0.65 * w)
        local oa = outAlphaIn + (outAlphaOut - outAlphaIn) * (0.35 + 0.65 * w)
        pushPair(innerCell.ox[k], innerCell.oy[k], ia, outerCell.ox[k], outerCell.oy[k], oa)
    end
    -- Inner arc (k = n .. 1): faces inward toward HUD center
    for k = n, 1, -1 do
        pushPair(innerCell.ix[k], innerCell.iy[k], inAlphaIn, outerCell.ix[k], outerCell.iy[k], outAlphaIn)
    end
    -- Close loop back to ox[1], oy[1]
    local w1 = innerCell.capWeight[1] or 0
    local ia1 = inAlphaIn + (inAlphaOut - inAlphaIn) * (0.35 + 0.65 * w1)
    local oa1 = outAlphaIn + (outAlphaOut - outAlphaIn) * (0.35 + 0.65 * w1)
    pushPair(innerCell.ox[1], innerCell.oy[1], ia1, outerCell.ox[1], outerCell.oy[1], oa1)

    g.setColor(1, 1, 1, 1)
    drawCellMesh(g, idx)
end

local function strokeRoundedArcCell(g, cell, lineWidth)
    if not cell or #cell.contour < 6 then return end
    g.setLineWidth(lineWidth)
    g.line(cell.contour)
end

-- Empty cell slot with dark glass fill, center guide arc, and rounded border.
local function drawTrackCell(g, x, y, radius, a0, a1, color, thickness, cornerRadius, alpha)
    local cell = buildRoundedArcCell(x, y, radius, a0, a1, thickness, cornerRadius)
    if not cell then return end
    g.setColor(color[1] * 0.14, color[2] * 0.14, color[3] * 0.14, 0.30 * alpha)
    fillRoundedArcCell(g, cell)
    g.setLineWidth(0.9)
    setColor(g, color, Hud.TRACK_ALPHA * alpha)
    g.arc("line", "open", x, y, radius, a0, a1)
    setColor(g, color, (Hud.TRACK_ALPHA + 0.08) * alpha)
    strokeRoundedArcCell(g, cell, 1.05)
end

-- Lit cell with outward-bleeding neon sign bloom, material texture, rounded border, and hot inner filament.
local function tintColor(color, whiteMix)
    if not whiteMix or whiteMix <= 0 then return color end
    local m = clamp(whiteMix, 0, 1)
    return {
        color[1] + (1 - color[1]) * m,
        color[2] + (1 - color[2]) * m,
        color[3] + (1 - color[3]) * m,
    }
end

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

local function drawNeonCell(g, x, y, radius, a0, a1, color, thickness, cornerRadius, alpha, kind, animOpts)
    if a1 - a0 <= 1e-4 then return end
    local isHull = kind == "hull"
    local isShield = kind == "shield"
    local isArmor = kind == "armor"
    local cell = buildRoundedArcCell(x, y, radius, a0, a1, thickness, cornerRadius, 0)
    if not cell then return end

    local bloomMult = (animOpts and animOpts.bloomMult) or 1.0
    local bloomSizeMult = (animOpts and animOpts.bloomSizeMult) or 1.0
    local whiteBoost = (animOpts and animOpts.whiteBoost) or 0
    local coreAlphaMult = (animOpts and animOpts.coreAlphaMult) or 1.0
    local drawColor = tintColor(color, whiteBoost)

    local baseBloom = (Hud.NEON_BLOOM_SIZE or 5.5) * (isHull and 1.15 or 1.0) * bloomSizeMult
    local outwardExtra = (isShield and (Hud.SHIELD_OUTWARD_BLOOM or 15.5) or (isHull and 1.8 or 1.2)) * bloomSizeMult
    local inPeak = (Hud.NEON_BLOOM_ALPHA or 0.36) * (isHull and 1.12 or 1.0) * alpha * bloomMult
    local outPeak = (isShield and (Hud.SHIELD_OUTWARD_ALPHA or 0.56) or ((Hud.NEON_BLOOM_ALPHA or 0.36) * 1.15)) * alpha * bloomMult

    local pad1 = baseBloom * 0.28
    local pad2 = baseBloom * 0.62
    local pad3 = baseBloom
    local angSpread = isShield and 1.35 or 1.0
    local aPad1 = (pad1 * angSpread) / radius
    local aPad2 = (pad2 * angSpread) / radius
    local aPad3 = (pad3 * angSpread) / radius

    local bloom1 = buildRoundedArcCell(
        x, y, radius, a0 - aPad1, a1 + aPad1,
        thickness + pad1 * 2, cornerRadius + pad1 * 0.9, outwardExtra * 0.24
    )
    local bloom2 = buildRoundedArcCell(
        x, y, radius, a0 - aPad2, a1 + aPad2,
        thickness + pad2 * 2, cornerRadius + pad2 * 0.9, outwardExtra * 0.58
    )
    local bloom3 = buildRoundedArcCell(
        x, y, radius, a0 - aPad3, a1 + aPad3,
        thickness + pad3 * 2, cornerRadius + pad3 * 0.9, outwardExtra
    )

    -- 1. Outward-bleeding neon sign bloom (3-stage smooth vertex-alpha gradient)
    local prevBlend, prevAlphaMode = g.getBlendMode()
    g.setBlendMode("add")
    drawBloomBand(g, cell, bloom1, drawColor, 0.22, outPeak, inPeak, outPeak * 0.52, inPeak * 0.42)
    drawBloomBand(g, bloom1, bloom2, drawColor, 0.10, outPeak * 0.52, inPeak * 0.42, outPeak * 0.18, inPeak * 0.12)
    drawBloomBand(g, bloom2, bloom3, drawColor, 0.0, outPeak * 0.18, inPeak * 0.12, 0, 0)
    g.setBlendMode(prevBlend, prevAlphaMode)

    -- 2. Main colored cell body & 3. Hot inner neon core filament (Hull uses diamond-plate steel)
    if isHull then
        drawHullSteelCell(g, cell, drawColor, thickness * 0.5, alpha, whiteBoost)
    else
        setColor(g, drawColor, 0.78 * alpha)
        fillRoundedArcCell(g, cell)

        local coreInset = math.min(thickness * 0.27, 1.8)
        local coreA = coreInset / radius
        if a1 - a0 > coreA * 2.2 then
            local coreCell = buildRoundedArcCell(
                x, y, radius,
                a0 + coreA, a1 - coreA,
                math.max(1.2, thickness - coreInset * 2.1),
                math.max(0.4, cornerRadius - coreInset * 0.7)
            )
            if coreCell then
                setBrightColor(g, drawColor, 0.62, 0.54 * coreAlphaMult * alpha)
                fillRoundedArcCell(g, coreCell)
            end
        end
    end

    -- 3.5 Material texture & smooth sheen overlays inside the cell
    local halfT = thickness * 0.5
    local span = a1 - a0
    if isArmor and span * radius > 5 then
        local ribCount = math.floor((span * radius) / 6.5)
        local rIn = radius - halfT * 0.70
        local rOut = radius + halfT * 0.70
        local da = (halfT * 0.46) / radius
        local shiftA = 1.05 / radius
        for k = 1, ribCount do
            local ra = a0 + span * (k / (ribCount + 1))
            local aIn, aOut = ra - da, ra + da
            if aIn > a0 + 0.01 and aOut + shiftA < a1 - 0.01 then
                g.setLineWidth(0.95)
                g.setColor(0.18, 0.14, 0.08, 0.24 * alpha)
                g.line(
                    x + math.cos(aIn) * rIn, y + math.sin(aIn) * rIn,
                    x + math.cos(aOut) * rOut, y + math.sin(aOut) * rOut
                )
                g.setLineWidth(0.75)
                g.setColor(1.0, 0.96, 0.86, 0.14 * alpha)
                g.line(
                    x + math.cos(aIn + shiftA) * rIn, y + math.sin(aIn + shiftA) * rIn,
                    x + math.cos(aOut + shiftA) * rOut, y + math.sin(aOut + shiftA) * rOut
                )
            end
        end
        if span * radius > 8 then
            g.setLineWidth(0.75)
            g.setColor(1.0, 0.95, 0.84, 0.12 * alpha)
            g.arc("line", "open", x, y, radius - halfT * 0.54, a0 + 0.015, a1 - 0.015)
        end
    end

    -- 4. Glowing rounded neon tube border
    g.setBlendMode("add")
    setBrightColor(g, drawColor, 0.30, (isShield and 0.36 or (isHull and 0.32 or 0.26)) * bloomMult * alpha)
    strokeRoundedArcCell(g, cell, isHull and 2.2 or 2.4)
    g.setBlendMode(prevBlend, prevAlphaMode)

    setBrightColor(g, drawColor, 0.50, 0.97 * alpha)
    strokeRoundedArcCell(g, cell, isHull and 1.15 or 1.2)
end

local function drawArmorDamageTrail(g, x, y, radius, a0, a1, thickness, cornerRadius, alpha, hitFlash)
    if a1 - a0 <= 1e-4 then return end
    local cell = buildRoundedArcCell(x, y, radius, a0, a1, thickness * 0.92, cornerRadius, 0)
    if not cell then return end
    local flashBoost = clamp(hitFlash or 0, 0, 1)
    local prevBlend, prevAlphaMode = g.getBlendMode()
    g.setBlendMode("add")
    g.setColor(1.0, 0.72 + 0.22 * flashBoost, 0.30 + 0.45 * flashBoost, (0.34 + 0.24 * flashBoost) * alpha)
    fillRoundedArcCell(g, cell)
    g.setBlendMode(prevBlend, prevAlphaMode)
    g.setColor(1.0, 0.86, 0.58, (0.58 + 0.26 * flashBoost) * alpha)
    fillRoundedArcCell(g, cell)
end

local function hullHeartbeatPulse(t)
    local period = 1.15
    local u = (t % period) / period
    local p1 = math.exp(-(((u - 0.12) / 0.055) ^ 2))
    local p2 = 0.78 * math.exp(-(((u - 0.30) / 0.065) ^ 2))
    return clamp(math.max(p1, p2), 0, 1)
end

local function computeResourceRadius(ship, resourceIndex)
    local first = (ship and (ship.maxShield or 0) > 0) and 1 or 2
    local isHull = resourceIndex == 3
    return Hud.RING_OUTER_RADIUS - (resourceIndex - first) * Hud.RING_STEP - (isHull and (Hud.HULL_RING_EXTRA_STEP or 0) or 0)
end

local function shatterHash(n)
    local v = math.sin(n * 12.9898 + 78.233) * 43758.5453
    return v - math.floor(v)
end

local function newVitalAnimState()
    return {
        prevShield = nil,
        prevArmor = nil,
        prevHull = nil,
        prevMaxHull = nil,
        shieldRippleTimer = 0,
        shieldRippleDuration = 0.42,
        shieldRippleOrigin = 1.0,
        shieldHitFlash = 0,
        shieldRegenActive = false,
        shieldBoostRegen = false,
        armorTrail = nil,
        armorTrailHold = 0,
        armorHitFlash = 0,
        armorRegenActive = false,
        hullShatters = {},
        shatterSeq = 0,
        prevBattery = nil,
        batteryFlow = 0,
        batteryColAfterglow = {},
        batteryAfterglowDuration = 0.24,
    }
end

local function spawnHullShatter(va, ship, lostSegIdx, maxHull)
    if not va or not maxHull or maxHull <= 0 then return end
    local healthStart, healthSweep = pi * 5 / 6, pi * 4 / 3
    local sweep = healthSweep / maxHull
    local gap = math.min(Hud.HULL_RING_GAP, sweep * 0.35)
    local a0 = healthStart + lostSegIdx * sweep + gap * 0.5
    local a1 = a0 + sweep - gap
    if a1 - a0 <= 1e-4 then return end
    local radius = computeResourceRadius(ship, 3)
    local halfT = (Hud.HULL_RING_THICKNESS or 7.0) * 0.5

    va.shatterSeq = (va.shatterSeq or 0) + 1
    local seedBase = va.shatterSeq * 97 + lostSegIdx * 31

    local cracks = {}
    local crackCount = 5
    for k = 1, crackCount do
        local h1 = shatterHash(seedBase + k * 7 + 1)
        local h2 = shatterHash(seedBase + k * 7 + 2)
        local h3 = shatterHash(seedBase + k * 7 + 3)
        local h4 = shatterHash(seedBase + k * 7 + 4)
        local ca0 = a0 + (a1 - a0) * (0.10 + 0.80 * ((k - 0.5 + (h1 - 0.5) * 0.5) / crackCount))
        local ca1 = ca0 + (h2 - 0.5) * 0.08
        local ca2 = ca1 + (h3 - 0.5) * 0.09
        local r0 = radius - halfT * (0.65 + 0.25 * h4)
        local r1 = radius + (h3 - 0.5) * halfT * 0.65
        local r2 = radius + halfT * (0.65 + 0.25 * h1)
        cracks[#cracks + 1] = {
            math.cos(ca0) * r0, math.sin(ca0) * r0,
            math.cos(ca1) * r1, math.sin(ca1) * r1,
            math.cos(ca2) * r2, math.sin(ca2) * r2,
        }
    end

    local shards = {}
    local shardCount = 14
    for k = 1, shardCount do
        local h1 = shatterHash(seedBase + 100 + k * 11 + 1)
        local h2 = shatterHash(seedBase + 100 + k * 11 + 2)
        local h3 = shatterHash(seedBase + 100 + k * 11 + 3)
        local h4 = shatterHash(seedBase + 100 + k * 11 + 4)
        local h5 = shatterHash(seedBase + 100 + k * 11 + 5)
        local u = clamp((k - 0.5 + (h1 - 0.5) * 0.65) / shardCount, 0.04, 0.96)
        local ang = a0 + (a1 - a0) * u
        local r = radius + (h2 * 2 - 1) * halfT * 0.72
        local ux, uy = math.cos(ang), math.sin(ang)
        local tx, ty = -uy, ux
        local outSpd = 34 + h3 * 71
        local tanSpd = (h4 * 2 - 1) * 32
        local w = 1.6 + h1 * 1.9
        local l = 2.2 + h5 * 2.4
        local verts
        if k % 3 == 0 then
            verts = {
                -l, -w * 0.35,
                l * 0.75, -w * 0.65,
                l, w * 0.45,
                -l * 0.55, w * 0.75,
            }
        else
            verts = {
                -l * 0.85, -w * 0.65,
                l, -w * 0.15,
                -l * 0.35, w * 0.85,
            }
        end
        shards[#shards + 1] = {
            x = ux * r,
            y = uy * r,
            vx = ux * outSpd + tx * tanSpd,
            vy = uy * outSpd + ty * tanSpd,
            rot = ang + (h5 - 0.5) * 1.8,
            vrot = (h2 - 0.5) * 14,
            verts = verts,
            whiteMix = 0.05 + h1 * 0.63,
            lifetime = 0.30 + h4 * 0.18,
            age = 0,
        }
    end

    va.hullShatters[#va.hullShatters + 1] = {
        cracks = cracks,
        crackLife = 0.07,
        shards = shards,
        age = 0,
        maxLife = 0.50,
    }
end

local function drawHullShatters(g, x, y, shatters, color, alpha)
    if not shatters or #shatters == 0 then return end
    for _, burst in ipairs(shatters) do
        if burst.age < burst.crackLife and burst.cracks then
            local crackA = (1 - burst.age / burst.crackLife) * 0.92 * alpha
            g.setLineWidth(0.9)
            setBrightColor(g, color, 0.75, crackA)
            for _, pts in ipairs(burst.cracks) do
                g.line(
                    x + pts[1], y + pts[2],
                    x + pts[3], y + pts[4],
                    x + pts[5], y + pts[6]
                )
            end
        end
        for _, s in ipairs(burst.shards or {}) do
            if s.age < s.lifetime then
                local f = 1 - (s.age / s.lifetime)
                local shardAlpha = (f * f) * 0.92 * alpha
                local cx, cy = x + s.x, y + s.y
                local c, sn = math.cos(s.rot), math.sin(s.rot)
                local v = s.verts
                local poly = {}
                for i = 1, #v, 2 do
                    local lx, ly = v[i], v[i + 1]
                    poly[#poly + 1] = cx + lx * c - ly * sn
                    poly[#poly + 1] = cy + lx * sn + ly * c
                end
                setBrightColor(g, color, s.whiteMix, shardAlpha)
                g.polygon("fill", poly)
            end
        end
    end
end

local function glowLine(g, x, y, r0, r1, angle, color, width, alpha)
    g.setLineWidth(width * 3)
    setColor(g, color, 0.18 * alpha)
    radialLine(g, x, y, r0, r1, angle)
    g.setLineWidth(width)
    setColor(g, color, alpha)
    radialLine(g, x, y, r0, r1, angle)
end

local SOFT_GLOW_SIZE = 64
local SOFT_GLOW_HALF = 32
local SOFT_GLOW_MAX_R = 30.5
local softGlowImage = nil
local softGlowImageInitTried = false

local function getSoftGlowImage()
    if softGlowImageInitTried then
        return softGlowImage
    end
    softGlowImageInitTried = true
    if love and love.image and love.image.newImageData and love.graphics and love.graphics.newImage then
        local ok, img = pcall(function()
            local data = love.image.newImageData(SOFT_GLOW_SIZE, SOFT_GLOW_SIZE)
            data:mapPixel(function(px, py)
                local dx = (px + 0.5) - SOFT_GLOW_HALF
                local dy = (py + 0.5) - SOFT_GLOW_HALF
                local d = math.sqrt(dx * dx + dy * dy) / SOFT_GLOW_MAX_R
                if d >= 1.0 then
                    return 1, 1, 1, 0
                end
                local inv = 1.0 - d * d
                local a = math.exp(-d * d * 5.0) * inv * inv
                return 1, 1, 1, a
            end)
            local image = love.graphics.newImage(data)
            image:setFilter("linear", "linear")
            return image
        end)
        if ok and img then
            softGlowImage = img
        end
    end
    return softGlowImage
end

local function drawSoftRadialGlow(g, cx, cy, outerRadius, color, alpha, haloWhiteMix, coreWhiteMix, haloAlpha, coreAlpha)
    if outerRadius <= 0 or alpha <= 1e-4 then return end
    local prevBlend, prevAlphaMode = g.getBlendMode()
    g.setBlendMode("add")
    local img = getSoftGlowImage()
    if img then
        local scale = outerRadius / SOFT_GLOW_MAX_R
        setBrightColor(g, color, haloWhiteMix or 0.30, (haloAlpha or 0.6) * alpha)
        g.draw(img, cx, cy, 0, scale, scale, SOFT_GLOW_HALF, SOFT_GLOW_HALF)
        if (coreAlpha or 0) > 1e-4 then
            local coreScale = (outerRadius * 0.46) / SOFT_GLOW_MAX_R
            setBrightColor(g, color, coreWhiteMix or 0.78, coreAlpha * alpha)
            g.draw(img, cx, cy, 0, coreScale, coreScale, SOFT_GLOW_HALF, SOFT_GLOW_HALF)
        end
    else
        local steps = 5
        local baseA = (haloAlpha or 0.6) * alpha * 0.35
        for k = steps, 1, -1 do
            local u = k / steps
            local inv = 1 - u * u
            local weight = math.exp(-u * u * 5.0) * inv * inv
            setBrightColor(g, color, (haloWhiteMix or 0.30) + (1 - u) * 0.40, baseA * math.max(0.08, weight))
            g.circle("fill", cx, cy, outerRadius * u, 16)
        end
    end
    g.setBlendMode(prevBlend, prevAlphaMode)
end

-- Radial vignette mesh: transparent glass core darkening toward the rim, fading out past it.
local function buildVignette(g, radius)
    local stops = {{0, 0.15}, {0.35, 0.15}, {0.8, 0.7}, {1, 0}}
    local cr, cg, cb = 0.016, 0.063, 0.11
    local segments = 64
    local vertices = {}
    for s = 1, #stops - 1 do
        local r0, a0 = stops[s][1] * radius, stops[s][2]
        local r1, a1 = stops[s + 1][1] * radius, stops[s + 1][2]
        for i = 0, segments - 1 do
            local t0, t1 = tau * i / segments, tau * (i + 1) / segments
            local c0, s0, c1, s1 = math.cos(t0), math.sin(t0), math.cos(t1), math.sin(t1)
            local p00 = {c0 * r0, s0 * r0, 0, 0, cr, cg, cb, a0}
            local p01 = {c1 * r0, s1 * r0, 0, 0, cr, cg, cb, a0}
            local p10 = {c0 * r1, s0 * r1, 0, 0, cr, cg, cb, a1}
            local p11 = {c1 * r1, s1 * r1, 0, 0, cr, cg, cb, a1}
            vertices[#vertices + 1] = p00
            vertices[#vertices + 1] = p10
            vertices[#vertices + 1] = p11
            vertices[#vertices + 1] = p00
            vertices[#vertices + 1] = p11
            vertices[#vertices + 1] = p01
        end
    end
    return g.newMesh(vertices, "triangles", "static")
end

-- D안 바깥 테두리: 점선 링(활성 게이지가 없는 반원만 유지), 상단 얇은 아크와 양끝 점, 12시 방향 포인터.
local function drawBorder(g, x, y, alpha, hasLeftGauge, hasRightGauge)
    local dotR = Hud.BORDER_DOT_RADIUS
    local count = math.floor(tau * dotR / Hud.BORDER_DOT_SPACING)
    local gap = math.rad(Hud.WEAPON_HALF_GAP_DEG or 6)
    local leftMin, leftMax = pi * 0.5 + gap, pi * 1.5 - gap
    local rightMaxLow, rightMinHigh = pi * 0.5 - gap, pi * 1.5 + gap
    setColor(g, cyan, 0.55 * alpha)
    for i = 0, count - 1 do
        local a = tau * i / count
        local drawDot
        if not hasLeftGauge and not hasRightGauge then
            drawDot = true
        else
            local isLeft = (a >= leftMin and a <= leftMax)
            local isRight = (a <= rightMaxLow or a >= rightMinHigh)
            drawDot = (not hasLeftGauge and isLeft) or (not hasRightGauge and isRight)
        end
        if drawDot then
            g.circle("fill", x + math.cos(a) * dotR, y + math.sin(a) * dotR, 0.5, 6)
        end
    end

    local arcR = Hud.BORDER_ARC_RADIUS
    g.setLineWidth(0.6)
    setColor(g, dim, 0.35 * alpha)
    g.arc("line", "open", x, y, arcR, math.rad(160), math.rad(380))
    setColor(g, cyan, alpha)
    for _, deg in ipairs({210, 330}) do
        local a = math.rad(deg)
        g.circle("fill", x + math.cos(a) * arcR, y + math.sin(a) * arcR, 1, 8)
    end

    -- Downward-pointing triangle at 12 o'clock (a 3-segment circle rotated to aim inward).
    g.push()
    g.translate(x, y - 82.2)
    g.rotate(pi / 2)
    setColor(g, cyan, 0.9 * alpha)
    g.circle("fill", 0, 0, 2.8, 3)
    g.pop()
end

local crimson = {1.00, 0.22, 0.20}
local crimsonCore = {1.00, 0.72, 0.68}
local reserveCol = {0.36, 0.66, 0.84}
local reserveLockedFill = {0.46, 0.31, 0.31}
local capGlowCol = {1.00, 0.36, 0.15}

local function drawCapacitorGlow(g, x, y, batteryFraction, reserveFrac, alpha, time, odActive, odExhausted, odFlash)
    if alpha <= 1e-4 then return end
    if not odActive and not odExhausted and batteryFraction <= 1e-3 then return end

    local breath = 0.5 + 0.5 * math.sin((time or 0) * 2.0)
    local col, amp
    if odActive or odExhausted then
        col = crimson
        amp = (0.20 + 0.38 * (odFlash or 0)) * alpha
    else
        col = capGlowCol
        amp = (0.14 + 0.32 * breath) * alpha * clamp(batteryFraction * 1.35, 0, 1)
    end
    if amp <= 1e-4 then return end

    local cols = Hud.CAPACITOR_COLUMNS
    local depletedCols = (1 - batteryFraction) * cols
    local reserveCols = clamp((reserveFrac or 0) * cols, 0, cols)
    local segs = 48
    local weights = {}
    for i = 0, segs do
        if odActive or odExhausted then
            weights[i] = 1.0
        else
            local colPos = ((i % segs) / segs) * cols
            local sumW, countW = 0, 0
            for d = -2, 2 do
                local cIdx = (math.floor(colPos) + d) % cols
                local cVal = clamp((cIdx + 1) - depletedCols, 0, 1)
                if reserveCols > 0 and cIdx < reserveCols then
                    cVal = cVal * 0.20
                end
                local k = 1 - math.abs(d) * 0.22
                sumW = sumW + cVal * k
                countW = countW + k
            end
            weights[i] = countW > 0 and clamp(sumW / countW, 0, 1) or 0
        end
    end

    local gr, gg, gb = col[1], col[2], col[3]
    local prevBlend, prevAlphaMode = g.getBlendMode()
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 1)

    local function drawGlowBand(rIn, rOut, aIn, aOut, useWeightIn, useWeightOut)
        local idx = 0
        for i = 0, segs do
            local ang = -pi / 2 + (i / segs) * tau
            local cs, sn = math.cos(ang), math.sin(ang)
            local wi = useWeightIn and weights[i] or 1.0
            local wo = useWeightOut and weights[i] or 1.0
            idx = idx + 1
            setMeshVertex(idx, x + cs * rOut, y + sn * rOut, gr, gg, gb, aOut * wo * amp)
            idx = idx + 1
            setMeshVertex(idx, x + cs * rIn, y + sn * rIn, gr, gg, gb, aIn * wi * amp)
        end
        drawCellMesh(g, idx)
    end

    drawGlowBand(0, 14, 0.18, 0.36, false, true)
    drawGlowBand(14, 27, 0.36, 0.62, true, true)
    drawGlowBand(27, 37, 0.62, 0.28, true, true)
    drawGlowBand(37, 49, 0.28, 0.0, true, false)

    g.setBlendMode(prevBlend, prevAlphaMode)
end

local function pickCapacitorFont(fonts, label, displayVal, maxWidth)
    local candidates
    if displayVal >= 10000 then
        candidates = { fonts.capDense, fonts.capCompact, fonts.cap }
    elseif displayVal >= 1000 then
        candidates = { fonts.capCompact, fonts.capDense, fonts.cap }
    else
        candidates = { fonts.cap, fonts.capCompact, fonts.capDense }
    end
    local chosen = nil
    for _, f in ipairs(candidates) do
        if f then
            chosen = f
            if f:getWidth(label) <= maxWidth then
                return f, 1
            end
        end
    end
    if not chosen then return nil, 1 end
    local w = chosen:getWidth(label)
    local sx = w > 0 and math.min(1, maxWidth / w) or 1
    return chosen, sx
end

-- D안 커패시터: 컬럼 x 행 도트 매트릭스. 12시부터 시계방향으로 소등된다.
local function drawCapacitor(g, x, y, batteryFraction, alpha, destroyed, fontOrFonts, opts)
    opts = opts or {}
    local cols = Hud.CAPACITOR_COLUMNS
    local stepAngle = tau / cols
    local depletedCols = (1 - batteryFraction) * cols
    local reserveCols = clamp((opts.reserveFrac or 0) * cols, 0, cols)
    local odActive = opts.overdriveActive == true
    local odExhausted = opts.overdriveExhausted == true
    local t = opts.time or 0
    local odFlash = odActive and (0.45 + 0.55 * (0.5 + 0.5 * math.sin(t * 28)))
        or (odExhausted and (0.30 + 0.40 * (0.5 + 0.5 * math.sin(t * 10))) or 0)
    local flow = opts.batteryFlow or 0
    local flowMag = math.abs(flow)
    local colAfterglow = opts.colAfterglow

    local dotCol = (odActive or odExhausted) and crimson or amber
    local coreCol = (odActive or odExhausted) and crimsonCore or amberCore
    local idleBreath = 0.5 + 0.5 * math.sin(t * 2.0)

    if not destroyed then
        drawCapacitorGlow(g, x, y, batteryFraction, opts.reserveFrac or 0, alpha, t, odActive, odExhausted, odFlash)
    end

    for col = 0, cols - 1 do
        local angle = -pi / 2 + (col + 0.5) * stepAngle
        local c, s = math.cos(angle), math.sin(angle)
        local isReserved = not destroyed and reserveCols > 0 and col < reserveCols
        local charge = destroyed and 0 or clamp((col + 1) - depletedCols, 0, 1)
        for row = 1, Hud.CAPACITOR_ROWS do
            local r = Hud.CAPACITOR_ROW_RADII[row]
            local dot = Hud.CAPACITOR_DOT_RADII[row]
            local px, py = x + c * r, y + s * r
            if odActive and (opts.rawBattery or 0) < 0 then
                g.setColor(crimson[1], crimson[2], crimson[3], (0.25 + 0.65 * odFlash) * alpha)
                g.circle("fill", px, py, dot + 0.5)
            elseif isReserved then
                local rBreath = 0.5 + 0.5 * math.sin(t * 2.4 - row * 0.45)
                setColor(g, reserveLockedFill, (0.52 + 0.18 * rBreath) * alpha)
                g.circle("fill", px, py, dot * 0.78)
                g.setLineWidth(0.75)
                setBrightColor(g, reserveCol, 0.16 * rBreath, (0.42 + 0.24 * rBreath) * alpha)
                g.circle("line", px, py, dot)
            elseif charge > 0.001 then
                if not odActive and not odExhausted then
                    local flowWave = flow > 0
                        and (0.5 + 0.5 * math.sin(t * 7.5 - row * 1.35))
                        or (0.5 + 0.5 * math.sin(t * 11.5 + row * 1.35))
                    local fm = clamp(flowMag, 0, 1)
                    local haloScale = (0.85 + 0.35 * idleBreath) * (1 - fm) + (1 + 0.64 * flowWave) * fm
                    local coreScale = (0.90 + 0.14 * idleBreath) * (1 - fm) + (1 + (flowWave - 0.35) * 0.32) * fm
                    local coreMix = (0.06 * idleBreath) * (1 - fm) + (0.30 * flowWave) * fm

                    local prevBlend, prevAlphaMode = g.getBlendMode()
                    g.setBlendMode("add")
                    setColor(g, capGlowCol, (0.10 + 0.18 * idleBreath) * charge * alpha)
                    g.circle("fill", px, py, dot + 2.0)
                    g.setBlendMode(prevBlend, prevAlphaMode)

                    setBrightColor(g, dotCol, coreMix * 0.5, clamp(0.25 * charge * haloScale, 0, 1) * alpha)
                    g.circle("fill", px, py, dot + 1.2)
                    setBrightColor(g, dotCol, coreMix, clamp((0.35 + 0.65 * charge) * coreScale, 0, 1) * alpha)
                    g.circle("fill", px, py, dot)
                else
                    local boostA = 0.65 + 0.35 * odFlash
                    setColor(g, dotCol, 0.25 * charge * alpha * boostA)
                    g.circle("fill", px, py, dot + 1.2)
                    setColor(g, dotCol, (0.35 + 0.65 * charge) * alpha * boostA)
                    g.circle("fill", px, py, dot)
                end
            else
                g.setLineWidth(0.5)
                local emptyA = (odActive or odExhausted) and (0.28 + 0.42 * odFlash) or 0.25
                setColor(g, dotCol, emptyA * alpha)
                g.circle("line", px, py, dot)
                local ag = (not destroyed and not odActive and not odExhausted and colAfterglow) and (colAfterglow[col] or 0) or 0
                if ag > 0.01 then
                    ag = clamp(ag, 0, 1)
                    local agFade = ag * ag
                    local ar = 0.85 + 0.15 * ag
                    local agG = 0.22 + 0.36 * ag
                    local ab = 0.08 + 0.10 * ag
                    g.setColor(ar, agG, ab, 0.24 * agFade * alpha)
                    g.circle("fill", px, py, dot + 0.9)
                    g.setColor(ar, agG, ab, 0.68 * agFade * alpha)
                    g.circle("fill", px, py, dot * (0.72 + 0.28 * ag))
                end
            end
        end
    end

    -- Hub with crosshair ticks and percentage readout.
    local hub = Hud.CAPACITOR_HUB_RADIUS
    g.setColor(0.012, 0.031, 0.055, 0.9 * alpha)
    g.circle("fill", x, y, hub)
    if odActive or odExhausted then
        g.setColor(crimson[1], crimson[2], crimson[3], (0.22 + 0.32 * odFlash) * alpha)
        g.circle("fill", x, y, hub)
    elseif not destroyed and batteryFraction > 0.001 then
        local prevBlend, prevAlphaMode = g.getBlendMode()
        g.setBlendMode("add")
        g.setLineWidth(3.2)
        setColor(g, capGlowCol, (0.12 + 0.22 * idleBreath) * alpha)
        g.circle("line", x, y, hub)
        g.setBlendMode(prevBlend, prevAlphaMode)
    end
    g.setLineWidth((odActive or odExhausted) and 1.2 or 0.6)
    setColor(g, dotCol, ((odActive or odExhausted) and (0.55 + 0.45 * odFlash) or 0.45) * alpha)
    g.circle("line", x, y, hub)
    setColor(g, dotCol, ((odActive or odExhausted) and (0.7 + 0.3 * odFlash) or 0.6) * alpha)
    for i = 0, 3 do
        radialLine(g, x, y, hub, hub + 2.5, i * pi / 2)
    end
    local fonts = type(fontOrFonts) == "table" and fontOrFonts or {
        cap = fontOrFonts,
        capCompact = fontOrFonts,
        capDense = fontOrFonts,
        capUnit = fontOrFonts,
    }
    local capFont = fonts.cap
    if not destroyed and odActive and (opts.rawBattery or 0) < 0 then
        if capFont then g.setFont(capFont) end
        setColor(g, coreCol, alpha)
        local h = capFont and capFont:getHeight() or 10
        g.printf("OD", x - hub, y - h / 2, hub * 2, "center")
    else
        local displayVal = destroyed and 0 or math.max(0, math.floor((opts.rawBattery or 0) + 0.5))
        local label = Units.formatEnergyNumber(displayVal, 0)
        local maxW = hub * 2 - 4
        local numFont, sx = pickCapacitorFont(fonts, label, displayVal, maxW)
        numFont = numFont or capFont
        if numFont then g.setFont(numFont) end
        setColor(g, coreCol, alpha)
        local numH = numFont and numFont:getHeight() or 10
        local numY = y - numH * 0.5 - 3
        if sx < 1 and numFont then
            g.print(label, x, numY, 0, sx, 1, numFont:getWidth(label) * 0.5, 0)
        else
            g.printf(label, x - hub, numY, hub * 2, "center")
        end
        if fonts.capUnit then
            g.setFont(fonts.capUnit)
        end
        setColor(g, dotCol, 0.85 * alpha)
        g.printf(Units.HUD_ENERGY_UNIT, x - hub, y + 3.5, hub * 2, "center")
    end
end

local function mixPaletteColor(c0, c1, t)
    local u = clamp(t, 0, 1)
    return c0[1] + (c1[1] - c0[1]) * u,
        c0[2] + (c1[2] - c0[2]) * u,
        c0[3] + (c1[3] - c0[3]) * u
end

local function getGaugeWeaponKey(wCfg, fallbackIdx)
    if not wCfg then return tostring(fallbackIdx or 1) end
    return wCfg.slotId or wCfg.moduleId or wCfg.id or ("weapon_" .. tostring(wCfg.weaponIndex or fallbackIdx))
end

local function getGaugeWeaponInterval(turret, wCfg)
    local def = (wCfg and wCfg.defId and ModulesData.get(wCfg.defId))
        or (wCfg and wCfg.weaponIndex and ModulesData.getByWeaponIndex(wCfg.weaponIndex))
        or nil
    local base = (wCfg and wCfg.fireInterval)
        or (def and def.fireInterval)
        or (turret and turret.fireInterval)
        or 0.18
    local cdMult = wCfg and ((wCfg.cooldownMult or 1) * (wCfg.manualCooldownMult or 1)) or 1
    return math.max(0.02, base * cdMult)
end

local function getGaugeDroneBayKey(wCfg, idx, slotTag)
    return Companions.getDroneBayKey(wCfg, idx, slotTag)
end

function Hud.collectWeaponGauges(turret, build, companions)
    companions = companions or (turret and turret.companions) or nil
    local primaryList, secondaryList = {}, {}
    if type(build) == "table" then
        if build.primaryWeaponModules ~= nil or build.secondaryWeaponModules ~= nil then
            primaryList = build.primaryWeaponModules or {}
            secondaryList = build.secondaryWeaponModules or {}
        elseif build.primaryWeapons ~= nil or build.secondaryWeapons ~= nil then
            primaryList = build.primaryWeapons or {}
            secondaryList = build.secondaryWeapons or {}
        elseif build.weaponModules ~= nil then
            for _, wCfg in ipairs(build.weaponModules) do
                if wCfg and (wCfg.weaponIndex or wCfg.fireMode) then
                    if wCfg.slotType == "secondary_weapon" then
                        secondaryList[#secondaryList + 1] = wCfg
                    else
                        primaryList[#primaryList + 1] = wCfg
                    end
                end
            end
        end
    elseif turret and turret.weapon then
        primaryList = { { weaponIndex = turret.weapon } }
    end

    local threshold = Hud.WEAPON_COOLDOWN_THRESHOLD or 1.0
    local function collectSide(list, side, slotTag)
        local out = {}
        for idx, wCfg in ipairs(list) do
            if wCfg and wCfg.installed ~= false and not wCfg.disabled and (wCfg.weaponIndex or wCfg.fireMode or wCfg.ammo or wCfg.droneBay) then
                local key = getGaugeWeaponKey(wCfg, idx)
                local stateKey = side .. ":" .. tostring(idx) .. ":" .. tostring(key)
                if wCfg.ammo then
                    local st = turret and turret.ammoStates and turret.ammoStates[key] or nil
                    local maxCharges = math.max(1, math.floor((st and st.max) or wCfg.ammo.max or 1))
                    local charges = (st and st.count ~= nil) and clamp(math.floor(st.count), 0, maxCharges) or maxCharges
                    local recIv = math.max(0.02, (st and st.rechargeInterval) or wCfg.ammo.rechargeInterval or 1.0)
                    local recTimer = (st and st.rechargeTimer) or 0
                    local nextProg = (charges < maxCharges) and clamp(recTimer / recIv, 0, 1) or 0
                    out[#out + 1] = {
                        key = stateKey,
                        kind = "charges",
                        charges = charges,
                        maxCharges = maxCharges,
                        nextChargeProgress = nextProg,
                        ready = charges >= 1,
                        full = charges >= maxCharges,
                    }
                elseif wCfg.droneBay and wCfg.droneBay.autoDeploy ~= false then
                    local compKey = getGaugeDroneBayKey(wCfg, idx, slotTag)
                    local maxCharges = math.max(1, math.floor(wCfg.droneBay.maxCount or 3))
                    local activeCount = 0
                    if companions and companions.drones then
                        for _, d in ipairs(companions.drones) do
                            if d.ownerKey == compKey and not d.dead and (d.armor or 0) > 0 then
                                activeCount = activeCount + 1
                            end
                        end
                    end
                    activeCount = clamp(activeCount, 0, maxCharges)
                    local spawnIv = math.max(0.25, wCfg.droneBay.spawnInterval or 5.0)
                    local spawner = companions and companions.spawners and companions.spawners[compKey] or nil
                    local nextProg = (activeCount < maxCharges and spawner) and clamp((spawner.timer or 0) / spawnIv, 0, 1) or 0
                    out[#out + 1] = {
                        key = stateKey,
                        kind = "charges",
                        charges = activeCount,
                        maxCharges = maxCharges,
                        nextChargeProgress = nextProg,
                        ready = activeCount >= maxCharges,
                        full = activeCount >= maxCharges,
                    }
                elseif wCfg.weaponIndex or wCfg.fireMode then
                    local interval = getGaugeWeaponInterval(turret, wCfg)
                    if interval >= threshold - 1e-4 then
                        local cd = (turret and turret.weaponCooldowns and turret.weaponCooldowns[key]) or 0
                        local progress = clamp(1 - cd / interval, 0, 1)
                        local ready = cd <= 1e-4
                        out[#out + 1] = {
                            key = stateKey,
                            kind = "cooldown",
                            progress = progress,
                            remaining = cd,
                            interval = interval,
                            ready = ready,
                            full = ready,
                        }
                    end
                end
            end
        end
        return out
    end

    return {
        primary = collectSide(primaryList, "primary", "p"),
        secondary = collectSide(secondaryList, "secondary", "s"),
    }
end

local function drawElectricTrackArc(g, x, y, radius, a0, a1, thickness, palette, alpha)
    local span = a1 - a0
    local absSpan = math.abs(span)
    if absSpan <= 1e-4 or thickness <= 0 or radius <= 0 then return end
    local steps = math.max(4, math.min(40, math.ceil(absSpan * radius / 6)))
    local halfT = thickness * 0.5
    local outerPts, innerPts = {}, {}
    local idx = 0
    for i = 0, steps do
        local u = i / steps
        local a = a0 + span * u
        local c, s = math.cos(a), math.sin(a)
        local ox, oy = x + c * (radius + halfT), y + s * (radius + halfT)
        local ix, iy = x + c * math.max(1, radius - halfT), y + s * math.max(1, radius - halfT)
        idx = idx + 1
        setMeshVertex(idx, ox, oy, palette.base[1] * 0.12, palette.base[2] * 0.12, palette.base[3] * 0.12, 0.36 * alpha)
        idx = idx + 1
        setMeshVertex(idx, ix, iy, palette.base[1] * 0.12, palette.base[2] * 0.12, palette.base[3] * 0.12, 0.36 * alpha)
        outerPts[#outerPts + 1] = ox
        outerPts[#outerPts + 1] = oy
        innerPts[#innerPts + 1] = ix
        innerPts[#innerPts + 1] = iy
    end
    g.setColor(1, 1, 1, 1)
    drawCellMesh(g, idx)

    g.setLineWidth(0.9)
    setColor(g, palette.base, 0.24 * alpha)
    if #outerPts >= 4 then g.line(outerPts) end
    if #innerPts >= 4 then g.line(innerPts) end

    -- Faint dotted centerline guide matching the outer border aesthetic.
    local dotCount = math.max(2, math.floor(absSpan * radius / 3.4))
    setColor(g, palette.mid, 0.22 * alpha)
    for i = 1, dotCount - 1 do
        local a = a0 + span * (i / dotCount)
        g.circle("fill", x + math.cos(a) * radius, y + math.sin(a) * radius, 0.45, 5)
    end
end

local function drawElectricArcSegment(g, x, y, radius, a0, a1, thickness, palette, alpha, time, ringIdx, opts)
    local span = a1 - a0
    local absSpan = math.abs(span)
    if absSpan <= 1e-4 or thickness <= 0 or radius <= 0 then return end
    opts = opts or {}
    local intensity = opts.intensity or 1.0
    local flash = clamp(opts.flash or 0, 0, 1)
    local isReady = opts.isReady == true
    local showHeadSpark = opts.showHeadSpark == true
    local phaseBase = opts.phaseBase or 0
    local t = time or 0
    local steps = math.max(6, math.min(44, math.ceil(absSpan * radius / 5)))
    local halfT = thickness * 0.5
    local ringPhase = (ringIdx - 1) * 1.37

    local prevBlend, prevAlphaMode = g.getBlendMode()

    -- 1. Additive outer electric bloom ribbon
    g.setBlendMode("add")
    local bloomHalf = halfT * (2.05 + 0.35 * flash + (isReady and 0.25 or 0))
    local bloomIdx = 0
    for i = 0, steps do
        local u = i / steps
        local a = a0 + span * u
        local flowPos = phaseBase + absSpan * u
        local wave1 = math.sin(flowPos * 20 - t * 9.5 + ringPhase)
        local endTaper = math.min(1, u * 5.0, (1 - u) * 5.0)
        local c, s = math.cos(a), math.sin(a)
        local rOut = radius + bloomHalf
        local rIn = math.max(1, radius - bloomHalf)
        local br, bg, bb = mixPaletteColor(palette.base, palette.core, 0.25 * flash + (isReady and 0.14 or 0))
        local ba = (0.14 + 0.08 * wave1 + (isReady and 0.10 or 0) + 0.24 * flash) * intensity * alpha * (0.55 + 0.45 * endTaper)
        bloomIdx = bloomIdx + 1
        setMeshVertex(bloomIdx, x + c * rOut, y + s * rOut, br, bg, bb, ba)
        bloomIdx = bloomIdx + 1
        setMeshVertex(bloomIdx, x + c * rIn, y + s * rIn, br, bg, bb, ba)
    end
    g.setColor(1, 1, 1, 1)
    drawCellMesh(g, bloomIdx)

    -- 2. Rippling plasma body strip
    g.setBlendMode("alpha")
    local bodyIdx = 0
    local pts1, pts2 = {}, {}
    for i = 0, steps do
        local u = i / steps
        local a = a0 + span * u
        local flowPos = phaseBase + absSpan * u
        local wave1 = math.sin(flowPos * 20 - t * 9.5 + ringPhase)
        local wave2 = math.sin(flowPos * 37 - t * 15.2 + ringPhase * 1.7)
        local wave3 = math.sin(flowPos * 61 + t * 11.4 - ringPhase * 0.8)
        local endTaper = math.min(1, u * 6.0, (1 - u) * 6.0)
        local bodyHalf = halfT * (0.82 + 0.24 * wave1 + 0.10 * wave2) * (0.72 + 0.28 * endTaper)
        local c, s = math.cos(a), math.sin(a)
        local crest = clamp(0.5 + 0.5 * wave1, 0, 1)
        local mr, mg, mb = mixPaletteColor(palette.base, palette.mid, crest)
        local fr, fg, fb = mixPaletteColor({mr, mg, mb}, palette.core, flash * 0.75 + (isReady and 0.25 or 0))
        local ba = (0.68 + 0.22 * crest + (isReady and 0.12 or 0)) * intensity * alpha
        bodyIdx = bodyIdx + 1
        setMeshVertex(bodyIdx, x + c * (radius + bodyHalf), y + s * (radius + bodyHalf), fr, fg, fb, ba)
        bodyIdx = bodyIdx + 1
        setMeshVertex(bodyIdx, x + c * math.max(1, radius - bodyHalf), y + s * math.max(1, radius - bodyHalf), fr, fg, fb, ba)

        local env = math.sin(u * pi)
        local r1 = radius + halfT * 0.62 * (0.65 * wave1 + 0.35 * wave2) * env
        local r2 = radius + halfT * 0.72 * (-0.55 * wave2 + 0.45 * wave3) * env
        pts1[#pts1 + 1] = x + c * r1
        pts1[#pts1 + 1] = y + s * r1
        pts2[#pts2 + 1] = x + c * r2
        pts2[#pts2 + 1] = y + s * r2
    end
    g.setColor(1, 1, 1, 1)
    drawCellMesh(g, bodyIdx)

    -- 3. Dual crackling electric arc filaments
    g.setBlendMode("add")
    local f1r, f1g, f1b = mixPaletteColor(palette.mid, palette.core, 0.65)
    g.setColor(f1r, f1g, f1b, (0.76 + 0.24 * flash) * intensity * alpha)
    g.setLineWidth(1.35)
    if #pts1 >= 4 then g.line(pts1) end

    setColor(g, palette.core, (0.54 + 0.30 * flash) * intensity * alpha)
    g.setLineWidth(0.95)
    if #pts2 >= 4 then g.line(pts2) end

    -- 4. Leading-edge spark while charging, or subtle cap node when ready
    local hc, hs = math.cos(a1), math.sin(a1)
    local hx, hy = x + hc * radius, y + hs * radius
    if showHeadSpark then
        local spk = 0.75 + 0.25 * math.sin(t * 28 + ringPhase)
        setColor(g, palette.mid, 0.48 * intensity * alpha)
        g.circle("fill", hx, hy, halfT * 1.45 * spk, 10)
        setColor(g, palette.core, 0.96 * intensity * alpha)
        g.circle("fill", hx, hy, halfT * 0.68, 8)
        local dirSign = span >= 0 and 1 or -1
        local tx, ty = -hs * dirSign, hc * dirSign
        local j1 = math.sin(t * 41 + ringPhase) * 2.4
        local j2 = math.cos(t * 37 - ringPhase) * 2.4
        g.setLineWidth(0.95)
        setColor(g, palette.core, 0.85 * intensity * alpha)
        g.line(hx, hy, hx + tx * 3.8 + hc * j1, hy + ty * 3.8 + hs * j1)
        g.line(hx, hy, hx + tx * 2.2 - hc * j2, hy + ty * 2.2 - hs * j2)
    elseif isReady then
        setColor(g, palette.core, (0.55 + 0.35 * flash) * intensity * alpha)
        g.circle("fill", hx, hy, halfT * 0.72, 8)
    end

    g.setBlendMode(prevBlend, prevAlphaMode)
end

local function drawWeaponSideGauges(g, x, y, list, side, palette, alpha, time, weaponStates, destroyed)
    if not list or #list == 0 then return end
    local gapDeg = Hud.WEAPON_HALF_GAP_DEG or 6
    local aStart, aEnd
    if side == "primary" then
        aStart = math.rad(90 + gapDeg)
        aEnd = math.rad(270 - gapDeg)
    else
        aStart = math.rad(90 - gapDeg)
        aEnd = math.rad(-90 + gapDeg)
    end
    local totalSpan = aEnd - aStart
    local baseR = Hud.WEAPON_RING_BASE_RADIUS or Hud.BORDER_DOT_RADIUS
    local stepR = Hud.WEAPON_RING_STEP or 7.0
    local thickness = Hud.WEAPON_RING_THICKNESS or 4.0
    local flashDur = Hud.WEAPON_FLASH_DURATION or 0.36

    for ringIdx, entry in ipairs(list) do
        local radius = baseR + (ringIdx - 1) * stepR
        local st = weaponStates and weaponStates[entry.key] or nil
        local flashNorm = (st and (st.flashTimer or 0) > 0) and clamp(st.flashTimer / flashDur, 0, 1) or 0
        if entry.kind == "cooldown" then
            drawElectricTrackArc(g, x, y, radius, aStart, aEnd, thickness, palette, alpha)
            if not destroyed and (entry.progress or 0) > 0.002 then
                local fillEnd = aStart + totalSpan * clamp(entry.progress, 0, 1)
                drawElectricArcSegment(g, x, y, radius, aStart, fillEnd, thickness, palette, alpha, time, ringIdx, {
                    intensity = entry.ready and 1.0 or 0.88,
                    flash = flashNorm,
                    showHeadSpark = not entry.ready,
                    isReady = entry.ready,
                    phaseBase = 0,
                })
            end
        elseif entry.kind == "charges" then
            local n = math.max(1, entry.maxCharges or 1)
            local segSpan = totalSpan / n
            local gapMag = math.min(math.rad(2.2), math.abs(segSpan) * 0.24)
            local signedGap = totalSpan >= 0 and gapMag or -gapMag
            local absTotal = math.abs(totalSpan)
            for seg = 1, n do
                local s0 = aStart + (seg - 1) * segSpan + signedGap * 0.5
                local s1 = aStart + seg * segSpan - signedGap * 0.5
                drawElectricTrackArc(g, x, y, radius, s0, s1, thickness, palette, alpha)
                if not destroyed then
                    local phaseBase = ((seg - 1) / n) * absTotal
                    if seg <= (entry.charges or 0) then
                        local segFlash = (st and (st.flashSegment == seg or entry.full)) and flashNorm or 0
                        drawElectricArcSegment(g, x, y, radius, s0, s1, thickness, palette, alpha, time, ringIdx, {
                            intensity = entry.full and 1.0 or 0.94,
                            flash = segFlash,
                            showHeadSpark = false,
                            isReady = entry.full or (seg == entry.charges),
                            phaseBase = phaseBase,
                        })
                    elseif seg == (entry.charges or 0) + 1 and (entry.nextChargeProgress or 0) > 0.005 then
                        local partEnd = s0 + (s1 - s0) * clamp(entry.nextChargeProgress, 0, 1)
                        drawElectricArcSegment(g, x, y, radius, s0, partEnd, thickness, palette, alpha, time, ringIdx, {
                            intensity = 0.72,
                            flash = 0,
                            showHeadSpark = true,
                            isReady = false,
                            phaseBase = phaseBase,
                        })
                    end
                end
            end
        end
    end
end

function Hud.new(fontDpiScale)
    local g = love.graphics
    local self = setmetatable({
        fontDpiScale = nil,
        vignette = buildVignette(g, Hud.VIGNETTE_RADIUS),
        alpha = Hud.BASE_ALPHA,
        weaponStates = {},
        outerRadius = Hud.RADIUS,
        vitalAnim = newVitalAnimState(),
    }, Hud)
    self:setFontScale(fontDpiScale or 1)
    return self
end

function Hud:setFontScale(dpiScale)
    local scale = math.max(1, dpiScale or 1)
    if self.fontDpiScale == scale and self.tiny and self.cap and self.capCompact
        and self.capDense and self.capUnit and self.velocity then
        return
    end
    local g = love.graphics
    self.fontDpiScale = scale
    self.tiny = g.newFont(7, "normal", scale)
    self.cap = g.newFont(10, "normal", scale)
    self.capCompact = g.newFont(8, "normal", scale)
    self.capDense = g.newFont(7, "normal", scale)
    self.capUnit = g.newFont(6, "normal", scale)
    self.velocity = g.newFont(15, "normal", scale)
end

function Hud:reset()
    self.alpha = Hud.BASE_ALPHA
    self.weaponStates = {}
    self.outerRadius = Hud.RADIUS
    self.vitalAnim = newVitalAnimState()
end

function Hud:center(width, height)
    return math.floor(width / 2), height - Hud.BOTTOM_OFFSET
end

function Hud:computeTargetAlpha(context, width, height)
    if not context or not width or not height then return Hud.BASE_ALPHA end
    local hx, hy = self:center(width, height)
    local hudRadius = self.outerRadius or Hud.RADIUS
    local inner = Hud.PROXIMITY_INNER_MARGIN
    local outer = math.max(inner + 1e-4, Hud.PROXIMITY_OUTER_MARGIN)
    local camera = context.camera
    local zoom = (camera and camera.zoom) or 1
    local proximity = 0

    local function toScreen(wx, wy)
        if camera and camera.worldToScreen then
            return camera:worldToScreen(wx, wy, width, height)
        end
        return wx, wy
    end

    local function considerCircle(sx, sy, radius)
        if proximity >= 1 then return end
        local dx, dy = sx - hx, sy - hy
        local dist = math.sqrt(dx * dx + dy * dy)
        local gap = dist - (hudRadius + (radius or 0))
        if gap <= inner then
            proximity = 1
        elseif gap < outer then
            local factor = 1 - (gap - inner) / (outer - inner)
            if factor > proximity then proximity = factor end
        end
    end

    local function considerWorldCircle(wx, wy, worldRadius)
        local sx, sy = toScreen(wx, wy)
        considerCircle(sx, sy, (worldRadius or 0) * zoom)
    end

    local function considerWorldRect(wx, wy, rw, rh)
        local sx, sy = toScreen(wx, wy)
        local halfW, halfH = rw * 0.5 * zoom, rh * 0.5 * zoom
        local cx = clamp(hx, sx - halfW, sx + halfW)
        local cy = clamp(hy, sy - halfH, sy + halfH)
        considerCircle(cx, cy, 0)
    end

    -- 1. Player ship (including wrapped ghost near the bottom edge)
    local ship = context.ship
    if ship and (not ship.isDestroyed or not ship:isDestroyed()) then
        local shipRadius = ship.hitRadius and ship:hitRadius() or (ship.radius or 23)
        considerWorldCircle(ship.x, ship.y, shipRadius)
        local arenaH = context.arenaHeight
        if arenaH and ship.y < 80 then
            considerWorldCircle(ship.x, ship.y + arenaH, shipRadius)
        end
    end

    -- 2. Enemies, bosses, and enemy projectiles
    local enemies = context.enemies
    if enemies then
        if enemies.items then
            for _, enemy in ipairs(enemies.items) do
                considerWorldCircle(enemy.x, enemy.y, enemy.radius or 20)
                if proximity >= 1 then break end
            end
        end
        if proximity < 1 and enemies.bosses and enemies.bosses.getActiveColliders then
            for _, col in ipairs(enemies.bosses:getActiveColliders()) do
                if col.tangible ~= false then
                    considerWorldCircle(col.x, col.y, col.radius or 24)
                    if proximity >= 1 then break end
                end
            end
        end
        if proximity < 1 and enemies.fire and enemies.fire.shots then
            for _, shot in ipairs(enemies.fire.shots) do
                local profile = shot.profile
                local r = (profile and profile.radius or 4) + 6
                considerWorldCircle(shot.x, shot.y, r)
                if proximity < 1 and profile and profile.trail and shot.vx and shot.vy then
                    local speed = math.sqrt(shot.vx * shot.vx + shot.vy * shot.vy)
                    if speed > 1e-4 then
                        local trail = math.min(profile.trail, profile.radius + speed * (shot.age or 0))
                        local tailX = shot.x - (shot.vx / speed) * trail
                        local tailY = shot.y - (shot.vy / speed) * trail
                        considerWorldCircle(tailX, tailY, r * 0.6)
                    end
                end
                if proximity >= 1 then break end
            end
        end
    end

    -- 3. Player projectiles / missiles and blasts
    local turret = context.turret
    if proximity < 1 and turret then
        if turret.missiles then
            for _, m in ipairs(turret.missiles) do
                considerWorldCircle(m.x, m.y, 10)
                if proximity >= 1 then break end
            end
        end
        if proximity < 1 and turret.explosions then
            for _, exp in ipairs(turret.explosions) do
                considerWorldCircle(exp.x, exp.y, exp.radius or 24)
                if proximity >= 1 then break end
            end
        end
    end

    -- 4. Stage transition warp gates & reward cards
    local warpGates = context.warpGates
    if proximity < 1 and warpGates and warpGates.gates then
        local w = warpGates.arenaW or context.arenaWidth or width
        local h = warpGates.arenaH or context.arenaHeight or height
        local cardW, cardH = 196, 62
        for _, gate in ipairs(warpGates.gates) do
            considerWorldCircle(gate.x, gate.y, (gate.width or 116) * 0.5)
            local horizontal = (gate.edge == "top" or gate.edge == "bottom")
            local anchorDistX = horizontal and 0 or 118
            local anchorDistY = horizontal and 66 or 0
            local cardCx = clamp(gate.x - (gate.dirX or 0) * anchorDistX, cardW * 0.5 + 14, w - cardW * 0.5 - 14)
            local cardCy = clamp(gate.y - (gate.dirY or 0) * anchorDistY, cardH * 0.5 + 12, h - cardH * 0.5 - 12)
            considerWorldRect(cardCx, cardCy, cardW, cardH)
            if proximity >= 1 then break end
        end
    end

    local eased = proximity * proximity * (3 - 2 * proximity)
    return Hud.BASE_ALPHA + (Hud.PROXIMITY_ALPHA - Hud.BASE_ALPHA) * eased
end

function Hud:updateVitalAnim(dt, ship)
    if not ship then return end
    local stepDt = math.max(0, dt or 0)
    self.vitalAnim = self.vitalAnim or newVitalAnimState()
    local va = self.vitalAnim

    -- Shield: fluid hit ripple & regen activity
    local maxS = ship.maxShield or 0
    local curS = maxS > 0 and clamp(ship.shield or 0, 0, maxS) or 0
    va.shieldRippleTimer = math.max(0, (va.shieldRippleTimer or 0) - stepDt)
    va.shieldHitFlash = math.max(0, (va.shieldHitFlash or 0) - stepDt)
    if va.prevShield ~= nil and curS < va.prevShield - 1e-3 and maxS > 0 then
        va.shieldRippleTimer = va.shieldRippleDuration or 0.42
        va.shieldRippleOrigin = clamp(curS / maxS, 0, 1)
        va.shieldHitFlash = 0.18
    end
    va.shieldBoostRegen = ship.boostShieldRegenBuff ~= nil and (ship.boostShieldRegenBuff.remaining or 0) > 0
    va.shieldRegenActive = (maxS > 0 and curS < maxS - 1e-3) and (
        va.shieldBoostRegen
        or (va.prevShield ~= nil and curS > va.prevShield + 1e-3)
        or ((ship.shieldRegen or 0) > 0 and (ship.shieldRegenTimer or 0) <= 1e-4 and (ship.battery or 0) > 0)
    )
    va.prevShield = curS

    -- Armor: trailing damage bar & repair activity
    local maxA = ship.maxArmor or 0
    local curA = maxA > 0 and clamp(ship.armor or 0, 0, maxA) or 0
    va.armorHitFlash = math.max(0, (va.armorHitFlash or 0) - stepDt)
    if va.prevArmor == nil or va.armorTrail == nil then
        va.armorTrail = curA
    elseif curA < va.prevArmor - 1e-3 then
        va.armorTrail = math.max(va.armorTrail, va.prevArmor)
        va.armorTrailHold = 0.14
        va.armorHitFlash = 0.14
    elseif curA > va.armorTrail then
        va.armorTrail = curA
    end
    if va.armorTrail > curA then
        local recedeDt = stepDt
        if (va.armorTrailHold or 0) > 0 then
            local holdUsed = math.min(recedeDt, va.armorTrailHold)
            va.armorTrailHold = math.max(0, va.armorTrailHold - holdUsed)
            recedeDt = recedeDt - holdUsed
        end
        if recedeDt > 0 then
            local rate = math.max(maxA * 0.45, (va.armorTrail - curA) * 7.5)
            va.armorTrail = math.max(curA, va.armorTrail - rate * recedeDt)
        end
    end
    va.armorRegenActive = (maxA > 0 and curA < maxA - 1e-3) and (
        (va.prevArmor ~= nil and curA > va.prevArmor + 1e-3)
        or (ship.hullHitArmorRegen ~= nil and (ship.hullHitArmorRegen.remaining or 0) > 0)
        or (ship.damageRecoveryStacks ~= nil and #ship.damageRecoveryStacks > 0)
    )
    va.prevArmor = curA

    -- Hull: instant glass-shatter burst on block loss & shard physics
    local maxH = math.max(0, math.floor(ship.maxHull or 0))
    local curH = maxH > 0 and clamp(math.floor(ship.hull or 0), 0, maxH) or 0
    if va.prevHull ~= nil and va.prevMaxHull == maxH and curH < va.prevHull and maxH > 0 then
        for segIdx = curH, va.prevHull - 1 do
            spawnHullShatter(va, ship, segIdx, maxH)
        end
    end
    va.prevHull = curH
    va.prevMaxHull = maxH

    local shatters = va.hullShatters
    if shatters and #shatters > 0 and stepDt > 0 then
        local drag = math.exp(-3.6 * stepDt)
        for i = #shatters, 1, -1 do
            local burst = shatters[i]
            burst.age = burst.age + stepDt
            if burst.age >= burst.maxLife then
                table.remove(shatters, i)
            else
                for _, s in ipairs(burst.shards) do
                    s.age = s.age + stepDt
                    s.vx = s.vx * drag
                    s.vy = s.vy * drag + 65 * stepDt
                    s.x = s.x + s.vx * stepDt
                    s.y = s.y + s.vy * stepDt
                    s.rot = s.rot + s.vrot * stepDt
                end
            end
        end
    end

    -- Battery capacitor: radial flow pulse (charge/drain) & phosphor column afterglow
    local maxB = ship.maxBattery or 0
    local curB = ship.battery or 0
    local usableMax = (ship.usableMaxBattery and ship:usableMaxBattery())
        or math.max(0, maxB - (ship.batteryReserve or 0))
    local curFrac = maxB > 0 and clamp(curB / maxB, 0, 1) or 0
    local prevFrac = (va.prevBattery ~= nil and maxB > 0) and clamp(va.prevBattery / maxB, 0, 1) or curFrac
    local deltaB = (va.prevBattery ~= nil) and (curB - va.prevBattery) or 0
    local isBoosting = ship.boosting == true or (ship.boostLevel or 0) > 0.05
    local targetFlow = 0
    if deltaB < -1e-3 or (isBoosting and curB < usableMax - 1e-3) then
        targetFlow = -1.0
    elseif deltaB > 1e-3 and curB < usableMax - 1e-3 then
        targetFlow = 1.0
    end
    if stepDt > 0 then
        local flowBlend = 1 - math.exp(-10 * stepDt)
        va.batteryFlow = (va.batteryFlow or 0) + (targetFlow - (va.batteryFlow or 0)) * flowBlend
    else
        va.batteryFlow = targetFlow
    end

    va.batteryColAfterglow = va.batteryColAfterglow or {}
    local agDecay = stepDt / (va.batteryAfterglowDuration or 0.24)
    if agDecay > 0 then
        for col, val in pairs(va.batteryColAfterglow) do
            local nextVal = val - agDecay
            if nextVal <= 1e-4 then
                va.batteryColAfterglow[col] = nil
            else
                va.batteryColAfterglow[col] = nextVal
            end
        end
    end
    if va.prevBattery ~= nil and maxB > 0 then
        local cols = Hud.CAPACITOR_COLUMNS
        local prevDep = (1 - prevFrac) * cols
        local curDep = (1 - curFrac) * cols
        for col = 0, cols - 1 do
            local prevC = clamp((col + 1) - prevDep, 0, 1)
            local curC = clamp((col + 1) - curDep, 0, 1)
            if prevC > 0.12 and curC < prevC - 0.05 then
                va.batteryColAfterglow[col] = math.max(va.batteryColAfterglow[col] or 0, clamp(prevC - curC + 0.35, 0.45, 1.0))
            elseif curC > 0.55 then
                va.batteryColAfterglow[col] = nil
            end
        end
    end
    va.prevBattery = curB
end

function Hud:update(dt, context, width, height)
    if context and context.ship then
        self:updateVitalAnim(dt, context.ship)
    end
    if context and (context.build ~= nil or context.turret ~= nil) then
        local gauges = Hud.collectWeaponGauges(context.turret, context.build, context.companions)
        local maxRings = math.max(#gauges.primary, #gauges.secondary)
        self.outerRadius = Hud.RADIUS + math.max(0, maxRings - 1) * (Hud.WEAPON_RING_STEP or 7.0)
        self.weaponStates = self.weaponStates or {}
        local seen = {}
        local stepDt = math.max(0, dt or 0)
        local flashDur = Hud.WEAPON_FLASH_DURATION or 0.36
        local function updateSideStates(list)
            for _, entry in ipairs(list) do
                seen[entry.key] = true
                local st = self.weaponStates[entry.key]
                if not st then
                    st = {
                        flashTimer = 0,
                        wasReady = entry.ready,
                        prevCharges = entry.charges,
                        flashSegment = nil,
                    }
                    self.weaponStates[entry.key] = st
                else
                    st.flashTimer = math.max(0, (st.flashTimer or 0) - stepDt)
                    if entry.kind == "cooldown" then
                        if st.wasReady == false and entry.ready == true then
                            st.flashTimer = flashDur
                            st.flashSegment = nil
                        end
                    elseif entry.kind == "charges" then
                        if st.prevCharges ~= nil and (entry.charges or 0) > st.prevCharges then
                            st.flashTimer = flashDur * 0.85
                            st.flashSegment = entry.charges
                        end
                    end
                    st.wasReady = entry.ready
                    st.prevCharges = entry.charges
                end
            end
        end
        updateSideStates(gauges.primary)
        updateSideStates(gauges.secondary)
        for key in pairs(self.weaponStates) do
            if not seen[key] then
                self.weaponStates[key] = nil
            end
        end
    else
        self.outerRadius = Hud.RADIUS
    end

    local target = self:computeTargetAlpha(context, width, height)
    if not dt or dt <= 0 or self.alpha == nil then
        self.alpha = target
        return self.alpha
    end
    local blend = 1 - math.exp(-Hud.FADE_SPEED * dt)
    self.alpha = self.alpha + (target - self.alpha) * blend
    return self.alpha
end

function Hud:draw(ship, width, height, time, weaponContext)
    local g = love.graphics
    local x, y = self:center(width, height)
    local alpha = clamp(self.alpha or Hud.BASE_ALPHA, 0, 1)
    local speed = math.max(0, ship:speed())
    local velocity = fraction(speed, ship.maxSpeed)
    local battery = fraction(ship.battery, ship.maxBattery)
    local destroyed = ship.isDestroyed and ship:isDestroyed() or false
    local gauges = weaponContext and Hud.collectWeaponGauges(weaponContext.turret, weaponContext.build, weaponContext.companions)
        or { primary = {}, secondary = {} }
    local hasLeftGauge = #gauges.primary > 0
    local hasRightGauge = #gauges.secondary > 0
    g.push("all")
    g.setShader()
    g.setScissor()
    g.setBlendMode("alpha")
    g.setLineStyle("smooth")
    g.setLineWidth(1)

    -- Glass vignette backdrop + hairline housing ring.
    g.setColor(1, 1, 1, alpha)
    g.draw(self.vignette, x, y)
    g.setLineWidth(0.6)
    setColor(g, dim, 0.28 * alpha)
    g.circle("line", x, y, 82)

    drawBorder(g, x, y, alpha, hasLeftGauge, hasRightGauge)
    if hasLeftGauge then
        drawWeaponSideGauges(g, x, y, gauges.primary, "primary", primaryElectric, alpha, time, self.weaponStates, destroyed)
    end
    if hasRightGauge then
        drawWeaponSideGauges(g, x, y, gauges.secondary, "secondary", secondaryElectric, alpha, time, self.weaponStates, destroyed)
    end

    -- Upper rounded segmented arcs (shield -> armor -> hull) with material textures & restrained animations.
    local healthStart, healthSweep = pi * 5 / 6, pi * 4 / 3
    local first = (ship.maxShield or 0) > 0 and 1 or 2
    local t = time or 0
    local va = self.vitalAnim
    local shieldBreathe = 0.90 + 0.10 * math.sin(t * 2.1)
    local shieldSizeBreathe = 0.94 + 0.06 * math.sin(t * 2.1)
    local shieldShimmerPos = ((t * 0.30) % 1.72) - 0.36
    local armorSheenPos = ((t * 0.15) % 1.96) - 0.48
    local shieldRippleActive = va and (va.shieldRippleTimer or 0) > 0 and (va.shieldRippleDuration or 0) > 0
    local shieldRippleFrac = shieldRippleActive and (1 - va.shieldRippleTimer / va.shieldRippleDuration) or 0
    local shieldRippleEnv = shieldRippleActive and (va.shieldRippleTimer / va.shieldRippleDuration) or 0
    local shieldFlash = va and clamp((va.shieldHitFlash or 0) / 0.18, 0, 1) or 0
    local armorFlash = va and clamp((va.armorHitFlash or 0) / 0.14, 0, 1) or 0

    g.setFont(self.tiny)
    for i = first, #resources do
        local resource = resources[i]
        local kind = resource[1]
        local isShield = kind == "shield"
        local isArmor = kind == "armor"
        local isHull = kind == "hull"
        local thickness = isHull and Hud.HULL_RING_THICKNESS or Hud.RING_THICKNESS
        local cornerRadius = isHull and Hud.HULL_CORNER_RADIUS or Hud.RING_CORNER_RADIUS
        local baseGap = isHull and Hud.HULL_RING_GAP or Hud.RING_GAP
        local radius = Hud.RING_OUTER_RADIUS - (i - first) * Hud.RING_STEP - (isHull and (Hud.HULL_RING_EXTRA_STEP or 0) or 0)

        local maximum, unit = ship[resource[2]] or 0, resource[5]
        local value = maximum > 0 and clamp(ship[kind] or 0, 0, maximum) or 0
        local color = resource[4]
        local segments = math.ceil(maximum / unit)
        if segments > 0 then
            local sweep = healthSweep / segments
            local gap = math.min(baseGap, sweep * 0.35)
            local trailVal = (isArmor and va and va.armorTrail) and clamp(va.armorTrail, value, maximum) or value
            local litStartA, litEndA = nil, nil
            for segment = 0, segments - 1 do
                local a0 = healthStart + segment * sweep + gap / 2
                local a1 = a0 + sweep - gap
                local used = segment * unit
                local segCap = math.min(unit, maximum - used)
                local fill = fraction(value - used, segCap)
                local trailFill = isArmor and fraction(trailVal - used, segCap) or fill
                drawTrackCell(g, x, y, radius, a0, a1, color, thickness, cornerRadius, alpha)
                if trailFill > fill + 1e-4 then
                    local tStartA = a0 + (a1 - a0) * fill
                    local tEndA = a0 + (a1 - a0) * trailFill
                    drawArmorDamageTrail(g, x, y, radius, tStartA, tEndA, thickness, cornerRadius, alpha, armorFlash)
                end
                if fill > 0 then
                    local segMinFrac = used / maximum
                    local segMaxFrac = (used + segCap * fill) / maximum
                    local fillEndA = a0 + (a1 - a0) * fill
                    if isShield or isArmor then
                        if not litStartA then litStartA = a0 end
                        litEndA = fillEndA
                    end
                    local animOpts = {}
                    if isShield then
                        local segCenter = (segMinFrac + segMaxFrac) * 0.5
                        local rippleBoost = 0
                        if shieldRippleActive then
                            local front = clamp(va.shieldRippleOrigin or 1, 0, 1) - shieldRippleFrac * 0.95
                            local dist = math.abs(segCenter - front)
                            if dist < 0.22 then
                                rippleBoost = (1 - dist / 0.22) * shieldRippleEnv
                            end
                        end
                        local regenPulse = (va and va.shieldRegenActive)
                            and (0.5 + 0.5 * math.sin(t * (va.shieldBoostRegen and 11.0 or 5.5))) or 0
                        animOpts.bloomMult = shieldBreathe + 0.45 * rippleBoost + (va and va.shieldRegenActive and (0.12 * regenPulse) or 0)
                        animOpts.bloomSizeMult = shieldSizeBreathe + 0.16 * rippleBoost
                        animOpts.whiteBoost = math.max(shieldFlash * 0.55, rippleBoost * 0.45)
                    elseif isArmor then
                        animOpts.bloomMult = 0.98
                        animOpts.bloomSizeMult = 1.0
                        animOpts.whiteBoost = armorFlash * 0.20
                    elseif isHull then
                        if value == 1 and not destroyed then
                            local hb = hullHeartbeatPulse(t)
                            animOpts.bloomMult = 1.0 + 0.65 * hb
                            animOpts.bloomSizeMult = 1.0 + 0.35 * hb
                            animOpts.whiteBoost = 0.26 * hb
                            animOpts.coreAlphaMult = 1.0 + 0.35 * hb
                        else
                            local calm = 0.98 + 0.02 * math.sin(t * 1.4)
                            animOpts.bloomMult = calm
                            animOpts.bloomSizeMult = 1.0
                        end
                    end
                    drawNeonCell(g, x, y, radius, a0, fillEndA, color, thickness, cornerRadius, alpha, kind, animOpts)
                end
            end
            if isShield and litStartA and litEndA and litEndA > litStartA then
                local cloudRippleBoost = 0
                if shieldRippleActive then
                    local front = clamp(va.shieldRippleOrigin or 1, 0, 1) - shieldRippleFrac * 0.95
                    local dist = math.abs(shieldShimmerPos - front)
                    if dist < 0.25 then
                        cloudRippleBoost = (1 - dist / 0.25) * shieldRippleEnv
                    end
                end
                local cloudStrength = 0.42 + 0.28 * cloudRippleBoost + 0.14 * shieldFlash
                local cloudColor = tintColor(color, math.max(shieldFlash * 0.45, cloudRippleBoost * 0.35))
                drawArcCloud(g, x, y, radius, healthStart, healthSweep, litStartA, litEndA, cloudColor, alpha, t, shieldShimmerPos, 0.16, cloudStrength, 5.5, 13.5)
            elseif isArmor and litStartA and litEndA and litEndA > litStartA then
                local cloudStrength = 0.28 + 0.16 * armorFlash
                local cloudColor = tintColor(color, armorFlash * 0.25)
                drawArcCloud(g, x, y, radius, healthStart, healthSweep, litStartA, litEndA, cloudColor, alpha, t + 17.3, armorSheenPos, 0.13, cloudStrength, 5.0, 4.5)
            end
            local total = value / maximum
            if not isHull and total > 0 and total < 1 then
                local markerA = healthStart + healthSweep * total
                local markerHalf = thickness * 0.5 + 1.2
                local mx, my = x + math.cos(markerA) * radius, y + math.sin(markerA) * radius
                if isShield and va and va.shieldRegenActive then
                    local speed = va.shieldBoostRegen and 12.0 or 6.0
                    local pulse = 0.5 + 0.5 * math.sin(t * speed)
                    local glowR = (va.shieldBoostRegen and 11.0 or 8.8) + pulse * 3.2
                    drawSoftRadialGlow(g, mx, my, glowR, cyan, alpha, 0.35, 0.80, 0.42 + 0.40 * pulse, 0.34 + 0.42 * pulse)
                elseif isArmor and va and va.armorRegenActive then
                    local pulse = 0.5 + 0.5 * math.sin(t * 4.5)
                    local glowR = 7.4 + pulse * 2.6
                    drawSoftRadialGlow(g, mx, my, glowR, armorRegenGlow, alpha, 0.20, 0.68, 0.34 + 0.32 * pulse, 0.26 + 0.32 * pulse)
                end
                g.setLineWidth(0.9)
                setColor(g, white, alpha)
                radialLine(g, x, y, radius - markerHalf, radius + markerHalf, markerA)
            end
        end
    end
    if va and va.hullShatters and #va.hullShatters > 0 then
        drawHullShatters(g, x, y, va.hullShatters, resources[3][4], alpha)
    end

    -- Center core: dot-matrix capacitor (depletes clockwise from 12 o'clock).
    local reserveFrac = (ship.maxBattery or 0) > 0 and clamp((ship.batteryReserve or 0) / ship.maxBattery, 0, 1) or 0
    drawCapacitor(g, x, y, battery, alpha, destroyed, {
        cap = self.cap,
        capCompact = self.capCompact,
        capDense = self.capDense,
        capUnit = self.capUnit,
    }, {
        overdriveActive = ship.overdriveActive == true,
        overdriveExhausted = ship.overdriveExhausted == true,
        rawBattery = ship.battery or 0,
        reserveFrac = reserveFrac,
        batteryFlow = va and va.batteryFlow or 0,
        colAfterglow = va and va.batteryColAfterglow or nil,
        time = time or 0,
    })

    -- Lower opening: left-to-right velocity tick scale + readout.
    local ticks = Hud.VELOCITY_TICKS
    local litTicks = math.floor(velocity * (ticks - 1) + 0.5)
    local outer = Hud.VELOCITY_TICK_OUTER
    for k = 0, ticks - 1 do
        local angle = math.rad(140 - k * 100 / (ticks - 1))
        local major = k % 6 == 0
        local inner = major and outer - 6 or outer - 4
        if k <= litTicks and velocity > 0 then
            glowLine(g, x, y, inner, outer, angle, cyan, major and 1.1 or 0.8, alpha)
        else
            g.setLineWidth(0.7)
            setColor(g, dim, 0.25 * alpha)
            radialLine(g, x, y, inner, outer, angle)
        end
    end
    g.setFont(self.velocity)
    if (ship.boostLevel or 0) > 0 then
        g.setColor(0.62, 0.98, 1.00, alpha)
    else
        g.setColor(0.90, 0.98, 1.00, alpha)
    end
    local displaySpeed = Units.pxPerSecToKmPerSec(speed)
    g.printf(tostring(math.floor(displaySpeed + 0.5)), x - 40, y + 43, 80, "center")
    g.setFont(self.tiny)
    setColor(g, cyan, 0.95 * alpha)
    g.printf(Units.HUD_SPEED_UNIT, x - 36, y + 61, 72, "center")

    g.pop()
end

return Hud
