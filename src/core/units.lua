local Units = {}

Units.PX_PER_KM = 10
Units.KM_PER_PX = 1 / Units.PX_PER_KM
Units.DISTANCE_UNIT = "km"
Units.SPEED_UNIT = "km/s"
Units.HUD_SPEED_UNIT = "KM/S"

--- Converts an internal pixel distance to display kilometers.
function Units.pxToKm(px)
    return (tonumber(px) or 0) * Units.KM_PER_PX
end

--- Converts an internal px/s speed to display km/s.
function Units.pxPerSecToKmPerSec(pxPerSec)
    return (tonumber(pxPerSec) or 0) * Units.KM_PER_PX
end

--- Formats a numeric value cleanly without trailing .0 when integral.
function Units.formatNumber(val, decimals)
    local n = tonumber(val) or 0
    if math.abs(n) < 1e-6 then n = 0 end
    if decimals and decimals > 0 then
        return string.format("%." .. decimals .. "f", n)
    end
    if math.abs(n - math.floor(n + 0.5)) < 1e-6 then
        return tostring(math.floor(n + 0.5))
    end
    return string.format("%.1f", n)
end

--- Formats an internal pixel distance as a kilometer string.
function Units.formatKm(px, decimals)
    return Units.formatNumber(Units.pxToKm(px), decimals) .. " " .. Units.DISTANCE_UNIT
end

--- Formats an internal px/s speed as a km/s string.
function Units.formatKmPerSec(pxPerSec, decimals)
    return Units.formatNumber(Units.pxPerSecToKmPerSec(pxPerSec), decimals) .. " " .. Units.SPEED_UNIT
end

--- Computes 180-degree turn (flip) time in milliseconds from turnSpeed (rad/s).
function Units.turnSpeedToFlipMs(turnSpeed)
    local v = tonumber(turnSpeed) or 0
    if v <= 0 then return nil end
    return (math.pi / v) * 1000
end

--- Computes 90% exponential deceleration time in milliseconds from brake rate (1/s).
function Units.brakeToDecel90Ms(brake)
    local v = tonumber(brake) or 0
    if v <= 0 then return nil end
    return (math.log(10) / v) * 1000
end

--- Formats a millisecond duration cleanly, or "--" when undefined/non-positive.
function Units.formatMs(ms)
    if ms == nil or ms <= 0 or ms ~= ms or ms == math.huge then
        return "--"
    end
    return string.format("%dms", math.floor(ms + 0.5))
end

--- Formats turn rate in rad/s, optionally with a leading '+' sign.
function Units.formatTurnRate(turnSpeed, signed)
    local v = tonumber(turnSpeed) or 0
    if math.abs(v) < 1e-6 then v = 0 end
    local prefix = (signed and v > 0) and "+" or ""
    return prefix .. Units.formatNumber(v, 1) .. " rad/s"
end

--- Formats deceleration rate in %/s (brake * 100), optionally with a leading '+' sign.
function Units.formatBrakeRate(brake, signed)
    local pct = (tonumber(brake) or 0) * 100
    if math.abs(pct) < 1e-6 then pct = 0 end
    local prefix = (signed and pct > 0) and "+" or ""
    return prefix .. Units.formatNumber(pct) .. "%/s"
end

--- Formats parenthetical 180-degree flip time note in ms.
function Units.formatTurnNote(turnSpeed)
    return "(" .. Units.formatMs(Units.turnSpeedToFlipMs(turnSpeed)) .. ")"
end

--- Formats parenthetical 90% deceleration time note in ms.
function Units.formatBrakeNote(brake)
    return "(" .. Units.formatMs(Units.brakeToDecel90Ms(brake)) .. ")"
end

return Units
