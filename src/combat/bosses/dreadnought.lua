local Arena = require("src.core.arena")
local Ship = require("src.combat.ship")
local Sfx = require("src.audio.sfx")
local Bosses = require("src.combat.bosses")
local I18n = require("src.core.i18n")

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
        labelKey = "boss.dreadnought.part.port_rail",
        lx = -112, ly = -28, radius = 32, baseHp = 2200,
        cooldown = 3.8, initialDelay = 1.6,
    },
    {
        id = "starboard_mortar",
        labelKey = "boss.dreadnought.part.starboard_mortar",
        lx = 112, ly = -28, radius = 32, baseHp = 2200,
        cooldown = 4.6, initialDelay = 2.4,
    },
    {
        id = "dorsal_hangar",
        labelKey = "boss.dreadnought.part.dorsal_hangar",
        lx = 0, ly = 78, radius = 34, baseHp = 2000,
        cooldown = 8.5, initialDelay = 3.2,
    },
    {
        id = "ventral_aegis",
        labelKey = "boss.dreadnought.part.ventral_aegis",
        lx = 0, ly = -82, radius = 30, baseHp = 2000,
        cooldown = 4.4, initialDelay = 2.0,
    },
}

-- Nova Drift floating convex hull plates & recessed underframe (nose points -Y, 420L x 340W)
local UNDERFRAME_POLYS = {
    { -36, -184,  36, -184,  58, 152, -58, 152 }, -- central keel truss
    { -48, -88, -164,  10, -150,  76, -44,  68 }, -- port wing truss
    {  48, -88,   44,  68,  150,  76, 164,  10 }, -- starboard wing truss
    { -58,  60, -100, 112,  -74, 180, -24, 168 }, -- port nacelle truss
    {  58,  60,   24, 168,   74, 180, 100, 112 }, -- starboard nacelle truss
}

local HULL_PLATES = {
    -- Outer wing trailing blades (Tier 3)
    { fill = { 0.21, 0.07, 0.10 }, glow = { 1.0, 0.37, 0.17 }, rim = { 0.81, 0.48, 0.37 }, bloom = 0.85,
      verts = { -62, 20, -56, 68, -146, 76, -154, 32 } },
    { fill = { 0.27, 0.09, 0.13 }, glow = { 1.0, 0.43, 0.19 }, rim = { 0.95, 0.65, 0.51 }, bloom = 0.85,
      verts = { 62, 20, 154, 32, 146, 76, 56, 68 } },
    -- Swept main broadside cowls (Tier 2)
    { fill = { 0.33, 0.11, 0.13 }, glow = { 1.0, 0.42, 0.17 }, rim = { 0.92, 0.64, 0.50 }, bloom = 0.95,
      verts = { -60, -60, -58, 12, -144, 24, -170, -4 } },
    { fill = { 0.41, 0.14, 0.15 }, glow = { 1.0, 0.48, 0.20 }, rim = { 1.0, 0.76, 0.62 }, bloom = 0.95,
      verts = { 60, -60, 170, -4, 144, 24, 58, 12 } },
    -- Forward razor strakes (Tier 2b)
    { fill = { 0.46, 0.16, 0.15 }, glow = { 1.0, 0.48, 0.16 }, rim = { 1.0, 0.78, 0.60 }, bloom = 0.95,
      verts = { -54, -118, -48, -68, -106, -42, -120, -64 } },
    { fill = { 0.55, 0.20, 0.17 }, glow = { 1.0, 0.55, 0.22 }, rim = { 1.0, 0.85, 0.71 }, bloom = 0.95,
      verts = { 54, -118, 120, -64, 106, -42, 48, -68 } },
    -- Aft engine nacelle armor & stern center shroud
    { fill = { 0.26, 0.09, 0.11 }, glow = { 1.0, 0.42, 0.17 }, rim = { 0.87, 0.54, 0.42 }, bloom = 0.90,
      verts = { -54, 78, -32, 166, -72, 178, -100, 114 } },
    { fill = { 0.32, 0.11, 0.14 }, glow = { 1.0, 0.47, 0.19 }, rim = { 0.96, 0.67, 0.53 }, bloom = 0.90,
      verts = { 54, 78, 100, 114, 72, 178, 32, 166 } },
    { fill = { 0.39, 0.15, 0.16 }, glow = { 1.0, 0.52, 0.22 }, rim = { 1.0, 0.78, 0.62 }, bloom = 0.90,
      verts = { -26, 134, 26, 134, 18, 180, -18, 180 } },
    -- Twin spine plates flanking dorsal hangar
    { fill = { 0.49, 0.19, 0.16 }, glow = { 1.0, 0.53, 0.22 }, rim = { 1.0, 0.83, 0.67 }, bloom = 0.95,
      verts = { -48, 34, -26, 42, -28, 128, -54, 118 } },
    { fill = { 0.58, 0.23, 0.18 }, glow = { 1.0, 0.59, 0.25 }, rim = { 1.0, 0.89, 0.76 }, bloom = 0.95,
      verts = { 48, 34, 54, 118, 28, 128, 26, 42 } },
    -- Fore-deck cheek plates
    { fill = { 0.61, 0.27, 0.18 }, glow = { 1.0, 0.60, 0.26 }, rim = { 1.0, 0.88, 0.74 }, bloom = 1.00,
      verts = { -18, -134, -14, -52, -52, -46, -54, -104 } },
    { fill = { 0.71, 0.32, 0.20 }, glow = { 1.0, 0.66, 0.30 }, rim = { 1.0, 0.93, 0.83 }, bloom = 1.00,
      verts = { 18, -134, 54, -104, 52, -46, 14, -52 } },
    -- Twin-prong spinal trench prow spears
    { fill = { 0.72, 0.35, 0.22 }, glow = { 1.0, 0.68, 0.17 }, rim = { 1.0, 0.92, 0.82 }, bloom = 1.05,
      verts = { -16, -214, -10, -142, -38, -112, -46, -150 } },
    { fill = { 0.81, 0.42, 0.26 }, glow = { 1.0, 0.75, 0.27 }, rim = { 1.0, 0.96, 0.88 }, bloom = 1.05,
      verts = { 16, -214, 46, -150, 38, -112, 10, -142 } },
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
            labelKey = spec.labelKey,
            label = I18n.t(spec.labelKey),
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
        subtitle = I18n.t("boss.dreadnought.subtitle"),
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
        damageMult = coreMult, isCore = true, label = I18n.t("boss.dreadnought.core"),
    })
    pushCollider("dreadnought_prow", 0, -145, 36, {
        damageMult = math.min(coreMult, 0.65), label = I18n.t("boss.dreadnought.prow"),
    })
    pushCollider("dreadnought_stern", 0, 145, 42, {
        damageMult = math.min(coreMult, 0.65), label = I18n.t("boss.dreadnought.stern"),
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
                label = part.labelKey and I18n.t(part.labelKey) or part.label,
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
            label = p.labelKey and I18n.t(p.labelKey) or p.label,
            hp = p.hp,
            maxHp = p.maxHp,
            destroyed = p.destroyed,
        }
    end
    local statusLabel = self:isOverdrive() and I18n.t("boss.dreadnought.state.overdrive")
        or (self:isPhase2() and I18n.t("boss.dreadnought.state.phase2")
            or (self:isAegisAlive() and I18n.t("boss.dreadnought.state.aegisUp")
                or I18n.t("boss.dreadnought.state.coreExposed")))
    return {
        id = self.id,
        name = self.name,
        subtitle = I18n.t("boss.dreadnought.subtitle"),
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
    local flicker = 1 + math.sin(t * 44) * 0.12
    local phase2 = self:isPhase2()
    local spinalLit = phase2 and (self.spinalState == "charge" or self.spinalState == "firing")
    local aegisAlive = self:isAegisAlive()

    g.push("all")
    g.translate(self.x, self.y)
    g.rotate(self.angle)
    g.setLineJoin("bevel")

    -- 1. Triple Rear Thruster Plumes
    local scaleY = (self.phase == "enter" and 1.48 or (phase2 and 1.24 or 1.0)) * flicker
    g.setBlendMode("add")
    for _, nz in ipairs({ { -54, 174, 16, 54 }, { 0, 179, 20, 66 }, { 54, 174, 16, 54 } }) do
        local nx, ny, pw, plen = nz[1], nz[2], nz[3], nz[4] * scaleY
        g.setColor(1.0, 0.42, 0.17, 0.28)
        g.ellipse("fill", nx, ny + plen * 0.35, pw * 1.45, plen * 0.62)
        g.setColor(1.0, 0.42, 0.17, 0.62)
        g.polygon("fill", nx - pw, ny, nx, ny + plen, nx + pw, ny)
        g.setColor(1.0, 0.80, 0.36, 0.88)
        g.polygon("fill", nx - pw * 0.58, ny, nx, ny + plen * 0.66, nx + pw * 0.58, ny)
        g.setColor(1.0, 0.98, 0.92, 0.96)
        g.polygon("fill", nx - pw * 0.26, ny, nx, ny + plen * 0.36, nx + pw * 0.26, ny)
    end

    -- Outer crimson-solar ambient aura
    g.setColor(1.0, 0.38, 0.17, (phase2 and 0.17 or 0.12) * pulse)
    g.ellipse("fill", 0, 10, 195, 220)
    g.setBlendMode("alpha")

    -- 2. Dark Recessed Skeletal Underframe exposed inside plate gaps
    for _, vp in ipairs(UNDERFRAME_POLYS) do
        g.setColor(0.08, 0.04, 0.06, 1)
        g.polygon("fill", vp)
        g.setLineWidth(1.1)
        g.setColor(0.29, 0.12, 0.17, 0.9)
        g.polygon("line", vp)
    end

    -- 3. Internal Molten Energy Conduits running through negative-space gaps
    local conduitCol = phase2 and { 1.0, 0.68, 0.17 } or { 1.0, 0.42, 0.17 }
    local conduitCore = spinalLit and { 1.0, 1.0, 1.0 } or { 1.0, 0.86, 0.66 }
    Bosses.drawConduit(g, -10, -48, -10, -206, conduitCol, conduitCore, phase2 and 3.6 or 2.5)
    Bosses.drawConduit(g,  10, -48,  10, -206, conduitCol, conduitCore, phase2 and 3.6 or 2.5)
    if spinalLit then
        Bosses.drawConduit(g, 0, -44, 0, -234, { 1.0, 0.80, 0.36 }, { 1.0, 1.0, 1.0 }, 5.0)
    end
    Bosses.drawConduit(g, -34, -14, -112, -28, { 1.0, 0.42, 0.17 }, { 1.0, 0.87, 0.66 }, 2.3)
    Bosses.drawConduit(g,  34, -14,  112, -28, { 1.0, 0.42, 0.17 }, { 1.0, 0.87, 0.66 }, 2.3)
    Bosses.drawConduit(g,   0,  36,    0,  78, { 1.0, 0.68, 0.17 }, { 1.0, 0.95, 0.80 }, 2.5)
    Bosses.drawConduit(g,   0, -36,    0, -82, { 0.24, 0.93, 1.0 }, { 0.91, 1.0, 1.0 }, 2.5)
    Bosses.drawConduit(g, -42, 110,  -54, 174, { 1.0, 0.42, 0.17 }, { 1.0, 0.84, 0.62 }, 2.3)
    Bosses.drawConduit(g,  42, 110,   54, 174, { 1.0, 0.42, 0.17 }, { 1.0, 0.84, 0.62 }, 2.3)
    g.setBlendMode("add")
    g.setLineWidth(2.4)
    if phase2 then
        g.setColor(1.0, 0.60, 0.22, 0.48 * pulse)
    else
        g.setColor(0.24, 0.93, 1.0, 0.44 * pulse)
    end
    g.circle("line", 0, 0, 56)
    g.setBlendMode("alpha")

    -- 4. Floating Multi-Tier Armor Plates + 10 Serrated Spinal Magnetic Rail Teeth
    for _, plate in ipairs(HULL_PLATES) do
        Bosses.drawNovaPlate(g, plate.verts, plate.fill, plate.glow, plate.rim, plate.bloom)
    end
    for k = 0, 4 do
        local ty = -194 + k * 21
        g.setColor(spinalLit and 1.0 or 0.85, spinalLit and 0.83 or 0.51, spinalLit and 0.54 or 0.33, 1)
        g.polygon("fill", -17, ty, -7, ty + 4, -7, ty + 11, -17, ty + 13)
        g.setColor(spinalLit and 1.0 or 0.92, spinalLit and 0.88 or 0.58, spinalLit and 0.66 or 0.38, 1)
        g.polygon("fill", 17, ty, 17, ty + 13, 7, ty + 11, 7, ty + 4)
        g.setLineWidth(0.9)
        g.setColor(1.0, spinalLit and 1.0 or 0.88, spinalLit and 1.0 or 0.74, 0.92)
        g.polygon("line", -17, ty, -7, ty + 4, -7, ty + 11, -17, ty + 13)
        g.polygon("line", 17, ty, 17, ty + 13, 7, ty + 11, 7, ty + 4)
    end

    -- 5. Octagonal Reactor Well + 4 Angular Collar Plates + 4-Layer Core
    local octVerts = {}
    for i = 0, 7 do
        local a = (i + 0.5) * (tau / 8)
        octVerts[#octVerts + 1] = math.cos(a) * self.coreRadius
        octVerts[#octVerts + 1] = math.sin(a) * self.coreRadius
    end
    g.setColor(0.055, 0.024, 0.043, 1)
    g.polygon("fill", octVerts)
    g.setLineWidth(1.5)
    g.setColor(0.36, 0.15, 0.17, 0.95)
    g.polygon("line", octVerts)

    local collarGlow = phase2 and { 1.0, 0.42, 0.17 } or { 0.24, 0.93, 1.0 }
    for _, deg in ipairs({ 45, 135, 225, 315 }) do
        local rad = math.rad(deg)
        local ca, sa = math.cos(rad), math.sin(rad)
        local tx, ty = -sa, ca
        Bosses.drawNovaPlate(g, {
            ca * 32 - tx * 16, sa * 32 - ty * 16,
            ca * 52 - tx * 22, sa * 52 - ty * 22,
            ca * 52 + tx * 22, sa * 52 + ty * 22,
            ca * 32 + tx * 16, sa * 32 + ty * 16,
        }, { 0.44, 0.16, 0.16 }, collarGlow, { 1.0, 0.85, 0.75 }, 0.78)
    end
    local coreCol = (aegisAlive and not phase2) and { 0.24, 0.93, 1.0 } or { 1.0, 0.56, 0.24 }
    Bosses.drawPolygonCore(g, 0, 0, 26 * pulse, 8, coreCol, coreCol, t * 0.5 + math.pi / 8)
    g.setLineWidth(1.2)
    g.setColor(coreCol[1], coreCol[2], coreCol[3], 0.82)
    g.circle("line", 0, 0, 34)

    -- Active Ventral Aegis Arc Barrier protecting the core
    if aegisAlive then
        g.setBlendMode("add")
        g.setLineWidth(6.0)
        g.setColor(0.24, 0.93, 1.0, 0.26 * pulse)
        g.arc("line", "open", 0, 0, self.coreRadius + 16, -math.pi * 0.92, -math.pi * 0.08)
        g.setLineWidth(2.1)
        g.setColor(0.61, 0.97, 1.0, 0.92 * pulse)
        g.arc("line", "open", 0, 0, self.coreRadius + 16, -math.pi * 0.92, -math.pi * 0.08)
        g.setBlendMode("alpha")
    end

    -- 6. Sculpted Mechanical Hardpoints & Jagged Breached Craters
    for _, part in ipairs(self.parts) do
        g.push()
        g.translate(part.lx, part.ly)
        local tel = part.telegraph or 0
        if part.destroyed then
            local spCol = part.id == "ventral_aegis" and { 0.24, 0.93, 1.0 }
                or (part.id == "dorsal_hangar" and { 1.0, 0.68, 0.17 } or { 1.0, 0.42, 0.17 })
            Bosses.drawBreachCrater(g, part.radius, spCol)
        else
            local col = part.id == "ventral_aegis" and { 0.24, 0.93, 1.0 }
                or (part.id == "dorsal_hangar" and { 1.0, 0.68, 0.17 } or { 1.0, 0.37, 0.23 })
            if tel > 0 then
                g.setBlendMode("add")
                g.setColor(col[1], col[2], col[3], 0.42 * tel)
                g.circle("fill", 0, 0, part.radius * (0.75 + 0.50 * tel))
                g.setBlendMode("alpha")
            end

            if part.id == "port_rail" then
                Bosses.drawNovaPlate(g, { -22, -4, -18, 22, 18, 22, 22, -4, 0, -18 }, { 0.14, 0.09, 0.15 }, { 1.0, 0.37, 0.23 }, { 1.0, 0.72, 0.60 }, 0.9)
                Bosses.drawNovaPlate(g, { -14, -36, -6, -36, -5, 4, -15, 4 }, { 0.25, 0.15, 0.22 }, { 1.0, 0.31, 0.20 }, { 1.0, 0.82, 0.72 }, 1.0)
                Bosses.drawNovaPlate(g, { 6, -36, 14, -36, 15, 4, 5, 4 }, { 0.30, 0.17, 0.25 }, { 1.0, 0.31, 0.20 }, { 1.0, 0.82, 0.72 }, 1.0)
                Bosses.drawConduit(g, 0, 2, 0, -34, { 1.0, 0.23, 0.18 }, { 1.0, 1.0, 1.0 }, 2.1 + tel)
                g.setColor(0.08, 0.05, 0.09, 1)
                g.circle("fill", 0, 6, 9)
                g.setLineWidth(1.5)
                g.setColor(1.0, 0.45, 0.30, 0.95)
                g.circle("line", 0, 6, 9)
                g.setColor(1.0, 0.95, 0.86, 0.96)
                g.circle("fill", 0, 6, 3.5)
            elseif part.id == "starboard_mortar" then
                Bosses.drawNovaPlate(g, { -26, -12, 0, -28, 26, -12, 22, 20, -22, 20 }, { 0.17, 0.09, 0.13 }, { 1.0, 0.59, 0.18 }, { 1.0, 0.83, 0.64 }, 0.95)
                g.setColor(0.07, 0.04, 0.07, 1)
                g.circle("fill", 0, 0, 17)
                g.setLineWidth(1.5)
                g.setColor(1.0, 0.55, 0.18, 0.95)
                g.circle("line", 0, 0, 17)
                for _, deg in ipairs({ -90, 30, 150 }) do
                    local r = math.rad(deg) + t * 0.45
                    local mx, my = math.cos(r) * 9.5, math.sin(r) * 9.5
                    g.setColor(0.04, 0.02, 0.04, 1)
                    g.circle("fill", mx, my, 5.5)
                    g.setLineWidth(1.3)
                    g.setColor(1.0, 0.68, 0.17, 0.95)
                    g.circle("line", mx, my, 5.5)
                    g.setColor(1.0, 0.89, 0.62, 0.95)
                    g.circle("fill", mx, my, 2.3)
                end
            elseif part.id == "dorsal_hangar" then
                g.setColor(0.05, 0.04, 0.07, 1)
                g.polygon("fill", -28, -22, 28, -22, 22, 26, -22, 26)
                g.setLineWidth(1.5)
                g.setColor(1.0, 0.68, 0.17, 0.92)
                g.polygon("line", -28, -22, 28, -22, 22, 26, -22, 26)
                Bosses.drawConduit(g, 0, -18, 0, 22, { 1.0, 0.68, 0.17 }, { 1.0, 0.96, 0.82 }, 1.9)
                Bosses.drawNovaPlate(g, { -34, -20, -11, -20, -9, 22, -30, 22 }, { 0.29, 0.14, 0.13 }, { 1.0, 0.68, 0.17 }, { 1.0, 0.89, 0.66 }, 0.85)
                Bosses.drawNovaPlate(g, { 11, -20, 34, -20, 30, 22, 9, 22 }, { 0.35, 0.17, 0.16 }, { 1.0, 0.68, 0.17 }, { 1.0, 0.89, 0.66 }, 0.85)
                -- Ready drone icon inside bay (two convex triangles)
                g.setColor(1.0, 0.87, 0.52, 0.95)
                g.polygon("fill", 0, -12, 7, 6, 0, 2)
                g.polygon("fill", 0, -12, 0, 2, -7, 6)
            elseif part.id == "ventral_aegis" then
                Bosses.drawNovaPlate(g, { -24, -8, -14, -24, 14, -24, 24, -8, 16, 18, -16, 18 }, { 0.08, 0.15, 0.22 }, { 0.24, 0.93, 1.0 }, { 0.79, 0.98, 1.0 }, 1.0)
                Bosses.drawPolygonCore(g, 0, -2, 11 * pulse, 6, { 0.24, 0.93, 1.0 }, { 0.50, 0.96, 1.0 }, -t * 0.9)
                g.setLineWidth(2.1)
                g.setColor(0.61, 0.97, 1.0, 0.95)
                for _, deg in ipairs({ -135, -90, -45 }) do
                    local a = math.rad(deg)
                    g.line(math.cos(a) * 12, math.sin(a) * 12, math.cos(a) * 26, math.sin(a) * 26)
                end
            end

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
