local Deps = require("src.core.deps")
local ModulesData = require("src.data.modules_data")
local Companions = require("src.combat.companions")
local pi = math.pi

return function(Hud, deps)
Deps.check("hud_weapons", deps, { "clamp", "setColor", "setMeshVertex", "drawCellMesh" })
local clamp = deps.clamp
local setColor = deps.setColor
local setMeshVertex = deps.setMeshVertex
local drawCellMesh = deps.drawCellMesh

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

return {
    drawWeaponSideGauges = drawWeaponSideGauges,
}
end
