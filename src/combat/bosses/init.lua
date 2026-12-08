local Arena = require("src.core.arena")
local MathUtil = require("src.core.math_util")
local Ship = require("src.combat.ship")
local Collision = require("src.core.collision")
local Sfx = require("src.audio.sfx")

local Bosses = {}
Bosses.__index = Bosses

local tau = 2 * math.pi

Bosses.ORDER = { "dreadnought", "ouroboros", "citadel" }
Bosses.definitions = {}

function Bosses.register(id, def)
    if not id or type(def) ~= "table" then return def end
    def.id = id
    Bosses.definitions[id] = def
    return def
end

function Bosses.resolveId(idOrIndex)
    if type(idOrIndex) == "number" then
        return Bosses.ORDER[((idOrIndex - 1) % #Bosses.ORDER) + 1]
    end
    if type(idOrIndex) == "string" then
        local num = tonumber(idOrIndex)
        if num then
            return Bosses.ORDER[((num - 1) % #Bosses.ORDER) + 1]
        end
        if Bosses.definitions[idOrIndex] then
            return idOrIndex
        end
    end
    return Bosses.ORDER[1]
end

local function ensureDefinitionsLoaded()
    local modules = {
        dreadnought = "src.combat.bosses.dreadnought",
        ouroboros = "src.combat.bosses.ouroboros",
        citadel = "src.combat.bosses.citadel",
    }
    for id, modPath in pairs(modules) do
        if not Bosses.definitions[id] then
            pcall(require, modPath)
        end
    end
end

local clamp = MathUtil.clamp
local wrappedDelta = MathUtil.wrappedDelta

function Bosses.new(enemies)
    return setmetatable({
        enemies = enemies,
        active = nil,
        kills = 0,
        killsById = {},
        deathTimer = 0,
        deathDuration = 1.35,
        deathEmitAccum = 0,
        deathPos = nil,
        beams = {},
        portals = {},
        contactCooldowns = {},
        hitFlashes = {},
        nearMissTrackers = {},
    }, Bosses)
end

function Bosses:clear()
    self.active = nil
    self.deathTimer = 0
    self.deathEmitAccum = 0
    self.deathPos = nil
    self.beams = {}
    self.portals = {}
    self.contactCooldowns = {}
    self.hitFlashes = {}
    self.nearMissTrackers = {}
end

function Bosses:spawn(idOrIndex, opts)
    ensureDefinitionsLoaded()
    local bossId = Bosses.resolveId(idOrIndex)
    local def = Bosses.definitions[bossId]
    if not def or type(def.new) ~= "function" then
        return nil
    end
    self:clear()
    opts = opts or {}
    local stageNum = opts.stageNumber or (self.enemies and self.enemies.stageNumber) or 3
    local loopIdx = math.max(0, math.floor((stageNum - 1) / (#Bosses.ORDER * 3)))
    local hpScale = opts.hpScale or (1 + 0.25 * loopIdx)
    local boss = def.new(self, {
        stageNumber = stageNum,
        hpScale = hpScale,
        rng = (self.enemies and self.enemies.rng) or math.random,
    })
    self.active = boss
    return boss
end

function Bosses:hasActiveBoss()
    return self.active ~= nil and not self.active.dead
end

function Bosses:isDefeatedAndSettled()
    return self.active == nil and (self.deathTimer or 0) <= 0
end

function Bosses:getPrimaryBoss()
    if self.active and not self.active.dead then
        return self.active
    end
    return nil
end

function Bosses:triggerHitFlash(colliderId, duration)
    if not colliderId then return end
    self.hitFlashes[colliderId] = math.max(self.hitFlashes[colliderId] or 0, duration or 0.09)
end

function Bosses:emitBurst(x, y, maxRadius, color, particleCount, duration)
    local enemies = self.enemies
    if not enemies then return end
    local rng = enemies.rng or math.random
    enemies.deathBursts = enemies.deathBursts or {}
    enemies.deathParticles = enemies.deathParticles or {}
    enemies.deathBursts[#enemies.deathBursts + 1] = {
        x = x,
        y = y,
        maxRadius = maxRadius or 55,
        age = 0,
        duration = duration or 0.36,
        color = color or { 1.0, 0.72, 0.28 },
    }
    local count = particleCount or 18
    for i = 1, count do
        local a = (i / count) * tau + (rng() - 0.5) * 0.4
        local spd = 95 + rng() * 230
        local shape = (i % 3 == 0) and "shard" or "spark"
        local c = color or { 1.0, 0.72, 0.28 }
        enemies.deathParticles[#enemies.deathParticles + 1] = {
            x = x + math.cos(a) * (rng() * 14),
            y = y + math.sin(a) * (rng() * 14),
            vx = math.cos(a) * spd,
            vy = math.sin(a) * spd,
            drag = 2.0 + rng() * 1.4,
            age = 0,
            lifetime = 0.45 + rng() * 0.48,
            size = shape == "shard" and (4.0 + rng() * 3.0) or (2.6 + rng() * 2.4),
            shape = shape,
            angle = rng() * tau,
            spin = (rng() - 0.5) * 14,
            r = c[1],
            g = c[2],
            b = c[3],
        }
    end
end

function Bosses:onBossDefeated(boss)
    if not boss then return end
    boss.dead = true
    self.beams = {}
    self.portals = {}
    self.deathTimer = self.deathDuration
    self.deathEmitAccum = 0
    self.deathPos = {
        x = boss.x or Arena.width * 0.5,
        y = boss.y or Arena.height * 0.5,
        color = boss.accentColor or { 1.0, 0.72, 0.28 },
        radius = boss.deathRadius or 180,
    }
    self.kills = (self.kills or 0) + 1
    if boss.id then
        self.killsById[boss.id] = (self.killsById[boss.id] or 0) + 1
    end
    local enemies = self.enemies
    if enemies then
        if enemies.resetWaveSchedule then
            enemies:resetWaveSchedule()
        end
        if enemies.items then
            for i = #enemies.items, 1, -1 do
                enemies:destroy(i, { suppressTriggers = true })
            end
        end
        if enemies.gladiator then
            local ShipMod = require("src.combat.ship")
            enemies.gladiator:recordDestroy(
                boss.combatPower or 600,
                enemies.playerCombatPower or ShipMod.combatPower,
                self.deathPos.x,
                self.deathPos.y
            )
        end
    end
    self:emitBurst(self.deathPos.x, self.deathPos.y, self.deathPos.radius * 0.85, self.deathPos.color, 34, 0.48)
    Sfx.play("enemy_destroy", 0.55)
end

function Bosses:applyDamage(collider, amount, hitX, hitY)
    local boss = self:getPrimaryBoss()
    if not boss or not collider then return false, false end
    local damaged, killed = boss:applyDamage(collider, amount, hitX, hitY, self)
    if damaged then
        self:triggerHitFlash(collider.id, 0.09)
    end
    if killed and not boss.dead then
        self:onBossDefeated(boss)
    end
    return damaged, killed
end

local EMPTY_COLLIDERS = {}

function Bosses:getActiveColliders()
    local boss = self:getPrimaryBoss()
    if not boss or type(boss.getColliders) ~= "function" then
        return EMPTY_COLLIDERS
    end
    return boss:getColliders() or EMPTY_COLLIDERS
end

local function isCircleVisible(cx, cy, r, left, top, right, bottom)
    local eps = 1e-6
    return cx + r >= left - eps and cx - r <= right + eps and cy + r >= top - eps and cy - r <= bottom + eps
end

function Bosses:findSegmentHit(x1, y1, x2, y2, startFrac, endFrac, left, top, right, bottom, excludeObj)
    local boss = self:getPrimaryBoss()
    if not boss then return nil end
    startFrac, endFrac = startFrac or 0, endFrac or 1
    local eps = 1e-6
    local dx, dy = x2 - x1, y2 - y1
    local near, far = Collision.rectangleInterval(
        x1 - (left - eps), y1 - (top - eps), dx, dy,
        (right - left) + 2 * eps, (bottom - top) + 2 * eps
    )
    local segStart, segEnd = math.max(0, near), math.min(1, far)
    if segStart > segEnd then return nil end

    local cx1, cy1 = x1 + dx * segStart, y1 + dy * segStart
    local span = segEnd - segStart
    local cdx, cdy = dx * span, dy * span
    local fStart = startFrac + (endFrac - startFrac) * segStart
    local fEnd = startFrac + (endFrac - startFrac) * segEnd

    local nearest, hitCol = math.huge, nil
    local colliders = self:getActiveColliders()
    for i = 1, #colliders do
        local c = colliders[i]
        if c.hittable ~= false and c ~= excludeObj then
            local px0, py0 = c.prevX or c.x, c.prevY or c.y
            local startX = px0 + (c.x - px0) * fStart
            local startY = py0 + (c.y - py0) * fStart
            local endX = px0 + (c.x - px0) * fEnd
            local endY = py0 + (c.y - py0) * fEnd
            if isCircleVisible(c.x, c.y, c.radius or 20, left, top, right, bottom) then
                local rx, ry = cx1 - startX, cy1 - startY
                local vx, vy = cdx - (endX - startX), cdy - (endY - startY)
                local localT = Collision.circleEntry(rx, ry, vx, vy, (c.radius or 20) + 2)
                if localT then
                    local t = segStart + span * localT
                    if t < nearest then
                        local hx, hy = x1 + dx * t, y1 + dy * t
                        if hx >= left - eps and hx <= right + eps and hy >= top - eps and hy <= bottom + eps then
                            nearest, hitCol = t, c
                        end
                    end
                end
            end
        end
    end
    if hitCol then
        return x1 + dx * nearest, y1 + dy * nearest, nearest, hitCol
    end
    return nil
end

function Bosses:hitArea(x, y, radius, frac, left, top, right, bottom, damage)
    local boss = self:getPrimaryBoss()
    if not boss then return false end
    local f = frac or 1
    local colliders = self:getActiveColliders()
    local partHits = {}
    local bestShared = nil
    local bestSharedScore = -math.huge

    for i = 1, #colliders do
        local c = colliders[i]
        if c.hittable ~= false then
            local px0, py0 = c.prevX or c.x, c.prevY or c.y
            local cx = px0 + (c.x - px0) * f
            local cy = py0 + (c.y - py0) * f
            if isCircleVisible(cx, cy, c.radius or 20, left, top, right, bottom) then
                local rSum = radius + (c.radius or 20)
                if (cx - x) ^ 2 + (cy - y) ^ 2 <= rSum * rSum then
                    if c.part and not c.part.destroyed then
                        partHits[#partHits + 1] = { c = c, cx = cx, cy = cy }
                    else
                        local mult = c.damageMult or 1
                        if mult > bestSharedScore then
                            bestSharedScore = mult
                            bestShared = { c = c, cx = cx, cy = cy }
                        end
                    end
                end
            end
        end
    end

    local hitAny = false
    for _, entry in ipairs(partHits) do
        local dmgOk = self:applyDamage(entry.c, damage, entry.cx, entry.cy)
        if dmgOk then hitAny = true end
        if boss.dead then return true end
    end
    if bestShared and not boss.dead then
        local dmgOk = self:applyDamage(bestShared.c, damage, bestShared.cx, bestShared.cy)
        if dmgOk then hitAny = true end
    end
    return hitAny
end

function Bosses:collectTargets(out, left, top, right, bottom, excludeObj)
    local boss = self:getPrimaryBoss()
    if not boss then return end
    local colliders = self:getActiveColliders()
    for i = 1, #colliders do
        local c = colliders[i]
        if c.hittable ~= false and c ~= excludeObj
            and isCircleVisible(c.x, c.y, c.radius or 20, left, top, right, bottom) then
            out[#out + 1] = c
        end
    end
end

local function updateDeathSequence(self, dt)
    if (self.deathTimer or 0) <= 0 then return end
    self.deathTimer = math.max(0, self.deathTimer - dt)
    self.deathEmitAccum = (self.deathEmitAccum or 0) + dt
    local pos = self.deathPos
    local rng = (self.enemies and self.enemies.rng) or math.random
    if pos then
        while self.deathEmitAccum >= 0.16 and self.deathTimer > 0 do
            self.deathEmitAccum = self.deathEmitAccum - 0.16
            local ang = rng() * tau
            local dist = rng() * (pos.radius or 160) * 0.65
            local bx = pos.x + math.cos(ang) * dist
            local by = pos.y + math.sin(ang) * dist
            self:emitBurst(bx, by, 45 + rng() * 55, pos.color, 14, 0.34)
            Sfx.play("enemy_destroy", 0.65 + rng() * 0.25)
        end
    end
    if self.deathTimer <= 0 then
        if pos then
            self:emitBurst(pos.x, pos.y, (pos.radius or 180) * 1.35, { 1.0, 0.92, 0.78 }, 42, 0.56)
            Sfx.play("enemy_destroy", 0.45)
        end
        self.active = nil
        self.deathPos = nil
    end
end

local function addShipPush(ship, dvx, dvy, maxSpeed)
    local vx = (ship.pushVx or 0) + dvx
    local vy = (ship.pushVy or 0) + dvy
    local cap = maxSpeed or Ship.maxPushSpeed or 260
    local lenSq = vx * vx + vy * vy
    if cap > 0 and lenSq > cap * cap then
        local s = cap / math.sqrt(lenSq)
        vx, vy = vx * s, vy * s
    end
    ship:setExternalPush(vx, vy)
end

local function resolveShipCollisionsAndGraze(self, dt, ship)
    if not ship or ship:isDestroyed() then return end
    local gladiator = self.enemies and self.enemies.gladiator
    local colliders = self:getActiveColliders()
    local shipRadius = ship:hitRadius()
    local invShip = 1 / (ship.mass or Ship.mass)
    local svx = (ship.vx or 0) + (ship.wrapVx or 0) + (ship.pushVx or 0) + (ship.knockVx or 0)
    local svy = (ship.vy or 0) + (ship.wrapVy or 0) + (ship.pushVy or 0) + (ship.knockVy or 0)

    for i = 1, #colliders do
        local c = colliders[i]
        if c.tangible ~= false then
            local er = c.radius or 24
            local minDist = shipRadius + er
            local dx = wrappedDelta(ship.x - c.x, Arena.width)
            local dy = wrappedDelta(ship.y - c.y, Arena.height)
            local distSq = dx * dx + dy * dy
            local collided = distSq < minDist * minDist

            if collided then
                local dist = math.sqrt(distSq)
                local nx, ny
                if dist > 1e-6 then
                    nx, ny = dx / dist, dy / dist
                else
                    nx, ny = 0, 1
                end
                local overlap = minDist - dist
                local invEnemy = 1 / math.max(1, c.mass or 30)
                local shareShip = invShip / (invShip + invEnemy)
                ship:displaceWrapped(nx * overlap * shareShip, ny * overlap * shareShip, Arena.width, Arena.height)

                local evx, evy = c.vx or 0, c.vy or 0
                local relVn = (svx - evx) * nx + (svy - evy) * ny
                local targetSep = math.min(260, 125 + math.max(0, -relVn) * 0.35)
                if relVn < targetSep then
                    addShipPush(ship, nx * (targetSep - relVn), ny * (targetSep - relVn), 260)
                end

                local cd = self.contactCooldowns[c.id] or 0
                if c.allowContact ~= false and not ship:hasShield() and not ship:isInvulnerable() and cd <= 0 then
                    local relSpeed = math.max(0, -relVn)
                    local dmg = math.min(240, math.max(95, math.floor(95 + relSpeed * 0.35)))
                    ship:takeDamage(dmg, nx, ny, 1.1)
                    if gladiator then gladiator:syncPlayerDamage(ship) end
                    self.contactCooldowns[c.id] = 0.45
                end
            end

            if gladiator and c.trackNearMiss ~= false and not ship:isInvulnerable() then
                local dist = math.sqrt(distSq)
                local tracker = self.nearMissTrackers[c.id]
                if not tracker then
                    tracker = {}
                    self.nearMissTrackers[c.id] = tracker
                end
                local evx, evy = c.vx or 0, c.vy or 0
                local relSpeed = math.sqrt((svx - evx) ^ 2 + (svy - evy) ^ 2)
                local gx = c.x + (dx * 0.5)
                local gy = c.y + (dy * 0.5)
                gladiator:trackNearMiss(tracker, dist, dist, shipRadius + er, relSpeed, "aerobatics", collided, gx, gy)
            end
        end
    end
end

local function updateBeams(self, dt, ship, companions)
    local gladiator = self.enemies and self.enemies.gladiator
    local shipAlive = ship and not ship:isDestroyed()
    local hitRadius = shipAlive and ship:hitRadius() or 23

    for i = #self.beams, 1, -1 do
        local beam = self.beams[i]
        beam.hitCooldown = math.max(0, (beam.hitCooldown or 0) - dt)
        if beam.ttl then
            beam.ttl = beam.ttl - dt
            if beam.ttl <= 0 then
                table.remove(self.beams, i)
                beam = nil
            end
        end
        if beam and beam.state == "active" and companions and companions.getDamageableTargets then
            local compTargets = companions:getDamageableTargets()
            if compTargets and #compTargets > 0 then
                local vx, vy = beam.x2 - beam.x1, beam.y2 - beam.y1
                local beamRadius = (beam.width or 16) * 0.45
                for ci = 1, #compTargets do
                    local tgt = compTargets[ci]
                    local cid = tgt.entity and tgt.entity.id
                    if cid and (companions.beamHitCooldowns[cid] or 0) <= 0 then
                        local dist = Collision.closestDistance(beam.x1 - tgt.x, beam.y1 - tgt.y, vx, vy)
                        if dist <= (tgt.radius or 10) + beamRadius then
                            companions:damageTarget(tgt.entity, beam.damage or 140)
                            companions.beamHitCooldowns[cid] = 0.35
                        end
                    end
                end
            end
        end
        if beam and beam.state == "active" and shipAlive and not ship:isInvulnerable() then
            local vx, vy = beam.x2 - beam.x1, beam.y2 - beam.y1
            local rx, ry = beam.x1 - ship.x, beam.y1 - ship.y
            local dist, t = Collision.closestDistance(rx, ry, vx, vy)
            local beamRadius = (beam.width or 16) * 0.45
            local totalRadius = hitRadius + beamRadius
            if dist <= totalRadius then
                if (beam.hitCooldown or 0) <= 0 then
                    local px, py = beam.x1 + vx * t, beam.y1 + vy * t
                    local kx, ky = ship.x - px, ship.y - py
                    if kx * kx + ky * ky < 1e-4 then
                        local bLen = math.sqrt(vx * vx + vy * vy)
                        if bLen > 1e-4 then
                            kx, ky = -vy / bLen, vx / bLen
                        else
                            kx, ky = 0, 1
                        end
                    end
                    ship:takeDamage(beam.damage or 140, kx, ky)
                    if gladiator then gladiator:syncPlayerDamage(ship) end
                    beam.hitCooldown = 0.35
                end
            elseif gladiator then
                local clearance = dist - totalRadius
                if clearance > 0 and clearance <= gladiator.missileMargin then
                    local px, py = beam.x1 + vx * t, beam.y1 + vy * t
                    local relSpeed = math.max(320, (ship.speed and ship:speed() or 0) + 180)
                    gladiator:observeMissileThreat(clearance, relSpeed, (ship.x + px) * 0.5, (ship.y + py) * 0.5, "LASER GRAZE")
                end
            end
        end
    end
end

function Bosses:applyEmpArea(x, y, radius, frac, left, top, right, bottom, duration)
    if not duration or duration <= 0 then return false end
    local boss = self:getPrimaryBoss()
    if not boss or boss.phase == "enter" then return false end
    local f = frac or 1
    local colliders = self:getActiveColliders()
    for i = 1, #colliders do
        local c = colliders[i]
        if c.hittable ~= false then
            local px0, py0 = c.prevX or c.x, c.prevY or c.y
            local cx = px0 + (c.x - px0) * f
            local cy = py0 + (c.y - py0) * f
            if isCircleVisible(cx, cy, c.radius or 20, left, top, right, bottom) then
                local rSum = radius + (c.radius or 20)
                if (cx - x) ^ 2 + (cy - y) ^ 2 <= rSum * rSum then
                    boss.empTimer = math.max(boss.empTimer or 0, duration)
                    return true
                end
            end
        end
    end
    return false
end

function Bosses:update(dt, ship, camera, width, height, companions)
    if not dt or dt <= 0 then return end
    for id, cd in pairs(self.contactCooldowns) do
        local nxt = cd - dt
        self.contactCooldowns[id] = nxt > 0 and nxt or nil
    end
    for id, fl in pairs(self.hitFlashes) do
        local nxt = fl - dt
        self.hitFlashes[id] = nxt > 0 and nxt or nil
    end

    if (self.deathTimer or 0) > 0 then
        updateDeathSequence(self, dt)
        return
    end

    local boss = self:getPrimaryBoss()
    if not boss then return end
    if (boss.empTimer or 0) > 0 then
        boss.empTimer = math.max(0, boss.empTimer - dt)
    else
        local target = (companions and companions.getAggroTarget and companions:getAggroTarget(ship, boss.x or Arena.width * 0.5, boss.y or Arena.height * 0.5)) or ship
        if type(boss.update) == "function" then
            boss:update(dt, target, self, camera, width, height)
        end
    end
    resolveShipCollisionsAndGraze(self, dt, ship)
    updateBeams(self, dt, ship, companions)
end

-- Shared Nova Drift rendering primitives used 1:1 across all boss modules
function Bosses.drawNovaPlate(g, verts, fillCol, glowCol, rimCol, bloomAlpha)
    local ba = bloomAlpha or 1.0
    g.setBlendMode("add")
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.10 * ba)
    g.setLineWidth(7.0)
    g.polygon("line", verts)
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.20 * ba)
    g.setLineWidth(3.4)
    g.polygon("line", verts)
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.36 * ba)
    g.setLineWidth(1.6)
    g.polygon("line", verts)

    g.setBlendMode("alpha")
    g.setColor(fillCol[1], fillCol[2], fillCol[3], fillCol[4] or 1.0)
    g.polygon("fill", verts)
    g.setLineWidth(1.0)
    g.setColor(rimCol[1], rimCol[2], rimCol[3], rimCol[4] or 0.92)
    g.polygon("line", verts)
end

function Bosses.drawConduit(g, x1, y1, x2, y2, glowCol, coreCol, width)
    local w = width or 3.0
    local cc = coreCol or { 1.0, 0.96, 0.90 }
    g.setBlendMode("add")
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.24)
    g.setLineWidth(w * 2.4)
    g.line(x1, y1, x2, y2)
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.72)
    g.setLineWidth(w * 1.15)
    g.line(x1, y1, x2, y2)
    g.setColor(cc[1], cc[2], cc[3], 0.94)
    g.setLineWidth(math.max(0.9, w * 0.42))
    g.line(x1, y1, x2, y2)
    g.setBlendMode("alpha")
end

function Bosses.drawPolygonCore(g, cx, cy, r, sides, glowCol, rimCol, angle)
    local ang = angle or 0
    local outerVerts = {}
    local hotVerts = {}
    for i = 0, sides - 1 do
        local a = ang + (i / sides) * tau
        outerVerts[#outerVerts + 1] = cx + math.cos(a) * r
        outerVerts[#outerVerts + 1] = cy + math.sin(a) * r
        hotVerts[#hotVerts + 1] = cx + math.cos(a + 0.2) * (r * 0.44)
        hotVerts[#hotVerts + 1] = cy + math.sin(a + 0.2) * (r * 0.44)
    end
    g.setBlendMode("add")
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.16)
    g.circle("fill", cx, cy, r * 1.75)
    g.setColor(glowCol[1], glowCol[2], glowCol[3], 0.30)
    g.circle("fill", cx, cy, r * 1.18)
    g.setColor(rimCol[1], rimCol[2], rimCol[3], 0.24)
    g.polygon("fill", outerVerts)
    g.setBlendMode("alpha")
    g.setLineWidth(1.5)
    g.setColor(rimCol[1], rimCol[2], rimCol[3], 0.95)
    g.polygon("line", outerVerts)
    g.setColor(1, 1, 1, 0.97)
    g.polygon("fill", hotVerts)
end

function Bosses.drawBreachCrater(g, r, sparkCol)
    -- Convex dark crater pit + individual convex jagged edge shards + electrical short arcs
    local pitVerts = {}
    local rimVerts = {}
    for i = 0, 11 do
        local a = (i / 12) * tau
        local pr = r * 0.64
        local sr = r * (i % 2 == 0 and 0.92 or 0.60)
        pitVerts[#pitVerts + 1] = math.cos(a) * pr
        pitVerts[#pitVerts + 1] = math.sin(a) * pr
        rimVerts[#rimVerts + 1] = math.cos(a) * sr
        rimVerts[#rimVerts + 1] = math.sin(a) * sr
    end
    g.setColor(0.03, 0.02, 0.03, 0.96)
    g.polygon("fill", pitVerts)
    g.setLineWidth(1.6)
    g.setColor(0.35, 0.14, 0.11, 0.90)
    g.polygon("line", rimVerts)
    g.setBlendMode("add")
    g.setLineWidth(1.5)
    g.setColor(sparkCol[1], sparkCol[2], sparkCol[3], 0.90)
    g.line(-r * 0.50, -r * 0.20, -3, 2, 6, -7, r * 0.52, r * 0.35)
    g.setLineWidth(1.0)
    g.setColor(1.0, 0.94, 0.82, 0.78)
    g.line(-r * 0.32, r * 0.44, 2, -2, r * 0.42, -r * 0.36)
    g.setBlendMode("alpha")
end

function Bosses.drawPortals(g, portals, time)
    if not portals or #portals == 0 then return end
    local t = time or 0
    g.push("all")
    for _, p in ipairs(portals) do
        local r = p.radius or 46
        local col = p.color or { 0.78, 0.30, 1.0 }
        local coreCol = p.coreColor or { 0.24, 0.93, 1.0 }
        local open = clamp(p.open or 1, 0, 1)
        local drawR = r * open
        local rot = t * (p.spin or 3.0)
        if drawR > 2 then
            g.setBlendMode("add")
            g.setColor(col[1], col[2], col[3], 0.14 * open)
            g.circle("fill", p.x, p.y, drawR * 1.50)

            -- Dark rift event horizon core
            g.setBlendMode("alpha")
            g.setColor(0.04, 0.02, 0.08, 0.92 * open)
            g.circle("fill", p.x, p.y, drawR * 0.78)
            g.setLineWidth(1.2)
            g.setColor(coreCol[1], coreCol[2], coreCol[3], 0.65 * open)
            g.circle("line", p.x, p.y, drawR * 0.78)

            -- 8 radial fracture spikes (all convex triangles)
            g.setBlendMode("add")
            for i = 0, 7 do
                local a = rot * 0.45 + (i / 8) * tau
                local c, s = math.cos(a), math.sin(a)
                local tx, ty = -s, c
                local sc = (i % 2 == 0) and col or coreCol
                g.setColor(sc[1], sc[2], sc[3], 0.68 * open)
                g.polygon("fill",
                    p.x + c * (drawR * 0.52) - tx * 3, p.y + s * (drawR * 0.52) - ty * 3,
                    p.x + c * (drawR * 1.28),          p.y + s * (drawR * 1.28),
                    p.x + c * (drawR * 0.52) + tx * 3, p.y + s * (drawR * 0.52) + ty * 3
                )
            end

            -- Outer segmented arcs + bloom
            for s = 0, 2 do
                local a0 = rot + s * (tau / 3)
                g.setLineWidth(6.5)
                g.setColor(col[1], col[2], col[3], 0.20 * open)
                g.arc("line", "open", p.x, p.y, drawR, a0, a0 + tau / 4.4)
                g.setLineWidth(2.8)
                g.setColor(col[1], col[2], col[3], 0.90 * open)
                g.arc("line", "open", p.x, p.y, drawR, a0, a0 + tau / 4.4)
            end
            -- Counter-rotating inner cyan arcs
            for s = 0, 3 do
                local a0 = -rot * 1.4 + s * (tau / 4)
                g.setLineWidth(1.9)
                g.setColor(coreCol[1], coreCol[2], coreCol[3], 0.94 * open)
                g.arc("line", "open", p.x, p.y, drawR * 0.64, a0, a0 + tau / 6.2)
            end

            g.setBlendMode("alpha")
            g.setColor(1, 0.98, 1, 0.94 * open)
            g.circle("fill", p.x, p.y, math.max(2, drawR * 0.18))
        end
    end
    g.pop()
end

function Bosses.drawBeams(g, beams, time)
    if not beams or #beams == 0 then return end
    local t = time or 0
    g.push("all")
    for _, b in ipairs(beams) do
        local col = b.color or { 1.0, 0.72, 0.24 }
        local w = b.width or 18
        if b.state == "telegraph" then
            local p = clamp(b.progress or 0, 0, 1)
            local pulse = 0.55 + 0.45 * math.sin(t * 28)
            g.setBlendMode("add")
            g.setLineWidth(math.max(2, w * (0.18 + 0.30 * p)))
            g.setColor(col[1], col[2], col[3], (0.20 + 0.42 * p) * pulse)
            g.line(b.x1, b.y1, b.x2, b.y2)
            g.setBlendMode("alpha")
            g.setLineWidth(1.2)
            g.setColor(1, 0.95, 0.86, (0.45 + 0.45 * p) * pulse)
            g.line(b.x1, b.y1, b.x2, b.y2)
        elseif b.state == "active" then
            local flicker = 0.88 + 0.12 * math.sin(t * 52)
            g.setBlendMode("add")
            g.setLineWidth(w * 2.0 * flicker)
            g.setColor(col[1], col[2], col[3], 0.22)
            g.line(b.x1, b.y1, b.x2, b.y2)
            g.setLineWidth(w * 1.15 * flicker)
            g.setColor(col[1], col[2], col[3], 0.65)
            g.line(b.x1, b.y1, b.x2, b.y2)
            g.setColor(col[1], col[2], col[3], 0.35)
            g.circle("fill", b.x1, b.y1, w * 0.95 * flicker)
            g.setBlendMode("alpha")
            g.setLineWidth(math.max(3, w * 0.42))
            g.setColor(1, 0.98, 0.92, 0.96)
            g.line(b.x1, b.y1, b.x2, b.y2)
            g.setColor(1, 1, 1, 0.95)
            g.circle("fill", b.x1, b.y1, math.max(3, w * 0.38))
        end
    end
    g.pop()
end

function Bosses:draw(time)
    local g = love.graphics
    Bosses.drawPortals(g, self.portals, time)
    local boss = self:getPrimaryBoss()
    if boss then
        if type(boss.draw) == "function" then
            boss:draw(time, self)
        end
        local colliders = self:getActiveColliders()
        for i = 1, #colliders do
            local c = colliders[i]
            local fl = self.hitFlashes[c.id]
            if fl and fl > 0 then
                local alpha = math.min(1, fl / 0.09)
                g.push("all")
                g.setBlendMode("add")
                g.setColor(1, 0.96, 0.88, 0.30 * alpha)
                g.circle("fill", c.x, c.y, (c.radius or 24) * 0.95)
                g.setLineWidth(2.0)
                g.setColor(1, 1, 1, 0.78 * alpha)
                g.circle("line", c.x, c.y, (c.radius or 24) * 1.08)
                g.pop()
            end
        end
    end
    Bosses.drawBeams(g, self.beams, time)
end

local function clonePortals(list)
    local out = {}
    for i = 1, #(list or {}) do
        local p = list[i]
        out[i] = {
            x = p.x or 0, y = p.y or 0, radius = p.radius or 46,
            open = p.open or 1, spin = p.spin or 3.0,
            color = p.color, coreColor = p.coreColor,
        }
    end
    return out
end

local function cloneBeams(list)
    local out = {}
    for i = 1, #(list or {}) do
        local b = list[i]
        out[i] = {
            x1 = b.x1 or 0, y1 = b.y1 or 0, x2 = b.x2 or 0, y2 = b.y2 or 0,
            width = b.width or 18, state = b.state, progress = b.progress or 0,
            color = b.color,
        }
    end
    return out
end

function Bosses:captureReplayState(caps)
    local boss = self:getPrimaryBoss()
    if not boss then return nil end
    local bossSnap = boss.captureReplayState and boss:captureReplayState(caps) or {
        id = boss.id,
        x = boss.x or 0,
        y = boss.y or 0,
        angle = boss.angle or 0,
    }
    return {
        boss = bossSnap,
        portals = clonePortals(self.portals),
        beams = cloneBeams(self.beams),
    }
end

function Bosses.buildReplayProxy(s0, s1, alpha, dt)
    if not s0 or not s0.boss then return nil end
    ensureDefinitionsLoaded()
    local b0 = s0.boss
    local b1 = s1 and s1.boss or nil
    local def = b0.id and Bosses.definitions[b0.id] or nil
    local bossProxy = nil
    if def and type(def.buildReplayProxy) == "function" then
        bossProxy = def.buildReplayProxy(b0, b1, alpha, dt)
    end
    local proxy = setmetatable({
        active = bossProxy,
        portals = s0.portals or {},
        beams = s0.beams or {},
        hitFlashes = {},
        deathTimer = 0,
    }, Bosses)
    return proxy
end

return Bosses
