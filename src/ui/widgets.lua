local Theme = require("src.ui.theme")
local Units = require("src.core.units")
local PartSpecView = require("src.ui.part_spec_view")

local Widgets = {}

function Widgets.pointInRect(px, py, x, y, w, h)
    return px >= x and px <= x + w and py >= y and py <= y + h
end

function Widgets.getWrappedTextHeight(font, lineCount)
    local n = math.max(1, lineCount or 1)
    local h = font:getHeight()
    local lh = (font.getLineHeight and font:getLineHeight()) or 1
    return (n - 1) * (h * lh) + h
end

function Widgets.formatStatValue(val, opts)
    opts = opts or {}
    if opts.format then
        return opts.format(val)
    end
    local n = (tonumber(val) or 0) * (opts.scale or 1)
    if math.abs(n) < 1e-6 then n = 0 end
    local numStr = opts.commas and Units.formatWithCommas(n, opts.decimals) or PartSpecView.formatNum(n, opts.decimals)
    if opts.signed and n > 0 then
        numStr = "+" .. numStr
    end
    return numStr .. (opts.unit or "")
end

function Widgets.drawStatusMark(cx, cy, r, ok)
    local g = love.graphics
    if ok then
        g.circle("fill", cx, cy, r * 0.72)
    else
        g.setLineWidth(1.5)
        g.line(cx - r * 0.65, cy - r * 0.65, cx + r * 0.65, cy + r * 0.65)
        g.line(cx + r * 0.65, cy - r * 0.65, cx - r * 0.65, cy + r * 0.65)
    end
end

function Widgets.drawKeycap(x, y, w, h, label, font, alpha, style)
    local g = love.graphics
    local a = alpha == nil and 1 or alpha
    if style == "menu" then
        local P = Theme.menuPalette
        g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.76 * a)
        g.rectangle("fill", x, y, w, h, 2, 2)
        Theme.setColor(P.iceGlow, 0.42 * a)
        g.setLineWidth(1)
        g.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 2, 2)
        g.setFont(font)
        Theme.setColor(P.iceWhite, 0.92 * a)
    else
        local c = Theme.colors
        g.setColor(0.045, 0.105, 0.165, 0.65 * a)
        g.rectangle("fill", x, y, w, h, 2, 2)
        Theme.setColor(c.accent, 0.36 * a)
        g.setLineWidth(1)
        g.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 2, 2)
        g.setFont(font)
        Theme.setColor(c.textHero, 0.90 * a)
    end
    local tw = font:getWidth(label)
    local th = font:getHeight()
    g.print(label, math.floor(x + (w - tw) * 0.5 + 0.5), math.floor(y + (h - th) * 0.5 + 0.5))
end

return Widgets
