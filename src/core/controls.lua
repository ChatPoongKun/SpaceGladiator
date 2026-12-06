-- Directional WASD flight steering resolver while keeping Ship physics intact.

local Controls = {}

-- Input-layer thresholds for directional WASD steering (Ship physics remain unchanged).
Controls.THRUST_ANGLE_THRESHOLD = math.rad(55)
Controls.REVERSE_THRUST_ANGLE = math.rad(30)
Controls.OPPOSITE_DOT_THRESHOLD = -0.4
Controls.MIN_BRAKE_SPEED = 15

local TAU = 2 * math.pi

local function clamp(value, lo, hi)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

function Controls.resolveFlightInput(ship, dt, keys)
    keys = keys or {}

    local ix = (keys.d and 1 or 0) - (keys.a and 1 or 0)
    local iy = (keys.s and 1 or 0) - (keys.w and 1 or 0)
    if ix == 0 and iy == 0 then
        return 0, false, false
    end

    local inputLen = math.sqrt(ix * ix + iy * iy)
    local dirX, dirY = ix / inputLen, iy / inputLen
    -- Ship angle 0 points up (dx = sin(angle), dy = -cos(angle)).
    local targetAngle = math.atan2(dirX, -dirY) % TAU
    local currentAngle = (ship and ship.angle) or 0
    local angleError = (targetAngle - currentAngle + math.pi) % TAU - math.pi

    local turnSpeed = (ship and ship.turnSpeed ~= nil) and ship.turnSpeed or 4.5
    local maxStep = turnSpeed * math.max(0, dt or 0)
    local turn = 0
    if maxStep > 1e-9 then
        turn = clamp(angleError / maxStep, -1, 1)
    elseif math.abs(angleError) > 1e-6 then
        turn = angleError > 0 and 1 or -1
    end

    local postError = angleError - turn * maxStep
    local absPostError = math.abs(postError)

    local vx = (ship and ship.vx) or 0
    local vy = (ship and ship.vy) or 0
    local speed = math.sqrt(vx * vx + vy * vy)
    local isOpposite = false
    if speed > Controls.MIN_BRAKE_SPEED then
        local forwardDot = (vx * dirX + vy * dirY) / speed
        isOpposite = forwardDot < Controls.OPPOSITE_DOT_THRESHOLD
    end

    local thrust = false
    local brake = false
    if isOpposite then
        local shipBrake = (ship and ship.brake ~= nil) and ship.brake or 2.5
        local shipThrust = (ship and ship.thrust) or 0
        local alignedThrust = absPostError <= Controls.REVERSE_THRUST_ANGLE and (shipThrust * math.cos(postError)) or 0
        if absPostError > Controls.REVERSE_THRUST_ANGLE or (shipBrake * speed) > alignedThrust then
            brake = true
            thrust = false
        else
            brake = false
            thrust = true
        end
    else
        brake = false
        thrust = absPostError <= Controls.THRUST_ANGLE_THRESHOLD
    end

    return turn, thrust, brake
end

return Controls
