local Sfx = require("src.audio.sfx")

local CombatFeedback = {}
CombatFeedback.__index = CombatFeedback

CombatFeedback.HULL_HITSTOP_DURATION = 0.085
CombatFeedback.HULL_FLASH_DURATION = 0.34
CombatFeedback.HIT_SHAKE_AMP = 5.0
CombatFeedback.HIT_SHAKE_DURATION = 0.16
CombatFeedback.HULL_SHAKE_AMP = 16.0
CombatFeedback.HULL_SHAKE_DURATION = 0.40
CombatFeedback.LOW_SHIELD_THRESHOLD = 0.30
CombatFeedback.LOW_ARMOR_THRESHOLD = 0.30
CombatFeedback.LOW_ARMOR_SHIELD_SUPPRESS_THRESHOLD = 0.10
CombatFeedback.LOW_ARMOR_ALERT_INTERVAL = 3.2

function CombatFeedback.new()
    return setmetatable({
        hitstopTimer = 0,
        hullFlashTimer = 0,
        hullFlashDuration = CombatFeedback.HULL_FLASH_DURATION,
        lowWarn = { shield = false, armor = false, cooldown = 0 },
        lowArmorAura = 0,
    }, CombatFeedback)
end

function CombatFeedback:reset()
    self.hitstopTimer = 0
    self.hullFlashTimer = 0
    self.lowWarn.shield = false
    self.lowWarn.armor = false
    self.lowWarn.cooldown = 0
    self.lowArmorAura = 0
end

function CombatFeedback:syncForStageStart(ship)
    if ship then
        self.lowWarn.shield = (ship.maxShield or 0) > 0 and (ship.shield / ship.maxShield) < CombatFeedback.LOW_SHIELD_THRESHOLD
        self.lowWarn.armor = false
    else
        self.lowWarn.shield = false
        self.lowWarn.armor = false
    end
    self.lowWarn.cooldown = 0
    self.lowArmorAura = 0
    self.hitstopTimer = 0
    self.hullFlashTimer = 0
end

function CombatFeedback:processPlayerDamage(ship, camera, lastStats, width, height)
    if not ship or not camera then return end
    if (ship.hullDamageCount or 0) > lastStats.hullDamage then
        lastStats.hullDamage = ship.hullDamageCount
        lastStats.feedbackDamage = ship.damageCount or lastStats.feedbackDamage
        camera:addShake(CombatFeedback.HULL_SHAKE_AMP, CombatFeedback.HULL_SHAKE_DURATION)
        self.hullFlashTimer = self.hullFlashDuration
        self.hitstopTimer = CombatFeedback.HULL_HITSTOP_DURATION
        camera:update(0, ship, width, height, { freezeDecay = true })
    elseif (ship.damageCount or 0) > lastStats.feedbackDamage then
        lastStats.feedbackDamage = ship.damageCount
        camera:addShake(CombatFeedback.HIT_SHAKE_AMP, CombatFeedback.HIT_SHAKE_DURATION)
    end
end

function CombatFeedback:updateLowStatusWarnings(dt, ship)
    if not ship or ship:isDestroyed() then
        self.lowWarn.shield, self.lowWarn.armor = false, false
        self.lowWarn.cooldown = 0
        return
    end
    local hasShieldCap = (ship.maxShield or 0) > 0
    local shieldRatio = hasShieldCap and ((ship.shield or 0) / ship.maxShield) or 0
    local shieldLow = hasShieldCap and shieldRatio < CombatFeedback.LOW_SHIELD_THRESHOLD
    local armorLow = (ship.maxArmor or 0) > 0 and ((ship.armor or 0) / ship.maxArmor) < CombatFeedback.LOW_ARMOR_THRESHOLD
    local shieldSuppressed = hasShieldCap and shieldRatio >= CombatFeedback.LOW_ARMOR_SHIELD_SUPPRESS_THRESHOLD
    local shieldDepleted = (not hasShieldCap) or (ship.shield or 0) <= 0
    local armorWarnActive = false
    if armorLow then
        if self.lowWarn.armor then
            armorWarnActive = not shieldSuppressed
        else
            armorWarnActive = shieldDepleted
        end
    end
    local armorJustTriggered = armorWarnActive and not self.lowWarn.armor

    if armorWarnActive then
        if not self.lowWarn.armor then
            self.lowWarn.armor = true
            Sfx.play("low_armor")
            self.lowWarn.cooldown = CombatFeedback.LOW_ARMOR_ALERT_INTERVAL
        else
            self.lowWarn.cooldown = self.lowWarn.cooldown - dt
            if self.lowWarn.cooldown <= 0 then
                Sfx.play("low_armor")
                self.lowWarn.cooldown = CombatFeedback.LOW_ARMOR_ALERT_INTERVAL
            end
        end
    else
        self.lowWarn.armor = false
        self.lowWarn.cooldown = 0
    end

    if shieldLow then
        if not self.lowWarn.shield then
            self.lowWarn.shield = true
            if not armorJustTriggered then
                Sfx.play("low_shield")
            end
        end
    else
        self.lowWarn.shield = false
    end

    local targetAura = armorWarnActive and 1 or 0
    local auraRate = armorWarnActive and 5.0 or 3.5
    self.lowArmorAura = self.lowArmorAura + (targetAura - self.lowArmorAura) * math.min(1, dt * auraRate)
    if not armorWarnActive and self.lowArmorAura < 0.005 then self.lowArmorAura = 0 end
end

function CombatFeedback:decayLowArmorAura(dt)
    if self.lowArmorAura > 0 then
        self.lowArmorAura = self.lowArmorAura * math.max(0, 1 - math.min(1, dt * 3.5))
        if self.lowArmorAura < 0.005 then self.lowArmorAura = 0 end
    end
end

function CombatFeedback:consumeHitstop(dt)
    if self.hitstopTimer > 0 then
        self.hitstopTimer = math.max(0, self.hitstopTimer - dt)
        return true
    end
    return false
end

function CombatFeedback:tickHullFlash(dt)
    self.hullFlashTimer = math.max(0, self.hullFlashTimer - dt)
end

return CombatFeedback
