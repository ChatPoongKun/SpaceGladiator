local Arena = {
    width = 1280,
    height = 720,
    baseWidth = 1280,
    baseHeight = 720,
    scale = 1.0,
    BOSS_SCALE = 1.2,
}

-- Keep the playable arena in logical world units so ship speeds, wrap distances,
-- weapon ranges, and combat geometry remain consistent across resolutions and aspect ratios.
function Arena.setScale(scale)
    local s = tonumber(scale) or 1.0
    if s <= 0 then s = 1.0 end
    Arena.scale = s
    Arena.width = math.floor(Arena.baseWidth * s + 0.5)
    Arena.height = math.floor(Arena.baseHeight * s + 0.5)
end

function Arena.resize()
    local s = Arena.scale or 1.0
    Arena.width = math.floor(Arena.baseWidth * s + 0.5)
    Arena.height = math.floor(Arena.baseHeight * s + 0.5)
end

function Arena.draw(boostLevel, feverAura)
    if (Arena.scale or 1.0) <= 1.01 or not (love and love.graphics) then return end
    local g = love.graphics
    local w, h = Arena.width, Arena.height
    local pulse = 0.22 + 0.12 * math.max(boostLevel or 0, feverAura or 0)
    g.push("all")
    g.setLineWidth(1.2)
    g.setColor(0.32, 0.78, 0.90, pulse * 0.65)
    g.rectangle("line", 0.5, 0.5, w - 1, h - 1)
    local bracket = 28
    g.setLineWidth(2.0)
    g.setColor(1.0, 0.62, 0.28, pulse * 1.15)
    g.line(1, bracket, 1, 1, bracket, 1)
    g.line(w - bracket, 1, w - 1, 1, w - 1, bracket)
    g.line(1, h - bracket, 1, h - 1, bracket, h - 1)
    g.line(w - bracket, h - 1, w - 1, h - 1, w - 1, h - bracket)
    g.pop()
end

return Arena
