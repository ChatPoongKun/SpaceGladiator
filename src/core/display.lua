-- Resolution-independent 16:9 virtual viewport, display mode, and resolution manager.
-- Keeps the logical arena, backdrops, and UI locked to a centered 16:9 (1280x720) viewport
-- with pure black letterbox/pillarbox bars and a subtle 1px frame border across all aspect ratios.

local I18n = require("src.core.i18n")

local Display = {}

Display.VIRTUAL_WIDTH = 1280
Display.VIRTUAL_HEIGHT = 720
Display.MIN_WINDOW_WIDTH = 800
Display.MIN_WINDOW_HEIGHT = 450

Display.SETTINGS_FILE = "display_settings.txt"
Display.LEGACY_FULLSCREEN_FILE = "fullscreen.txt"

Display.DEFAULT_MODE = "borderless"
Display.MODES = { "windowed", "borderless", "fullscreen" }
Display.MODE_LABELS = {
    windowed = "Windowed",
    borderless = "Borderless",
    fullscreen = "Fullscreen",
}

function Display.getModeLabel(mode)
    if Display.isValidMode(mode) then
        return I18n.t("settings.displayMode." .. mode)
    end
    return tostring(mode or "")
end

Display.PRESET_RESOLUTIONS = {
    { w = 800,  h = 600,  aspect = "4:3" },
    { w = 1024, h = 768,  aspect = "4:3" },
    { w = 1280, h = 720,  aspect = "16:9" },
    { w = 1280, h = 800,  aspect = "16:10" },
    { w = 1366, h = 768,  aspect = "16:9" },
    { w = 1600, h = 900,  aspect = "16:9" },
    { w = 1920, h = 1080, aspect = "16:9" },
    { w = 1920, h = 1200, aspect = "16:10" },
    { w = 2560, h = 1080, aspect = "21:9" },
    { w = 2560, h = 1440, aspect = "16:9" },
    { w = 3440, h = 1440, aspect = "21:9" },
    { w = 3840, h = 2160, aspect = "16:9" },
}

Display.windowWidth = Display.VIRTUAL_WIDTH
Display.windowHeight = Display.VIRTUAL_HEIGHT
Display.borderlessOverscanY = 0
Display.viewportWidth = Display.VIRTUAL_WIDTH
Display.viewportHeight = Display.VIRTUAL_HEIGHT
Display.scale = 1
Display.offsetX = 0
Display.offsetY = 0
Display.mode = Display.DEFAULT_MODE
Display.selectedWidth = Display.VIRTUAL_WIDTH
Display.selectedHeight = Display.VIRTUAL_HEIGHT

local function isWindowsOS()
    if love and love.system and love.system.getOS then
        return love.system.getOS() == "Windows"
    end
    return package.config:sub(1, 1) == "\\"
end

function Display.displayResolution()
    local w = Display.windowWidth or Display.VIRTUAL_WIDTH
    local h = math.max(1, (Display.windowHeight or Display.VIRTUAL_HEIGHT) - (Display.borderlessOverscanY or 0))
    return w, h
end

local function gcd(a, b)
    a, b = math.abs(math.floor(a)), math.abs(math.floor(b))
    while b ~= 0 do
        a, b = b, a % b
    end
    return math.max(1, a)
end

function Display.formatAspect(w, h)
    if not w or not h or w <= 0 or h <= 0 then return "16:9" end
    local ratio = w / h
    if math.abs(ratio - 16 / 9) < 0.02 then return "16:9" end
    if math.abs(ratio - 16 / 10) < 0.02 then return "16:10" end
    if math.abs(ratio - 4 / 3) < 0.02 then return "4:3" end
    if math.abs(ratio - 21 / 9) < 0.06 then return "21:9" end
    if math.abs(ratio - 32 / 9) < 0.06 then return "32:9" end
    local d = gcd(w, h)
    return string.format("%d:%d", math.floor(w / d + 0.5), math.floor(h / d + 0.5))
end

function Display.formatResolution(w, h)
    return string.format("%dx%d (%s)", math.floor(w + 0.5), math.floor(h + 0.5), Display.formatAspect(w, h))
end

function Display.computeViewport(windowW, windowH, virtualW, virtualH)
    virtualW = virtualW or Display.VIRTUAL_WIDTH
    virtualH = virtualH or Display.VIRTUAL_HEIGHT
    windowW = math.max(1, windowW or virtualW)
    windowH = math.max(1, windowH or virtualH)
    local scale = math.min(windowW / virtualW, windowH / virtualH)
    local offsetX = (windowW - virtualW * scale) * 0.5
    local offsetY = (windowH - virtualH * scale) * 0.5
    return scale, offsetX, offsetY
end

function Display.resize(windowW, windowH)
    if not windowW or not windowH or windowW <= 0 or windowH <= 0 then return end
    Display.windowWidth = windowW
    Display.windowHeight = windowH
    local logicalH = math.max(1, windowH - (Display.borderlessOverscanY or 0))
    Display.scale, Display.offsetX, Display.offsetY = Display.computeViewport(
        windowW, logicalH, Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT
    )
    Display.viewportWidth = Display.VIRTUAL_WIDTH * Display.scale
    Display.viewportHeight = Display.VIRTUAL_HEIGHT * Display.scale
end

function Display.viewportRect()
    local s = Display.scale or 1
    local x = math.floor((Display.offsetX or 0) + 0.5)
    local y = math.floor((Display.offsetY or 0) + 0.5)
    local w = math.max(1, math.floor((Display.VIRTUAL_WIDTH * s) + 0.5))
    local h = math.max(1, math.floor((Display.VIRTUAL_HEIGHT * s) + 0.5))
    return x, y, w, h
end

function Display.isLetterboxed()
    local x, y, w, h = Display.viewportRect()
    local winW, winH = Display.displayResolution()
    return x > 0 or y > 0 or w < winW or h < winH
end

function Display.windowToVirtual(wx, wy)
    local s = Display.scale
    if not s or s <= 0 then return wx or 0, wy or 0 end
    return ((wx or 0) - Display.offsetX) / s, ((wy or 0) - Display.offsetY) / s
end

function Display.clampVirtual(vx, vy)
    return math.max(0, math.min(Display.VIRTUAL_WIDTH, vx or 0)),
        math.max(0, math.min(Display.VIRTUAL_HEIGHT, vy or 0))
end

function Display.virtualToWindow(vx, vy)
    local s = Display.scale or 1
    return Display.offsetX + (vx or 0) * s, Display.offsetY + (vy or 0) * s
end

function Display.virtualRectToWindow(vx, vy, vw, vh)
    local s = Display.scale or 1
    return Display.offsetX + (vx or 0) * s, Display.offsetY + (vy or 0) * s, (vw or 0) * s, (vh or 0) * s
end

-- Returns the full 16:9 viewport bounds in virtual coordinates.
function Display.virtualOverscanBounds()
    return 0, 0, Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT
end

function Display.getMousePosition()
    if not (love and love.mouse and love.mouse.getPosition) then
        return Display.VIRTUAL_WIDTH * 0.5, Display.VIRTUAL_HEIGHT * 0.5
    end
    local mx, my = love.mouse.getPosition()
    return Display.clampVirtual(Display.windowToVirtual(mx, my))
end

function Display.applyTransform()
    if not (love and love.graphics) then return end
    local g = love.graphics
    g.origin()
    g.translate(Display.offsetX, Display.offsetY)
    g.scale(Display.scale, Display.scale)
end

function Display.applyViewportScissor()
    if not (love and love.graphics and love.graphics.setScissor) then return end
    local x, y, w, h = Display.viewportRect()
    love.graphics.setScissor(x, y, w, h)
end

function Display.drawLetterboxFrame()
    if not (love and love.graphics) then return end
    local g = love.graphics
    local x, y, w, h = Display.viewportRect()
    local winW = math.max(1, Display.windowWidth or w)
    local winH = math.max(1, Display.windowHeight or h)
    local logicalW, logicalH = Display.displayResolution()
    local hasBars = x > 0 or y > 0 or w < logicalW or h < logicalH
    local hasFillArea = hasBars or w < winW or h < winH

    g.push("all")
    g.origin()
    g.setShader()
    g.setScissor()
    g.setBlendMode("alpha")

    if hasFillArea then
        g.setColor(0, 0, 0, 1)
        if y > 0 then
            g.rectangle("fill", 0, 0, winW, y)
        end
        local bottomY = y + h
        if bottomY < winH then
            g.rectangle("fill", 0, bottomY, winW, winH - bottomY)
        end
        if x > 0 then
            g.rectangle("fill", 0, y, x, h)
        end
        local rightX = x + w
        if rightX < winW then
            g.rectangle("fill", rightX, y, winW - rightX, h)
        end
    end

    g.setLineStyle("rough")
    g.setLineWidth(1)
    g.setColor(0.32, 0.56, 0.72, hasBars and 0.34 or 0.20)
    g.rectangle("line", x + 0.5, y + 0.5, math.max(1, w - 1), math.max(1, h - 1))
    g.pop()
end

-- Quantized DPI scale for font rasterization so text remains razor-sharp at 1080p/1440p/4K
-- without regenerating font atlases on tiny 1px window drags.
function Display.fontDpiScale()
    local osDpi = (love and love.window and love.window.getDPIScale) and love.window.getDPIScale() or 1
    local raw = math.max(1, math.min(4, (Display.scale or 1) * osDpi))
    return math.floor(raw * 4 + 0.5) / 4
end

function Display.getDesktopDimensions()
    if love and love.window and love.window.getDesktopDimensions then
        local _, _, flags = love.window.getMode()
        local displayIdx = (flags and flags.display) or 1
        local dw, dh = love.window.getDesktopDimensions(displayIdx)
        if dw and dh and dw > 0 and dh > 0 then
            return dw, dh
        end
    end
    return 1920, 1080
end

function Display.getAvailableResolutions(deskW, deskH)
    if not deskW or not deskH then
        deskW, deskH = Display.getDesktopDimensions()
    end
    local list = {}
    local seen = {}
    local function addRes(w, h, aspect)
        w, h = math.floor(w + 0.5), math.floor(h + 0.5)
        if w < Display.MIN_WINDOW_WIDTH or h < Display.MIN_WINDOW_HEIGHT then return end
        local key = w .. "x" .. h
        if seen[key] then return end
        seen[key] = true
        list[#list + 1] = { w = w, h = h, aspect = aspect or Display.formatAspect(w, h) }
    end

    for _, preset in ipairs(Display.PRESET_RESOLUTIONS) do
        if preset.w <= deskW and preset.h <= deskH then
            addRes(preset.w, preset.h, preset.aspect)
        end
    end
    addRes(deskW, deskH, Display.formatAspect(deskW, deskH))

    if #list == 0 then
        list[1] = { w = Display.VIRTUAL_WIDTH, h = Display.VIRTUAL_HEIGHT, aspect = "16:9" }
    end

    table.sort(list, function(a, b)
        if a.w ~= b.w then return a.w < b.w end
        return a.h < b.h
    end)
    return list
end

function Display.isValidMode(mode)
    return mode == "windowed" or mode == "borderless" or mode == "fullscreen"
end

function Display.serializeSettings(mode, w, h)
    mode = Display.isValidMode(mode) and mode or Display.DEFAULT_MODE
    w = math.max(Display.MIN_WINDOW_WIDTH, math.floor((w or Display.VIRTUAL_WIDTH) + 0.5))
    h = math.max(Display.MIN_WINDOW_HEIGHT, math.floor((h or Display.VIRTUAL_HEIGHT) + 0.5))
    return string.format("mode=%s\nwidth=%d\nheight=%d\n", mode, w, h)
end

function Display.parseSettings(content)
    if type(content) ~= "string" then return nil end
    local mode, w, h = nil, nil, nil
    for line in content:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k == "mode" and Display.isValidMode(v) then
            mode = v
        elseif k == "width" then
            w = tonumber(v)
        elseif k == "height" then
            h = tonumber(v)
        end
    end
    if not mode and not w and not h then return nil end
    return {
        mode = mode or Display.DEFAULT_MODE,
        width = (w and w >= Display.MIN_WINDOW_WIDTH) and math.floor(w) or Display.VIRTUAL_WIDTH,
        height = (h and h >= Display.MIN_WINDOW_HEIGHT) and math.floor(h) or Display.VIRTUAL_HEIGHT,
    }
end

function Display.loadSettings()
    if not (love and love.filesystem) then
        return { mode = Display.DEFAULT_MODE, width = Display.VIRTUAL_WIDTH, height = Display.VIRTUAL_HEIGHT }
    end
    if love.filesystem.getInfo(Display.SETTINGS_FILE) then
        local content = love.filesystem.read(Display.SETTINGS_FILE)
        local parsed = Display.parseSettings(content)
        if parsed then return parsed end
    end
    -- Migrate legacy fullscreen.txt cleanly
    if love.filesystem.getInfo(Display.LEGACY_FULLSCREEN_FILE) then
        local legacy = love.filesystem.read(Display.LEGACY_FULLSCREEN_FILE)
        if legacy == "1" then
            return { mode = "borderless", width = Display.VIRTUAL_WIDTH, height = Display.VIRTUAL_HEIGHT }
        elseif legacy == "0" then
            return { mode = "windowed", width = Display.VIRTUAL_WIDTH, height = Display.VIRTUAL_HEIGHT }
        end
    end
    return { mode = Display.DEFAULT_MODE, width = Display.VIRTUAL_WIDTH, height = Display.VIRTUAL_HEIGHT }
end

function Display.saveSettings()
    if not (love and love.filesystem and love.filesystem.write) then return false end
    local payload = Display.serializeSettings(Display.mode, Display.selectedWidth, Display.selectedHeight)
    return love.filesystem.write(Display.SETTINGS_FILE, payload) == true
end

function Display.syncFromWindow()
    if not (love and love.graphics) then return end
    local w, h = love.graphics.getDimensions()
    local overscanY = 0
    if love.window and love.window.getFullscreen then
        local isFull, fullType = love.window.getFullscreen()
        local _, _, flags = love.window.getMode and love.window.getMode()
        if isFull then
            Display.mode = (fullType == "exclusive") and "fullscreen" or "borderless"
        elseif flags and flags.borderless then
            Display.mode = "borderless"
            if isWindowsOS() and love.window.getDesktopDimensions then
                local _, deskH = love.window.getDesktopDimensions(flags.display or 1)
                if deskH and h == deskH + 1 then
                    overscanY = 1
                end
            end
        else
            Display.mode = "windowed"
        end
    end
    Display.borderlessOverscanY = overscanY
    Display.resize(w, h)
end

function Display.applyMode(mode, resW, resH)
    mode = Display.isValidMode(mode) and mode or Display.mode or Display.DEFAULT_MODE
    resW = math.max(Display.MIN_WINDOW_WIDTH, math.floor((resW or Display.selectedWidth or Display.VIRTUAL_WIDTH) + 0.5))
    resH = math.max(Display.MIN_WINDOW_HEIGHT, math.floor((resH or Display.selectedHeight or Display.VIRTUAL_HEIGHT) + 0.5))

    if not (love and love.window and love.window.updateMode) then
        Display.mode = mode
        Display.selectedWidth, Display.selectedHeight = resW, resH
        Display.borderlessOverscanY = 0
        Display.resize(resW, resH)
        return true
    end

    local curW, curH, curFlags = love.window.getMode()
    local displayIdx = (curFlags and curFlags.display) or 1
    local vsync = (curFlags and curFlags.vsync ~= nil) and curFlags.vsync or 1
    local msaa = (curFlags and curFlags.msaa ~= nil) and curFlags.msaa or 4
    local deskW, deskH = love.window.getDesktopDimensions(displayIdx)
    if not deskW or deskW <= 0 then deskW, deskH = 1920, 1080 end
    local useWinBorderless = isWindowsOS()

    if mode == "borderless" then
        if useWinBorderless then
            local wx, wy
            if love.window.getPosition then
                wx, wy = love.window.getPosition()
            end
            if curFlags and (not curFlags.fullscreen) and curFlags.borderless
                and curW == deskW and curH == deskH + 1
                and (wx == nil or (wx == 0 and wy == 0)) then
                Display.mode = mode
                Display.selectedWidth = resW
                Display.selectedHeight = resH
                Display.borderlessOverscanY = 1
                Display.resize(love.graphics.getDimensions())
                return true
            end
        elseif curFlags and curFlags.fullscreen and curFlags.fullscreentype == "desktop"
            and curW == deskW and curH == deskH then
            Display.mode = mode
            Display.selectedWidth = resW
            Display.selectedHeight = resH
            Display.borderlessOverscanY = 0
            Display.resize(love.graphics.getDimensions())
            return true
        end
    end

    local targetW, targetH, flags
    if mode == "borderless" then
        if useWinBorderless then
            -- Avoid 1:1 monitor-size borderless OpenGL Direct Flip stall on Windows NVIDIA drivers.
            targetW, targetH = deskW, deskH + 1
            flags = {
                fullscreen = false,
                borderless = true,
                resizable = false,
                vsync = vsync,
                msaa = msaa,
                x = 0,
                y = 0,
                centered = false,
                display = displayIdx,
            }
        else
            targetW, targetH = deskW, deskH
            flags = {
                fullscreen = true,
                fullscreentype = "desktop",
                borderless = false,
                resizable = true,
                vsync = vsync,
                msaa = msaa,
                minwidth = Display.MIN_WINDOW_WIDTH,
                minheight = Display.MIN_WINDOW_HEIGHT,
                display = displayIdx,
            }
        end
    elseif mode == "fullscreen" then
        targetW, targetH = math.min(resW, deskW), math.min(resH, deskH)
        flags = {
            fullscreen = true,
            fullscreentype = "exclusive",
            borderless = false,
            resizable = false,
            vsync = vsync,
            msaa = msaa,
            display = displayIdx,
        }
    else
        targetW, targetH = math.min(resW, deskW), math.min(resH, deskH)
        flags = {
            fullscreen = false,
            borderless = false,
            resizable = true,
            vsync = vsync,
            msaa = msaa,
            minwidth = Display.MIN_WINDOW_WIDTH,
            minheight = Display.MIN_WINDOW_HEIGHT,
            centered = true,
            display = displayIdx,
        }
    end

    local ok = love.window.updateMode(targetW, targetH, flags)
    if not ok then
        return false, I18n.t("settings.error.displayMode")
    end
    if mode == "borderless" and useWinBorderless and love.window.setPosition then
        love.window.setPosition(0, 0, displayIdx)
    end

    Display.mode = mode
    Display.selectedWidth = resW
    Display.selectedHeight = resH
    Display.borderlessOverscanY = (mode == "borderless" and useWinBorderless) and 1 or 0
    Display.resize(love.graphics.getDimensions())
    return true
end

function Display.findResolutionIndex(list, w, h)
    for i, item in ipairs(list) do
        if item.w == w and item.h == h then return i end
    end
    -- Nearest fallback by pixel area
    local bestIdx, bestDiff = 1, math.huge
    local targetArea = (w or Display.VIRTUAL_WIDTH) * (h or Display.VIRTUAL_HEIGHT)
    for i, item in ipairs(list) do
        local diff = math.abs(item.w * item.h - targetArea)
        if diff < bestDiff then
            bestDiff, bestIdx = diff, i
        end
    end
    return bestIdx
end

function Display.nextMode(dir)
    dir = (dir and dir < 0) and -1 or 1
    local idx = 1
    for i, m in ipairs(Display.MODES) do
        if m == Display.mode then idx = i; break end
    end
    local nextIdx = ((idx - 1 + dir) % #Display.MODES) + 1
    return Display.MODES[nextIdx]
end

function Display.nextResolution(dir, deskW, deskH)
    dir = (dir and dir < 0) and -1 or 1
    local list = Display.getAvailableResolutions(deskW, deskH)
    local idx = Display.findResolutionIndex(list, Display.selectedWidth, Display.selectedHeight)
    local nextIdx = ((idx - 1 + dir) % #list) + 1
    return list[nextIdx], list
end

return Display
