local Arena = require("src.core.arena")
local Sfx = require("src.audio.sfx")
local Bosses = require("src.combat.bosses")
local I18n = require("src.core.i18n")

local Ouroboros = {}
Ouroboros.__index = Ouroboros

local tau = 2 * math.pi
local SEGMENT_COUNT = 14
local SEGMENT_SPACING = 52
local NODE_SEGMENTS = { 4, 8, 12 }

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

local function shortestAngleDiff(from, to)
    return (to - from + math.pi) % tau - math.pi
end

local function lerpAngle(a, b, t)
    return (a + shortestAngleDiff(a, b) * t) % tau
end

local function isNodeIndex(segIdx)
    for i = 1, #NODE_SEGMENTS do
        if NODE_SEGMENTS[i] == segIdx then
            return i
        end
    end
    return nil
end

function Ouroboros.new(bosses, opts)
    opts = opts or {}
    local hpScale = opts.hpScale or 1.0
    local maxHp = math.floor(13500 * hpScale + 0.5)
    local nodeMaxHp = math.floor(1200 * hpScale + 0.5)

    local startX = -110
    local startY = Arena.height * 0.36
    local startAngle = math.pi * 0.5 -- facing right (+X)

    local path = {}
    for i = 18, 0, -1 do
        path[#path + 1] = {
            x = startX - i * 48,
            y = startY,
            angle = startAngle,
            riftIndex = 1,
        }
    end

    local segments = {}
    for i = 1, SEGMENT_COUNT do
        local frac = (i - 1) / math.max(1, SEGMENT_COUNT - 1)
        local r = 34 - frac * 14
        if i == SEGMENT_COUNT then r = 16 end
        local nodeIdx = isNodeIndex(i)
        segments[i] = {
            index = i,
            x = startX - i * SEGMENT_SPACING,
            y = startY,
            prevX = startX - i * SEGMENT_SPACING,
            prevY = startY,
            angle = startAngle,
            radius = r,
            riftIndex = 1,
            visible = true,
            isNode = nodeIdx ~= nil,
            nodeIndex = nodeIdx,
            nodeHp = nodeIdx and nodeMaxHp or nil,
            nodeMaxHp = nodeIdx and nodeMaxHp or nil,
            nodeBroken = false,
            label = nodeIdx and I18n.t("boss.ouroboros.node", nodeIdx) or nil,
        }
    end

    local nodes = {}
    for idx, segIdx in ipairs(NODE_SEGMENTS) do
        nodes[idx] = segments[segIdx]
    end

    local self = setmetatable({
        id = "ouroboros",
        name = "OUROBOROS RIFT-SERPENT",
        subtitle = I18n.t("boss.ouroboros.subtitle"),
        accentColor = { 0.76, 0.38, 1.0 },
        combatPower = 650,
        deathRadius = 190,
        x = startX,
        y = startY,
        prevX = startX,
        prevY = startY,
        vx = 280,
        vy = 0,
        angle = startAngle,
        headRadius = 38,
        mass = 45,
        hp = maxHp,
        maxHp = maxHp,
        currentRiftIndex = 1,
        path = path,
        segments = segments,
        nodes = nodes,
        state = "enter",
        stateTimer = 1.6,
        attackCycle = 0,
        coilWaveTimer = 0.7,
        coilSegParity = 0,
        barrageVolleys = 0,
        barrageDelay = 0,
        hiddenInRift = false,
        riftSwallowDist = 0,
        exitPortal = nil,
        entryPortal = nil,
        ambushPortals = nil,
        lungeTargetAngle = startAngle,
        lungeWakeTimer = 0,
        colliders = {},
        rng = opts.rng or math.random,
    }, Ouroboros)

    self:updateSegmentChain(true)
    self:refreshColliders(true)
    return self
end

function Ouroboros:isPhase2()
    return (self.hp / math.max(1, self.maxHp)) <= 0.60
end

function Ouroboros:pushPathSample(x, y, angle, riftIndex, force)
    local n = #self.path
    local last = self.path[n]
    if not force and last and last.riftIndex == riftIndex then
        local dx, dy = x - last.x, y - last.y
        if dx * dx + dy * dy < 36 then
            return
        end
    end
    self.path[n + 1] = {
        x = x,
        y = y,
        angle = angle,
        riftIndex = riftIndex,
    }
    if #self.path > 360 then
        local trimmed = {}
        local start = #self.path - 240
        for i = start, #self.path do
            trimmed[#trimmed + 1] = self.path[i]
        end
        self.path = trimmed
    end
end

function Ouroboros:updateSegmentChain(resetPrev)
    local swallow = self.hiddenInRift and (self.riftSwallowDist or 0) or 0
    local path = self.path
    local pIdx = #path
    local accDist = 0

    local segIdx = 1
    while segIdx <= SEGMENT_COUNT do
        local seg = self.segments[segIdx]
        if not resetPrev then
            seg.prevX, seg.prevY = seg.x, seg.y
        end
        local targetDist = segIdx * SEGMENT_SPACING
        if self.hiddenInRift and targetDist < swallow then
            seg.visible = false
            segIdx = segIdx + 1
        else
            local pathTarget = targetDist - swallow
            local placed = false
            while pIdx > 1 do
                local pb = path[pIdx]
                local pa = path[pIdx - 1]
                if pb.riftIndex ~= pa.riftIndex then
                    -- Dimensional seam: zero arc-length jump across rift boundary.
                    if pathTarget <= accDist + 1e-6 then
                        seg.x, seg.y = pb.x, pb.y
                        seg.angle = pb.angle
                        seg.riftIndex = pb.riftIndex
                        seg.visible = (not self.hiddenInRift) or (seg.riftIndex < self.currentRiftIndex)
                        placed = true
                        break
                    end
                    pIdx = pIdx - 1
                else
                    local dx, dy = pa.x - pb.x, pa.y - pb.y
                    local stepLen = math.sqrt(dx * dx + dy * dy)
                    if accDist + stepLen >= pathTarget then
                        local frac = stepLen > 1e-6 and ((pathTarget - accDist) / stepLen) or 0
                        seg.x = pb.x + dx * frac
                        seg.y = pb.y + dy * frac
                        seg.angle = lerpAngle(pb.angle, pa.angle, frac)
                        seg.riftIndex = pb.riftIndex
                        seg.visible = (not self.hiddenInRift) or (seg.riftIndex < self.currentRiftIndex)
                        placed = true
                        break
                    end
                    accDist = accDist + stepLen
                    pIdx = pIdx - 1
                end
            end
            if not placed then
                local tailPt = path[1]
                seg.x, seg.y = tailPt.x, tailPt.y
                seg.angle = tailPt.angle
                seg.riftIndex = tailPt.riftIndex
                seg.visible = (not self.hiddenInRift) or (seg.riftIndex < self.currentRiftIndex)
            end
            if resetPrev then
                seg.prevX, seg.prevY = seg.x, seg.y
            end
            segIdx = segIdx + 1
        end
    end
end

function Ouroboros:refreshColliders(resetPrev)
    local list = {}
    if not self.hiddenInRift then
        list[#list + 1] = {
            id = "ouroboros_head",
            x = self.x,
            y = self.y,
            prevX = resetPrev and self.x or self.prevX,
            prevY = resetPrev and self.y or self.prevY,
            vx = self.vx,
            vy = self.vy,
            radius = self.headRadius,
            mass = self.mass,
            tangible = true,
            hittable = true,
            damageMult = 1.15,
            isCore = true,
            label = I18n.t("boss.ouroboros.head"),
        }
    end
    for i = 1, SEGMENT_COUNT do
        local seg = self.segments[i]
        if seg.visible then
            local isNodeActive = seg.isNode and not seg.nodeBroken
            list[#list + 1] = {
                id = "ouroboros_seg_" .. i,
                x = seg.x,
                y = seg.y,
                prevX = seg.prevX,
                prevY = seg.prevY,
                vx = self.vx * 0.6,
                vy = self.vy * 0.6,
                radius = seg.radius,
                mass = self.mass * 0.7,
                tangible = true,
                hittable = true,
                damageMult = isNodeActive and 1.35 or 0.85,
                segment = seg,
                trackNearMiss = isNodeActive or (i % 3 == 0),
                label = isNodeActive and I18n.t("boss.ouroboros.node", seg.nodeIndex) or nil,
            }
        end
    end
    self.colliders = list
end

function Ouroboros:getColliders()
    return self.colliders
end

function Ouroboros:applyDamage(collider, amount, hitX, hitY, bosses)
    if self.dead or not amount or amount <= 0 then return false, false end
    local seg = collider.segment
    local bonusDmg = 0
    if seg and seg.isNode and not seg.nodeBroken then
        seg.nodeHp = seg.nodeHp - amount
        if seg.nodeHp <= 0 then
            seg.nodeHp = 0
            seg.nodeBroken = true
            bonusDmg = 400
            if bosses then
                bosses:emitBurst(seg.x, seg.y, 72, { 0.42, 0.94, 1.0 }, 24, 0.40)
                if bosses.enemies and bosses.enemies.gladiator then
                    local ShipMod = require("src.combat.ship")
                    bosses.enemies.gladiator:recordDestroy(
                        140,
                        bosses.enemies.playerCombatPower or ShipMod.combatPower,
                        seg.x,
                        seg.y
                    )
                end
            end
            Sfx.play("enemy_destroy", 0.78)
            self:refreshColliders(false)
        end
    end
    local mult = collider.damageMult or 1.0
    self.hp = math.max(0, self.hp - (amount * mult + bonusDmg))
    if self.hp <= 0 then
        return true, true
    end
    return true, false
end

local function steerToward(self, dt, tx, ty, speed, turnRate)
    local desired = math.atan2(tx - self.x, -(ty - self.y)) % tau
    local diff = shortestAngleDiff(self.angle, desired)
    local limit = turnRate * dt
    self.angle = (self.angle + clamp(diff, -limit, limit)) % tau
    self.vx = math.sin(self.angle) * speed
    self.vy = -math.cos(self.angle) * speed
    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt
    self:pushPathSample(self.x, self.y, self.angle, self.currentRiftIndex, false)
end

local function syncBossPortals(self, bosses)
    if not bosses then return end
    local list = {}
    if self.exitPortal then list[#list + 1] = self.exitPortal end
    if self.entryPortal then list[#list + 1] = self.entryPortal end
    if self.ambushPortals then
        for _, p in ipairs(self.ambushPortals) do
            list[#list + 1] = p
        end
    end
    bosses.portals = list
end

local function setWarningLine(bosses, id, x1, y1, x2, y2, progress, color)
    if not bosses then return end
    local found = nil
    for _, b in ipairs(bosses.beams) do
        if b.id == id then found = b; break end
    end
    if not found then
        found = { id = id, width = 26, damage = 0, state = "telegraph", color = color or { 0.42, 0.94, 1.0 } }
        bosses.beams[#bosses.beams + 1] = found
    end
    found.x1, found.y1, found.x2, found.y2 = x1, y1, x2, y2
    found.state = "telegraph"
    found.progress = progress or 0
end

local function clearWarningLines(bosses)
    if not bosses then return end
    bosses.beams = {}
end

local function chooseEdgeEntryNearPlayer(self, ship)
    local margin = 105
    local edge = math.floor(self.rng() * 4) + 1
    local sx = ship and ship.x or (Arena.width * 0.5)
    local sy = ship and ship.y or (Arena.height * 0.5)
    local ex, ey
    if edge == 1 then
        ex, ey = margin, clamp(sy + (self.rng() - 0.5) * 260, 120, Arena.height - 120)
    elseif edge == 2 then
        ex, ey = Arena.width - margin, clamp(sy + (self.rng() - 0.5) * 260, 120, Arena.height - 120)
    elseif edge == 3 then
        ex, ey = clamp(sx + (self.rng() - 0.5) * 320, 140, Arena.width - 140), margin
    else
        ex, ey = clamp(sx + (self.rng() - 0.5) * 320, 140, Arena.width - 140), Arena.height - margin
    end
    local aimAngle = math.atan2(sx - ex, -(sy - ey)) % tau
    return ex, ey, aimAngle
end

function Ouroboros:teleportThroughRift(newX, newY, newAngle)
    self.currentRiftIndex = self.currentRiftIndex + 1
    self.x = newX
    self.y = newY
    self.prevX = newX
    self.prevY = newY
    self.angle = newAngle % tau
    self:pushPathSample(newX, newY, self.angle, self.currentRiftIndex, true)
    Sfx.play("enemy_warp_arrive", 0.72)
end

function Ouroboros:update(dt, ship, bosses)
    self.prevX, self.prevY = self.x, self.y
    local enemies = bosses and bosses.enemies
    local fire = enemies and enemies.fire
    local shipAlive = ship and not ship:isDestroyed()
    local phase2 = self:isPhase2()

    if self.state == "enter" then
        self.stateTimer = self.stateTimer - dt
        local sx, sy = Arena.width * 0.25, Arena.height * 0.34
        steerToward(self, dt, sx, sy, 280, 2.2)
        if self.stateTimer <= 0 then
            self.state = "coil"
            self.stateTimer = 5.2
            self.coilWaveTimer = 0.75
        end

    elseif self.state == "coil" then
        self.stateTimer = self.stateTimer - dt
        local t = (5.2 - self.stateTimer)
        local targetX = Arena.width * 0.5 + math.sin(t * 1.15) * (Arena.width * 0.36)
        local targetY = Arena.height * 0.5 + math.cos(t * 0.85) * (Arena.height * 0.30)
        steerToward(self, dt, targetX, targetY, phase2 and 315 or 285, 2.3)

        self.coilWaveTimer = self.coilWaveTimer - dt
        if self.coilWaveTimer <= 0 and fire and shipAlive then
            self.coilWaveTimer = phase2 and 0.62 or 0.78
            self.coilSegParity = 1 - self.coilSegParity
            for i = 2, SEGMENT_COUNT - 1, 2 do
                local seg = self.segments[i + self.coilSegParity]
                if seg and seg.visible then
                    local nx, ny = math.cos(seg.angle), math.sin(seg.angle)
                    local side = (i % 4 == 0) and 1 or -1
                    fire:spawnShot(seg.x, seg.y, nx * side * 215, ny * side * 215, "boss_void")
                end
            end
            Sfx.play("enemyOrb", 1.08)
        end

        if self.stateTimer <= 0 then
            self.attackCycle = self.attackCycle + 1
            if (self.attackCycle % 2 == 1) then
                self.state = "maw_charge"
                self.stateTimer = 0.70
                self.barrageVolleys = 3
            else
                self:beginRiftLunge(ship, bosses)
            end
        end

    elseif self.state == "maw_charge" then
        self.stateTimer = self.stateTimer - dt
        if ship then
            steerToward(self, dt, ship.x, ship.y, 115, 2.5)
        end
        if self.stateTimer <= 0 then
            self.state = "maw_fire"
            self.barrageDelay = 0
        end

    elseif self.state == "maw_fire" then
        if ship then
            steerToward(self, dt, ship.x, ship.y, 115, 1.8)
        end
        self.barrageDelay = self.barrageDelay - dt
        if self.barrageDelay <= 0 then
            if fire and shipAlive then
                local aim = math.atan2(ship.y - self.y, ship.x - self.x)
                for k = -2, 2 do
                    local a = aim + math.rad(k * 15)
                    fire:spawnShot(self.x, self.y, math.cos(a) * 265, math.sin(a) * 265, "boss_void")
                end
                fire:spawnShot(self.x, self.y, math.cos(aim) * 720, math.sin(aim) * 720, "boss_rail")
                for _, node in ipairs(self.nodes) do
                    if node.visible and not node.nodeBroken then
                        for arm = 0, 3 do
                            local a = node.angle + arm * (tau * 0.25) + self.barrageVolleys * 0.35
                            fire:spawnShot(node.x, node.y, math.cos(a) * 195, math.sin(a) * 195, "boss_void")
                        end
                    end
                end
                Sfx.play("enemyLaser", 1.12)
            end
            self.barrageVolleys = self.barrageVolleys - 1
            self.barrageDelay = 0.65
            if self.barrageVolleys <= 0 then
                if phase2 then
                    self:beginAmbush(ship, bosses)
                else
                    self.state = "coil"
                    self.stateTimer = 4.6
                end
            end
        end

    elseif self.state == "lunge_prep" then
        self.stateTimer = self.stateTimer - dt
        if self.exitPortal then
            steerToward(self, dt, self.exitPortal.x, self.exitPortal.y, 340, 4.0)
        end
        local p = clamp(1 - self.stateTimer / 0.95, 0, 1)
        if self.entryPortal then
            local fx, fy = math.sin(self.lungeTargetAngle), -math.cos(self.lungeTargetAngle)
            setWarningLine(bosses, "ouroboros_lunge",
                self.entryPortal.x, self.entryPortal.y,
                self.entryPortal.x + fx * 1500, self.entryPortal.y + fy * 1500,
                p, { 0.42, 0.94, 1.0 })
        end
        if self.stateTimer <= 0 and self.entryPortal then
            clearWarningLines(bosses)
            self:teleportThroughRift(self.entryPortal.x, self.entryPortal.y, self.lungeTargetAngle)
            self.state = "lunge_dash"
            self.stateTimer = 1.65
            self.lungeWakeTimer = 0.08
        end

    elseif self.state == "lunge_dash" then
        self.stateTimer = self.stateTimer - dt
        local spd = 560
        self.vx = math.sin(self.angle) * spd
        self.vy = -math.cos(self.angle) * spd
        self.x = self.x + self.vx * dt
        self.y = self.y + self.vy * dt
        self:pushPathSample(self.x, self.y, self.angle, self.currentRiftIndex, false)

        self.lungeWakeTimer = self.lungeWakeTimer - dt
        if self.lungeWakeTimer <= 0 and fire and shipAlive then
            self.lungeWakeTimer = 0.14
            local perpX, perpY = math.cos(self.angle), math.sin(self.angle)
            fire:spawnShot(self.x, self.y, perpX * 195, perpY * 195, "boss_void")
            fire:spawnShot(self.x, self.y, -perpX * 195, -perpY * 195, "boss_void")
        end

        local outBounds = self.x < 70 or self.x > Arena.width - 70 or self.y < 70 or self.y > Arena.height - 70
        if self.stateTimer <= 0 or (self.stateTimer < 1.15 and outBounds) then
            self.exitPortal = nil
            self.entryPortal = nil
            syncBossPortals(self, bosses)
            self.state = "coil"
            self.stateTimer = 4.6
        end

    elseif self.state == "ambush_swallow" then
        self.stateTimer = self.stateTimer - dt
        self.riftSwallowDist = self.riftSwallowDist + 680 * dt
        if self.stateTimer <= 0 then
            self.exitPortal = nil
            self:setupAmbushPortals(ship, bosses)
            self.state = "ambush_telegraph"
            self.stateTimer = 1.10
        end

    elseif self.state == "ambush_telegraph" then
        self.stateTimer = self.stateTimer - dt
        local p = clamp(1 - self.stateTimer / 1.10, 0, 1)
        if self.entryPortal then
            local fx, fy = math.sin(self.lungeTargetAngle), -math.cos(self.lungeTargetAngle)
            setWarningLine(bosses, "ouroboros_ambush",
                self.entryPortal.x, self.entryPortal.y,
                self.entryPortal.x + fx * 1500, self.entryPortal.y + fy * 1500,
                p, { 0.42, 0.94, 1.0 })
        end
        if self.stateTimer <= 0 then
            clearWarningLines(bosses)
            if fire then
                for _, dp in ipairs(self.ambushPortals or {}) do
                    for k = 0, 7 do
                        local a = (k / 8) * tau
                        fire:spawnShot(dp.x, dp.y, math.cos(a) * 235, math.sin(a) * 235, "boss_void")
                    end
                    if bosses then
                        bosses:emitBurst(dp.x, dp.y, 58, { 0.78, 0.36, 1.0 }, 12, 0.30)
                    end
                end
            end
            self.hiddenInRift = false
            self.riftSwallowDist = 0
            if self.entryPortal then
                self:teleportThroughRift(self.entryPortal.x, self.entryPortal.y, self.lungeTargetAngle)
            end
            self.ambushPortals = nil
            self.state = "lunge_dash"
            self.stateTimer = 1.45
            self.lungeWakeTimer = 0.08
        end
    end

    syncBossPortals(self, bosses)
    self:updateSegmentChain(false)
    self:refreshColliders(false)
end

function Ouroboros:beginRiftLunge(ship, bosses)
    local fx, fy = math.sin(self.angle), -math.cos(self.angle)
    local ex = clamp(self.x + fx * 180, 95, Arena.width - 95)
    local ey = clamp(self.y + fy * 180, 95, Arena.height - 95)
    local nx, ny, aimAngle = chooseEdgeEntryNearPlayer(self, ship)
    self.exitPortal = {
        x = ex, y = ey, radius = 48, open = 1, spin = 3.6,
        color = { 0.76, 0.34, 1.0 }, coreColor = { 0.44, 0.94, 1.0 },
    }
    self.entryPortal = {
        x = nx, y = ny, radius = 50, open = 1, spin = -3.8,
        color = { 0.42, 0.94, 1.0 }, coreColor = { 0.92, 0.98, 1.0 },
    }
    self.lungeTargetAngle = aimAngle
    self.state = "lunge_prep"
    self.stateTimer = 0.95
    syncBossPortals(self, bosses)
end

function Ouroboros:beginAmbush(ship, bosses)
    local fx, fy = math.sin(self.angle), -math.cos(self.angle)
    local ex = clamp(self.x + fx * 40, 95, Arena.width - 95)
    local ey = clamp(self.y + fy * 40, 95, Arena.height - 95)
    self:pushPathSample(ex, ey, self.angle, self.currentRiftIndex, true)
    self.hiddenInRift = true
    self.riftSwallowDist = 0
    self.exitPortal = {
        x = ex, y = ey, radius = 52, open = 1, spin = 4.2,
        color = { 0.76, 0.34, 1.0 }, coreColor = { 0.95, 0.68, 1.0 },
    }
    self.entryPortal = nil
    self.ambushPortals = nil
    self.state = "ambush_swallow"
    self.stateTimer = 0.85
    syncBossPortals(self, bosses)
end

function Ouroboros:setupAmbushPortals(ship, bosses)
    local nx, ny, aimAngle = chooseEdgeEntryNearPlayer(self, ship)
    self.entryPortal = {
        x = nx, y = ny, radius = 54, open = 1, spin = -4.5,
        color = { 0.38, 0.96, 1.0 }, coreColor = { 0.94, 1.0, 1.0 },
    }
    self.lungeTargetAngle = aimAngle
    local sx = ship and ship.x or Arena.width * 0.5
    local sy = ship and ship.y or Arena.height * 0.5
    local decoys = {}
    for k = 1, 2 do
        local a = (k == 1 and 2.1 or -2.1) + self.rng() * 0.6
        local dx = clamp(sx + math.cos(a) * 280, 110, Arena.width - 110)
        local dy = clamp(sy + math.sin(a) * 240, 110, Arena.height - 110)
        decoys[k] = {
            x = dx, y = dy, radius = 46, open = 1, spin = 3.2,
            color = { 0.86, 0.30, 0.96 }, coreColor = { 0.72, 0.42, 0.98 },
        }
    end
    self.ambushPortals = decoys
    syncBossPortals(self, bosses)
end

function Ouroboros:getHudState()
    local nodeList = {}
    for i, node in ipairs(self.nodes) do
        nodeList[i] = {
            id = "node_" .. i,
            label = I18n.t("boss.ouroboros.node", node.nodeIndex or i),
            hp = node.nodeHp,
            maxHp = node.nodeMaxHp,
            destroyed = node.nodeBroken,
        }
    end
    local stateText = I18n.t("boss.ouroboros.state.cruise")
    if self.state == "lunge_prep" or self.state == "lunge_dash" then
        stateText = I18n.t("boss.ouroboros.state.lunge")
    elseif self.state == "ambush_swallow" or self.state == "ambush_telegraph" then
        stateText = I18n.t("boss.ouroboros.state.ambush")
    elseif self.state == "maw_charge" or self.state == "maw_fire" then
        stateText = I18n.t("boss.ouroboros.state.maw")
    end
    return {
        id = self.id,
        name = self.name,
        subtitle = I18n.t("boss.ouroboros.subtitle"),
        accentColor = self.accentColor,
        hp = self.hp,
        maxHp = self.maxHp,
        phaseMarkers = { 0.60 },
        gimmickType = "nodes",
        parts = nodeList,
        stateLabel = stateText,
    }
end

function Ouroboros:draw(time)
    local g = love.graphics
    local t = time or 0
    local pulse = 0.84 + 0.16 * math.sin(t * 6.0)

    g.push("all")
    g.setLineJoin("bevel")

    -- 1. Luminous braided twin spine conduits ONLY between consecutive visible segments in the same riftIndex
    local prevPt = not self.hiddenInRift and { x = self.x, y = self.y, riftIndex = self.currentRiftIndex } or nil
    for i = 1, SEGMENT_COUNT do
        local seg = self.segments[i]
        if seg.visible then
            if prevPt and prevPt.riftIndex == seg.riftIndex then
                g.setBlendMode("alpha")
                g.setLineWidth(11)
                g.setColor(0.09, 0.04, 0.16, 0.92)
                g.line(prevPt.x, prevPt.y, seg.x, seg.y)
                Bosses.drawConduit(g, prevPt.x, prevPt.y, seg.x, seg.y,
                    { 0.78, 0.30, 1.0 }, { 0.24, 0.93, 1.0 }, 2.6 * pulse)
            end
            prevPt = seg
        else
            prevPt = nil
        end
    end

    -- 2. Draw articulated 5-plate vertebrae from tail to neck
    for i = SEGMENT_COUNT, 1, -1 do
        local seg = self.segments[i]
        if seg.visible then
            local r = seg.radius
            local h = r * 0.94
            local nodeActive = seg.isNode and not seg.nodeBroken
            local wingW = nodeActive and r * 1.55 or r * 1.24
            local glowCol = nodeActive and { 0.24, 0.93, 1.0 } or { 0.72, 0.36, 1.0 }
            local rimCol = nodeActive and { 0.72, 0.98, 1.0 } or { 0.91, 0.80, 1.0 }

            g.push()
            g.translate(seg.x, seg.y)
            g.rotate(seg.angle)

            if nodeActive then
                g.setBlendMode("add")
                g.setColor(0.24, 0.93, 1.0, 0.26 * pulse)
                g.circle("fill", 0, 0, r * 1.55)
                g.setBlendMode("alpha")
            end

            -- Recessed void-indigo underframe hex
            g.setColor(0.067, 0.031, 0.114, 1)
            g.polygon("fill", 0, -h, r * 0.90, -h * 0.20, r * 0.70, h, -r * 0.70, h, -r * 0.90, -h * 0.20)
            g.setLineWidth(1.0)
            g.setColor(0.25, 0.13, 0.40, 0.9)
            g.polygon("line", 0, -h, r * 0.90, -h * 0.20, r * 0.70, h, -r * 0.70, h, -r * 0.90, -h * 0.20)

            -- Swept Flank Wing-Blades L & R (strictly convex quads)
            Bosses.drawNovaPlate(g,
                { -r * 0.42, -h * 0.65, -wingW, h * 0.18, -wingW * 0.78, h * 0.95, -r * 0.38, h * 0.45 },
                { 0.18, 0.08, 0.32 }, glowCol, rimCol, 0.85)
            Bosses.drawNovaPlate(g,
                { r * 0.42, -h * 0.65, r * 0.38, h * 0.45, wingW * 0.78, h * 0.95, wingW, h * 0.18 },
                { 0.23, 0.11, 0.40 }, glowCol, rimCol, 0.85)

            -- Raised Dorsal Arrow-Chevron Carapace Plate
            Bosses.drawNovaPlate(g,
                { 0, -h * 1.04, r * 0.62, -h * 0.10, r * 0.46, h * 0.86, -r * 0.46, h * 0.86, -r * 0.62, -h * 0.10 },
                nodeActive and { 0.29, 0.18, 0.52 } or { 0.39, 0.22, 0.68 }, glowCol, { 0.96, 0.90, 1.0 }, 0.92)

            -- Crescent Twin-Prong Tail blades on terminal vertebra
            if i == SEGMENT_COUNT then
                Bosses.drawNovaPlate(g, { -10, h * 0.60, -24, h * 2.10, -6, h * 1.45 },
                    { 0.35, 0.19, 0.60 }, { 0.78, 0.30, 1.0 }, { 0.94, 0.86, 1.0 }, 0.9)
                Bosses.drawNovaPlate(g, { 10, h * 0.60, 6, h * 1.45, 24, h * 2.10 },
                    { 0.43, 0.24, 0.72 }, { 0.78, 0.30, 1.0 }, { 0.94, 0.86, 1.0 }, 0.9)
            end

            if nodeActive then
                Bosses.drawPolygonCore(g, 0, 0, r * 0.48 * pulse, 4, { 0.24, 0.93, 1.0 }, { 0.37, 0.96, 1.0 }, t * 1.1 + math.pi / 4)
                if seg.nodeHp and seg.nodeMaxHp and seg.nodeHp < seg.nodeMaxHp then
                    local frac = clamp(seg.nodeHp / seg.nodeMaxHp, 0, 1)
                    g.setLineWidth(2.4)
                    g.setColor(0.38, 0.97, 1.0, 0.96)
                    g.arc("line", "open", 0, 0, r + 6, -math.pi * 0.5, -math.pi * 0.5 + tau * frac)
                end
            elseif seg.isNode and seg.nodeBroken then
                Bosses.drawBreachCrater(g, r * 0.58, { 0.78, 0.30, 1.0 })
            else
                -- Luminous cyan slit spine vent
                g.setColor(0.24, 0.93, 1.0, 0.68 * pulse)
                g.polygon("fill", 0, -r * 0.36, r * 0.18, 0, 0, r * 0.36, -r * 0.18, 0)
            end
            g.pop()
        end
    end

    -- 3. Apex Twin-Jawed Dragon-Serpent Head
    if not self.hiddenInRift then
        g.push()
        g.translate(self.x, self.y)
        g.rotate(self.angle)

        local mawCharging = self.state == "maw_charge"
        g.setBlendMode("add")
        g.setColor(0.78, 0.30, 1.0, (mawCharging and 0.30 or 0.18) * pulse)
        g.circle("fill", 0, 0, 58)
        g.setBlendMode("alpha")

        -- Dark cranial underframe
        g.setColor(0.075, 0.031, 0.125, 1)
        g.polygon("fill", 0, -40, 28, -8, 22, 28, -22, 28, -28, -8)
        g.setLineWidth(1.2)
        g.setColor(0.28, 0.13, 0.46, 0.9)
        g.polygon("line", 0, -40, 28, -8, 22, 28, -22, 28, -28, -8)

        -- Twin Razor Mandibles + Outer Swept Fang Horns (all convex)
        Bosses.drawNovaPlate(g, { -14, -50, -6, -16, -20, 8, -32, -24 }, { 0.24, 0.10, 0.42 }, { 0.78, 0.30, 1.0 }, { 0.91, 0.79, 1.0 }, 1.0)
        Bosses.drawNovaPlate(g, { 14, -50, 32, -24, 20, 8, 6, -16 }, { 0.31, 0.13, 0.51 }, { 0.78, 0.30, 1.0 }, { 0.95, 0.86, 1.0 }, 1.0)
        Bosses.drawNovaPlate(g, { -24, -10, -48, -44, -34, 24, -14, 18 }, { 0.17, 0.07, 0.30 }, { 0.62, 0.30, 1.0 }, { 0.84, 0.69, 1.0 }, 0.9)
        Bosses.drawNovaPlate(g, { 24, -10, 14, 18, 34, 24, 48, -44 }, { 0.22, 0.09, 0.39 }, { 0.69, 0.36, 1.0 }, { 0.90, 0.79, 1.0 }, 0.9)

        -- Energy conduits + 3 Floating Pastel-Lavender Dorsal Crown Plates
        Bosses.drawConduit(g, -10, 18, -12, -26, { 0.24, 0.93, 1.0 }, { 1, 1, 1 }, 2.0)
        Bosses.drawConduit(g, 10, 18, 12, -26, { 0.24, 0.93, 1.0 }, { 1, 1, 1 }, 2.0)
        Bosses.drawNovaPlate(g, { -24, -6, -8, -22, -6, 20, -20, 24 }, { 0.45, 0.24, 0.77 }, { 0.78, 0.30, 1.0 }, { 0.92, 0.84, 1.0 }, 0.95)
        Bosses.drawNovaPlate(g, { 24, -6, 20, 24, 6, 20, 8, -22 }, { 0.53, 0.30, 0.88 }, { 0.83, 0.43, 1.0 }, { 0.97, 0.92, 1.0 }, 0.95)
        Bosses.drawNovaPlate(g, { 0, -42, 13, -12, 9, 24, -9, 24, -13, -12 }, { 0.66, 0.46, 1.0 }, { 0.88, 0.62, 1.0 }, { 1.0, 1.0, 1.0 }, 1.05)

        -- 4 Electric Cyan Eyes
        g.setColor(0.37, 0.96, 1.0, mawCharging and 1.0 or 0.90 * pulse)
        g.polygon("fill", -15, -14, -7, -24, -8, -7)
        g.polygon("fill", 15, -14, 8, -7, 7, -24)
        g.polygon("fill", -24, 2, -16, -5, -18, 8)
        g.polygon("fill", 24, 2, 18, 8, 16, -5)

        -- Maw Rift Singularity Core + Charge Crosshair Flare
        local mawR = mawCharging and 12.5 or 6.0
        Bosses.drawPolygonCore(g, 0, -28, mawR * pulse, 6, { 0.24, 0.93, 1.0 }, { 0.37, 0.96, 1.0 }, -t * 1.8)
        if mawCharging then
            g.setBlendMode("add")
            g.setLineWidth(1.8)
            g.setColor(1, 1, 1, 0.92)
            g.line(-24, -28, 24, -28)
            g.line(0, -52, 0, -4)
            g.setBlendMode("alpha")
        end
        g.pop()
    end

    g.pop()
end

function Ouroboros:captureReplayState()
    local segSnap = {}
    for i = 1, SEGMENT_COUNT do
        local s = self.segments[i]
        segSnap[i] = {
            x = s.x, y = s.y, angle = s.angle, radius = s.radius,
            riftIndex = s.riftIndex, visible = s.visible,
            isNode = s.isNode, nodeBroken = s.nodeBroken,
            nodeHp = s.nodeHp, nodeMaxHp = s.nodeMaxHp,
        }
    end
    return {
        id = self.id,
        x = self.x,
        y = self.y,
        angle = self.angle,
        headRadius = self.headRadius,
        currentRiftIndex = self.currentRiftIndex,
        hiddenInRift = self.hiddenInRift,
        state = self.state,
        segments = segSnap,
    }
end

function Ouroboros.buildReplayProxy(b0, b1, alpha)
    if not b0 then return nil end
    local t = alpha or 0
    local nextB = b1 or b0
    local sameRift = (b0.currentRiftIndex == nextB.currentRiftIndex)
    local x = sameRift and (b0.x + ((nextB.x or b0.x) - b0.x) * t) or b0.x
    local y = sameRift and (b0.y + ((nextB.y or b0.y) - b0.y) * t) or b0.y
    local angle = sameRift and lerpAngle(b0.angle or 0, nextB.angle or b0.angle or 0, t) or (b0.angle or 0)
    local segments = {}
    for i, s0 in ipairs(b0.segments or {}) do
        local s1 = nextB.segments and nextB.segments[i]
        local interp = s1 and s1.riftIndex == s0.riftIndex and s0.visible and s1.visible
        segments[i] = {
            x = interp and (s0.x + (s1.x - s0.x) * t) or s0.x,
            y = interp and (s0.y + (s1.y - s0.y) * t) or s0.y,
            angle = interp and lerpAngle(s0.angle, s1.angle, t) or s0.angle,
            radius = s0.radius,
            riftIndex = s0.riftIndex,
            visible = s0.visible,
            isNode = s0.isNode,
            nodeBroken = s0.nodeBroken,
            nodeHp = s0.nodeHp,
            nodeMaxHp = s0.nodeMaxHp,
        }
    end
    return setmetatable({
        id = b0.id,
        x = x,
        y = y,
        angle = angle,
        headRadius = b0.headRadius or 38,
        currentRiftIndex = b0.currentRiftIndex or 1,
        hiddenInRift = b0.hiddenInRift == true,
        state = b0.state or "coil",
        segments = segments,
    }, Ouroboros)
end

Bosses.register("ouroboros", Ouroboros)

return Ouroboros
