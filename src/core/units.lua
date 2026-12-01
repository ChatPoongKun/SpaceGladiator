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

return Units
