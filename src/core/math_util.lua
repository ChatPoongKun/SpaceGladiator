local MathUtil = {}

local TAU = 2 * math.pi

function MathUtil.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function MathUtil.lerp(a, b, t)
    return a + (b - a) * t
end

function MathUtil.hypot(dx, dy)
    return math.sqrt(dx * dx + dy * dy)
end

function MathUtil.shortestAngleDiff(fromAngle, toAngle)
    return (toAngle - fromAngle + math.pi) % TAU - math.pi
end

function MathUtil.wrappedDelta(delta, extent)
    if not extent or extent <= 0 then return delta end
    local half = extent * 0.5
    return (delta + half) % extent - half
end

function MathUtil.wrappedDiff(start, finish, extent)
    if not extent or extent <= 0 then return finish - start end
    local half = extent * 0.5
    return (finish - start + half) % extent - half
end

return MathUtil
