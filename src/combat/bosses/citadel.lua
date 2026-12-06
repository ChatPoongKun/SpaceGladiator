local Arena = require("src.core.arena")
local Sfx = require("src.audio.sfx")
local Bosses = require("src.combat.bosses")
local I18n = require("src.core.i18n")

local Citadel = {}
Citadel.__index = Citadel

local tau = 2 * math.pi
local RING_RADIUS = 285
local ARC_HALF_SPAN = math.rad(41)
local NODE_OFFSETS = { math.rad(-36), math.rad(-18), 0, math.rad(18), math.rad(36) }
local SECTOR_NAME_KEYS = { "boss.citadel.sector1", "boss.citadel.sector2", "boss.citadel.sector3" }

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

local function easeInOutCubic(t)
    t = clamp(t, 0, 1)
    if t < 0.5 then return 4 * t * t * t end
    local f = -2 * t + 2
    return 1 - (f * f * f) * 0.5
end

function Citadel.new(bosses, opts)
    opts = opts or {}
    local hpScale = opts.hpScale or 1.0
    local maxHp = math.floor(14500 * hpScale + 0.5)
    local overloadMax = math.floor(1800 * hpScale + 0.5)
    local cx, cy = Arena.width * 0.5, Arena.height * 0.5

    local sectors = {}
    for i = 1, 3 do
        local baseA = (i - 1) * (tau / 3) - math.pi * 0.5
        sectors[i] = {
            index = i,
            id = "sector_" .. i,
            labelKey = SECTOR_NAME_KEYS[i],
            label = I18n.t(SECTOR_NAME_KEYS[i]),
            baseOffset = (i - 1) * (tau / 3),
            angle = baseA,
            x = cx + math.cos(baseA) * RING_RADIUS,
            y = cy + math.sin(baseA) * RING_RADIUS,
            prevX = cx + math.cos(baseA) * RING_RADIUS,
            prevY = cy + math.sin(baseA) * RING_RADIUS,
            splitStartX = cx,
            splitStartY = cy,
            splitTargetX = cx,
            splitTargetY = cy,
            overloadDamage = 0,
            overloadMax = overloadMax,
            overloadTimer = 0,
            fireTimer = 1.4 + i * 0.65,
            railTimer = 3.2 + i * 0.8,
        }
    end

    local self = setmetatable({
        id = "citadel",
        name = "TRINITY AEGIS CITADEL",
        subtitle = I18n.t("boss.citadel.subtitle"),
        accentColor = { 0.24, 0.96, 0.78 },
        combatPower = 700,
        deathRadius = 260,
        x = cx,
        y = cy,
        prevX = cx,
        prevY = cy,
        coreX = cx,
        coreY = cy,
        prevCoreX = cx,
        prevCoreY = cy,
        coreRadius = 40,
        ringRadius = RING_RADIUS,
        ringAngle = -math.pi * 0.5,
        ringDir = 1,
        mass = 60,
        hp = maxHp,
        maxHp = maxHp,
        mode = "citadel",
        modeTimer = 13.0,
        transitionProgress = 0,
        time = 0,
        spokeState = "idle",
        spokeTimer = 2.0,
        corePulseTimer = 2.6,
        tetherState = "idle",
        tetherTimer = 1.6,
        tetherCycle = 0,
        sectors = sectors,
        colliders = {},
        rng = opts.rng or math.random,
    }, Citadel)

    self:refreshColliders(true)
    return self
end

function Citadel:isPhase2()
    return (self.hp / math.max(1, self.maxHp)) <= 0.50
end

function Citadel:isSectorOverloaded(sec)
    return sec and (sec.overloadTimer or 0) > 0
end

function Citadel:refreshColliders(resetPrev)
    local list = {}
    list[#list + 1] = {
        id = "citadel_core",
        x = self.coreX,
        y = self.coreY,
        prevX = resetPrev and self.coreX or self.prevCoreX,
        prevY = resetPrev and self.coreY or self.prevCoreY,
        vx = 0,
        vy = 0,
        radius = self.coreRadius,
        mass = self.mass,
        tangible = true,
        hittable = true,
        damageMult = 1.25,
        isCore = true,
        label = I18n.t("boss.citadel.core"),
    }

    if self.mode == "citadel" then
        for _, sec in ipairs(self.sectors) do
            local overloaded = self:isSectorOverloaded(sec)
            local mult = overloaded and 1.15 or 0.85
            for nIdx, off in ipairs(NODE_OFFSETS) do
                local a = sec.angle + off
                local nx = self.x + math.cos(a) * self.ringRadius
                local ny = self.y + math.sin(a) * self.ringRadius
                local id = "citadel_s" .. sec.index .. "_n" .. nIdx
                sec.nodePrev = sec.nodePrev or {}
                local prev = sec.nodePrev[nIdx]
                local px = (resetPrev or not prev) and nx or prev.x
                local py = (resetPrev or not prev) and ny or prev.y
                sec.nodePrev[nIdx] = { x = nx, y = ny }
                list[#list + 1] = {
                    id = id,
                    x = nx,
                    y = ny,
                    prevX = px,
                    prevY = py,
                    vx = 0,
                    vy = 0,
                    radius = 24,
                    mass = self.mass,
                    tangible = true,
                    hittable = true,
                    damageMult = mult,
                    sector = sec,
                    trackNearMiss = nIdx == 1 or nIdx == 3 or nIdx == 5,
                    label = I18n.t(sec.labelKey),
                }
            end
        end
    else
        for _, sec in ipairs(self.sectors) do
            local overloaded = self:isSectorOverloaded(sec)
            local mult = overloaded and 1.20 or 0.90
            list[#list + 1] = {
                id = "citadel_bastion_" .. sec.index,
                x = sec.x,
                y = sec.y,
                prevX = resetPrev and sec.x or sec.prevX,
                prevY = resetPrev and sec.y or sec.prevY,
                vx = 0,
                vy = 0,
                radius = 38,
                mass = self.mass * 0.6,
                tangible = true,
                hittable = true,
                damageMult = mult,
                sector = sec,
                label = I18n.t(sec.labelKey),
            }
        end
    end

    self.colliders = list
end

function Citadel:getColliders()
    return self.colliders
end

function Citadel:applyDamage(collider, amount, hitX, hitY, bosses)
    if self.dead or not amount or amount <= 0 then return false, false end
    local mult = collider.damageMult or 1.0
    local sec = collider.sector
    if sec and not self:isSectorOverloaded(sec) then
        sec.overloadDamage = sec.overloadDamage + amount
        if sec.overloadDamage >= sec.overloadMax then
            sec.overloadDamage = 0
            sec.overloadTimer = 5.5
            if bosses then
                bosses:emitBurst(sec.x, sec.y, 74, { 1.0, 0.72, 0.24 }, 20, 0.36)
            end
            Sfx.play("enemy_destroy", 0.95)
            self:refreshColliders(false)
        end
    end
    self.hp = math.max(0, self.hp - amount * mult)
    if self.hp <= 0 then
        return true, true
    end
    return true, false
end

local function clearBeams(bosses)
    if bosses then
        bosses.beams = {}
    end
end

local function updateSpokeBeams(self, bosses, state, progress)
    if not bosses then return end
    local list = {}
    for _, sec in ipairs(self.sectors) do
        if not self:isSectorOverloaded(sec) then
            local a = sec.angle
            local ex = self.x + math.cos(a) * (self.ringRadius - 22)
            local ey = self.y + math.sin(a) * (self.ringRadius - 22)
            list[#list + 1] = {
                id = "citadel_spoke_" .. sec.index,
                x1 = self.coreX,
                y1 = self.coreY,
                x2 = ex,
                y2 = ey,
                width = 16,
                damage = 145,
                state = state,
                progress = progress or 0,
                color = { 0.24, 0.98, 0.76 },
                hitCooldown = 0,
            }
        end
    end
    bosses.beams = list
end

local function updateSplitTethers(self, bosses, state, progress)
    if not bosses then return end
    local phase2 = self:isPhase2()
    local pairsToDraw = {}
    if phase2 then
        pairsToDraw = { { 1, 2 }, { 2, 3 }, { 3, 1 } }
    else
        local skip = (self.tetherCycle % 3) + 1
        for i = 1, 3 do
            if i ~= skip then
                pairsToDraw[#pairsToDraw + 1] = { i, (i % 3) + 1 }
            end
        end
    end

    local prevById = {}
    for _, b in ipairs(bosses.beams or {}) do
        if b.id then prevById[b.id] = b end
    end

    local list = {}
    for _, pair in ipairs(pairsToDraw) do
        local sA, sB = self.sectors[pair[1]], self.sectors[pair[2]]
        if not self:isSectorOverloaded(sA) and not self:isSectorOverloaded(sB) then
            local id = "citadel_tether_" .. pair[1] .. "_" .. pair[2]
            local old = prevById[id]
            list[#list + 1] = {
                id = id,
                x1 = sA.x,
                y1 = sA.y,
                x2 = sB.x,
                y2 = sB.y,
                width = 15,
                damage = 140,
                state = state,
                progress = progress or 0,
                color = { 0.28, 0.96, 0.84 },
                hitCooldown = old and old.hitCooldown or 0,
            }
        end
    end
    bosses.beams = list
end

local function computeSplitSlot(self, secIndex, timeOffset)
    local cx, cy = Arena.width * 0.5, Arena.height * 0.5
    local a = self.ringAngle + (secIndex - 1) * (tau / 3) + timeOffset
    local rx = Arena.width * 0.36
    local ry = Arena.height * 0.36
    return clamp(cx + math.cos(a) * rx, 110, Arena.width - 110),
        clamp(cy + math.sin(a) * ry, 100, Arena.height - 100)
end

function Citadel:update(dt, ship, bosses)
    self.prevX, self.prevY = self.x, self.y
    self.prevCoreX, self.prevCoreY = self.coreX, self.coreY
    self.time = self.time + dt

    for _, sec in ipairs(self.sectors) do
        sec.prevX, sec.prevY = sec.x, sec.y
        if (sec.overloadTimer or 0) > 0 then
            sec.overloadTimer = math.max(0, sec.overloadTimer - dt)
        end
    end

    local enemies = bosses and bosses.enemies
    local fire = enemies and enemies.fire
    local shipAlive = ship and not ship:isDestroyed()
    local phase2 = self:isPhase2()

    if self.mode == "citadel" then
        self.modeTimer = self.modeTimer - dt
        self.x = Arena.width * 0.5 + math.sin(self.time * 0.35) * 65
        self.y = Arena.height * 0.5 + math.sin(self.time * 0.27) * 42
        self.coreX, self.coreY = self.x, self.y

        local rotSpeed = (phase2 and 0.42 or 0.28) * self.ringDir
        self.ringAngle = (self.ringAngle + rotSpeed * dt) % tau

        for _, sec in ipairs(self.sectors) do
            sec.angle = self.ringAngle + sec.baseOffset
            sec.x = self.x + math.cos(sec.angle) * self.ringRadius
            sec.y = self.y + math.sin(sec.angle) * self.ringRadius

            if not self:isSectorOverloaded(sec) and shipAlive and fire then
                sec.fireTimer = sec.fireTimer - dt
                if sec.fireTimer <= 0 then
                    sec.fireTimer = phase2 and 2.3 or 2.8
                    local outAngle = sec.angle
                    for k = -1, 1 do
                        local a = outAngle + math.rad(k * 20)
                        fire:spawnShot(sec.x, sec.y, math.cos(a) * 285, math.sin(a) * 285, "boss_prism")
                    end
                    Sfx.play("enemyOrb", 1.15)
                end
            end
        end

        -- Interior rotating laser spokes
        if self.spokeState == "idle" then
            self.spokeTimer = self.spokeTimer - dt
            if self.spokeTimer <= 0 then
                self.spokeState = "telegraph"
                self.spokeTimer = 1.15
                updateSpokeBeams(self, bosses, "telegraph", 0)
            end
        elseif self.spokeState == "telegraph" then
            self.spokeTimer = self.spokeTimer - dt
            updateSpokeBeams(self, bosses, "telegraph", clamp(1 - self.spokeTimer / 1.15, 0, 1))
            if self.spokeTimer <= 0 then
                self.spokeState = "active"
                self.spokeTimer = 3.4
                updateSpokeBeams(self, bosses, "active", 1)
                Sfx.play("laser", 0.80)
            end
        elseif self.spokeState == "active" then
            self.spokeTimer = self.spokeTimer - dt
            updateSpokeBeams(self, bosses, "active", 1)
            if self.spokeTimer <= 0 then
                self.spokeState = "idle"
                self.spokeTimer = phase2 and 2.2 or 3.0
                clearBeams(bosses)
            end
        end

        -- Core ring pulse with gateway gaps aligned to the 3 gates
        self.corePulseTimer = self.corePulseTimer - dt
        if self.corePulseTimer <= 0 and fire and shipAlive then
            self.corePulseTimer = phase2 and 3.1 or 3.8
            for _, sec in ipairs(self.sectors) do
                for k = -2, 2 do
                    local a = sec.angle + math.rad(k * 14)
                    fire:spawnShot(self.coreX, self.coreY, math.cos(a) * 225, math.sin(a) * 225, "boss_prism")
                end
            end
            Sfx.play("enemyOrb", 0.96)
        end

        if self.modeTimer <= 0 then
            clearBeams(bosses)
            self.spokeState = "idle"
            self.mode = "splitting"
            self.modeTimer = 1.1
            self.transitionProgress = 0
            for _, sec in ipairs(self.sectors) do
                sec.splitStartX, sec.splitStartY = sec.x, sec.y
                sec.splitTargetX, sec.splitTargetY = computeSplitSlot(self, sec.index, 0)
            end
            if bosses then
                bosses:emitBurst(self.coreX, self.coreY, 120, { 0.34, 0.96, 0.84 }, 22, 0.38)
            end
            Sfx.play("warp_jump", 1.15)
        end

    elseif self.mode == "splitting" then
        self.modeTimer = self.modeTimer - dt
        self.transitionProgress = easeInOutCubic(1 - self.modeTimer / 1.1)
        for _, sec in ipairs(self.sectors) do
            sec.x = sec.splitStartX + (sec.splitTargetX - sec.splitStartX) * self.transitionProgress
            sec.y = sec.splitStartY + (sec.splitTargetY - sec.splitStartY) * self.transitionProgress
        end
        if self.modeTimer <= 0 then
            self.mode = "split"
            self.modeTimer = 11.0
            self.tetherState = "telegraph"
            self.tetherTimer = 1.1
            self.tetherCycle = self.tetherCycle + 1
            updateSplitTethers(self, bosses, "telegraph", 0)
        end

    elseif self.mode == "split" then
        self.modeTimer = self.modeTimer - dt
        local orbitRate = phase2 and 0.34 or 0.20
        self.ringAngle = (self.ringAngle + orbitRate * self.ringDir * dt) % tau

        -- Central Core flies an agile figure-8 inside the triangle
        local cx, cy = Arena.width * 0.5, Arena.height * 0.5
        local goalX = cx + math.sin(self.time * 1.15) * 235
        local goalY = cy + math.sin(self.time * 2.30) * 145
        local blend = 1 - math.exp(-4.5 * dt)
        self.coreX = self.coreX + (goalX - self.coreX) * blend
        self.coreY = self.coreY + (goalY - self.coreY) * blend

        for _, sec in ipairs(self.sectors) do
            local tx, ty = computeSplitSlot(self, sec.index, 0)
            local sBlend = 1 - math.exp(-3.6 * dt)
            sec.x = sec.x + (tx - sec.x) * sBlend
            sec.y = sec.y + (ty - sec.y) * sBlend
            sec.angle = math.atan2(self.coreY - sec.y, self.coreX - sec.x)

            if not self:isSectorOverloaded(sec) and shipAlive and fire then
                sec.fireTimer = sec.fireTimer - dt
                if sec.fireTimer <= 0 then
                    sec.fireTimer = phase2 and 2.0 or 2.5
                    local aim = math.atan2(ship.y - sec.y, ship.x - sec.x)
                    for k = -1, 1 do
                        local a = aim + math.rad(k * 16)
                        fire:spawnShot(sec.x, sec.y, math.cos(a) * 330, math.sin(a) * 330, "boss_prism")
                    end
                    Sfx.play("enemyOrb", 1.18)
                end
                sec.railTimer = sec.railTimer - dt
                if sec.railTimer <= 0 then
                    sec.railTimer = phase2 and 3.4 or 4.5
                    local aim = math.atan2(ship.y - sec.y, ship.x - sec.x)
                    fire:spawnShot(sec.x, sec.y, math.cos(aim) * 760, math.sin(aim) * 760, "boss_rail")
                    Sfx.play("enemyLaser", 1.05)
                end
            end
        end

        if self.tetherState == "idle" then
            self.tetherTimer = self.tetherTimer - dt
            if self.tetherTimer <= 0 then
                self.tetherState = "telegraph"
                self.tetherTimer = 1.1
                self.tetherCycle = self.tetherCycle + 1
                updateSplitTethers(self, bosses, "telegraph", 0)
            end
        elseif self.tetherState == "telegraph" then
            self.tetherTimer = self.tetherTimer - dt
            updateSplitTethers(self, bosses, "telegraph", clamp(1 - self.tetherTimer / 1.1, 0, 1))
            if self.tetherTimer <= 0 then
                self.tetherState = "active"
                self.tetherTimer = 2.6
                updateSplitTethers(self, bosses, "active", 1)
                Sfx.play("laser", 0.88)
            end
        elseif self.tetherState == "active" then
            self.tetherTimer = self.tetherTimer - dt
            updateSplitTethers(self, bosses, "active", 1)
            if self.tetherTimer <= 0 then
                self.tetherState = "idle"
                self.tetherTimer = 1.3
                clearBeams(bosses)
            end
        end

        if self.modeTimer <= 0 then
            clearBeams(bosses)
            self.tetherState = "idle"
            self.mode = "combining"
            self.modeTimer = 1.1
            self.transitionProgress = 0
            self.x, self.y = Arena.width * 0.5, Arena.height * 0.5
            self.splitCoreStartX, self.splitCoreStartY = self.coreX, self.coreY
            for _, sec in ipairs(self.sectors) do
                sec.splitStartX, sec.splitStartY = sec.x, sec.y
                local a = self.ringAngle + sec.baseOffset
                sec.splitTargetX = self.x + math.cos(a) * self.ringRadius
                sec.splitTargetY = self.y + math.sin(a) * self.ringRadius
            end
            Sfx.play("warp_arrive", 1.1)
        end

    elseif self.mode == "combining" then
        self.modeTimer = self.modeTimer - dt
        self.transitionProgress = easeInOutCubic(1 - self.modeTimer / 1.1)
        self.coreX = (self.splitCoreStartX or self.x) + (self.x - (self.splitCoreStartX or self.x)) * self.transitionProgress
        self.coreY = (self.splitCoreStartY or self.y) + (self.y - (self.splitCoreStartY or self.y)) * self.transitionProgress
        for _, sec in ipairs(self.sectors) do
            sec.x = sec.splitStartX + (sec.splitTargetX - sec.splitStartX) * self.transitionProgress
            sec.y = sec.splitStartY + (sec.splitTargetY - sec.splitStartY) * self.transitionProgress
        end
        if self.modeTimer <= 0 then
            self.mode = "citadel"
            self.modeTimer = 13.0
            self.ringDir = -self.ringDir
            self.spokeState = "idle"
            self.spokeTimer = 1.6
            self.coreX, self.coreY = self.x, self.y
            if bosses then
                bosses:emitBurst(self.coreX, self.coreY, 140, { 0.34, 0.96, 0.84 }, 20, 0.36)
            end
        end
    end

    self:refreshColliders(false)
end

function Citadel:getHudState()
    local secList = {}
    for i, sec in ipairs(self.sectors) do
        local overloaded = self:isSectorOverloaded(sec)
        secList[i] = {
            id = sec.id,
            label = I18n.t(sec.labelKey),
            hp = overloaded and 0 or (sec.overloadMax - sec.overloadDamage),
            maxHp = sec.overloadMax,
            destroyed = overloaded,
        }
    end
    local modeLabel = I18n.t("boss.citadel.state.citadel")
    if self.mode == "splitting" then
        modeLabel = I18n.t("boss.citadel.state.splitting")
    elseif self.mode == "split" then
        modeLabel = I18n.t("boss.citadel.state.split")
    elseif self.mode == "combining" then
        modeLabel = I18n.t("boss.citadel.state.combining")
    end
    return {
        id = self.id,
        name = self.name,
        subtitle = I18n.t("boss.citadel.subtitle"),
        accentColor = self.accentColor,
        hp = self.hp,
        maxHp = self.maxHp,
        phaseMarkers = { 0.50 },
        gimmickType = "citadel",
        mode = self.mode,
        parts = secList,
        stateLabel = modeLabel,
    }
end

local function drawCurvedPlateStrip(g, cx, cy, innerR, outerR, a0, a1, steps, fillCol, glowCol, rimCol)
    -- Builds outer boundary line chain (inner curve forward + outer curve reverse + closed)
    -- and fills each radial slice as a strictly convex quad so concave arcs never tear.
    local outline = {}
    for i = 0, steps do
        local a = a0 + (a1 - a0) * (i / steps)
        outline[#outline + 1] = cx + math.cos(a) * innerR
        outline[#outline + 1] = cy + math.sin(a) * innerR
    end
    for i = steps, 0, -1 do
        local a = a0 + (a1 - a0) * (i / steps)
        outline[#outline + 1] = cx + math.cos(a) * outerR
        outline[#outline + 1] = cy + math.sin(a) * outerR
    end

    g.setBlendMode("add")
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.10)
    g.setLineWidth(6.5)
    g.polygon("line", outline)
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.20)
    g.setLineWidth(3.2)
    g.polygon("line", outline)
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.34)
    g.setLineWidth(1.5)
    g.polygon("line", outline)

    g.setBlendMode("alpha")
    g.setColor(fillCol[1], fillCol[2], fillCol[3], fillCol[4] or 0.96)
    for s = 0, steps - 1 do
        local sa0 = a0 + (a1 - a0) * (s / steps)
        local sa1 = a0 + (a1 - a0) * ((s + 1) / steps)
        local c0, s0 = math.cos(sa0), math.sin(sa0)
        local c1, s1 = math.cos(sa1), math.sin(sa1)
        g.polygon("fill",
            cx + c0 * innerR, cy + s0 * innerR,
            cx + c0 * outerR, cy + s0 * outerR,
            cx + c1 * outerR, cy + s1 * outerR,
            cx + c1 * innerR, cy + s1 * innerR
        )
    end
    g.setLineWidth(1.0)
    g.setColor(rimCol[1], rimCol[2], rimCol[3], 0.92)
    g.polygon("line", outline)
end

local function drawArcSectorWall(g, cx, cy, ringRadius, centerAngle, overloaded, pulse)
    local primCol = overloaded and { 1.0, 0.68, 0.17 } or { 0.18, 0.95, 0.72 }
    local rimCol = overloaded and { 1.0, 0.90, 0.68 } or { 0.72, 1.0, 0.92 }
    local fillDark = overloaded and { 0.23, 0.11, 0.06 } or { 0.07, 0.17, 0.18 }
    local fillMid = overloaded and { 0.40, 0.19, 0.09 } or { 0.12, 0.29, 0.30 }
    local fillLight = overloaded and { 0.56, 0.27, 0.12 } or { 0.18, 0.45, 0.44 }

    local aStart = centerAngle - ARC_HALF_SPAN
    local aEnd = centerAngle + ARC_HALF_SPAN

    -- Tier 1: Dark Girder Structural Underframe + diagonal truss struts
    local ufInner, ufOuter = ringRadius - 20, ringRadius + 20
    local ufSlices = 12
    g.setBlendMode("alpha")
    g.setColor(0.04, 0.08, 0.09, 0.96)
    for s = 0, ufSlices - 1 do
        local sa0 = aStart + (aEnd - aStart) * (s / ufSlices)
        local sa1 = aStart + (aEnd - aStart) * ((s + 1) / ufSlices)
        local c0, s0 = math.cos(sa0), math.sin(sa0)
        local c1, s1 = math.cos(sa1), math.sin(sa1)
        g.polygon("fill",
            cx + c0 * ufInner, cy + s0 * ufInner,
            cx + c0 * ufOuter, cy + s0 * ufOuter,
            cx + c1 * ufOuter, cy + s1 * ufOuter,
            cx + c1 * ufInner, cy + s1 * ufInner
        )
    end
    g.setLineWidth(1.2)
    g.setColor(overloaded and 0.36 or 0.12, overloaded and 0.18 or 0.29, overloaded and 0.09 or 0.31, 0.85)
    for s = -4, 4 do
        local sa0 = centerAngle + (s / 4.5) * ARC_HALF_SPAN
        local sa1 = centerAngle + ((s + 0.8) / 4.5) * ARC_HALF_SPAN
        g.line(cx + math.cos(sa0) * (ringRadius - 18), cy + math.sin(sa0) * (ringRadius - 18),
               cx + math.cos(sa1) * (ringRadius + 18), cy + math.sin(sa1) * (ringRadius + 18))
    end

    -- Tier 2: Recessed Dual Luminous Energy Rails in the plate joints
    g.setBlendMode("add")
    for _, rr in ipairs({ ringRadius - 6, ringRadius + 6 }) do
        g.setLineWidth(4.5)
        g.setColor(primCol[1], primCol[2], primCol[3], 0.22 * pulse)
        g.arc("line", "open", cx, cy, rr, aStart, aEnd)
        g.setLineWidth(1.8)
        g.setColor(primCol[1], primCol[2], primCol[3], 0.78 * pulse)
        g.arc("line", "open", cx, cy, rr, aStart, aEnd)
    end
    g.setBlendMode("alpha")

    -- Tier 3: 3 Separated Floating Titanium-Mint Armor Segments (~24.5 deg each, 3 deg expansion joints)
    local segHalf = math.rad(12.25)
    local stepAng = math.rad(27.5)
    for _, k in ipairs({ -1, 0, 1 }) do
        local ca = centerAngle + k * stepAng
        drawCurvedPlateStrip(g, cx, cy, ringRadius - 14, ringRadius + 15, ca - segHalf, ca + segHalf, 5,
            k == 0 and fillLight or fillMid, primCol, rimCol)
    end

    -- Tier 4a: Outer Turret Buttress Hoods at -22, 0, +22 deg
    for _, deg in ipairs({ -22, 0, 22 }) do
        local a = centerAngle + math.rad(deg)
        local c, s = math.cos(a), math.sin(a)
        local tx, ty = -s, c
        Bosses.drawNovaPlate(g, {
            cx + c * (ringRadius + 11) - tx * 18, cy + s * (ringRadius + 11) - ty * 18,
            cx + c * (ringRadius + 32) - tx * 10, cy + s * (ringRadius + 32) - ty * 10,
            cx + c * (ringRadius + 32) + tx * 10, cy + s * (ringRadius + 32) + ty * 10,
            cx + c * (ringRadius + 11) + tx * 18, cy + s * (ringRadius + 11) + ty * 18,
        }, fillDark, primCol, rimCol, 0.85)
    end

    -- Tier 4b: Gateway Chevron Pylons flanking both sector portals
    for _, sign in ipairs({ -1, 1 }) do
        local edgeA = centerAngle + sign * ARC_HALF_SPAN
        local ce, se = math.cos(edgeA), math.sin(edgeA)
        local tx, ty = -se * sign, ce * sign
        Bosses.drawNovaPlate(g, {
            cx + ce * (ringRadius - 26) - tx * 4,  cy + se * (ringRadius - 26) - ty * 4,
            cx + ce * (ringRadius + 28) - tx * 14, cy + se * (ringRadius + 28) - ty * 14,
            cx + ce * (ringRadius + 26) + tx * 6,  cy + se * (ringRadius + 26) + ty * 6,
            cx + ce * (ringRadius - 24) + tx * 10, cy + se * (ringRadius - 24) + ty * 10,
        }, fillLight, primCol, { 1, 1, 1 }, 1.0)
        g.setColor(1, 0.98, 0.92, 0.95 * pulse)
        g.circle("fill", cx + ce * ringRadius, cy + se * ringRadius, 4.5)
    end

    -- 5 Inner Emitter Nodes (-36, -18, 0, 18, 36 deg)
    for _, degOffset in ipairs(NODE_OFFSETS) do
        local a = centerAngle + degOffset
        local c, s = math.cos(a), math.sin(a)
        local tx, ty = -s, c
        local er = ringRadius - 17
        g.setColor(fillDark[1], fillDark[2], fillDark[3], 1)
        g.polygon("fill",
            cx + c * (er - 12), cy + s * (er - 12),
            cx + c * (er + 2) - tx * 9, cy + s * (er + 2) - ty * 9,
            cx + c * (er + 10), cy + s * (er + 10),
            cx + c * (er + 2) + tx * 9, cy + s * (er + 2) + ty * 9
        )
        g.setLineWidth(1.0)
        g.setColor(rimCol[1], rimCol[2], rimCol[3], 0.92)
        g.polygon("line",
            cx + c * (er - 12), cy + s * (er - 12),
            cx + c * (er + 2) - tx * 9, cy + s * (er + 2) - ty * 9,
            cx + c * (er + 10), cy + s * (er + 10),
            cx + c * (er + 2) + tx * 9, cy + s * (er + 2) + ty * 9
        )
        g.setColor(primCol[1], primCol[2], primCol[3], 0.92)
        g.circle("fill", cx + c * (er - 3), cy + s * (er - 3), 4.2)
        g.setColor(1, 1, 1, 0.95 * pulse)
        g.circle("fill", cx + c * (er - 3), cy + s * (er - 3), 2.0)
    end
end

function Citadel:draw(time)
    local g = love.graphics
    local t = time or 0
    local pulse = 0.84 + 0.16 * math.sin(t * 5.2)

    g.push("all")
    g.setLineJoin("bevel")

    if self.mode == "citadel" then
        -- Faint interior blueprint ring
        g.setLineWidth(1.0)
        g.setColor(0.18, 0.95, 0.72, 0.18)
        g.circle("line", self.x, self.y, self.ringRadius)

        for _, sec in ipairs(self.sectors) do
            drawArcSectorWall(g, self.x, self.y, self.ringRadius, sec.angle, self:isSectorOverloaded(sec), pulse)
        end
    else
        -- Convergence guide rails during split/combine transitions
        if self.mode == "splitting" or self.mode == "combining" then
            for _, sec in ipairs(self.sectors) do
                Bosses.drawConduit(g, self.coreX, self.coreY, sec.x, sec.y, { 0.18, 0.95, 0.72 }, { 0.86, 1, 0.96 }, 1.6)
            end
        end

        -- 3 Triad Prism Bastions (sculpted 3-plate floating battleships)
        for _, sec in ipairs(self.sectors) do
            local overloaded = self:isSectorOverloaded(sec)
            local prim = overloaded and { 1.0, 0.68, 0.17 } or { 0.18, 0.95, 0.72 }
            local rim = overloaded and { 1.0, 0.90, 0.68 } or { 0.78, 1.0, 0.94 }
            local fillMain = overloaded and { 0.36, 0.16, 0.09 } or { 0.11, 0.30, 0.31 }
            local fillSub = overloaded and { 0.23, 0.11, 0.06 } or { 0.07, 0.18, 0.20 }
            g.push()
            g.translate(sec.x, sec.y)
            g.rotate((sec.angle or 0) + math.pi * 0.5)

            g.setBlendMode("add")
            g.setColor(prim[1], prim[2], prim[3], 0.16 * pulse)
            g.circle("fill", 0, 0, 58)
            g.setBlendMode("alpha")

            -- Recessed dark frame + energy conduits
            g.setColor(0.04, 0.09, 0.09, 0.96)
            g.polygon("fill", 0, -46, 38, 24, -38, 24)
            g.setLineWidth(1.1)
            g.setColor(prim[1], prim[2], prim[3], 0.55)
            g.polygon("line", 0, -46, 38, 24, -38, 24)
            Bosses.drawConduit(g, 0, 14, -24, 24, prim, { 1, 1, 1 }, 1.9)
            Bosses.drawConduit(g, 0, 14,  24, 24, prim, { 1, 1, 1 }, 1.9)

            -- 3 Floating Prism Bastion Plates
            Bosses.drawNovaPlate(g, { -6, -48, -3, -8, -26, 22, -44, 18 }, fillMain, prim, rim, 0.95)
            Bosses.drawNovaPlate(g, {  6, -48, 44, 18,  26, 22,   3, -8 }, fillMain, prim, rim, 0.95)
            Bosses.drawNovaPlate(g, { -24, 16, 24, 16, 18, 34, -18, 34 }, fillSub, prim, rim, 0.90)
            Bosses.drawPolygonCore(g, 0, 2, 13 * pulse, 6, prim, prim, t * 1.4)
            g.pop()
        end
    end

    -- Central 3-Petal Prism Core (dark hex vault + 3 rotating curved petals + 8-point prism core)
    g.push()
    g.translate(self.coreX, self.coreY)
    local hexVerts = {}
    for i = 0, 5 do
        local a = (i / 6) * tau
        hexVerts[#hexVerts + 1] = math.cos(a) * (self.coreRadius * 0.94)
        hexVerts[#hexVerts + 1] = math.sin(a) * (self.coreRadius * 0.94)
    end
    g.setColor(0.04, 0.09, 0.10, 0.96)
    g.polygon("fill", hexVerts)
    g.setLineWidth(1.3)
    g.setColor(0.18, 0.95, 0.72, 0.70)
    g.polygon("line", hexVerts)

    for k = 0, 2 do
        local ca = t * 0.85 - math.pi * 0.5 + k * (tau / 3)
        drawCurvedPlateStrip(g, 0, 0, self.coreRadius * 0.58, self.coreRadius * 1.08, ca - 0.68, ca + 0.68, 4,
            { 0.12, 0.29, 0.31 }, { 0.18, 0.95, 0.72 }, { 0.78, 1.0, 0.94 })
    end
    Bosses.drawPolygonCore(g, 0, 0, self.coreRadius * 0.48 * pulse, 8, { 0.18, 0.95, 0.72 }, { 0.56, 1.0, 0.90 }, -t * 1.2 + math.pi / 8)
    g.setLineWidth(1.1)
    g.setColor(0.43, 1.0, 0.86, 0.78)
    g.circle("line", 0, 0, self.coreRadius * 1.28)
    g.pop()

    g.pop()
end

function Citadel:captureReplayState()
    local secSnap = {}
    for i, sec in ipairs(self.sectors) do
        secSnap[i] = {
            index = sec.index,
            x = sec.x,
            y = sec.y,
            angle = sec.angle,
            baseOffset = sec.baseOffset,
            overloaded = self:isSectorOverloaded(sec),
        }
    end
    return {
        id = self.id,
        x = self.x,
        y = self.y,
        coreX = self.coreX,
        coreY = self.coreY,
        coreRadius = self.coreRadius,
        ringRadius = self.ringRadius,
        ringAngle = self.ringAngle,
        mode = self.mode,
        sectors = secSnap,
    }
end

function Citadel.buildReplayProxy(b0, b1, alpha)
    if not b0 then return nil end
    local t = alpha or 0
    local nextB = b1 or b0
    local sectors = {}
    for i, s0 in ipairs(b0.sectors or {}) do
        local s1 = nextB.sectors and nextB.sectors[i]
        sectors[i] = {
            index = s0.index,
            x = s0.x + ((s1 and s1.x or s0.x) - s0.x) * t,
            y = s0.y + ((s1 and s1.y or s0.y) - s0.y) * t,
            angle = s0.angle,
            baseOffset = s0.baseOffset,
            overloadTimer = s0.overloaded and 1 or 0,
        }
    end
    return setmetatable({
        id = b0.id,
        x = b0.x + ((nextB.x or b0.x) - b0.x) * t,
        y = b0.y + ((nextB.y or b0.y) - b0.y) * t,
        coreX = b0.coreX + ((nextB.coreX or b0.coreX) - b0.coreX) * t,
        coreY = b0.coreY + ((nextB.coreY or b0.coreY) - b0.coreY) * t,
        coreRadius = b0.coreRadius or 40,
        ringRadius = b0.ringRadius or RING_RADIUS,
        ringAngle = b0.ringAngle or 0,
        mode = b0.mode or "citadel",
        sectors = sectors,
    }, Citadel)
end

Bosses.register("citadel", Citadel)

return Citadel
