local Arena = require("src.core.arena")
local Sfx = require("src.audio.sfx")
local ModulesData = require("src.data.modules_data")
local ModuleEffects = require("src.data.module_effects")
local Units = require("src.core.units")
local Turret = {}
Turret.__index = Turret
local tau = 2 * math.pi
local muzzleLength = 22
local rocketMaxBend = 38
local beamLifetime = 0.10
local beamImpactLifetime = 0.22
local explosionColors = { glow = { 0.141, 0.549, 1.0 }, ring = { 0.220, 0.863, 1.0 }, core = { 0.933, 0.984, 1.0 } }
local beamImpactColors = { glow = {0.12, 0.68, 1}, ring = {0.30, 0.92, 1}, core = {0.83, 0.98, 1} }

local salvoEmberColors = {
    { 0.933, 0.984, 1.0 },
    { 0.220, 0.863, 1.0 },
    { 0.36, 0.68, 1.0 },
}

local maxBeamParticles = 220
local beamParticleColors = {
    { 1.0, 1.0, 1.0 },
    { 0.85, 0.98, 1.0 },
    { 0.220, 0.863, 1.0 },
    { 0.141, 0.549, 1.0 },
}

local function compareByT(a, b)
    return a.t < b.t
end

local function swapRemove(list, i)
    local n = #list
    list[i] = list[n]
    list[n] = nil
end

local function setWeaponCooldown(turret, key, value)
    local cds = turret.weaponCooldowns
    local keys = turret.weaponCooldownKeys
    if not keys then
        keys = {}
        turret.weaponCooldownKeys = keys
    end
    if cds[key] == nil then
        keys[#keys + 1] = key
    end
    cds[key] = value
end

local function tickWeaponCooldowns(turret, dt, eps)
    local cds = turret.weaponCooldowns
    local keys = turret.weaponCooldownKeys
    if not cds or not keys then return end
    for i = #keys, 1, -1 do
        local key = keys[i]
        local cd = cds[key]
        if cd == nil then
            swapRemove(keys, i)
        else
            local nextCd = cd - dt
            if nextCd <= eps then
                cds[key] = nil
                swapRemove(keys, i)
            else
                cds[key] = nextCd
            end
        end
    end
end

local function emberHash(idx)
    local v = math.sin(idx * 12.9898 + 78.233) * 43758.5453
    return v - math.floor(v)
end

local function recordRocketTrail(missile, maxPoints)
    missile.trail = missile.trail or {}
    local trail = missile.trail
    local n = #trail
    if n == 0 then
        trail[1] = { x = missile.x, y = missile.y }
        return
    end
    local last = trail[n]
    local dx, dy = missile.x - last.x, missile.y - last.y
    if dx * dx + dy * dy >= 16 then
        trail[n + 1] = { x = missile.x, y = missile.y }
        if #trail > (maxPoints or 16) then
            table.remove(trail, 1)
        end
    end
end

local function spawnSalvoEmber(turret, x, y, dx, dy, speed, isBurst)
    turret.salvoEmbers = turret.salvoEmbers or {}
    turret.emberSeq = (turret.emberSeq or 0) + 1
    local seq = turret.emberSeq
    local h1, h2, h3, h4 = emberHash(seq * 4 + 1), emberHash(seq * 4 + 2), emberHash(seq * 4 + 3), emberHash(seq * 4 + 4)
    local px, py = -dy, dx
    local sx, sy, vx, vy, life
    if isBurst then
        local ang = h1 * tau
        local spd = 45 + h2 * 85
        sx, sy = x + math.cos(ang) * (2 + h3 * 6), y + math.sin(ang) * (2 + h3 * 6)
        vx, vy = math.cos(ang) * spd, math.sin(ang) * spd
        life = 0.28 + h4 * 0.20
    else
        local side = (seq % 2 == 0) and 1 or -1
        local latOff = side * (2.0 + h1 * 5.0)
        local backOff = 5.0 + h2 * 8.0
        local latSpd = side * (20 + h3 * 38)
        local backSpd = (speed or 300) * (0.08 + h4 * 0.07)
        sx = x - dx * backOff + px * latOff
        sy = y - dy * backOff + py * latOff
        vx = px * latSpd - dx * backSpd
        vy = py * latSpd - dy * backSpd
        life = 0.24 + h3 * 0.22
    end
    local col = salvoEmberColors[((seq - 1) % #salvoEmberColors) + 1]
    turret.salvoEmbers[#turret.salvoEmbers + 1] = {
        x = sx, y = sy, vx = vx, vy = vy,
        drag = 3.2, age = 0, lifetime = life,
        size = 1.0 + h2 * 1.1,
        r = col[1], g = col[2], b = col[3],
    }
end

local function updateSalvoEmbers(turret, dt)
    local embers = turret.salvoEmbers
    if not embers or dt <= 0 then return end
    for i = #embers, 1, -1 do
        local e = embers[i]
        e.age = e.age + dt
        if e.age >= e.lifetime then
            table.remove(embers, i)
        else
            local damp = math.exp(-e.drag * dt)
            e.vx = e.vx * damp
            e.vy = e.vy * damp
            e.x = e.x + e.vx * dt
            e.y = e.y + e.vy * dt
        end
    end
end

local function spawnBeamParticle(turret, x, y, vx, vy, dx, dy, life, size, streak, drag, col, seed)
    turret.beamParticles = turret.beamParticles or {}
    local list = turret.beamParticles
    if #list >= maxBeamParticles then
        table.remove(list, 1)
    end
    list[#list + 1] = {
        x = x, y = y, vx = vx, vy = vy,
        dx = dx, dy = dy,
        drag = drag, age = 0, lifetime = life,
        size = size, streak = streak, seed = seed,
        r = col[1], g = col[2], b = col[3],
    }
end

local function emitBeamSegmentParticles(turret, bx, by, endX, endY, dx, dy, hitX, hitY, count, isImpactTick)
    local segDx, segDy = endX - bx, endY - by
    local len = math.sqrt(segDx * segDx + segDy * segDy)
    if len < 4 then return end
    local udx, udy = segDx / len, segDy / len
    local px, py = -udy, udx
    local total = count or 0
    for _ = 1, total do
        turret.beamParticleSeq = (turret.beamParticleSeq or 0) + 1
        local seq = turret.beamParticleSeq
        local h1 = emberHash(seq * 5 + 1)
        local h2 = emberHash(seq * 5 + 2)
        local h3 = emberHash(seq * 5 + 3)
        local h4 = emberHash(seq * 5 + 4)
        local h5 = emberHash(seq * 5 + 5)
        local side = (seq % 2 == 0) and 1 or -1
        local col = beamParticleColors[((seq - 1) % #beamParticleColors) + 1]
        if h5 < 0.65 then
            local dist = 8 + h1 * math.max(1, len - 8)
            local latOff = side * (2.5 + h2 * 7.0)
            local sx = bx + udx * dist + px * latOff
            local sy = by + udy * dist + py * latOff
            local fwdSpd = 75 + h3 * 155
            local latSpd = side * (28 + h4 * 68)
            local vx = udx * fwdSpd + px * latSpd
            local vy = udy * fwdSpd + py * latSpd
            spawnBeamParticle(turret, sx, sy, vx, vy, udx, udy,
                0.18 + h4 * 0.20, 0.85 + h2 * 0.95, 3.8 + h3 * 5.0, 3.5, col, h1)
        elseif h5 < 0.90 then
            local dist = 10 + h1 * math.max(1, len - 10)
            local latOff = side * (4.0 + h2 * 12.0)
            local sx = bx + udx * dist + px * latOff
            local sy = by + udy * dist + py * latOff
            local fwdSpd = 18 + h3 * 52
            local latSpd = side * (18 + h4 * 46)
            local vx = udx * fwdSpd + px * latSpd
            local vy = udy * fwdSpd + py * latSpd
            spawnBeamParticle(turret, sx, sy, vx, vy, udx, udy,
                0.24 + h4 * 0.22, 0.75 + h2 * 0.85, 0, 2.6, col, h2)
        else
            local dist = 4 + h1 * math.min(18, len * 0.35)
            local cone = (h2 * 2 - 1) * 0.45
            local c, s = math.cos(cone), math.sin(cone)
            local cdx, cdy = udx * c - udy * s, udx * s + udy * c
            local spd = 130 + h3 * 150
            local jit = (h4 - 0.5) * 4
            local sx = bx + udx * dist + px * jit
            local sy = by + udy * dist + py * jit
            spawnBeamParticle(turret, sx, sy, cdx * spd, cdy * spd, cdx, cdy,
                0.14 + h4 * 0.12, 0.80 + h2 * 0.70, 4.0 + h3 * 4.0, 4.0, beamParticleColors[1], h3)
        end
    end
    if isImpactTick and hitX and hitY then
        for k = 1, 3 do
            turret.beamParticleSeq = (turret.beamParticleSeq or 0) + 1
            local seq = turret.beamParticleSeq
            local h1 = emberHash(seq * 5 + 1)
            local h2 = emberHash(seq * 5 + 2)
            local h3 = emberHash(seq * 5 + 3)
            local h4 = emberHash(seq * 5 + 4)
            local spread = (h1 * 2 - 1) * 1.3
            local c, s = math.cos(spread), math.sin(spread)
            local bxDir, byDir = -udx, -udy
            local sdx, sdy = bxDir * c - byDir * s, bxDir * s + byDir * c
            local spd = 85 + h2 * 155
            local col = (k % 2 == 1) and beamParticleColors[1] or beamParticleColors[3]
            spawnBeamParticle(turret, hitX, hitY, sdx * spd, sdy * spd, sdx, sdy,
                0.15 + h3 * 0.15, 0.9 + h4 * 0.8, 3.5 + h2 * 4.5, 3.8, col, h4)
        end
    end
end

local function updateBeamParticles(turret, dt)
    local particles = turret.beamParticles
    if not particles or dt <= 0 then return end
    for i = #particles, 1, -1 do
        local p = particles[i]
        p.age = p.age + dt
        if p.age >= p.lifetime then
            table.remove(particles, i)
        else
            local damp = math.exp(-(p.drag or 3.2) * dt)
            p.vx = p.vx * damp
            p.vy = p.vy * damp
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
        end
    end
end

local maxDustParticles = 160
local homingLaunch = {
    ejectHalfAngle = math.rad(120),
    ejectSpeedMin = 170,
    ejectSpeedMax = 250,
    ejectDrag = 6.0,
    ejectDuration = 0.20,
    facingTurnRate = 7.0,
    shipVelocityInherit = 0.5,
    ignitionSpeedFrac = 0.35,
    boostAccelTime = 0.18,
    boostTurnMult = 2.4,
    boostDuration = 0.35,
    exhaustInterval = 0.03,
    trailPoints = 12,
    dustCount = 7,
    cursorPriorityRadius = 100,
}

local function spawnLaunchDust(turret, x, y, dirX, dirY, count)
    turret.dustParticles = turret.dustParticles or {}
    local list = turret.dustParticles
    local total = count or homingLaunch.dustCount
    local backX, backY = -(dirX or 0), -(dirY or -1)
    for _ = 1, total do
        if #list >= maxDustParticles then
            table.remove(list, 1)
        end
        turret.dustSeq = (turret.dustSeq or 0) + 1
        local seq = turret.dustSeq
        local h1 = emberHash(seq * 5 + 101)
        local h2 = emberHash(seq * 5 + 102)
        local h3 = emberHash(seq * 5 + 103)
        local h4 = emberHash(seq * 5 + 104)
        local h5 = emberHash(seq * 5 + 105)
        local rot = (h1 * 2 - 1) * 1.5
        local c, s = math.cos(rot), math.sin(rot)
        local ux = backX * c - backY * s
        local uy = backX * s + backY * c
        local px, py = -uy, ux
        local spd = 22 + h2 * 58
        local off = 1 + h3 * 4
        local lat = (h5 - 0.5) * 4
        local shade = 0.62 + h4 * 0.20
        list[#list + 1] = {
            x = x + ux * off + px * lat,
            y = y + uy * off + py * lat,
            vx = ux * spd,
            vy = uy * spd,
            drag = 4.5,
            age = 0,
            lifetime = 0.38 + h3 * 0.30,
            size = 1.4 + h5 * 1.6,
            grow = 1.0 + h2 * 1.4,
            alpha = 0.20 + h4 * 0.16,
            r = shade,
            g = shade + 0.03,
            b = shade + 0.08,
        }
    end
end

local function updateDustParticles(turret, dt)
    local dust = turret.dustParticles
    if not dust or dt <= 0 then return end
    for i = #dust, 1, -1 do
        local p = dust[i]
        p.age = p.age + dt
        if p.age >= p.lifetime then
            table.remove(dust, i)
        else
            local damp = math.exp(-(p.drag or 4.5) * dt)
            p.vx = p.vx * damp
            p.vy = p.vy * damp
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
        end
    end
end

local function isHomingTargetAlive(tgt)
    return tgt ~= nil and not (tgt.dead or (tgt.part and tgt.part.destroyed) or (tgt.hp ~= nil and tgt.hp <= 0))
end

local function resolveHomingTarget(missile, enemies)
    if missile.homingTargetBossId then
        local boss = enemies and enemies.bosses and enemies.bosses.getPrimaryBoss and enemies.bosses:getPrimaryBoss()
        if boss and enemies.bosses.getActiveColliders then
            for _, c in ipairs(enemies.bosses:getActiveColliders()) do
                if c.id == missile.homingTargetBossId and c.hittable ~= false and not (c.part and c.part.destroyed) then
                    missile.homingTarget = c
                    return c
                end
            end
        end
        missile.homingTarget = nil
        missile.homingTargetBossId = nil
        missile.cruiseAngle = nil
        return nil
    elseif missile.homingTarget then
        if isHomingTargetAlive(missile.homingTarget) then
            return missile.homingTarget
        end
        missile.homingTarget = nil
        missile.cruiseAngle = nil
        return nil
    end
    return nil
end

local function steerToward(missile, desired, maxTurn)
    local curAngle = math.atan2(missile.vx, -missile.vy)
    local diff = (desired - curAngle + math.pi) % tau - math.pi
    local newAngle = curAngle + math.max(-maxTurn, math.min(maxTurn, diff))
    missile.vx = math.sin(newAngle) * missile.speed
    missile.vy = -math.cos(newAngle) * missile.speed
    missile.angle = newAngle
end

local function updateHomingLaunch(turret, missile, flightTime, enemies)
    if flightTime <= 0 then return end
    local tgt = resolveHomingTarget(missile, enemies)
    local desired = tgt and math.atan2(tgt.x - missile.x, -(tgt.y - missile.y)) or missile.cruiseAngle
    if missile.launchPhase == "eject" then
        local damp = math.exp(-homingLaunch.ejectDrag * flightTime)
        local nvx = missile.vx * damp
        local nvy = missile.vy * damp
        missile.x = missile.x + (missile.vx + nvx) * 0.5 * flightTime
        missile.y = missile.y + (missile.vy + nvy) * 0.5 * flightTime
        missile.vx, missile.vy = nvx, nvy
        missile.speed = math.max(1e-3, math.sqrt(nvx * nvx + nvy * nvy))
        missile.distance = missile.distance + missile.speed * flightTime
        if desired and missile.facingAngle then
            local diff = (desired - missile.facingAngle + math.pi) % tau - math.pi
            local maxTurn = homingLaunch.facingTurnRate * flightTime
            missile.facingAngle = (missile.facingAngle + math.max(-maxTurn, math.min(maxTurn, diff))) % tau
        end
        missile.launchAge = (missile.launchAge or 0) + flightTime
        if missile.launchAge >= homingLaunch.ejectDuration then
            local dir = missile.facingAngle or missile.angle
            local cruise = missile.cruiseSpeed or missile.speed
            local spd = math.max(missile.speed, cruise * homingLaunch.ignitionSpeedFrac)
            local dx, dy = math.sin(dir), -math.cos(dir)
            missile.vx = dx * spd
            missile.vy = dy * spd
            missile.speed = spd
            missile.angle = dir
            missile.facingAngle = nil
            missile.launchPhase = "boost"
            missile.ignited = true
            missile.ignitionAge = 0
            missile.trail = { { x = missile.x, y = missile.y } }
            missile.emitTrailEmbers = true
            missile.emberAcc = 0
            for _ = 1, 3 do
                spawnSalvoEmber(turret, missile.x, missile.y, dx, dy, cruise, false)
            end
        end
        return
    end

    if missile.launchPhase == "boost" then
        missile.ignitionAge = (missile.ignitionAge or 0) + flightTime
        local cruise = missile.cruiseSpeed or missile.speed
        local accel = cruise / homingLaunch.boostAccelTime
        missile.speed = math.min(cruise, missile.speed + accel * flightTime)
        if desired then
            local maxTurn = (missile.homingTurnRate or 3.2) * homingLaunch.boostTurnMult * flightTime
            steerToward(missile, desired, maxTurn)
        else
            local cur = math.atan2(missile.vx, -missile.vy)
            missile.vx = math.sin(cur) * missile.speed
            missile.vy = -math.cos(cur) * missile.speed
            missile.angle = cur
        end
        missile.x = missile.x + missile.vx * flightTime
        missile.y = missile.y + missile.vy * flightTime
        missile.distance = missile.distance + missile.speed * flightTime
        if missile.ignitionAge >= homingLaunch.boostDuration then
            missile.launchPhase = nil
        end
    end
end

local defaultProjectile = ModulesData.getByWeaponIndex(1) or {}
Turret.turnSpeed = tau
Turret.missileSpeed = defaultProjectile.projectileSpeed or 900
Turret.missileLifetime = (defaultProjectile.projectileRange or 600) / Turret.missileSpeed
Turret.fireInterval = defaultProjectile.fireInterval or 0.18
Turret.baseDamage = defaultProjectile.damage or 50
Turret.inaccuracyRefDeg = 90
Turret.aimLineWidthRatio = 0.30
Turret.cooldownIndicatorThreshold = 1.0
Turret.lowBatteryFlashDuration = 0.42
Turret.explosionLifetime = 0.45
Turret.beamLifetime = beamLifetime
Turret.defaultExplosionColors = explosionColors
Turret.homingLaunch = homingLaunch

local railColors = { glow = { 0.20, 0.78, 1.0 }, ring = { 0.56, 0.96, 1.0 }, core = { 1.0, 1.0, 1.0 } }
local plasmaColors = { glow = { 0.14, 0.92, 0.62 }, ring = { 0.42, 1.0, 0.78 }, core = { 0.92, 1.0, 0.96 } }
local mineColors = { glow = { 1.0, 0.46, 0.16 }, ring = { 1.0, 0.76, 0.34 }, core = { 1.0, 0.96, 0.84 } }
local empColors = { glow = { 0.24, 0.58, 1.0 }, ring = { 0.42, 0.92, 1.0 }, core = { 0.90, 0.98, 1.0 } }

Turret.impactSpecs = {
    scatter_ring = { lifetime = nil, emitEmbers = false, isSalvo = false },
    salvo_spark = { lifetime = nil, emitEmbers = true, emberCount = 7, isSalvo = true },
    beam_impact = { lifetime = beamImpactLifetime, radius = 28, colors = beamImpactColors, emitEmbers = false, isSalvo = false },
    rail_pierce = { lifetime = 0.24, radius = 34, colors = railColors, emitEmbers = true, emberCount = 5, isSalvo = false },
    plasma_burst = { lifetime = 0.20, radius = 22, colors = plasmaColors, emitEmbers = false, isSalvo = false },
    mine_blast = { lifetime = 0.38, radius = 78, colors = mineColors, emitEmbers = true, emberCount = 12, isSalvo = true },
    emp_nova = { lifetime = 0.52, radius = 220, colors = empColors, emitEmbers = true, emberCount = 16, isSalvo = false },
    tesla_arc = { lifetime = 0.22, radius = 28, colors = empColors, emitEmbers = false, isSalvo = false },
    stasis_nova = { lifetime = 0.55, radius = 260, colors = empColors, emitEmbers = true, emberCount = 14, isSalvo = false },
}

function Turret.new(initialAngle)
    return setmetatable({
        angle = (initialAngle or 0) % tau,
        weapon = nil, launchSide = 1, cooldown = 0, weaponCooldowns = {}, weaponCooldownKeys = {},
        ammoStates = {}, chargeStates = {}, spinUpStates = {},
        chainArcs = {}, slowFields = {},
        activeChargeRatio = 0, activeAmmoDisplay = nil,
        cooldownIndicatorActive = false, cooldownIndicatorDuration = 0, cooldownIndicatorRemaining = 0,
        lowBatteryFlashTimer = 0, wasFiring = false, wasPrimaryFiring = false, wasSecondaryFiring = false, wasLowBatteryBlocked = false,
        missiles = {}, explosions = {}, salvoEmbers = {}, emberSeq = 0,
        beamParticles = {}, beamParticleSeq = 0,
        dustParticles = {}, dustSeq = 0,
        beams = {}, activeBeams = {}, burstQueue = {},
        shotsFired = 0, shotsHit = 0,
        nextProjectileId = 0,
    }, Turret)
end

local function buildOffsets(baseCount, extraCount, baseSpread, extraSpreadRad)
    local total = math.max(1, math.floor((baseCount or 1) + (extraCount or 0)))
    if total == 1 then return { 0 } end
    local step = (baseSpread or 0) + (extraSpreadRad or 0) * 0.25
    local offsets = {}
    if total % 2 == 1 then
        offsets[1] = 0
        for k = 1, (total - 1) / 2 do
            offsets[#offsets + 1] = -k * step
            offsets[#offsets + 1] = k * step
        end
    else
        local half = (total - 1) * 0.5
        for i = 0, total - 1 do
            offsets[#offsets + 1] = (i - half) * step
        end
    end
    return offsets
end

local function sampleAngleJitter(turret, angleInaccuracy)
    if not angleInaccuracy or angleInaccuracy <= 0 then return 0 end
    local rng = turret.rng or math.random
    local maxRad = math.rad(angleInaccuracy * (Turret.inaccuracyRefDeg or 90))
    return (rng() * 2 - 1) * maxRad
end

local function sampleTargetScatter(turret, radius)
    if not radius or radius <= 0 then return 0, 0 end
    local rng = turret.rng or math.random
    local r = radius * math.sqrt(rng())
    local theta = rng() * tau
    return math.cos(theta) * r, math.sin(theta) * r
end

local function nearestEnemy(enemies, x, y, excludeX, excludeY, camera, width, height, excludeEnemy)
    if not enemies then return nil end
    local best, bestDistSq = nil, math.huge
    local function consider(target)
        local dx, dy = target.x - x, target.y - y
        local dSq = dx * dx + dy * dy
        if dSq > 16 then
            if not excludeX or ((target.x - excludeX) ^ 2 + (target.y - excludeY) ^ 2) > 400 then
                if dSq < bestDistSq then
                    best, bestDistSq = target, dSq
                end
            end
        end
    end
    for _, enemy in ipairs(enemies.items or {}) do
        local intangible = enemy.phase == "warping" or enemy.phase == "edge_warning"
        if enemy ~= excludeEnemy and not intangible and (not enemies.isOnScreen or enemies:isOnScreen(enemy.x, enemy.y, camera, width, height)) then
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
        enemies.bosses:collectTargets(bossTargets, left, top, right, bottom, excludeEnemy)
        for i = 1, #bossTargets do
            consider(bossTargets[i])
        end
    end
    return best
end

local function pickForwardConeTarget(turret, enemies, x, y, launchAngle, coneHalfAngleRad, camera, width, height, cursorX, cursorY, cursorRadius)
    if not enemies then return nil, false end
    local cone = coneHalfAngleRad or math.rad(65)
    local cursorRSq = (cursorRadius and cursorRadius > 0) and (cursorRadius * cursorRadius) or 0
    local bestCursorTarget, bestCursorIsBoss, bestCursorDistSq = nil, false, math.huge
    local coneCandidates = {}
    local allOnScreen = {}

    local function consider(target, isBoss)
        local dx, dy = target.x - x, target.y - y
        if dx * dx + dy * dy <= 16 then return end
        if cursorX ~= nil and cursorY ~= nil and cursorRSq > 0 then
            local cdx, cdy = target.x - cursorX, target.y - cursorY
            local cdSq = cdx * cdx + cdy * cdy
            if cdSq <= cursorRSq and cdSq < bestCursorDistSq then
                bestCursorTarget = target
                bestCursorIsBoss = isBoss == true
                bestCursorDistSq = cdSq
            end
        end
        local entry = { target = target, isBoss = isBoss == true }
        allOnScreen[#allOnScreen + 1] = entry
        local targetAngle = math.atan2(dx, -dy)
        local diff = math.abs((targetAngle - launchAngle + math.pi) % tau - math.pi)
        if diff <= cone then
            coneCandidates[#coneCandidates + 1] = entry
        end
    end

    for _, enemy in ipairs(enemies.items or {}) do
        local intangible = enemy.phase == "warping" or enemy.phase == "edge_warning"
        if not enemy.dead and not intangible and (not enemies.isOnScreen or enemies:isOnScreen(enemy.x, enemy.y, camera, width, height)) then
            consider(enemy, false)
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
            consider(bossTargets[i], true)
        end
    end

    if bestCursorTarget then
        return bestCursorTarget, bestCursorIsBoss
    end
    local pool = #coneCandidates > 0 and coneCandidates or allOnScreen
    if #pool == 0 then return nil, false end
    local rng = turret.rng or math.random
    local idx = math.max(1, math.min(#pool, math.floor(rng() * #pool) + 1))
    local picked = pool[idx]
    return picked.target, picked.isBoss
end

local function updateRocketPose(rocket, camera, width, height)
    if rocket.lifetime == 0 then
        rocket.x, rocket.y = camera:screenToWorld(rocket.targetScreenX, rocket.targetScreenY, width, height)
        rocket.vx, rocket.vy, rocket.speed = 0, 0, 0
        return
    end
    local t = rocket.age / rocket.lifetime
    local dx = rocket.targetScreenX - rocket.startScreenX
    local dy = rocket.targetScreenY - rocket.startScreenY
    -- Quadratic forward travel builds speed while the sideways offset fades back to zero.
    local bend = math.sin(math.pi * t)
    local x = rocket.startScreenX + dx * t * t + rocket.bendX * bend
    local y = rocket.startScreenY + dy * t * t + rocket.bendY * bend
    -- The camera follows the ship's integrated velocity and also accounts for lead and zoom.
    rocket.x, rocket.y = camera:screenToWorld(x, y, width, height)

    -- Draw the nose and exhaust along the motion the player sees on screen.
    local bendRate = math.pi * math.cos(math.pi * t)
    local worldDuration = rocket.lifetime * camera.zoom
    rocket.vx = (2 * t * dx + rocket.bendX * bendRate) / worldDuration
    rocket.vy = (2 * t * dy + rocket.bendY * bendRate) / worldDuration
    rocket.speed = math.sqrt(rocket.vx ^ 2 + rocket.vy ^ 2)
end

Turret.fireModes = {}

local function removeChannelBeams(turret, channel)
    if not turret.beams then return end
    for bi = #turret.beams, 1, -1 do
        local b = turret.beams[bi]
        if b.channel == channel then
            if turret.beam == b then turret.beam = nil end
            table.remove(turret.beams, bi)
        end
    end
end

local function releaseChannelSfx(channel, fadeOut)
    if not channel or not channel.sfxHandle then return end
    local handle = channel.sfxHandle
    channel.sfxHandle = nil
    if Sfx.stopSustained then
        Sfx.stopSustained(handle, fadeOut)
    end
end

function Turret:stopActiveBeams(fadeOut)
    if not self.activeBeams then return end
    for ci = #self.activeBeams, 1, -1 do
        local ch = self.activeBeams[ci]
        releaseChannelSfx(ch, fadeOut)
        removeChannelBeams(self, ch)
        table.remove(self.activeBeams, ci)
    end
end

function Turret:stopBeamsForShooter(shooter, fadeOut)
    if not shooter or not self.activeBeams then return end
    for ci = #self.activeBeams, 1, -1 do
        local ch = self.activeBeams[ci]
        if ch.shooter == shooter then
            releaseChannelSfx(ch, fadeOut)
            removeChannelBeams(self, ch)
            table.remove(self.activeBeams, ci)
        end
    end
end

local function hasPlayerAttackActive(turret)
    for _, ch in ipairs(turret.activeBeams or {}) do
        if not ch.isCompanion then return true end
    end
    for _, q in ipairs(turret.burstQueue or {}) do
        if not q.isCompanion then return true end
    end
    return false
end

local function emitInterceptRing(turret, x, y, impactStyle, age)
    local impactSpec = (impactStyle and Turret.impactSpecs[impactStyle]) or Turret.impactSpecs.plasma_burst or Turret.impactSpecs.scatter_ring
    local life = 0.16
    local a = math.max(0, age or 0)
    if a >= life then return end
    turret.explosions[#turret.explosions + 1] = {
        x = x,
        y = y,
        radius = 15,
        age = a,
        lifetime = life,
        colors = impactSpec.colors or plasmaColors,
        style = "scatter_ring",
    }
end

local function interceptShotsAlongBeam(turret, ip, x1, y1, x2, y2, enemies, fraction, impactStyle)
    if not ip or not enemies or not enemies.fire or not enemies.fire.findShotSegmentHits then return end
    local hits = enemies.fire:findShotSegmentHits(x1, y1, x2, y2, fraction, fraction, ip.radiusBonus)
    for _, h in ipairs(hits) do
        enemies.fire:damageShot(h.shot, ip.damage, h.x, h.y)
        emitInterceptRing(turret, h.x, h.y, impactStyle, 0)
    end
end

local function evaluateBeamChannel(turret, channel, ship, enemies, frameFraction, camera, width, height, dealDamage, stepDt)
    turret.beams = turret.beams or {}
    removeChannelBeams(turret, channel)
    local originShip = channel.shooter or ship
    local baseAngle = (channel.followShooterAngle and originShip and originShip.angle) or channel.fixedAngle or turret.angle
    local offsets = buildOffsets(channel.baseShotCount, channel.extraCount, channel.baseSpreadRad, channel.extraSpreadRad)
    local primaryBeam = nil
    local anyHit = false
    local impactSpec = Turret.impactSpecs[channel.impactStyle] or Turret.impactSpecs.beam_impact
    local rem = channel.duration - channel.elapsed
    local beamAge = 0.008 + 0.010 * (0.5 + 0.5 * math.sin(channel.elapsed * 48))
    if rem <= 0.08 then
        beamAge = math.min(beamLifetime * 0.95, math.max(beamAge, (1 - math.max(0, rem) / 0.08) * beamLifetime))
    end
    local baseCount = nil
    if stepDt and stepDt > 0 then
        channel.particleAcc = (channel.particleAcc or 0) + stepDt * 95
        baseCount = math.min(10, math.floor(channel.particleAcc))
        channel.particleAcc = channel.particleAcc - baseCount
    elseif stepDt ~= nil then
        baseCount = 0
    end
    for _, offset in ipairs(offsets) do
        local a = (baseAngle + offset + sampleAngleJitter(turret, channel.angleInaccuracy)) % tau
        local bdx, bdy = math.sin(a), -math.cos(a)
        local bx, by = originShip.x, originShip.y
        local entry, exit
        if camera and width and height then
            entry, exit = camera:clipRay(bx, by, bdx, bdy, width, height)
        end
        local hitX, hitY, hitEnemy
        if enemies and exit then
            local t = frameFraction or 1
            local sx, sy = bx + bdx * entry, by + bdy * entry
            local ex, ey = bx + bdx * exit, by + bdy * exit
            if dealDamage then
                hitX, hitY, _, hitEnemy = enemies:hitSegment(sx, sy, ex, ey, t, t, camera, width, height, channel.damage)
            elseif enemies.findSegmentHit then
                hitX, hitY, _, _, hitEnemy = enemies:findSegmentHit(sx, sy, ex, ey, t, t, camera, width, height)
            end
        end
        local endX = hitX or (exit and (bx + bdx * exit)) or (bx + bdx * 640)
        local endY = hitY or (exit and (by + bdy * exit)) or (by + bdy * 640)
        if dealDamage and channel.interceptProjectiles and exit then
            interceptShotsAlongBeam(turret, channel.interceptProjectiles,
                bx + bdx * entry, by + bdy * entry, endX, endY, enemies, frameFraction or 1, channel.impactStyle)
        end
        local segLen = math.sqrt((endX - bx) ^ 2 + (endY - by) ^ 2)
        local lenScale = math.min(1.5, math.max(0.45, segLen / 420))
        local emitCount
        if baseCount == nil then
            emitCount = math.max(6, math.floor(lenScale * 11 + 0.5))
        else
            emitCount = math.max(baseCount > 0 and 1 or 0, math.floor(baseCount * lenScale + 0.5))
        end
        emitBeamSegmentParticles(turret, bx, by, endX, endY, bdx, bdy, hitX, hitY, emitCount, dealDamage and hitX ~= nil)
        if hitX then
            if dealDamage then
                anyHit = true
                turret.explosions[#turret.explosions + 1] = {
                    x = hitX, y = hitY,
                    radius = (impactSpec.radius or 28) * channel.areaMult,
                    age = 0,
                    lifetime = impactSpec.lifetime or beamImpactLifetime,
                    colors = impactSpec.colors or beamImpactColors,
                    style = channel.impactStyle,
                    isSalvo = impactSpec.isSalvo == true,
                    sparkAngle = impactSpec.isSalvo and (math.random() * tau) or nil,
                }
            end
            if channel.bounces > 0 and enemies then
                local nxt = nearestEnemy(enemies, hitX, hitY, hitX, hitY, camera, width, height, hitEnemy)
                if nxt then
                    local rdx, rdy = nxt.x - hitX, nxt.y - hitY
                    local rlen = math.sqrt(rdx * rdx + rdy * rdy)
                    if rlen > 0 then
                        local rhx, rhy
                        if dealDamage then
                            rhx, rhy = enemies:hitSegment(hitX, hitY, nxt.x, nxt.y,
                                frameFraction or 1, frameFraction or 1, camera, width, height, channel.damage, hitEnemy)
                        elseif enemies.findSegmentHit then
                            rhx, rhy = enemies:findSegmentHit(hitX, hitY, nxt.x, nxt.y,
                                frameFraction or 1, frameFraction or 1, camera, width, height, hitEnemy)
                        end
                        if rhx then
                            turret.beams[#turret.beams + 1] = {
                                x = hitX, y = hitY, dx = rdx / rlen, dy = rdy / rlen,
                                hitX = rhx, hitY = rhy, age = beamAge, phase = channel.elapsed,
                                style = channel.projectileStyle, sustained = true, channel = channel,
                            }
                            local bounceCount = baseCount == nil and 3 or math.max(emitCount > 0 and 1 or 0, math.floor(emitCount * 0.5))
                            emitBeamSegmentParticles(turret, hitX, hitY, rhx, rhy, rdx / rlen, rdy / rlen, rhx, rhy, bounceCount, dealDamage)
                        end
                    end
                end
            end
        end
        local bObj = {
            x = bx, y = by, dx = bdx, dy = bdy, hitX = hitX, hitY = hitY, age = beamAge,
            phase = channel.elapsed,
            style = channel.projectileStyle, sustained = true, channel = channel,
        }
        turret.beams[#turret.beams + 1] = bObj
        if not primaryBeam then primaryBeam = bObj end
    end
    if primaryBeam then
        turret.beam = primaryBeam
    end
    if dealDamage and anyHit then
        if not channel.shot.hit then
            channel.shot.hit = true
            if not channel.isCompanion then
                turret.shotsHit = turret.shotsHit + 1
            end
        end
        if channel.impactSfx ~= "" then Sfx.play(channel.impactSfx) end
    end
    return primaryBeam
end

local triggerChainLightning

function Turret.fireModes.beam(turret, ship, targetX, targetY, enemies, frameFraction, camera, width, height, cfg, opts, spec)
    if (spec.beamDuration or 0) > 0 then
        local tickInterval = math.max(0.01, spec.beamTickInterval or 0.1)
        local maxTicks = math.max(1, math.floor(spec.beamDuration / tickInterval + 1e-6))
        local isComp = opts and opts.isCompanion == true
        local channel = {
            elapsed = 0,
            duration = spec.beamDuration,
            tickInterval = tickInterval,
            tickTimer = tickInterval,
            ticksFired = 1,
            maxTicks = maxTicks,
            fixedAngle = opts and opts.angle or nil,
            shooter = ship,
            isCompanion = isComp,
            followShooterAngle = opts and opts.followShooterAngle == true,
            shot = { hit = isComp },
            baseShotCount = spec.baseShotCount,
            extraCount = spec.extraCount,
            baseSpreadRad = spec.baseSpreadRad,
            extraSpreadRad = spec.extraSpreadRad,
            angleInaccuracy = spec.angleInaccuracy,
            damage = spec.damage,
            areaMult = spec.areaMult,
            bounces = spec.bounces,
            projectileStyle = spec.projectileStyle,
            impactStyle = spec.impactStyle,
            impactSfx = spec.impactSfx,
            interceptProjectiles = cfg and cfg.interceptProjectiles or nil,
        }
        turret.activeBeams = turret.activeBeams or {}
        turret.activeBeams[#turret.activeBeams + 1] = channel
        if spec.fireSfx ~= "" then
            if Sfx.startSustained then
                channel.sfxHandle = Sfx.startSustained(spec.fireSfx, {
                    duration = spec.beamDuration,
                    fadeOut = Sfx.SUSTAINED_FADE_OUT,
                    loop = true,
                })
            else
                Sfx.play(spec.fireSfx)
            end
        end
        return evaluateBeamChannel(turret, channel, ship, enemies, frameFraction, camera, width, height, true)
    end
    local offsets = buildOffsets(spec.baseShotCount, spec.extraCount, spec.baseSpreadRad, spec.extraSpreadRad)
    turret.beams = turret.beams or {}
    local primaryBeam = nil
    local anyHit = false
    local impactSpec = Turret.impactSpecs[spec.impactStyle] or Turret.impactSpecs.beam_impact
    for _, offset in ipairs(offsets) do
        local a = (spec.baseAngle + offset + sampleAngleJitter(turret, spec.angleInaccuracy)) % tau
        local bdx, bdy = math.sin(a), -math.cos(a)
        local bx, by = ship.x, ship.y
        local entry, exit
        if camera and width and height then
            entry, exit = camera:clipRay(bx, by, bdx, bdy, width, height)
        end
        local maxRange = (cfg and cfg.projectileRange) or (spec.def and spec.def.projectileRange)
        if maxRange and maxRange > 0 then
            entry = entry or 0
            exit = exit and math.min(exit, maxRange) or maxRange
        end
        local hitX, hitY, hitEnemy
        if enemies and exit and exit > (entry or 0) then
            local t = frameFraction or 1
            hitX, hitY, _, hitEnemy = enemies:hitSegment(bx + bdx * (entry or 0), by + bdy * (entry or 0),
                bx + bdx * exit, by + bdy * exit, t, t, camera, width, height, spec.damage)
        end
        local endX = hitX or (exit and (bx + bdx * exit)) or (bx + bdx * (maxRange or 640))
        local endY = hitY or (exit and (by + bdy * exit)) or (by + bdy * (maxRange or 640))
        if cfg and cfg.interceptProjectiles and exit then
            interceptShotsAlongBeam(turret, cfg.interceptProjectiles,
                bx + bdx * entry, by + bdy * entry, endX, endY, enemies, frameFraction or 1, spec.impactStyle)
        end
        local segLen = math.sqrt((endX - bx) ^ 2 + (endY - by) ^ 2)
        if spec.projectileStyle ~= "plasma_beam" then
            local lenScale = math.min(1.5, math.max(0.45, segLen / 420))
            local burstCount = math.max(7, math.floor(lenScale * 12 + 0.5))
            emitBeamSegmentParticles(turret, bx, by, endX, endY, bdx, bdy, hitX, hitY, burstCount, hitX ~= nil)
        end
        if hitX then
            anyHit = true
            turret.explosions[#turret.explosions + 1] = {
                x = hitX, y = hitY,
                radius = (impactSpec.radius or 28) * spec.areaMult,
                age = 0,
                lifetime = impactSpec.lifetime or beamImpactLifetime,
                colors = impactSpec.colors or beamImpactColors,
                style = spec.impactStyle,
                isSalvo = impactSpec.isSalvo == true,
                sparkAngle = impactSpec.isSalvo and (math.random() * tau) or nil,
            }
            if cfg and cfg.chain and enemies and triggerChainLightning then
                triggerChainLightning(turret, enemies, hitX, hitY, hitEnemy, cfg.chain, spec.damage)
            end
            if spec.bounces > 0 and enemies then
                local nxt = nearestEnemy(enemies, hitX, hitY, hitX, hitY, camera, width, height, hitEnemy)
                if nxt then
                    local rdx, rdy = nxt.x - hitX, nxt.y - hitY
                    local rlen = math.sqrt(rdx * rdx + rdy * rdy)
                    if rlen > 0 then
                        local rhx, rhy = enemies:hitSegment(hitX, hitY, nxt.x, nxt.y,
                            frameFraction or 1, frameFraction or 1, camera, width, height, spec.damage, hitEnemy)
                        if rhx then
                            turret.beams[#turret.beams + 1] = {
                                x = hitX, y = hitY, dx = rdx / rlen, dy = rdy / rlen,
                                hitX = rhx, hitY = rhy, age = 0, phase = 0, style = spec.projectileStyle,
                            }
                            emitBeamSegmentParticles(turret, hitX, hitY, rhx, rhy, rdx / rlen, rdy / rlen, rhx, rhy, 4, true)
                        end
                    end
                end
            end
        end
        local bObj = {
            x = bx, y = by, dx = bdx, dy = bdy, hitX = hitX or (maxRange and endX or nil), hitY = hitY or (maxRange and endY or nil), age = 0, phase = 0,
            style = spec.projectileStyle,
        }
        turret.beams[#turret.beams + 1] = bObj
        if not primaryBeam then primaryBeam = bObj end
    end
    if spec.fireSfx ~= "" then
        if spec.projectileStyle == "tesla_beam" and Sfx.playShort then
            Sfx.playShort(spec.fireSfx, 0.25, 1.35, 0.06)
        elseif spec.projectileStyle == "plasma_beam" and Sfx.playShort then
            Sfx.playShort(spec.fireSfx, 0.22, 1.45, 0.05)
        else
            Sfx.play(spec.fireSfx)
        end
    end
    if anyHit then
        if not (opts and opts.isCompanion) then
            turret.shotsHit = turret.shotsHit + 1
        end
        if spec.impactSfx ~= "" then Sfx.play(spec.impactSfx) end
    end
    turret.beam = primaryBeam
    return turret.beam
end

function Turret.fireModes.rocket(turret, ship, targetX, targetY, enemies, frameFraction, camera, width, height, cfg, opts, spec)
    local shot = { hit = (opts and opts.isCompanion == true) }
    local offsets = buildOffsets(spec.baseShotCount, spec.extraCount, spec.baseSpreadRad, spec.extraSpreadRad)
    local def = spec.def
    local baseBlastRadius = (cfg and cfg.blastRadius ~= nil) and cfg.blastRadius
        or (def and def.blastRadius)
        or 90
    local rocketSpeed = (cfg and cfg.projectileSpeed ~= nil) and cfg.projectileSpeed
        or (def and def.projectileSpeed)
        or 600
    local maxRange = (cfg and cfg.projectileRange ~= nil) and cfg.projectileRange
        or (def and def.projectileRange)
    local ejectAngles = (cfg and cfg.ejectAnglesDeg) or (def and def.ejectAnglesDeg)
    local maxBend = (cfg and cfg.ejectBend) or (def and def.ejectBend) or rocketMaxBend
    local firstMissile = nil
    local distance = math.sqrt((targetX - spec.x) ^ 2 + (targetY - spec.y) ^ 2)
    local linearFlight = cfg and cfg.linearFlight == true
    local empDuration = (cfg and cfg.empDuration) or 0
    for offsetIdx, offset in ipairs(offsets) do
        local a = (spec.baseAngle + offset + (offset ~= 0 and sampleAngleJitter(turret, spec.angleInaccuracy) or 0)) % tau
        local rdx, rdy = math.sin(a), -math.cos(a)
        local tx = targetX
        local ty = targetY
        if offset ~= 0 then
            tx = spec.x + rdx * math.max(120, distance)
            ty = spec.y + rdy * math.max(120, distance)
        end
        local sx, sy = sampleTargetScatter(turret, spec.targetScatterRadius)
        tx = tx + sx
        ty = ty + sy
        local dist = math.sqrt((tx - spec.x) ^ 2 + (ty - spec.y) ^ 2)
        if maxRange and maxRange > 0 and dist > maxRange then
            local scale = maxRange / dist
            tx = spec.x + (tx - spec.x) * scale
            ty = spec.y + (ty - spec.y) * scale
            dist = maxRange
        end
        turret.nextProjectileId = (turret.nextProjectileId or 0) + 1
        local missile = {
            id = turret.nextProjectileId,
            x = spec.x, y = spec.y, startX = spec.x, startY = spec.y,
            owner = ship, angle = a, distance = 0, age = 0, shot = shot,
            blastRadius = baseBlastRadius * spec.areaMult,
            damage = spec.damage,
            empDuration = empDuration,
            slowField = cfg and cfg.slowField or nil,
            interceptProjectiles = cfg and cfg.interceptProjectiles or nil,
            fireMode = "rocket",
            linearFlight = linearFlight,
            style = spec.projectileStyle,
            impactStyle = spec.impactStyle,
            impactSfx = spec.impactSfx,
            emitTrailEmbers = (spec.projectileStyle == "salvo_lance"),
            targetOffsetX = sx,
            targetOffsetY = sy,
        }
        if linearFlight then
            local fdx = dist > 1e-6 and ((tx - spec.x) / dist) or rdx
            local fdy = dist > 1e-6 and ((ty - spec.y) / dist) or rdy
            local flightDist = math.max(1, dist)
            missile.vx = fdx * rocketSpeed
            missile.vy = fdy * rocketSpeed
            missile.speed = rocketSpeed
            missile.angle = math.atan2(fdx, -fdy)
            missile.lifetime = flightDist / rocketSpeed
            missile.trail = { { x = spec.x, y = spec.y } }
            missile.emberAcc = 0
        else
            local bend = math.min(maxBend, dist * 0.18)
            if ejectAngles and #ejectAngles > 0 then
                local angleIdx = (((spec.burstIndex or 1) - 1 + offsetIdx - 1) % #ejectAngles) + 1
                local ejectDeg = ejectAngles[angleIdx]
                local phi = math.rad(ejectDeg)
                local fdx = dist > 1e-6 and ((tx - spec.x) / dist) or rdx
                local fdy = dist > 1e-6 and ((ty - spec.y) / dist) or rdy
                local rx, ry = -fdy, fdx
                local ex = fdx * math.cos(phi) + rx * math.sin(phi)
                local ey = fdy * math.cos(phi) + ry * math.sin(phi)
                missile.bendX, missile.bendY = ex * bend * camera.zoom, ey * bend * camera.zoom
                missile.ejectAngleDeg = ejectDeg
            else
                local signedBend = turret.launchSide * bend
                turret.launchSide = -turret.launchSide
                missile.bendX, missile.bendY = -rdy * signedBend * camera.zoom, rdx * signedBend * camera.zoom
                missile.ejectAngleDeg = signedBend >= 0 and 90 or -90
            end
            missile.startScreenX, missile.startScreenY = camera:worldToScreen(spec.x, spec.y, width, height)
            missile.targetScreenX, missile.targetScreenY = camera:worldToScreen(tx, ty, width, height)
            missile.lifetime = dist / rocketSpeed
            missile.trail = { { x = spec.x, y = spec.y } }
            missile.emberAcc = 0
            updateRocketPose(missile, camera, width, height)
            recordRocketTrail(missile)
        end
        turret.missiles[#turret.missiles + 1] = missile
        if not firstMissile then firstMissile = missile end
    end
    if spec.fireSfx ~= "" then Sfx.play(spec.fireSfx) end
    return firstMissile
end

function Turret.fireModes.projectile(turret, ship, targetX, targetY, enemies, frameFraction, camera, width, height, cfg, opts, spec)
    local shot = { hit = (opts and opts.isCompanion == true) }
    local vx, vy = ship:worldVelocity()
    local first = #turret.missiles + 1
    local offsets = buildOffsets(spec.baseShotCount, spec.extraCount, spec.baseSpreadRad, spec.extraSpreadRad)
    local def = spec.def
    local projSpeed = (cfg and cfg.projectileSpeed ~= nil) and cfg.projectileSpeed
        or (def and def.projectileSpeed)
        or turret.missileSpeed
    local projRange = (cfg and cfg.projectileRange ~= nil) and cfg.projectileRange
        or (def and def.projectileRange)
    local chargeRatio = math.max(0, math.min(1, opts and opts.chargeRatio or 0))
    local damage = spec.damage
    local velPct = ship and ship.velocityAmmoPctPerKm or 0
    if velPct > 0 and ship and ship.speed then
        local speedKm = Units.pxPerSecToKmPerSec(ship:speed())
        if speedKm > 0 then
            damage = math.max(0.1, damage * (1 + speedKm * velPct))
        end
    end
    if cfg and cfg.charge then
        local ch = cfg.charge
        local dmgScale = 1 + chargeRatio * ((ch.damageMultMax or 1) - 1)
        local rangeScale = 1 + chargeRatio * ((ch.rangeMultMax or 1) - 1)
        local speedScale = 1 + chargeRatio * ((ch.speedMultMax or 1) - 1)
        damage = math.max(0.1, damage * dmgScale)
        if projRange then projRange = projRange * rangeScale end
        projSpeed = projSpeed * speedScale
    end
    local speedJitter = (cfg and cfg.projectileSpeedJitter) or 0
    local rng = turret.rng or math.random
    local pierceCount = (cfg and cfg.pierceCount) or 0
    local empDuration = (cfg and cfg.empDuration) or 0
    local homing = cfg and cfg.homing or false
    local homingMode = cfg and cfg.homingMode or "nearest"
    local homingTurnRate = cfg and cfg.homingTurnRate or 0
    local homingConeRad = cfg and cfg.homingConeRad or math.rad(65)
    local baseProjLifetime = (cfg and cfg.projectileLifetime ~= nil) and cfg.projectileLifetime
        or (projRange and projSpeed > 0 and (projRange / projSpeed))
        or turret.missileLifetime
    local launch = (homing and homingMode == "forward_random") and homingLaunch or nil
    for _, offset in ipairs(offsets) do
        local angle = (spec.baseAngle + offset + sampleAngleJitter(turret, spec.angleInaccuracy)) % tau
        local spd = projSpeed
        local life = baseProjLifetime
        if speedJitter > 0 then
            local factor = 1 + (rng() * 2 - 1) * speedJitter
            spd = math.max(50, projSpeed * factor)
            if projRange and projRange > 0 then
                life = projRange / spd
            end
        end
        local shotVx = math.sin(angle) * spd + vx
        local shotVy = -math.cos(angle) * spd + vy
        local homingTarget, homingTargetIsBoss = nil, false
        if homing and homingMode == "forward_random" and enemies then
            homingTarget, homingTargetIsBoss = pickForwardConeTarget(
                turret, enemies, spec.x, spec.y, angle, homingConeRad,
                camera, width, height, targetX, targetY, homingLaunch.cursorPriorityRadius)
        end
        local mvx, mvy = shotVx, shotVy
        local ejectAngle, cruiseSpeed = nil, nil
        if launch then
            ejectAngle = (angle + (rng() * 2 - 1) * launch.ejectHalfAngle) % tau
            local ejectSpd = launch.ejectSpeedMin + rng() * (launch.ejectSpeedMax - launch.ejectSpeedMin)
            local edx, edy = math.sin(ejectAngle), -math.cos(ejectAngle)
            mvx = edx * ejectSpd + vx * launch.shipVelocityInherit
            mvy = edy * ejectSpd + vy * launch.shipVelocityInherit
            life = life + launch.ejectDuration + launch.boostAccelTime
            cruiseSpeed = spd
            spawnLaunchDust(turret, spec.x, spec.y, edx, edy, launch.dustCount)
        end
        turret.nextProjectileId = (turret.nextProjectileId or 0) + 1
        turret.missiles[#turret.missiles + 1] = {
            id = turret.nextProjectileId,
            x = spec.x, y = spec.y, startX = spec.x, startY = spec.y,
            owner = ship, angle = ejectAngle or angle, distance = 0, age = 0, shot = shot,
            vx = mvx, vy = mvy, speed = math.sqrt(mvx ^ 2 + mvy ^ 2),
            lifetime = life,
            baseLifetime = life,
            homing = homing,
            homingTurnRate = homingTurnRate,
            homingMode = homingMode,
            homingTarget = homingTarget,
            homingTargetBossId = (homingTargetIsBoss and homingTarget and homingTarget.id) or nil,
            launchPhase = launch and "eject" or nil,
            launchAge = launch and 0 or nil,
            ejectAngle = ejectAngle,
            facingAngle = ejectAngle,
            cruiseAngle = launch and angle or nil,
            cruiseSpeed = cruiseSpeed,
            exhaustInterval = launch and launch.exhaustInterval or nil,
            pierceCount = pierceCount,
            hitEnemies = pierceCount > 0 and {} or nil,
            empDuration = empDuration,
            chargeRatio = chargeRatio,
            interceptProjectiles = cfg and cfg.interceptProjectiles or nil,
            hitShots = (cfg and cfg.interceptProjectiles) and {} or nil,
            bounces = spec.bounces,
            chain = cfg and cfg.chain or nil,
            damage = damage,
            fireMode = "projectile",
            style = spec.projectileStyle,
            impactStyle = spec.impactStyle,
            impactSfx = spec.impactSfx,
            emitTrailEmbers = (spec.projectileStyle == "salvo_lance"),
        }
    end
    if spec.fireSfx ~= "" then Sfx.play(spec.fireSfx) end
    return turret.missiles[first]
end

function Turret.fireModes.mine(turret, ship, targetX, targetY, enemies, frameFraction, camera, width, height, cfg, opts, spec)
    local shot = { hit = (opts and opts.isCompanion == true) }
    local svx, svy = ship:worldVelocity()
    local mineSpec = (cfg and cfg.mine) or {}
    local rng = turret.rng or math.random
    local count = math.max(1, math.floor((spec.baseShotCount or 1) + (spec.extraCount or 0)))
    local firstMine = nil
    local ejectMin = mineSpec.ejectSpeedMin or 155
    local ejectMax = mineSpec.ejectSpeedMax or 245
    local drag = mineSpec.drag or 4.0
    local armDelay = mineSpec.armDelay or 0.22
    local chainDelay = mineSpec.chainDelay or 0.08
    local triggerRadius = (mineSpec.triggerRadius or 26) * (spec.areaMult or 1)
    local blastRadius = (mineSpec.blastRadius or (cfg and cfg.blastRadius) or 78) * (spec.areaMult or 1)
    local lifetime = mineSpec.lifetime or 4.0
    local empDuration = (cfg and cfg.empDuration) or 0
    local spawnDist = (ship.radius or 23) + 4

    for i = 1, count do
        local ejectAngle
        if mineSpec.randomDirection ~= false then
            ejectAngle = rng() * tau
        else
            ejectAngle = (spec.baseAngle + (i - (count + 1) * 0.5) * 0.35 + sampleAngleJitter(turret, spec.angleInaccuracy)) % tau
        end
        local exDir, eyDir = math.sin(ejectAngle), -math.cos(ejectAngle)
        local ejectSpd = ejectMin + rng() * math.max(0, ejectMax - ejectMin)
        local sx = ship.x + exDir * spawnDist
        local sy = ship.y + eyDir * spawnDist
        local mvx = exDir * ejectSpd + svx * 0.35
        local mvy = eyDir * ejectSpd + svy * 0.35

        -- Ejection bay flash + puff embers for crisp deployment feedback
        turret.explosions[#turret.explosions + 1] = {
            x = sx, y = sy,
            radius = 18,
            age = 0,
            lifetime = 0.16,
            colors = mineColors,
            style = "scatter_ring",
        }
        for _ = 1, 5 do
            spawnSalvoEmber(turret, sx, sy, exDir, eyDir, ejectSpd, false)
        end

        turret.nextProjectileId = (turret.nextProjectileId or 0) + 1
        local mineObj = {
            id = turret.nextProjectileId,
            x = sx, y = sy, startX = sx, startY = sy,
            owner = ship, angle = ejectAngle, distance = 0, age = 0, shot = shot,
            vx = mvx, vy = mvy, speed = math.sqrt(mvx * mvx + mvy * mvy),
            lifetime = lifetime,
            drag = drag,
            armDelay = armDelay,
            chainDelay = chainDelay,
            triggerRadius = triggerRadius,
            blastRadius = blastRadius,
            empDuration = empDuration,
            interceptProjectiles = cfg and cfg.interceptProjectiles or nil,
            spin = (rng() < 0.5 and 1 or -1) * (8 + rng() * 6),
            spinAngle = ejectAngle,
            damage = spec.damage,
            fireMode = "mine",
            style = spec.projectileStyle or "space_mine",
            impactStyle = spec.impactStyle or "mine_blast",
            impactSfx = spec.impactSfx or "impact_missile",
        }
        turret.missiles[#turret.missiles + 1] = mineObj
        if not firstMine then firstMine = mineObj end
    end
    if spec.fireSfx ~= "" then Sfx.play(spec.fireSfx, 1.18) end
    return firstMine
end

function Turret.fireModes.decoy(_, ship, _, _, _, _, _, _, _, cfg, opts, spec)
    local companions = opts and opts.companions
    if not companions or not companions.spawnDecoy then return nil end
    local dec = companions:spawnDecoy(ship, cfg, opts and opts.weaponKey, opts and opts.primaryWeapons)
    if dec and spec.fireSfx ~= "" then
        Sfx.play(spec.fireSfx, 1.05)
    end
    return dec
end

function Turret.fireModes.drone_bay(_, ship, _, _, _, _, _, _, _, cfg, opts, spec)
    local companions = opts and opts.companions
    if not companions or not companions.spawnDrone then return nil end
    local drone = companions:spawnDrone(ship, cfg, opts and opts.weaponKey)
    if drone and spec.fireSfx ~= "" then
        Sfx.play(spec.fireSfx, 1.2)
    end
    return drone
end

local function canAffordCost(ship, cost)
    if not cost or cost <= 0 then return true end
    if not ship then return false end
    if ship.canSpendBattery then
        return ship:canSpendBattery(cost)
    end
    return (ship.battery or 0) >= cost
end

local function spendBatteryCost(ship, cost)
    if not cost or cost <= 0 then return true end
    if not ship then return false end
    if ship.spendBattery then
        return ship:spendBattery(cost)
    end
    if (ship.battery or 0) < cost then return false end
    ship.battery = ship.battery - cost
    return true
end

triggerChainLightning = function(turret, enemies, startX, startY, firstEnemy, chainCfg, baseDamage)
    if not turret or not enemies or not chainCfg then return 0 end
    local maxBounces = math.max(1, math.floor(chainCfg.count or 3))
    local radius = math.max(20, chainCfg.radius or 200)
    local radiusSq = radius * radius
    local dmg = math.max(0.1, (baseDamage or 40) * (chainCfg.damageMult or 1.0))
    local visited = {}
    if firstEnemy then visited[firstEnemy] = true end
    local cx, cy = startX, startY
    local chained = 0
    turret.chainArcs = turret.chainArcs or {}

    for _ = 1, maxBounces do
        local bestTarget, bestKey, bestX, bestY, bestDistSq = nil, nil, nil, nil, radiusSq
        for _, enemy in ipairs(enemies.items or {}) do
            if enemy and not enemy.dead and not visited[enemy]
                and enemy.phase ~= "warping" and enemy.phase ~= "edge_warning" then
                local dx, dy = enemy.x - cx, enemy.y - cy
                local dSq = dx * dx + dy * dy
                if dSq <= bestDistSq then
                    bestTarget, bestKey, bestX, bestY, bestDistSq = enemy, enemy, enemy.x, enemy.y, dSq
                end
            end
        end
        if enemies.bosses and enemies.bosses.getActiveColliders then
            for _, col in ipairs(enemies.bosses:getActiveColliders()) do
                if col and col.hittable ~= false and not visited[col] then
                    local dx, dy = col.x - cx, col.y - cy
                    local dSq = dx * dx + dy * dy
                    if dSq <= bestDistSq then
                        bestTarget, bestKey, bestX, bestY, bestDistSq = col, col, col.x, col.y, dSq
                    end
                end
            end
        end
        if not bestTarget then break end
        visited[bestKey] = true
        if enemies.damageEntity then
            enemies:damageEntity(bestTarget, dmg, bestX, bestY)
        elseif bestTarget.isBoss and enemies.bosses and enemies.bosses.applyDamage then
            enemies.bosses:applyDamage(bestTarget, dmg, bestX, bestY)
        end
        turret.chainArcs[#turret.chainArcs + 1] = {
            x1 = cx, y1 = cy, x2 = bestX, y2 = bestY,
            age = 0, lifetime = 0.22,
        }
        cx, cy = bestX, bestY
        chained = chained + 1
    end
    return chained
end

function Turret:fire(ship, targetX, targetY, enemies, frameFraction, camera, width, height, weaponBuild, opts)
    opts = opts or {}
    local cfg = weaponBuild
    local weapon = opts.weapon or (cfg and cfg.weaponIndex) or self.weapon
    if not weapon and not (cfg and cfg.fireMode) then return nil end
    local baseAngle = opts.angle or self.angle
    local batteryCost = (cfg and not opts.free) and (cfg.batteryCost or 0) or 0
    if batteryCost > 0 then
        if not spendBatteryCost(ship, batteryCost) then return nil end
    end

    local def = (cfg and cfg.defId and ModulesData.get(cfg.defId))
        or (weapon and ModulesData.getByWeaponIndex(weapon))
        or nil

    -- Queue module-defined salvo shots plus any burst support chip follow-ups.
    local baseBurstCount = math.max(1, math.floor((cfg and cfg.burstCount ~= nil) and cfg.burstCount
        or (def and def.burstCount)
        or 1))
    local extraBurst = (cfg and cfg.extraBurst) or 0
    local totalFollowUps = math.max(0, (baseBurstCount - 1) + extraBurst)
    local burstInterval = (cfg and cfg.burstInterval ~= nil) and cfg.burstInterval
        or (def and def.burstInterval)
        or 0.06
    if totalFollowUps > 0 and not opts.fromBurst then
        for b = 1, totalFollowUps do
            self.burstQueue[#self.burstQueue + 1] = {
                delay = b * burstInterval,
                weapon = weapon,
                angle = opts.angle,
                targetX = targetX,
                targetY = targetY,
                weaponBuild = cfg,
                free = true,
                burstIndex = b + 1,
                shooter = ship,
                isCompanion = opts.isCompanion == true,
                targetEntity = opts.targetEntity,
                weaponKey = opts.weaponKey,
            }
        end
    end

    if not opts.isCompanion then
        self.shotsFired = self.shotsFired + 1
    end
    local fireMode = (cfg and cfg.fireMode)
        or (def and def.fireMode)
        or (weapon == 3 and "beam" or (weapon == 2 and "rocket" or "projectile"))
    local projectileStyle = (cfg and cfg.projectileStyle)
        or (def and def.projectileStyle)
        or (fireMode == "beam" and "snap_beam" or (fireMode == "rocket" and "salvo_lance" or "twin_dart"))
    local impactStyle = (cfg and cfg.impactStyle)
        or (def and def.impactStyle)
        or (fireMode == "beam" and "beam_impact" or (fireMode == "rocket" and "salvo_spark" or "scatter_ring"))
    local fireSfx = (cfg and cfg.fireSfx ~= nil) and cfg.fireSfx
        or (def and def.fireSfx)
        or (fireMode == "beam" and "laser" or (fireMode == "rocket" and "missile" or "projectile"))
    local impactSfx = (cfg and cfg.impactSfx ~= nil) and cfg.impactSfx
        or (def and def.impactSfx)
        or "impact"

    local baseDamage = (cfg and cfg.damage ~= nil) and cfg.damage
        or (def and def.damage)
        or self.baseDamage
        or Turret.baseDamage
    local baseShotCount = (cfg and cfg.shotCount ~= nil) and cfg.shotCount
        or (def and def.shotCount)
        or 1
    local baseSpreadRad = math.rad((cfg and cfg.spreadDeg ~= nil) and cfg.spreadDeg
        or (def and def.spreadDeg)
        or 0)
    local angleInaccuracy = (cfg and cfg.angleInaccuracy ~= nil) and cfg.angleInaccuracy
        or (def and def.angleInaccuracy)
        or 0
    local targetScatterRadius = (cfg and cfg.targetScatterRadius ~= nil) and cfg.targetScatterRadius
        or (def and def.targetScatterRadius)
        or 0
    local beamDuration = (cfg and cfg.beamDuration ~= nil) and cfg.beamDuration
        or (def and def.beamDuration)
        or 0
    local beamTickInterval = (cfg and cfg.beamTickInterval ~= nil) and cfg.beamTickInterval
        or (def and def.beamTickInterval)
        or 0.1
    local lowBatPowerBonus = (cfg and cfg.lowBatteryPower) and ModuleEffects.computeLowBatteryPowerBonus(cfg, ship) or 0
    local lowBatPowerMult = 1 + lowBatPowerBonus
    local effectiveCfg = cfg
    if lowBatPowerBonus > 0 and cfg and def then
        local scaleEmp = ModulesData.getModuleStatTag(def, "empDuration") == "power" and (cfg.empDuration or 0) > 0
        local scaleSlow = ModulesData.getModuleStatTag(def, "slowDuration") == "power" and cfg.slowField ~= nil
        if scaleEmp or scaleSlow then
            effectiveCfg = {}
            for k, v in pairs(cfg) do effectiveCfg[k] = v end
            if scaleEmp then
                effectiveCfg.empDuration = cfg.empDuration * lowBatPowerMult
            end
            if scaleSlow then
                local sfCopy = {}
                for k, v in pairs(cfg.slowField) do sfCopy[k] = v end
                sfCopy.duration = (sfCopy.duration or 5.0) * lowBatPowerMult
                effectiveCfg.slowField = sfCopy
            end
        end
    end
    local dx, dy = math.sin(baseAngle), -math.cos(baseAngle)
    local spec = {
        weapon = weapon,
        def = def,
        fireMode = fireMode,
        projectileStyle = projectileStyle,
        impactStyle = impactStyle,
        fireSfx = fireSfx,
        impactSfx = impactSfx,
        baseAngle = baseAngle,
        x = ship.x + dx * muzzleLength,
        y = ship.y + dy * muzzleLength,
        extraCount = cfg and cfg.extraCount or 0,
        extraSpreadRad = cfg and math.rad(cfg.extraSpreadDeg or 0) or 0,
        areaMult = (cfg and cfg.areaMult or 1) * (opts.areaMult or 1),
        bounces = cfg and cfg.bounces or 0,
        damage = math.max(0.1, baseDamage * (cfg and cfg.damageMult or 1) * lowBatPowerMult),
        baseShotCount = baseShotCount,
        baseSpreadRad = baseSpreadRad,
        angleInaccuracy = angleInaccuracy,
        targetScatterRadius = targetScatterRadius,
        beamDuration = beamDuration,
        beamTickInterval = beamTickInterval,
        burstIndex = opts.burstIndex or 1,
    }
    local handler = Turret.fireModes[fireMode] or Turret.fireModes.projectile
    return handler(self, ship, targetX, targetY, enemies, frameFraction, camera, width, height, effectiveCfg, opts, spec)
end

function Turret:fireTriggered(weaponIndex, ship, targetX, targetY, enemies, camera, width, height, weaponBuild, opts)
    opts = opts or {}
    if opts.radialCount and opts.radialCount > 1 then
        local fired = nil
        for i = 0, opts.radialCount - 1 do
            local a = (i / opts.radialCount) * tau
            local tx = ship.x + math.sin(a) * 260
            local ty = ship.y - math.cos(a) * 260
            fired = self:fire(ship, tx, ty, enemies, 1, camera, width, height, weaponBuild, {
                weapon = weaponIndex, angle = a, free = true, fromBurst = true, areaMult = opts.areaMult,
            }) or fired
        end
        return fired
    end
    return self:fire(ship, targetX, targetY, enemies, 1, camera, width, height, weaponBuild, {
        weapon = weaponIndex, free = opts.free, areaMult = opts.areaMult,
    })
end


local function getWeaponKey(wCfg, fallbackIdx)
    return wCfg.slotId or wCfg.moduleId or wCfg.id or ("weapon_" .. tostring(wCfg.weaponIndex or fallbackIdx))
end

local function getWeaponInterval(turret, wCfg)
    local def = (wCfg and wCfg.defId and ModulesData.get(wCfg.defId))
        or (wCfg and wCfg.weaponIndex and ModulesData.getByWeaponIndex(wCfg.weaponIndex))
        or nil
    local base = (wCfg and wCfg.fireInterval)
        or (def and def.fireInterval)
        or turret.fireInterval
    local cdMult = wCfg and ((wCfg.cooldownMult or 1) * (wCfg.manualCooldownMult or 1)) or 1
    return math.max(0.02, base * cdMult)
end

local function canAffordWeapon(ship, wCfg)
    local cost = wCfg and wCfg.batteryCost or 0
    return canAffordCost(ship, cost)
end

local function computeMinWeaponCooldown(turret, activeWeapons)
    local minCd = math.huge
    local count = 0
    for idx, wCfg in ipairs(activeWeapons) do
        if wCfg and (wCfg.weaponIndex or wCfg.fireMode) then
            count = count + 1
            local key = getWeaponKey(wCfg, idx)
            local cd = turret.weaponCooldowns[key] or 0
            if cd < minCd then
                minCd = cd
            end
        end
    end
    if count == 0 then
        return 0, 0
    end
    return minCd, count
end

function Turret:cooldownProgress()
    if self.cooldownIndicatorActive and (self.cooldownIndicatorDuration or 0) > 0 then
        return math.max(0, math.min(1, 1 - (self.cooldownIndicatorRemaining or 0) / self.cooldownIndicatorDuration))
    end
    return 1
end

function Turret:aimDisplayLength(screenWidth)
    return self:aimLineLength(screenWidth) * self:cooldownProgress()
end

function Turret:fireFailRedMix(time)
    local timer = self.lowBatteryFlashTimer or 0
    if timer <= 0 then return 0 end
    local env = math.min(1, timer / 0.14)
    local blink = 0.25 + 0.75 * (0.5 + 0.5 * math.sin((time or 0) * 34))
    return env * blink
end

local function resolveActiveWeapons(turret, weaponInput)
    if weaponInput == nil then
        if turret.weapon then
            return { { weaponIndex = turret.weapon } }
        end
        return {}
    end
    if type(weaponInput) ~= "table" then
        return {}
    end
    if weaponInput.weaponModules ~= nil then
        return weaponInput.weaponModules
    end
    if weaponInput.weaponIndex ~= nil or weaponInput.fireMode ~= nil then
        if weaponInput.installed == false or weaponInput.disabled then
            return {}
        end
        return { weaponInput }
    end
    return weaponInput
end

local function resolveWeaponGroups(turret, weaponInput)
    if type(weaponInput) == "table" and (weaponInput.primaryWeaponModules ~= nil or weaponInput.secondaryWeaponModules ~= nil) then
        return weaponInput.primaryWeaponModules or {}, weaponInput.secondaryWeaponModules or {}
    end
    local activeWeapons = resolveActiveWeapons(turret, weaponInput)
    local primary, secondary = {}, {}
    for _, wCfg in ipairs(activeWeapons) do
        if wCfg and (wCfg.weaponIndex or wCfg.fireMode) then
            if wCfg.slotType == "secondary_weapon" then
                secondary[#secondary + 1] = wCfg
            else
                primary[#primary + 1] = wCfg
            end
        end
    end
    return primary, secondary
end

function Turret:triggerAwakeningWeapons(ship, targetX, targetY, enemies, camera, width, height, weaponInput, companions)
    if not ship or (ship.isDestroyed and ship:isDestroyed()) then return 0 end
    local primaryWeapons, secondaryWeapons = resolveWeaponGroups(self, weaponInput)
    local firedCount = 0
    local function triggerList(list)
        for idx, wCfg in ipairs(list) do
            if wCfg and (wCfg.awakeningTrigger or 0) > 0 and not wCfg.kineticBarrier then
                local key = getWeaponKey(wCfg, idx)
                for _ = 1, wCfg.awakeningTrigger do
                    local fired = self:fire(ship, targetX, targetY, enemies, 1, camera, width, height, wCfg, {
                        weapon = wCfg.weaponIndex,
                        free = true,
                        companions = companions,
                        weaponKey = key,
                        primaryWeapons = primaryWeapons,
                    })
                    if fired ~= nil then
                        firedCount = firedCount + 1
                    end
                end
            end
        end
    end
    triggerList(primaryWeapons)
    triggerList(secondaryWeapons)
    return firedCount
end

function Turret:update(dt, ship, mouseWorldX, mouseWorldY, firingInput, enemies, camera, width, height, weaponInput, companions)
    dt = math.max(0, dt)
    self.lowBatteryFlashTimer = math.max(0, (self.lowBatteryFlashTimer or 0) - dt)
    local dx, dy = mouseWorldX - ship.x, mouseWorldY - ship.y
    if dx ~= 0 or dy ~= 0 then
        local target = math.atan2(dx, -dy)
        local delta = (target - self.angle + math.pi) % tau - math.pi
        local turnMult = (type(weaponInput) == "table" and weaponInput.turretTurnSpeedMult) or 1.0
        local limit = self.turnSpeed * math.max(0.1, turnMult) * dt
        self.angle = (self.angle + math.max(-limit, math.min(limit, delta))) % tau
    end

    local primaryWeapons, secondaryWeapons = resolveWeaponGroups(self, weaponInput)
    local firePrimary = (type(firingInput) == "table") and (firingInput.primary == true) or (firingInput == true)
    local fireSecondary = (type(firingInput) == "table") and (firingInput.secondary == true) or false
    local indicatorWeapons = (#primaryWeapons > 0 and (firePrimary or not fireSecondary or #secondaryWeapons == 0))
        and primaryWeapons or secondaryWeapons
    self.weaponCooldowns = self.weaponCooldowns or {}
    self.weaponCooldownKeys = self.weaponCooldownKeys or {}
    self.ammoStates = self.ammoStates or {}
    self.chargeStates = self.chargeStates or {}
    self.spinUpStates = self.spinUpStates or {}
    self.chainArcs = self.chainArcs or {}
    self.slowFields = self.slowFields or {}
    self.activeBeams = self.activeBeams or {}
    local barrierActiveThisFrame = nil
    local eps = 1e-9

    local function ensureAmmoState(wCfg, key)
        if not wCfg or not wCfg.ammo then return nil end
        local st = self.ammoStates[key]
        local maxAmmo = math.max(1, wCfg.ammo.max or 1)
        local recIv = math.max(0.02, wCfg.ammo.rechargeInterval or 1.0)
        if not st then
            st = { count = maxAmmo, max = maxAmmo, rechargeInterval = recIv, rechargeTimer = 0 }
            self.ammoStates[key] = st
        else
            st.max = maxAmmo
            st.rechargeInterval = recIv
            if st.count > st.max then st.count = st.max end
        end
        return st
    end

    local function ensureChargeState(wCfg, key)
        if not wCfg or not wCfg.charge then return nil end
        local st = self.chargeStates[key]
        if not st then
            st = { chargeTime = 0, held = false }
            self.chargeStates[key] = st
        end
        return st
    end

    local function ensureSpinUpState(wCfg, key)
        if not wCfg or not wCfg.spinUp then return nil end
        local st = self.spinUpStates[key]
        if not st then
            st = { heat = 0 }
            self.spinUpStates[key] = st
        end
        return st
    end

    if ship and ship.isDestroyed and ship:isDestroyed() then
        if #self.activeBeams > 0 then
            self:stopActiveBeams()
        end
        self.chargeStates = {}
    self.spinUpStates = {}
    self.chainArcs = {}
    self.slowFields = {}
        self.spinUpStates = {}
        if ship and ship.setDirectionalBarrier then ship:setDirectionalBarrier(nil) end
        self.activeChargeRatio = 0
        self.cooldownIndicatorActive = false
        self.cooldownIndicatorDuration = 0
        self.cooldownIndicatorRemaining = 0
        self.lowBatteryFlashTimer = 0
        self.wasFiring = false
        self.wasPrimaryFiring = false
        self.wasSecondaryFiring = false
        self.wasLowBatteryBlocked = false
    end

    -- Split at per-weapon shot times so held fire keeps each weapon's independent cadence at any frame rate.
    local remaining = dt
    local shipDead = ship and ship.isDestroyed and ship:isDestroyed()
    local primaryPressed = firePrimary and (not self.wasPrimaryFiring)
    local secondaryPressed = fireSecondary and (not self.wasSecondaryFiring)
    local firePressed = primaryPressed or secondaryPressed
    local wasCdActive = self.cooldownIndicatorActive == true
    local prevAttackActive = hasPlayerAttackActive(self)
    local lowBatteryTriggered = false
    local anyFiredDuringUpdate = false
    repeat
        local step = remaining
        local function considerWeaponStep(list, isFiring)
            if not isFiring or #list == 0 then return end
            for idx, wCfg in ipairs(list) do
                if wCfg and (wCfg.weaponIndex or wCfg.fireMode) then
                    if (wCfg.droneBay and wCfg.droneBay.autoDeploy ~= false) or wCfg.kineticBarrier then
                        -- Passive auto-deploy drone bays and continuous barriers do not split weapon fire steps
                    elseif wCfg.spinUp and (wCfg.spinUp.drainPerSec or 0) > 0 and not canAffordCost(ship, (wCfg.spinUp.drainPerSec or 0) * 0.01) then
                        -- Spin-up cannon cannot fire when battery cannot sustain its drain
                    else
                        local key = getWeaponKey(wCfg, idx)
                        local ammoSt = ensureAmmoState(wCfg, key)
                        if ammoSt and ammoSt.count < 1 then
                            local remRec = math.max(0, ammoSt.rechargeInterval - ammoSt.rechargeTimer)
                            if remRec > eps and remRec < step then
                                step = remRec
                            end
                        elseif canAffordWeapon(ship, wCfg) then
                            local cd = self.weaponCooldowns[key] or 0
                            if wCfg.charge then
                                local chSt = ensureChargeState(wCfg, key)
                                if not chSt.held and cd < step then
                                    step = cd
                                end
                            elseif cd < step then
                                step = cd
                            end
                        end
                    end
                end
            end
        end
        considerWeaponStep(primaryWeapons, firePrimary)
        considerWeaponStep(secondaryWeapons, fireSecondary)
        if self.burstQueue and #self.burstQueue > 0 then
            for _, q in ipairs(self.burstQueue) do
                if q.delay <= eps then
                    step = 0
                elseif q.delay < step then
                    step = q.delay
                end
            end
        end
        if #self.activeBeams > 0 then
            for _, ch in ipairs(self.activeBeams) do
                local remDur = ch.duration - ch.elapsed
                if remDur <= eps then
                    step = 0
                elseif remDur < step then
                    step = remDur
                end
                if ch.ticksFired < ch.maxTicks then
                    if ch.tickTimer <= eps then
                        step = 0
                    elseif ch.tickTimer < step then
                        step = ch.tickTimer
                    end
                end
            end
        end
        if self.beam and not self.beam.sustained then
            self.beam.age = self.beam.age + step
            if self.beam.age >= beamLifetime then self.beam = nil end
        end
        if self.beams then
            for bi = #self.beams, 1, -1 do
                local b = self.beams[bi]
                if not b.sustained then
                    b.age = b.age + step
                    if b.age >= beamLifetime then swapRemove(self.beams, bi) end
                end
            end
        end
        if #self.activeBeams > 0 then
            local beamFrac = dt > 0 and (dt - remaining + step) / dt or 0
            for ci = #self.activeBeams, 1, -1 do
                local ch = self.activeBeams[ci]
                ch.elapsed = ch.elapsed + step
                ch.tickTimer = ch.tickTimer - step
                local chShooter = ch.shooter or ship
                local chDead = chShooter and chShooter.isDestroyed and chShooter:isDestroyed()
                if chDead or ch.elapsed >= ch.duration - eps then
                    releaseChannelSfx(ch)
                    removeChannelBeams(self, ch)
                    swapRemove(self.activeBeams, ci)
                else
                    local doTick = (ch.ticksFired < ch.maxTicks) and (ch.tickTimer <= eps)
                    if doTick then
                        ch.ticksFired = ch.ticksFired + 1
                        ch.tickTimer = ch.tickTimer + ch.tickInterval
                    end
                    evaluateBeamChannel(self, ch, chShooter, enemies, beamFrac, camera, width, height, doTick, step)
                end
            end
        end
        for _, m in ipairs(self.missiles) do
            if m.fireMode == "mine" and m.chainTimer ~= nil then
                if m.chainTimer <= eps then
                    step = 0
                elseif m.chainTimer < step then
                    step = m.chainTimer
                end
            end
        end
        if self.burstQueue then
            for qi = #self.burstQueue, 1, -1 do
                local q = self.burstQueue[qi]
                q.delay = q.delay - step
                if q.delay <= eps then
                    swapRemove(self.burstQueue, qi)
                    local qShooter = q.shooter or ship
                    local qDead = qShooter and qShooter.isDestroyed and qShooter:isDestroyed()
                    if not qDead then
                        local qTargetX, qTargetY = mouseWorldX, mouseWorldY
                        local qAngle = q.angle
                        if q.isCompanion then
                            local tgt = q.targetEntity
                            local tgtAlive = tgt ~= nil and not tgt.dead and not (tgt.part and tgt.part.destroyed) and not (tgt.hp ~= nil and tgt.hp <= 0)
                            if tgtAlive and tgt.x and tgt.y then
                                qTargetX, qTargetY = tgt.x, tgt.y
                            else
                                qTargetX = q.targetX or (qShooter.x + math.sin(qShooter.angle or 0) * 240)
                                qTargetY = q.targetY or (qShooter.y - math.cos(qShooter.angle or 0) * 240)
                            end
                            qAngle = math.atan2(qTargetX - qShooter.x, -(qTargetY - qShooter.y))
                        end
                        self:fire(qShooter, qTargetX, qTargetY, enemies,
                            dt > 0 and (dt - remaining + step) / dt or 0, camera, width, height,
                            q.weaponBuild, { weapon = q.weapon, angle = qAngle, free = q.free, fromBurst = true, burstIndex = q.burstIndex, companions = companions, weaponKey = q.weaponKey, isCompanion = q.isCompanion, targetEntity = q.targetEntity, primaryWeapons = primaryWeapons })
                    end
                end
            end
        end
        for i = #self.explosions, 1, -1 do
            local explosion = self.explosions[i]
            explosion.age = explosion.age + step
            if explosion.age >= explosion.lifetime then
                swapRemove(self.explosions, i)
            end
        end
        for i = #self.chainArcs, 1, -1 do
            local arc = self.chainArcs[i]
            arc.age = arc.age + step
            if arc.age >= arc.lifetime then
                swapRemove(self.chainArcs, i)
            end
        end
        for i = #self.slowFields, 1, -1 do
            local sf = self.slowFields[i]
            sf.age = sf.age + step
            if sf.age >= sf.duration then
                swapRemove(self.slowFields, i)
            elseif enemies then
                if enemies.applySlowArea then
                    enemies:applySlowArea(sf.x, sf.y, sf.radius, sf.speedMult, 0.15)
                end
                if enemies.fire and enemies.fire.applySlowArea then
                    enemies.fire:applySlowArea(sf.x, sf.y, sf.radius, sf.speedMult, 0.15)
                end
            end
        end
        updateSalvoEmbers(self, step)
        updateBeamParticles(self, step)
        updateDustParticles(self, step)
        local mineBlasts = nil
        for i = #self.missiles, 1, -1 do
            local missile = self.missiles[i]
            local isMine = missile.fireMode == "mine"
            local isRocket = missile.fireMode == "rocket" or missile.targetScreenX ~= nil
            local oldX, oldY = missile.x, missile.y
            local flightTime = math.min(step, missile.lifetime - missile.age)
            local elapsed = missile.age + step
            missile.age = math.min(missile.lifetime, elapsed)
            if isMine then
                if flightTime > 0 then
                    local damp = math.exp(-(missile.drag or 4.0) * flightTime)
                    local newVx = missile.vx * damp
                    local newVy = missile.vy * damp
                    missile.x = missile.x + (missile.vx + newVx) * 0.5 * flightTime
                    missile.y = missile.y + (missile.vy + newVy) * 0.5 * flightTime
                    missile.vx, missile.vy = newVx, newVy
                    missile.speed = math.sqrt(newVx * newVx + newVy * newVy)
                    missile.spinAngle = (missile.spinAngle or 0) + (missile.spin or 6) * damp * flightTime
                    if missile.age < (missile.armDelay or 0.22) * 1.4 and missile.speed > 20 then
                        missile.emberAcc = (missile.emberAcc or 0) + flightTime
                        local dxm, dym = missile.vx / missile.speed, missile.vy / missile.speed
                        while missile.emberAcc >= 0.035 do
                            missile.emberAcc = missile.emberAcc - 0.035
                            spawnSalvoEmber(self, missile.x, missile.y, dxm, dym, missile.speed, false)
                        end
                    end
                end
            elseif isRocket then
                if missile.linearFlight then
                    if flightTime > 0 then
                        missile.x = missile.x + missile.vx * flightTime
                        missile.y = missile.y + missile.vy * flightTime
                        missile.distance = (missile.distance or 0) + (missile.speed or 0) * flightTime
                    end
                    recordRocketTrail(missile)
                else
                    updateRocketPose(missile, camera, width, height)
                    recordRocketTrail(missile)
                end
            else
                if missile.launchPhase then
                    updateHomingLaunch(self, missile, flightTime, enemies)
                elseif missile.homing and enemies then
                    local tgt
                    if missile.homingMode == "forward_random" then
                        tgt = resolveHomingTarget(missile, enemies)
                    else
                        tgt = nearestEnemy(enemies, missile.x, missile.y, nil, nil, camera, width, height)
                    end
                    if tgt then
                        local desired = math.atan2(tgt.x - missile.x, -(tgt.y - missile.y))
                        local maxTurn = (missile.homingTurnRate or 4.0) * flightTime
                        steerToward(missile, desired, maxTurn)
                        missile.x = missile.x + missile.vx * flightTime
                        missile.y = missile.y + missile.vy * flightTime
                        missile.distance = missile.distance + missile.speed * flightTime
                    else
                        missile.x = missile.x + missile.vx * flightTime
                        missile.y = missile.y + missile.vy * flightTime
                        missile.distance = missile.distance + missile.speed * flightTime
                    end
                elseif missile.cruiseSpeed then
                    missile.x = missile.x + missile.vx * flightTime
                    missile.y = missile.y + missile.vy * flightTime
                    missile.distance = missile.distance + missile.speed * flightTime
                else
                    missile.distance = missile.speed * missile.age
                    missile.x = missile.startX + missile.vx * missile.age
                    missile.y = missile.startY + missile.vy * missile.age
                end
                if missile.ignited then
                    recordRocketTrail(missile, homingLaunch.trailPoints)
                end
            end
            if (missile.emitTrailEmbers or (missile.emitTrailEmbers == nil and isRocket and not missile.linearFlight)) and flightTime > 0 and (missile.speed or 0) > 10 then
                missile.emberAcc = (missile.emberAcc or 0) + flightTime
                local dx, dy = missile.vx / missile.speed, missile.vy / missile.speed
                local interval = missile.exhaustInterval or 0.016
                while missile.emberAcc >= interval do
                    missile.emberAcc = missile.emberAcc - interval
                    spawnSalvoEmber(self, missile.x, missile.y, dx, dy, missile.speed, false)
                end
            end

            if isMine then
                local triggered = false
                if missile.chainTimer ~= nil then
                    missile.chainTimer = missile.chainTimer - step
                    if missile.chainTimer <= eps then
                        triggered = true
                    end
                end
                if not triggered and enemies and missile.age >= (missile.armDelay or 0.22) then
                    local trigR = missile.triggerRadius or 26
                    for _, enemy in ipairs(enemies.items or {}) do
                        if not enemy.dead and enemy.phase ~= "warping" and enemy.phase ~= "edge_warning" then
                            local rSum = trigR + (enemy.radius or 16)
                            local edx, edy = enemy.x - missile.x, enemy.y - missile.y
                            if edx * edx + edy * edy <= rSum * rSum then
                                triggered = true
                                break
                            end
                        end
                    end
                    if not triggered and enemies.bosses and enemies.bosses.getActiveColliders then
                        for _, col in ipairs(enemies.bosses:getActiveColliders()) do
                            if col.hittable ~= false then
                                local rSum = trigR + (col.radius or 24)
                                local edx, edy = col.x - missile.x, col.y - missile.y
                                if edx * edx + edy * edy <= rSum * rSum then
                                    triggered = true
                                    break
                                end
                            end
                        end
                    end
                end
                if triggered or elapsed >= missile.lifetime - eps then
                    local mx, my = missile.x, missile.y
                    local bRadius = missile.blastRadius or 78
                    local hit = false
                    local fraction = dt > 0 and (dt - remaining) / dt or 0
                    if enemies then
                        hit = enemies:hitArea(mx, my, bRadius, fraction, camera, width, height, missile.damage)
                        if (missile.empDuration or 0) > 0 and enemies.applyEmpArea then
                            enemies:applyEmpArea(mx, my, bRadius, fraction, camera, width, height, missile.empDuration)
                        end
                        if missile.interceptProjectiles and enemies.fire and enemies.fire.damageShotsArea then
                            enemies.fire:damageShotsArea(mx, my, bRadius, missile.interceptProjectiles.damage)
                        end
                    end
                    if hit and not missile.shot.hit then
                        missile.shot.hit = true
                        self.shotsHit = self.shotsHit + 1
                    end
                    local impactSfx = missile.impactSfx ~= nil and missile.impactSfx or "impact_missile"
                    if impactSfx ~= "" then Sfx.play(impactSfx) end
                    local impactStyle = missile.impactStyle or "mine_blast"
                    local impactSpec = Turret.impactSpecs[impactStyle] or Turret.impactSpecs.mine_blast
                    if impactSpec.emitEmbers then
                        for _ = 1, (impactSpec.emberCount or 10) do
                            spawnSalvoEmber(self, mx, my, 1, 0, 0, true)
                        end
                    end
                    self.explosions[#self.explosions + 1] = {
                        x = mx, y = my,
                        radius = bRadius,
                        age = 0,
                        lifetime = impactSpec.lifetime or self.explosionLifetime,
                        colors = impactSpec.colors or mineColors,
                        style = impactStyle,
                        isSalvo = impactSpec.isSalvo == true,
                        sparkAngle = math.random() * tau,
                    }
                    if not mineBlasts then mineBlasts = {} end
                    mineBlasts[#mineBlasts + 1] = {
                        x = mx,
                        y = my,
                        radius = bRadius,
                        chainDelay = missile.chainDelay or 0.08,
                    }
                    swapRemove(self.missiles, i)
                end
            elseif (missile.pierceCount or 0) > 0 and not isRocket then
                local frameStart = dt > 0 and (dt - remaining) / dt or 0
                local frameEnd = dt > 0 and (dt - remaining + flightTime) / dt or 0
                local removed = false
                if enemies then
                    local events = {}
                    if enemies.findSegmentHitsAll then
                        local hits = enemies:findSegmentHitsAll(oldX, oldY, missile.x, missile.y,
                            frameStart, frameEnd, camera, width, height, missile.hitEnemies)
                        for _, h in ipairs(hits) do
                            events[#events + 1] = { kind = "enemy", t = h.t, data = h }
                        end
                    end
                    local ip = missile.interceptProjectiles
                    if ip and enemies.fire and enemies.fire.findShotSegmentHits then
                        local shotHits = enemies.fire:findShotSegmentHits(oldX, oldY, missile.x, missile.y,
                            frameStart, frameEnd, ip.radiusBonus, missile.hitShots)
                        for _, sh in ipairs(shotHits) do
                            events[#events + 1] = { kind = "shot", t = sh.t, data = sh }
                        end
                    end
                    if #events > 1 then
                        table.sort(events, compareByT)
                    end
                    for _, ev in ipairs(events) do
                        if ev.kind == "shot" then
                            local h = ev.data
                            missile.hitShots = missile.hitShots or {}
                            missile.hitShots[h.shot] = true
                            enemies.fire:damageShot(h.shot, ip.damage, h.x, h.y)
                            emitInterceptRing(self, h.x, h.y, missile.impactStyle, step - flightTime * h.t)
                            if ip.consumeOnHit and missile.pierceCount < math.huge then
                                missile.pierceCount = missile.pierceCount - 1
                                if missile.pierceCount < 0 then
                                    swapRemove(self.missiles, i)
                                    removed = true
                                    break
                                end
                            end
                        else
                            local h = ev.data
                            missile.hitEnemies = missile.hitEnemies or {}
                            missile.hitEnemies[h.enemy] = true
                            enemies:damageEntity(h.target, missile.damage, h.x, h.y)
                            if (missile.empDuration or 0) > 0 and not (h.target and h.target.isBoss) and enemies.applyEmp then
                                enemies:applyEmp(h.enemy, missile.empDuration)
                            end
                            if not missile.shot.hit then
                                missile.shot.hit = true
                                self.shotsHit = self.shotsHit + 1
                            end
                            local impactSfx = missile.impactSfx ~= nil and missile.impactSfx or "impact"
                            if impactSfx ~= "" then Sfx.play(impactSfx) end
                            local impactStyle = missile.impactStyle or "rail_pierce"
                            local impactSpec = Turret.impactSpecs[impactStyle] or Turret.impactSpecs.rail_pierce
                            if impactSpec.emitEmbers then
                                for _ = 1, (impactSpec.emberCount or 5) do
                                    spawnSalvoEmber(self, h.x, h.y, 1, 0, 0, true)
                                end
                            end
                            self.explosions[#self.explosions + 1] = {
                                x = h.x, y = h.y,
                                radius = impactSpec.radius or 30,
                                age = step - flightTime * h.t,
                                lifetime = impactSpec.lifetime or self.explosionLifetime,
                                colors = impactSpec.colors or railColors,
                                style = impactStyle,
                                isSalvo = impactSpec.isSalvo == true,
                                sparkAngle = impactSpec.isSalvo and (math.random() * tau) or nil,
                            }
                            if missile.pierceCount < math.huge then
                                missile.pierceCount = missile.pierceCount - 1
                                if missile.pierceCount < 0 then
                                    swapRemove(self.missiles, i)
                                    removed = true
                                    break
                                end
                            end
                        end
                    end
                end
                if not removed and elapsed >= missile.lifetime then
                    swapRemove(self.missiles, i)
                end
            else
                local hitX, hitY, hitTime, hitIndex, hitEnemy
                local interceptedShot = nil
                local ip = missile.interceptProjectiles
                if enemies then
                    local frameStart = dt > 0 and (dt - remaining) / dt or 0
                    local frameEnd = dt > 0 and (dt - remaining + flightTime) / dt or 0
                    if isRocket then
                        if enemies.findSegmentHit then
                            hitX, hitY, hitTime, _, hitEnemy = enemies:findSegmentHit(oldX, oldY, missile.x, missile.y,
                                frameStart, frameEnd, camera, width, height, missile.lastHitEnemy)
                        end
                    elseif ip and enemies.fire and enemies.fire.findShotSegmentHits then
                        if enemies.findSegmentHit then
                            hitX, hitY, hitTime, hitIndex, hitEnemy = enemies:findSegmentHit(oldX, oldY, missile.x, missile.y,
                                frameStart, frameEnd, camera, width, height, missile.lastHitEnemy)
                        end
                        local shotHits = enemies.fire:findShotSegmentHits(oldX, oldY, missile.x, missile.y,
                            frameStart, frameEnd, ip.radiusBonus, missile.hitShots)
                        if #shotHits > 0 then
                            if ip.consumeOnHit and (not hitX or shotHits[1].t <= hitTime) then
                                interceptedShot = shotHits[1]
                            elseif not ip.consumeOnHit then
                                local maxT = hitX and hitTime or 1
                                for _, sh in ipairs(shotHits) do
                                    if sh.t <= maxT then
                                        missile.hitShots = missile.hitShots or {}
                                        missile.hitShots[sh.shot] = true
                                        enemies.fire:damageShot(sh.shot, ip.damage, sh.x, sh.y)
                                        emitInterceptRing(self, sh.x, sh.y, missile.impactStyle, step - flightTime * sh.t)
                                    end
                                end
                            end
                        end
                        if not interceptedShot and hitX and hitIndex then
                            local dmgTarget = (type(hitIndex) == "table" and hitIndex.isBoss) and hitIndex or hitEnemy
                            enemies:damageEntity(dmgTarget, missile.damage, hitX, hitY)
                        end
                    else
                        hitX, hitY, hitTime, hitEnemy = enemies:hitSegment(oldX, oldY, missile.x, missile.y,
                            frameStart, frameEnd, camera, width, height, missile.damage, missile.lastHitEnemy)
                    end
                end
                if interceptedShot then
                    enemies.fire:damageShot(interceptedShot.shot, ip.damage, interceptedShot.x, interceptedShot.y)
                    emitInterceptRing(self, interceptedShot.x, interceptedShot.y, missile.impactStyle,
                        step - flightTime * interceptedShot.t)
                    local impactSfx = missile.impactSfx ~= nil and missile.impactSfx or "impact"
                    if impactSfx ~= "" then Sfx.play(impactSfx, 1.15) end
                    swapRemove(self.missiles, i)
                elseif hitX or elapsed >= missile.lifetime then
                    local age = hitX and step - flightTime * hitTime or elapsed - missile.lifetime
                    local x, y = hitX or missile.x, hitY or missile.y
                    local hit = hitX ~= nil
                    local rRadius = missile.blastRadius
                        or (ModulesData.getByWeaponIndex(2) and ModulesData.getByWeaponIndex(2).blastRadius)
                        or 90
                    if enemies and isRocket then
                        local hitOffset = hitX and (flightTime * hitTime) or flightTime
                        local fraction = dt > 0 and (dt - remaining + hitOffset) / dt or 0
                        hit = enemies:hitArea(x, y, rRadius, fraction, camera, width, height, missile.damage)
                        if (missile.empDuration or 0) > 0 and enemies.applyEmpArea then
                            local empHit = enemies:applyEmpArea(x, y, rRadius, fraction, camera, width, height, missile.empDuration)
                            if empHit then hit = true end
                        end
                        if missile.slowField then
                            local sf = missile.slowField
                            local sfRadius = sf.radius or rRadius
                            self.slowFields[#self.slowFields + 1] = {
                                x = x, y = y,
                                radius = sfRadius,
                                duration = sf.duration or 5.0,
                                speedMult = sf.speedMult or 0.30,
                                age = 0,
                            }
                            if enemies.applySlowArea then
                                enemies:applySlowArea(x, y, sfRadius, sf.speedMult or 0.30, 0.15)
                            end
                            if enemies.fire and enemies.fire.applySlowArea then
                                enemies.fire:applySlowArea(x, y, sfRadius, sf.speedMult or 0.30, 0.15)
                            end
                            hit = true
                        end
                        if ip and enemies.fire and enemies.fire.damageShotsArea then
                            enemies.fire:damageShotsArea(x, y, rRadius, ip.damage)
                        end
                    elseif hitX and enemies and (missile.empDuration or 0) > 0 and hitEnemy and not hitEnemy.isBoss and enemies.applyEmp then
                        enemies:applyEmp(hitEnemy, missile.empDuration)
                    end
                    if hit and not missile.shot.hit then
                        missile.shot.hit = true
                        self.shotsHit = self.shotsHit + 1
                    end
                    local impactSfx = missile.impactSfx ~= nil and missile.impactSfx or "impact"
                    if (hitX or isRocket) and impactSfx ~= "" then Sfx.play(impactSfx) end
                    local impactStyle = missile.impactStyle or (isRocket and "salvo_spark" or "scatter_ring")
                    local impactSpec = Turret.impactSpecs[impactStyle] or Turret.impactSpecs.scatter_ring
                    if impactSpec.emitEmbers then
                        for _ = 1, (impactSpec.emberCount or 7) do
                            spawnSalvoEmber(self, x, y, 1, 0, 0, true)
                        end
                    end
                    if age < (impactSpec.lifetime or self.explosionLifetime) then
                        self.explosions[#self.explosions + 1] = {
                            x = x, y = y,
                            radius = isRocket and rRadius or impactSpec.radius,
                            age = age,
                            lifetime = impactSpec.lifetime or self.explosionLifetime,
                            colors = impactSpec.colors,
                            style = impactStyle,
                            isSalvo = impactSpec.isSalvo == true,
                            sparkAngle = impactSpec.isSalvo and (math.random() * tau) or nil,
                        }
                    end
                    if hitX and not isRocket and missile.chain and enemies then
                        triggerChainLightning(self, enemies, x, y, hitEnemy, missile.chain, missile.damage)
                    end
                    if hitX and not isRocket and (missile.bounces or 0) > 0 and enemies then
                        local nxt = nearestEnemy(enemies, x, y, x, y, camera, width, height, hitEnemy)
                        if nxt then
                            local bdx, bdy = nxt.x - x, nxt.y - y
                            local blen = math.sqrt(bdx * bdx + bdy * bdy)
                            if blen > 0 then
                                missile.bounces = missile.bounces - 1
                                missile.lastHitEnemy = hitEnemy
                                missile.startX, missile.startY = x, y
                                missile.x, missile.y = x, y
                                missile.vx, missile.vy = (bdx / blen) * missile.speed, (bdy / blen) * missile.speed
                                missile.age = 0
                                missile.lifetime = (missile.baseLifetime or self.missileLifetime) * 0.7
                            else
                                swapRemove(self.missiles, i)
                            end
                        else
                            swapRemove(self.missiles, i)
                        end
                    else
                        swapRemove(self.missiles, i)
                    end
                end
            end
        end
        if mineBlasts then
            for _, blast in ipairs(mineBlasts) do
                local br = blast.radius
                local brSq = br * br
                local baseDelay = blast.chainDelay or 0.08
                for _, other in ipairs(self.missiles) do
                    if other.fireMode == "mine" then
                        local odx, ody = other.x - blast.x, other.y - blast.y
                        local distSq = odx * odx + ody * ody
                        if distSq <= brSq then
                            local dist = math.sqrt(distSq)
                            local delay = baseDelay * (0.65 + 0.50 * math.min(1, dist / math.max(1, br)))
                            if other.chainTimer == nil or delay < other.chainTimer then
                                other.chainTimer = delay
                            end
                        end
                    end
                end
            end
        end
        remaining = remaining - step
        tickWeaponCooldowns(self, step, eps)

        -- Recharge ammo stockpiles passively regardless of firing input
        local function rechargeWeaponList(list)
            for idx, wCfg in ipairs(list) do
                if wCfg and wCfg.ammo then
                    local key = getWeaponKey(wCfg, idx)
                    local ammoSt = ensureAmmoState(wCfg, key)
                    if ammoSt then
                        if ammoSt.count < ammoSt.max then
                            ammoSt.rechargeTimer = ammoSt.rechargeTimer + step
                            while ammoSt.rechargeTimer >= ammoSt.rechargeInterval and ammoSt.count < ammoSt.max do
                                ammoSt.rechargeTimer = ammoSt.rechargeTimer - ammoSt.rechargeInterval
                                ammoSt.count = ammoSt.count + 1
                            end
                            if ammoSt.count >= ammoSt.max then
                                ammoSt.rechargeTimer = 0
                            end
                        else
                            ammoSt.rechargeTimer = 0
                        end
                    end
                end
            end
        end
        rechargeWeaponList(primaryWeapons)
        rechargeWeaponList(secondaryWeapons)

        local firedThisStep = false
        local anyReadyBlockedByBattery = false
        local frameFraction = dt > 0 and (dt - remaining) / dt or 0
        local function processWeaponList(list, isFiring)
            for idx, wCfg in ipairs(list) do
                if wCfg and (wCfg.weaponIndex or wCfg.fireMode) then
                    local key = getWeaponKey(wCfg, idx)
                    local cd = self.weaponCooldowns[key] or 0
                    if wCfg.droneBay and wCfg.droneBay.autoDeploy ~= false then
                        -- Auto-deployed drone bays spawn passively in Companions:update without manual activation.
                    elseif wCfg.kineticBarrier then
                        local kb = wCfg.kineticBarrier
                        if isFiring and not shipDead then
                            local drain = (kb.drainPerSec or 0) * step
                            if drain <= 0 or spendBatteryCost(ship, drain) then
                                local lbpBonus = wCfg.lowBatteryPower and ModuleEffects.computeLowBatteryPowerBonus(wCfg, ship) or 0
                                local effDr = math.min(0.95, (kb.damageReduction or 0.50) * (1 + lbpBonus))
                                barrierActiveThisFrame = {
                                    active = true,
                                    angle = self.angle,
                                    halfAngleRad = kb.halfAngleRad or math.rad(kb.halfAngleDeg or 12),
                                    damageReduction = effDr,
                                }
                                anyFiredDuringUpdate = true
                            else
                                anyReadyBlockedByBattery = true
                            end
                        end
                    elseif wCfg.spinUp then
                        local su = wCfg.spinUp
                        local suSt = ensureSpinUpState(wCfg, key)
                        local rampT = math.max(0.1, su.rampTime or 3.0)
                        local decayRate = math.max(0.1, su.decayRate or 1.5)
                        if isFiring and not shipDead then
                            local drain = (su.drainPerSec or 0) * step
                            local powered = (drain <= 0) or spendBatteryCost(ship, drain)
                            if powered then
                                suSt.heat = math.min(1, (suSt.heat or 0) + step / rampT)
                                if cd <= eps and canAffordWeapon(ship, wCfg) then
                                    local fired = self:fire(ship, mouseWorldX, mouseWorldY, enemies,
                                        frameFraction, camera, width, height, wCfg, { weapon = wCfg.weaponIndex, companions = companions, weaponKey = key, primaryWeapons = primaryWeapons })
                                    if fired ~= nil then
                                        local baseIv = getWeaponInterval(self, wCfg)
                                        local minIv = math.max(0.02, math.min(baseIv, su.minInterval or 0.06))
                                        setWeaponCooldown(self, key, baseIv + (minIv - baseIv) * suSt.heat)
                                        firedThisStep = true
                                        anyFiredDuringUpdate = true
                                        self.lowBatteryFlashTimer = 0
                                    end
                                end
                            else
                                suSt.heat = math.max(0, (suSt.heat or 0) - (step * decayRate) / rampT)
                                anyReadyBlockedByBattery = true
                            end
                        else
                            suSt.heat = math.max(0, (suSt.heat or 0) - (step * decayRate) / rampT)
                        end
                    elseif wCfg.charge then
                        local chSt = ensureChargeState(wCfg, key)
                        local maxTime = math.max(0.05, wCfg.charge.maxTime or 1.5)
                        local extraCost = wCfg.charge.extraBatteryCost or 0
                        if isFiring and not shipDead then
                            if cd <= eps then
                                if not chSt.held and not canAffordWeapon(ship, wCfg) then
                                    anyReadyBlockedByBattery = true
                                else
                                    chSt.held = true
                                    if chSt.chargeTime < maxTime and step > 0 then
                                        local remCharge = maxTime - chSt.chargeTime
                                        local chargeDt = math.min(step, remCharge)
                                        local drain = (extraCost / maxTime) * chargeDt
                                        if drain <= 0 or spendBatteryCost(ship, drain) then
                                            chSt.chargeTime = math.min(maxTime, chSt.chargeTime + chargeDt)
                                        end
                                    end
                                end
                            end
                        elseif chSt.held then
                            local ratio = math.max(0, math.min(1, chSt.chargeTime / maxTime))
                            chSt.chargeTime = 0
                            chSt.held = false
                            if not shipDead then
                                if canAffordWeapon(ship, wCfg) then
                                    local fired = self:fire(ship, mouseWorldX, mouseWorldY, enemies,
                                        frameFraction, camera, width, height, wCfg, { weapon = wCfg.weaponIndex, chargeRatio = ratio, companions = companions, weaponKey = key, primaryWeapons = primaryWeapons })
                                    if fired ~= nil then
                                        setWeaponCooldown(self, key, getWeaponInterval(self, wCfg))
                                        firedThisStep = true
                                        anyFiredDuringUpdate = true
                                        self.lowBatteryFlashTimer = 0
                                    end
                                else
                                    anyReadyBlockedByBattery = true
                                end
                            end
                        end
                    elseif isFiring and cd <= eps and not shipDead then
                        local ammoSt = ensureAmmoState(wCfg, key)
                        if ammoSt and ammoSt.count < 1 then
                            -- Waiting on ammo recharge
                        elseif canAffordWeapon(ship, wCfg) then
                            local fired = self:fire(ship, mouseWorldX, mouseWorldY, enemies,
                                frameFraction, camera, width, height, wCfg, { weapon = wCfg.weaponIndex, companions = companions, weaponKey = key, primaryWeapons = primaryWeapons })
                            if fired ~= nil then
                                if ammoSt then
                                    ammoSt.count = math.max(0, ammoSt.count - 1)
                                    setWeaponCooldown(self, key, math.max(0.02, wCfg.ammo.fireInterval or getWeaponInterval(self, wCfg)))
                                else
                                    setWeaponCooldown(self, key, getWeaponInterval(self, wCfg))
                                end
                                firedThisStep = true
                                anyFiredDuringUpdate = true
                                self.lowBatteryFlashTimer = 0
                            end
                        else
                            anyReadyBlockedByBattery = true
                        end
                    end
                end
            end
        end
        processWeaponList(primaryWeapons, firePrimary)
        processWeaponList(secondaryWeapons, fireSecondary)

        local nowAttackActive = hasPlayerAttackActive(self)
        local minCd, weaponCount = computeMinWeaponCooldown(self, indicatorWeapons)
        local shipDead = ship and ship.isDestroyed and ship:isDestroyed()
        local threshold = self.cooldownIndicatorThreshold or Turret.cooldownIndicatorThreshold or 1.0
        if shipDead or weaponCount == 0 or nowAttackActive then
            self.cooldownIndicatorActive = false
            self.cooldownIndicatorDuration = 0
            self.cooldownIndicatorRemaining = 0
        else
            local attackJustFinished = (prevAttackActive and not nowAttackActive) or firedThisStep
            if attackJustFinished then
                if minCd >= threshold - 1e-3 then
                    self.cooldownIndicatorActive = true
                    self.cooldownIndicatorDuration = minCd
                    self.cooldownIndicatorRemaining = minCd
                else
                    self.cooldownIndicatorActive = false
                    self.cooldownIndicatorDuration = 0
                    self.cooldownIndicatorRemaining = 0
                end
            elseif self.cooldownIndicatorActive then
                if minCd <= eps then
                    self.cooldownIndicatorActive = false
                    self.cooldownIndicatorDuration = 0
                    self.cooldownIndicatorRemaining = 0
                    self.lowBatteryFlashTimer = 0
                else
                    self.cooldownIndicatorRemaining = minCd
                    if minCd > (self.cooldownIndicatorDuration or 0) then
                        self.cooldownIndicatorDuration = minCd
                    end
                end
            end
        end
        if anyReadyBlockedByBattery and not firedThisStep and not nowAttackActive and not shipDead then
            local hasReadyOther = false
            local function checkReadyOther(list)
                for idx, wCfg in ipairs(list) do
                    if wCfg and (wCfg.weaponIndex or wCfg.fireMode) and canAffordWeapon(ship, wCfg) then
                        local key = getWeaponKey(wCfg, idx)
                        local cd = self.weaponCooldowns[key] or 0
                        if cd < threshold - 1e-3 then
                            hasReadyOther = true
                            return
                        end
                    end
                end
            end
            if firePrimary then checkReadyOther(primaryWeapons) end
            if not hasReadyOther and fireSecondary then checkReadyOther(secondaryWeapons) end
            if not hasReadyOther then
                lowBatteryTriggered = true
            end
        end
        prevAttackActive = nowAttackActive
    until remaining <= eps

    if ship then
        if ship and ship.setDirectionalBarrier then
        ship:setDirectionalBarrier(barrierActiveThisFrame)
    end
    end
    local finalAttackActive = hasPlayerAttackActive(self)
    local lowBatBlocked = lowBatteryTriggered and not anyFiredDuringUpdate and not shipDead
    local cooldownBlocked = firePressed and self.cooldownIndicatorActive and not anyFiredDuringUpdate and not finalAttackActive and not shipDead
    if lowBatBlocked then
        self.lowBatteryFlashTimer = self.lowBatteryFlashDuration or Turret.lowBatteryFlashDuration or 0.42
        if firePressed or not self.wasLowBatteryBlocked then
            Sfx.play("weapon_fail")
        end
    elseif cooldownBlocked then
        self.lowBatteryFlashTimer = self.lowBatteryFlashDuration or Turret.lowBatteryFlashDuration or 0.42
        Sfx.play("weapon_fail")
    elseif wasCdActive and not self.cooldownIndicatorActive and not lowBatBlocked then
        self.lowBatteryFlashTimer = 0
    end
    self.wasLowBatteryBlocked = lowBatBlocked
    self.wasPrimaryFiring = firePrimary and not shipDead
    self.wasSecondaryFiring = fireSecondary and not shipDead
    self.wasFiring = self.wasPrimaryFiring or self.wasSecondaryFiring

    local minCd = math.huge
    local cdKeys = self.weaponCooldownKeys
    if cdKeys then
        for i = 1, #cdKeys do
            local cd = self.weaponCooldowns[cdKeys[i]]
            if cd and cd < minCd then minCd = cd end
        end
    end
    self.cooldown = minCd < math.huge and minCd or 0

    -- Track active charge & ammo display for Turret:drawMount / replay
    local bestChargeRatio = 0
    local ammoDisp = nil
    local function inspectDisplay(list)
        for idx, wCfg in ipairs(list) do
            local key = getWeaponKey(wCfg, idx)
            if wCfg.charge and self.chargeStates[key] and self.chargeStates[key].held then
                local r = self.chargeStates[key].chargeTime / math.max(0.05, wCfg.charge.maxTime or 1.5)
                if r > bestChargeRatio then bestChargeRatio = r end
            end
            if wCfg.ammo and self.ammoStates[key] and not ammoDisp then
                local st = self.ammoStates[key]
                ammoDisp = { count = st.count, max = st.max }
            end
        end
    end
    inspectDisplay(primaryWeapons)
    inspectDisplay(secondaryWeapons)
    self.activeChargeRatio = bestChargeRatio
    self.activeAmmoDisplay = ammoDisp
end

function Turret:clearEffects()
    self:stopActiveBeams(0)
    self.missiles = {}
    self.explosions = {}
    self.salvoEmbers = {}
    self.beamParticles = {}
    self.dustParticles = {}
    self.beams = {}
    self.activeBeams = {}
    self.beam = nil
    self.burstQueue = {}
    self.weaponCooldowns = {}
    self.weaponCooldownKeys = {}
    self.ammoStates = {}
    self.chargeStates = {}
    self.activeChargeRatio = 0
    self.activeAmmoDisplay = nil
    self.cooldown = 0
    self.cooldownIndicatorActive = false
    self.cooldownIndicatorDuration = 0
    self.cooldownIndicatorRemaining = 0
    self.lowBatteryFlashTimer = 0
    self.wasFiring = false
    self.wasPrimaryFiring = false
    self.wasSecondaryFiring = false
    self.wasLowBatteryBlocked = false
end

function Turret:beginStageClear()
    self.burstQueue = {}
    self.chargeStates = {}
    self.activeChargeRatio = 0
    if self.activeBeams then
        for _, ch in ipairs(self.activeBeams) do
            releaseChannelSfx(ch)
        end
    end
    self.activeBeams = {}
    if self.beams then
        for _, b in ipairs(self.beams) do
            b.sustained = nil
            b.channel = nil
        end
    end
    for _, missile in ipairs(self.missiles) do
        if not missile.fading then
            local fadeSpan = missile.targetScreenX and 0.65 or 0.55
            missile.fading = true
            missile.fadeStartAge = missile.age
            missile.fadeEndAge = math.min(missile.lifetime, missile.age + fadeSpan)
        end
    end
end

function Turret:updateEffects(dt, camera, width, height)
    dt = math.max(0, dt or 0)
    if dt <= 0 then return end
    if self.activeBeams then
        for _, ch in ipairs(self.activeBeams) do
            releaseChannelSfx(ch)
        end
    end
    self.activeBeams = {}
    if self.beams then
        for _, b in ipairs(self.beams) do
            b.sustained = nil
            b.channel = nil
        end
    end
    self.cooldown = math.max(0, self.cooldown - dt)
    self.lowBatteryFlashTimer = math.max(0, (self.lowBatteryFlashTimer or 0) - dt)
    if self.cooldownIndicatorActive then
        self.cooldownIndicatorRemaining = math.max(0, (self.cooldownIndicatorRemaining or 0) - dt)
        if self.cooldownIndicatorRemaining <= 1e-9 then
            self.cooldownIndicatorActive = false
            self.cooldownIndicatorDuration = 0
            self.cooldownIndicatorRemaining = 0
        end
    end
    tickWeaponCooldowns(self, dt, 1e-9)

    local agedPrimary = false
    if self.beams then
        for bi = #self.beams, 1, -1 do
            local beam = self.beams[bi]
            if beam == self.beam then agedPrimary = true end
            beam.age = beam.age + dt
            if beam.age >= beamLifetime then
                if beam == self.beam then self.beam = nil end
                swapRemove(self.beams, bi)
            end
        end
    end
    if self.beam and not agedPrimary then
        self.beam.age = self.beam.age + dt
        if self.beam.age >= beamLifetime then
            self.beam = nil
        end
    end

    for i = #self.explosions, 1, -1 do
        local explosion = self.explosions[i]
        explosion.age = explosion.age + dt
        if explosion.age >= explosion.lifetime then
            swapRemove(self.explosions, i)
        end
    end
    updateSalvoEmbers(self, dt)
    updateBeamParticles(self, dt)
    updateDustParticles(self, dt)

    for i = #self.missiles, 1, -1 do
        local missile = self.missiles[i]
        local isRocket = missile.targetScreenX ~= nil
        local expireAt = missile.fadeEndAge or missile.lifetime
        local flightTime = math.min(dt, math.max(0, expireAt - missile.age))
        local elapsed = missile.age + dt
        missile.age = math.min(expireAt, elapsed)
        if isRocket then
            if camera and width and height then
                updateRocketPose(missile, camera, width, height)
                recordRocketTrail(missile)
            end
        elseif flightTime > 0 then
            if missile.launchPhase == "eject" then
                local damp = math.exp(-homingLaunch.ejectDrag * flightTime)
                missile.vx = missile.vx * damp
                missile.vy = missile.vy * damp
                missile.speed = math.max(1e-3, math.sqrt(missile.vx * missile.vx + missile.vy * missile.vy))
            end
            missile.x = missile.x + missile.vx * flightTime
            missile.y = missile.y + missile.vy * flightTime
            missile.distance = (missile.distance or 0) + (missile.speed or 0) * flightTime
            if missile.ignited then
                recordRocketTrail(missile, homingLaunch.trailPoints)
            end
        end
        if elapsed >= expireAt - 1e-9 then
            swapRemove(self.missiles, i)
        end
    end
end

require("src.combat.turret_render")(Turret, {
    beamLifetime = beamLifetime,
    explosionColors = explosionColors,
    emberHash = emberHash,
    railColors = railColors,
    plasmaColors = plasmaColors,
    mineColors = mineColors,
    empColors = empColors,
})
require("src.combat.turret_replay")(Turret, {
    beamLifetime = beamLifetime,
})

return Turret
