local Deps = require("src.core.deps")
local tau = 2 * math.pi

return function(Turret, deps)
Deps.check("turret_replay", deps, { "beamLifetime" })
local beamLifetime = deps.beamLifetime

local function copyTrail(trail)
    if not trail or #trail == 0 then return nil end
    local copy = {}
    for i = 1, #trail do
        local pt = trail[i]
        copy[i] = { x = pt.x, y = pt.y }
    end
    return copy
end

local function lerpAngleTurret(a, b, t)
    local diff = (b - a + math.pi) % tau - math.pi
    return (a + diff * t) % tau
end

function Turret:captureReplayState(caps)
    local missileCap = (caps and caps.missiles) or 256
    local beamCap = (caps and caps.beams) or 64
    local expCap = (caps and caps.explosions) or 256
    local emberCap = (caps and caps.embers) or 256
    local beamParticleCap = (caps and caps.beamParticles) or (caps and caps.embers) or 256
    local dustParticleCap = (caps and caps.dustParticles) or (caps and caps.embers) or 160

    local missiles = {}
    local mList = self.missiles or {}
    local mCnt = math.min(#mList, missileCap)
    for i = 1, mCnt do
        local src = mList[i]
        missiles[i] = {
            id = src.id,
            x = src.x or 0,
            y = src.y or 0,
            vx = src.vx or 0,
            vy = src.vy or 0,
            speed = src.speed or 1,
            age = src.age or 0,
            lifetime = src.lifetime or Turret.missileLifetime,
            distance = src.distance or 0,
            fireMode = src.fireMode,
            style = src.style,
            targetScreenX = src.targetScreenX and 1 or nil,
            fading = src.fading,
            fadeStartAge = src.fadeStartAge,
            fadeEndAge = src.fadeEndAge,
            spinAngle = src.spinAngle,
            armDelay = src.armDelay,
            chainTimer = src.chainTimer,
            chargeRatio = src.chargeRatio,
            ignited = src.ignited,
            ignitionAge = src.ignitionAge,
            facingAngle = src.facingAngle,
            launchPhase = src.launchPhase,
            trail = copyTrail(src.trail),
        }
    end

    local bList = (self.beams and #self.beams > 0) and self.beams or (self.beam and { self.beam } or {})
    local beams = {}
    local bCnt = math.min(#bList, beamCap)
    for i = 1, bCnt do
        local src = bList[i]
        beams[i] = {
            x = src.x or 0,
            y = src.y or 0,
            dx = src.dx or 0,
            dy = src.dy or -1,
            hitX = src.hitX,
            hitY = src.hitY,
            age = src.age or 0,
            phase = src.phase or 0,
            style = src.style,
            sustained = src.sustained and true or nil,
        }
    end

    local exList = self.explosions or {}
    local explosions = {}
    local exCnt = math.min(#exList, expCap)
    for i = 1, exCnt do
        local src = exList[i]
        explosions[i] = {
            x = src.x or 0,
            y = src.y or 0,
            radius = src.radius or 41,
            age = src.age or 0,
            lifetime = src.lifetime or Turret.explosionLifetime,
            style = src.style,
            colors = src.colors,
            isSalvo = src.isSalvo == true,
            sparkAngle = src.sparkAngle,
        }
    end

    local emList = self.salvoEmbers or {}
    local salvoEmbers = {}
    local emCnt = math.min(#emList, emberCap)
    for i = 1, emCnt do
        local src = emList[i]
        salvoEmbers[i] = {
            x = src.x or 0,
            y = src.y or 0,
            vx = src.vx or 0,
            vy = src.vy or 0,
            drag = src.drag or 3.2,
            age = src.age or 0,
            lifetime = src.lifetime or 0.35,
            size = src.size or 1.5,
            r = src.r or 1,
            g = src.g or 1,
            b = src.b or 1,
        }
    end

    local bpList = self.beamParticles or {}
    local beamParticles = {}
    local bpCnt = math.min(#bpList, beamParticleCap)
    for i = 1, bpCnt do
        local src = bpList[i]
        beamParticles[i] = {
            x = src.x or 0,
            y = src.y or 0,
            vx = src.vx or 0,
            vy = src.vy or 0,
            dx = src.dx or 0,
            dy = src.dy or -1,
            drag = src.drag or 3.2,
            age = src.age or 0,
            lifetime = src.lifetime or 0.25,
            size = src.size or 1.2,
            streak = src.streak or 0,
            seed = src.seed or 0,
            r = src.r or 1,
            g = src.g or 1,
            b = src.b or 1,
        }
    end

    local dpList = self.dustParticles or {}
    local dustParticles = {}
    local dpCnt = math.min(#dpList, dustParticleCap)
    for i = 1, dpCnt do
        local src = dpList[i]
        dustParticles[i] = {
            x = src.x or 0,
            y = src.y or 0,
            vx = src.vx or 0,
            vy = src.vy or 0,
            drag = src.drag or 4.5,
            age = src.age or 0,
            lifetime = src.lifetime or 0.45,
            size = src.size or 1.8,
            grow = src.grow or 1.2,
            alpha = src.alpha or 0.25,
            r = src.r or 0.7,
            g = src.g or 0.73,
            b = src.b or 0.78,
        }
    end

    return {
        angle = self.angle or 0,
        weapon = self.weapon,
        activeChargeRatio = self.activeChargeRatio or 0,
        activeAmmoDisplay = self.activeAmmoDisplay and {
            count = self.activeAmmoDisplay.count or 0,
            max = self.activeAmmoDisplay.max or 0,
        } or nil,
        cooldownIndicatorActive = self.cooldownIndicatorActive == true,
        cooldownIndicatorDuration = self.cooldownIndicatorDuration or 0,
        cooldownIndicatorRemaining = self.cooldownIndicatorRemaining or 0,
        lowBatteryFlashTimer = self.lowBatteryFlashTimer or 0,
        missiles = missiles,
        beams = beams,
        explosions = explosions,
        salvoEmbers = salvoEmbers,
        beamParticles = beamParticles,
        dustParticles = dustParticles,
    }
end

function Turret.buildReplayProxy(s0, s1, alpha, dt)
    if not s0 then return nil end
    local t = alpha or 0
    local nextS = s1 or s0
    local step = math.max(0, dt or 0)

    local nextMissilesById = {}
    if s1 and s1.missiles then
        for _, m in ipairs(s1.missiles) do
            if m.id ~= nil then
                nextMissilesById[m.id] = m
            end
        end
    end

    local missiles = {}
    for _, m0 in ipairs(s0.missiles or {}) do
        local m1 = m0.id ~= nil and nextMissilesById[m0.id] or nil
        if m1 then
            local spd = (m0.speed or 1) + ((m1.speed or m0.speed or 1) - (m0.speed or 1)) * t
            missiles[#missiles + 1] = {
                id = m0.id,
                x = (m0.x or 0) + ((m1.x or m0.x or 0) - (m0.x or 0)) * t,
                y = (m0.y or 0) + ((m1.y or m0.y or 0) - (m0.y or 0)) * t,
                vx = (m0.vx or 0) + ((m1.vx or m0.vx or 0) - (m0.vx or 0)) * t,
                vy = (m0.vy or 0) + ((m1.vy or m0.vy or 0) - (m0.vy or 0)) * t,
                speed = spd,
                age = (m0.age or 0) + ((m1.age or m0.age or 0) - (m0.age or 0)) * t,
                lifetime = m0.lifetime,
                distance = (m0.distance or 0) + ((m1.distance or m0.distance or 0) - (m0.distance or 0)) * t,
                fireMode = m0.fireMode,
                style = m0.style,
                targetScreenX = m0.targetScreenX,
                fading = m0.fading,
                fadeStartAge = m0.fadeStartAge,
                fadeEndAge = m0.fadeEndAge,
                spinAngle = (m0.spinAngle and m1.spinAngle) and (m0.spinAngle + (m1.spinAngle - m0.spinAngle) * t) or m0.spinAngle,
                armDelay = m0.armDelay,
                chainTimer = m0.chainTimer,
                chargeRatio = m0.chargeRatio,
                ignited = m0.ignited,
                ignitionAge = m0.ignitionAge and (m0.ignitionAge + ((m1.ignitionAge or m0.ignitionAge) - m0.ignitionAge) * t) or nil,
                facingAngle = (m0.facingAngle and m1.facingAngle) and lerpAngleTurret(m0.facingAngle, m1.facingAngle, t) or m0.facingAngle,
                launchPhase = m0.launchPhase,
                trail = copyTrail(m0.trail),
            }
        else
            local age = (m0.age or 0) + step
            local maxLife = m0.fadeEndAge or m0.lifetime or Turret.missileLifetime
            if age < maxLife then
                local vx = m0.vx or 0
                local vy = m0.vy or 0
                local spd = m0.speed or math.sqrt(vx * vx + vy * vy)
                missiles[#missiles + 1] = {
                    id = m0.id,
                    x = (m0.x or 0) + vx * step,
                    y = (m0.y or 0) + vy * step,
                    vx = vx,
                    vy = vy,
                    speed = spd,
                    age = age,
                    lifetime = m0.lifetime,
                    distance = (m0.distance or 0) + spd * step,
                    fireMode = m0.fireMode,
                    style = m0.style,
                    targetScreenX = m0.targetScreenX,
                    fading = m0.fading,
                    fadeStartAge = m0.fadeStartAge,
                    fadeEndAge = m0.fadeEndAge,
                    spinAngle = m0.spinAngle and (m0.spinAngle + step * 3.0) or nil,
                    armDelay = m0.armDelay,
                    chainTimer = m0.chainTimer,
                    chargeRatio = m0.chargeRatio,
                    ignited = m0.ignited,
                    ignitionAge = m0.ignitionAge and (m0.ignitionAge + step) or nil,
                    facingAngle = m0.facingAngle,
                    launchPhase = m0.launchPhase,
                    trail = copyTrail(m0.trail),
                }
            end
        end
    end

    local beams = {}
    for _, b in ipairs(s0.beams or {}) do
        local age = (b.age or 0) + step
        if age < Turret.beamLifetime then
            beams[#beams + 1] = {
                x = b.x or 0,
                y = b.y or 0,
                dx = b.dx or 0,
                dy = b.dy or -1,
                hitX = b.hitX,
                hitY = b.hitY,
                age = age,
                phase = (b.phase or 0) + step,
                style = b.style,
                sustained = b.sustained,
            }
        end
    end

    local explosions = {}
    for _, ex in ipairs(s0.explosions or {}) do
        local age = (ex.age or 0) + step
        local life = ex.lifetime or Turret.explosionLifetime
        if age < life then
            explosions[#explosions + 1] = {
                x = ex.x or 0,
                y = ex.y or 0,
                radius = ex.radius or 41,
                age = age,
                lifetime = life,
                style = ex.style,
                colors = ex.colors,
                isSalvo = ex.isSalvo == true,
                sparkAngle = ex.sparkAngle,
            }
        end
    end

    local salvoEmbers = {}
    for _, em in ipairs(s0.salvoEmbers or {}) do
        local age = (em.age or 0) + step
        local life = em.lifetime or 0.35
        if age < life then
            local damp = step > 0 and math.exp(-(em.drag or 3.2) * step) or 1
            local vx = (em.vx or 0) * damp
            local vy = (em.vy or 0) * damp
            salvoEmbers[#salvoEmbers + 1] = {
                x = (em.x or 0) + vx * step,
                y = (em.y or 0) + vy * step,
                vx = vx,
                vy = vy,
                drag = em.drag or 3.2,
                age = age,
                lifetime = life,
                size = em.size or 1.5,
                r = em.r or 1,
                g = em.g or 1,
                b = em.b or 1,
            }
        end
    end

    local beamParticles = {}
    for _, bp in ipairs(s0.beamParticles or {}) do
        local age = (bp.age or 0) + step
        local life = bp.lifetime or 0.25
        if age < life then
            local damp = step > 0 and math.exp(-(bp.drag or 3.2) * step) or 1
            local vx = (bp.vx or 0) * damp
            local vy = (bp.vy or 0) * damp
            beamParticles[#beamParticles + 1] = {
                x = (bp.x or 0) + vx * step,
                y = (bp.y or 0) + vy * step,
                vx = vx,
                vy = vy,
                dx = bp.dx or 0,
                dy = bp.dy or -1,
                drag = bp.drag or 3.2,
                age = age,
                lifetime = life,
                size = bp.size or 1.2,
                streak = bp.streak or 0,
                seed = bp.seed or 0,
                r = bp.r or 1,
                g = bp.g or 1,
                b = bp.b or 1,
            }
        end
    end

    local dustParticles = {}
    for _, dp in ipairs(s0.dustParticles or {}) do
        local age = (dp.age or 0) + step
        local life = dp.lifetime or 0.45
        if age < life then
            local damp = step > 0 and math.exp(-(dp.drag or 4.5) * step) or 1
            local vx = (dp.vx or 0) * damp
            local vy = (dp.vy or 0) * damp
            dustParticles[#dustParticles + 1] = {
                x = (dp.x or 0) + vx * step,
                y = (dp.y or 0) + vy * step,
                vx = vx,
                vy = vy,
                drag = dp.drag or 4.5,
                age = age,
                lifetime = life,
                size = dp.size or 1.8,
                grow = dp.grow or 1.2,
                alpha = dp.alpha or 0.25,
                r = dp.r or 0.7,
                g = dp.g or 0.73,
                b = dp.b or 0.78,
            }
        end
    end

    local cdActive = s0.cooldownIndicatorActive == true
    local cdDur = s0.cooldownIndicatorDuration or 0
    local cdRem = s0.cooldownIndicatorRemaining or 0
    if cdActive and cdDur > 0 then
        local nextRem = nextS.cooldownIndicatorActive and (nextS.cooldownIndicatorRemaining or 0) or math.max(0, cdRem - step)
        cdRem = cdRem + (nextRem - cdRem) * t
        if cdRem <= 1e-6 then
            cdActive = false
            cdDur = 0
            cdRem = 0
        end
    else
        cdActive = false
        cdDur = 0
        cdRem = 0
    end
    local lowBatTimer = math.max(0, (s0.lowBatteryFlashTimer or 0) - step)

    return setmetatable({
        angle = lerpAngleTurret(s0.angle or 0, nextS.angle or s0.angle or 0, t),
        weapon = s0.weapon,
        activeChargeRatio = (s0.activeChargeRatio or 0) + ((nextS.activeChargeRatio or s0.activeChargeRatio or 0) - (s0.activeChargeRatio or 0)) * t,
        activeAmmoDisplay = s0.activeAmmoDisplay,
        cooldownIndicatorActive = cdActive,
        cooldownIndicatorDuration = cdDur,
        cooldownIndicatorRemaining = cdRem,
        lowBatteryFlashTimer = lowBatTimer,
        missiles = missiles,
        beams = beams,
        explosions = explosions,
        salvoEmbers = salvoEmbers,
        beamParticles = beamParticles,
        dustParticles = dustParticles,
    }, Turret)
end

end
