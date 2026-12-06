-- Persistent UI font manager with fallback support.
-- Pure-Lua safe (guards love.filesystem and love.graphics so headless unit tests run cleanly).

local I18n = require("src.core.i18n")

local Fonts = {}

Fonts.SETTINGS_FILE = "font_settings.txt"
Fonts.DEFAULT_FONT = "april16_promise"
Fonts.TITLE_FONT_PATH = "assets/fonts/DriftMenu.ttf"
Fonts.FONTS = { "april16_promise", "drift", "puzzle_sans_super", "dos_saemmul" }
Fonts.FONT_PATHS = {
    drift = "assets/fonts/DriftMenu.ttf",
    april16_promise = "assets/fonts/April16th-Promise.otf",
    puzzle_sans_super = "assets/fonts/PuzzleSansSuper.ttf",
    dos_saemmul = "assets/fonts/DOSSaemmul.ttf",
}

Fonts.font = Fonts.DEFAULT_FONT

local fallbackCache = {}

local function getFallbackFont(size, scale)
    local key = tostring(size) .. ":" .. tostring(scale)
    if fallbackCache[key] then
        return fallbackCache[key]
    end
    local ok, fb = pcall(love.graphics.newFont, Fonts.TITLE_FONT_PATH, size, "normal", scale)
    if ok and fb then
        fallbackCache[key] = fb
        return fb
    end
    return nil
end

function Fonts.isValidFont(id)
    return type(id) == "string" and Fonts.FONT_PATHS[id] ~= nil
end

function Fonts.getFont()
    return Fonts.font
end

function Fonts.getFontPath(id)
    local target = id or Fonts.font
    return Fonts.FONT_PATHS[target] or Fonts.TITLE_FONT_PATH
end

function Fonts.setFont(id)
    if not Fonts.isValidFont(id) then
        return false
    end
    Fonts.font = id
    return true
end

function Fonts.nextFont(dir)
    dir = (dir and dir < 0) and -1 or 1
    local idx = 1
    for i, id in ipairs(Fonts.FONTS) do
        if id == Fonts.font then
            idx = i
            break
        end
    end
    local nextIdx = ((idx - 1 + dir) % #Fonts.FONTS) + 1
    return Fonts.FONTS[nextIdx]
end

function Fonts.getFontLabel(id)
    local target = Fonts.isValidFont(id) and id or Fonts.font
    return I18n.t("settings.font." .. target)
end

function Fonts.newUIFont(size, scale, id)
    if not (love and love.graphics and love.graphics.newFont) then
        return nil
    end
    local resolvedScale = math.max(1, scale or 1)
    local path = Fonts.getFontPath(id)
    local ok, font = pcall(love.graphics.newFont, path, size, "normal", resolvedScale)
    if path ~= Fonts.TITLE_FONT_PATH then
        if ok and font then
            local fallback = getFallbackFont(size, resolvedScale)
            if fallback and font.setFallbacks then
                pcall(font.setFallbacks, font, fallback)
            end
            return font
        end
        local fbOk, fbFont = pcall(love.graphics.newFont, Fonts.TITLE_FONT_PATH, size, "normal", resolvedScale)
        if fbOk and fbFont then
            return fbFont
        end
    elseif ok and font then
        return font
    end
    return love.graphics.newFont(size, "normal", resolvedScale)
end

function Fonts.serializeSettings(id)
    local valid = Fonts.isValidFont(id) and id or Fonts.DEFAULT_FONT
    return string.format("font=%s\n", valid)
end

function Fonts.parseSettings(content)
    if type(content) ~= "string" then return nil end
    for line in content:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k == "font" and Fonts.isValidFont(v) then
            return v
        end
    end
    return nil
end

function Fonts.loadSettings()
    if not (love and love.filesystem) then
        return Fonts.DEFAULT_FONT
    end
    if love.filesystem.getInfo(Fonts.SETTINGS_FILE) then
        local content = love.filesystem.read(Fonts.SETTINGS_FILE)
        local parsed = Fonts.parseSettings(content)
        if parsed then
            return parsed
        end
    end
    return Fonts.DEFAULT_FONT
end

function Fonts.saveSettings()
    if not (love and love.filesystem and love.filesystem.write) then
        return false
    end
    local payload = Fonts.serializeSettings(Fonts.font)
    return love.filesystem.write(Fonts.SETTINGS_FILE, payload) == true
end

return Fonts
