local Arena = require("src.core.arena")
local Collision = require("src.core.collision")
local Sfx = require("src.audio.sfx")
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

function Ship:tryEvadeProjectile()
    local se = self.speedEvasion
    if not se or (se.chance or 0) <= 0 then return false end
    if self:speed() < (se.minSpeedPx or 200) then return false end
    if math.random() < se.chance then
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
    for _, eff in ipairs(self.boostShieldRegenEffects or {}) do
        if (eff.rate or 0) > 0 and (eff.duration or 0) > 0 then
            self.boostShieldRegenBuff = {
                rate = eff.rate,
                remaining = eff.duration,
                uninterruptible = eff.uninterruptible ~= false,
            }
        end
    end
end

function Ship:takeDamage(amount, knockX, knockY, knockMult)
    if amount <= 0 or self:isDestroyed() or self:isInvulnerable() then return nil end
    local kMult = knockMult ~= nil and math.max(0, knockMult) or 1
    local kbRed = math.max(0, math.min(0.85, self.knockbackReduction or 0))
    kMult = kMult * (1 - kbRed)
    local dr = math.max(0, math.min(0.85, self.damageReduction or 0))
    amount = amount * (1 - dr)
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

local boostFailPuffMesh, boostFailPuffMeshTried = nil, false

local function boostFailHash(idx)
    local v = math.sin(idx * 12.9898 + 78.233) * 43758.5453
    return v - math.floor(v)
end

local function getBoostFailPuffMesh()
    if boostFailPuffMeshTried then
        return boostFailPuffMesh
    end
    boostFailPuffMeshTried = true
    if not (love and love.graphics and love.graphics.newMesh) then
        return nil
    end
    local segments = 28
    local rings = {
        { 0.00, 1.00 },
        { 0.16, 0.86 },
        { 0.32, 0.62 },
        { 0.50, 0.34 },
        { 0.68, 0.14 },
        { 0.84, 0.035 },
        { 1.00, 0.00 },
    }
    local verts = {}
    local function pushRingVert(radius, alpha, cosA, sinA)
        local x, y = cosA * radius, sinA * radius
        verts[#verts + 1] = { x, y, 0.5 + x * 0.5, 0.5 + y * 0.5, 1, 1, 1, alpha }
    end
    for i = 0, segments - 1 do
        local a0 = (i / segments) * math.pi * 2
        local a1 = ((i + 1) / segments) * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        local r1, a1Ring = rings[2][1], rings[2][2]
        verts[#verts + 1] = { 0, 0, 0.5, 0.5, 1, 1, 1, 1 }
        pushRingVert(r1, a1Ring, c0, s0)
        pushRingVert(r1, a1Ring, c1, s1)
        for k = 2, #rings - 1 do
            local rIn, aIn = rings[k][1], rings[k][2]
            local rOut, aOut = rings[k + 1][1], rings[k + 1][2]
            pushRingVert(rIn, aIn, c0, s0)
            pushRingVert(rOut, aOut, c0, s0)
            pushRingVert(rOut, aOut, c1, s1)
            pushRingVert(rIn, aIn, c0, s0)
            pushRingVert(rOut, aOut, c1, s1)
            pushRingVert(rIn, aIn, c1, s1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then
        boostFailPuffMesh = mesh
    end
    return boostFailPuffMesh
end

local function drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedOffset, ease, spec)
    g.setBlendMode(spec.blend)
    g.setColor(spec.r, spec.g, spec.b, spec.a)
    local grow = spec.growStart + ease * spec.growSpan
    for i = 1, spec.count do
        local s = seedOffset + i * 19
        local h1 = boostFailHash(s + 1)
        local h2 = boostFailHash(s + 2)
        local h3 = boostFailHash(s + 3)
        local h4 = boostFailHash(s + 4)
        local h5 = boostFailHash(s + 5)
        local ang = rearAngle + (h1 * 2 - 1) * spec.halfSpread
        local dist = (spec.distMin + h2 * spec.distJitter) + ease * (spec.travelMin + h3 * spec.travelJitter)
        local px = ox + math.cos(ang) * dist
        local py = oy + math.sin(ang) * dist
        local rx = (spec.rxMin + h4 * spec.rxJitter) * grow
        local ry = rx * (spec.aspectMin + h5 * spec.aspectJitter)
        local rot = ang + (h2 - 0.5) * 0.9
        if puffMesh then
            g.draw(puffMesh, px, py, rot, rx, ry)
        else
            g.ellipse("fill", px, py, rx * 0.55, ry * 0.55)
        end
    end
end

function Ship:drawBoostPulse()
    local totalBoost = (self.boostHold or 0) + (self.boostFalloff or 0)
    if totalBoost > 0 and (self.boostRemaining or 0) > 0 and self.boostOriginX and self.boostOriginY then
        local age = totalBoost - self.boostRemaining
        if age >= 0 and age < 0.20 then
            local g = love.graphics
            local flash = 1 - age / 0.20
            g.setColor(0.38, 0.83, 1, flash * 0.55)
            g.setLineWidth(1 + flash * 2)
            g.circle("line", self.boostOriginX, self.boostOriginY, 22 + age * 260)
        end
    end
    if (self.boostFailTimer or 0) > 0 then
        local dur = self.boostFailDuration or Ship.boostFailDuration
        local failAge = dur - self.boostFailTimer
        local pulseDur = 0.44
        if failAge >= 0 and failAge < pulseDur then
            local g = love.graphics
            local p = failAge / pulseDur
            local ease = 1 - (1 - p) * (1 - p)
            local fade = (1 - p) ^ 1.35
            local coreFade = (1 - p) ^ 2.1
            local rearAngle = (self.boostFailAngle or self.angle or 0) + math.pi * 0.5
            local ox, oy = self.boostFailOriginX or self.x, self.boostFailOriginY or self.y
            local seedBase = (self.boostFailSeed or 0) * 29
            local puffMesh = getBoostFailPuffMesh()
            g.push("all")
            drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedBase + 100, ease, {
                blend = "alpha", count = 8, halfSpread = 0.95,
                distMin = 16, distJitter = 18, travelMin = 46, travelJitter = 30,
                rxMin = 24, rxJitter = 14, aspectMin = 0.72, aspectJitter = 0.34,
                growStart = 0.55, growSpan = 0.85,
                r = 0.36, g = 0.06, b = 0.07, a = 0.36 * fade,
            })
            drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedBase + 300, ease, {
                blend = "add", count = 12, halfSpread = 1.08,
                distMin = 18, distJitter = 22, travelMin = 52, travelJitter = 38,
                rxMin = 22, rxJitter = 18, aspectMin = 0.68, aspectJitter = 0.34,
                growStart = 0.50, growSpan = 0.95,
                r = 0.96, g = 0.15, b = 0.12, a = 0.24 * fade,
            })
            drawMisfireCloudLayer(g, puffMesh, ox, oy, rearAngle, seedBase + 600, ease, {
                blend = "add", count = 5, halfSpread = 0.65,
                distMin = 12, distJitter = 12, travelMin = 28, travelJitter = 18,
                rxMin = 18, rxJitter = 10, aspectMin = 0.75, aspectJitter = 0.28,
                growStart = 0.55, growSpan = 0.55,
                r = 1.00, g = 0.46, b = 0.20, a = 0.34 * coreFade,
            })
            g.pop()
        end
    end
end

local function blendWhite(r, g, b, amount)
    return r + (1 - r) * amount, g + (1 - g) * amount, b + (1 - b) * amount
end

local function setBlendedColor(g, r, gg, b, a, flash, alpha)
    local br, bg, bb = blendWhite(r, gg, b, flash)
    g.setColor(br, bg, bb, a * alpha)
end

local SERAPH_CENTER_OUTLINE = {
    0, -24.5, 3.4, -22.5, 7.6, -3.5, 4.6, 4.5, 4.2, 16.5, 1.8, 17.5,
    0, 15.2, -1.8, 17.5, -4.2, 16.5, -4.6, 4.5, -7.6, -3.5, -3.4, -22.5,
}
local SERAPH_CENTER_FILLS = {
    { 0, -24.5, 3.4, -22.5, 7.6, -3.5, 4.6, 4.5, -4.6, 4.5, -7.6, -3.5, -3.4, -22.5 },
    { -4.6, 4.5, 4.6, 4.5, 4.2, 15.2, -4.2, 15.2 },
    { 0, 15.2, 4.2, 15.2, 4.2, 16.5, 1.8, 17.5 },
    { -4.2, 15.2, 0, 15.2, -1.8, 17.5, -4.2, 16.5 },
}
local SERAPH_WING_RIGHT = { 9.8, -1.8, 22.5, 11.8, 20.2, 15.5, 7.0, 13.0, 6.4, 5.2 }
local SERAPH_WING_LEFT = { -9.8, -1.8, -6.4, 5.2, -7.0, 13.0, -20.2, 15.5, -22.5, 11.8 }

local function drawSeraphPlates(g, mode)
    if mode == "fill" then
        for _, part in ipairs(SERAPH_CENTER_FILLS) do
            g.polygon("fill", part)
        end
    else
        g.polygon("line", SERAPH_CENTER_OUTLINE)
    end
    g.polygon(mode, SERAPH_WING_LEFT)
    g.polygon(mode, SERAPH_WING_RIGHT)
end

local shipRadialGlowMesh = nil
local shipRadialGlowTried = false

local function getShipRadialGlowMesh(g)
    if shipRadialGlowMesh or shipRadialGlowTried then
        return shipRadialGlowMesh
    end
    shipRadialGlowTried = true
    if not (g and g.newMesh) then return nil end
    local segs = 40
    local rings = {
        { 0.00, 1.00 },
        { 0.16, 0.86 },
        { 0.32, 0.60 },
        { 0.48, 0.34 },
        { 0.64, 0.15 },
        { 0.78, 0.055 },
        { 0.90, 0.014 },
        { 1.00, 0.00 },
    }
    local verts = {}
    local function pushV(r, a, c, s)
        local x, y = c * r, s * r
        verts[#verts + 1] = { x, y, 0.5 + x * 0.5, 0.5 + y * 0.5, 1, 1, 1, a }
    end
    for i = 0, segs - 1 do
        local a0 = (i / segs) * math.pi * 2
        local a1 = ((i + 1) / segs) * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        verts[#verts + 1] = { 0, 0, 0.5, 0.5, 1, 1, 1, 1.0 }
        pushV(rings[2][1], rings[2][2], c0, s0)
        pushV(rings[2][1], rings[2][2], c1, s1)
        for k = 2, #rings - 1 do
            local rIn, aIn = rings[k][1], rings[k][2]
            local rOut, aOut = rings[k + 1][1], rings[k + 1][2]
            pushV(rIn, aIn, c0, s0)
            pushV(rOut, aOut, c0, s0)
            pushV(rOut, aOut, c1, s1)
            pushV(rIn, aIn, c0, s0)
            pushV(rOut, aOut, c1, s1)
            pushV(rIn, aIn, c1, s1)
        end
    end
    local ok, mesh = pcall(g.newMesh, verts, "triangles", "static")
    if ok then shipRadialGlowMesh = mesh end
    return shipRadialGlowMesh
end

local shipSilhouetteGlowCanvas = nil
local shipSilhouetteGlowTried = false
local SHIP_GLOW_CANVAS_SIZE = 192
local SHIP_GLOW_SUPERSAMPLE = 2

local SHIP_BLUR_SHADER_CODE = [[
extern vec2 u_dir;
extern float u_radius;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    // 13-tap Gaussian blur producing smooth, banding-free contour bloom
    float w0 = 0.1450;
    float w1 = 0.1325;
    float w2 = 0.1060;
    float w3 = 0.0755;
    float w4 = 0.0480;
    float w5 = 0.0275;
    float w6 = 0.0140;
    vec2 stepUv = u_dir * u_radius;
    float a = Texel(tex, tc).a * w0;
    a += (Texel(tex, tc + stepUv * 1.0).a + Texel(tex, tc - stepUv * 1.0).a) * w1;
    a += (Texel(tex, tc + stepUv * 2.0).a + Texel(tex, tc - stepUv * 2.0).a) * w2;
    a += (Texel(tex, tc + stepUv * 3.0).a + Texel(tex, tc - stepUv * 3.0).a) * w3;
    a += (Texel(tex, tc + stepUv * 4.0).a + Texel(tex, tc - stepUv * 4.0).a) * w4;
    a += (Texel(tex, tc + stepUv * 5.0).a + Texel(tex, tc - stepUv * 5.0).a) * w5;
    a += (Texel(tex, tc + stepUv * 6.0).a + Texel(tex, tc - stepUv * 6.0).a) * w6;
    return vec4(1.0, 1.0, 1.0, clamp(a*0.92, 0.0, 1.0)) * color;
}
]]

local function getShipSilhouetteGlowCanvas(g)
    if shipSilhouetteGlowCanvas or shipSilhouetteGlowTried then
        return shipSilhouetteGlowCanvas
    end
    shipSilhouetteGlowTried = true
    if not (g and g.newCanvas and g.newShader and g.setCanvas) then
        return nil
    end

    local sz = SHIP_GLOW_CANVAS_SIZE
    local half = sz * 0.5
    local okS, shader = pcall(g.newShader, SHIP_BLUR_SHADER_CODE)
    if not okS or not shader then return nil end

    local ok1, srcCanvas = pcall(g.newCanvas, sz, sz)
    local ok2, tmpCanvas = pcall(g.newCanvas, sz, sz)
    local ok3, tightCanvas = pcall(g.newCanvas, sz, sz)
    local ok4, wideCanvas = pcall(g.newCanvas, sz, sz)
    local ok5, finalCanvas = pcall(g.newCanvas, sz, sz)
    if not (ok1 and ok2 and ok3 and ok4 and ok5 and srcCanvas and tmpCanvas and tightCanvas and wideCanvas and finalCanvas) then
        if srcCanvas and srcCanvas.release then srcCanvas:release() end
        if tmpCanvas and tmpCanvas.release then tmpCanvas:release() end
        if tightCanvas and tightCanvas.release then tightCanvas:release() end
        if wideCanvas and wideCanvas.release then wideCanvas:release() end
        if finalCanvas and finalCanvas.release then finalCanvas:release() end
        if shader.release then shader:release() end
        return nil
    end

    local prevCanvas = g.getCanvas and g.getCanvas() or nil
    g.push("all")
    g.reset()

    -- Step 1: Render thin crisp white ship contour + subtle plate base onto offscreen canvas
    g.setCanvas(srcCanvas)
    g.clear(0, 0, 0, 0)
    g.push()
    g.translate(half, half)
    g.scale(SHIP_GLOW_SUPERSAMPLE, SHIP_GLOW_SUPERSAMPLE)
    g.setLineJoin("bevel")
    g.setColor(1, 1, 1, 0.28)
    drawSeraphPlates(g, "fill")
    g.setColor(1, 1, 1, 1.0)
    g.setLineWidth(2.5)
    drawSeraphPlates(g, "line")
    g.pop()

    local invSz = 1 / sz
    local function runSeparableBlur(inputCanvas, outputCanvas, radiusPx)
        g.setShader(shader)
        g.setBlendMode("replace", "premultiplied")
        g.setColor(1, 1, 1, 1)

        -- Horizontal pass
        g.setCanvas(tmpCanvas)
        g.clear(0, 0, 0, 0)
        shader:send("u_dir", { invSz, 0 })
        shader:send("u_radius", radiusPx)
        g.draw(inputCanvas, 0, 0)

        -- Vertical pass
        g.setCanvas(outputCanvas)
        g.clear(0, 0, 0, 0)
        shader:send("u_dir", { 0, invSz })
        shader:send("u_radius", radiusPx)
        g.draw(tmpCanvas, 0, 0)

        g.setShader()
    end

    -- Step 2: Bake tight inner contour glow + wide smooth outer atmospheric bloom
    runSeparableBlur(srcCanvas, tightCanvas, 1.15)
    runSeparableBlur(srcCanvas, wideCanvas, 2.8)
    runSeparableBlur(wideCanvas, wideCanvas, 2.4)

    -- Step 3: Composite both into final pure-white alpha glow sprite
    g.setCanvas(finalCanvas)
    g.clear(0, 0, 0, 0)
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 0.92)
    g.draw(tightCanvas, 0, 0)
    g.setColor(1, 1, 1, 0.78)
    g.draw(wideCanvas, 0, 0)

    g.setCanvas(prevCanvas)
    g.pop()

    -- Release temporary bake resources
    if srcCanvas.release then srcCanvas:release() end
    if tmpCanvas.release then tmpCanvas:release() end
    if tightCanvas.release then tightCanvas:release() end
    if wideCanvas.release then wideCanvas:release() end
    if shader.release then shader:release() end

    if finalCanvas.setFilter then
        finalCanvas:setFilter("linear", "linear")
    end
    shipSilhouetteGlowCanvas = finalCanvas
    return shipSilhouetteGlowCanvas
end

local kineticBarrierMesh = nil
local kineticBarrierVerts = nil
local KB_ANG_SEGS = 32
-- Smooth radial gradient from blurry transparent back (frac=0) to sleek bright front rim (frac=1)
local KB_RAD_STOPS = {
    { frac = 0.00, alpha = 0.00, r = 0.14, g = 0.62, b = 1.00 },
    { frac = 0.28, alpha = 0.06, r = 0.18, g = 0.72, b = 1.00 },
    { frac = 0.55, alpha = 0.19, r = 0.26, g = 0.82, b = 1.00 },
    { frac = 0.78, alpha = 0.42, r = 0.44, g = 0.90, b = 1.00 },
    { frac = 0.93, alpha = 0.78, r = 0.76, g = 0.97, b = 1.00 },
    { frac = 1.00, alpha = 0.98, r = 0.98, g = 1.00, b = 1.00 },
    { frac = 1.06, alpha = 0.00, r = 0.98, g = 1.00, b = 1.00 },
}

local function drawKineticBarrierGradient(g, cx, cy, bRadius, centerAngle, halfArc, pulse, shipDrawAlpha)
    if not (g and g.newMesh) then return false end
    local numStops = #KB_RAD_STOPS
    local vertCount = KB_ANG_SEGS * (numStops - 1) * 6
    if not kineticBarrierMesh then
        kineticBarrierVerts = {}
        for i = 1, vertCount do
            kineticBarrierVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 0 }
        end
        local ok, m = pcall(g.newMesh, vertCount, "triangles", "stream")
        if ok then kineticBarrierMesh = m end
    end
    if not kineticBarrierMesh or not kineticBarrierVerts then return false end

    local backDepth = 18
    local rInner = bRadius - backDepth
    local a0 = centerAngle - halfArc
    local a1 = centerAngle + halfArc
    local idx = 0

    local function sampleVert(u, stop)
        local ang = a0 + (a1 - a0) * u
        local rad = rInner + backDepth * stop.frac
        -- Smooth angular feathering at the two tips of the barrier arc
        local edge = math.min(u, 1 - u)
        local angFade = math.min(1, edge / 0.14)
        angFade = angFade * angFade * (3 - 2 * angFade)
        local a = stop.alpha * angFade * pulse * shipDrawAlpha
        return cx + math.cos(ang) * rad, cy + math.sin(ang) * rad, stop.r, stop.g, stop.b, a
    end

    local function pushV(x, y, r, gr, b, a)
        idx = idx + 1
        local v = kineticBarrierVerts[idx]
        v[1], v[2] = x, y
        v[5], v[6], v[7], v[8] = r, gr, b, a
    end

    for i = 0, KB_ANG_SEGS - 1 do
        local u0 = i / KB_ANG_SEGS
        local u1 = (i + 1) / KB_ANG_SEGS
        for si = 1, numStops - 1 do
            local s0 = KB_RAD_STOPS[si]
            local s1 = KB_RAD_STOPS[si + 1]
            local x00, y00, r00, g00, b00, a00 = sampleVert(u0, s0)
            local x10, y10, r10, g10, b10, a10 = sampleVert(u1, s0)
            local x01, y01, r01, g01, b01, a01 = sampleVert(u0, s1)
            local x11, y11, r11, g11, b11, a11 = sampleVert(u1, s1)
            pushV(x00, y00, r00, g00, b00, a00)
            pushV(x10, y10, r10, g10, b10, a10)
            pushV(x11, y11, r11, g11, b11, a11)
            pushV(x00, y00, r00, g00, b00, a00)
            pushV(x11, y11, r11, g11, b11, a11)
            pushV(x01, y01, r01, g01, b01, a01)
        end
    end

    kineticBarrierMesh:setVertices(kineticBarrierVerts, 1, idx)
    kineticBarrierMesh:setDrawRange(1, idx)
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 1)
    g.draw(kineticBarrierMesh)
    g.setBlendMode("alpha")
    return true
end

local shieldRingMesh = nil
local shieldRingVerts = nil
local SHIELD_ANG_SEGS = 48
-- Compact inward-facing gradient hugging the outer shield rim without covering the ship hull
local SHIELD_RAD_STOPS = {
    { frac = 0.00, alpha = 0.00, r = 0.14, g = 0.54, b = 1.00 },
    { frac = 0.34, alpha = 0.07, r = 0.20, g = 0.66, b = 1.00 },
    { frac = 0.68, alpha = 0.22, r = 0.34, g = 0.78, b = 1.00 },
    { frac = 0.90, alpha = 0.56, r = 0.54, g = 0.90, b = 1.00 },
    { frac = 1.00, alpha = 0.88, r = 0.78, g = 0.96, b = 1.00 },
    { frac = 1.08, alpha = 0.00, r = 0.78, g = 0.96, b = 1.00 },
}

local function drawShieldRingGradient(g, cx, cy, radius, shipDrawAlpha)
    if not (g and g.newMesh) then return false end
    local numStops = #SHIELD_RAD_STOPS
    local vertCount = SHIELD_ANG_SEGS * (numStops - 1) * 6
    if not shieldRingMesh then
        shieldRingVerts = {}
        for i = 1, vertCount do
            shieldRingVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 0 }
        end
        local ok, m = pcall(g.newMesh, vertCount, "triangles", "stream")
        if ok then shieldRingMesh = m end
    end
    if not shieldRingMesh or not shieldRingVerts then return false end

    local inwardDepth = math.min(9.5, radius * 0.32)
    local rInner = radius - inwardDepth
    local tau = math.pi * 2
    local idx = 0

    local function pushV(x, y, r, gr, b, a)
        idx = idx + 1
        local v = shieldRingVerts[idx]
        v[1], v[2] = x, y
        v[5], v[6], v[7], v[8] = r, gr, b, a
    end

    for i = 0, SHIELD_ANG_SEGS - 1 do
        local a0 = (i / SHIELD_ANG_SEGS) * tau
        local a1 = ((i + 1) / SHIELD_ANG_SEGS) * tau
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        for si = 1, numStops - 1 do
            local st0 = SHIELD_RAD_STOPS[si]
            local st1 = SHIELD_RAD_STOPS[si + 1]
            local r0 = rInner + inwardDepth * st0.frac
            local r1 = rInner + inwardDepth * st1.frac
            local al0 = st0.alpha * shipDrawAlpha
            local al1 = st1.alpha * shipDrawAlpha
            pushV(cx + c0 * r0, cy + s0 * r0, st0.r, st0.g, st0.b, al0)
            pushV(cx + c1 * r0, cy + s1 * r0, st0.r, st0.g, st0.b, al0)
            pushV(cx + c1 * r1, cy + s1 * r1, st1.r, st1.g, st1.b, al1)
            pushV(cx + c0 * r0, cy + s0 * r0, st0.r, st0.g, st0.b, al0)
            pushV(cx + c1 * r1, cy + s1 * r1, st1.r, st1.g, st1.b, al1)
            pushV(cx + c0 * r1, cy + s0 * r1, st1.r, st1.g, st1.b, al1)
        end
    end

    shieldRingMesh:setVertices(shieldRingVerts, 1, idx)
    shieldRingMesh:setDrawRange(1, idx)
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 1)
    g.draw(shieldRingMesh)
    g.setBlendMode("alpha")
    return true
end

local afterburnerMesh = nil
local afterburnerVerts = nil
local AB_LEN_SEGS = 20
local AB_CROSS_BANDS = {
    { frac = -1.00, mult = 0.00 },
    { frac = -0.50, mult = 0.30 },
    { frac =  0.00, mult = 1.00 },
    { frac =  0.50, mult = 0.30 },
    { frac =  1.00, mult = 0.00 },
}

local function drawAfterburnerPlumeMesh(g, rootY, length, maxHalfW, t, intensity, rCore, gCore, bCore, rMid, gMid, bMid, rTail, gTail, bTail)
    if not (g and g.newMesh) then return false end
    local bandCount = #AB_CROSS_BANDS
    local vertCount = AB_LEN_SEGS * (bandCount - 1) * 6
    if not afterburnerMesh then
        afterburnerVerts = {}
        for i = 1, vertCount do
            afterburnerVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 0 }
        end
        local ok, m = pcall(g.newMesh, vertCount, "triangles", "stream")
        if ok then afterburnerMesh = m end
    end
    if not afterburnerMesh or not afterburnerVerts then return false end

    local sx, sy, sw, sa, sr, sg, sb = {}, {}, {}, {}, {}, {}, {}
    for i = 0, AB_LEN_SEGS do
        local u = i / AB_LEN_SEGS
        -- Anchored smoothly inside the rear engine bay (u=0 -> rootY) and tapering softly to tip
        local entryFade = math.min(1, u / 0.08)
        local tailFade = (1 - u) ^ 1.55
        -- Slight expansion right out of nozzle then smooth taper
        local widthProfile = (0.36 + 0.64 * math.sin(math.min(1, u * 1.45) * math.pi * 0.5)) * ((1 - u) ^ 0.72)
        local sway = (math.sin(u * 9.5 - t * 28) * 0.65 + math.sin(u * 17.0 - t * 41) * 0.35) * (maxHalfW * 0.22) * u
        sx[i + 1] = sway
        sy[i + 1] = rootY + length * u
        sw[i + 1] = maxHalfW * math.max(0.05, widthProfile)
        sa[i + 1] = intensity * (0.25 + 0.75 * entryFade) * tailFade
        if u < 0.35 then
            local m = u / 0.35
            sr[i + 1] = rCore + (rMid - rCore) * m
            sg[i + 1] = gCore + (gMid - gCore) * m
            sb[i + 1] = bCore + (bMid - bCore) * m
        else
            local m = (u - 0.35) / 0.65
            sr[i + 1] = rMid + (rTail - rMid) * m
            sg[i + 1] = gMid + (gTail - gMid) * m
            sb[i + 1] = bMid + (bTail - bMid) * m
        end
    end

    local idx = 0
    local function pushV(x, y, r, gr, b, a)
        idx = idx + 1
        local v = afterburnerVerts[idx]
        v[1], v[2] = x, y
        v[5], v[6], v[7], v[8] = r, gr, b, math.min(1, a)
    end

    for i = 1, AB_LEN_SEGS do
        local x0, y0, w0, a0 = sx[i], sy[i], sw[i], sa[i]
        local x1, y1, w1, a1 = sx[i + 1], sy[i + 1], sw[i + 1], sa[i + 1]
        local r0, g0, b0 = sr[i], sg[i], sb[i]
        local r1, g1, b1 = sr[i + 1], sg[i + 1], sb[i + 1]
        for bi = 1, bandCount - 1 do
            local cb0 = AB_CROSS_BANDS[bi]
            local cb1 = AB_CROSS_BANDS[bi + 1]
            pushV(x0 + cb0.frac * w0, y0, r0, g0, b0, a0 * cb0.mult)
            pushV(x1 + cb0.frac * w1, y1, r1, g1, b1, a1 * cb0.mult)
            pushV(x1 + cb1.frac * w1, y1, r1, g1, b1, a1 * cb1.mult)
            pushV(x0 + cb0.frac * w0, y0, r0, g0, b0, a0 * cb0.mult)
            pushV(x1 + cb1.frac * w1, y1, r1, g1, b1, a1 * cb1.mult)
            pushV(x0 + cb1.frac * w0, y0, r0, g0, b0, a0 * cb1.mult)
        end
    end

    afterburnerMesh:setVertices(afterburnerVerts, 1, idx)
    afterburnerMesh:setDrawRange(1, idx)
    g.setColor(1, 1, 1, 1)
    g.draw(afterburnerMesh)
    return true
end

local function blendColor(r1, g1, b1, r2, g2, b2, amount)
    return r1 + (r2 - r1) * amount, g1 + (g2 - g1) * amount, b1 + (b2 - b1) * amount
end

function Ship.drawChassis(chassisId, x, y, angle, scale, time, opts)
    opts = opts or {}
    local g = love.graphics
    local t = time or 0
    local pulse = 0.86 + 0.14 * math.sin(t * 6.5)
    local blinkAlpha = opts.blinkAlpha or opts.alpha or 1
    local blinkFlash = opts.blinkFlash or 0
    local odMix = opts.overdriveMix or 0
    local tint = opts.tint
    local tintR = tint and (tint[1] ~= nil and tint[1] or tint.r) or nil
    local tintG = tint and (tint[2] ~= nil and tint[2] or tint.g) or nil
    local tintB = tint and (tint[3] ~= nil and tint[3] or tint.b) or nil
    local tintMix = tint and (tint[4] ~= nil and tint[4] or (tint.mix ~= nil and tint.mix or 0.65)) or 0
    local hasTint = tintR ~= nil and tintG ~= nil and tintB ~= nil
    local locked = opts.locked == true
    local drawScale = scale or 1

    g.push("all")
    g.translate(x, y)
    g.rotate(angle or 0)
    if drawScale ~= 1 then
        g.scale(drawScale, drawScale)
    end
    g.setLineJoin("bevel")

    if locked then
        -- Dark mystery silhouette for locked ??? chassis
        g.setColor(0.05, 0.08, 0.13, 0.92 * blinkAlpha)
        drawSeraphPlates(g, "fill")
        g.setLineWidth(1.2 / math.max(1, drawScale * 0.45))
        g.setColor(0.32, 0.56, 0.70, 0.72 * blinkAlpha)
        drawSeraphPlates(g, "line")
        g.pop()
        return
    end

    local function applyFXColor(r, gr, b, a, flashScale)
        local cr, cg, cb = blendWhite(r, gr, b, blinkFlash * (flashScale or 1))
        if hasTint then
            cr, cg, cb = blendColor(cr, cg, cb, tintR, tintG, tintB, tintMix)
        end
        if odMix > 0 then
            cr, cg, cb = blendColor(cr, cg, cb, 1.0, 0.16, 0.14, odMix)
        end
        g.setColor(cr, cg, cb, a * blinkAlpha)
    end

    -- 1. True contour-following sky-cyan outer bloom (#38dcff) baked from thin ship edges via 2-pass Gaussian blur.
    g.setBlendMode("add", "premultiplied")
    local bloomPulse = 0.92 + 0.08 * pulse
    local glowCanvas = getShipSilhouetteGlowCanvas(g)
    if glowCanvas then
        local invScale = 1 / SHIP_GLOW_SUPERSAMPLE
        local halfSz = SHIP_GLOW_CANVAS_SIZE * 0.5
        applyFXColor(0.220, 0.863, 1.0, math.min(1, 0.96 * bloomPulse + 0.32 * blinkFlash), 1)
        g.draw(glowCanvas, 0, 0, 0, invScale, invScale, halfSz, halfSz)
    else
        local glowMesh = getShipRadialGlowMesh(g)
        if glowMesh then
            applyFXColor(0.220, 0.863, 1.0, (0.45 * bloomPulse + 0.16 * blinkFlash), 1)
            g.draw(glowMesh, 0, 1, 0, 28, 33)
        end
    end
    g.setBlendMode("alpha")

    -- 2. Luminous solid plates: ice-white center spear (#edfaff) + pale-cyan delta wings (#d6f6ff).
    applyFXColor(0.929, 0.980, 1.0, 1, 0.75)
    for _, part in ipairs(SERAPH_CENTER_FILLS) do
        g.polygon("fill", part)
    end
    applyFXColor(0.839, 0.965, 1.0, 1, 0.75)
    g.polygon("fill", SERAPH_WING_LEFT)
    g.polygon("fill", SERAPH_WING_RIGHT)

    -- 3. Crisp anti-aliased edge highlight around all 3 plates.
    g.setLineWidth(0.75 + blinkFlash * 0.5)
    applyFXColor(1, 1, 1, 0.76, 1)
    drawSeraphPlates(g, "line")

    g.pop()
end

function Ship:draw(time)
    local g = love.graphics
    local t = time or 0
    local speed = self:speed()
    local boost = self.boostLevel
    local blinkAlpha, blinkFlash = self:invulnBlinkAlpha()

    local odMix = 0
    if self.overdriveActive then
        odMix = 0.30 + 0.65 * (0.5 + 0.5 * math.sin(t * 28))
    elseif self.overdriveExhausted then
        odMix = 0.15 + 0.35 * (0.5 + 0.5 * math.sin(t * 10))
    end

    local shipDrawAlpha = blinkAlpha
    local ps = self.phaseShiftState
    if ps and ps.active and (ps.duration or 0) > 0 then
        local p = math.max(0, math.min(1, (ps.elapsed or 0) / ps.duration))
        local outAlpha = (1 - p) ^ 1.8
        local inAlpha = p ^ 0.75
        shipDrawAlpha = blinkAlpha * inAlpha

        g.push("all")
        -- Fading-out ghost at departure origin + arrival ring
        if outAlpha > 0.01 then
            Ship.drawChassis(self.chassisId or "striker", ps.originX, ps.originY, ps.angle or self.angle, 1, t, {
                blinkAlpha = outAlpha * blinkAlpha,
                blinkFlash = (1 - p) * 0.5,
                tint = { 0.45, 0.92, 1.0, 0.55 },
            })
            g.setBlendMode("add")
            g.setLineWidth(2.2)
            g.setColor(0.38, 0.88, 1.0, 0.65 * outAlpha)
            g.circle("line", ps.originX, ps.originY, 18 + p * 26)
        end
        -- Phase rift streaks connecting origin and destination (skip across arena wrap)
        local dxPS = (ps.targetX or self.x) - ps.originX
        local dyPS = (ps.targetY or self.y) - ps.originY
        if dxPS * dxPS + dyPS * dyPS <= 320 * 320 then
            g.setBlendMode("add")
            local px, py = -dyPS, dxPS
            local len = math.max(1, math.sqrt(dxPS * dxPS + dyPS * dyPS))
            px, py = px / len, py / len
            for k = -2, 2 do
                local off = k * 5.5
                g.setLineWidth(k == 0 and 2.6 or 1.2)
                g.setColor(0.45, 0.92, 1.0, (k == 0 and 0.65 or 0.35) * (1 - p * 0.7))
                g.line(ps.originX + px * off, ps.originY + py * off,
                    self.x + px * off, self.y + py * off)
            end
        end
        -- Arrival fade-in ring
        g.setBlendMode("add")
        g.setLineWidth(1.8)
        g.setColor(0.65, 0.96, 1.0, 0.70 * (1 - p))
        g.circle("line", self.x, self.y, 34 * (1 - p * 0.55))
        g.pop()
    end

    g.push("all")
    if self:hasShield() then
        local radius = self:hitRadius()
        if not drawShieldRingGradient(g, self.x, self.y, radius, shipDrawAlpha) then
            g.setLineWidth(1.4)
            g.setColor(0.51, 0.88, 1, 0.84 * shipDrawAlpha)
            g.circle("line", self.x, self.y, radius)
        end
        g.setBlendMode("add")
        g.setLineWidth(1.2)
        g.setColor(0.85, 0.98, 1, 0.42 * shipDrawAlpha)
        g.arc("line", "open", self.x, self.y, radius, self.angle - math.pi * 0.75, self.angle - math.pi * 0.25)
        g.setBlendMode("alpha")
    end
    if odMix > 0.05 then
        local odRadius = self:hitRadius() + 5
        g.setBlendMode("add")
        g.setLineWidth(self.overdriveActive and 3.0 or 1.8)
        g.setColor(1.0, 0.16, 0.14, (self.overdriveActive and 0.75 or 0.45) * odMix)
        g.circle("line", self.x, self.y, odRadius)
        g.setBlendMode("alpha")
    end
    if speed > 4 then
        -- The small marker shows momentum, independently of the ship's nose.
        local dx, dy = self.vx / speed, self.vy / speed
        local length = 36 + speed / math.max(1, self.maxSpeed) * 30
        local x, y = self.x + dx * length, self.y + dy * length
        g.setLineWidth(1)
        g.setColor(0.40, 0.85, 0.92, 0.23 * shipDrawAlpha)
        g.line(self.x + dx * 29, self.y + dy * 29, x, y)
        g.circle("line", x, y, 3)
    end

    if self.directionalBarrier and self.directionalBarrier.active then
        local b = self.directionalBarrier
        local bRadius = self:hitRadius() + (Ship.kineticBarrierRadiusOffset or 18)
        local centerAngle = (b.angle or self.angle) - math.pi * 0.5
        local halfArc = b.halfAngleRad or math.rad(12)
        local pulse = 0.88 + 0.12 * math.sin(t * 16)
        if not drawKineticBarrierGradient(g, self.x, self.y, bRadius, centerAngle, halfArc, pulse, shipDrawAlpha) then
            g.setBlendMode("add")
            g.setLineWidth(2.4)
            g.setColor(0.78, 0.98, 1.0, 0.92 * pulse * shipDrawAlpha)
            g.arc("line", "open", self.x, self.y, bRadius, centerAngle - halfArc, centerAngle + halfArc)
            g.setBlendMode("alpha")
        end
    end

    if (self.evadeFlashTimer or 0) > 0 then
        local frac = math.max(0, math.min(1, self.evadeFlashTimer / 0.20))
        g.setBlendMode("add")
        g.setColor(0.55, 0.92, 1.0, 0.45 * frac)
        g.setLineWidth(2.2)
        g.circle("line", self.x, self.y, self:hitRadius() + 6 + (1 - frac) * 14)
        g.setBlendMode("alpha")
    end

    if self.braking and speed > 1 then
        local brakeRadius = self:hitRadius() + 7
        local pulse = 0.78 + math.sin(t * 18) * 0.22
        g.setColor(1.0, 0.58, 0.18, 0.25 * pulse * shipDrawAlpha)
        g.setLineWidth(4.5)
        g.arc("line", "open", self.x, self.y, brakeRadius, t * 2, t * 2 + 4.5)
        g.setColor(1.0, 0.78, 0.30, (0.70 + math.sin(t * 18) * 0.18) * shipDrawAlpha)
        g.setLineWidth(2.2)
        g.arc("line", "open", self.x, self.y, brakeRadius, t * 2, t * 2 + 4.5)
    end

    g.push()
    g.translate(self.x, self.y)
    g.rotate(self.angle)

    -- Twin thrusters aligned with the Delta Seraph tail tabs (x = +-3.0, y = 16.8).
    if boost > 0 and not (ps and ps.active) then
        local bf = self.boostFlame
        local flameScale = (bf and bf.visualScale) or 1.0
        local baseLen = (bf and bf.length and bf.length > 0) and (bf.length - 12) or (86 * flameScale)
        local trail = (baseLen + math.sin(t * 96) * 14 * flameScale) * boost
        if bf and (bf.damage or 0) > 0 then
            g.setBlendMode("add")
            local plumeW = math.max(18, (bf.width or 30) * 0.75)
            local plumeLen = trail + 14
            local rootY = 11.5
            local glowMesh = getShipRadialGlowMesh(g)
            if glowMesh then
                -- Soft volumetric heat bloom bridging the rear engine housing and exhaust jet
                g.setColor(1.0, 0.44, 0.12, 0.42 * boost * shipDrawAlpha)
                g.draw(glowMesh, 0, rootY + plumeLen * 0.34, 0, plumeW * 1.15, plumeLen * 0.62)
                g.setColor(1.0, 0.82, 0.46, 0.65 * boost * shipDrawAlpha)
                g.draw(glowMesh, 0, rootY + 4, 0, 11, 14)
            end
            if drawAfterburnerPlumeMesh(g, rootY, plumeLen, plumeW * 0.95, t, 0.68 * boost * shipDrawAlpha,
                1.0, 0.78, 0.36, 1.0, 0.42, 0.12, 0.92, 0.16, 0.05) then
                drawAfterburnerPlumeMesh(g, rootY, plumeLen * 0.72, plumeW * 0.46, t * 1.15, 0.92 * boost * shipDrawAlpha,
                    1.0, 0.98, 0.90, 1.0, 0.84, 0.42, 1.0, 0.46, 0.14)
            else
                g.setColor(1.0, 0.52, 0.16, boost * 0.65 * shipDrawAlpha)
                g.ellipse("fill", 0, rootY + plumeLen * 0.42, plumeW * 0.55, plumeLen * 0.52)
            end
            g.setBlendMode("alpha")
        else
            g.setColor(0.14, 0.57, 1, boost * 0.20 * shipDrawAlpha)
            g.ellipse("fill", 0, 22 + trail * 0.30, 15, 13 + trail * 0.62)
            for _, side in ipairs({ -1, 1 }) do
                local nx = side * 3.0
                g.setColor(0.20, 0.72, 1, boost * 0.88 * shipDrawAlpha)
                g.polygon("fill", nx - 3.6, 16.8, nx, 22 + trail, nx + 3.6, 16.8)
                g.setColor(0.82, 0.99, 1, boost * shipDrawAlpha)
                g.polygon("fill", nx - 1.8, 16.8, nx, 19 + trail * 0.56, nx + 1.8, 16.8)
                g.setColor(0.48, 0.90, 1, boost * 0.65 * shipDrawAlpha)
                g.setLineWidth(1.6)
                g.line(side * 10, 18, side * 11, 25 + trail * 0.66)
            end
        end
    elseif self.accelerating then
        local flame = 23 + math.sin(t * 57) * 5 + math.sin(t * 31) * 3
        g.setColor(0.18, 0.74, 1, 0.14 * shipDrawAlpha)
        g.ellipse("fill", 0, 22 + flame * 0.25, 12, flame * 0.75 + 7)
        for _, side in ipairs({ -1, 1 }) do
            local nx = side * 3.0
            g.setColor(0.16, 0.62, 1, 0.78 * shipDrawAlpha)
            g.polygon("fill", nx - 2.6, 16.8, nx, 17 + flame, nx + 2.6, 16.8)
            g.setColor(0.48, 0.96, 1, 0.92 * shipDrawAlpha)
            g.polygon("fill", nx - 1.7, 16.8, nx, 17 + flame * 0.68, nx + 1.7, 16.8)
            g.setColor(0.96, 1, 1, shipDrawAlpha)
            g.polygon("fill", nx - 1.0, 16.8, nx, 16 + flame * 0.42, nx + 1.0, 16.8)
        end
    end
    if (self.boostFailTimer or 0) > 0 then
        local dur = self.boostFailDuration or Ship.boostFailDuration
        local failFrac = math.max(0, math.min(1, self.boostFailTimer / dur))
        local failAge = math.max(0, dur - self.boostFailTimer)
        local stutter = 0.40 + 0.60 * (0.5 + 0.5 * math.sin(failAge * 44))
        local sputterAlpha = failFrac * stutter * blinkAlpha
        local coneLen = (30 + 26 * stutter) * (0.35 + 0.65 * failFrac)
        local prevBlend, prevAlphaMode = g.getBlendMode()
        g.setBlendMode("add")

        -- Ship perimeter power-fault flicker ring so the misfire reads around the whole silhouette
        local faultRadius = self:hitRadius() + 3
        g.setLineWidth(4.5 * failFrac)
        g.setColor(1.0, 0.14, 0.16, 0.35 * sputterAlpha)
        g.circle("line", 0, 0, faultRadius)
        g.setLineWidth(1.8 * failFrac)
        g.setColor(1.0, 0.48, 0.36, 0.78 * sputterAlpha)
        g.circle("line", 0, 0, faultRadius)

        -- Rear crimson backfire bloom and sputtering nozzle cones + side vent streaks
        g.setColor(1.0, 0.14, 0.12, 0.38 * sputterAlpha)
        g.ellipse("fill", 0, 26 + coneLen * 0.35, 20 * (0.5 + 0.5 * failFrac), 16 + coneLen * 0.55)
        for _, side in ipairs({ -1, 1 }) do
            local nx = side * 3.2
            g.setColor(0.98, 0.16, 0.12, 0.86 * sputterAlpha)
            g.polygon("fill", nx - 5.2, 16.8, nx, 18 + coneLen, nx + 5.2, 16.8)
            g.setColor(1.0, 0.48, 0.22, 0.94 * sputterAlpha)
            g.polygon("fill", nx - 3.0, 16.8, nx, 17.5 + coneLen * 0.72, nx + 3.0, 16.8)
            g.setColor(1.0, 0.90, 0.72, 0.96 * sputterAlpha)
            g.polygon("fill", nx - 1.4, 16.8, nx, 17.0 + coneLen * 0.42, nx + 1.4, 16.8)
            g.setLineWidth(2.2)
            g.setColor(1.0, 0.36, 0.20, 0.78 * sputterAlpha)
            g.line(side * 11, 18, side * 14, 24 + coneLen * 0.45)
        end

        -- 12 fast-bursting streaking sparks with drag-eased travel
        local seedBase = (self.boostFailSeed or 0) * 17
        local sparkAlpha = (failFrac ^ 1.15) * blinkAlpha
        local u = failAge / dur
        local travelFrac = (1 - (1 - u) * (1 - u)) * 0.65
        local streakLen = 8 + 10 * failFrac
        for i = 1, 12 do
            local h1 = (math.sin((seedBase + i * 11) * 12.9898) * 43758.5453) % 1
            local h2 = (math.sin((seedBase + i * 11 + 3) * 78.233) * 43758.5453) % 1
            local h3 = (math.sin((seedBase + i * 11 + 5) * 37.719) * 43758.5453) % 1
            local side = (i % 2 == 0) and 1 or -1
            local spread = (h1 * 2 - 1) * 0.95
            local spd = 110 + h2 * 130
            local dist = spd * dur * travelFrac
            local dxS, dyS = math.sin(spread), math.cos(spread)
            local sx = side * 3.2 + dxS * dist
            local sy = 17.5 + dyS * dist
            local rad = 1.8 + h3 * 1.6
            g.setLineWidth(rad * 1.1)
            g.setColor(1.0, 0.30, 0.16, 0.68 * sparkAlpha)
            g.line(sx - dxS * streakLen, sy - dyS * streakLen, sx, sy)
            g.setColor(0.98, 0.24, 0.16, 0.48 * sparkAlpha)
            g.circle("fill", sx, sy, rad * 2.5)
            g.setColor(1.0, 0.78, 0.46, 0.96 * sparkAlpha)
            g.circle("fill", sx, sy, rad)
        end
        g.setBlendMode(prevBlend, prevAlphaMode)
    end
    g.pop()

    Ship.drawChassis(self.chassisId or "striker", self.x, self.y, self.angle, 1, t, {
        blinkAlpha = shipDrawAlpha,
        blinkFlash = blinkFlash,
        overdriveMix = odMix,
    })

    g.pop()
end

function Ship:drawDestruction()
    local phase = (self.destructionAge or 0) / self.destructionDuration
    if phase >= 1 then return end
    local g = love.graphics
    local fade = 1 - phase
    local radius = 15 + 62 * phase
    g.setColor(1, 0.37, 0.14, fade * 0.24)
    g.circle("fill", self.x, self.y, radius * 0.6)
    g.setColor(1, 0.91, 0.73, fade * fade)
    g.circle("fill", self.x, self.y, 20 * fade)
    g.setColor(1, 0.59, 0.27, fade)
    g.setLineWidth(1.5 + 2 * fade)
    g.circle("line", self.x, self.y, radius)
    for i = 0, 11 do
        local angle = i * math.pi / 6
        local dx, dy = math.cos(angle), math.sin(angle)
        local reach = radius * (i % 2 == 0 and 0.84 or 1.06)
        g.line(self.x + dx * reach * 0.68, self.y + dy * reach * 0.68,
            self.x + dx * reach, self.y + dy * reach)
    end
end

local function lerpNumber(a, b, t)
    return a + (b - a) * t
end

local function lerpAngle(a, b, t)
    local tau = 2 * math.pi
    local diff = (b - a + math.pi) % tau - math.pi
    return (a + diff * t) % tau
end

local function lerpWrapped(a, b, extent, t)
    local diff = b - a
    if math.abs(diff) > extent * 0.5 then
        if diff > 0 then
            diff = diff - extent
        else
            diff = diff + extent
        end
    end
    return (a + diff * t) % extent
end

function Ship:captureReplayState()
    return {
        x = self.x or 0,
        y = self.y or 0,
        vx = self.vx or 0,
        vy = self.vy or 0,
        wrapVx = self.wrapVx or 0,
        wrapVy = self.wrapVy or 0,
        knockVx = self.knockVx or 0,
        knockVy = self.knockVy or 0,
        angle = self.angle or 0,
        chassisId = self.chassisId or "striker",
        accelerating = self.accelerating == true,
        braking = self.braking == true,
        boostRemaining = self.boostRemaining or 0,
        boostLevel = self.boostLevel or 0,
        boostX = self.boostX or 0,
        boostY = self.boostY or -1,
        boostOriginX = self.boostOriginX or self.x or 0,
        boostOriginY = self.boostOriginY or self.y or 0,
        boostFailTimer = self.boostFailTimer or 0,
        boostFailSeed = self.boostFailSeed or 0,
        boostFailOriginX = self.boostFailOriginX or self.x or 0,
        boostFailOriginY = self.boostFailOriginY or self.y or 0,
        boostFailAngle = self.boostFailAngle or self.angle or 0,
        shield = self.shield or 0,
        maxShield = self.maxShield or 0,
        armor = self.armor or 0,
        maxArmor = self.maxArmor or 0,
        hull = self.hull or 0,
        maxHull = self.maxHull or 3,
        battery = self.battery or 0,
        maxBattery = self.maxBattery or 0,
        batteryReserve = self.batteryReserve or 0,
        overdriveActive = self.overdriveActive == true,
        overdriveExhausted = self.overdriveExhausted == true,
        boostFlame = self.boostFlame,
        phaseShiftState = self.phaseShiftState and {
            active = true,
            originX = self.phaseShiftState.originX,
            originY = self.phaseShiftState.originY,
            targetX = self.phaseShiftState.targetX,
            targetY = self.phaseShiftState.targetY,
            angle = self.phaseShiftState.angle,
            elapsed = self.phaseShiftState.elapsed,
            duration = self.phaseShiftState.duration,
        } or nil,
        destructionAge = self.destructionAge or 0,
        invulnTimer = self.invulnTimer or 0,
        invulnDuration = self.invulnDuration or 0,
        radius = self.radius or Ship.radius,
        shieldMargin = self.shieldMargin or Ship.shieldMargin,
        maxSpeed = self.maxSpeed ~= nil and self.maxSpeed or Ship.maxSpeed,
        boostDuration = self.boostDuration ~= nil and self.boostDuration or Ship.boostDuration,
        boostHold = self.boostHold ~= nil and self.boostHold or Ship.boostHold,
        boostFalloff = self.boostFalloff ~= nil and self.boostFalloff or Ship.boostFalloff,
        destructionDuration = self.destructionDuration or Ship.destructionDuration,
        arenaWidth = Arena.width,
        arenaHeight = Arena.height,
    }
end

function Ship.buildReplayProxy(s0, s1, alpha)
    if not s0 then return nil end
    local t = alpha or 0
    local nextS = s1 or s0
    local aw = s0.arenaWidth or Arena.width
    local ah = s0.arenaHeight or Arena.height
    local invuln = (s0.invulnTimer or 0) > 0
        and lerpNumber(s0.invulnTimer, nextS.invulnTimer or 0, t)
        or 0
    return setmetatable({
        x = lerpWrapped(s0.x or 0, nextS.x or s0.x or 0, aw, t),
        y = lerpWrapped(s0.y or 0, nextS.y or s0.y or 0, ah, t),
        vx = lerpNumber(s0.vx or 0, nextS.vx or s0.vx or 0, t),
        vy = lerpNumber(s0.vy or 0, nextS.vy or s0.vy or 0, t),
        wrapVx = lerpNumber(s0.wrapVx or 0, nextS.wrapVx or s0.wrapVx or 0, t),
        wrapVy = lerpNumber(s0.wrapVy or 0, nextS.wrapVy or s0.wrapVy or 0, t),
        knockVx = lerpNumber(s0.knockVx or 0, nextS.knockVx or s0.knockVx or 0, t),
        knockVy = lerpNumber(s0.knockVy or 0, nextS.knockVy or s0.knockVy or 0, t),
        angle = lerpAngle(s0.angle or 0, nextS.angle or s0.angle or 0, t),
        chassisId = s0.chassisId or "striker",
        accelerating = s0.accelerating,
        braking = s0.braking,
        boostRemaining = lerpNumber(s0.boostRemaining or 0, nextS.boostRemaining or s0.boostRemaining or 0, t),
        boostLevel = lerpNumber(s0.boostLevel or 0, nextS.boostLevel or s0.boostLevel or 0, t),
        boostX = s0.boostX or 0,
        boostY = s0.boostY or -1,
        boostOriginX = s0.boostOriginX or s0.x or 0,
        boostOriginY = s0.boostOriginY or s0.y or 0,
        boostFailTimer = (s0.boostFailTimer or 0) > 0
            and lerpNumber(s0.boostFailTimer, nextS.boostFailTimer or 0, t)
            or 0,
        boostFailSeed = s0.boostFailSeed or 0,
        boostFailOriginX = s0.boostFailOriginX or s0.x or 0,
        boostFailOriginY = s0.boostFailOriginY or s0.y or 0,
        boostFailAngle = s0.boostFailAngle or s0.angle or 0,
        shield = lerpNumber(s0.shield or 0, nextS.shield or s0.shield or 0, t),
        maxShield = s0.maxShield or 0,
        armor = lerpNumber(s0.armor or 0, nextS.armor or s0.armor or 0, t),
        maxArmor = s0.maxArmor or 0,
        hull = s0.hull or 0,
        maxHull = s0.maxHull or 3,
        battery = lerpNumber(s0.battery or 0, nextS.battery or s0.battery or 0, t),
        maxBattery = s0.maxBattery or 0,
        batteryReserve = s0.batteryReserve or 0,
        overdriveActive = s0.overdriveActive == true,
        overdriveExhausted = s0.overdriveExhausted == true,
        boostFlame = s0.boostFlame,
        phaseShiftState = s0.phaseShiftState,
        destructionAge = lerpNumber(s0.destructionAge or 0, nextS.destructionAge or s0.destructionAge or 0, t),
        invulnTimer = invuln,
        invulnDuration = s0.invulnDuration or Ship.hitInvulnDuration,
        radius = s0.radius or Ship.radius,
        shieldMargin = s0.shieldMargin or Ship.shieldMargin,
        maxSpeed = s0.maxSpeed ~= nil and s0.maxSpeed or Ship.maxSpeed,
        boostDuration = s0.boostDuration ~= nil and s0.boostDuration or Ship.boostDuration,
        boostHold = s0.boostHold ~= nil and s0.boostHold or Ship.boostHold,
        boostFalloff = s0.boostFalloff ~= nil and s0.boostFalloff or Ship.boostFalloff,
        destructionDuration = s0.destructionDuration or Ship.destructionDuration,
    }, Ship)
end

return Ship
