-- 3D tilted Holo-Table Tech Tree renderer & interaction controller embedded inside ArmoryUI.
-- Features:
--   * ArmoryFX 3D perspective tilted board with seamless hangar ship handoff
--   * Armory-styled geometric node housings, subtle intermittent edge light pulses
--   * Undirected-BFS Fog-of-War (+1/+2 clear, +3+ cosmic mist silhouette)
--   * 1.0s perimeter-charge hold-to-unlock / hold-to-unassign (infinite mockup mode)
--   * Fast-fading right perspective hover inspector

local Display = require("src.core.display")
local I18n = require("src.core.i18n")
local Theme = require("src.ui.theme")
local Ship = require("src.combat.ship")
local Sfx = require("src.audio.sfx")
local ArmoryFX = require("src.ui.armory_fx")
local ModulesData = require("src.data.modules_data")
local RigsData = require("src.data.rigs_data")
local PartSpecView = require("src.ui.part_spec_view")

local TechTreeUI = {}
TechTreeUI.__index = TechTreeUI

local P = Theme.menuPalette

local BOARD_CX = 632
local BOARD_CY = 368
local BOARD_RECT = { x = -200, y = -170, w = 1680, h = 1060 }
local INSPECTOR_RIGHT_RECT = { x = 898, y = 106, w = 358, h = 516 }
local INSPECTOR_LEFT_RECT = { x = 24, y = 106, w = 358, h = 516 }
local INSPECTOR_FLIP_TO_LEFT_X = 820
local INSPECTOR_FLIP_TO_RIGHT_X = 440
local INSPECTOR_HYSTERESIS_RIGHT_X = 560
local DEFAULT_CLIP_LEFT_X = 12
local DEFAULT_CLIP_RIGHT_X = Display.VIRTUAL_WIDTH - 12
local DEFAULT_CLIP_TOP_Y = 94.5
local DEFAULT_CLIP_BOT_Y = 637.5
local TREE_BOUND_PAD = 36

local HOLD_DURATION = 1.0
local DEFAULT_ZOOM = 0.43
local MIN_ZOOM = 0.26
local MAX_ZOOM = 1.15
local PULSE_SPEED = 145
local PULSE_TAIL_LEN = 56
local MAX_PULSES = 3

local TIER_RADIUS = {
    start = 46,
    small = 15,
    medium = 22,
    large = 30,
}

local TYPE_COLORS = {
    module          = { 0.36, 0.88, 1.00 }, -- Ice cyan
    rig             = { 0.34, 0.94, 0.72 }, -- Tactical mint
    upgrade_chassis = { 0.56, 0.78, 0.98 }, -- Steel ice
    upgrade_account = { 1.00, 0.82, 0.40 }, -- Warm gold
}

local function hypot(dx, dy)
    return math.sqrt(dx * dx + dy * dy)
end

local function pointInRect(px, py, x, y, w, h)
    return px >= x and px <= x + w and py >= y and py <= y + h
end

local function isNonEmptyString(s)
    return type(s) == "string" and s:match("%S") ~= nil
end

local function resolveUnlockDefs(node)
    local out = {}
    if not node or type(node.unlockTargets) ~= "table" or #node.unlockTargets == 0 then
        return out
    end
    local getter = nil
    if node.nodeType == "module" then
        getter = ModulesData.get
    elseif node.nodeType == "rig" then
        getter = RigsData.get
    end
    if not getter then return out end
    for _, targetId in ipairs(node.unlockTargets) do
        local def = getter(targetId)
        if def then
            out[#out + 1] = def
        end
    end
    return out
end

local function getWrappedTextHeight(font, lineCount)
    local n = math.max(1, lineCount or 1)
    local h = font:getHeight()
    local lh = (font.getLineHeight and font:getLineHeight()) or 1
    return (n - 1) * (h * lh) + h
end

local function getNodeAccentColor(node)
    if not node then return P.iceBright end
    if node.nodeType == "module" then
        return TYPE_COLORS.module
    elseif node.nodeType == "rig" then
        return TYPE_COLORS.rig
    elseif node.unlockScope == "account" then
        return TYPE_COLORS.upgrade_account
    end
    return TYPE_COLORS.upgrade_chassis
end

local function getNodePolygonPoints(cx, cy, r, tier)
    local pts = {}
    if tier == "large" then
        local rot = math.pi / 8
        for i = 0, 7 do
            local a = rot + (i * math.pi * 2) / 8
            pts[#pts + 1] = cx + math.cos(a) * r
            pts[#pts + 1] = cy + math.sin(a) * r
        end
    elseif tier == "medium" then
        for i = 0, 3 do
            local a = -math.pi * 0.5 + (i * math.pi * 2) / 4
            pts[#pts + 1] = cx + math.cos(a) * r
            pts[#pts + 1] = cy + math.sin(a) * r
        end
    elseif tier == "small" then
        local rot = -math.pi / 6
        for i = 0, 5 do
            local a = rot + (i * math.pi * 2) / 6
            pts[#pts + 1] = cx + math.cos(a) * r
            pts[#pts + 1] = cy + math.sin(a) * r
        end
    else
        local segs = 24
        for i = 0, segs - 1 do
            local a = -math.pi * 0.5 + (i * math.pi * 2) / segs
            pts[#pts + 1] = cx + math.cos(a) * r
            pts[#pts + 1] = cy + math.sin(a) * r
        end
    end
    return pts
end

-- Traces fraction [0..1] clockwise around a closed polygon starting from top-most point.
local function drawPartialClosedLoop(pts, frac, lineWidth, r, gCol, b, a)
    local n = #pts
    if n < 4 or frac <= 0.002 then return nil, nil end
    local g = love.graphics

    -- Build ordered vertex pairs starting near top (-pi/2)
    local count = n / 2
    local bestIdx = 1
    local bestY = math.huge
    for i = 1, count do
        local vy = pts[i * 2]
        if vy < bestY then
            bestY = vy
            bestIdx = i
        end
    end

    local ordered = {}
    for k = 0, count do
        local idx = ((bestIdx - 1 + k) % count) + 1
        ordered[#ordered + 1] = { x = pts[idx * 2 - 1], y = pts[idx * 2] }
    end

    local segLens = {}
    local totalLen = 0
    for i = 1, #ordered - 1 do
        local d = hypot(ordered[i + 1].x - ordered[i].x, ordered[i + 1].y - ordered[i].y)
        segLens[i] = d
        totalLen = totalLen + d
    end
    if totalLen <= 1e-4 then return nil, nil end

    local targetLen = totalLen * Theme.clamp(frac, 0, 1)
    local drawPts = { ordered[1].x, ordered[1].y }
    local tipX, tipY = ordered[1].x, ordered[1].y
    local acc = 0

    for i = 1, #ordered - 1 do
        local len = segLens[i]
        local p0, p1 = ordered[i], ordered[i + 1]
        if acc + len <= targetLen + 1e-4 then
            drawPts[#drawPts + 1] = p1.x
            drawPts[#drawPts + 1] = p1.y
            tipX, tipY = p1.x, p1.y
            acc = acc + len
        else
            local rem = targetLen - acc
            local t = (len > 0) and (rem / len) or 0
            tipX = p0.x + (p1.x - p0.x) * t
            tipY = p0.y + (p1.y - p0.y) * t
            drawPts[#drawPts + 1] = tipX
            drawPts[#drawPts + 1] = tipY
            break
        end
    end

    if #drawPts >= 4 then
        g.setLineWidth(lineWidth)
        g.setLineJoin("miter")
        g.setColor(r, gCol, b, a)
        g.line((table.unpack or unpack)(drawPts))
    end
    return tipX, tipY
end

local function drawNodeEmblem(node, cx, cy, r, col, alpha)
    local g = love.graphics
    local er = r * 0.44
    g.setLineWidth(1.5)

    if node.nodeType == "module" then
        local cat = node.category
        if cat == "primary_weapon" or cat == "weapon" then
            g.setColor(col[1], col[2], col[3], 0.22 * alpha)
            g.polygon("fill", cx, cy - er, cx + er * 0.85, cy + er * 0.72, cx - er * 0.85, cy + er * 0.72)
            g.setColor(col[1], col[2], col[3], 0.92 * alpha)
            g.polygon("line", cx, cy - er, cx + er * 0.85, cy + er * 0.72, cx - er * 0.85, cy + er * 0.72)
        elseif cat == "secondary_weapon" then
            g.setColor(col[1], col[2], col[3], 0.22 * alpha)
            g.polygon("fill", cx, cy - er, cx + er, cy, cx, cy + er, cx - er, cy)
            g.setColor(col[1], col[2], col[3], 0.92 * alpha)
            g.polygon("line", cx, cy - er, cx + er, cy, cx, cy + er, cx - er, cy)
        elseif cat == "defense" then
            local h = er * 0.866
            g.setColor(col[1], col[2], col[3], 0.22 * alpha)
            g.polygon("fill", cx - er * 0.5, cy - h, cx + er * 0.5, cy - h, cx + er, cy, cx + er * 0.5, cy + h, cx - er * 0.5, cy + h, cx - er, cy)
            g.setColor(col[1], col[2], col[3], 0.92 * alpha)
            g.polygon("line", cx - er * 0.5, cy - h, cx + er * 0.5, cy - h, cx + er, cy, cx + er * 0.5, cy + h, cx - er * 0.5, cy + h, cx - er, cy)
        elseif cat == "thruster" then
            g.setColor(col[1], col[2], col[3], 0.22 * alpha)
            g.polygon("fill", cx, cy - er, cx + er, cy + er * 0.75, cx, cy + er * 0.22, cx - er, cy + er * 0.75)
            g.setColor(col[1], col[2], col[3], 0.92 * alpha)
            g.polygon("line", cx, cy - er, cx + er, cy + er * 0.75, cx, cy + er * 0.22, cx - er, cy + er * 0.75)
        else
            g.setColor(col[1], col[2], col[3], 0.22 * alpha)
            g.circle("fill", cx, cy, er * 0.78)
            g.setColor(col[1], col[2], col[3], 0.92 * alpha)
            g.circle("line", cx, cy, er * 0.86)
            g.circle("fill", cx, cy, er * 0.24)
        end
    elseif node.nodeType == "rig" then
        -- Twin linked socket diamonds matching Armory socket language
        local dr = er * 0.54
        local dx = dr * 0.85
        g.setColor(col[1], col[2], col[3], 0.24 * alpha)
        g.polygon("fill", cx - dx, cy - dr, cx - dx + dr, cy, cx - dx, cy + dr, cx - dx - dr, cy)
        g.polygon("fill", cx + dx, cy - dr, cx + dx + dr, cy, cx + dx, cy + dr, cx + dx - dr, cy)
        g.setColor(col[1], col[2], col[3], 0.94 * alpha)
        g.polygon("line", cx - dx, cy - dr, cx - dx + dr, cy, cx - dx, cy + dr, cx - dx - dr, cy)
        g.polygon("line", cx + dx, cy - dr, cx + dx + dr, cy, cx + dx, cy + dr, cx + dx - dr, cy)
    else
        -- Upgrade: precision chevron / star core
        if node.tier == "large" then
            g.setColor(col[1], col[2], col[3], 0.24 * alpha)
            g.circle("fill", cx, cy, er * 0.68)
            g.setColor(col[1], col[2], col[3], 0.94 * alpha)
            g.circle("line", cx, cy, er * 0.86)
            g.line(cx - er * 0.45, cy, cx + er * 0.45, cy)
            g.line(cx, cy - er * 0.45, cx, cy + er * 0.45)
        elseif node.tier == "medium" then
            g.setColor(col[1], col[2], col[3], 0.94 * alpha)
            g.line(cx - er * 0.65, cy + er * 0.15, cx, cy - er * 0.55, cx + er * 0.65, cy + er * 0.15)
            g.line(cx - er * 0.45, cy + er * 0.55, cx, cy + er * 0.05, cx + er * 0.45, cy + er * 0.55)
        else
            g.setColor(col[1], col[2], col[3], 0.92 * alpha)
            g.circle("fill", cx, cy, math.max(2.6, er * 0.42))
        end
    end
end

local function samplePointAlongEdge(poly, targetDist)
    local pts = poly.pts
    local cum = poly.cumLen
    local n = #pts
    if n == 0 then return 0, 0 end
    if n == 1 or targetDist <= 0 then return pts[1].x, pts[1].y end
    if targetDist >= poly.totalLen then return pts[n].x, pts[n].y end

    for i = 2, n do
        if cum[i] >= targetDist then
            local segLen = cum[i] - cum[i - 1]
            local t = (segLen > 1e-5) and ((targetDist - cum[i - 1]) / segLen) or 0
            return pts[i - 1].x + (pts[i].x - pts[i - 1].x) * t,
                   pts[i - 1].y + (pts[i].y - pts[i - 1].y) * t
        end
    end
    return pts[n].x, pts[n].y
end

local function drawStatusIcon(cx, cy, r, ok)
    local g = love.graphics
    if ok then
        g.circle("fill", cx, cy, r * 0.65)
    else
        g.setLineWidth(1.4)
        g.line(cx - r * 0.55, cy - r * 0.55, cx + r * 0.55, cy + r * 0.55)
        g.line(cx + r * 0.55, cy - r * 0.55, cx - r * 0.55, cy + r * 0.55)
    end
end

function TechTreeUI.new(techTree)
    return setmetatable({
        techTree = techTree,
        time = 0,
        chassisId = nil,
        cam = {
            x = 0, y = 0, zoom = DEFAULT_ZOOM,
            xTarget = 0, yTarget = 0, zoomTarget = DEFAULT_ZOOM,
        },
        boardTransform = nil,
        neutralBoardTransform = nil,
        staticFrame = nil,
        clipFrame = nil,
        isPanning = false,
        panMoved = false,
        panStartScreenX = 0,
        panStartScreenY = 0,
        panStartCamX = 0,
        panStartCamY = 0,
        mouseX = Display.VIRTUAL_WIDTH * 0.5,
        mouseY = Display.VIRTUAL_HEIGHT * 0.5,
        hoveredNodeId = nil,
        holdNodeId = nil,
        holdAction = nil, -- "unlock" | "unassign"
        holdProgress = 0,
        holdMouseDown = false,
        inspectedNode = nil,
        inspectedChassisId = nil,
        inspectorAlpha = 0,
        inspectorSide = "right",
        pulses = {},
        nextPulseTimer = 0.9,
        ripples = {},
        nodeShakeTimers = {},
    }, TechTreeUI)
end

function TechTreeUI:onEnter(chassisId)
    self.chassisId = chassisId
    self.techTree:ensureChassisInit(chassisId)
    self:cancelHold()
    self.isPanning = false
    self.hoveredNodeId = nil
    self.inspectorAlpha = 0
    self.inspectorSide = "right"
    self.inspectedNode = nil
    self:fitView(true)
end

function TechTreeUI:onChassisChanged(chassisId)
    self.chassisId = chassisId
    self.techTree:ensureChassisInit(chassisId)
    self:cancelHold()
    self.hoveredNodeId = nil
    self.inspectorAlpha = 0
    self.inspectorSide = "right"
    self.inspectedNode = nil
    self.pulses = {}
    self.ripples = {}
    self.nextPulseTimer = 0.6
    self:fitView(false)
end

function TechTreeUI:fitView(immediate)
    local cx, cy = self:clampCamera(self.chassisId, 0, 0, DEFAULT_ZOOM)
    self.cam.xTarget = cx
    self.cam.yTarget = cy
    self.cam.zoomTarget = DEFAULT_ZOOM
    if immediate then
        self.cam.x = cx
        self.cam.y = cy
        self.cam.zoom = DEFAULT_ZOOM
    end
end

function TechTreeUI:_getNeutralBoardTransform()
    if not self.neutralBoardTransform then
        self.neutralBoardTransform = self:computeBoardTransform(1, 0, 0, BOARD_CX, BOARD_CY)
    end
    return self.neutralBoardTransform
end

function TechTreeUI:getTreeBoundRadius(chassisId)
    local cid = chassisId or self.chassisId
    local maxRing = 7
    local ringStep = 110
    if cid and self.techTree then
        local tree = self.techTree:getTree(cid)
        if tree then
            maxRing = math.max(7, tree.maxRing or 7)
            ringStep = tree.ringStep or 110
        end
    end
    return maxRing * ringStep + 34 + TREE_BOUND_PAD
end

function TechTreeUI:getCameraBounds(chassisId, zoom)
    local z = math.max(MIN_ZOOM, tonumber(zoom) or self.cam.zoom or DEFAULT_ZOOM)
    local boundR = self:getTreeBoundRadius(chassisId)
    local t = self:_getNeutralBoardTransform()
    local sf = self.staticFrame

    local leftX = DEFAULT_CLIP_LEFT_X
    local rightX = DEFAULT_CLIP_RIGHT_X
    local topY = (sf and sf.midTopY) or DEFAULT_CLIP_TOP_Y
    local botY = (sf and sf.midBotY) or DEFAULT_CLIP_BOT_Y

    local vLeft = ArmoryFX.unprojectPoint(t, leftX, BOARD_CY)
    local vRight = ArmoryFX.unprojectPoint(t, rightX, BOARD_CY)
    local _, vTop = ArmoryFX.unprojectPoint(t, BOARD_CX, topY)
    local _, vBot = ArmoryFX.unprojectPoint(t, BOARD_CX, botY)

    local leftSpan = math.max(1, BOARD_CX - vLeft)
    local rightSpan = math.max(1, vRight - BOARD_CX)
    local topSpan = math.max(1, BOARD_CY - vTop)
    local botSpan = math.max(1, vBot - BOARD_CY)

    local ax = boundR - rightSpan / z
    local bx = leftSpan / z - boundR
    local minCamX = math.min(ax, bx)
    local maxCamX = math.max(ax, bx)

    local ay = boundR - botSpan / z
    local by = topSpan / z - boundR
    local minCamY = math.min(ay, by)
    local maxCamY = math.max(ay, by)

    return minCamX, maxCamX, minCamY, maxCamY
end

function TechTreeUI:clampCamera(chassisId, camX, camY, zoom)
    local minX, maxX, minY, maxY = self:getCameraBounds(chassisId, zoom)
    return Theme.clamp(camX or 0, minX, maxX), Theme.clamp(camY or 0, minY, maxY)
end

function TechTreeUI:_computeClipFrame(staticFrame, parallaxX, parallaxY)
    local px = parallaxX or 0
    local py = parallaxY or 0
    local leftX = DEFAULT_CLIP_LEFT_X + px * 1.4
    local rightX = DEFAULT_CLIP_RIGHT_X + px * 1.4
    local railBotY = Display.VIRTUAL_HEIGHT - 34 + py * 1.1

    if not (staticFrame and staticFrame.topPts and staticFrame.botPts) then
        local topY = DEFAULT_CLIP_TOP_Y
        local botY = DEFAULT_CLIP_BOT_Y
        local rectPoly = { leftX, topY, rightX, topY, rightX, botY, leftX, botY }
        return {
            leftX = leftX,
            rightX = rightX,
            railBotY = railBotY,
            lt0x = leftX, lt0y = topY, lt1x = leftX, midTopY = topY, rt0x = rightX, rt1x = rightX, rt1y = topY,
            lb0x = leftX, lb0y = botY, lb1x = leftX, midBotY = botY, rb0x = rightX, rb1x = rightX, rb1y = botY,
            leftTopSlope = 0, rightTopSlope = 0, leftBotSlope = 0, rightBotSlope = 0,
            leftPoly = rectPoly,
            centerPoly = rectPoly,
            rightPoly = rectPoly,
        }
    end

    local tp = staticFrame.topPts
    local bp = staticFrame.botPts
    local lt0x, lt0y, lt1x, midTopY, rt0x, _, rt1x, rt1y = tp[1], tp[2], tp[3], tp[4], tp[5], tp[6], tp[7], tp[8]
    local lb0x, lb0y, lb1x, midBotY, rb0x, _, rb1x, rb1y = bp[1], bp[2], bp[3], bp[4], bp[5], bp[6], bp[7], bp[8]

    local leftTopSlope = (lt1x ~= lt0x) and ((midTopY - lt0y) / (lt1x - lt0x)) or 0
    local rightTopSlope = (rt1x ~= rt0x) and ((rt1y - midTopY) / (rt1x - rt0x)) or 0
    local leftBotSlope = (lb1x ~= lb0x) and ((midBotY - lb0y) / (lb1x - lb0x)) or 0
    local rightBotSlope = (rb1x ~= rb0x) and ((rb1y - midBotY) / (rb1x - rb0x)) or 0

    local topLeftY = lt0y + (leftX - lt0x) * leftTopSlope
    local topRightY = rt1y + (rightX - rt1x) * rightTopSlope
    local botLeftOuterY = math.min(railBotY - 18, lb0y + (leftX - lb0x) * leftBotSlope)
    local botLeftInnerY = math.min(railBotY - 8, lb0y + (leftX + 10 - lb0x) * leftBotSlope)
    local botRightOuterY = math.min(railBotY - 18, rb1y + (rightX - rb1x) * rightBotSlope)
    local botRightInnerY = math.min(railBotY - 8, rb1y + (rightX - 10 - rb1x) * rightBotSlope)

    return {
        leftX = leftX,
        rightX = rightX,
        railBotY = railBotY,
        lt0x = lt0x, lt0y = lt0y, lt1x = lt1x, midTopY = midTopY, rt0x = rt0x, rt1x = rt1x, rt1y = rt1y,
        lb0x = lb0x, lb0y = lb0y, lb1x = lb1x, midBotY = midBotY, rb0x = rb0x, rb1x = rb1x, rb1y = rb1y,
        leftTopSlope = leftTopSlope,
        rightTopSlope = rightTopSlope,
        leftBotSlope = leftBotSlope,
        rightBotSlope = rightBotSlope,
        leftPoly = {
            leftX, topLeftY,
            lt1x, midTopY,
            lb1x, midBotY,
            leftX + 10, botLeftInnerY,
            leftX, botLeftOuterY,
        },
        centerPoly = {
            lt1x, midTopY,
            rt0x, midTopY,
            rb0x, midBotY,
            lb1x, midBotY,
        },
        rightPoly = {
            rt0x, midTopY,
            rightX, topRightY,
            rightX, botRightOuterY,
            rightX - 10, botRightInnerY,
            rb0x, midBotY,
        },
    }
end

function TechTreeUI:isScreenPointInBounds(sx, sy)
    local f = self.clipFrame
    if not f then
        return sx >= DEFAULT_CLIP_LEFT_X and sx <= DEFAULT_CLIP_RIGHT_X
            and sy >= DEFAULT_CLIP_TOP_Y and sy <= DEFAULT_CLIP_BOT_Y
    end
    if sx < f.leftX or sx > f.rightX then
        return false
    end

    local topY
    if sx < f.lt1x then
        topY = f.lt0y + (sx - f.lt0x) * f.leftTopSlope
    elseif sx > f.rt0x then
        topY = f.midTopY + (sx - f.rt0x) * f.rightTopSlope
    else
        topY = f.midTopY
    end

    local botY
    if sx < f.lb1x then
        botY = f.lb0y + (sx - f.lb0x) * f.leftBotSlope
    elseif sx > f.rb0x then
        botY = f.midBotY + (sx - f.rb0x) * f.rightBotSlope
    else
        botY = f.midBotY
    end

    if sx < f.leftX + 10 then
        botY = math.min(botY, (f.railBotY - 18) + (sx - f.leftX))
    elseif sx > f.rightX - 10 then
        botY = math.min(botY, (f.railBotY - 18) + (f.rightX - sx))
    end

    return sy >= topY and sy <= botY
end

function TechTreeUI:_withBoardClip(drawFn)
    local g = love.graphics
    local frame = self.clipFrame
    if frame and g.stencil and g.setStencilTest then
        g.push("all")
        g.setShader()
        g.stencil(function()
            g.polygon("fill", (table.unpack or unpack)(frame.leftPoly))
            g.polygon("fill", (table.unpack or unpack)(frame.centerPoly))
            g.polygon("fill", (table.unpack or unpack)(frame.rightPoly))
        end, "replace", 1)
        g.setStencilTest("greater", 0)
        drawFn()
        g.setStencilTest()
        g.pop()
    else
        drawFn()
    end
end

function TechTreeUI:cancelHold()
    self.holdMouseDown = false
    self.holdNodeId = nil
    self.holdAction = nil
end

function TechTreeUI:computeBoardTransform(easedT, parallaxX, parallaxY, cx, cy)
    local t = Theme.clamp(easedT or 1, 0, 1)
    local pitch = Theme.lerp(0, -0.50, t) + (parallaxY or 0) * 0.016 * t
    local yaw = Theme.lerp(0, -0.07, t) - (parallaxX or 0) * 0.022 * t
    local cosY, sinY = math.cos(yaw), math.sin(yaw)
    local cosP, sinP = math.cos(pitch), math.sin(pitch)

    return {
        cx = cx or BOARD_CX,
        cy = cy or BOARD_CY,
        shiftX = (parallaxX or 0) * 5.0 * t,
        shiftY = (parallaxY or 0) * 3.5 * t,
        yaw = yaw,
        pitch = pitch,
        scale = 1.0,
        focalLength = 980,
        hoverMix = 0,
        A = cosY,
        B = -sinY * sinP,
        C = cosP,
        D = sinY * cosP,
        E = sinP,
    }
end

function TechTreeUI:screenToWorld(sx, sy)
    local vx, vy
    if self.boardTransform then
        vx, vy = ArmoryFX.unprojectPoint(self.boardTransform, sx, sy)
    else
        vx, vy = sx, sy
    end
    local cx = self.boardTransform and self.boardTransform.cx or BOARD_CX
    local cy = self.boardTransform and self.boardTransform.cy or BOARD_CY
    return (vx - cx) / self.cam.zoom + self.cam.x,
           (vy - cy) / self.cam.zoom + self.cam.y
end

function TechTreeUI:worldToScreen(wx, wy)
    local t = self.boardTransform or self:_getNeutralBoardTransform()
    local cx = t and t.cx or BOARD_CX
    local cy = t and t.cy or BOARD_CY
    local vx = cx + (wx - self.cam.x) * self.cam.zoom
    local vy = cy + (wy - self.cam.y) * self.cam.zoom
    if t then
        return ArmoryFX.projectPoint(t, vx, vy)
    end
    return vx, vy
end

function TechTreeUI:resolveInspectorSide(node)
    if not node then return self.inspectorSide or "right" end
    local sx = self:worldToScreen(node.x or 0, node.y or 0)
    if sx >= INSPECTOR_FLIP_TO_LEFT_X then
        return "left"
    elseif sx <= INSPECTOR_FLIP_TO_RIGHT_X then
        return "right"
    end
    if self.inspectorAlpha >= 0.05 and self.inspectorSide == "left" and sx > INSPECTOR_HYSTERESIS_RIGHT_X then
        return "left"
    end
    return "right"
end

function TechTreeUI:hitTestVisibleNode(chassisId, wx, wy)
    local tree = self.techTree:getTree(chassisId)
    local vis = self.techTree:computeVisibility(chassisId)
    local pad = 10 / math.max(0.25, self.cam.zoom)

    for i = #tree.nodes, 1, -1 do
        local n = tree.nodes[i]
        local st = vis.state[n.id]
        if st == "unlocked" or st == "revealed" then
            local r = (TIER_RADIUS[n.tier] or 16) + pad
            if hypot(wx - n.x, wy - n.y) <= r then
                return n
            end
        end
    end
    return nil
end

function TechTreeUI:_updatePulses(dt, chassisId)
    local tree = self.techTree:getTree(chassisId)
    local vis = self.techTree:computeVisibility(chassisId)

    self.nextPulseTimer = self.nextPulseTimer - dt
    if self.nextPulseTimer <= 0 then
        self.nextPulseTimer = 1.8 + math.random() * 1.4
        if #self.pulses < MAX_PULSES then
            local cands = {}
            for _, toId in ipairs(tree.outgoing[tree.startId] or {}) do
                if vis.state[toId] == "unlocked" or vis.state[toId] == "revealed" then
                    local poly = tree.edgePathByKey[tree.startId .. "->" .. toId]
                    if poly and poly.totalLen > 1 then
                        cands[#cands + 1] = poly
                    end
                end
            end
            if #cands > 0 then
                local chosen = cands[math.random(#cands)]
                self.pulses[#self.pulses + 1] = {
                    edge = chosen,
                    dist = 0,
                    fading = false,
                    alpha = 1,
                }
            end
        end
    end

    for i = #self.pulses, 1, -1 do
        local p = self.pulses[i]
        if p.fading then
            p.alpha = p.alpha - dt / 0.70
            if p.alpha <= 0 then
                table.remove(self.pulses, i)
            end
        else
            p.dist = p.dist + PULSE_SPEED * dt
            if p.dist >= p.edge.totalLen then
                local arrivedId = p.edge.to
                local nextCands = {}
                for _, toId in ipairs(tree.outgoing[arrivedId] or {}) do
                    if vis.state[toId] == "unlocked" or vis.state[toId] == "revealed" then
                        local poly = tree.edgePathByKey[arrivedId .. "->" .. toId]
                        if poly and poly.totalLen > 1 then
                            nextCands[#nextCands + 1] = poly
                        end
                    end
                end
                if #nextCands > 0 then
                    p.edge = nextCands[math.random(#nextCands)]
                    p.dist = 0
                else
                    p.dist = p.edge.totalLen
                    p.fading = true
                end
            end
        end
    end
end

function TechTreeUI:_completeHold(chassisId)
    local nodeId = self.holdNodeId
    local action = self.holdAction
    local tree = self.techTree:getTree(chassisId)
    local node = nodeId and tree.nodeById[nodeId] or nil

    self:cancelHold()
    self.holdProgress = 0

    if not node then return end

    local ok = false
    if action == "unlock" then
        ok = self.techTree:unlockNode(chassisId, nodeId)
        if ok then Sfx.play("ui_equip") end
    elseif action == "unassign" then
        ok = self.techTree:unassignNode(chassisId, nodeId)
        if ok then Sfx.play("ui_click") end
    end

    if ok then
        local col = getNodeAccentColor(node)
        self.ripples[#self.ripples + 1] = {
            x = node.x,
            y = node.y,
            r0 = TIER_RADIUS[node.tier] or 18,
            age = 0,
            dur = 0.55,
            color = (action == "unassign") and { 1.0, 0.58, 0.34 } or col,
        }
    end
end

function TechTreeUI:update(dt, chassisId, isActiveMode)
    self.time = self.time + dt
    if chassisId and chassisId ~= self.chassisId then
        self:onChassisChanged(chassisId)
    end
    local cid = self.chassisId or chassisId
    if not cid then return end

    self.cam.x = Theme.expLerp(self.cam.x, self.cam.xTarget, 16, dt)
    self.cam.y = Theme.expLerp(self.cam.y, self.cam.yTarget, 16, dt)
    self.cam.zoom = Theme.expLerp(self.cam.zoom, self.cam.zoomTarget, 16, dt)

    self:_updatePulses(dt, cid)

    for i = #self.ripples, 1, -1 do
        self.ripples[i].age = self.ripples[i].age + dt
        if self.ripples[i].age >= self.ripples[i].dur then
            table.remove(self.ripples, i)
        end
    end

    for k, rem in pairs(self.nodeShakeTimers) do
        local nextRem = rem - dt
        if nextRem <= 0 then
            self.nodeShakeTimers[k] = nil
        else
            self.nodeShakeTimers[k] = nextRem
        end
    end

    if isActiveMode and self.holdMouseDown and self.holdNodeId then
        local tree = self.techTree:getTree(cid)
        local node = tree.nodeById[self.holdNodeId]
        local wx, wy = self:screenToWorld(self.mouseX, self.mouseY)
        local hitR = (node and (TIER_RADIUS[node.tier] or 18) or 18) + 18 / math.max(0.25, self.cam.zoom)
        if node and hypot(wx - node.x, wy - node.y) <= hitR then
            self.holdProgress = math.min(1, self.holdProgress + dt / HOLD_DURATION)
            if self.holdProgress >= 1 then
                self:_completeHold(cid)
            end
        else
            self:cancelHold()
        end
    end

    if not self.holdMouseDown and self.holdProgress > 0 then
        self.holdProgress = math.max(0, self.holdProgress - dt * 3.8)
    end

    -- Hover detection & fast-fading floating inspector
    if isActiveMode and self:isScreenPointInBounds(self.mouseX, self.mouseY) then
        local wx, wy = self:screenToWorld(self.mouseX, self.mouseY)
        local hit = self:hitTestVisibleNode(cid, wx, wy)
        local nextHover = hit and hit.id or nil
        if nextHover and nextHover ~= self.hoveredNodeId and not self.holdMouseDown and not self.isPanning then
            Sfx.play("ui_hover")
        end
        self.hoveredNodeId = nextHover
    else
        self.hoveredNodeId = nil
    end

    local activeId = (self.holdMouseDown and self.holdNodeId) or self.hoveredNodeId
    local tree = self.techTree:getTree(cid)
    local activeNode = activeId and tree.nodeById[activeId] or nil

    if isActiveMode and activeNode and not self.isPanning then
        local nextSide = self:resolveInspectorSide(activeNode)
        if nextSide ~= self.inspectorSide then
            self.inspectorSide = nextSide
            self.inspectorAlpha = math.min(self.inspectorAlpha, 0.15)
        end
        self.inspectedNode = activeNode
        self.inspectedChassisId = cid
        self.inspectorAlpha = Theme.expLerp(self.inspectorAlpha, 1, 18, dt)
    else
        self.inspectorAlpha = Theme.expLerp(self.inspectorAlpha, 0, 26, dt)
        if self.inspectorAlpha < 0.015 then
            self.inspectorAlpha = 0
            self.inspectedNode = nil
        end
    end
end

function TechTreeUI:mousemoved(x, y)
    self.mouseX, self.mouseY = x, y
    if self.isPanning then
        local dx, dy
        if self.boardTransform then
            local vx0, vy0 = ArmoryFX.unprojectPoint(self.boardTransform, self.panStartScreenX, self.panStartScreenY)
            local vx1, vy1 = ArmoryFX.unprojectPoint(self.boardTransform, x, y)
            dx, dy = vx1 - vx0, vy1 - vy0
        else
            dx, dy = x - self.panStartScreenX, y - self.panStartScreenY
        end
        if hypot(x - self.panStartScreenX, y - self.panStartScreenY) > 4 then
            self.panMoved = true
        end
        local cx, cy = self:clampCamera(
            self.chassisId,
            self.panStartCamX - dx / self.cam.zoom,
            self.panStartCamY - dy / self.cam.zoom,
            self.cam.zoom
        )
        self.cam.xTarget = cx
        self.cam.yTarget = cy
        self.cam.x = cx
        self.cam.y = cy
    end
end

function TechTreeUI:mousepressed(chassisId, x, y, button)
    self.mouseX, self.mouseY = x, y
    self.chassisId = chassisId

    if not self:isScreenPointInBounds(x, y) then
        return false
    end

    if button == 2 or button == 3 then
        self.isPanning = true
        self.panMoved = false
        self.panStartScreenX, self.panStartScreenY = x, y
        self.panStartCamX, self.panStartCamY = self.cam.x, self.cam.y
        return true
    end

    if button ~= 1 then return false end

    local wx, wy = self:screenToWorld(x, y)
    local hit = self:hitTestVisibleNode(chassisId, wx, wy)
    if hit then
        if self.techTree:canUnlock(chassisId, hit.id) then
            self.holdMouseDown = true
            self.holdNodeId = hit.id
            self.holdAction = "unlock"
            self.holdProgress = 0
            Sfx.play("ui_click")
            return true
        elseif self.techTree:canUnassign(chassisId, hit.id) then
            self.holdMouseDown = true
            self.holdNodeId = hit.id
            self.holdAction = "unassign"
            self.holdProgress = 0
            Sfx.play("ui_click")
            return true
        elseif hit.tier ~= "start" then
            self.nodeShakeTimers[hit.id] = 0.25
            Sfx.play("ui_error")
            return true
        end
        return true
    end

    -- Drag empty background to pan
    self.isPanning = true
    self.panMoved = false
    self.panStartScreenX, self.panStartScreenY = x, y
    self.panStartCamX, self.panStartCamY = self.cam.x, self.cam.y
    return true
end

function TechTreeUI:mousereleased(x, y, button)
    self.mouseX, self.mouseY = x, y
    if self.isPanning and (button == 1 or button == 2 or button == 3) then
        self.isPanning = false
    end
    if button == 1 and self.holdMouseDown then
        self:cancelHold()
    end
end

function TechTreeUI:wheelmoved(x, y, wx, wy)
    self.mouseX, self.mouseY = x, y
    local step = wy or 0
    if step == 0 or not self:isScreenPointInBounds(x, y) then return end
    local worldBeforeX, worldBeforeY = self:screenToWorld(x, y)
    local factor = (step > 0) and 1.12 or (1 / 1.12)
    local nextZoom = Theme.clamp(self.cam.zoomTarget * factor, MIN_ZOOM, MAX_ZOOM)
    self.cam.zoomTarget = nextZoom
    self.cam.zoom = nextZoom

    local worldAfterX, worldAfterY = self:screenToWorld(x, y)
    local cx, cy = self:clampCamera(
        self.chassisId,
        self.cam.xTarget + (worldBeforeX - worldAfterX),
        self.cam.yTarget + (worldBeforeY - worldAfterY),
        nextZoom
    )
    self.cam.xTarget = cx
    self.cam.yTarget = cy
    self.cam.x = cx
    self.cam.y = cy
end

function TechTreeUI:_drawBoardWorld(inv, easedT, meshes, drawCx, drawCy)
    local g = love.graphics
    local chassisId = inv.chassisId
    local ch = inv.chassis
    local tree = self.techTree:getTree(chassisId)
    local vis = self.techTree:computeVisibility(chassisId)
    local set = self.techTree:ensureChassisInit(chassisId)

    local t = Theme.clamp(easedT, 0, 1)
    local uiAlpha = Theme.smoothstep(0.10, 0.85, t)
    local bloomScale = Theme.lerp(0.70, 1.0, t)
    local effCamX = self.cam.x * t
    local effCamY = self.cam.y * t

    g.push("all")
    g.translate(drawCx or BOARD_CX, drawCy or BOARD_CY)
    g.scale(self.cam.zoom, self.cam.zoom)
    g.translate(-effCamX, -effCamY)

    -- 1. Concentric orbital rings (astrolabe telemetry aesthetic)
    if uiAlpha > 0.01 then
        g.push()
        g.scale(bloomScale, bloomScale)

        for rIdx = 1, math.max(7, tree.maxRing) do
            local rad = rIdx * tree.ringStep
            local isEven = (rIdx % 2 == 0)
            g.setLineWidth(isEven and 1.4 or 1.0)
            Theme.setColor(isEven and P.iceGlow or P.railLine, (isEven and 0.14 or 0.085) * uiAlpha)
            g.circle("line", 0, 0, rad)

            -- Subtle cardinal rangefinder ticks on major rings
            if isEven then
                Theme.setColor(P.iceBright, 0.18 * uiAlpha)
                g.line(0, -rad - 6, 0, -rad + 6)
                g.line(0, rad - 6, 0, rad + 6)
                g.line(-rad - 6, 0, -rad + 6, 0)
                g.line(rad - 6, 0, rad + 6, 0)
            end
        end

        -- Subtle rotating dotted outer astrolabe ring
        local outerR = math.max(7, tree.maxRing) * tree.ringStep + 34
        local dots = 96
        local rot = self.time * 0.025
        for i = 0, dots - 1 do
            local a = (i / dots) * math.pi * 2 + rot
            if i % 8 == 0 then
                Theme.setColor(P.iceBright, 0.24 * uiAlpha)
                g.circle("fill", math.cos(a) * outerR, math.sin(a) * outerR, 2.2)
            else
                Theme.setColor(P.railLine, 0.10 * uiAlpha)
                g.circle("fill", math.cos(a) * outerR, math.sin(a) * outerR, 1.2)
            end
        end

        -- 2. Orbital edges (revealed / frontier / unlocked)
        for _, poly in ipairs(tree.edgePaths) do
            local dFrom = vis.dist[poly.from]
            local dTo = vis.dist[poly.to]
            local minD = math.min(dFrom or 99, dTo or 99)
            local maxD = math.max(dFrom or 99, dTo or 99)

            if minD <= 2 and #poly.pts >= 2 then
                local flat = {}
                for _, pt in ipairs(poly.pts) do
                    flat[#flat + 1] = pt.x
                    flat[#flat + 1] = pt.y
                end

                if maxD <= 2 then
                    local fromOn = set[poly.from] == true
                    local toOn = set[poly.to] == true
                    local toAvail = (not toOn) and self.techTree:canUnlock(chassisId, poly.to)

                    if fromOn and toOn then
                        g.setBlendMode("add")
                        g.setLineWidth(6.5)
                        Theme.setColor(P.iceGlow, 0.16 * uiAlpha)
                        g.line((table.unpack or unpack)(flat))
                        g.setBlendMode("alpha")
                        g.setLineWidth(2.6)
                        Theme.setColor(P.iceBright, 0.88 * uiAlpha)
                        g.line((table.unpack or unpack)(flat))
                    elseif fromOn and toAvail then
                        g.setLineWidth(2.2)
                        g.setColor(0.94, 0.82, 0.46, 0.58 * uiAlpha)
                        g.line((table.unpack or unpack)(flat))
                    else
                        g.setLineWidth(1.6)
                        Theme.setColor(P.railLine, 0.30 * uiAlpha)
                        g.line((table.unpack or unpack)(flat))
                    end
                elseif maxD == 3 then
                    -- Frontier edge tapering into Fog-of-War mist
                    local pts = poly.pts
                    local total = math.max(1, poly.totalLen)
                    local fromIsFog = (dFrom == nil or dFrom >= 3)
                    g.setLineWidth(1.5)
                    for k = 1, #pts - 1 do
                        local midDist = (poly.cumLen[k] + poly.cumLen[k + 1]) * 0.5
                        local frac = midDist / total
                        local visFactor = fromIsFog and frac or (1 - frac)
                        local segAlpha = 0.24 * (visFactor ^ 1.35) * uiAlpha
                        if segAlpha > 0.01 then
                            Theme.setColor(P.railLine, segAlpha)
                            g.line(pts[k].x, pts[k].y, pts[k + 1].x, pts[k + 1].y)
                        end
                    end
                end
            end
        end

        -- 3. Subtle intermittent traveling light pulses along orbital edges
        g.setBlendMode("add")
        for _, pulse in ipairs(self.pulses) do
            local poly = pulse.edge
            if poly and poly.totalLen > 1 then
                local fromOn = set[poly.from] == true
                local toOn = set[poly.to] == true
                local baseMaxA = (fromOn and toOn) and 0.28 or 0.15
                local fade = Theme.clamp(pulse.alpha, 0, 1) * uiAlpha
                if fade > 0.01 then
                    local steps = 8
                    local tailStart = math.max(0, pulse.dist - PULSE_TAIL_LEN)
                    local span = pulse.dist - tailStart
                    if span > 1 then
                        g.setLineWidth(2.4)
                        local px0, py0 = samplePointAlongEdge(poly, tailStart)
                        for s = 1, steps do
                            local u = s / steps
                            local px1, py1 = samplePointAlongEdge(poly, tailStart + span * u)
                            local segA = baseMaxA * (u ^ 1.7) * fade
                            Theme.setColor(P.iceWhite, segA)
                            g.line(px0, py0, px1, py1)
                            px0, py0 = px1, py1
                        end
                        local hx, hy = samplePointAlongEdge(poly, pulse.dist)
                        Theme.setColor(P.iceBright, baseMaxA * 1.15 * fade)
                        g.circle("fill", hx, hy, 3.0)
                    end
                end
            end
        end
        g.setBlendMode("alpha")

        -- 4. Shockwave ripples on unlock/unassign
        for _, rp in ipairs(self.ripples) do
            local p = Theme.clamp(rp.age / rp.dur, 0, 1)
            local rr = rp.r0 + Theme.easeOutCubic(p) * 44
            local ra = (1 - p) * 0.55 * uiAlpha
            g.setLineWidth(2.2 * (1 - p * 0.5))
            g.setColor(rp.color[1], rp.color[2], rp.color[3], ra)
            g.circle("line", rp.x, rp.y, rr)
        end

        -- 5. Non-start nodes
        for _, node in ipairs(tree.nodes) do
            if node.tier ~= "start" then
                self:_drawNode(node, chassisId, tree, vis, set, uiAlpha, meshes)
            end
        end

        g.pop()
    end

    -- 6. Center core cradle + tilted chassis ship (seamless handoff from hangar)
    self:_drawCenterCoreNode(inv, tree, uiAlpha, t, meshes)

    g.pop()
end

function TechTreeUI:_drawCenterCoreNode(inv, tree, uiAlpha, t, meshes)
    local g = love.graphics
    local ch = inv.chassis
    local r = TIER_RADIUS.start

    if uiAlpha > 0.01 then
        if meshes and meshes.centerHalo then
            Theme.drawRadialHalo(meshes.centerHalo, 0, 0, 108, 108, 0.62 * uiAlpha)
        end

        -- Precision outer calibrated cradle ring
        g.setLineWidth(1.8)
        Theme.setColor(P.iceGlow, 0.45 * uiAlpha)
        g.circle("line", 0, 0, r + 10)

        g.setLineWidth(1.2)
        Theme.setColor(P.iceBright, 0.72 * uiAlpha)
        for i = 0, 11 do
            local a0 = (i / 12) * math.pi * 2 + self.time * 0.04
            local a1 = a0 + (math.pi * 2 / 12) * 0.45
            g.arc("line", "open", 0, 0, r, a0, a1)
        end

        -- Cardinal rangefinder ticks
        Theme.setColor(P.iceWhite, 0.68 * uiAlpha)
        g.line(0, -r - 16, 0, -r - 8)
        g.line(0, r + 8, 0, r + 16)
        g.line(-r - 16, 0, -r - 8, 0)
        g.line(r + 8, 0, r + 16, 0)
    end

    -- Ship scale smoothly matches hangar (6.2 / zoom) at t=0 and settles at 2.25 inside core at t=1
    local zoomSafe = math.max(0.1, self.cam.zoom)
    local targetFactor = (2.25 * zoomSafe) / 6.2
    local shipScale = (6.2 / zoomSafe) * (targetFactor ^ t)
    Ship.drawChassis(ch.id, 0, 0, 0, shipScale, self.time, { locked = ch.locked })
end

function TechTreeUI:_drawNode(node, chassisId, tree, vis, set, uiAlpha, meshes)
    local g = love.graphics
    local st = vis.state[node.id]
    local uDist = vis.dist[node.id]

    -- Fog-of-War (+3 and beyond): neutral presence-only cosmic mist silhouette
    if st == "fog" or st == nil then
        local fogDepth = (uDist and (uDist - 2)) or 4
        local shimmer = 0.85 + 0.15 * math.sin(self.time * 1.3 + node.x * 0.015 + node.y * 0.011)
        local fogAlpha = Theme.clamp(0.32 - (fogDepth - 1) * 0.075, 0.10, 0.32) * shimmer * uiAlpha
        if meshes and meshes.centerHalo then
            Theme.drawRadialHalo(meshes.centerHalo, node.x, node.y, 26, 26, fogAlpha * 1.15)
        end
        Theme.setColor(P.railLine, fogAlpha * 0.85)
        g.circle("fill", node.x, node.y, 3.2)
        Theme.setColor(P.iceBright, fogAlpha * 0.55)
        g.circle("fill", node.x, node.y, 1.5)
        return
    end

    local unlocked = set[node.id] == true
    local canUnlock = (not unlocked) and self.techTree:canUnlock(chassisId, node.id)
    local isHovered = (self.hoveredNodeId == node.id)
    local isHolding = (self.holdNodeId == node.id and self.holdProgress > 0.002)

    local shakeX = 0
    local shakeRem = self.nodeShakeTimers[node.id]
    if shakeRem and shakeRem > 0 then
        shakeX = math.sin(self.time * 65) * 4.5 * (shakeRem / 0.25)
    end

    local nx = node.x + shakeX
    local ny = node.y
    local baseR = TIER_RADIUS[node.tier] or 16
    local hoverScale = isHovered and 1.07 or 1.0
    local r = baseR * hoverScale
    local col = getNodeAccentColor(node)

    local pts = getNodePolygonPoints(nx, ny, r, node.tier)
    local innerPts = getNodePolygonPoints(nx, ny, r - 3.5, node.tier)

    -- Ambient glow behind unlocked / available / hovered nodes
    if meshes and meshes.centerHalo then
        local haloA = unlocked and 0.44 or (canUnlock and 0.24 or 0)
        if isHovered then haloA = math.max(haloA, 0.32) end
        if haloA > 0 then
            Theme.drawRadialHalo(meshes.centerHalo, nx, ny, r * 2.1, r * 2.1, haloA * uiAlpha)
        end
    end

    -- Outer pulsing bracket ring for unlockable nodes
    if canUnlock then
        local pulse = 0.5 + 0.5 * math.sin(self.time * 3.4)
        local outerPts = getNodePolygonPoints(nx, ny, r + 5.5 + pulse * 1.8, node.tier)
        g.setLineWidth(1.2)
        g.setColor(0.98, 0.86, 0.48, (0.34 + 0.28 * pulse) * uiAlpha)
        g.polygon("line", (table.unpack or unpack)(outerPts))
    end

    -- Hover aura ring
    if isHovered then
        local hoverPts = getNodePolygonPoints(nx, ny, r + 5, node.tier)
        g.setLineWidth(1.4)
        Theme.setColor(P.iceWhite, 0.55 * uiAlpha)
        g.polygon("line", (table.unpack or unpack)(hoverPts))
    end

    -- Plate fill
    local fillA = unlocked and 0.94 or (canUnlock and 0.88 or 0.78)
    g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], fillA * uiAlpha)
    g.polygon("fill", (table.unpack or unpack)(pts))

    if unlocked then
        g.setColor(col[1], col[2], col[3], 0.22 * uiAlpha)
        g.polygon("fill", (table.unpack or unpack)(innerPts))
    elseif isHolding then
        g.setColor(col[1], col[2], col[3], 0.16 * self.holdProgress * uiAlpha)
        g.polygon("fill", (table.unpack or unpack)(innerPts))
    end

    -- Outer precision rim + recessed inner hairline
    local rimA = unlocked and 0.96 or (canUnlock and 0.78 or 0.42)
    if isHovered then rimA = math.max(rimA, 0.92) end
    g.setLineWidth(unlocked and 2.1 or 1.5)
    g.setColor(col[1], col[2], col[3], rimA * uiAlpha)
    g.polygon("line", (table.unpack or unpack)(pts))

    g.setLineWidth(0.9)
    Theme.setColor(P.railLine, (unlocked and 0.34 or 0.16) * uiAlpha)
    g.polygon("line", (table.unpack or unpack)(innerPts))

    -- Armory-style precision corner ticks
    local tickLen = (node.tier == "large") and 5 or 3.5
    local tr = r + 2
    g.setLineWidth(1.2)
    g.setColor(col[1], col[2], col[3], (unlocked and 0.72 or 0.34) * uiAlpha)
    g.line(nx, ny - tr - tickLen, nx, ny - tr)
    g.line(nx, ny + tr, nx, ny + tr + tickLen)
    if node.tier ~= "small" then
        g.line(nx - tr - tickLen, ny, nx - tr, ny)
        g.line(nx + tr, ny, nx + tr + tickLen, ny)
    end

    -- Geometric inner emblem
    local emblemA = (unlocked and 0.98 or (canUnlock and 0.85 or 0.50)) * uiAlpha
    drawNodeEmblem(node, nx, ny, r, col, emblemA)

    -- 1.0s Perimeter Energy Charge Gauge
    if isHolding then
        local chargePts = getNodePolygonPoints(nx, ny, r + 4.5, node.tier)
        local cCol = (self.holdAction == "unassign") and { 1.00, 0.58, 0.34 } or P.iceWhite
        g.setBlendMode("add")
        drawPartialClosedLoop(chargePts, self.holdProgress, 5.5, cCol[1], cCol[2], cCol[3], 0.30 * uiAlpha)
        local tipX, tipY = drawPartialClosedLoop(chargePts, self.holdProgress, 2.4, cCol[1], cCol[2], cCol[3], 0.96 * uiAlpha)
        if tipX and tipY then
            g.setColor(cCol[1], cCol[2], cCol[3], 0.95 * uiAlpha)
            g.circle("fill", tipX, tipY, 3.6)
        end
        g.setBlendMode("alpha")
    end

    -- ANDxN micro badge above multi-prerequisite nodes
    local inc = tree.incoming[node.id]
    if inc and #inc >= 2 then
        local unlockedPrereqs = 0
        for _, pid in ipairs(inc) do
            if set[pid] then unlockedPrereqs = unlockedPrereqs + 1 end
        end
        g.setColor(0.98, 0.84, 0.44, (unlocked and 0.88 or 0.65) * uiAlpha)
        local tag = string.format("AND %d/%d", unlockedPrereqs, #inc)
        local tw = g.getFont():getWidth(tag)
        g.print(tag, math.floor(nx - tw * 0.5), math.floor(ny - r - 18))
    end
end

function TechTreeUI:_drawInspectorContent(fonts, meshes, rect)
    local node = self.inspectedNode
    local chassisId = self.inspectedChassisId or self.chassisId
    if not node or not chassisId then return end

    local g = love.graphics
    local c = Theme.colors
    local fMicro = fonts.micro10
    local fSpec = fonts.spec12
    local fRow = fonts.row13

    local r = rect or INSPECTOR_RIGHT_RECT
    local px, py, pw, ph = r.x, r.y, r.w, r.h
    local chamfer = 10

    -- Frosted plane surface fallback / tint + crisp Armory hairlines
    if meshes and meshes.planeFill then
        Theme.drawGradientRect(meshes.planeFill, px, py, pw, ph, 0.36)
    end

    Theme.setColor(P.iceBright, 0.48)
    g.setLineWidth(1)
    g.line(px, py + 0.5, px + pw, py + 0.5)
    Theme.setColor(P.railLine, 0.24)
    g.line(px, py + ph - 0.5, px + pw - chamfer, py + ph - 0.5, px + pw - 0.5, py + ph - chamfer)
    Theme.setColor(P.railLine, 0.14)
    g.line(px + 0.5, py, px + 0.5, py + ph)
    g.line(px + pw - 0.5, py, px + pw - 0.5, py + ph - chamfer)

    Theme.setColor(P.iceGlow, 0.18)
    g.polygon("fill", px + 1, py + 1, px + 52, py + 1, px + 48, py + 4.5, px + 1, py + 4.5)
    g.setLineWidth(1.5)
    Theme.setColor(P.iceWhite, 0.88)
    g.line(px, py + 0.5, px + 14, py + 0.5)

    local hdrH = 28
    if meshes and meshes.planeHdrWash then
        Theme.drawGradientRect(meshes.planeHdrWash, px, py + 1, pw, hdrH - 1, 1)
    end
    Theme.setColor(P.railLine, 0.22)
    g.setLineWidth(1)
    g.line(px, py + hdrH, px + pw, py + hdrH)

    if meshes and meshes.lightMeshes then
        Theme.drawMenuLightFlare(meshes.lightMeshes, px + 2, py + 1, {
            haloRx = 14, haloRy = 6, outerAlpha = 0.36,
            innerRx = 6, innerRy = 3.5, innerAlpha = 0.54,
            coreRx = 2.6, coreRy = 1.8, coreAlpha = 0.78,
            horizW = 36, horizH = 2.2, horizAlpha = 0.46,
            vertW = 1.6, vertH = 12, vertAlpha = 0.40,
        })
    end

    local isUnlocked = self.techTree:isUnlocked(chassisId, node.id)
    local canUnlock = self.techTree:canUnlock(chassisId, node.id)
    local canUnassign = self.techTree:canUnassign(chassisId, node.id)

    local statusStr, statusCol
    if isUnlocked then
        statusStr = I18n.t("techTree.status.unlocked")
        statusCol = P.iceBright
    elseif canUnlock then
        statusStr = I18n.t("techTree.status.available")
        statusCol = { 1.00, 0.84, 0.42 }
    else
        statusStr = I18n.t("techTree.status.locked")
        statusCol = c.textMuted
    end

    g.setFont(fMicro)
    Theme.setColor(P.iceBright, 0.96)
    g.print("NODE SPEC", px + 12, py + math.floor((hdrH - fMicro:getHeight()) * 0.5))
    g.setColor(statusCol[1], statusCol[2], statusCol[3], 0.96)
    g.printf(statusStr, px + 12, py + math.floor((hdrH - fMicro:getHeight()) * 0.5), pw - 24, "right")

    -- Node Title + Polar Coordinate Stamp
    local curY = py + hdrH + 12
    local displayName = isNonEmptyString(node.name) and node.name or I18n.t("techTree.dummy.name", tostring(node.id))
    g.setFont(fRow)
    Theme.setColor(P.iceWhite, 0.98)
    g.printf(displayName, px + 14, curY, pw - 96, "left")

    g.setFont(fMicro)
    Theme.setColor(c.textMuted, 0.85)
    local coordStr = (node.tier == "start") and "CORE R0" or string.format("R%d · %d°", node.ring or 0, math.floor((node.angleDeg or 0) + 0.5))
    g.printf(coordStr, px + 14, curY + 2, pw - 28, "right")

    local _, wrappedTitle = fRow:getWrap(displayName, pw - 96)
    curY = curY + getWrappedTextHeight(fRow, #wrappedTitle) + 8

    -- Classification Pills: Scope + Type (+ Category for module/rig)
    local pills = {}
    local scopeKey = (node.unlockScope == "account") and "techTree.scope.account" or "techTree.scope.chassis"
    local scopeCol = (node.unlockScope == "account") and TYPE_COLORS.upgrade_account or TYPE_COLORS.upgrade_chassis
    pills[#pills + 1] = { text = I18n.t(scopeKey), col = scopeCol }

    local typeKey = "techTree.type." .. tostring(node.nodeType or "upgrade")
    pills[#pills + 1] = { text = I18n.t(typeKey), col = getNodeAccentColor(node) }

    local resolvedDefs = resolveUnlockDefs(node)
    local primaryDef = resolvedDefs[1]

    if node.nodeType ~= "upgrade" then
        local catId = (node.nodeType == "module" and primaryDef and primaryDef.category)
            or (node.nodeType == "rig" and primaryDef and primaryDef.target)
            or node.category
            or "any"
        local catKey = "techTree.cat." .. tostring(catId)
        local catText = I18n.t(catKey)
        if catText == catKey then
            catText = string.upper(tostring(catId))
        end
        pills[#pills + 1] = { text = catText, col = P.iceBright }
    end

    g.setFont(fMicro)
    local pillX = px + 14
    local pillH = 18
    for _, pill in ipairs(pills) do
        local tw = fMicro:getWidth(pill.text)
        local pillW = tw + 12
        g.setColor(pill.col[1], pill.col[2], pill.col[3], 0.14)
        g.rectangle("fill", pillX, curY, pillW, pillH, 2, 2)
        g.setColor(pill.col[1], pill.col[2], pill.col[3], 0.52)
        g.setLineWidth(1)
        g.rectangle("line", pillX + 0.5, curY + 0.5, pillW - 1, pillH - 1, 2, 2)
        g.setColor(pill.col[1], pill.col[2], pill.col[3], 0.96)
        g.print(pill.text, pillX + 6, curY + math.floor((pillH - fMicro:getHeight()) * 0.5))
        pillX = pillX + pillW + 6
    end
    curY = curY + pillH + 10

    Theme.setColor(P.railLine, 0.18)
    g.line(px + 14, curY, px + pw - 14, curY)
    curY = curY + 10

    -- Bottom-up vertical budget calculation so spec block never overlaps prerequisites or hold bar
    local innerX = px + 14
    local innerW = pw - 28
    local barH = 26
    local barX = innerX
    local barW = innerW
    local barY = py + ph - 14 - barH
    local badgeTopY = barY - fMicro:getHeight() - 6

    local tree = self.techTree:getTree(chassisId)
    local inc = tree.incoming[node.id] or {}
    local maxPrereqRows = math.min(#inc, 4)
    local prereqRowStep = fSpec:getHeight() + 5
    local prereqBlockH = 0
    if maxPrereqRows > 0 then
        prereqBlockH = 1 + 8 + fMicro:getHeight() + 6 + maxPrereqRows * prereqRowStep + 4
    end
    local prereqTopY = badgeTopY - prereqBlockH - 6
    local specMaxBottomY = (maxPrereqRows > 0) and (prereqTopY - 6) or (badgeTopY - 8)

    -- Middle Spec Body: Dynamic Module / Rig Spec from Data, or fallback to node.designSpec
    local renderedDynamic = false
    if node.nodeType == "module" and #resolvedDefs > 0 then
        renderedDynamic = true
        local primary = resolvedDefs[1]
        curY = PartSpecView.drawModuleHeader(primary, innerX, curY, innerW, fonts, {
            artSize = 38,
            showRarity = true,
            bottomGap = 6,
        })

        local stripBottomY = PartSpecView.drawStatTagStrip(primary, innerX, curY, innerW, fMicro)
        if stripBottomY > curY then
            curY = stripBottomY + 6
        end
        Theme.setColor(P.railLine, 0.14)
        g.setLineWidth(1)
        g.line(innerX, curY, innerX + innerW, curY)
        curY = curY + 6

        local extraCount = #resolvedDefs - 1
        local extraReserve = (extraCount > 0) and (extraCount * (fMicro:getHeight() + 6) + 8) or 0
        local specRows = PartSpecView.buildPartSpecRows(primary, 0, nil)
        local desc = ModulesData.getDescription(primary)
        local descReserve = 0
        local descLines = {}
        if isNonEmptyString(desc) then
            local _, wrapped = fSpec:getWrap(desc, innerW)
            for i = 1, math.min(2, #wrapped) do
                descLines[i] = wrapped[i]
            end
            if #descLines > 0 then
                descReserve = getWrappedTextHeight(fSpec, #descLines) + 10
            end
        end

        local rowsMaxBottomY = specMaxBottomY - extraReserve - descReserve
        if rowsMaxBottomY < curY + #specRows * (fSpec:getHeight() + 4) then
            -- Prioritize stat rows over description when tight
            descLines = {}
            rowsMaxBottomY = specMaxBottomY - extraReserve
        end

        curY = PartSpecView.drawSpecRows(specRows, innerX, curY, innerW, rowsMaxBottomY, fSpec, {
            minRowH = fSpec:getHeight() + 4,
            maxRowH = 21,
        })

        if #descLines > 0 and (curY + 8 + getWrappedTextHeight(fSpec, #descLines)) <= (specMaxBottomY - extraReserve) then
            curY = curY + 8
            g.setFont(fSpec)
            Theme.setColor(c.textMuted, 0.92)
            local lineStep = fSpec:getHeight() * ((fSpec.getLineHeight and fSpec:getLineHeight()) or 1)
            for _, line in ipairs(descLines) do
                g.print(line, innerX, curY)
                curY = curY + lineStep
            end
        end

        if extraCount > 0 then
            curY = curY + 6
            g.setFont(fMicro)
            for i = 2, #resolvedDefs do
                if (curY + fMicro:getHeight()) > specMaxBottomY then break end
                local subDef = resolvedDefs[i]
                local prefix = "+ " .. ModulesData.getName(subDef)
                Theme.setColor(P.iceBright, 0.94)
                g.print(prefix, innerX, curY)
                local summary = PartSpecView.getModuleQuickSummary(subDef)
                if isNonEmptyString(summary) then
                    local pwUsed = fMicro:getWidth(prefix .. "  ")
                    local availW = innerW - pwUsed
                    if availW >= 40 and fMicro:getWidth(summary) <= availW then
                        Theme.setColor(c.textMuted, 0.85)
                        g.printf(summary, innerX + pwUsed, curY, availW, "right")
                    end
                end
                curY = curY + fMicro:getHeight() + 6
            end
        end
    elseif node.nodeType == "rig" and #resolvedDefs > 0 then
        renderedDynamic = true
        for _, rDef in ipairs(resolvedDefs) do
            local nextY = PartSpecView.drawCompactRigCard(rDef, innerX, curY, innerW, specMaxBottomY, fonts)
            if nextY == curY then break end
            curY = nextY
        end
    end

    if not renderedDynamic then
        local specText = isNonEmptyString(node.designSpec) and node.designSpec or I18n.t("techTree.dummy.spec")
        g.setFont(fSpec)
        Theme.setColor(c.textPrimary, 0.92)
        local _, wrappedSpec = fSpec:getWrap(specText, innerW)
        local lineStep = fSpec:getHeight() * ((fSpec.getLineHeight and fSpec:getLineHeight()) or 1)
        for _, line in ipairs(wrappedSpec) do
            if (curY + fSpec:getHeight()) > specMaxBottomY then break end
            g.print(line, innerX, curY)
            curY = curY + lineStep
        end
    end

    -- Prerequisites (AND list) anchored at reserved bottom budget
    if maxPrereqRows > 0 and prereqTopY > py + hdrH + 40 then
        local pY = prereqTopY
        Theme.setColor(P.railLine, 0.18)
        g.setLineWidth(1)
        g.line(innerX, pY, innerX + innerW, pY)
        pY = pY + 8

        g.setFont(fMicro)
        Theme.setColor(c.textMuted, 0.90)
        g.print(I18n.t("techTree.prereq.heading"), innerX, pY)
        if #inc >= 2 then
            g.setColor(0.98, 0.84, 0.44, 0.92)
            g.printf(I18n.t("techTree.prereq.andBadge"), innerX, pY, innerW, "right")
        end
        pY = pY + fMicro:getHeight() + 6

        local set = self.techTree:ensureChassisInit(chassisId)
        g.setFont(fSpec)
        for idx = 1, maxPrereqRows do
            local pid = inc[idx]
            local pn = tree.nodeById[pid]
            local pOn = set[pid] == true
            local pName = (pn and isNonEmptyString(pn.name)) and pn.name or I18n.t("techTree.dummy.name", tostring(pid))
            g.setColor(pOn and P.iceBright[1] or c.textMuted[1], pOn and P.iceBright[2] or c.textMuted[2], pOn and P.iceBright[3] or c.textMuted[3], pOn and 0.95 or 0.72)
            drawStatusIcon(px + 20, pY + fSpec:getHeight() * 0.5, 4.2, pOn)
            g.print(pName, px + 30, pY)
            pY = pY + prereqRowStep
        end
    end

    -- Bottom Mockup Badge + 1.0s Hold Action Bar
    g.setFont(fMicro)
    Theme.setColor(P.iceGlow, 0.82)
    g.print(I18n.t("techTree.mockup.badge"), barX, badgeTopY)

    local barLabel, barCol
    if node.tier == "start" then
        barLabel = I18n.t("techTree.hold.start")
        barCol = P.iceBright
    elseif canUnlock then
        barLabel = I18n.t("techTree.hold.unlock")
        barCol = P.iceWhite
    elseif canUnassign then
        barLabel = I18n.t("techTree.hold.unassign")
        barCol = { 1.00, 0.62, 0.36 }
    elseif isUnlocked then
        barLabel = I18n.t("techTree.hold.blockedChild")
        barCol = c.textMuted
    else
        barLabel = I18n.t("techTree.hold.locked")
        barCol = c.textMuted
    end

    g.setColor(0.024, 0.055, 0.095, 0.75)
    g.rectangle("fill", barX, barY, barW, barH, 2, 2)

    local prog = (self.holdNodeId == node.id) and self.holdProgress or 0
    if prog > 0.002 then
        g.setColor(barCol[1], barCol[2], barCol[3], 0.30)
        g.rectangle("fill", barX + 1, barY + 1, (barW - 2) * prog, barH - 2, 1, 1)
    end

    g.setColor(barCol[1], barCol[2], barCol[3], (canUnlock or canUnassign) and 0.65 or 0.25)
    g.setLineWidth(1)
    g.rectangle("line", barX + 0.5, barY + 0.5, barW - 1, barH - 1, 2, 2)

    g.setFont(fMicro)
    g.setColor(barCol[1], barCol[2], barCol[3], (canUnlock or canUnassign) and 0.96 or 0.78)
    g.printf(barLabel, barX, barY + math.floor((barH - fMicro:getHeight()) * 0.5), barW, "center")
end

function TechTreeUI:draw(inv, easedT, rawProgress, fx, fxReady, fonts, meshes, parallaxX, parallaxY, rightTransform, rightCursor, hangarShipX, hangarShipY, staticFrame, leftTransform, leftCursor)
    if (rawProgress or 0) <= 0 then return end
    local g = love.graphics
    local t = Theme.clamp(easedT or 0, 0, 1)
    local drawCx = Theme.lerp(hangarShipX or BOARD_CX, BOARD_CX, t)
    local drawCy = Theme.lerp(hangarShipY or BOARD_CY, BOARD_CY, t)
    self.boardTransform = self:computeBoardTransform(t, parallaxX, parallaxY, drawCx, drawCy)
    if staticFrame then
        self.staticFrame = staticFrame
    end
    self.clipFrame = self:_computeClipFrame(self.staticFrame, parallaxX, parallaxY)

    -- 1. Render 3D tilted holographic board at full opacity so the handoff ship never fades out
    if fxReady and fx then
        local canvas, pScale = fx:ensureAuxCanvas("techTreeCanvas", BOARD_RECT.w, BOARD_RECT.h)
        if canvas then
            g.push("all")
            g.setCanvas(canvas)
            g.origin()
            g.setScissor()
            g.clear(0, 0, 0, 0)
            g.scale(pScale, pScale)
            g.translate(-BOARD_RECT.x, -BOARD_RECT.y)
            self:_drawBoardWorld(inv, t, meshes, drawCx, drawCy)
            g.pop()

            self:_withBoardClip(function()
                fx:drawPerspectiveCanvas(self.boardTransform, canvas, BOARD_RECT.x, BOARD_RECT.y, BOARD_RECT.w, BOARD_RECT.h, 1.0)
            end)
        else
            self:_withBoardClip(function()
                self:_drawBoardWorld(inv, t, meshes, drawCx, drawCy)
            end)
        end
    else
        self:_withBoardClip(function()
            g.push("all")
            g.translate(drawCx, drawCy)
            g.scale(1, Theme.lerp(1, 0.72, t))
            g.translate(-drawCx, -drawCy)
            self:_drawBoardWorld(inv, t, meshes, drawCx, drawCy)
            g.pop()
        end)
    end

    -- 2. Placeholder chassis notice (when chassis has only start node)
    local tree = self.techTree:getTree(inv.chassisId)
    if tree.isPlaceholder and t > 0.35 then
        local noticeAlpha = Theme.smoothstep(0.35, 0.95, t)
        local msg = I18n.t("techTree.dummy.emptyTree")
        local fSpec = fonts.spec12
        local bw = math.max(300, fSpec:getWidth(msg) + 36)
        local bh = 32
        local bx = math.floor(BOARD_CX - bw * 0.5)
        local by = 576
        g.push("all")
        g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.82 * noticeAlpha)
        g.rectangle("fill", bx, by, bw, bh, 2, 2)
        Theme.setColor(P.iceGlow, 0.40 * noticeAlpha)
        g.setLineWidth(1)
        g.rectangle("line", bx + 0.5, by + 0.5, bw - 1, bh - 1, 2, 2)
        g.setFont(fSpec)
        Theme.setColor(P.iceBright, 0.90 * noticeAlpha)
        g.printf(msg, bx, by + math.floor((bh - fSpec:getHeight()) * 0.5), bw, "center")
        g.pop()
    end

    -- 3. Fast-fading floating perspective inspector (auto-flips left/right to avoid covering hovered node)
    if self.inspectorAlpha > 0.01 and self.inspectedNode then
        local inspAlpha = self.inspectorAlpha * t
        local isLeft = (self.inspectorSide == "left")
        local inspRect = isLeft and INSPECTOR_LEFT_RECT or INSPECTOR_RIGHT_RECT
        local inspTransform = isLeft and leftTransform or rightTransform
        local inspCursor = isLeft and leftCursor or rightCursor

        if fxReady and fx and inspTransform then
            fx:drawPerspectiveGlassPane(inspTransform, inspRect, inspCursor or { 0, 0 }, self.time, inspAlpha)
            local margin = ArmoryFX.CONFIG.canvasMargin
            local ox = inspRect.x - margin
            local oy = inspRect.y - margin
            local cw = inspRect.w + margin * 2
            local ch = inspRect.h + margin * 2
            local canvas, pScale = fx:ensureAuxCanvas("techInspectorCanvas", cw, ch)
            if canvas then
                g.push("all")
                g.setCanvas(canvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(-ox, -oy)
                self:_drawInspectorContent(fonts, meshes, inspRect)
                g.pop()

                fx:drawPerspectiveCanvas(inspTransform, canvas, ox, oy, cw, ch, inspAlpha)
            end
        else
            g.push("all")
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.88 * inspAlpha)
            g.rectangle("fill", inspRect.x, inspRect.y, inspRect.w, inspRect.h)
            self:_drawInspectorContent(fonts, meshes, inspRect)
            g.pop()
        end
    end
end

return TechTreeUI
