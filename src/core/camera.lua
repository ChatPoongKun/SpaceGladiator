local Arena = require("src.core.arena")
local Collision = require("src.core.collision")
local Camera = {}
Camera.__index = Camera
Camera.BOOST_ZOOM_OUT = 0.025
Camera.BOOST_PAN_OFFSET = 5
Camera.BOOST_PULLBACK_RATE = 14

function Camera.new(x, y, opts)
    return setmetatable({
        x = x, y = y, zoom = 1, arenaZoom = nil, screenOffsetY = 0, pullback = 0,
        shakeAmp = 0, shakeTimer = 0, shakeDuration = 0, shakeTime = 0,
        shakeOffsetX = 0, shakeOffsetY = 0,
        disableEffects = (opts and opts.disableEffects == true) or false,
    }, Camera)
end

function Camera:addShake(amplitude, duration)
    if self.disableEffects then return end
    local currentEffective = 0
    if (self.shakeDuration or 0) > 0 and (self.shakeTimer or 0) > 0 then
        local ratio = self.shakeTimer / self.shakeDuration
        currentEffective = (self.shakeAmp or 0) * ratio * ratio
    end
    self.shakeAmp = math.max(currentEffective, amplitude or 0)
    self.shakeDuration = math.max(duration or 0, self.shakeTimer or 0)
    self.shakeTimer = self.shakeDuration
end

function Camera:shakeIntensity()
    if self.disableEffects then
        return 0
    end
    if self.replayShakeIntensity ~= nil then
        return self.replayShakeIntensity
    end
    if (self.shakeDuration or 0) <= 0 or (self.shakeTimer or 0) <= 0 then
        return 0
    end
    local ratio = self.shakeTimer / self.shakeDuration
    return math.min(1, ((self.shakeAmp or 0) * ratio * ratio) / 16)
end

function Camera:captureReplayState()
    return {
        x = self.x or Arena.width * 0.5,
        y = self.y or Arena.height * 0.5,
        zoom = self.zoom or 1,
        arenaZoom = self.arenaZoom or self.zoom or 1,
        arenaWidth = Arena.width,
        arenaHeight = Arena.height,
        screenOffsetY = self.screenOffsetY or 0,
        pullback = self.pullback or 0,
        shakeIntensity = self:shakeIntensity(),
    }
end

function Camera.buildReplayProxy(s0, s1, alpha, width, height)
    if not s0 then return nil end
    local t = alpha or 0
    local nextS = s1 or s0
    local aw = s0.arenaWidth or Arena.width
    local ah = s0.arenaHeight or Arena.height
    local pullback = (s0.pullback or 0) + ((nextS.pullback or s0.pullback or 0) - (s0.pullback or 0)) * t
    local fit = math.min((width or aw) / aw, (height or ah) / ah)
    local shake = (s0.shakeIntensity or 0) + ((nextS.shakeIntensity or s0.shakeIntensity or 0) - (s0.shakeIntensity or 0)) * t
    local screenOffY = (s0.screenOffsetY or 0) + ((nextS.screenOffsetY or s0.screenOffsetY or 0) - (s0.screenOffsetY or 0)) * t
    return setmetatable({
        x = (s0.x or aw * 0.5) + ((nextS.x or s0.x or aw * 0.5) - (s0.x or aw * 0.5)) * t,
        y = (s0.y or ah * 0.5) + ((nextS.y or s0.y or ah * 0.5) - (s0.y or ah * 0.5)) * t,
        zoom = fit * (1 - Camera.BOOST_ZOOM_OUT * pullback),
        arenaZoom = fit,
        screenOffsetY = screenOffY,
        pullback = pullback,
        replayShakeIntensity = shake,
    }, Camera)
end

function Camera:updateShake(dt, freezeDecay)
    if self.disableEffects then
        self.shakeAmp, self.shakeTimer, self.shakeDuration = 0, 0, 0
        self.shakeOffsetX, self.shakeOffsetY = 0, 0
        return 0, 0
    end
    self.shakeTime = (self.shakeTime or 0) + math.max(0, dt or 0)
    if not freezeDecay and (self.shakeTimer or 0) > 0 then
        self.shakeTimer = math.max(0, self.shakeTimer - math.max(0, dt or 0))
    end
    if (self.shakeTimer or 0) <= 0 or (self.shakeDuration or 0) <= 0 or (self.shakeAmp or 0) <= 0 then
        self.shakeAmp, self.shakeOffsetX, self.shakeOffsetY = 0, 0, 0
        return 0, 0
    end
    local falloff = freezeDecay and 1 or (self.shakeTimer / self.shakeDuration) ^ 2
    local mag = self.shakeAmp * falloff
    local t = self.shakeTime
    self.shakeOffsetX = (math.sin(t * 73) * 0.65 + math.cos(t * 131) * 0.35) * mag
    self.shakeOffsetY = (math.cos(t * 89) * 0.65 + math.sin(t * 113) * 0.35) * mag
    return self.shakeOffsetX, self.shakeOffsetY
end

function Camera:update(dt, ship, width, height, opts)
    local fit = math.min(width / Arena.width, height / Arena.height)
    self.screenOffsetY = 0
    if self.disableEffects or (opts and opts.disableEffects) then
        self.pullback = 0
        self.arenaZoom = fit
        self.zoom = fit
        self.shakeAmp, self.shakeTimer, self.shakeDuration = 0, 0, 0
        self.shakeOffsetX, self.shakeOffsetY = 0, 0
        self.x = Arena.width / 2
        self.y = Arena.height / 2
        return
    end
    if not (opts and opts.keepZoom) then
        if self.arenaZoom == nil or dt <= 0 or (opts and opts.snapZoom) then
            self.arenaZoom = fit
        else
            local zoomEase = 1 - math.exp(-5.0 * dt)
            self.arenaZoom = self.arenaZoom + (fit - self.arenaZoom) * zoomEase
        end
    elseif self.arenaZoom == nil then
        self.arenaZoom = fit
    end
    local easing = 1 - math.exp(-Camera.BOOST_PULLBACK_RATE * dt)
    local targetBoost = (type(ship.boostLevel) == "number" and ship.boostLevel == ship.boostLevel) and ship.boostLevel or 0
    if self.pullback ~= self.pullback then self.pullback = 0 end
    self.pullback = self.pullback + (targetBoost - self.pullback) * easing
    self.zoom = (self.arenaZoom or fit) * (1 - Camera.BOOST_ZOOM_OUT * self.pullback)

    local totalBoost = (ship.boostHold or 0) + (ship.boostFalloff or 0)
    local shake = 0
    if totalBoost > 0 and (ship.boostRemaining or 0) > 0 then
        local age = totalBoost - ship.boostRemaining
        shake = math.sin(age * 95) * math.max(0, 1 - age / 0.16) * 5
    end
    local sx, sy = self:updateShake(dt, opts and opts.freezeDecay)
    self.x = Arena.width / 2 + ship.boostX * self.pullback * Camera.BOOST_PAN_OFFSET - ship.boostY * shake + sx
    self.y = Arena.height / 2 + ship.boostY * self.pullback * Camera.BOOST_PAN_OFFSET + ship.boostX * shake + sy
end

function Camera:screenToWorld(x, y, width, height)
    return (x - width / 2) / self.zoom + self.x,
        (y - height / 2 - self.screenOffsetY) / self.zoom + self.y
end

function Camera:worldToScreen(x, y, width, height)
    return (x - self.x) * self.zoom + width / 2,
        (y - self.y) * self.zoom + height / 2 + self.screenOffsetY
end

function Camera:clipRay(x, y, dx, dy, width, height)
    local sx, sy = self:worldToScreen(x, y, width, height)
    local near, exit = Collision.rectangleInterval(sx, sy, dx, dy, width, height)
    local entry = math.max(0, near)
    if entry < exit then return entry / self.zoom, exit / self.zoom end
end

return Camera
