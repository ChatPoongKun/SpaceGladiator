local Arena = require("src.core.arena")
local Ship = require("src.combat.ship")
local Sfx = require("src.audio.sfx")
local ModulesData = require("src.data.modules_data")

local Companions = {}
Companions.__index = Companions

local tau = 2 * math.pi

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function wrapCoord(v, extent)
    if not extent or extent <= 0 then return v end
    return v % extent
end

local function wrappedDelta(delta, extent)
    if not extent or extent <= 0 then return delta end
    return (delta + extent * 0.5) % extent - extent * 0.5
end

local function lerpWrapped(a, b, extent, t)
    if not extent or extent <= 0 then
        return a + (b - a) * t
    end
    return wrapCoord(a + wrappedDelta(b - a, extent) * t, extent)
end

local function normalizeAngle(a)
    return a % tau
end

local function shortestAngleDiff(fromAngle, toAngle)
    return (toAngle - fromAngle + math.pi) % tau - math.pi
end

local function turnToward(current, target, rate, dt)
    local diff = shortestAngleDiff(current, target)
    local maxStep = rate * dt
    if math.abs(diff) <= maxStep then
        return normalizeAngle(target)
    end
    return normalizeAngle(current + (diff > 0 and maxStep or -maxStep))
end

local decoyMethods = {
    isDestroyed = function(self)
        return self.dead == true or (self.armor or 0) <= 0 or (self.age or 0) >= (self.duration or 8)
    end,
    isInvulnerable = function()
        return false
    end,
    hasShield = function()
        return false
    end,
    hitRadius = function(self)
        return self.radius or 23
    end,
    worldVelocity = function(self)
        return self.vx or 0, self.vy or 0
    end,
    speed = function(self)
        local vx, vy = self.vx or 0, self.vy or 0
        return math.sqrt(vx * vx + vy * vy)
    end,
}
local decoyMt = { __index = decoyMethods }

function Companions.new()
    return setmetatable({
        drones = {},
        decoys = {},
        spawners = {},
        explosions = {},
        interceptBeams = {},
        beamHitCooldowns = {},
        nextId = 1,
        rng = math.random,
    }, Companions)
end

function Companions:clear()
    for _, dec in ipairs(self.decoys) do
        dec.dead = true
    end
    self.drones = {}
    self.decoys = {}
    self.spawners = {}
    self.explosions = {}
    self.interceptBeams = {}
    self.beamHitCooldowns = {}
end

local function pushExplosion(self, x, y, radius, r, g, b, life)
    self.explosions[#self.explosions + 1] = {
        x = x,
        y = y,
        radius = radius or 24,
        r = r or 0.40,
        g = g or 0.90,
        b = b or 1.0,
        age = 0,
        lifetime = life or 0.24,
    }
end

local function pickRoamGoal(rng, curX, curY)
    local padX = math.min(110, Arena.width * 0.15)
    local padY = math.min(100, Arena.height * 0.15)
    local minX, maxX = padX, math.max(padX + 10, Arena.width - padX)
    local minY, maxY = padY, math.max(padY + 10, Arena.height - padY)
    for _ = 1, 6 do
        local gx = minX + rng() * (maxX - minX)
        local gy = minY + rng() * (maxY - minY)
        if not curX or ((gx - curX) ^ 2 + (gy - curY) ^ 2 >= 180 * 180) then
            return gx, gy
        end
    end
    return (minX + maxX) * 0.5, (minY + maxY) * 0.5
end

local function findNearestEnemyTarget(enemies, x, y, maxRange, camera, width, height)
    if not enemies then return nil end
    local maxSq = maxRange and (maxRange * maxRange) or math.huge
    local best, bestDistSq = nil, maxSq

    local function consider(target)
        local dx, dy = target.x - x, target.y - y
        local dSq = dx * dx + dy * dy
        if dSq > 16 and dSq < bestDistSq then
            best, bestDistSq = target, dSq
        end
    end

    for _, enemy in ipairs(enemies.items or {}) do
        local intangible = enemy.phase == "warping" or enemy.phase == "edge_warning"
        if not enemy.dead and not intangible and (not enemies.isOnScreen or enemies:isOnScreen(enemy.x, enemy.y, camera, width, height)) then
            consider(enemy)
        end
    end
    if enemies.bosses and enemies.bosses.collectTargets then
        local left, top, right, bottom = 0, 0, Arena.width, Arena.height
        if camera and camera.screenToWorld and width and height then
            left, top = camera:screenToWorld(0, 0, width, height)
            right, bottom = camera:screenToWorld(width, height, width, height)
        elseif enemies.view then
            left, top, right, bottom = enemies.view.left, enemies.view.top, enemies.view.right, enemies.view.bottom
        end
        local bossTargets = {}
        enemies.bosses:collectTargets(bossTargets, left, top, right, bottom)
        for i = 1, #bossTargets do
            consider(bossTargets[i])
        end
    end
    return best, bestDistSq < math.huge and math.sqrt(bestDistSq) or nil
end

local function fireCompanionProjectile(turret, ship, originX, originY, angle, spec)
    if not turret or not turret.missiles then return end
    local speed = spec.speed or 520
    local range = spec.range or 420
    local life = range / math.max(50, speed)
    local vx = math.sin(angle) * speed
    local vy = -math.cos(angle) * speed
    turret.nextProjectileId = (turret.nextProjectileId or 0) + 1
    turret.missiles[#turret.missiles + 1] = {
        id = turret.nextProjectileId,
        x = originX,
        y = originY,
        startX = originX,
        startY = originY,
        owner = ship,
        angle = angle,
        distance = 0,
        age = 0,
        shot = { hit = false },
        vx = vx,
        vy = vy,
        speed = speed,
        lifetime = life,
        baseLifetime = life,
        homing = spec.homing == true,
        homingTurnRate = spec.homingTurnRate or math.rad(190),
        homingMode = spec.homingMode or "nearest",
        homingTarget = spec.target,
        damage = spec.damage or 24,
        interceptProjectiles = spec.interceptProjectiles,
        hitShots = spec.interceptProjectiles and {} or nil,
        fireMode = "projectile",
        style = spec.style or "homing_dart",
        impactStyle = spec.impactStyle or "scatter_ring",
        impactSfx = spec.impactSfx or "impact",
    }
    if spec.sfx and spec.sfx ~= "" then
        Sfx.play(spec.sfx, spec.sfxPitch or 1.25)
    end
end

function Companions.getDroneBayKey(wCfg, idx, slotTag)
    local prefix = slotTag or "s"
    if wCfg then
        if wCfg.slotId then
            return prefix .. "_" .. tostring(wCfg.slotId)
        end
        if wCfg.moduleId then
            return prefix .. "_" .. tostring(wCfg.moduleId)
        end
        if wCfg.defId then
            return prefix .. "_" .. tostring(wCfg.defId) .. "_" .. tostring(idx or 1)
        end
    end
    return prefix .. "_" .. tostring(idx or 1)
end

function Companions:spawnDrone(ship, cfg, key)
    if not ship then return nil end
    local db = (cfg and cfg.droneBay) or cfg or {}
    local ownerKey = key or (cfg and cfg.defId) or "drone_bay"
    local maxCount = math.max(1, math.floor(db.maxCount or 3))

    local existingIndices = {}
    for i, d in ipairs(self.drones) do
        if d.ownerKey == ownerKey then
            existingIndices[#existingIndices + 1] = i
        end
    end
    while #existingIndices >= maxCount do
        local removeIdx = table.remove(existingIndices, 1)
        local removed = table.remove(self.drones, removeIdx)
        if removed then
            pushExplosion(self, removed.x, removed.y, 18, 0.35, 0.85, 1.0, 0.20)
        end
        for j = 1, #existingIndices do
            existingIndices[j] = existingIndices[j] - 1
        end
    end

    local id = self.nextId
    self.nextId = id + 1
    local slotAngle = ((id - 1) * (tau / maxCount)) % tau
    local sx = wrapCoord(ship.x + math.sin(slotAngle) * 28, Arena.width)
    local sy = wrapCoord(ship.y - math.cos(slotAngle) * 28, Arena.height)
    local maxArmor = math.max(1, db.armor or 180)
    local drone = {
        id = id,
        ownerKey = ownerKey,
        x = sx,
        y = sy,
        vx = ship.vx or 0,
        vy = ship.vy or 0,
        angle = ship.angle or 0,
        orbitPhase = slotAngle,
        orbitRadius = 56 + ((id % 2) * 14),
        radius = db.radius or 10,
        armor = maxArmor,
        maxArmor = maxArmor,
        fireInterval = math.max(0.1, db.fireInterval or 1.15),
        fireCooldown = 0.25,
        damage = db.damage or 32,
        projectileSpeed = db.projectileSpeed or 540,
        projectileRange = db.projectileRange or 440,
        homing = db.homing ~= false,
        homingTurnRate = db.homingTurnRate or math.rad(200),
        role = db.role or "assault",
        interceptRadius = db.interceptRadius or 200,
        interceptCooldown = math.max(0.05, db.interceptCooldown or 0.45),
        interceptDamage = db.interceptDamage or 1,
        interceptProjectiles = cfg and cfg.interceptProjectiles or nil,
        hitFlash = 0,
    }
    self.drones[#self.drones + 1] = drone
    pushExplosion(self, sx, sy, 22, 0.35, 0.90, 1.0, 0.22)
    return drone
end

local function collectDecoyPrimaryWeapons(build, dec)
    local source = (build and (build.primaryWeaponModules or build.primaryWeapons))
        or (dec and dec.primaryWeapons)
        or {}
    local out = {}
    for _, wCfg in ipairs(source) do
        if wCfg and (wCfg.weaponIndex or wCfg.fireMode)
            and wCfg.installed ~= false and not wCfg.disabled
            and wCfg.fireMode ~= "decoy" and wCfg.fireMode ~= "drone_bay"
            and not wCfg.decoy and not wCfg.droneBay then
            out[#out + 1] = wCfg
        end
    end
    return out
end

local function getDecoyWeaponInterval(turret, wCfg, def)
    local base = (wCfg and wCfg.fireInterval)
        or (def and def.fireInterval)
        or (turret and turret.fireInterval)
        or 0.18
    local cdMult = wCfg and ((wCfg.cooldownMult or 1) * (wCfg.manualCooldownMult or 1)) or 1
    return math.max(0.02, base * cdMult)
end

local function getDecoyWeaponRange(wCfg, def)
    local fireMode = (wCfg and wCfg.fireMode)
        or (def and def.fireMode)
        or (wCfg and wCfg.weaponIndex == 3 and "beam" or (wCfg and wCfg.weaponIndex == 2 and "rocket" or "projectile"))
    if fireMode == "beam" then
        return nil
    end
    local r = (wCfg and wCfg.projectileRange)
        or (def and def.projectileRange)
        or (wCfg and wCfg.mine and 260)
        or 520
    if wCfg and wCfg.charge and wCfg.charge.rangeMultMax then
        r = r * math.max(1, wCfg.charge.rangeMultMax)
    end
    return r
end

local function makeDecoyWeaponConfig(wCfg, dec)
    local copy = {}
    for k, v in pairs(wCfg) do
        copy[k] = v
    end
    copy.damageMult = (wCfg.damageMult or 1.0) * (dec.damageMult or 0.5)
    copy.batteryCost = 0
    copy.interceptProjectiles = copy.interceptProjectiles or dec.interceptProjectiles
    return copy
end

function Companions:spawnDecoy(ship, cfg, key, primaryWeapons)
    if not ship then return nil end
    local dc = (cfg and cfg.decoy) or cfg or {}
    local ownerKey = key or (cfg and cfg.defId) or "decoy"
    local maxActive = math.max(1, math.floor(dc.maxActive or 1))

    local sameIndices = {}
    for i, d in ipairs(self.decoys) do
        if d.ownerKey == ownerKey then
            sameIndices[#sameIndices + 1] = i
        end
    end
    while #sameIndices >= maxActive do
        local removeIdx = table.remove(sameIndices, 1)
        local removed = table.remove(self.decoys, removeIdx)
        if removed then
            removed.dead = true
            pushExplosion(self, removed.x, removed.y, 28, 0.25, 0.92, 1.0, 0.24)
        end
        for j = 1, #sameIndices do
            sameIndices[j] = sameIndices[j] - 1
        end
    end

    local id = self.nextId
    self.nextId = id + 1
    local shipAngle = ship.angle or 0
    local sx = clamp(ship.x + math.sin(shipAngle) * 26, 50, Arena.width - 50)
    local sy = clamp(ship.y - math.cos(shipAngle) * 26, 50, Arena.height - 50)
    local gx, gy = pickRoamGoal(self.rng, sx, sy)
    local maxArmor = math.max(1, dc.armor or 350)
    local decoy = setmetatable({
        id = id,
        ownerKey = ownerKey,
        chassisId = ship.chassisId or "striker",
        x = sx,
        y = sy,
        vx = math.sin(shipAngle) * 160,
        vy = -math.cos(shipAngle) * 160,
        wrapVx = 0,
        wrapVy = 0,
        angle = shipAngle,
        radius = dc.radius or ship.radius or 23,
        armor = maxArmor,
        maxArmor = maxArmor,
        age = 0,
        duration = math.max(0.5, dc.duration or 8.0),
        aggroRadius = dc.aggroRadius or 1200,
        roamSpeed = dc.roamSpeed or 220,
        goalX = gx,
        goalY = gy,
        goalTimer = 2.0,
        canAttack = dc.canAttack ~= false,
        damageMult = math.max(0, dc.damageMult ~= nil and dc.damageMult or 0.5),
        primaryWeapons = primaryWeapons,
        weaponStates = {},
        attackInterval = math.max(0.08, dc.attackInterval or 0.55),
        attackCooldown = 0.25,
        attackDamage = dc.attackDamage or 25,
        projectileSpeed = dc.projectileSpeed or 620,
        projectileRange = dc.projectileRange or 420,
        interceptProjectiles = cfg and cfg.interceptProjectiles or nil,
        hitFlash = 0,
        dead = false,
    }, decoyMt)
    self.decoys[#self.decoys + 1] = decoy
    pushExplosion(self, sx, sy, 34, 0.25, 0.92, 1.0, 0.26)
    return decoy
end

function Companions:getAggroTarget(ship, fromX, fromY)
    local best, bestDistSq = nil, math.huge
    for _, decoy in ipairs(self.decoys) do
        if not decoy:isDestroyed() then
            local dx = decoy.x - (fromX or decoy.x)
            local dy = decoy.y - (fromY or decoy.y)
            local dSq = dx * dx + dy * dy
            local aggroR = decoy.aggroRadius or 1200
            if dSq <= aggroR * aggroR and dSq < bestDistSq then
                best, bestDistSq = decoy, dSq
            end
        end
    end
    return best or ship
end

function Companions:getDamageableTargets()
    local targets = {}
    for _, drone in ipairs(self.drones) do
        if (drone.armor or 0) > 0 then
            targets[#targets + 1] = {
                kind = "drone",
                entity = drone,
                x = drone.x,
                y = drone.y,
                radius = drone.radius or 10,
                isCompanion = true,
            }
        end
    end
    for _, decoy in ipairs(self.decoys) do
        if not decoy:isDestroyed() then
            targets[#targets + 1] = {
                kind = "decoy",
                entity = decoy,
                x = decoy.x,
                y = decoy.y,
                radius = decoy.radius or 23,
                isCompanion = true,
            }
        end
    end
    return targets
end

function Companions:damageTarget(entity, amount)
    if not entity or (entity.armor or 0) <= 0 then return false end
    local dmg = math.max(0, amount or 0)
    if dmg <= 0 then return false end
    entity.armor = math.max(0, (entity.armor or 0) - dmg)
    entity.hitFlash = 0.14
    if entity.armor <= 0 then
        entity.dead = true
        pushExplosion(self, entity.x, entity.y, (entity.radius or 12) * 2.4, 0.32, 0.88, 1.0, 0.28)
        Sfx.play("impact")
        return true
    end
    return false
end

function Companions:update(dt, ship, turret, enemies, camera, width, height, build)
    dt = math.max(0, dt or 0)
    if dt <= 0 then return end

    for i = #self.explosions, 1, -1 do
        local ex = self.explosions[i]
        ex.age = ex.age + dt
        if ex.age >= ex.lifetime then
            table.remove(self.explosions, i)
        end
    end
    self.interceptBeams = self.interceptBeams or {}
    for i = #self.interceptBeams, 1, -1 do
        local ib = self.interceptBeams[i]
        ib.age = ib.age + dt
        if ib.age >= ib.lifetime then
            table.remove(self.interceptBeams, i)
        end
    end

    for id, cd in pairs(self.beamHitCooldowns) do
        local nxt = cd - dt
        self.beamHitCooldowns[id] = nxt > 0 and nxt or nil
    end

    local shipAlive = ship and not (ship.isDestroyed and ship:isDestroyed())
    -- Scan build weapons for drone bay spawners (works identically on primary or secondary via Rigs)
    local activeSpawnerKeys = {}
    if build and shipAlive then
        local function processWeaponList(list, slotTag)
            for idx, wCfg in ipairs(list or {}) do
                if wCfg and wCfg.droneBay then
                    local db = wCfg.droneBay
                    local key = Companions.getDroneBayKey(wCfg, idx, slotTag)
                    activeSpawnerKeys[key] = true
                    if db.autoDeploy ~= false then
                        local count = 0
                        for _, d in ipairs(self.drones) do
                            if d.ownerKey == key and not d.dead and (d.armor or 0) > 0 then
                                count = count + 1
                            end
                        end
                        local maxCount = math.max(1, math.floor(db.maxCount or 3))
                        local interval = math.max(0.25, db.spawnInterval or 5.0)
                        local spawner = self.spawners[key]
                        if not spawner then
                            spawner = { timer = 0 }
                            self.spawners[key] = spawner
                        end
                        if count < maxCount then
                            spawner.timer = spawner.timer + dt
                            while spawner.timer >= interval and count < maxCount do
                                spawner.timer = spawner.timer - interval
                                self:spawnDrone(ship, wCfg, key)
                                count = count + 1
                            end
                            if count >= maxCount then
                                spawner.timer = 0
                            end
                        else
                            spawner.timer = 0
                        end
                    end
                end
            end
        end
        processWeaponList(build.primaryWeaponModules or build.primaryWeapons, "p")
        processWeaponList(build.secondaryWeaponModules or build.secondaryWeapons, "s")
        processWeaponList(build.defenseDroneBays, "d")
    end
    for key in pairs(self.spawners) do
        if not activeSpawnerKeys[key] then
            self.spawners[key] = nil
        end
    end

    -- Update autonomous drones
    for i = #self.drones, 1, -1 do
        local d = self.drones[i]
        if (d.armor or 0) <= 0 or d.dead then
            table.remove(self.drones, i)
        else
            d.hitFlash = math.max(0, (d.hitFlash or 0) - dt)
            d.orbitPhase = (d.orbitPhase + dt * 1.15) % tau
            if ship then
                local aw, ah = Arena.width, Arena.height
                local tx = wrapCoord(ship.x + math.cos(d.orbitPhase) * d.orbitRadius, aw)
                local ty = wrapCoord(ship.y + math.sin(d.orbitPhase) * d.orbitRadius, ah)
                local dx = wrappedDelta(tx - d.x, aw)
                local dy = wrappedDelta(ty - d.y, ah)
                local dist = math.sqrt(dx * dx + dy * dy)
                local desiredSpeed = math.min(360, dist * 4.8)
                local dvx = dist > 1e-3 and (dx / dist) * desiredSpeed or 0
                local dvy = dist > 1e-3 and (dy / dist) * desiredSpeed or 0
                local blend = math.min(1, dt * 7.5)
                d.vx = (d.vx or 0) + (dvx - (d.vx or 0)) * blend
                d.vy = (d.vy or 0) + (dvy - (d.vy or 0)) * blend
                d.x = wrapCoord(d.x + d.vx * dt, aw)
                d.y = wrapCoord(d.y + d.vy * dt, ah)
            end

            d.fireCooldown = math.max(0, (d.fireCooldown or 0) - dt)
            if d.role == "defense" then
                local bestShot, bestDistSq = nil, (d.interceptRadius or 200) ^ 2
                local eFire = enemies and enemies.fire
                if eFire and eFire.shots then
                    for _, shot in ipairs(eFire.shots) do
                        if shot and not shot.spent and not shot.harmless and shot.destructible ~= false then
                            local sdx, sdy = shot.x - d.x, shot.y - d.y
                            local dSq = sdx * sdx + sdy * sdy
                            if dSq <= bestDistSq then
                                bestShot, bestDistSq = shot, dSq
                            end
                        end
                    end
                end
                if bestShot then
                    local aimAngle = math.atan2(bestShot.x - d.x, -(bestShot.y - d.y))
                    d.angle = turnToward(d.angle or 0, aimAngle, tau * 2.4, dt)
                    if d.fireCooldown <= 0 then
                        local sx, sy = bestShot.x, bestShot.y
                        eFire:damageShot(bestShot, d.interceptDamage or 1, sx, sy)
                        self.interceptBeams[#self.interceptBeams + 1] = {
                            x1 = d.x, y1 = d.y, x2 = sx, y2 = sy,
                            age = 0, lifetime = 0.14,
                        }
                        if Sfx.playShort then
                            Sfx.playShort("laser", 0.3, 1.55, 0.06)
                        else
                            Sfx.play("laser", 1.55)
                        end
                        d.fireCooldown = d.interceptCooldown or 0.45
                    end
                elseif (d.vx or 0) ^ 2 + (d.vy or 0) ^ 2 > 100 then
                    local moveAngle = math.atan2(d.vx, -d.vy)
                    d.angle = turnToward(d.angle or 0, moveAngle, tau, dt)
                end
            else
            local target = enemies and findNearestEnemyTarget(enemies, d.x, d.y, (d.projectileRange or 440) * 1.15, camera, width, height) or nil
            if target then
                local aimAngle = math.atan2(target.x - d.x, -(target.y - d.y))
                d.angle = turnToward(d.angle or 0, aimAngle, tau * 1.2, dt)
                if d.fireCooldown <= 0 and turret then
                    fireCompanionProjectile(turret, ship, d.x, d.y, d.angle, {
                        speed = d.projectileSpeed,
                        range = d.projectileRange,
                        damage = d.damage,
                        homing = d.homing,
                        homingTurnRate = d.homingTurnRate,
                        homingMode = "nearest",
                        target = target,
                        interceptProjectiles = d.interceptProjectiles,
                        style = "homing_dart",
                        sfx = "missile",
                        sfxPitch = 1.35,
                    })
                    d.fireCooldown = d.fireInterval
                end
            elseif (d.vx or 0) ^ 2 + (d.vy or 0) ^ 2 > 100 then
                local moveAngle = math.atan2(d.vx, -d.vy)
                d.angle = turnToward(d.angle or 0, moveAngle, tau, dt)
            end
            end
        end
    end

    -- Update hologram decoys
    for i = #self.decoys, 1, -1 do
        local dec = self.decoys[i]
        dec.age = (dec.age or 0) + dt
        dec.hitFlash = math.max(0, (dec.hitFlash or 0) - dt)
        if dec.dead or (dec.armor or 0) <= 0 or dec.age >= (dec.duration or 8.0) then
            dec.dead = true
            if turret and turret.stopBeamsForShooter then
                turret:stopBeamsForShooter(dec)
            end
            pushExplosion(self, dec.x, dec.y, 26, 0.25, 0.92, 1.0, 0.22)
            table.remove(self.decoys, i)
        else
            dec.goalTimer = (dec.goalTimer or 0) - dt
            local gx, gy = dec.goalX or dec.x, dec.goalY or dec.y
            local dx, dy = gx - dec.x, gy - dec.y
            if dec.goalTimer <= 0 or (dx * dx + dy * dy) < 36 * 36 then
                dec.goalX, dec.goalY = pickRoamGoal(self.rng, dec.x, dec.y)
                dec.goalTimer = 2.0 + self.rng() * 1.2
                dx, dy = dec.goalX - dec.x, dec.goalY - dec.y
            end
            local dist = math.sqrt(dx * dx + dy * dy)
            local spd = dec.roamSpeed or 220
            local dvx = dist > 1e-3 and (dx / dist) * spd or 0
            local dvy = dist > 1e-3 and (dy / dist) * spd or 0
            local blend = math.min(1, dt * 4.2)
            dec.vx = (dec.vx or 0) + (dvx - (dec.vx or 0)) * blend
            dec.vy = (dec.vy or 0) + (dvy - (dec.vy or 0)) * blend
            dec.x = clamp(dec.x + dec.vx * dt, 40, Arena.width - 40)
            dec.y = clamp(dec.y + dec.vy * dt, 40, Arena.height - 40)

            -- Attack using the player's current primary weapon(s) at decoy.damageMult
            local attacked = false
            if dec.canAttack == true and turret and enemies then
                local primaryList = collectDecoyPrimaryWeapons(build, dec)
                if #primaryList > 0 then
                    local maxRange = 0
                    local hasUnlimited = false
                    for _, wCfg in ipairs(primaryList) do
                        local def = (wCfg.defId and ModulesData.get(wCfg.defId))
                            or (wCfg.weaponIndex and ModulesData.getByWeaponIndex(wCfg.weaponIndex))
                            or nil
                        local wRange = getDecoyWeaponRange(wCfg, def)
                        if wRange == nil then
                            hasUnlimited = true
                        elseif wRange > maxRange then
                            maxRange = wRange
                        end
                    end
                    local searchRange = nil
                    if not hasUnlimited then
                        searchRange = maxRange
                    end
                    local target, targetDist = findNearestEnemyTarget(enemies, dec.x, dec.y, searchRange, camera, width, height)
                    local aimAngle = nil
                    if target then
                        aimAngle = math.atan2(target.x - dec.x, -(target.y - dec.y))
                        dec.angle = turnToward(dec.angle or 0, aimAngle, tau * 2.2, dt)
                        attacked = true
                    end

                    dec.weaponStates = dec.weaponStates or {}
                    for idx, wCfg in ipairs(primaryList) do
                        local def = (wCfg.defId and ModulesData.get(wCfg.defId))
                            or (wCfg.weaponIndex and ModulesData.getByWeaponIndex(wCfg.weaponIndex))
                            or nil
                        local wKey = wCfg.slotId or wCfg.moduleId or wCfg.defId or ("p_" .. idx)
                        local st = dec.weaponStates[wKey]
                        if not st then
                            st = { cooldown = 0.25, chargeTime = 0, charging = false, ammo = nil }
                            dec.weaponStates[wKey] = st
                        end
                        st.cooldown = math.max(0, (st.cooldown or 0) - dt)

                        if wCfg.ammo then
                            local maxAmmo = math.max(1, wCfg.ammo.max or 1)
                            local recIv = math.max(0.02, wCfg.ammo.rechargeInterval or 1.0)
                            if not st.ammo then
                                st.ammo = { count = maxAmmo, max = maxAmmo, rechargeInterval = recIv, rechargeTimer = 0 }
                            else
                                st.ammo.max = maxAmmo
                                st.ammo.rechargeInterval = recIv
                                if st.ammo.count > st.ammo.max then st.ammo.count = st.ammo.max end
                            end
                            if st.ammo.count < st.ammo.max then
                                st.ammo.rechargeTimer = st.ammo.rechargeTimer + dt
                                while st.ammo.rechargeTimer >= st.ammo.rechargeInterval and st.ammo.count < st.ammo.max do
                                    st.ammo.rechargeTimer = st.ammo.rechargeTimer - st.ammo.rechargeInterval
                                    st.ammo.count = st.ammo.count + 1
                                end
                                if st.ammo.count >= st.ammo.max then
                                    st.ammo.rechargeTimer = 0
                                end
                            else
                                st.ammo.rechargeTimer = 0
                            end
                        else
                            st.ammo = nil
                        end

                        local wRange = getDecoyWeaponRange(wCfg, def)
                        local inRange = target ~= nil and (wRange == nil or (targetDist or 0) <= wRange)
                        local aimed = target ~= nil and aimAngle ~= nil and math.abs(shortestAngleDiff(dec.angle or 0, aimAngle)) <= math.rad(18)

                        if wCfg.charge then
                            local maxTime = math.max(0.05, wCfg.charge.maxTime or 1.5)
                            if inRange and st.cooldown <= 0 then
                                st.charging = true
                                st.chargeTime = math.min(maxTime, (st.chargeTime or 0) + dt)
                                if st.chargeTime >= maxTime and aimed then
                                    turret:fire(dec, target.x, target.y, enemies, 1, camera, width, height,
                                        makeDecoyWeaponConfig(wCfg, dec), {
                                            weapon = wCfg.weaponIndex,
                                            angle = dec.angle,
                                            free = true,
                                            chargeRatio = 1.0,
                                            isCompanion = true,
                                            followShooterAngle = true,
                                            targetEntity = target,
                                        })
                                    st.chargeTime = 0
                                    st.charging = false
                                    st.cooldown = getDecoyWeaponInterval(turret, wCfg, def)
                                end
                            elseif not inRange then
                                st.charging = false
                                st.chargeTime = 0
                            end
                        elseif inRange and aimed and st.cooldown <= 0 then
                            if not st.ammo or st.ammo.count >= 1 then
                                local fired = turret:fire(dec, target.x, target.y, enemies, 1, camera, width, height,
                                    makeDecoyWeaponConfig(wCfg, dec), {
                                        weapon = wCfg.weaponIndex,
                                        angle = dec.angle,
                                        free = true,
                                        isCompanion = true,
                                        followShooterAngle = true,
                                        targetEntity = target,
                                    })
                                if fired ~= nil then
                                    if st.ammo then
                                        st.ammo.count = math.max(0, st.ammo.count - 1)
                                        st.cooldown = math.max(0.02, wCfg.ammo.fireInterval or getDecoyWeaponInterval(turret, wCfg, def))
                                    else
                                        st.cooldown = getDecoyWeaponInterval(turret, wCfg, def)
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if not attacked and (dec.vx * dec.vx + dec.vy * dec.vy) > 64 then
                local moveAngle = math.atan2(dec.vx, -dec.vy)
                dec.angle = turnToward(dec.angle or 0, moveAngle, tau * 0.9, dt)
            end
        end
    end
end

function Companions:draw(time, _)
    local g = love.graphics
    if not g then return end
    local t = time or 0

    g.push("all")
    -- Hologram decoys
    for _, dec in ipairs(self.decoys) do
        local lifeFrac = math.max(0, math.min(1, 1 - (dec.age or 0) / math.max(0.1, dec.duration or 8.0)))
        local flicker = 0.62 + 0.14 * math.sin(t * 20 + (dec.id or 0))
        if (dec.hitFlash or 0) > 0 then
            flicker = math.min(1, flicker + 0.25)
        end

        g.setBlendMode("add")
        g.setColor(0.20, 0.88, 1.0, 0.16 * flicker)
        g.circle("fill", dec.x, dec.y, (dec.radius or 23) * 1.25)
        g.setLineWidth(1.4)
        g.setColor(0.32, 0.94, 1.0, 0.55 * flicker)
        g.arc("line", "open", dec.x, dec.y, (dec.radius or 23) + 6, -math.pi * 0.5, -math.pi * 0.5 + tau * lifeFrac)
        g.setBlendMode("alpha")

        Ship.drawChassis(dec.chassisId or "striker", dec.x, dec.y, dec.angle or 0, 1, t, {
            blinkAlpha = flicker,
            tint = { 0.25, 0.92, 1.0, 0.62 },
        })
    end

    -- Autonomous assault drones
    for _, d in ipairs(self.drones) do
        g.push()
        g.translate(d.x, d.y)
        g.rotate(d.angle or 0)

        local flashMix = (d.hitFlash or 0) > 0 and 0.6 or 0
        g.setBlendMode("add")
        g.setColor(0.20, 0.80, 1.0, 0.28)
        g.circle("fill", 0, 7, 4.2)
        g.setBlendMode("alpha")

        local isDef = d.role == "defense"
        local r = (isDef and 0.20 or 0.18) + 0.80 * flashMix
        local gr = (isDef and 0.92 or 0.68) + 0.08 * flashMix
        local b = (isDef and 0.68 or 0.94) + 0.06 * flashMix
        g.setColor(0.08, 0.18, 0.26, 0.95)
        g.polygon("fill", 0, -10, 8, 5, 3, 7, -3, 7, -8, 5)
        g.setLineWidth(1.5)
        g.setColor(r, gr, b, 0.95)
        g.polygon("line", 0, -10, 8, 5, 3, 7, -3, 7, -8, 5)
        g.setColor(0.75, 0.98, 1.0, 0.95)
        g.circle("fill", 0, -2, 2.2)
        g.pop()

        -- Compact armor bar when damaged
        if (d.maxArmor or 0) > 0 and (d.armor or d.maxArmor) < d.maxArmor then
            local bw, bh = 18, 3
            local bx, by = d.x - bw * 0.5, d.y + 13
            local frac = clamp((d.armor or 0) / d.maxArmor, 0, 1)
            g.setColor(0.08, 0.12, 0.16, 0.85)
            g.rectangle("fill", bx, by, bw, bh)
            g.setColor(0.32, 0.92, 0.62, 0.95)
            g.rectangle("fill", bx, by, bw * frac, bh)
        end
    end

    -- Defense drone intercept beams
    if self.interceptBeams and #self.interceptBeams > 0 then
        g.setBlendMode("add")
        for _, ib in ipairs(self.interceptBeams) do
            local a = math.max(0, 1 - ib.age / math.max(0.01, ib.lifetime))
            g.setLineWidth(4.5)
            g.setColor(0.24, 0.96, 0.72, 0.35 * a)
            g.line(ib.x1, ib.y1, ib.x2, ib.y2)
            g.setLineWidth(1.8)
            g.setColor(0.84, 1.0, 0.94, 0.95 * a)
            g.line(ib.x1, ib.y1, ib.x2, ib.y2)
        end
        g.setBlendMode("alpha")
    end

    -- Companion spawn/destruction rings
    if #self.explosions > 0 then
        g.setBlendMode("add")
        for _, ex in ipairs(self.explosions) do
            local p = clamp(ex.age / math.max(0.01, ex.lifetime), 0, 1)
            local a = 1 - p
            g.setLineWidth(1.8 * a + 0.4)
            g.setColor(ex.r, ex.g, ex.b, 0.78 * a)
            g.circle("line", ex.x, ex.y, 4 + (ex.radius or 24) * p)
        end
        g.setBlendMode("alpha")
    end
    g.pop()
end

function Companions:captureReplayState()
    local drones = {}
    for i, d in ipairs(self.drones) do
        drones[i] = {
            id = d.id,
            x = d.x, y = d.y, angle = d.angle,
            armor = d.armor, maxArmor = d.maxArmor,
            hitFlash = d.hitFlash or 0,
        }
    end
    local decoys = {}
    for i, dec in ipairs(self.decoys) do
        decoys[i] = {
            id = dec.id,
            chassisId = dec.chassisId,
            x = dec.x, y = dec.y, angle = dec.angle,
            radius = dec.radius,
            age = dec.age, duration = dec.duration,
            hitFlash = dec.hitFlash or 0,
        }
    end
    local explosions = {}
    for i, ex in ipairs(self.explosions) do
        explosions[i] = {
            x = ex.x, y = ex.y, radius = ex.radius,
            r = ex.r, g = ex.g, b = ex.b,
            age = ex.age, lifetime = ex.lifetime,
        }
    end
    return {
        drones = drones,
        decoys = decoys,
        explosions = explosions,
        arenaWidth = Arena.width,
        arenaHeight = Arena.height,
    }
end

function Companions.buildReplayProxy(s0, s1, alpha, dt)
    if not s0 then return nil end
    local t = alpha or 0
    local nextS = s1 or s0
    local step = math.max(0, dt or 0)
    local aw = s0.arenaWidth or Arena.width
    local ah = s0.arenaHeight or Arena.height

    local function indexById(list)
        local map = {}
        for _, item in ipairs(list or {}) do
            if item.id ~= nil then map[item.id] = item end
        end
        return map
    end

    local nextDrones = indexById(nextS.drones)
    local drones = {}
    for _, d0 in ipairs(s0.drones or {}) do
        local d1 = nextDrones[d0.id]
        if d1 then
            local diff = shortestAngleDiff(d0.angle or 0, d1.angle or d0.angle or 0)
            drones[#drones + 1] = {
                id = d0.id,
                x = lerpWrapped(d0.x, d1.x, aw, t),
                y = lerpWrapped(d0.y, d1.y, ah, t),
                angle = normalizeAngle((d0.angle or 0) + diff * t),
                armor = d0.armor,
                maxArmor = d0.maxArmor,
                hitFlash = math.max(0, (d0.hitFlash or 0) - step),
            }
        else
            drones[#drones + 1] = {
                id = d0.id,
                x = d0.x, y = d0.y, angle = d0.angle,
                armor = d0.armor, maxArmor = d0.maxArmor,
                hitFlash = math.max(0, (d0.hitFlash or 0) - step),
            }
        end
    end

    local nextDecoys = indexById(nextS.decoys)
    local decoys = {}
    for _, c0 in ipairs(s0.decoys or {}) do
        local c1 = nextDecoys[c0.id]
        if c1 then
            local diff = shortestAngleDiff(c0.angle or 0, c1.angle or c0.angle or 0)
            decoys[#decoys + 1] = {
                id = c0.id,
                chassisId = c0.chassisId,
                x = c0.x + (c1.x - c0.x) * t,
                y = c0.y + (c1.y - c0.y) * t,
                angle = normalizeAngle((c0.angle or 0) + diff * t),
                radius = c0.radius,
                age = c0.age + (c1.age - c0.age) * t,
                duration = c0.duration,
                hitFlash = math.max(0, (c0.hitFlash or 0) - step),
            }
        else
            decoys[#decoys + 1] = {
                id = c0.id,
                chassisId = c0.chassisId,
                x = c0.x, y = c0.y, angle = c0.angle,
                radius = c0.radius,
                age = (c0.age or 0) + step,
                duration = c0.duration,
                hitFlash = math.max(0, (c0.hitFlash or 0) - step),
            }
        end
    end

    local explosions = {}
    for _, ex in ipairs(s0.explosions or {}) do
        local age = (ex.age or 0) + step
        if age < (ex.lifetime or 0.24) then
            explosions[#explosions + 1] = {
                x = ex.x, y = ex.y, radius = ex.radius,
                r = ex.r, g = ex.g, b = ex.b,
                age = age, lifetime = ex.lifetime,
            }
        end
    end

    return setmetatable({
        drones = drones,
        decoys = decoys,
        explosions = explosions,
    }, Companions)
end

return Companions
