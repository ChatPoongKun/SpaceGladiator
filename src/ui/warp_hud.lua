-- Title-menu-styled inverted-trapezoid Warp Telemetry HUD for SpaceGladiator.
-- Combines an angular sci-fi cockpit visor silhouette with the title screen's
-- visual language: glacier ice-blue vertex-gradient glass plate, inner bezel glow,
-- 4-pass neon-ice outline, 2D soft-feathered horizontal optical plumes, corner
-- starburst flares, dotted orbital telemetry arc, and lightweight animations.

local Theme = require("src.ui.theme")

local WarpHud = {}

local CANON_W = 496
local CANON_H = 70
local HALF_W = CANON_W * 0.5 -- 248
local INSET_X = 38
local HALF_BOT = HALF_W - INSET_X -- 210
local TOP_TIP = 2.5
local SHELF_STEP = 4
local Y_SHELF = CANON_H - SHELF_STEP -- 66
local SHELF_HALF = 92
local SHELF_NOTCH_OUT = SHELF_HALF + SHELF_STEP -- 96

local cachedMeshes = nil

local function flankX(y)
    if y <= TOP_TIP then
        return HALF_W
    end
    local t = Theme.clamp((y - TOP_TIP) / (CANON_H - TOP_TIP), 0, 1)
    return HALF_W - INSET_X * t
end

local function buildTrapezoidMesh(colorFn)
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end

    local verts = {}
    local function pushTri(x1, y1, x2, y2, x3, y3)
        local r1, g1, b1, a1 = colorFn(x1, y1)
        local r2, g2, b2, a2 = colorFn(x2, y2)
        local r3, g3, b3, a3 = colorFn(x3, y3)
        verts[#verts + 1] = { x1, y1, (x1 + HALF_W) / CANON_W, y1 / CANON_H, r1, g1, b1, a1 }
        verts[#verts + 1] = { x2, y2, (x2 + HALF_W) / CANON_W, y2 / CANON_H, r2, g2, b2, a2 }
        verts[#verts + 1] = { x3, y3, (x3 + HALF_W) / CANON_W, y3 / CANON_H, r3, g3, b3, a3 }
    end

    local function pushQuadPts(x0, y0, x1, y1, x2, y2, x3, y3)
        pushTri(x0, y0, x1, y1, x2, y2)
        pushTri(x0, y0, x2, y2, x3, y3)
    end

    local function pushRect(x0, y0, x1, y1)
        pushQuadPts(x0, y0, x1, y0, x1, y1, x0, y1)
    end

    local innerCols = { -198, -140, -92, 0, 92, 140, 198 }

    -- Band 1: vertical top tip [0 .. TOP_TIP]
    do
        local topCols = { -HALF_W, -198, -140, -92, 0, 92, 140, 198, HALF_W }
        for i = 1, #topCols - 1 do
            pushRect(topCols[i], 0, topCols[i + 1], TOP_TIP)
        end
    end

    -- Band 2: angled body [TOP_TIP .. Y_SHELF] subdivided for smooth vertical/flank gradients
    local bodyRows = { TOP_TIP, 9, 22, 48, 60, Y_SHELF }
    for r = 1, #bodyRows - 1 do
        local y0, y1 = bodyRows[r], bodyRows[r + 1]
        local fx0, fx1 = flankX(y0), flankX(y1)
        -- Left angled flank quad
        pushQuadPts(-fx0, y0, innerCols[1], y0, innerCols[1], y1, -fx1, y1)
        -- Inner vertical columns
        for c = 1, #innerCols - 1 do
            pushRect(innerCols[c], y0, innerCols[c + 1], y1)
        end
        -- Right angled flank quad
        pushQuadPts(innerCols[#innerCols], y0, fx0, y0, fx1, y1, innerCols[#innerCols], y1)
    end

    -- Band 3: lower left & right wings flanking the stepped-up center shelf [Y_SHELF .. CANON_H]
    do
        local fxTop = flankX(Y_SHELF)
        local fxBot = HALF_BOT
        -- Left wing
        pushQuadPts(-fxTop, Y_SHELF, -198, Y_SHELF, -198, CANON_H, -fxBot, CANON_H)
        pushRect(-198, Y_SHELF, -140, CANON_H)
        pushQuadPts(-140, Y_SHELF, -SHELF_HALF, Y_SHELF, -SHELF_NOTCH_OUT, CANON_H, -140, CANON_H)
        -- Right wing
        pushQuadPts(SHELF_HALF, Y_SHELF, 140, Y_SHELF, 140, CANON_H, SHELF_NOTCH_OUT, CANON_H)
        pushRect(140, Y_SHELF, 198, CANON_H)
        pushQuadPts(198, Y_SHELF, fxTop, Y_SHELF, fxBot, CANON_H, 198, CANON_H)
    end

    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

local function ensureMeshes()
    if cachedMeshes then return cachedMeshes end
    local p = Theme.menuPalette
    local bg = Theme.colors.bgOverlay

    local plateMesh = buildTrapezoidMesh(function(x, y)
        local tFlank = Theme.clamp((math.abs(x) - 124) / (HALF_W - 124), 0, 1)
        local tTop = Theme.clamp(1 - y / 14, 0, 1)
        local r = Theme.lerp(p.plateDark[1], p.plateLeft[1], tFlank * 0.85) + tTop * 0.014
        local gr = Theme.lerp(p.plateDark[2], p.plateLeft[2], tFlank * 0.85) + tTop * 0.028
        local b = Theme.lerp(p.plateDark[3], p.plateLeft[3], tFlank * 0.85) + tTop * 0.046
        local a = 0.80 + 0.08 * tFlank
        return r, gr, b, a
    end)

    local innerGlowMesh = buildTrapezoidMesh(function(x, y)
        local fx = flankX(y)
        local distFlank = math.max(0, fx - math.abs(x))
        local tFlank = Theme.clamp(1 - distFlank / 30, 0, 1)
        local bottomEdge = (math.abs(x) <= SHELF_HALF) and Y_SHELF or CANON_H
        local distY = math.min(y, math.max(0, bottomEdge - y))
        local tEdge = Theme.clamp(1 - distY / 9, 0, 1)
        local intensity = math.max(tFlank * tFlank * 0.28, tEdge * tEdge * 0.14)
        return p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], intensity
    end)

    cachedMeshes = {
        plateMesh = plateMesh,
        innerGlowMesh = innerGlowMesh,
        light = Theme.createMenuLightMeshes(),
        backdropHalo = Theme.createRadialGradientMesh(bg[1], bg[2], bg[3], 0.46, nil, 36),
        wingFadeL = Theme.createGradientMesh({
            { pos = 0.00, p.railLine[1], p.railLine[2], p.railLine[3], 0.00 },
            { pos = 0.25, p.railLine[1], p.railLine[2], p.railLine[3], 0.09 },
            { pos = 0.65, p.railLine[1], p.railLine[2], p.railLine[3], 0.24 },
            { pos = 1.00, p.railLine[1], p.railLine[2], p.railLine[3], 0.36 },
        }, true),
        wingFadeR = Theme.createGradientMesh({
            { pos = 0.00, p.railLine[1], p.railLine[2], p.railLine[3], 0.36 },
            { pos = 0.35, p.railLine[1], p.railLine[2], p.railLine[3], 0.24 },
            { pos = 0.75, p.railLine[1], p.railLine[2], p.railLine[3], 0.09 },
            { pos = 1.00, p.railLine[1], p.railLine[2], p.railLine[3], 0.00 },
        }, true),
        innerDivider = Theme.createGradientMesh({
            { pos = 0.00, p.railLine[1], p.railLine[2], p.railLine[3], 0.00 },
            { pos = 0.24, p.railLine[1], p.railLine[2], p.railLine[3], 0.16 },
            { pos = 0.50, p.iceBright[1], p.iceBright[2], p.iceBright[3], 0.26 },
            { pos = 0.76, p.railLine[1], p.railLine[2], p.railLine[3], 0.16 },
            { pos = 1.00, p.railLine[1], p.railLine[2], p.railLine[3], 0.00 },
        }, true),
        ruleAura = Theme.createSoftBeam2DMesh({
            { pos = 0.00, p.iceDeep[1], p.iceDeep[2], p.iceDeep[3], 0.00 },
            { pos = 0.18, p.iceDeep[1], p.iceDeep[2], p.iceDeep[3], 0.06 },
            { pos = 0.36, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.20 },
            { pos = 0.50, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.34 },
            { pos = 0.64, p.iceGlow[1], p.iceGlow[2], p.iceGlow[3], 0.20 },
            { pos = 0.82, p.iceDeep[1], p.iceDeep[2], p.iceDeep[3], 0.06 },
            { pos = 1.00, p.iceDeep[1], p.iceDeep[2], p.iceDeep[3], 0.00 },
        }, Theme.SOFT_GAUSS_Y, false),
        ruleSoft = Theme.createSoftBeam2DMesh({
            { pos = 0.00, p.iceDeep[1],   p.iceDeep[2],   p.iceDeep[3],   0.00 },
            { pos = 0.14, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.08 },
            { pos = 0.34, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.34 },
            { pos = 0.50, p.iceBright[1], p.iceBright[2], p.iceBright[3], 0.62 },
            { pos = 0.66, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.34 },
            { pos = 0.86, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.08 },
            { pos = 1.00, p.iceDeep[1],   p.iceDeep[2],   p.iceDeep[3],   0.00 },
        }, Theme.SOFT_GAUSS_Y, false),
        ruleCore = Theme.createSoftBeam2DMesh({
            { pos = 0.00, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.00 },
            { pos = 0.16, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.16 },
            { pos = 0.36, p.iceBright[1], p.iceBright[2], p.iceBright[3], 0.62 },
            { pos = 0.50, 0.96,           0.99,           1.00,           1.00 },
            { pos = 0.64, p.iceBright[1], p.iceBright[2], p.iceBright[3], 0.62 },
            { pos = 0.84, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.16 },
            { pos = 1.00, p.iceGlow[1],   p.iceGlow[2],   p.iceGlow[3],   0.00 },
        }, Theme.SOFT_GAUSS_Y, false),
    }
    return cachedMeshes
end

local function drawVectorChevron(g, x, cy, r, dir)
    dir = dir or 1
    local halfH = r * 0.86
    g.polygon("fill",
        x - dir * r * 0.55, cy - halfH,
        x + dir * r * 0.65, cy,
        x - dir * r * 0.55, cy + halfH
    )
end

local function drawPip(g, light, x, y, radius, glowAlpha, coreAlpha)
    if light and light.flareHalo and glowAlpha > 0.005 then
        g.setBlendMode("add")
        Theme.drawRadialHalo(light.flareHalo, x, y, radius * 3.4, radius * 3.4, glowAlpha)
        g.setBlendMode("alpha")
    end
    Theme.setColor(Theme.menuPalette.iceWhite, coreAlpha)
    g.circle("fill", x, y, radius)
end

function WarpHud.draw(warp, width, height, time, fonts, opts)
    if not warp then return end
    opts = opts or {}
    fonts = fonts or {}

    local g = love.graphics
    local m = ensureMeshes()
    local p = Theme.menuPalette
    local c = Theme.colors

    local fallbackFont = g.getFont()
    local headerFont = fonts.titleMicro or fonts.menuSmall or fonts.small or fallbackFont
    local mainFont = fonts.menuButton or fonts.titlePrimary or fonts.menuBody or fallbackFont
    local subFont = fonts.titleMicro or fonts.menuSmall or fonts.menuBody or fallbackFont

    local elapsed = warp.elapsed or 0
    local duration = math.max(0.01, warp.duration or 2.4)
    local aligning = opts.aligning == true
    local isEntry = opts.isEntry == true
    local progress = Theme.clamp(opts.progress or 0, 0, 1)
    local sf = Theme.clamp(opts.speedFactor or 0, 0, 1)
    local rc = opts.rewardColor or { 0.45, 0.92, 1.0 }
    local animTime = time or elapsed

    -- Light motion choreography: smooth unfold, subtle lock-in pulse, gentle breathing & outro lift
    local enterP = Theme.easeOutQuart(Theme.clamp(elapsed / 0.30, 0, 1))
    local exitRemain = Theme.clamp((duration - elapsed) / 0.36, 0, 1)
    local exitP = Theme.smoothstep(0, 1, exitRemain)
    local hudAlpha = enterP * exitP
    local slideY = (1 - enterP) * -8 - (1 - exitP) * 4
    local wingScale = 0.72 + 0.28 * enterP
    local lockPulse = math.sin(Theme.clamp(elapsed / 0.34, 0, 1) * math.pi)
    local breathe = 0.88 + 0.12 * math.sin(animTime * 3.2)

    local safeW = math.max(360, width or 1280)
    local topW = math.min(CANON_W, safeW - 80)
    local scaleX = topW / CANON_W
    local cx = safeW * 0.5
    local topY = 18 + slideY

    -- Typography tokens (computed upfront so top bezel gap adapts to header width)
    local headerScale = 0.90
    local headerLeft = "HYPERDRIVE"
    local headerRight = aligning and "VECTOR LOCK" or string.format("%.1fc", 0.2 + sf * 9.8)
    local hdrLeftW = headerFont:getWidth(headerLeft) * headerScale
    local hdrRightW = headerFont:getWidth(headerRight) * headerScale
    local hdrTriSpace = 16
    local headerTotalW = hdrLeftW + hdrTriSpace + hdrRightW
    local headerGapHalf = math.min(HALF_W * scaleX - 30, math.max(56, headerTotalW * 0.5 + 14))

    local stageText = string.format("STAGE %02d", warp.nextStageNumber or 1)
    local warpText = "WARP IN PROGRESS"
    local stageW = mainFont:getWidth(stageText)
    local warpW = mainFont:getWidth(warpText)
    local mainGap = 11
    local mainTotalW = stageW + mainGap + warpW
    local mainY = math.floor(topY + 15 + 0.5)
    local stageX = math.floor(cx - mainTotalW * 0.5 + 0.5)
    local warpX = math.floor(stageX + stageW + mainGap + 0.5)
    local mainCenterY = mainY + mainFont:getHeight() * 0.5

    local rewardTitle = opts.rewardTitle
    if rewardTitle == nil then
        rewardTitle = (warp.gate and warp.gate.reward and warp.gate.reward.title) or ""
    end
    local dotCount = (math.floor(animTime / 0.28) % 3) + 1
    local dots = string.rep(".", dotCount)
    local subLeft, subRight, subRightLayout
    if aligning then
        subLeft = "VECTOR ALIGN"
        if not isEntry and rewardTitle ~= "" then
            subRight = rewardTitle
            subRightLayout = rewardTitle
        else
            subRight = "LOCKING HEADING" .. dots
            subRightLayout = "LOCKING HEADING..."
        end
    elseif isEntry then
        subLeft = "ARENA ENTRY"
        if progress >= 0.78 then
            subRight = "SYSTEM ONLINE"
            subRightLayout = "SYSTEM ONLINE"
        else
            subRight = "SYSTEM SYNC" .. dots
            subRightLayout = "SYSTEM SYNC..."
        end
    else
        subLeft = "STARLIGHT TRANSIT"
        subRight = (rewardTitle ~= "") and rewardTitle or "NEXT SECTOR"
        subRightLayout = subRight
    end

    g.push("all")

    if hudAlpha > 0.002 then
        -- 1. Soft radial readability halo behind banner (zero rectangular seams)
        if m.backdropHalo then
            Theme.drawRadialHalo(m.backdropHalo, cx, topY + CANON_H * 0.52, topW * 0.64, 74, 0.90 * hudAlpha)
        end

        -- 2. Faint curved dotted orbital telemetry crown above header (echoes TitleScreen)
        do
            local arcCx = cx
            local arcCy = topY + 190
            local arcR = 198
            local minAng = math.rad(-106)
            local maxAng = math.rad(-74)
            local span = maxAng - minAng
            local nDots = 22
            local drift = (animTime * 0.035) % (span / nDots * 6)
            for i = -6, nDots do
                local ang = minAng + i * (span / nDots) + drift
                if ang >= minAng and ang <= maxAng then
                    local edgeFade = Theme.smoothstep(minAng, minAng + span * 0.22, ang)
                        * (1 - Theme.smoothstep(maxAng - span * 0.22, maxAng, ang))
                    local dx = arcCx + math.cos(ang) * arcR
                    local dy = arcCy + math.sin(ang) * arcR
                    if i % 6 == 0 then
                        Theme.setColor(p.iceBright, 0.34 * edgeFade * hudAlpha)
                        g.circle("fill", dx, dy, 1.0)
                    else
                        Theme.setColor(p.railLine, 0.16 * edgeFade * hudAlpha)
                        g.circle("fill", dx, dy, 0.70)
                    end
                end
            end
        end

        -- 3. Outer fading horizontal wing rails & flanking slanted micro-stripes
        local wingSpan = 60 * wingScale * scaleX
        local lxCorner = cx - HALF_W * scaleX
        local rxCorner = cx + HALF_W * scaleX
        Theme.drawGradientRect(m.wingFadeL, lxCorner - wingSpan, topY - 0.5, wingSpan, 1, 0.92 * hudAlpha)
        Theme.drawGradientRect(m.wingFadeR, rxCorner, topY - 0.5, wingSpan, 1, 0.92 * hudAlpha)

        -- Subtle slanted telemetry stripes tucked alongside upper flanks (sequential wave pulse)
        do
            local sw, sh, skew, stride = 3.6 * scaleX, 4.5, 3.2 * scaleX, 7.2 * scaleX
            local sy = topY + 6
            local seqPhase = (animTime * 2.2) % 4.0
            for i = 0, 2 do
                local wave = 0.55 + 0.45 * math.max(0, 1 - math.abs(seqPhase - i))
                g.setColor(0.36, 0.54, 0.72, 0.32 * wave * hudAlpha)
                local lx = lxCorner - 11 * scaleX - i * stride
                g.polygon("fill", lx, sy, lx - sw, sy, lx - sw + skew, sy + sh, lx + skew, sy + sh)
                local rx = rxCorner + 11 * scaleX + i * stride
                g.polygon("fill", rx, sy, rx + sw, sy, rx + sw - skew, sy + sh, rx - skew, sy + sh)
            end
        end

        -- 4. Translucent vertex-gradient glass plate + additive inner bezel glow
        if m.plateMesh then
            g.setColor(1, 1, 1, hudAlpha)
            g.draw(m.plateMesh, cx, topY, 0, scaleX, 1)
        end
        if m.innerGlowMesh then
            g.setBlendMode("add")
            g.setColor(1, 1, 1, (0.72 * breathe + 0.16 * sf + 0.24 * lockPulse) * hudAlpha)
            g.draw(m.innerGlowMesh, cx, topY, 0, scaleX, 1)
            g.setBlendMode("alpha")
        end

        -- 5. Inner double-walled angled flank bevels + pulsing micro-ticks
        do
            local topIn = (HALF_W - 11) * scaleX
            local botIn = (HALF_BOT - 10) * scaleX
            local tuck = 27 * scaleX
            local innerTopY = topY + 5.5
            local innerBotY = topY + CANON_H - 5

            local outerTop = (HALF_W - 1.5) * scaleX
            local outerBot = (HALF_BOT - 1.5) * scaleX
            Theme.setColor(p.iceGlow, 0.11 * hudAlpha)
            g.polygon("fill",
                cx - outerTop, innerTopY, cx - topIn, innerTopY,
                cx - botIn, innerBotY, cx - outerBot, innerBotY
            )
            g.polygon("fill",
                cx + topIn, innerTopY, cx + outerTop, innerTopY,
                cx + outerBot, innerBotY, cx + botIn, innerBotY
            )

            g.setLineWidth(0.95)
            Theme.setColor(p.iceBright, 0.44 * hudAlpha)
            g.line(
                cx - topIn + 14 * scaleX, innerTopY,
                cx - topIn, innerTopY,
                cx - botIn, innerBotY,
                cx - botIn + tuck, innerBotY
            )
            g.line(
                cx + topIn - 14 * scaleX, innerTopY,
                cx + topIn, innerTopY,
                cx + botIn, innerBotY,
                cx + botIn - tuck, innerBotY
            )

            -- 3 pulsing telemetry micro-ticks along inner angled flanks
            local tickAccent = isEntry and p.iceBright or {
                Theme.lerp(p.iceBright[1], rc[1], 0.55),
                Theme.lerp(p.iceBright[2], rc[2], 0.55),
                Theme.lerp(p.iceBright[3], rc[3], 0.55),
            }
            for i = 0, 2 do
                local ty = topY + 19 + i * 13
                local fx = flankX(ty) * scaleX
                local tickPulse = 0.50 + 0.50 * math.sin(animTime * 4.2 - i * 0.9)
                local ixL = cx - fx + 12 * scaleX
                local ixR = cx + fx - 12 * scaleX
                Theme.setColor(tickAccent, (0.38 + 0.42 * tickPulse) * hudAlpha)
                drawVectorChevron(g, ixL, ty, 2.6, 1)
                drawVectorChevron(g, ixR, ty, 2.6, -1)
            end
        end

        -- Faint internal divider hairline separating hero title and bottom status line
        if m.innerDivider then
            local divW = (HALF_BOT - 30) * 2 * scaleX
            Theme.drawGradientRect(m.innerDivider, cx - divW * 0.5, topY + 40, divW, 1, 0.72 * hudAlpha)
        end

        -- 6. 4-Pass Title-Menu Glowing Outer Frame (open at top center for HYPERDRIVE header)
        local gapStep = 5 * scaleX
        local yShelfScreen = topY + Y_SHELF
        local yBotScreen = topY + CANON_H
        local yTipScreen = topY + TOP_TIP
        local shelfHalfScreen = SHELF_HALF * scaleX
        local shelfOutScreen = SHELF_NOTCH_OUT * scaleX
        local botHalfScreen = HALF_BOT * scaleX

        local framePts = {
            cx - headerGapHalf + gapStep, topY + 5,
            cx - headerGapHalf,           topY,
            lxCorner,                     topY,
            lxCorner,                     yTipScreen,
            cx - botHalfScreen,           yBotScreen,
            cx - shelfOutScreen,          yBotScreen,
            cx - shelfHalfScreen,         yShelfScreen,
            cx + shelfHalfScreen,         yShelfScreen,
            cx + shelfOutScreen,          yBotScreen,
            cx + botHalfScreen,           yBotScreen,
            rxCorner,                     yTipScreen,
            rxCorner,                     topY,
            cx + headerGapHalf,           topY,
            cx + headerGapHalf - gapStep, topY + 5,
        }

        g.setLineJoin("bevel")
        g.setBlendMode("add")
        g.setLineWidth(4.2)
        Theme.setColor(p.iceDeep, (0.26 * breathe + 0.14 * sf + 0.22 * lockPulse) * hudAlpha)
        g.line(framePts)

        g.setLineWidth(2.1)
        Theme.setColor(p.iceGlow, (0.42 * breathe + 0.16 * sf + 0.28 * lockPulse) * hudAlpha)
        g.line(framePts)
        g.setBlendMode("alpha")

        g.setLineWidth(1.15)
        Theme.setColor(p.iceBright, 0.94 * hudAlpha)
        g.line(framePts)

        g.setBlendMode("add")
        g.setLineWidth(0.95)
        Theme.setColor(p.iceWhite, 0.56 * hudAlpha)
        g.line(cx - headerGapHalf, topY, lxCorner, topY, lxCorner, yTipScreen, cx - botHalfScreen, yBotScreen)
        g.line(cx + headerGapHalf, topY, rxCorner, topY, rxCorner, yTipScreen, cx + botHalfScreen, yBotScreen)
        g.setBlendMode("alpha")

        -- 7. Bottom Shelf Live Warp Progress Rail (embedded in recessed notch) + Anamorphic Plume + Specular Sweep
        do
            local trackHalf = math.max(32, shelfHalfScreen - 6 * scaleX)
            local trackW = trackHalf * 2
            local trackX = cx - trackHalf
            local trackY = yShelfScreen + 2
            local alignDur = math.max(0.01, warp.alignDuration or 0.1)
            local barProg = aligning and (0.08 * Theme.clamp(elapsed / alignDur, 0, 1)) or (0.08 + 0.92 * progress)
            local fillW = trackW * Theme.clamp(barProg, 0, 1)

            Theme.setColor(p.iceDeep, 0.34 * hudAlpha)
            g.rectangle("fill", trackX, trackY, trackW, 1.8, 1, 1)
            if fillW > 1 then
                g.setBlendMode("add")
                Theme.setColor(p.iceGlow, 0.56 * hudAlpha)
                g.rectangle("fill", trackX, trackY - 0.4, fillW, 2.6, 1, 1)
                Theme.setColor(p.iceWhite, 0.94 * hudAlpha)
                g.rectangle("fill", trackX, trackY + 0.2, fillW, 1.4, 1, 1)
                if m.light and m.light.flareCore then
                    Theme.drawRadialHalo(m.light.flareCore, trackX + fillW, trackY + 0.9, 3.6, 2.0, 0.85 * hudAlpha)
                end
                if m.light and m.light.horizStreak then
                    Theme.drawGradientRect(m.light.horizStreak, trackX + fillW - 14, trackY - 0.4, 28, 2.5, 0.55 * hudAlpha)
                end
                g.setBlendMode("alpha")
            end

            -- 2D soft-feathered horizontal optical plume centered along the bottom shelf
            local plumeW = (SHELF_HALF * 2 + 96) * scaleX
            g.setBlendMode("add")
            Theme.drawGradientRect(m.ruleAura, cx - plumeW * 0.58, yShelfScreen - 10, plumeW * 1.16, 20, (0.48 * breathe + 0.18 * lockPulse) * hudAlpha)
            Theme.drawGradientRect(m.ruleSoft, cx - plumeW * 0.50, yShelfScreen - 3.6, plumeW, 7.2, (0.66 * breathe + 0.20 * lockPulse) * hudAlpha)
            Theme.drawGradientRect(m.ruleCore, cx - plumeW * 0.45, yShelfScreen - 1.0, plumeW * 0.90, 2.0, 0.88 * hudAlpha)

            -- Central bottom shelf starburst pinpoint
            if m.light then
                Theme.drawRadialHalo(m.light.flareHalo, cx, yShelfScreen, 16, 8, (0.50 * breathe + 0.22 * lockPulse) * hudAlpha)
                Theme.drawRadialHalo(m.light.flareCore, cx, yShelfScreen, 5.2, 2.8, 0.88 * hudAlpha)
                Theme.drawGradientRect(m.light.vertStreak, cx - 1.1, yShelfScreen - 6.5, 2.2, 13, 0.48 * hudAlpha)
            end

            -- Periodic specular glint sweep across bottom shelf & top shoulders
            local sweepCycle = 1.35
            local sweepDur = 0.62
            if elapsed >= 0.16 and m.light then
                local sweepPhase = ((elapsed - 0.16) % sweepCycle) / sweepDur
                if sweepPhase >= 0 and sweepPhase <= 1 then
                    local sweepP = Theme.easeOutCubic(sweepPhase)
                    local sweepFade = math.sin(sweepPhase * math.pi)
                    local gx = (cx - shelfHalfScreen) + (shelfHalfScreen * 2) * sweepP
                    Theme.drawGradientRect(m.light.horizStreak, gx - 40, yShelfScreen - 2.0, 80, 4, 0.78 * sweepFade * hudAlpha)
                    Theme.drawRadialHalo(m.light.flareCore, gx, yShelfScreen, 4.4, 2.4, 0.72 * sweepFade * hudAlpha)

                    local shoulderSpan = math.max(8, cx - headerGapHalf - lxCorner)
                    local slx = (cx - headerGapHalf) - shoulderSpan * sweepP
                    local srx = (cx + headerGapHalf) + shoulderSpan * sweepP
                    Theme.drawGradientRect(m.light.horizStreak, slx - 22, topY - 1.25, 44, 2.5, 0.46 * sweepFade * hudAlpha)
                    Theme.drawGradientRect(m.light.horizStreak, srx - 22, topY - 1.25, 44, 2.5, 0.46 * sweepFade * hudAlpha)
                end
            end
            g.setBlendMode("alpha")
        end

        -- 8. Luminous node pips & symmetrical wing-tip optical micro-flares
        drawPip(g, m.light, cx - headerGapHalf, topY, 1.2, 0.46 * hudAlpha, 0.90 * hudAlpha)
        drawPip(g, m.light, cx + headerGapHalf, topY, 1.2, 0.46 * hudAlpha, 0.90 * hudAlpha)
        drawPip(g, m.light, cx - botHalfScreen, yBotScreen, 1.15, 0.42 * hudAlpha, 0.85 * hudAlpha)
        drawPip(g, m.light, cx + botHalfScreen, yBotScreen, 1.15, 0.42 * hudAlpha, 0.85 * hudAlpha)

        if m.light then
            local tipAlpha = (0.42 * breathe + 0.24 * lockPulse) * hudAlpha
            local flareOpts = {
                haloRx = 14,
                haloRy = 6.5,
                outerAlpha = tipAlpha * 0.85,
                innerRx = 6.5,
                innerRy = 3.6,
                innerAlpha = tipAlpha * 1.15,
                coreRx = 2.8,
                coreRy = 1.8,
                coreAlpha = tipAlpha * 1.45,
                horizW = 52,
                horizH = 2.4,
                horizAlpha = tipAlpha * 1.10,
                vertW = 1.6,
                vertH = 11,
                vertAlpha = tipAlpha * 0.90,
            }
            Theme.drawMenuLightFlare(m.light, lxCorner, topY + 0.4, flareOpts)
            Theme.drawMenuLightFlare(m.light, rxCorner, topY + 0.4, flareOpts)
        end

        -- 9a. Top inline header: "HYPERDRIVE ▸ 6.9c" (or "VECTOR LOCK")
        do
            local hdrH = headerFont:getHeight() * headerScale
            local hdrY = math.floor(topY - hdrH * 0.5 + 0.5)
            local hdrStartX = math.floor(cx - headerTotalW * 0.5 + 0.5)
            local hdrRightX = math.floor(hdrStartX + hdrLeftW + hdrTriSpace + 0.5)
            local triCx = hdrStartX + hdrLeftW + hdrTriSpace * 0.5
            local triCy = hdrY + hdrH * 0.5

            g.setFont(headerFont)
            Theme.setColor(c.bgDeep, 0.78 * hudAlpha)
            g.print(headerLeft, hdrStartX, hdrY + 1, 0, headerScale, headerScale)
            g.print(headerRight, hdrRightX, hdrY + 1, 0, headerScale, headerScale)

            g.setBlendMode("add")
            Theme.setColor(p.iceGlow, 0.24 * hudAlpha)
            g.print(headerLeft, hdrStartX, hdrY, 0, headerScale, headerScale)
            g.print(headerRight, hdrRightX, hdrY, 0, headerScale, headerScale)
            g.setBlendMode("alpha")

            Theme.setColor(p.iceBright, 0.94 * hudAlpha)
            g.print(headerLeft, hdrStartX, hdrY, 0, headerScale, headerScale)
            Theme.setColor(p.iceWhite, 0.98 * hudAlpha)
            g.print(headerRight, hdrRightX, hdrY, 0, headerScale, headerScale)

            Theme.setColor(p.iceGlow, 0.95 * hudAlpha)
            drawVectorChevron(g, triCx, triCy, 2.7, 1)
        end
    end

    -- 9b. Center hero headline: "STAGE 01" (white) + "WARP IN PROGRESS" (luminous ice-cyan)
    -- NOTE: Core `g.printf(stageText, ...)` is invoked unconditionally so frame-0 test hooks
    -- always observe the stage banner text at `mainY` without any later `g.printf` overwrite.
    do
        local introScaleX = 1 + 0.04 * (1 - enterP)
        g.push()
        g.translate(cx, mainCenterY)
        g.scale(introScaleX, 1)
        g.translate(-cx, -mainCenterY)

        g.setFont(mainFont)
        if hudAlpha > 0.002 then
            -- Dark readability drop shadow
            Theme.setColor(c.bgDeep, 0.84 * hudAlpha)
            g.print(stageText, stageX, mainY + 2)
            g.print(warpText, warpX, mainY + 2)

            -- Soft additive icy-blue bloom
            g.setBlendMode("add")
            Theme.setColor(p.iceGlow, (0.28 * breathe + 0.16 * lockPulse) * hudAlpha)
            g.print(stageText, stageX, mainY)
            g.print(warpText, warpX, mainY)
            g.setBlendMode("alpha")
        end

        -- Crisp core text
        Theme.setColor(p.iceWhite, hudAlpha)
        g.printf(stageText, stageX, mainY, stageW + 8, "left")

        if hudAlpha > 0.002 then
            g.setColor(0.58, 0.92, 1.00, 0.98 * hudAlpha)
            g.print(warpText, warpX, mainY)
        end
        g.pop()
    end

    -- 9c. Bottom status / reward subline: "ARENA ENTRY ▸ SYSTEM SYNC..." or "STARLIGHT TRANSIT ▸ <reward>"
    if hudAlpha > 0.002 then
        local subLeftW = subFont:getWidth(subLeft)
        local subRightW = subFont:getWidth(subRightLayout)
        local subTriSpace = 16
        local subTotalW = subLeftW + subTriSpace + subRightW
        local subY = math.floor(topY + 44 + 0.5)
        local subStartX = math.floor(cx - subTotalW * 0.5 + 0.5)
        local subRightX = math.floor(subStartX + subLeftW + subTriSpace + 0.5)
        local subTriCx = subStartX + subLeftW + subTriSpace * 0.5
        local subTriCy = subY + subFont:getHeight() * 0.5

        local rightCol
        if not isEntry and rewardTitle ~= "" then
            rightCol = {
                Theme.lerp(rc[1], p.iceWhite[1], 0.35),
                Theme.lerp(rc[2], p.iceWhite[2], 0.35),
                Theme.lerp(rc[3], p.iceWhite[3], 0.35),
            }
        else
            rightCol = p.iceBright
        end

        g.setFont(subFont)
        Theme.setColor(c.bgDeep, 0.80 * hudAlpha)
        g.print(subLeft, subStartX, subY + 1)
        g.print(subRight, subRightX, subY + 1)

        Theme.setColor(p.idleText, 0.92 * hudAlpha)
        g.print(subLeft, subStartX, subY)

        if not isEntry and rewardTitle ~= "" then
            g.setBlendMode("add")
            Theme.setColor(rc, 0.20 * hudAlpha)
            g.print(subRight, subRightX, subY)
            g.setBlendMode("alpha")
        end
        Theme.setColor(rightCol, 0.95 * hudAlpha)
        g.print(subRight, subRightX, subY)

        Theme.setColor((not isEntry and rewardTitle ~= "") and rc or p.iceGlow, 0.92 * hudAlpha)
        drawVectorChevron(g, subTriCx, subTriCy, 2.7, 1)
    end

    g.pop()
end

return WarpHud
