local Arena = require("src.core.arena")
local Collision = require("src.core.collision")
local Sfx = require("src.audio.sfx")
local Units = require("src.core.units")
local Ship = {}
Ship.__index = Ship

Ship.thrust = 350
Ship.brake = 2.5
Ship.maxSpeed = 250
Ship.turnSpeed = 4.5
Ship.radius = 23
Ship.shieldMargin = 1.3
Ship.destructionDuration = 0.7
Ship.hitInvulnDuration = 0.5
Ship.invulnBlinkInterval = 0.05
Ship.driftThreshold = 50
Ship.driftDeceleration = 100
Ship.brakeStopSpeed = 10
Ship.naturalDrag = 0.5
Ship.boostSpeed = 450
Ship.boostThrust = 1800
Ship.boostHold = 0.48
Ship.boostFalloff = 0
Ship.boostDuration = Ship.boostHold + Ship.boostFalloff
Ship.boostMinDuration = 0.2
Ship.boostMinCooldown = 0.5
Ship.boostOverspeedDecay = 8
Ship.boostCost = 250
Ship.boostFailDuration = 0.48
Ship.batteryRecharge = 120
Ship.shieldRegen = 0
Ship.shieldRegenBatteryCost = 0
Ship.shieldRegenDelay = 2.0
Ship.wrapBonusSpeed = 110
Ship.combatPower = 100
Ship.hitKnockbackSpeed = 190
Ship.hullKnockbackSpeed = 270
Ship.knockbackDecay = 14
Ship.mass = 1.6
Ship.massWeightScale = 60
Ship.minMass = 0.5
Ship.pushDecay = 8
Ship.maxPushSpeed = 260

function Ship.massFromWeight(weight)
    if not weight or weight <= 0 then
        return Ship.mass
    end
    return math.max(Ship.minMass or 0.5, weight / (Ship.massWeightScale or 60))
end

function Ship.new(width, height)
    return setmetatable({
        x = width / 2, y = height / 2,
        vx = 0, vy = 0, angle = 0,
        wrapVx = 0, wrapVy = 0,
        knockVx = 0, knockVy = 0,
        pushVx = 0, pushVy = 0,
        mass = Ship.mass,
        accelerating = false, braking = false,
        turnSpeed = Ship.turnSpeed, baseTurnSpeed = Ship.turnSpeed,
        brake = Ship.brake, baseBrake = Ship.brake,
        boosting = false, boostLockout = false, boostSfxHandle = nil,
        boostRemaining = 0, boostMinRemaining = 0, boostLevel = 0,
        boostCooldownTimer = 0,
        boostDuration = Ship.boostDuration, baseBoostDuration = Ship.boostDuration,
        boostHold = Ship.boostDuration, boostFalloff = 0,
        boostX = 0, boostY = -1,
        boostFailTimer = 0, boostFailSeed = 0,
        boostFailOriginX = width / 2, boostFailOriginY = height / 2, boostFailAngle = 0,
        shield = 1000, maxShield = 1000,
        shieldRegen = 0, shieldRegenBatteryCost = 0,
        shieldRegenDelay = Ship.shieldRegenDelay, shieldRegenTimer = 0,
        armor = 1000, maxArmor = 1000,
        hull = 3, maxHull = 3,
        battery = 1000, maxBattery = 1000,
        baseMaxShield = 1000, baseMaxArmor = 1000, baseMaxBattery = 1000,
        baseShieldRegen = 0, baseShieldRegenBatteryCost = 0,
        baseBatteryRecharge = Ship.batteryRecharge,
        baseMaxSpeed = Ship.maxSpeed, baseBoostSpeed = Ship.boostSpeed,
        baseBoostThrust = Ship.boostThrust,
        baseBoostCost = Ship.boostCost, baseThrustBatteryCost = 0,
        thrustBatteryCost = 0,
        baseWrapBonusSpeed = Ship.wrapBonusSpeed,
        wrapBonusSpeed = Ship.wrapBonusSpeed,
        totalWeight = 0,
        wrapInvulnDuration = 0, invulnTimer = 0, invulnDuration = 0, wrapEvents = 0,
        combatPower = Ship.combatPower,
        damageCount = 0,
        hullDamageCount = 0,
        lastHitLayer = nil,
        shieldDamageTaken = 0,
        armorDamageTaken = 0,
        damageReduction = 0,
        batteryReserve = 0,
        passiveBatteryDrain = 0,
        damageRecoveryEffects = {},
        damageRecoveryStacks = {},
        hullHitArmorRegenEffects = {},
        hullHitArmorRegen = nil,
        boostShieldRegenEffects = {},
        boostShieldRegenBuff = nil,
        phaseShift = nil,
        phaseShiftState = nil,
        boostFlame = nil,
        boostFlameTickTimers = {},
        disableBoost = false,
        decelEnergyGain = 0,
        overdriveMaxDuration = 0,
        overdrivePenalty = 0.5,
        overdriveActive = false,
        overdriveTimer = 0,
        overdriveExhausted = false,
        speedEvasion = nil,
        evadeFlashTimer = 0,
        batteryRechargeDelay = 0,
        batteryRechargeTimer = 0,
        fullShieldBatteryRechargeMult = 1.0,
        damageToBatteryRatio = 0,
        knockbackReduction = 0,
        brakingDamageReduction = 0,
        speedScaledEvasions = {},
        velocityAmmoPctPerKm = 0,
        flywheelDuration = 0,
        flywheelTimer = 0,
        phaseAmpDuration = 0,
        phaseAmpTimer = 0,
        directionalBarrier = nil,
    }, Ship)
end

function Ship:speed()
    return math.sqrt(self.vx * self.vx + self.vy * self.vy)
end

-- The wrap bonus is part of world motion and is kept separate from flight speed.
function Ship:worldVelocity()
    return self.vx + self.wrapVx + (self.knockVx or 0), self.vy + self.wrapVy + (self.knockVy or 0)
end

function Ship:hasShield()
    return self.maxShield > 0 and self.shield > 0
end

function Ship:hitRadius()
    return self:hasShield() and self.radius * self.shieldMargin or self.radius
end

function Ship:isDestroyed()
    return self.hull <= 0
end

function Ship:isInvulnerable()
    return (self.invulnTimer or 0) > 0
end

function Ship:invulnBlinkAlpha()
    if not self:isInvulnerable() then return 1, 0 end
    local duration = math.max(self.invulnDuration or self.hitInvulnDuration, self.invulnTimer)
    local elapsed = math.max(0, duration - self.invulnTimer)
    local cycle = math.floor((elapsed + 1e-9) / self.invulnBlinkInterval) % 2
    if cycle == 0 then
        return 1, 0.85
    end
    return 0.22, 0
end

function Ship:grantInvulnerability(duration)
    if not duration or duration <= 0 then return end
    if duration > (self.invulnTimer or 0) then
        self.invulnTimer = duration
        self.invulnDuration = duration
    end
end

function Ship:setBoostDuration(duration)
    local d = math.max(0, tonumber(duration) or 0)
    self.boostDuration = d
    self.boostHold = d
    self.boostFalloff = 0
    if (self.boostRemaining or 0) > d then
        self.boostRemaining = d
    end
    if (self.boostMinRemaining or 0) > d then
        self.boostMinRemaining = d
    end
end

function Ship:stopBoost(lockout)
    local wasBoosting = self.boosting or (self.boostRemaining or 0) > 0
    self.boosting = false
    self.boostRemaining = 0
    self.boostMinRemaining = 0
    self.boostLevel = 0
    if wasBoosting then
        local minCooldown = self.boostMinCooldown ~= nil and self.boostMinCooldown or (Ship.boostMinCooldown or 0.5)
        local cooldown = math.max(minCooldown, self.boostCooldown or 0)
        if cooldown > (self.boostCooldownTimer or 0) then
            self.boostCooldownTimer = cooldown
        end
    end
    if lockout then
        self.boostLockout = true
    end
    if self.boostSfxHandle then
        local handle = self.boostSfxHandle
        self.boostSfxHandle = nil
        if Sfx.stopSustained then
            Sfx.stopSustained(handle, Sfx.SUSTAINED_FADE_OUT)
        end
    end
end

function Ship:setPosition(x, y)
    if x ~= nil then self.x = x end
    if y ~= nil then self.y = y end
end

function Ship:displaceWrapped(dx, dy, width, height)
    self.x = (self.x + (dx or 0)) % (width or Arena.width)
    self.y = (self.y + (dy or 0)) % (height or Arena.height)
end

function Ship:setVelocity(vx, vy)
    self.vx = vx or 0
    self.vy = vy or 0
end

function Ship:setPose(x, y, angle, vx, vy)
    if x ~= nil then self.x = x end
    if y ~= nil then self.y = y end
    if angle ~= nil then self.angle = angle end
    if vx ~= nil then self.vx = vx end
    if vy ~= nil then self.vy = vy end
end

function Ship:setExternalPush(vx, vy)
    self.pushVx = vx or 0
    self.pushVy = vy or 0
end

function Ship:clearInvulnerability()
    self.invulnTimer = 0
    self.invulnDuration = 0
end

function Ship:setDirectionalBarrier(barrier)
    self.directionalBarrier = barrier
end

function Ship:restoreVitals(opts)
    if not opts then return end
    local maxS = self.maxShield or 0
    local maxA = self.maxArmor or 0
    local maxH = self.maxHull or 3
    if opts.fullShield then
        self.shield = maxS
    elseif opts.shieldDelta and maxS > 0 then
        self.shield = math.min(maxS, (self.shield or 0) + opts.shieldDelta)
    end
    if opts.fullArmor then
        self.armor = maxA
    else
        if opts.minArmor and maxA > 0 and (self.armor or 0) < opts.minArmor then
            self.armor = math.min(maxA, opts.minArmor)
        end
        if opts.armorDelta and maxA > 0 then
            self.armor = math.min(maxA, (self.armor or 0) + opts.armorDelta)
        end
    end
    if opts.fullHull then
        self.hull = maxH
    elseif opts.hullDelta then
        self.hull = math.min(maxH, (self.hull or 0) + opts.hullDelta)
    end
end

function Ship:resetMotionForTransition(x, y)
    if x ~= nil then self.x = x end
    if y ~= nil then self.y = y end
    self.vx, self.vy, self.wrapVx, self.wrapVy = 0, 0, 0, 0
    self.knockVx, self.knockVy = 0, 0
    self.pushVx, self.pushVy = 0, 0
    self:clearInvulnerability()
    self:stopBoost(false)
    self.boostFailTimer = 0
    self.boostCooldownTimer = 0
    self.accelerating, self.braking = false, false
end

function Ship:setWarpPose(opts)
    if not opts then return end
    if opts.x ~= nil then self.x = opts.x end
    if opts.y ~= nil then self.y = opts.y end
    if opts.angle ~= nil then self.angle = opts.angle end
    if opts.vx ~= nil then self.vx = opts.vx end
    if opts.vy ~= nil then self.vy = opts.vy end
    self.wrapVx, self.wrapVy = 0, 0
    if opts.dirX ~= nil then self.boostX = opts.dirX end
    if opts.dirY ~= nil then self.boostY = opts.dirY end
    local level = opts.boostLevel or 0
    self.boostLevel = level
    self.accelerating = opts.accelerating == true
    self.braking = false
    self.boostRemaining = level > 0 and (level * ((self.boostHold or 0) + (self.boostFalloff or 0))) or 0
end

function Ship:finishWarpPose(x, y, angle, exitSpeed)
    local a = angle or self.angle or 0
    local spd = exitSpeed or 42
    self.x = x
    self.y = y
    self.angle = a
    self.vx = math.sin(a) * spd
    self.vy = -math.cos(a) * spd
    self.wrapVx, self.wrapVy = 0, 0
    self:clearInvulnerability()
    self:stopBoost(false)
    self.boostLockout = false
    self.accelerating = false
    self.braking = false
end

function Ship:applyBuild(build, opts)
    if not build then return end
    local prevMaxShield, prevMaxArmor, prevMaxBattery = self.maxShield, self.maxArmor, self.maxBattery
    local resetVitals = opts and opts.resetVitals == true

    if build.fromChassis then
        self.chassisId = build.chassisId or self.chassisId or "striker"
        self.maxShield = build.noShield and 0 or (build.maxShield or 0)
        self.shieldRegen = build.noShield and 0 or (build.shieldRegen or 0)
        self.shieldRegenBatteryCost = build.noShield and 0 or (build.shieldRegenBatteryCost or 0)
        self.shieldRegenDelay = build.shieldRegenDelay ~= nil and build.shieldRegenDelay or Ship.shieldRegenDelay
        self.maxArmor = build.maxArmor or 0
        self.maxHull = build.maxHull or self.maxHull or 3
        self.maxBattery = build.maxBattery or 0
        self.batteryRecharge = build.batteryRecharge or 0
        self.totalWeight = build.totalWeight or 0
        self.mass = Ship.massFromWeight(self.totalWeight)
        self.maxSpeed = build.maxSpeed or 0
        self.thrust = build.acceleration ~= nil and build.acceleration or (build.thrust ~= nil and build.thrust or Ship.thrust)
        self.boostSpeed = build.boostSpeed or 0
        self.boostThrust = build.boostAcceleration ~= nil and build.boostAcceleration
            or (build.boostThrust ~= nil and build.boostThrust or (self.boostSpeed > 0 and Ship.boostThrust or 0))
        local duration = build.boostDuration ~= nil and build.boostDuration or (self.boostSpeed > 0 and Ship.boostDuration or 0)
        self:setBoostDuration(duration)
        self.boostCost = build.boostCost ~= nil and math.max(0, build.boostCost) or Ship.boostCost
        self.thrustBatteryCost = build.thrustBatteryCost or 0
        self.wrapBonusSpeed = (self.baseWrapBonusSpeed or Ship.wrapBonusSpeed) * (build.wrapSpeedMult or 1)
        self.turnSpeed = build.turnSpeed ~= nil and build.turnSpeed or Ship.turnSpeed
        self.brake = build.brake ~= nil and build.brake or Ship.brake
        self.wrapInvulnDuration = build.wrapInvulnDuration or 0
    else
        self.maxShield = build.noShield and 0 or (self.baseMaxShield + (build.maxShieldBonus or 0))
        self.shieldRegen = build.noShield and 0 or ((self.baseShieldRegen or 0) + (build.shieldRegenBonus or 0))
        self.shieldRegenBatteryCost = build.noShield and 0 or ((self.baseShieldRegenBatteryCost or 0) + (build.shieldRegenBatteryCostBonus or 0))
        self.shieldRegenDelay = build.shieldRegenDelay ~= nil and build.shieldRegenDelay
            or (Ship.shieldRegenDelay * (build.shieldRegenDelayMult or 1))
        self.maxArmor = self.baseMaxArmor + (build.maxArmorBonus or 0)
        self.maxBattery = self.baseMaxBattery + (build.maxBatteryBonus or 0)
        self.batteryRecharge = (self.baseBatteryRecharge + (build.batteryRechargeBonus or 0)) * (build.batteryRechargeMult or 1)
        self.maxSpeed = self.baseMaxSpeed + (build.maxSpeedBonus or 0)
        self.boostSpeed = self.baseBoostSpeed + (build.boostSpeedBonus or 0)
        self.boostThrust = (self.baseBoostThrust or Ship.boostThrust) + (build.boostThrustBonus or 0)
        self:setBoostDuration((self.baseBoostDuration or Ship.boostDuration) + (build.boostDurationBonus or 0))
        self.boostCost = math.max(0, self.baseBoostCost + (build.boostCostBonus or 0))
        self.thrustBatteryCost = (self.baseThrustBatteryCost or 0) + (build.thrustBatteryCostBonus or 0)
        self.wrapBonusSpeed = (self.baseWrapBonusSpeed or Ship.wrapBonusSpeed) * (build.wrapSpeedMult or 1)
        self.turnSpeed = math.max(0, (self.baseTurnSpeed or Ship.turnSpeed) + (build.turnSpeedBonus or 0))
        self.brake = math.max(0, (self.baseBrake or Ship.brake) + (build.brakeBonus or 0))
        self.wrapInvulnDuration = build.wrapInvulnDuration or 0
        if build.totalWeight and build.totalWeight > 0 then
            self.totalWeight = build.totalWeight
            self.mass = Ship.massFromWeight(self.totalWeight)
        end
    end

    if resetVitals then
        self.damageRecoveryStacks = {}
        self.hullHitArmorRegen = nil
        self.boostShieldRegenBuff = nil
        self.phaseShiftState = nil
        self.boostFlameTickTimers = {}
        self.boostCooldownTimer = 0
        self.overdriveActive = false
        self.overdriveTimer = 0
        self.overdriveExhausted = false
        self.batteryRechargeTimer = 0
        self.evadeFlashTimer = 0
        self.flywheelTimer = 0
        self.phaseAmpTimer = 0
        self.directionalBarrier = nil
    end

    self.damageReduction = build.damageReduction or 0
    self.batteryReserve = build.batteryReserve or 0
    self.passiveBatteryDrain = build.passiveBatteryDrain or 0
    self.damageRecoveryEffects = build.damageRecoveryEffects or {}
    self.hullHitArmorRegenEffects = build.hullHitArmorRegenEffects or {}
    self.boostShieldRegenEffects = build.boostShieldRegenEffects or {}
    self.phaseShift = build.phaseShift
    self.boostFlame = build.boostFlame
    self.disableBoost = build.disableBoost == true
    self.decelEnergyGain = build.decelEnergyGain or 0
    self.overdriveMaxDuration = build.overdrive and build.overdrive.maxDuration or 0
    self.overdrivePenalty = build.overdrive and build.overdrive.recoveryPenalty or 0.5
    self.speedEvasion = build.speedEvasion
    self.batteryRechargeDelay = build.batteryRechargeDelay or 0
    self.fullShieldBatteryRechargeMult = build.fullShieldBatteryRechargeMult or 1.0
    self.damageToBatteryRatio = build.damageToBatteryRatio or 0
    self.knockbackReduction = build.knockbackReduction or 0
    self.brakingDamageReduction = build.brakingDamageReduction or 0
    self.speedScaledEvasions = build.speedScaledEvasions or {}
    self.velocityAmmoPctPerKm = build.velocityAmmoPctPerKm or 0
    self.flywheelDuration = build.flywheelDuration or 0
    self.phaseAmpDuration = build.phaseAmpDuration or 0

    local overdriveSync = opts and opts.overdriveSync == true
    local usableBat = self:usableMaxBattery()
    if resetVitals then
        self.shield = self.maxShield
        self.shieldRegenTimer = 0
        self.armor = self.maxArmor
        self.hull = self.maxHull
        self.battery = usableBat
    elseif overdriveSync then
        if self.battery >= 0 then
            self.battery = math.min(usableBat, self.battery)
        end
    else
        if self.maxShield > prevMaxShield then
            self.shield = self.shield + (self.maxShield - prevMaxShield)
        end
        self.shield = math.min(self.maxShield, self.shield)
        if self.maxArmor > prevMaxArmor then
            self.armor = self.armor + (self.maxArmor - prevMaxArmor)
        end
        self.armor = math.min(self.maxArmor, self.armor)
        self.hull = math.min(self.maxHull, self.hull)
        if self.maxBattery > prevMaxBattery then
            self.battery = self.battery + (self.maxBattery - prevMaxBattery)
        end
        self.battery = math.min(usableBat, self.battery)
    end
end

function Ship:usableMaxBattery()
    return math.max(0, (self.maxBattery or 0) - (self.batteryReserve or 0))
end

function Ship:canOverdrive()
    return (self.overdriveMaxDuration or 0) > 0 and not self.overdriveExhausted
end

function Ship:canSpendBattery(amount)
    if not amount or amount <= 0 then return true end
    if (self.battery or 0) >= amount then return true end
    return self:canOverdrive()
end

function Ship:spendBattery(amount)
    if not amount or amount <= 0 then return true end
    if not self:canSpendBattery(amount) then return false end
    self.battery = (self.battery or 0) - amount
    if (self.batteryRechargeDelay or 0) > 0 then
        self.batteryRechargeTimer = math.max(self.batteryRechargeTimer or 0, self.batteryRechargeDelay)
    end
    if self.battery < 0 and self:canOverdrive() and not self.overdriveActive then
        self.overdriveActive = true
        self.overdriveTimer = 0
    end
    return true
end

Ship.kineticBarrierRadiusOffset = 18

function Ship:getKineticBarrierGeom()
    local b = self.directionalBarrier
    if not b or not b.active then return nil end
    return {
        radius = self:hitRadius() + (Ship.kineticBarrierRadiusOffset or 18),
        angle = b.angle or self.angle or 0,
        halfAngleRad = b.halfAngleRad or math.rad(12),
        damageReduction = b.damageReduction or 0.50,
    }
end

function Ship:isPointInKineticBarrierArc(dx, dy)
    local b = self.directionalBarrier
    if not b or not b.active then return false end
    if not dx or not dy or (dx * dx + dy * dy) <= 1e-6 then return false end
    local ptAngle = math.atan2(dx, -dy)
    local diff = (ptAngle - (b.angle or self.angle or 0) + math.pi) % (2 * math.pi) - math.pi
    return math.abs(diff) <= (b.halfAngleRad or math.rad(12))
end

function Ship:isFlywheelActive()
    return (self.flywheelTimer or 0) > 0
end

function Ship:isPhaseAmpActive()
    return (self.phaseAmpTimer or 0) > 0
end

function Ship:computeProjectileEvasionChance()
    local curSpeed = self:speed()
    local speedKm = Units.pxPerSecToKmPerSec(curSpeed)
    local combined = 0
    local se = self.speedEvasion
    if se and (se.chance or 0) > 0 and curSpeed >= (se.minSpeedPx or 200) then
        local c = math.max(0, math.min(0.95, se.chance))
        combined = 1 - (1 - combined) * (1 - c)
    end
    for _, sse in ipairs(self.speedScaledEvasions or {}) do
        local minKm = sse.minSpeedKm or 10
        local maxKm = sse.maxSpeedKm or 50
        local minCh = sse.minChance or 0.10
        local maxCh = sse.maxChance or 0.50
        if speedKm >= minKm - 1e-9 then
            local c
            if speedKm >= maxKm then
                c = maxCh
            else
                local span = math.max(1e-6, maxKm - minKm)
                local t = (speedKm - minKm) / span
                c = minCh + t * (maxCh - minCh)
            end
            c = math.max(0, math.min(0.95, c))
            combined = 1 - (1 - combined) * (1 - c)
        end
    end
    return math.min(0.95, combined)
end

function Ship:tryEvadeProjectile()
    local chance = self:computeProjectileEvasionChance()
    if chance <= 0 then return false end
    if math.random() < chance then
        self.evadeFlashTimer = 0.20
        Sfx.play("evasion")
        return true
    end
    return false
end

function Ship:rechargeBattery(amount)
    if not amount or amount <= 0 then return end
    local cap = self:usableMaxBattery()
    self.battery = math.min(cap, (self.battery or 0) + amount)
    if self.battery >= 0 then
        self.overdriveActive = false
        self.overdriveTimer = 0
        self.overdriveExhausted = false
    end
end

function Ship:applyKnockback(dx, dy, speed)
    if not dx or not dy or not speed or speed <= 0 then return end
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 1e-6 then
        self.knockVx = (dx / len) * speed
        self.knockVy = (dy / len) * speed
    end
end

function Ship:onBoostActivated()
    local totalRate = 0
    local maxDuration = 0
    local uninterruptible = false
    for _, eff in ipairs(self.boostShieldRegenEffects or {}) do
        if (eff.rate or 0) > 0 and (eff.duration or 0) > 0 then
            totalRate = totalRate + eff.rate
            if eff.duration > maxDuration then
                maxDuration = eff.duration
            end
            if eff.uninterruptible ~= false then
                uninterruptible = true
            end
        end
    end
    if totalRate > 0 and maxDuration > 0 then
        self.boostShieldRegenBuff = {
            rate = totalRate,
            remaining = maxDuration,
            uninterruptible = uninterruptible,
        }
    end
end

function Ship:takeDamage(amount, knockX, knockY, knockMult)
    if amount <= 0 or self:isDestroyed() or self:isInvulnerable() then return nil end
    local kMult = knockMult ~= nil and math.max(0, knockMult) or 1
    local kbRed = math.max(0, math.min(0.85, self.knockbackReduction or 0))
    kMult = kMult * (1 - kbRed)
    local dr = math.max(0, math.min(0.85, self.damageReduction or 0))
    amount = amount * (1 - dr)
    if self.braking and (self.brakingDamageReduction or 0) > 0 then
        local bdr = math.max(0, math.min(0.85, self.brakingDamageReduction))
        amount = amount * (1 - bdr)
    end
    local barrier = self.directionalBarrier
    if barrier and barrier.active and knockX and knockY and (knockX * knockX + knockY * knockY) > 1e-6 then
        local incomingAngle = math.atan2(-knockX, knockY)
        local diff = (incomingAngle - (barrier.angle or 0) + math.pi) % (2 * math.pi) - math.pi
        if math.abs(diff) <= (barrier.halfAngleRad or math.rad(12)) then
            local bdr = math.max(0, math.min(0.95, barrier.damageReduction or 0.50))
            amount = amount * (1 - bdr)
        end
    end
    if amount <= 0 then return nil end
    local effectiveDamage = amount
    if (self.damageToBatteryRatio or 0) > 0 then
        self:rechargeBattery(effectiveDamage * self.damageToBatteryRatio)
    end

    self.shieldRegenTimer = self.shieldRegenDelay ~= nil and self.shieldRegenDelay or Ship.shieldRegenDelay
    self.damageCount = (self.damageCount or 0) + 1
    local hitLayer = nil
    if self:hasShield() then
        local absorbed = math.min(self.shield, amount)
        self.shield = self.shield - absorbed
        self.shieldDamageTaken = (self.shieldDamageTaken or 0) + absorbed
        amount = amount - absorbed
        hitLayer = "shield"
    end

    local function triggerDamageRecovery()
        for _, eff in ipairs(self.damageRecoveryEffects or {}) do
            local ratio = eff.ratio or 0
            local dur = eff.duration or 0
            if ratio > 0 and dur > 0 then
                self.damageRecoveryStacks = self.damageRecoveryStacks or {}
                self.damageRecoveryStacks[#self.damageRecoveryStacks + 1] = {
                    rate = (effectiveDamage * ratio) / dur,
                    remaining = dur,
                    layer = eff.layer or "armor",
                }
            end
        end
    end

    if amount <= 0 then
        triggerDamageRecovery()
        Sfx.play("player_hit_shield")
        self:applyKnockback(knockX, knockY, (self.hitKnockbackSpeed or Ship.hitKnockbackSpeed) * kMult)
        self.lastHitLayer = hitLayer
        return hitLayer
    end

    local absorbed = math.min(self.armor, amount)
    self.armor = self.armor - absorbed
    self.armorDamageTaken = (self.armorDamageTaken or 0) + absorbed
    hitLayer = "armor"
    if amount > absorbed then
        hitLayer = "hull"
        self.hull = math.max(0, self.hull - 1)
        self.hullDamageCount = (self.hullDamageCount or 0) + 1
        if self:isDestroyed() then
            if Sfx.stopCue then Sfx.stopCue("player_hit_hull") end
            Sfx.play("ship_destroy")
            self.destructionAge = 0
            self.invulnTimer = 0
            self.invulnDuration = 0
            self.vx, self.vy, self.wrapVx, self.wrapVy = 0, 0, 0, 0
            self.knockVx, self.knockVy = 0, 0
            self.accelerating, self.braking = false, false
            self:stopBoost(false)
            self.boostFailTimer = 0
            self.boostCooldownTimer = 0
            self.lastHitLayer = hitLayer
            return hitLayer
        end
        for _, eff in ipairs(self.hullHitArmorRegenEffects or {}) do
            local pct = eff.percent or 0
            local dur = eff.duration or 0
            if pct > 0 and dur > 0 and (self.maxArmor or 0) > 0 then
                self.hullHitArmorRegen = {
                    rate = (self.maxArmor * pct) / dur,
                    remaining = dur,
                }
            end
        end
        if Sfx.playQueued then
            Sfx.playQueued("player_hit_hull")
        else
            Sfx.play("player_hit_hull")
        end
    else
        Sfx.play("player_hit_armor")
    end

    triggerDamageRecovery()
    local kbSpeed = hitLayer == "hull" and (self.hullKnockbackSpeed or Ship.hullKnockbackSpeed)
        or (self.hitKnockbackSpeed or Ship.hitKnockbackSpeed)
    self:applyKnockback(knockX, knockY, kbSpeed * kMult)
    self.lastHitLayer = hitLayer
    self:grantInvulnerability(self.hitInvulnDuration)
    return hitLayer
end

local function crossEdge(position, oldVelocity, velocity, bonus, extent, margin, dt, wrapBonusSpeed)
    local started = false
    if bonus == 0 then
        local travel = (oldVelocity + velocity) * 0.5 * dt
        local nextPosition = position + travel
        if nextPosition < margin or nextPosition > extent - margin then
            local direction = travel > 0 and 1 or -1
            if travel == 0 and nextPosition > extent - margin then direction = 1 end
            bonus = direction * (wrapBonusSpeed or Ship.wrapBonusSpeed)
            started = true
        end
    end

    -- Keep the crossing direction until the hull clears the edge.
    if oldVelocity * bonus < 0 then oldVelocity = 0 end
    if velocity * bonus < 0 then velocity = 0 end
    position = (position + ((oldVelocity + velocity) * 0.5 + bonus) * dt) % extent
    if position >= margin and position <= extent - margin then bonus = 0 end
    return position, velocity, bonus, started
end

function Ship:turn(dt, direction)
    self.angle = (self.angle + direction * self.turnSpeed * dt) % (2 * math.pi)
end

local function applyLowSpeedDecel(ship, t)
    local speed = ship:speed()
    if speed > 0 and speed < ship.driftThreshold and t > 0 then
        local remaining = math.max(0, speed - ship.driftDeceleration * t)
        ship.vx, ship.vy = ship.vx * remaining / speed, ship.vy * remaining / speed
    end
end

local function applyNaturalCoast(ship, dragTime)
    local speed = ship:speed()
    if dragTime <= 0 or speed <= 0 then return end
    local dragRate = (ship.naturalDrag or 0) > 0 and -math.log(1 - ship.naturalDrag) or 0
    local remaining = speed
    local t = dragTime
    if dragRate > 0 then
        if remaining >= ship.driftThreshold and ship.driftThreshold > 0 and ship.driftDeceleration > 0 then
            local toThreshold = math.log(remaining / ship.driftThreshold) / dragRate
            if t <= toThreshold then
                remaining = remaining * math.exp(-dragRate * t)
                t = 0
            else
                remaining = ship.driftThreshold
                t = t - toThreshold
            end
        end
        if t > 0 then
            if ship.driftDeceleration > 0 and remaining <= ship.driftThreshold then
                local offset = ship.driftDeceleration / dragRate
                remaining = math.max(0, (remaining + offset) * math.exp(-dragRate * t) - offset)
            else
                remaining = remaining * math.exp(-dragRate * t)
            end
        end
    elseif remaining < ship.driftThreshold then
        remaining = math.max(0, remaining - ship.driftDeceleration * t)
    end
    ship.vx, ship.vy = ship.vx * remaining / speed, ship.vy * remaining / speed
end

function Ship:updateVelocity(dt, thrust, brake, cap, coastDt, boostImpulseTime)
    self.accelerating = thrust and not brake
    self.braking = brake
    local oldVx, oldVy = self.vx, self.vy
    if self.braking then
        local damping = math.exp(-self.brake * dt)
        self.vx, self.vy = self.vx * damping, self.vy * damping
        if self:speed() < self.brakeStopSpeed then self.vx, self.vy = 0, 0 end
    else
        local totalAccel = 0
        if self.accelerating then
            totalAccel = totalAccel + self.thrust * dt
        end
        if boostImpulseTime and boostImpulseTime > 0 then
            totalAccel = totalAccel + (self.boostThrust or Ship.boostThrust) * boostImpulseTime
        end
        if totalAccel > 0 then
            self.vx = self.vx + math.sin(self.angle) * totalAccel
            self.vy = self.vy - math.cos(self.angle) * totalAccel
        end
    end

    local speed = self:speed()
    if cap and speed > cap then
        self.vx, self.vy = self.vx * cap / speed, self.vy * cap / speed
        speed = cap
    end

    local isBoosting = boostImpulseTime and boostImpulseTime > 0
    local dragTime = coastDt == nil and dt or coastDt
    if not self.braking and not self.accelerating and not isBoosting and dragTime > 0 and speed > 0 then
        applyNaturalCoast(self, dragTime)
    elseif self.braking then
        applyLowSpeedDecel(self, dt)
        if self:speed() < self.brakeStopSpeed then self.vx, self.vy = 0, 0 end
    end
    return oldVx, oldVy
end

function Ship:updateFlightVelocity(dt, thrust, brake, boostDt, thrustDt)
    boostDt = math.max(0, math.min(dt, boostDt or 0))
    if thrustDt == nil then
        thrustDt = (thrust and not brake) and dt or 0
    else
        thrustDt = math.max(0, math.min(dt, thrustDt))
    end
    self.braking = brake == true
    self.accelerating = (thrust == true) and not self.braking and (thrustDt > 0)
    local oldVx, oldVy = self.vx, self.vy

    if self.braking then
        local damping = math.exp(-self.brake * dt)
        self.vx, self.vy = self.vx * damping, self.vy * damping
        applyLowSpeedDecel(self, dt)
        if self:speed() < self.brakeStopSpeed then self.vx, self.vy = 0, 0 end
        return oldVx, oldVy
    end

    if boostDt > 0 then
        local bThrustDt = math.min(boostDt, thrustDt)
        local boostAccel = (self.boostThrust or Ship.boostThrust) * boostDt
            + (bThrustDt > 0 and self.thrust * bThrustDt or 0)
        if boostAccel > 0 then
            self.vx = self.vx + math.sin(self.angle) * boostAccel
            self.vy = self.vy - math.cos(self.angle) * boostAccel
        end
        local boostCap = math.max(self.maxSpeed, self.boostSpeed)
        local speed = self:speed()
        if speed > boostCap then
            self.vx, self.vy = self.vx * boostCap / speed, self.vy * boostCap / speed
        end
    end

    local postBoostDt = math.max(0, dt - boostDt)
    if postBoostDt > 0 then
        local prevSpeed = self:speed()
        local postThrustDt = math.max(0, thrustDt - boostDt)
        local cap = self.maxSpeed
        local wasOverspeed = prevSpeed > cap
        local speedLimit = cap
        if wasOverspeed then
            local decay = self.boostOverspeedDecay or Ship.boostOverspeedDecay
            speedLimit = cap + (prevSpeed - cap) * math.exp(-decay * postBoostDt)
            if speedLimit - cap < 0.5 then
                speedLimit = cap
            end
        end
        if postThrustDt > 0 then
            local accel = self.thrust * postThrustDt
            self.vx = self.vx + math.sin(self.angle) * accel
            self.vy = self.vy - math.cos(self.angle) * accel
        end
        local speed = self:speed()
        if speed > speedLimit then
            self.vx, self.vy = self.vx * speedLimit / speed, self.vy * speedLimit / speed
        end
        if not wasOverspeed and postThrustDt == 0 then
            applyNaturalCoast(self, postBoostDt)
        end
    end
    return oldVx, oldVy
end

function Ship:update(dt, input, options)
    if dt <= 0 then return end
    self.prevX, self.prevY = self.x, self.y
    if self:isDestroyed() then
        self.destructionAge = (self.destructionAge or 0) + dt
        return
    end
    self.boostFailTimer = math.max(0, (self.boostFailTimer or 0) - dt)
    self.evadeFlashTimer = math.max(0, (self.evadeFlashTimer or 0) - dt)
    if (self.flywheelTimer or 0) > 0 then
        self.flywheelTimer = math.max(0, self.flywheelTimer - dt)
        if self.flywheelTimer <= 1e-9 then self.flywheelTimer = 0 end
    end
    if (self.phaseAmpTimer or 0) > 0 then
        self.phaseAmpTimer = math.max(0, self.phaseAmpTimer - dt)
        if self.phaseAmpTimer <= 1e-9 then self.phaseAmpTimer = 0 end
    end
    local cooldownConsumedDt = 0
    if (self.boostCooldownTimer or 0) > 0 then
        cooldownConsumedDt = math.min(dt, self.boostCooldownTimer)
        self.boostCooldownTimer = math.max(0, self.boostCooldownTimer - dt)
        if self.boostCooldownTimer <= 1e-9 then
            self.boostCooldownTimer = 0
        end
    end
    local cooldownBeforeBoost = self.boostCooldownTimer or 0
    self:turn(dt, input.turn)

    local boostHeld = input.boost == true
    local boostDuration = math.max(0, self.boostDuration or ((self.boostHold or 0) + (self.boostFalloff or 0)))
    local minDuration = math.min(boostDuration, self.boostMinDuration or Ship.boostMinDuration)
    local boostCostRate = math.max(0, self.boostCost or 0)
    local thrustDrain = math.max(0, self.thrustBatteryCost or 0)
    local canThrust = input.thrust and not input.brake

    if self.phaseShiftState and self.phaseShiftState.active then
        self.phaseShiftState.elapsed = (self.phaseShiftState.elapsed or 0) + dt
        if self.phaseShiftState.elapsed >= (self.phaseShiftState.duration or 0.1) then
            self.phaseShiftState = nil
        end
    end

    if not boostHeld then
        self.boostLockout = false
        if (self.boosting or (self.boostRemaining or 0) > 0) and (self.boostMinRemaining or 0) <= 1e-9 then
            self:stopBoost(false)
        end
    end
    if input.brake then
        if (self.flywheelDuration or 0) > 0 then
            self.flywheelTimer = self.flywheelDuration
        end
        if self.boosting or (self.boostRemaining or 0) > 0 then
            self:stopBoost(boostHeld)
        end
    end

    if not self.disableBoost and boostHeld and not input.brake and not self.boosting and not self.boostLockout and (self.boostCooldownTimer or 0) <= 0 and boostDuration > 0 then
        if self.phaseShift and (self.phaseShift.distance or 0) > 0 then
            local shiftCost = boostCostRate * boostDuration
            if self:canSpendBattery(shiftCost) then
                self:spendBattery(shiftCost)
                local fx, fy = math.sin(self.angle), -math.cos(self.angle)
                local originX, originY = self.x, self.y
                local dist = self.phaseShift.distance or 100
                local targetX = (originX + fx * dist) % Arena.width
                local targetY = (originY + fy * dist) % Arena.height
                self.x, self.y = targetX, targetY
                self.prevX, self.prevY = targetX, targetY
                self.phaseShiftState = {
                    active = true,
                    originX = originX,
                    originY = originY,
                    targetX = targetX,
                    targetY = targetY,
                    angle = self.angle,
                    elapsed = 0,
                    duration = boostDuration,
                }
                self.boosting = true
                self.boostRemaining = boostDuration
                self.boostMinRemaining = boostDuration
                self.boostX, self.boostY = fx, fy
                self.boostOriginX, self.boostOriginY = originX, originY
                self.boostFailTimer = 0
                self:onBoostActivated()
                if (self.phaseAmpDuration or 0) > 0 then
                    self.phaseAmpTimer = self.phaseAmpDuration
                end
                Sfx.play("boost")
            else
                self.boostLockout = true
                self.boostFailTimer = self.boostFailDuration or Ship.boostFailDuration
                self.boostFailSeed = (self.boostFailSeed or 0) + 1
                self.boostFailOriginX, self.boostFailOriginY = self.x, self.y
                self.boostFailAngle = self.angle
                Sfx.play("boost_fail")
            end
        else
            local netDrainRate = (boostCostRate + (canThrust and thrustDrain or 0)) - (self.batteryRecharge or 0)
            local requiredBattery = netDrainRate > 0 and (netDrainRate * boostDuration) or 0
            if netDrainRate <= 0 or self:canOverdrive() or (self.battery + 1e-6 >= requiredBattery and self.battery > 1e-6) then
                self.boosting = true
                self.boostRemaining = boostDuration
                self.boostMinRemaining = minDuration
                self.boostX, self.boostY = math.sin(self.angle), -math.cos(self.angle)
                self.boostOriginX, self.boostOriginY = self.x, self.y
                self.boostFailTimer = 0
                self:onBoostActivated()
                if Sfx.startSustained then
                    self.boostSfxHandle = Sfx.startSustained("boost", {
                        duration = boostDuration,
                        fadeOut = Sfx.SUSTAINED_FADE_OUT,
                        loop = false,
                    })
                else
                    Sfx.play("boost")
                end
            else
                self.boostLockout = true
                self.boostFailTimer = self.boostFailDuration or Ship.boostFailDuration
                self.boostFailSeed = (self.boostFailSeed or 0) + 1
                self.boostFailOriginX, self.boostFailOriginY = self.x, self.y
                self.boostFailAngle = self.angle
                Sfx.play("boost_fail")
            end
        end
    end

    local boostDt = 0
    local isPhaseBoosting = self.phaseShiftState and self.phaseShiftState.active
    local batteryPool = self.battery
    local baseRechargeRate = self.batteryRecharge or 0
    if (self.maxShield or 0) > 0 and (self.shield or 0) >= self.maxShield - 1e-6 and (self.fullShieldBatteryRechargeMult or 1.0) > 1.0 then
        baseRechargeRate = baseRechargeRate * self.fullShieldBatteryRechargeMult
    end
    local rechargePauseTimer = self.batteryRechargeTimer or 0
    local rechargeRate = rechargePauseTimer > 1e-9 and 0 or baseRechargeRate
    local spentActiveBattery = false
    local usableMax = self:usableMaxBattery()
    if self.boosting and (self.boostRemaining or 0) > 0 then
        if isPhaseBoosting then
            boostDt = math.min(dt, self.boostRemaining)
            self.boostRemaining = math.max(0, self.boostRemaining - boostDt)
            self.boostMinRemaining = math.max(0, (self.boostMinRemaining or 0) - boostDt)
            if self.boostRemaining <= 1e-9 then
                self:stopBoost(boostHeld)
            end
        else
            local activeLimit = self.boostRemaining
            if not boostHeld then
                activeLimit = math.min(activeLimit, self.boostMinRemaining or 0)
            end
            local maxBoostDt = math.min(dt, math.max(0, activeLimit))
            local boostPropulsionDrain = boostCostRate + (canThrust and thrustDrain or 0)
            if boostPropulsionDrain > 0 and maxBoostDt > 0 then
                spentActiveBattery = true
                if (self.batteryRechargeDelay or 0) > 0 then
                    rechargeRate = 0
                end
            end
            local netBoostDrain = boostPropulsionDrain - rechargeRate
            if netBoostDrain > 0 then
                if self:canOverdrive() then
                    boostDt = maxBoostDt
                    batteryPool = batteryPool - netBoostDrain * boostDt
                    self.boostRemaining = math.max(0, self.boostRemaining - boostDt)
                    self.boostMinRemaining = math.max(0, (self.boostMinRemaining or 0) - boostDt)
                    if self.boostRemaining <= 1e-9 or (not boostHeld and self.boostMinRemaining <= 1e-9) then
                        self:stopBoost(boostHeld)
                    end
                else
                    local affordableTime = math.max(0, batteryPool) / netBoostDrain
                    if affordableTime <= maxBoostDt then
                        boostDt = math.max(0, affordableTime)
                        batteryPool = math.min(0, batteryPool)
                        self:stopBoost(boostHeld)
                    else
                        boostDt = maxBoostDt
                        batteryPool = batteryPool - netBoostDrain * boostDt
                        self.boostRemaining = math.max(0, self.boostRemaining - boostDt)
                        self.boostMinRemaining = math.max(0, (self.boostMinRemaining or 0) - boostDt)
                        if self.boostRemaining <= 1e-9 or (not boostHeld and self.boostMinRemaining <= 1e-9) then
                            self:stopBoost(boostHeld)
                        end
                    end
                end
            else
                boostDt = maxBoostDt
                batteryPool = math.min(usableMax, batteryPool + (-netBoostDrain) * boostDt)
                self.boostRemaining = math.max(0, self.boostRemaining - boostDt)
                self.boostMinRemaining = math.max(0, (self.boostMinRemaining or 0) - boostDt)
                if self.boostRemaining <= 1e-9 or (not boostHeld and self.boostMinRemaining <= 1e-9) then
                    self:stopBoost(boostHeld)
                end
            end
        end
    end

    if cooldownBeforeBoost <= 0 and (self.boostCooldownTimer or 0) > 0 then
        local postBoostCooldownDt = math.max(0, dt - cooldownConsumedDt - boostDt)
        if postBoostCooldownDt > 0 then
            self.boostCooldownTimer = math.max(0, self.boostCooldownTimer - postBoostCooldownDt)
            if self.boostCooldownTimer <= 1e-9 then
                self.boostCooldownTimer = 0
            end
        end
    end

    if self.boosting and (self.boostRemaining or 0) > 0 then
        self.boostX, self.boostY = math.sin(self.angle), -math.cos(self.angle)
        self.boostLevel = 1
    else
        self.boostLevel = 0
    end

    local regenDt = 0
    if self.maxShield > 0 and self.shield < self.maxShield and (self.shieldRegen or 0) > 0 then
        local timer = self.shieldRegenTimer or 0
        if timer > 0 then
            regenDt = math.max(0, dt - timer)
            timer = math.max(0, timer - dt)
            if timer <= 1e-9 then timer = 0 end
            self.shieldRegenTimer = timer
        else
            regenDt = dt
        end
    elseif (self.shieldRegenTimer or 0) > 0 then
        local timer = math.max(0, self.shieldRegenTimer - dt)
        self.shieldRegenTimer = timer <= 1e-9 and 0 or timer
    end

    local postBoostDt = isPhaseBoosting and dt or math.max(0, dt - boostDt)
    local thrustDt = (canThrust and not isPhaseBoosting) and boostDt or 0
    if postBoostDt > 0 then
        local activeRechargeDt = postBoostDt
        if rechargePauseTimer > 0 then
            local paused = math.min(postBoostDt, rechargePauseTimer)
            rechargePauseTimer = math.max(0, rechargePauseTimer - paused)
            activeRechargeDt = math.max(0, postBoostDt - paused)
        end
        if canThrust and thrustDrain > 0 then
            local thrustCost = thrustDrain * postBoostDt
            local preRecharge = (self.batteryRechargeDelay or 0) > 0 and 0 or (activeRechargeDt * baseRechargeRate)
            if (batteryPool + preRecharge) >= thrustCost or self:canOverdrive() then
                batteryPool = batteryPool + preRecharge - thrustCost
                thrustDt = thrustDt + postBoostDt
                spentActiveBattery = true
            else
                batteryPool = batteryPool + activeRechargeDt * baseRechargeRate
                canThrust = false
            end
        else
            batteryPool = batteryPool + activeRechargeDt * baseRechargeRate
            if canThrust then
                thrustDt = thrustDt + postBoostDt
            end
        end
    end

    if (self.passiveBatteryDrain or 0) > 0 then
        batteryPool = batteryPool - self.passiveBatteryDrain * dt
    end

    if regenDt > 0 then
        local gain = math.min(self.maxShield - self.shield, self.shieldRegen * regenDt)
        if gain > 0 then
            local shieldCostRate = self.shieldRegenBatteryCost or 0
            if shieldCostRate > 0 then
                local activeTime = gain / self.shieldRegen
                local shieldCost = shieldCostRate * activeTime
                if batteryPool >= shieldCost then
                    batteryPool = batteryPool - shieldCost
                    self.shield = math.min(self.maxShield, self.shield + gain)
                    spentActiveBattery = true
                elseif batteryPool > 0 then
                    local ratio = batteryPool / shieldCost
                    batteryPool = 0
                    self.shield = math.min(self.maxShield, self.shield + gain * ratio)
                    spentActiveBattery = true
                end
            else
                self.shield = math.min(self.maxShield, self.shield + gain)
            end
        end
    end

    if batteryPool < 0 then
        if self:canOverdrive() then
            self.overdriveActive = true
            self.overdriveTimer = (self.overdriveTimer or 0) + dt
            if self.overdriveTimer >= (self.overdriveMaxDuration or 0) then
                self.overdriveActive = false
                self.overdriveExhausted = true
                if self.boosting then
                    self:stopBoost(boostHeld)
                end
            end
        elseif not self.overdriveExhausted then
            batteryPool = 0
        end
    else
        self.overdriveActive = false
        self.overdriveTimer = 0
        self.overdriveExhausted = false
    end

    if spentActiveBattery and (self.batteryRechargeDelay or 0) > 0 then
        self.batteryRechargeTimer = math.max(rechargePauseTimer, self.batteryRechargeDelay)
    else
        self.batteryRechargeTimer = rechargePauseTimer
    end
    local minBattery = (self:canOverdrive() or self.overdriveActive or self.overdriveExhausted) and -math.huge or 0
    self.battery = math.min(usableMax, math.max(minBattery, batteryPool))

    local flightBoostDt = isPhaseBoosting and 0 or boostDt
    local preSpeed = self:speed()
    local oldVx, oldVy = self:updateFlightVelocity(dt, canThrust, input.brake, flightBoostDt, thrustDt)
    local postSpeed = self:speed()
    if postSpeed < preSpeed and (self.decelEnergyGain or 0) > 0 then
        self:rechargeBattery((preSpeed - postSpeed) * self.decelEnergyGain)
    end

    -- Shock-Absorbing Armor: only highest recovery rate ticks; rolls over on expiry within frame.
    if self.damageRecoveryStacks and #self.damageRecoveryStacks > 0 then
        local remDt = dt
        while remDt > 1e-9 and #self.damageRecoveryStacks > 0 do
            local best = nil
            local bestRate = -1
            for _, st in ipairs(self.damageRecoveryStacks) do
                if (st.remaining or 0) > 1e-9 and (st.rate or 0) > bestRate then
                    best = st
                    bestRate = st.rate
                end
            end
            if not best then break end
            local step = math.min(remDt, best.remaining)
            local heal = bestRate * step
            if best.layer == "shield" then
                if (self.maxShield or 0) > 0 and self.shield < self.maxShield then
                    self.shield = math.min(self.maxShield, self.shield + heal)
                end
            else
                if (self.maxArmor or 0) > 0 and self.armor < self.maxArmor then
                    self.armor = math.min(self.maxArmor, self.armor + heal)
                end
            end
            for i = #self.damageRecoveryStacks, 1, -1 do
                local st = self.damageRecoveryStacks[i]
                st.remaining = (st.remaining or 0) - step
                if st.remaining <= 1e-9 then
                    table.remove(self.damageRecoveryStacks, i)
                end
            end
            remDt = remDt - step
        end
    end

    -- Emergency Hull Reinforcement: latest hull-hit armor regen
    if self.hullHitArmorRegen and (self.hullHitArmorRegen.remaining or 0) > 0 then
        local step = math.min(dt, self.hullHitArmorRegen.remaining)
        if (self.maxArmor or 0) > 0 and self.armor < self.maxArmor then
            self.armor = math.min(self.maxArmor, self.armor + (self.hullHitArmorRegen.rate or 0) * step)
        end
        self.hullHitArmorRegen.remaining = self.hullHitArmorRegen.remaining - step
        if self.hullHitArmorRegen.remaining <= 1e-9 then
            self.hullHitArmorRegen = nil
        end
    end

    -- Overcharge Barrier Coil: uninterruptible boost-triggered shield regen
    if self.boostShieldRegenBuff and (self.boostShieldRegenBuff.remaining or 0) > 0 then
        local step = math.min(dt, self.boostShieldRegenBuff.remaining)
        if (self.maxShield or 0) > 0 and self.shield < self.maxShield then
            self.shield = math.min(self.maxShield, self.shield + (self.boostShieldRegenBuff.rate or 0) * step)
        end
        self.boostShieldRegenBuff.remaining = self.boostShieldRegenBuff.remaining - step
        if self.boostShieldRegenBuff.remaining <= 1e-9 then
            self.boostShieldRegenBuff = nil
        end
    end

    if (self.invulnTimer or 0) > 0 then
        self.invulnTimer = math.max(0, self.invulnTimer - dt)
        if self.invulnTimer <= 1e-9 then
            self.invulnTimer = 0
            self.invulnDuration = 0
        end
    end
    local kOldX, kOldY = self.knockVx or 0, self.knockVy or 0
    if kOldX ~= 0 or kOldY ~= 0 then
        local kDecay = math.exp(-(self.knockbackDecay or Ship.knockbackDecay) * dt)
        self.knockVx = kOldX * kDecay
        self.knockVy = kOldY * kDecay
        if self.knockVx * self.knockVx + self.knockVy * self.knockVy < 4 then
            self.knockVx, self.knockVy = 0, 0
        end
    end
    local kNewX, kNewY = self.knockVx or 0, self.knockVy or 0

    local margin = self:hitRadius() + 1
    local detectWrap = not (options and options.disableWrapDetection)
    local wrapBonusSpeed = detectWrap and self.wrapBonusSpeed or Ship.wrapBonusSpeed
    local wrappedX, wrappedY
    self.x, _, self.wrapVx, wrappedX = crossEdge(self.x, oldVx + kOldX, self.vx + kNewX, self.wrapVx, Arena.width, margin, dt, wrapBonusSpeed)
    if self.vx * self.wrapVx < 0 then self.vx = 0 end
    self.y, _, self.wrapVy, wrappedY = crossEdge(self.y, oldVy + kOldY, self.vy + kNewY, self.wrapVy, Arena.height, margin, dt, wrapBonusSpeed)
    if self.vy * self.wrapVy < 0 then self.vy = 0 end
    if detectWrap and (wrappedX or wrappedY) then
        self.wrapEvents = (self.wrapEvents or 0) + 1
        if (self.wrapInvulnDuration or 0) > 0 then
            self:grantInvulnerability(self.wrapInvulnDuration)
        end
    end
end

function Ship:updateBoostFlame(dt, enemies, camera, width, height)
    if not dt or dt <= 0 then return end
    self.boostFlameTickTimers = self.boostFlameTickTimers or {}
    for target, cd in pairs(self.boostFlameTickTimers) do
        local nxt = cd - dt
        self.boostFlameTickTimers[target] = nxt > 0 and nxt or nil
    end

    local bf = self.boostFlame
    if not bf or (bf.damage or 0) <= 0 or (self.boostLevel or 0) <= 0 or not enemies or self:isDestroyed() then
        return
    end
    local len = bf.length or 160
    local halfW = (bf.width or 28) * 0.5
    local tickIv = math.max(0.02, bf.tickInterval or 0.1)
    local dmg = bf.damage
    local fx, fy = math.sin(self.angle), -math.cos(self.angle)
    local sx = self.x - fx * 18
    local sy = self.y - fy * 18
    local segDx = -fx * len
    local segDy = -fy * len

    local items = enemies.items or {}
    for i = #items, 1, -1 do
        local enemy = items[i]
        if enemy and not enemy.dead and (enemy.phase ~= "warping" and enemy.phase ~= "edge_warning") then
            local dist = Collision.closestDistance(sx - enemy.x, sy - enemy.y, segDx, segDy)
            if dist <= halfW + (enemy.radius or 16) then
                if (self.boostFlameTickTimers[enemy] or 0) <= 0 then
                    enemies:damage(i, dmg)
                    self.boostFlameTickTimers[enemy] = tickIv
                end
            end
        end
    end

    if enemies.bosses and enemies.bosses.getActiveColliders then
        for _, col in ipairs(enemies.bosses:getActiveColliders()) do
            if col.hittable ~= false then
                local dist = Collision.closestDistance(sx - col.x, sy - col.y, segDx, segDy)
                if dist <= halfW + (col.radius or 24) then
                    if (self.boostFlameTickTimers[col] or 0) <= 0 then
                        enemies.bosses:applyDamage(col, dmg, col.x, col.y)
                        self.boostFlameTickTimers[col] = tickIv
                    end
                end
            end
        end
    end
end

require("src.combat.ship_render")(Ship)
require("src.combat.ship_replay")(Ship)

return Ship
