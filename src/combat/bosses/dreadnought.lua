local Arena = require("src.core.arena")
local Ship = require("src.combat.ship")
local Sfx = require("src.audio.sfx")
local Bosses = require("src.combat.bosses")

local Dreadnought = {}
Dreadnought.__index = Dreadnought

local tau = 2 * math.pi

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

local function shortestAngleDiff(from, to)
    return (to - from + math.pi) % tau - math.pi
end

local function localToWorld(x, y, angle, lx, ly)
    local c, s = math.cos(angle), math.sin(angle)
    return x + lx * c - ly * s, y + lx * s + ly * c
end

local PART_SPECS = {
    {
        id = "port_rail",
        label = "좌현 레일포",
        lx = -112, ly = -28, radius = 32, baseHp = 2200,
        cooldown = 3.8, initialDelay = 1.6,
    },
    {
        id = "starboard_mortar",
        label = "우현 공성포",
        lx = 112, ly = -28, radius = 32, baseHp = 2200,
        cooldown = 4.6, initialDelay = 2.4,
    },
    {
        id = "dorsal_hangar",
        label = "상부 격납고",
        lx = 0, ly = 78, radius = 34, baseHp = 2000,
        cooldown = 8.5, initialDelay = 3.2,
    },
    {
        id = "ventral_aegis",
        label = "전방 방벽기",
        lx = 0, ly = -82, radius = 30, baseHp = 2000,
        cooldown = 4.4, initialDelay = 2.0,
    },
}

-- Strictly convex polygon hull plates (local coords: nose points -Y, span ~420L x 340W)
local HULL_PLATES = {
    -- Outer crimson-bronze wing plates
    { color = { 0.42, 0.14, 0.16 }, verts = { -56, -92, -166, 12, -152, 74, -56, 62 } },
    { color = { 0.42, 0.14, 0.16 }, verts = { 56, -92, 56, 62, 152, 74, 166, 12 } },
    -- Mid armored sponsons
    { color = { 0.62, 0.22, 0.20 }, verts = { -46, -124, -126, -24, -118, 46, -46, 86 } },
    { color = { 0.62, 0.22, 0.20 }, verts = { 46, -124, 46, 86, 118, 46, 126, -24 } },
    -- Aft engine nacelles
    { color = { 0.36, 0.12, 0.15 }, verts = { -58, 62, -102, 108, -72, 178, -28, 164 } },
    { color = { 0.36, 0.12, 0.15 }, verts = { 58, 62, 28, 164, 72, 178, 102, 108 } },
    -- Central citadel keel (split into 3 convex sections: prow, core deck, stern)
    { color = { 0.88, 0.56, 0.34 }, verts = { 0, -210, 44, -128, 48, -42, -48, -42, -44, -128 } },
    { color = { 0.94, 0.72, 0.44 }, verts = { -48, -42, 48, -42, 56, 76, -56, 76 } },
    { color = { 0.74, 0.38, 0.24 }, verts = { -56, 76, 56, 76, 38, 176, -38, 176 } },
}

local HULL_OUTLINES = {
    { 0, -210, 44, -128, 166, 12, 152, 74, 102, 108, 72, 178, 38, 176, -38, 176, -72, 178, -102, 108, -152, 74, -166, 12, -44, -128 },
    { -48, -42, 48, -42, 56, 76, -56, 76 },
}

function Dreadnought.new(bosses, opts)
    opts = opts or {}
    local hpScale = opts.hpScale or 1.0
    local startX = Arena.width * 0.5
    local startY = -210
    local parts = {}
    local partsById = {}
    for _, spec in ipairs(PART_SPECS) do
        local px, py = localToWorld(startX, startY, math.pi, spec.lx, spec.ly)
        local p = {
            id = spec.id,
            label = spec.label,
            lx = spec.lx,
            ly = spec.ly,
            x = px,
            y = py,
            prevX = px,
            prevY = py,
            radius = spec.radius,
            hp = math.floor(spec.baseHp * hpScale + 0.5),
            maxHp = math.floor(spec.baseHp * hpScale + 0.5),
            destroyed = false,
            state = "idle",
            timer = spec.initialDelay,
            cooldown = spec.cooldown,
            telegraph = 0,
            aimAngle = math.pi * 0.5,
            burstLeft = 0,
            burstDelay = 0,
            smokeAccum = 0,
        }
        parts[#parts + 1] = p
        partsById[p.id] = p
    end

    local coreMaxHp = math.floor(8000 * hpScale + 0.5)
    local self = setmetatable({
        id = "dreadnought",
        name = "AURELIA DREADNOUGHT",
        subtitle = "아우렐리아 드레드노트 · 모듈식 중장갑 기함",
        accentColor = { 1.0, 0.58, 0.24 },
        combatPower = 600,
        deathRadius = 210,
        x = startX,
        y = startY,
        prevX = startX,
        prevY = startY,
        vx = 0,
        vy = 0,
        angle = math.pi,
        prevAngle = math.pi,
        coreRadius = 52,
        mass = 50,
        coreHp = coreMaxHp,
        coreMaxHp = coreMaxHp,
        parts = parts,
        partsById = partsById,
        destroyedParts = 0,
        phase = "enter",
        enterTime = 0,
        enterDuration = 2.0,
        patrolTime = 0,
        spinalState = "idle",
        spinalTimer = 4.5,
        spinalSweepDir = 1,
        spinalBeamId = "dreadnought_spinal",
        colliders = {},
        rng = opts.rng or math.random,
    }, Dreadnought)
    self:refreshColliders(true)
    return self
end

function Dreadnought:isAegisAlive()
    local aegis = self.partsById.ventral_aegis
    return aegis ~= nil and not aegis.destroyed
end

function Dreadnought:isOverdrive()
    return self.destroyedParts >= 4 or (self.coreHp / math.max(1, self.coreMaxHp)) <= 0.35
end

function Dreadnought:isPhase2()
    return self.destroyedParts >= 2 or (self.coreHp / math.max(1, self.coreMaxHp)) <= 0.55
end

function Dreadnought:coreDamageMult()
    if self:isAegisAlive() then
        return 0.30
    end
    if self.destroyedParts >= 4 then
        return 1.15
    end
    return 1.0
end

function Dreadnought:refreshColliders(resetPrev)
    local list = {}
    local coreMult = self:coreDamageMult()
    local isIntangible = self.y < -150

    local function pushCollider(id, lx, ly, radius, opts)
        local wx, wy = localToWorld(self.x, self.y, self.angle, lx, ly)
        local px, py = wx, wy
        if not resetPrev then
            px, py = localToWorld(self.prevX, self.prevY, self.prevAngle, lx, ly)
        end
        list[#list + 1] = {
            id = id,
            x = wx,
            y = wy,
            prevX = px,
            prevY = py,
            vx = self.vx,
            vy = self.vy,
            radius = radius,
            mass = self.mass,
            tangible = not isIntangible,
            hittable = not isIntangible,
            damageMult = opts.damageMult or 1,
            allowContact = opts.allowContact ~= false,
            trackNearMiss = opts.trackNearMiss ~= false,
            part = opts.part,
            isCore = opts.isCore == true,
            label = opts.label,
        }
    end

    pushCollider("dreadnought_core", 0, 0, self.coreRadius, {
        damageMult = coreMult, isCore = true, label = "중앙 코어",
    })
    pushCollider("dreadnought_prow", 0, -145, 36, {
        damageMult = math.min(coreMult, 0.65), label = "함수 장갑",
    })
    pushCollider("dreadnought_stern", 0, 145, 42, {
        damageMult = math.min(coreMult, 0.65), label = "함미 추진부",
    })

    for _, part in ipairs(self.parts) do
        local wx, wy = localToWorld(self.x, self.y, self.angle, part.lx, part.ly)
        part.prevX = resetPrev and wx or (part.x or wx)
        part.prevY = resetPrev and wy or (part.y or wy)
        part.x, part.y = wx, wy
        if not part.destroyed then
            pushCollider("dreadnought_" .. part.id, part.lx, part.ly, part.radius, {
                damageMult = 1.0,
                part = part,
                label = part.label,
            })
        end
    end

    self.colliders = list
end

function Dreadnought:getColliders()
    return self.colliders
end

function Dreadnought:applyDamage(collider, amount, hitX, hitY, bosses)
    if self.dead or not amount or amount <= 0 then return false, false end
    local part = collider.part
    if part then
        if part.destroyed then return false, false end
        part.hp = part.hp - amount
        if part.hp <= 0 then
            part.hp = 0
            part.destroyed = true
            part.state = "destroyed"
            part.telegraph = 0
            part.burstLeft = 0
            self.destroyedParts = self.destroyedParts + 1
            if bosses then
                bosses:emitBurst(part.x, part.y, 76, { 1.0, 0.56, 0.22 }, 26, 0.42)
                if bosses.enemies and bosses.enemies.gladiator then
                    local ShipMod = require("src.combat.ship")
                    bosses.enemies.gladiator:recordDestroy(
                        150,
                        bosses.enemies.playerCombatPower or ShipMod.combatPower,
                        part.x,
                        part.y
                    )
                end
            end
            Sfx.play("enemy_destroy", 0.72)
            -- Structural shock damage to core without killing core directly from a part break
            self.coreHp = math.max(1, self.coreHp - 600)
            self:refreshColliders(false)
        end
        return true, false
    end

    local mult = collider.damageMult or self:coreDamageMult()
    local dmg = amount * mult
    self.coreHp = math.max(0, self.coreHp - dmg)
    if self.coreHp <= 0 then
        return true, true
    end
    return true, false
end

local function spawnSolarMineBurst(fire, shot)
    local count = 8
    for k = 0, count - 1 do
        local a = (k / count) * tau
        fire:spawnShot(shot.x, shot.y, math.cos(a) * 235, math.sin(a) * 235, "boss_plasma")
    end
    Sfx.play("enemyOrb", 0.92)
end

function Dreadnought:updateParts(dt, ship, bosses)
    local enemies = bosses and bosses.enemies
    local fire = enemies and enemies.fire
    local shipAlive = ship and not ship:isDestroyed()
    local overdrive = self:isOverdrive()
    local cadenceMult = overdrive and 0.78 or 1.0

    for _, part in ipairs(self.parts) do
        if part.destroyed then
            part.smokeAccum = (part.smokeAccum or 0) + dt
            if part.smokeAccum >= 0.45 and enemies then
                part.smokeAccum = 0
                enemies.deathParticles = enemies.deathParticles or {}
                local a = self.rng() * tau
                enemies.deathParticles[#enemies.deathParticles + 1] = {
                    x = part.x + (self.rng() - 0.5) * 14,
                    y = part.y + (self.rng() - 0.5) * 14,
                    vx = math.cos(a) * (25 + self.rng() * 40),
                    vy = math.sin(a) * (25 + self.rng() * 40),
                    drag = 2.6,
                    age = 0,
                    lifetime = 0.35 + self.rng() * 0.25,
                    size = 2.0 + self.rng() * 1.5,
                    shape = "spark",
                    angle = a,
                    spin = 4,
                    r = 1.0, g = 0.48, b = 0.20,
                }
            end
        elseif shipAlive and self.phase == "patrol" then
            if part.state == "idle" then
                part.timer = part.timer - dt
                if part.timer <= 0 then
                    if part.id == "port_rail" then
                        part.state = "track"
                        part.timer = 0.75
                        part.telegraph = 0
                        part.aimAngle = math.atan2(ship.y - part.y, ship.x - part.x)
                    elseif part.id == "starboard_mortar" then
                        part.state = "telegraph"
                        part.timer = 0.65
                        part.telegraph = 0
                        part.aimAngle = math.atan2(ship.y - part.y, ship.x - part.x)
                    elseif part.id == "dorsal_hangar" then
                        local activeMinions = (enemies and enemies.items) and #enemies.items or 0
                        if activeMinions < 4 then
                            part.state = "telegraph"
                            part.timer = 0.80
                            part.telegraph = 0
                        else
                            part.timer = 2.5
                        end
                    elseif part.id == "ventral_aegis" then
                        part.state = "telegraph"
                        part.timer = 0.60
                        part.telegraph = 0
                        part.aimAngle = math.atan2(ship.y - part.y, ship.x - part.x)
                    end
                end
            elseif part.id == "port_rail" then
                if part.state == "track" then
                    part.timer = part.timer - dt
                    part.aimAngle = math.atan2(ship.y - part.y, ship.x - part.x)
                    part.telegraph = clamp(1 - part.timer / 0.75, 0, 1) * 0.7
                    if part.timer <= 0 then
                        part.state = "lock"
                        part.timer = 0.25
                    end
                elseif part.state == "lock" then
                    part.timer = part.timer - dt
                    part.telegraph = 0.7 + clamp(1 - part.timer / 0.25, 0, 1) * 0.3
                    if part.timer <= 0 then
                        part.state = "burst"
                        part.burstLeft = 3
                        part.burstDelay = 0
                        part.telegraph = 0
                    end
                elseif part.state == "burst" then
                    part.burstDelay = part.burstDelay - dt
                    if part.burstDelay <= 0 and fire then
                        local px, py = -math.sin(part.aimAngle), math.cos(part.aimAngle)
                        for _, side in ipairs({ -10, 10 }) do
                            fire:spawnShot(
                                part.x + px * side,
                                part.y + py * side,
                                math.cos(part.aimAngle) * 860,
                                math.sin(part.aimAngle) * 860,
                                "boss_rail"
                            )
                        end
                        Sfx.play("enemyLaser", 0.88)
                        part.burstLeft = part.burstLeft - 1
                        part.burstDelay = 0.14
                        if part.burstLeft <= 0 then
                            part.state = "idle"
                            part.timer = part.cooldown * cadenceMult
                        end
                    end
                end
            elseif part.id == "starboard_mortar" then
                part.timer = part.timer - dt
                part.aimAngle = math.atan2(ship.y - part.y, ship.x - part.x)
                part.telegraph = clamp(1 - part.timer / 0.65, 0, 1)
                if part.timer <= 0 then
                    if fire then
                        for k = -2, 2 do
                            local a = part.aimAngle + math.rad(k * 16)
                            fire:spawnShot(part.x, part.y, math.cos(a) * 270, math.sin(a) * 270, "boss_plasma")
                        end
                        for _, offsetDeg in ipairs({ -26, 26 }) do
                            local ma = part.aimAngle + math.rad(offsetDeg)
                            fire:spawnShot(part.x, part.y, math.cos(ma) * 120, math.sin(ma) * 120, "boss_mine", {
                                lifetime = 2.4,
                                onExpire = spawnSolarMineBurst,
                            })
                        end
                        Sfx.play("enemyOrb", 0.78)
                    end
                    part.telegraph = 0
                    part.state = "idle"
                    part.timer = part.cooldown * cadenceMult
                end
            elseif part.id == "dorsal_hangar" then
                part.timer = part.timer - dt
                part.telegraph = clamp(1 - part.timer / 0.80, 0, 1)
                if part.timer <= 0 then
                    if enemies and enemies.spawn then
                        local activeMinions = #(enemies.items or {})
                        if activeMinions < 4 then
                            local spawnKind = (self.rng() < 0.35 and activeMinions <= 2) and 2 or 1
                            local count = (spawnKind == 1 and activeMinions <= 2) and 2 or 1
                            for sIdx = 1, count do
                                local offset = (sIdx == 1 and -38 or 38)
                                local sx, sy = localToWorld(self.x, self.y, self.angle, offset, 118)
                                sx = clamp(sx, 70, Arena.width - 70)
                                sy = clamp(sy, 70, Arena.height - 70)
                                local escort = enemies:spawn(ship, spawnKind, {
                                    x = sx,
                                    y = sy,
                                    warpTime = 0.65,
                                })
                                if escort then
                                    escort.bossSummon = true
                                end
                            end
                            Sfx.play("enemy_warp_arrive", 0.92)
                        end
                    end
                    part.telegraph = 0
                    part.state = "idle"
                    part.timer = part.cooldown * cadenceMult
                end
            elseif part.id == "ventral_aegis" then
                part.timer = part.timer - dt
                part.aimAngle = math.atan2(ship.y - part.y, ship.x - part.x)
                part.telegraph = clamp(1 - part.timer / 0.60, 0, 1)
                if part.timer <= 0 then
                    if fire then
                        for k = -3, 3 do
                            local a = part.aimAngle + math.rad(k * 12)
                            fire:spawnShot(part.x, part.y, math.cos(a) * 255, math.sin(a) * 255, "boss_plasma")
                        end
                        Sfx.play("enemyOrb", 0.94)
                    end
                    part.telegraph = 0
                    part.state = "idle"
                    part.timer = part.cooldown * cadenceMult
                end
            end
        end
    end
end

local function setOrUpdateSpinalBeam(self, bosses, state, progress)
    if not bosses then return end
    local bx, by = localToWorld(self.x, self.y, self.angle, 0, -206)
    local fx, fy = math.sin(self.angle), -math.cos(self.angle)
    local reach = 1900
    local ex, ey = bx + fx * reach, by + fy * reach
    local targetBeam = nil
    for _, b in ipairs(bosses.beams) do
        if b.id == self.spinalBeamId then
            targetBeam = b
            break
        end
    end
    if not targetBeam then
        targetBeam = {
            id = self.spinalBeamId,
            width = 34,
            damage = 180,
            color = { 1.0, 0.74, 0.22 },
            hitCooldown = 0,
        }
        bosses.beams[#bosses.beams + 1] = targetBeam
    end
    targetBeam.x1, targetBeam.y1 = bx, by
    targetBeam.x2, targetBeam.y2 = ex, ey
    targetBeam.state = state
    targetBeam.progress = progress or 0
end

local function clearSpinalBeam(self, bosses)
    if not bosses then return end
    for i = #bosses.beams, 1, -1 do
        if bosses.beams[i].id == self.spinalBeamId then
            table.remove(bosses.beams, i)
        end
    end
end

function Dreadnought:updateSpinalBeam(dt, ship, bosses)
    if not self:isPhase2() or not ship or ship:isDestroyed() or self.phase ~= "patrol" then
        clearSpinalBeam(self, bosses)
        return
    end
    local overdrive = self:isOverdrive()
    if self.spinalState == "idle" then
        clearSpinalBeam(self, bosses)
        self.spinalTimer = self.spinalTimer - dt
        if self.spinalTimer <= 0 then
            self.spinalState = "charge"
            self.spinalTimer = 1.25
            local aim = math.atan2(ship.x - self.x, -(ship.y - self.y)) % tau
            self.spinalSweepDir = shortestAngleDiff(self.angle, aim) >= 0 and 1 or -1
        end
    elseif self.spinalState == "charge" then
        self.spinalTimer = self.spinalTimer - dt
        local progress = clamp(1 - self.spinalTimer / 1.25, 0, 1)
        setOrUpdateSpinalBeam(self, bosses, "telegraph", progress)
        if self.spinalTimer <= 0 then
            self.spinalState = "firing"
            self.spinalTimer = 2.4
            setOrUpdateSpinalBeam(self, bosses, "active", 1)
            Sfx.play("laser", 0.65)
        end
    elseif self.spinalState == "firing" then
        self.spinalTimer = self.spinalTimer - dt
        local sweepRate = overdrive and 0.78 or 0.55
        self.angle = (self.angle + self.spinalSweepDir * sweepRate * dt) % tau
        setOrUpdateSpinalBeam(self, bosses, "active", 1)
        if self.spinalTimer <= 0 then
            self.spinalState = "idle"
            self.spinalTimer = overdrive and 5.2 or 7.0
            clearSpinalBeam(self, bosses)
        end
    end
end

function Dreadnought:update(dt, ship, bosses)
    self.prevX, self.prevY, self.prevAngle = self.x, self.y, self.angle

    if self.phase == "enter" then
        self.enterTime = math.min(self.enterDuration, self.enterTime + dt)
        local t = self.enterTime / self.enterDuration
        local ease = 1 - (1 - t) * (1 - t) * (1 - t)
        local targetY = Arena.height * 0.34
        self.x = Arena.width * 0.5
        self.y = -210 + (targetY + 210) * ease
        self.angle = math.pi
        self.vx = 0
        self.vy = (self.y - self.prevY) / math.max(1e-4, dt)
        if self.enterTime >= self.enterDuration then
            self.phase = "patrol"
        end
    else
        self.patrolTime = self.patrolTime + dt
        local cx, cy = Arena.width * 0.5, Arena.height * 0.42
        local rx, ry = Arena.width * 0.24, Arena.height * 0.16
        local goalX = cx + math.sin(self.patrolTime * 0.28) * rx
        local goalY = cy + math.sin(self.patrolTime * 0.56) * ry
        local dx, dy = goalX - self.x, goalY - self.y
        local dist = math.sqrt(dx * dx + dy * dy)
        local maxSpd = 68
        local tvx, tvy = 0, 0
        if dist > 2 then
            local spd = math.min(maxSpd, dist * 1.4)
            tvx, tvy = (dx / dist) * spd, (dy / dist) * spd
        end
        local blend = 1 - math.exp(-3.2 * dt)
        self.vx = self.vx + (tvx - self.vx) * blend
        self.vy = self.vy + (tvy - self.vy) * blend
        self.x = self.x + self.vx * dt
        self.y = self.y + self.vy * dt

        if self.spinalState ~= "firing" and ship then
            local desiredAngle = math.atan2(ship.x - self.x, -(ship.y - self.y)) % tau
            local diff = shortestAngleDiff(self.angle, desiredAngle)
            local turnSpeed = self.spinalState == "charge" and 1.15 or 0.48
            local limit = turnSpeed * dt
            self.angle = (self.angle + clamp(diff, -limit, limit)) % tau
        end
    end

    self:updateSpinalBeam(dt, ship, bosses)
    self:refreshColliders(false)
    self:updateParts(dt, ship, bosses)
end

function Dreadnought:getHudState()
    local partList = {}
    for i, p in ipairs(self.parts) do
        partList[i] = {
            id = p.id,
            label = p.label,
            hp = p.hp,
            maxHp = p.maxHp,
            destroyed = p.destroyed,
        }
    end
    local statusLabel = self:isOverdrive() and "과부하 · 전 주포 개방"
        or (self:isPhase2() and "주포 개방 · 방어선 붕괴" or (self:isAegisAlive() and "방벽 가동 중" or "방벽 파괴 · 코어 노출"))
    return {
        id = self.id,
        name = self.name,
        subtitle = self.subtitle,
        accentColor = self.accentColor,
        hp = self.coreHp,
        maxHp = self.coreMaxHp,
        phaseMarkers = { 0.55, 0.35 },
        gimmickType = "parts",
        parts = partList,
        stateLabel = statusLabel,
    }
end

function Dreadnought:draw(time)
    local g = love.graphics
    local t = time or 0
    local pulse = 0.84 + 0.16 * math.sin(t * 5.0)
    local flicker = 1 + math.sin(t * 44) * 0.14

    g.push("all")
    g.translate(self.x, self.y)
    g.rotate(self.angle)
    g.setLineJoin("bevel")

    -- Giant twin rear engine plumes
    local flameLen = (self.phase == "enter" and 95 or 54) * flicker
    g.setBlendMode("add")
    for _, nx in ipairs({ -50, 50 }) do
        g.setColor(1.0, 0.42, 0.18, 0.34)
        g.ellipse("fill", nx, 184 + flameLen * 0.3, 24, flameLen * 0.65)
        g.setColor(1.0, 0.72, 0.30, 0.78)
        g.polygon("fill", nx - 14, 174, nx, 174 + flameLen, nx + 14, 174)
        g.setColor(1.0, 0.96, 0.84, 0.94)
        g.polygon("fill", nx - 6, 174, nx, 174 + flameLen * 0.55, nx + 6, 174)
    end

    -- Outer crimson-amber bloom
    g.setColor(1.0, 0.36, 0.18, 0.14 * pulse)
    g.ellipse("fill", 0, 0, 185, 225)
    g.setBlendMode("alpha")

    -- Hull armor plates (all convex)
    for _, plate in ipairs(HULL_PLATES) do
        g.setColor(plate.color[1], plate.color[2], plate.color[3], 1)
        g.polygon("fill", plate.verts)
    end

    -- Spinal conduit channel
    g.setColor(0.14, 0.08, 0.10, 1)
    g.rectangle("fill", -10, -196, 20, 148, 4, 4)
    if self:isPhase2() then
        local spAlpha = (self.spinalState == "charge" or self.spinalState == "firing") and 0.95 or (0.35 * pulse)
        g.setBlendMode("add")
        g.setColor(1.0, 0.72, 0.22, spAlpha)
        g.rectangle("fill", -5, -196, 10, 148, 3, 3)
        g.setBlendMode("alpha")
    end

    -- Crisp plate borders
    g.setLineWidth(1.5)
    g.setColor(1.0, 0.86, 0.68, 0.72)
    for _, outline in ipairs(HULL_OUTLINES) do
        g.polygon("line", outline)
    end

    -- Central Reactor Core
    local aegisAlive = self:isAegisAlive()
    local coreColor = aegisAlive and { 0.44, 0.78, 1.0 } or { 1.0, 0.44, 0.24 }
    g.setBlendMode("add")
    g.setColor(coreColor[1], coreColor[2], coreColor[3], 0.30 * pulse)
    g.circle("fill", 0, 0, self.coreRadius * 1.15)
    g.setBlendMode("alpha")
    g.setColor(0.16, 0.12, 0.18, 1)
    g.circle("fill", 0, 0, self.coreRadius * 0.78)
    g.setLineWidth(2.4)
    g.setColor(coreColor[1], coreColor[2], coreColor[3], 0.92)
    g.circle("line", 0, 0, self.coreRadius * 0.78)
    g.setColor(1.0, 0.96, 0.88, 0.95)
    g.circle("fill", 0, 0, self.coreRadius * 0.34 * pulse)

    -- Active Ventral Aegis energy barrier arc protecting the core
    if aegisAlive then
        g.setBlendMode("add")
        g.setLineWidth(7.0)
        g.setColor(0.32, 0.84, 1.0, 0.28 * pulse)
        g.arc("line", "open", 0, 0, self.coreRadius + 16, -math.pi * 0.92, -math.pi * 0.08)
        g.setLineWidth(2.4)
        g.setColor(0.68, 0.96, 1.0, 0.88 * pulse)
        g.arc("line", "open", 0, 0, self.coreRadius + 16, -math.pi * 0.92, -math.pi * 0.08)
        g.setBlendMode("alpha")
    end

    -- Hardpoint turrets & craters
    for _, part in ipairs(self.parts) do
        g.push()
        g.translate(part.lx, part.ly)
        if part.destroyed then
            g.setColor(0.08, 0.05, 0.07, 0.95)
            g.circle("fill", 0, 0, part.radius * 0.85)
            g.setLineWidth(1.5)
            g.setColor(0.45, 0.22, 0.16, 0.85)
            g.circle("line", 0, 0, part.radius * 0.85)
            g.line(-14, -14, 14, 14)
            g.line(14, -14, -14, 14)
        else
            local col = part.id == "ventral_aegis" and { 0.38, 0.86, 1.0 }
                or (part.id == "dorsal_hangar" and { 0.98, 0.78, 0.32 } or { 1.0, 0.42, 0.28 })
            g.setColor(0.18, 0.12, 0.16, 1)
            g.circle("fill", 0, 0, part.radius)
            g.setLineWidth(2.0)
            g.setColor(col[1], col[2], col[3], 0.92)
            g.circle("line", 0, 0, part.radius)
            if (part.telegraph or 0) > 0 then
                g.setBlendMode("add")
                g.setColor(col[1], col[2], col[3], 0.45 * part.telegraph)
                g.circle("fill", 0, 0, part.radius * (0.65 + 0.55 * part.telegraph))
                g.setBlendMode("alpha")
            end
            g.setColor(1, 0.94, 0.86, 0.9)
            g.circle("fill", 0, 0, part.radius * 0.32)
            -- Part mini HP arc
            if part.hp < part.maxHp then
                local frac = clamp(part.hp / part.maxHp, 0, 1)
                g.setLineWidth(2.6)
                g.setColor(col[1], col[2], col[3], 0.95)
                g.arc("line", "open", 0, 0, part.radius + 5, -math.pi * 0.5, -math.pi * 0.5 + tau * frac)
            end
        end
        g.pop()
    end

    g.pop()

    -- World-space telegraphs for port railgun & hangar spawn
    for _, part in ipairs(self.parts) do
        if not part.destroyed and (part.telegraph or 0) > 0 then
            if part.id == "port_rail" then
                g.push("all")
                g.setBlendMode("add")
                local a = part.aimAngle or 0
                local p = part.telegraph
                g.setLineWidth(2.0 + 2.5 * p)
                g.setColor(1.0, 0.34, 0.24, 0.35 + 0.50 * p)
                g.line(part.x, part.y, part.x + math.cos(a) * 950, part.y + math.sin(a) * 950)
                g.pop()
            elseif part.id == "dorsal_hangar" then
                g.push("all")
                g.setLineWidth(2.0)
                g.setColor(1.0, 0.82, 0.34, 0.45 + 0.45 * part.telegraph)
                g.circle("line", part.x, part.y, part.radius + 20 * (1 - part.telegraph))
                g.pop()
            end
        end
    end
end

function Dreadnought:captureReplayState()
    local partSnap = {}
    for i, p in ipairs(self.parts) do
        partSnap[i] = {
            id = p.id, lx = p.lx, ly = p.ly, x = p.x, y = p.y,
            radius = p.radius, hp = p.hp, maxHp = p.maxHp,
            destroyed = p.destroyed, telegraph = p.telegraph, aimAngle = p.aimAngle,
        }
    end
    return {
        id = self.id,
        x = self.x,
        y = self.y,
        angle = self.angle,
        coreRadius = self.coreRadius,
        coreHp = self.coreHp,
        coreMaxHp = self.coreMaxHp,
        destroyedParts = self.destroyedParts,
        phase = self.phase,
        spinalState = self.spinalState,
        parts = partSnap,
    }
end

function Dreadnought.buildReplayProxy(b0, b1, alpha)
    if not b0 then return nil end
    local t = alpha or 0
    local nextB = b1 or b0
    local x = b0.x + ((nextB.x or b0.x) - b0.x) * t
    local y = b0.y + ((nextB.y or b0.y) - b0.y) * t
    local diff = ((nextB.angle or b0.angle) - b0.angle + math.pi) % tau - math.pi
    local angle = (b0.angle + diff * t) % tau
    local parts = {}
    local partsById = {}
    for i, p0 in ipairs(b0.parts or {}) do
        local wx, wy = localToWorld(x, y, angle, p0.lx, p0.ly)
        local p = {
            id = p0.id, lx = p0.lx, ly = p0.ly, x = wx, y = wy,
            radius = p0.radius, hp = p0.hp, maxHp = p0.maxHp,
            destroyed = p0.destroyed, telegraph = p0.telegraph, aimAngle = p0.aimAngle,
        }
        parts[i] = p
        partsById[p.id] = p
    end
    return setmetatable({
        id = b0.id,
        x = x,
        y = y,
        angle = angle,
        coreRadius = b0.coreRadius or 52,
        coreHp = b0.coreHp or 1,
        coreMaxHp = b0.coreMaxHp or 1,
        destroyedParts = b0.destroyedParts or 0,
        phase = b0.phase or "patrol",
        spinalState = b0.spinalState or "idle",
        parts = parts,
        partsById = partsById,
    }, Dreadnought)
end

Bosses.register("dreadnought", Dreadnought)

return Dreadnought
