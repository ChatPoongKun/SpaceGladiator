local Arena = require("src.core.arena")
local Deps = require("src.core.deps")
local tau = 2 * math.pi
local aimGlowMesh, aimCoreMesh, aimMeshesTried = nil, nil, false

return function(Turret, deps)
Deps.check("turret_render", deps, {
    "beamLifetime", "explosionColors", "emberHash",
    "railColors", "plasmaColors", "mineColors", "empColors",
})
local beamLifetime = deps.beamLifetime
local explosionColors = deps.explosionColors
local emberHash = deps.emberHash
local railColors = deps.railColors
local plasmaColors = deps.plasmaColors
local mineColors = deps.mineColors
local empColors = deps.empColors

Turret.projectileRenderers = {}

function Turret.projectileRenderers.salvo_lance(g, missile, dx, dy, fade)
    -- VE3D-inspired Player Salvo: cyan serrated lance-dart + gradient-fading wake + scattered dots
    local px, py = -dy, dx
    local mx, my = missile.x, missile.y
    local pts = {}
    if missile.trail and #missile.trail >= 2 then
        for ti = 1, #missile.trail do
            pts[ti] = missile.trail[ti]
        end
        pts[#pts + 1] = { x = mx, y = my }
    else
        local fallbackLen = math.min(34, missile.speed * math.min(0.055, missile.age or 0))
        if fallbackLen > 0 then
            for si = 5, 0, -1 do
                local d = fallbackLen * (si / 5)
                pts[#pts + 1] = { x = mx - dx * d, y = my - dy * d }
            end
        end
    end

    g.setBlendMode("add")
    if #pts >= 2 then
        local segCount = #pts - 1
        for si = 1, segCount do
            local p0, p1 = pts[si], pts[si + 1]
            local frac = si / segCount
            local gAlpha = (frac ^ 1.65) * fade
            g.setLineWidth(1.2 + 4.4 * frac)
            g.setColor(0.141, 0.549, 1.0, 0.34 * gAlpha)
            g.line(p0.x, p0.y, p1.x, p1.y)
            g.setLineWidth(0.6 + 2.0 * frac)
            g.setColor(0.220, 0.863, 1.0, 0.85 * gAlpha)
            g.line(p0.x, p0.y, p1.x, p1.y)
            if frac > 0.45 then
                local coreAlpha = ((frac - 0.45) / 0.55) * fade
                g.setLineWidth(0.9 * frac)
                g.setColor(0.933, 0.984, 1.0, 0.82 * coreAlpha)
                g.line(p0.x, p0.y, p1.x, p1.y)
            end
        end
        if not missile.trail or #missile.trail < 2 then
            for di = 1, 3 do
                local f = di / 4
                local side = (di % 2 == 0) and 1 or -1
                local sx = mx - dx * (30 * f) + px * (side * (3.5 + di))
                local sy = my - dy * (30 * f) + py * (side * (3.5 + di))
                g.setColor(0.220, 0.863, 1.0, 0.65 * (1 - f) * fade)
                g.circle("fill", sx, sy, 1.5)
            end
        end
    end

    g.setColor(0.220, 0.863, 1.0, 0.34 * fade)
    g.circle("fill", mx, my, 9.0)
    g.setColor(0.72, 0.96, 1.0, 0.65 * fade)
    g.circle("fill", mx - dx * 5.0, my - dy * 5.0, 4.0)
    g.setBlendMode("alpha")

    -- Serrated lance-dart warhead (split into 2 strictly convex triangles around rear notch)
    local tipX, tipY = mx + dx * 9.0, my + dy * 9.0
    local notchX, notchY = mx - dx * 5.0, my - dy * 5.0
    local wingLX, wingLY = mx - dx * 10.5 + px * 3.8, my - dy * 10.5 + py * 3.8
    local wingRX, wingRY = mx - dx * 10.5 - px * 3.8, my - dy * 10.5 - py * 3.8
    g.setColor(0.933, 0.984, 1.0, fade)
    g.polygon("fill", tipX, tipY, wingLX, wingLY, notchX, notchY)
    g.polygon("fill", tipX, tipY, notchX, notchY, wingRX, wingRY)
    g.setLineWidth(1.0)
    g.setColor(0.220, 0.863, 1.0, 0.95 * fade)
    g.polygon("line", tipX, tipY, wingLX, wingLY, notchX, notchY, wingRX, wingRY)
end

function Turret.projectileRenderers.twin_dart(g, missile, dx, dy, fade)
    -- VP1B: Electric Twin-Facet Dart (pure-white diamond core + electric-blue/cyan tapered wake)
    local px, py = -dy, dx
    local mx, my = missile.x, missile.y
    local trail = math.min(24, missile.distance or 0)
    g.setBlendMode("add")
    if trail > 0 then
        g.setColor(0.141, 0.549, 1.0, 0.34 * fade)
        g.polygon("fill",
            mx + dx * 6.5, my + dy * 6.5,
            mx + px * 3.8, my + py * 3.8,
            mx - dx * trail, my - dy * trail,
            mx - px * 3.8, my - py * 3.8)
        local innerTrail = trail * 0.72
        g.setColor(0.220, 0.863, 1.0, 0.78 * fade)
        g.polygon("fill",
            mx + dx * 6.5, my + dy * 6.5,
            mx + px * 2.1, my + py * 2.1,
            mx - dx * innerTrail, my - dy * innerTrail,
            mx - px * 2.1, my - py * 2.1)
        g.setLineWidth(1.5)
        g.setColor(0.220, 0.863, 1.0, 0.82 * fade)
        g.line(mx, my, mx - dx * trail, my - dy * trail)
    else
        g.setColor(0.141, 0.549, 1.0, 0.42 * fade)
        g.circle("fill", mx, my, 5.5)
    end
    g.setBlendMode("alpha")
    g.setColor(1, 1, 1, fade)
    g.polygon("fill",
        mx + dx * 6.8, my + dy * 6.8,
        mx + px * 2.3, my + py * 2.3,
        mx - dx * 4.5, my - dy * 4.5,
        mx - px * 2.3, my - py * 2.3)
    g.setLineWidth(1.2)
    g.line(mx - dx * 6, my - dy * 6, mx, my)
    g.setLineWidth(0.8)
    g.setColor(0.56, 0.96, 1.0, 0.85 * fade)
    g.polygon("line",
        mx + dx * 6.8, my + dy * 6.8,
        mx + px * 2.3, my + py * 2.3,
        mx - dx * 4.5, my - dy * 4.5,
        mx - px * 2.3, my - py * 2.3)
end

function Turret.projectileRenderers.rail_slug(g, missile, dx, dy, fade)
    local px, py = -dy, dx
    local mx, my = missile.x, missile.y
    local charge = missile.chargeRatio or 0
    local len = 18 + 16 * charge
    local tailLen = 36 + 34 * charge
    local halfW = 2.6 + 1.4 * charge

    g.setBlendMode("add")
    g.setColor(railColors.glow[1], railColors.glow[2], railColors.glow[3], (0.34 + 0.18 * charge) * fade)
    g.polygon("fill",
        mx + dx * (len + 4), my + dy * (len + 4),
        mx + px * (halfW * 2.0), my + py * (halfW * 2.0),
        mx - dx * tailLen, my - dy * tailLen,
        mx - px * (halfW * 2.0), my - py * (halfW * 2.0))
    g.setColor(railColors.ring[1], railColors.ring[2], railColors.ring[3], 0.85 * fade)
    g.setLineWidth(2.0 + 1.2 * charge)
    g.line(mx - dx * tailLen * 0.85, my - dy * tailLen * 0.85, mx + dx * len * 0.8, my + dy * len * 0.8)
    g.setBlendMode("alpha")
    g.setColor(railColors.core[1], railColors.core[2], railColors.core[3], fade)
    g.polygon("fill",
        mx + dx * len, my + dy * len,
        mx + px * halfW, my + py * halfW,
        mx - dx * (len * 0.65), my - dy * (len * 0.65),
        mx - px * halfW, my - py * halfW)
end

function Turret.projectileRenderers.plasma_pellet(g, missile, dx, dy, fade)
    local mx, my = missile.x, missile.y
    local age = missile.age or 0
    local life = math.max(0.05, missile.lifetime or 0.3)
    local lifeFrac = math.max(0, 1 - age / life)
    local a = fade * (0.45 + 0.55 * lifeFrac)
    local r = 3.2 + 1.4 * lifeFrac

    g.setBlendMode("add")
    g.setColor(plasmaColors.glow[1], plasmaColors.glow[2], plasmaColors.glow[3], 0.35 * a)
    g.circle("fill", mx, my, r * 2.2)
    g.setColor(plasmaColors.ring[1], plasmaColors.ring[2], plasmaColors.ring[3], 0.85 * a)
    g.line(mx - dx * 9, my - dy * 9, mx + dx * 5, my + dy * 5)
    g.setBlendMode("alpha")
    g.setColor(plasmaColors.core[1], plasmaColors.core[2], plasmaColors.core[3], a)
    g.circle("fill", mx, my, r * 0.72)
end

function Turret.projectileRenderers.homing_dart(g, missile, dx, dy, fade)
    local px, py = -dy, dx
    local mx, my = missile.x, missile.y
    if missile.ignited then
        local pts = {}
        if missile.trail and #missile.trail >= 1 then
            for ti = 1, #missile.trail do
                pts[ti] = missile.trail[ti]
            end
        end
        pts[#pts + 1] = { x = mx - dx * 4.5, y = my - dy * 4.5 }
        g.setBlendMode("add")
        if #pts >= 2 then
            local segCount = #pts - 1
            for si = 1, segCount do
                local p0, p1 = pts[si], pts[si + 1]
                local frac = si / segCount
                local a = (frac ^ 1.4) * fade
                g.setLineWidth(1.0 + 3.6 * frac)
                g.setColor(0.141, 0.549, 1.0, 0.30 * a)
                g.line(p0.x, p0.y, p1.x, p1.y)
                g.setLineWidth(0.6 + 1.6 * frac)
                g.setColor(0.28, 0.88, 1.0, 0.80 * a)
                g.line(p0.x, p0.y, p1.x, p1.y)
                if frac > 0.55 then
                    local coreFrac = (frac - 0.55) / 0.45
                    g.setLineWidth(0.8 * frac)
                    g.setColor(0.93, 0.98, 1.0, 0.75 * coreFrac * fade)
                    g.line(p0.x, p0.y, p1.x, p1.y)
                end
            end
        end
        local flicker = 0.80 + 0.20 * math.sin((missile.age or 0) * 70 + (missile.id or 0) * 1.7)
        local ig = missile.ignitionAge or 1
        local flare = ig < 0.12 and (1 - ig / 0.12) or 0
        local nx, ny = mx - dx * 4.5, my - dy * 4.5
        local flameLen = (6 + 4 * flicker) * (1 + 0.8 * flare)
        g.setColor(0.22, 0.78, 1.0, 0.36 * fade)
        g.circle("fill", mx, my, 6.2)
        g.setColor(0.40, 0.90, 1.0, 0.55 * fade)
        g.circle("fill", nx, ny, 3.2 + 1.2 * flicker)
        g.setColor(0.85, 0.97, 1.0, 0.85 * fade)
        g.polygon("fill",
            nx + px * 1.6, ny + py * 1.6,
            nx - dx * flameLen, ny - dy * flameLen,
            nx - px * 1.6, ny - py * 1.6)
        if flare > 0 then
            g.setColor(0.60, 0.95, 1.0, 0.55 * flare * fade)
            g.circle("fill", nx, ny, 5 + 9 * flare)
        end
        g.setBlendMode("alpha")
        g.setColor(0.95, 0.99, 1.0, fade)
    else
        g.setColor(0.66, 0.74, 0.84, fade)
    end
    g.polygon("fill",
        mx + dx * 7.5, my + dy * 7.5,
        mx + px * 2.6, my + py * 2.6,
        mx - dx * 4.5, my - dy * 4.5,
        mx - px * 2.6, my - py * 2.6)
end

function Turret.projectileRenderers.space_mine(g, missile, _, _, fade)
    local mx, my = missile.x, missile.y
    local age = missile.age or 0
    local chaining = missile.chainTimer ~= nil
    local armed = age >= (missile.armDelay or 0.25)
    local timeLeft = missile.lifetime and (missile.lifetime - age) or nil
    local expiring = armed and not chaining and timeLeft ~= nil and timeLeft <= 1.0
    local pulse = chaining and (0.85 + 0.15 * math.sin(age * 45.0))
        or (expiring and (0.75 + 0.25 * math.sin(age * 28.0))
        or (armed and (0.65 + 0.35 * math.sin(age * 9.0)) or 0.35))
    local spin = missile.spinAngle or (age * 2.4)
    local r = armed and 5.6 or (4.0 + 1.6 * (age / math.max(0.01, missile.armDelay or 0.25)))

    g.setBlendMode("add")
    g.setColor(mineColors.glow[1], mineColors.glow[2], mineColors.glow[3], (chaining and 0.55 or (expiring and 0.42 or (armed and 0.28 or 0.16))) * pulse * fade)
    g.circle("fill", mx, my, r * 2.2)
    if armed then
        local trigR = 14 + 4 * math.sin(age * 6.0)
        g.setLineWidth(1.0)
        g.setColor(mineColors.ring[1], mineColors.ring[2], mineColors.ring[3], 0.28 * pulse * fade)
        g.circle("line", mx, my, trigR)
    end
    g.setBlendMode("alpha")

    -- Rotating 6-prong mine silhouette
    g.setLineWidth(1.3)
    g.setColor(mineColors.ring[1], mineColors.ring[2], mineColors.ring[3], 0.90 * fade)
    for k = 0, 5 do
        local a = spin + k * (tau / 6)
        local c, s = math.cos(a), math.sin(a)
        g.line(mx + c * (r * 0.55), my + s * (r * 0.55), mx + c * (r * 1.45), my + s * (r * 1.45))
    end
    g.setColor(0.18, 0.12, 0.10, 0.95 * fade)
    g.circle("fill", mx, my, r * 0.72)
    if chaining then
        g.setColor(1, 0.98, 0.92, pulse * fade)
        g.circle("fill", mx, my, r * 0.52)
    else
        g.setColor(mineColors.core[1], mineColors.core[2], mineColors.core[3], pulse * fade)
        g.circle("fill", mx, my, r * 0.38)
    end
end

function Turret.projectileRenderers.tesla_bolt(g, missile, dx, dy, fade)
    local px, py = -dy, dx
    local len = 18
    g.setBlendMode("add")
    g.setColor(0.28, 0.85, 1.0, 0.35 * fade)
    g.setLineWidth(6)
    g.line(missile.x - dx * len, missile.y - dy * len, missile.x + dx * 6, missile.y + dy * 6)
    g.setColor(0.86, 0.98, 1.0, 0.98 * fade)
    g.setLineWidth(2.2)
    g.line(missile.x - dx * len, missile.y - dy * len,
        missile.x - dx * (len * 0.4) + px * 3.5, missile.y - dy * (len * 0.4) + py * 3.5,
        missile.x + dx * 6, missile.y + dy * 6)
    g.setBlendMode("alpha")
end

function Turret.projectileRenderers.stasis_orb(g, missile, dx, dy, fade)
    local t = missile.age or 0
    local pulse = 0.82 + 0.18 * math.sin(t * 14)
    g.setBlendMode("add")
    g.setColor(0.54, 0.34, 1.0, 0.28 * pulse * fade)
    g.circle("fill", missile.x, missile.y, 16)
    g.setColor(0.76, 0.62, 1.0, 0.85 * fade)
    g.setLineWidth(2)
    g.circle("line", missile.x, missile.y, 9.5 * pulse)
    g.setColor(0.95, 0.92, 1.0, 0.96 * fade)
    g.circle("fill", missile.x, missile.y, 4.2)
    g.setBlendMode("alpha")
end

function Turret.projectileRenderers.emp_orb(g, missile, dx, dy, fade)
    local mx, my = missile.x, missile.y
    local age = missile.age or 0
    local pulse = 0.85 + 0.15 * math.sin(age * 16.0)

    g.setBlendMode("add")
    g.setColor(empColors.glow[1], empColors.glow[2], empColors.glow[3], 0.34 * fade)
    g.circle("fill", mx, my, 15.0 * pulse)
    g.setColor(empColors.ring[1], empColors.ring[2], empColors.ring[3], 0.75 * fade)
    g.setLineWidth(1.8)
    g.circle("line", mx, my, 9.5 * pulse)
    g.line(mx - dx * 16, my - dy * 16, mx, my)
    g.setBlendMode("alpha")
    g.setColor(empColors.core[1], empColors.core[2], empColors.core[3], fade)
    g.circle("fill", mx, my, 4.6)
end

Turret.beamRenderers = {}

local plasmaRibbonMesh = nil
local plasmaRibbonVerts = nil
local PLASMA_RIBBON_SEGS = 20
local PLASMA_RIBBON_BANDS = {
    { frac = -1.00, mult = 0.00 },
    { frac = -0.45, mult = 0.36 },
    { frac =  0.00, mult = 1.00 },
    { frac =  0.45, mult = 0.36 },
    { frac =  1.00, mult = 0.00 },
}

local function drawPlasmaElectricRibbon(g, sx, sy, ex, ey, halfW, r, gr, b, alpha, phase, waveAmp)
    if not (g and g.newMesh) then return false end
    local dx, dy = ex - sx, ey - sy
    local len = math.sqrt(dx * dx + dy * dy)
    if len <= 1e-3 then return true end
    local nx, ny = -dy / len, dx / len
    local bandCount = #PLASMA_RIBBON_BANDS
    local vertCount = PLASMA_RIBBON_SEGS * (bandCount - 1) * 6
    if not plasmaRibbonMesh then
        plasmaRibbonVerts = {}
        for i = 1, vertCount do
            plasmaRibbonVerts[i] = { 0, 0, 0, 0, 1, 1, 1, 0 }
        end
        local ok, m = pcall(g.newMesh, vertCount, "triangles", "stream")
        if ok then plasmaRibbonMesh = m end
    end
    if not plasmaRibbonMesh or not plasmaRibbonVerts then return false end

    local cx, cy, ca, cw = {}, {}, {}, {}
    for i = 0, PLASMA_RIBBON_SEGS do
        local u = i / PLASMA_RIBBON_SEGS
        -- Smooth nozzle entry and smooth long tip fade-out (no abrupt cutoff)
        local startFade = math.min(1, u / 0.07)
        local tipT = math.max(0, math.min(1, (u - 0.56) / 0.44))
        local tipFade = 1 - tipT * tipT * (3 - 2 * tipT)
        local env = math.sin(u * math.pi)
        local wave = (math.sin(u * 15.0 - phase) * 0.62 + math.sin(u * 29.0 + phase * 1.45) * 0.38) * waveAmp * env
        cx[i + 1] = sx + dx * u + nx * wave
        cy[i + 1] = sy + dy * u + ny * wave
        ca[i + 1] = alpha * startFade * tipFade
        cw[i + 1] = halfW * (0.28 + 0.72 * tipFade)
    end

    local idx = 0
    local function pushV(vx, vy, va)
        idx = idx + 1
        local v = plasmaRibbonVerts[idx]
        v[1], v[2] = vx, vy
        v[5], v[6], v[7], v[8] = r, gr, b, math.min(1, va)
    end

    for i = 1, PLASMA_RIBBON_SEGS do
        local x0, y0, a0, w0 = cx[i], cy[i], ca[i], cw[i]
        local x1, y1, a1, w1 = cx[i + 1], cy[i + 1], ca[i + 1], cw[i + 1]
        for bi = 1, bandCount - 1 do
            local b0 = PLASMA_RIBBON_BANDS[bi]
            local b1 = PLASMA_RIBBON_BANDS[bi + 1]
            local o00, o01 = b0.frac * w0, b1.frac * w0
            local o10, o11 = b0.frac * w1, b1.frac * w1
            pushV(x0 + nx * o00, y0 + ny * o00, a0 * b0.mult)
            pushV(x1 + nx * o10, y1 + ny * o10, a1 * b0.mult)
            pushV(x1 + nx * o11, y1 + ny * o11, a1 * b1.mult)
            pushV(x0 + nx * o00, y0 + ny * o00, a0 * b0.mult)
            pushV(x1 + nx * o11, y1 + ny * o11, a1 * b1.mult)
            pushV(x0 + nx * o01, y0 + ny * o01, a0 * b1.mult)
        end
    end

    plasmaRibbonMesh:setVertices(plasmaRibbonVerts, 1, idx)
    plasmaRibbonMesh:setDrawRange(1, idx)
    g.setColor(1, 1, 1, 1)
    g.draw(plasmaRibbonMesh)
    return true
end

function Turret.beamRenderers.plasma_beam(g, beam, x, y)
    local a = math.max(0, 1 - (beam.age or 0) / math.max(0.01, beamLifetime))
    local dx, dy = x - beam.x, y - beam.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len <= 1e-3 then return end
    local seed = (beam.dx or 0) * 19.3 + (beam.dy or 0) * 11.7
    local phase = (beam.age or 0) * 58 + seed
    g.setBlendMode("add")
    if drawPlasmaElectricRibbon(g, beam.x, beam.y, x, y, 7.2 * a + 1.8, 0.94, 0.24, 0.78, 0.34 * a, phase, 4.6) then
        drawPlasmaElectricRibbon(g, beam.x, beam.y, x, y, 3.2 * a + 0.9, 1.00, 0.56, 0.92, 0.72 * a, phase * 1.18 + 1.1, 3.8)
        drawPlasmaElectricRibbon(g, beam.x, beam.y, x, y, 1.35, 1.00, 0.94, 1.00, 0.96 * a, phase, 3.2)
    else
        g.setLineWidth(3.0 * a + 0.8)
        g.setColor(1.0, 0.45, 0.88, 0.65 * a)
        g.line(beam.x, beam.y, x, y)
    end
    g.setBlendMode("alpha")
end

function Turret.beamRenderers.tesla_beam(g, beam, x, y)
    local a = math.max(0, 1 - (beam.age or 0) / math.max(0.01, beamLifetime))
    local dx, dy = x - beam.x, y - beam.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len <= 1e-3 then return end
    local nx, ny = -dy / len, dx / len
    local segs = math.max(6, math.min(20, math.floor(len / 28)))
    local phase = (beam.age or 0) * 65 + (beam.x or 0) * 0.07
    local pts = {}
    for i = 0, segs do
        local u = i / segs
        local px = beam.x + dx * u
        local py = beam.y + dy * u
        if i > 0 and i < segs then
            local env = math.sin(u * math.pi)
            local jitter = (math.sin(u * 19.0 + phase) * 0.6 + math.sin(u * 37.0 - phase * 1.4) * 0.4) * 11 * env
            px = px + nx * jitter
            py = py + ny * jitter
        end
        pts[#pts + 1] = px
        pts[#pts + 1] = py
    end
    g.setBlendMode("add")
    g.setLineWidth(9.5 * a + 2.0)
    g.setColor(0.20, 0.72, 1.0, 0.24 * a)
    g.line(pts)
    g.setLineWidth(4.2 * a + 1.0)
    g.setColor(0.45, 0.90, 1.0, 0.62 * a)
    g.line(pts)
    g.setLineWidth(1.8)
    g.setColor(0.92, 0.99, 1.0, 0.98 * a)
    g.line(pts)
    g.setBlendMode("alpha")
end

function Turret.beamRenderers.snap_beam(g, beam, x, y)
    -- VP3A: 3-Tier Snap-Taper Beam + Traveling Surges + Plasma Flecks + Centered Core Flash + 4-Point Impact Starburst
    local alpha = math.max(0, 1 - beam.age / beamLifetime)
    local taper = 0.28 + 0.72 * (alpha ^ 0.75)
    local phase = beam.phase or beam.age or 0
    local shimmer = 0.90 + 0.10 * math.sin(phase * 76) * math.cos(phase * 41)
    local segDx, segDy = x - beam.x, y - beam.y
    local len = math.sqrt(segDx * segDx + segDy * segDy)

    g.setBlendMode("add")
    g.setColor(0.141, 0.549, 1.0, 0.30 * alpha)
    g.setLineWidth(14.5 * taper * shimmer)
    g.line(beam.x, beam.y, x, y)
    g.setColor(0.220, 0.863, 1.0, 0.78 * alpha)
    g.setLineWidth(6.4 * taper * shimmer)
    g.line(beam.x, beam.y, x, y)
    g.setColor(1.0, 1.0, 1.0, 0.98 * alpha)
    g.setLineWidth(2.4 * taper * (0.94 + 0.06 * shimmer))
    g.line(beam.x, beam.y, x, y)

    if len > 8 then
        local udx, udy = segDx / len, segDy / len
        local px, py = -udy, udx

        -- Traveling energy surges along the core
        local spacing = 125
        local travel = (phase * 920) % spacing
        for d = travel, len - 8, spacing do
            if d >= 10 then
                local edgeFade = math.min(1, d / 28) * math.min(1, (len - d) / 28)
                local cx, cy = beam.x + udx * d, beam.y + udy * d
                local hl = 22 * taper
                local hw = 3.2 * taper * shimmer
                local hlO, hwO = hl * 1.35, hw * 1.55
                g.setColor(0.220, 0.863, 1.0, 0.42 * alpha * edgeFade)
                g.polygon("fill",
                    cx + udx * hlO, cy + udy * hlO,
                    cx + px * hwO, cy + py * hwO,
                    cx - udx * hlO, cy - udy * hlO,
                    cx - px * hwO, cy - py * hwO)
                local hwI = hw * 0.65
                g.setColor(1.0, 1.0, 1.0, 0.88 * alpha * edgeFade)
                g.polygon("fill",
                    cx + udx * hl, cy + udy * hl,
                    cx + px * hwI, cy + py * hwI,
                    cx - udx * hl, cy - udy * hl,
                    cx - px * hwI, cy - py * hwI)
            end
        end

        -- Crackling plasma flecks shimmering along the beam sheath
        local fleckSpacing = 52
        local fleckStart = ((phase * 420) % fleckSpacing) + 18
        local fleckIdx = 0
        for d = fleckStart, len - 12, fleckSpacing do
            fleckIdx = fleckIdx + 1
            if fleckIdx > 18 then break end
            local h = emberHash(fleckIdx * 7 + math.floor(phase * 30))
            local side = (fleckIdx % 2 == 0) and 1 or -1
            local lat = side * (3.5 + 4.5 * h) * (0.6 + 0.4 * taper)
            local fx = beam.x + udx * d + px * lat
            local fy = beam.y + udy * d + py * lat
            local edgeFade = math.min(1, d / 24) * math.min(1, (len - d) / 24)
            local r = (1.0 + 0.9 * h) * (0.65 + 0.35 * alpha)
            g.setColor(0.220, 0.863, 1.0, 0.35 * alpha * edgeFade)
            g.circle("fill", fx, fy, r * 2.1)
            g.setColor(0.93, 0.98, 1.0, 0.88 * alpha * edgeFade)
            g.circle("fill", fx, fy, r)
        end
    end

    -- Centered emitter bloom + muzzle ring + cross flare
    g.setColor(0.141, 0.549, 1.0, 0.22 * alpha)
    g.circle("fill", beam.x, beam.y, (13.0 + 3.0 * shimmer) * alpha)
    local muzzleR = 5.5 + (1 - alpha) * 9.0
    g.setLineWidth(math.max(0.7, 1.8 * alpha))
    g.setColor(0.220, 0.863, 1.0, 0.85 * alpha)
    g.circle("line", beam.x, beam.y, muzzleR)
    local flareL = (11.5 + 2.5 * shimmer) * alpha
    local flareW = math.max(0.7, 2.0 * alpha)
    g.setColor(0.85, 0.98, 1.0, 0.82 * alpha)
    g.polygon("fill",
        beam.x - flareL, beam.y,
        beam.x, beam.y - flareW,
        beam.x + flareL, beam.y,
        beam.x, beam.y + flareW)
    g.polygon("fill",
        beam.x, beam.y - flareL,
        beam.x + flareW, beam.y,
        beam.x, beam.y + flareL,
        beam.x - flareW, beam.y)
    g.setColor(1.0, 1.0, 1.0, 0.95 * alpha)
    g.circle("fill", beam.x, beam.y, 4.2 * alpha)

    -- 4-point starburst impact flare when hitting an enemy
    if beam.hitX then
        g.setColor(0.220, 0.863, 1.0, 0.24 * alpha)
        g.circle("fill", x, y, 16.0 * alpha)
        local rLong = 24.0 * (0.40 + 0.60 * alpha)
        local rShort = math.max(0.8, 2.8 * alpha)
        local dLong = rLong * 0.7071
        local dShort = rShort * 0.7071
        local function drawStar(scale, r, green, b, a)
            local rl, rs = rLong * scale, rShort * scale
            local dl, ds = dLong * scale, dShort * scale
            g.setColor(r, green, b, a)
            -- 45-degree rotated crossed convex diamonds
            g.polygon("fill",
                x + dl, y + dl,
                x + ds, y - ds,
                x - dl, y - dl,
                x - ds, y + ds)
            g.polygon("fill",
                x + dl, y - dl,
                x + ds, y + ds,
                x - dl, y + dl,
                x - ds, y - ds)
        end
        drawStar(1.25, 0.220, 0.863, 1.0, 0.55 * alpha)
        drawStar(1.00, 0.93, 0.98, 1.0, 0.95 * alpha)
        g.setColor(1.0, 1.0, 1.0, alpha)
        g.circle("fill", x, y, 4.2 * alpha)
    end
    g.setBlendMode("alpha")
end

Turret.impactRenderers = {}

function Turret.impactRenderers.salvo_spark(g, explosion, radius, maxR, ease, alpha, glow, ring, core)
    local ringAlpha = alpha ^ 1.15
    local sparkAlpha = math.max(0, alpha ^ 1.35)
    g.setColor(glow[1], glow[2], glow[3], 0.16 * ringAlpha)
    g.circle("fill", explosion.x, explosion.y, radius * 0.92)
    g.setColor(ring[1], ring[2], ring[3], 0.92 * ringAlpha)
    g.setLineWidth(2.4 * ringAlpha + 0.5)
    g.circle("line", explosion.x, explosion.y, radius)
    g.setColor(core[1], core[2], core[3], 0.76 * ringAlpha)
    g.setLineWidth(1.4 * ringAlpha + 0.3)
    g.circle("line", explosion.x, explosion.y, radius * 0.62)

    local rLong = maxR * (0.45 + 0.70 * ease) * (0.35 + 0.65 * sparkAlpha)
    local rShort = math.max(0.7, maxR * 0.10 * sparkAlpha)
    local rLongOuter, rShortOuter = rLong * 1.22, rShort * 1.22
    g.push()
    g.translate(explosion.x, explosion.y)
    g.rotate(explosion.sparkAngle or 0)
    g.setColor(ring[1], ring[2], ring[3], 0.50 * sparkAlpha)
    g.polygon("fill", -rLongOuter, 0, 0, -rShortOuter, rLongOuter, 0, 0, rShortOuter)
    g.polygon("fill", 0, -rLongOuter, rShortOuter, 0, 0, rLongOuter, -rShortOuter, 0)
    g.setColor(core[1], core[2], core[3], 0.96 * sparkAlpha)
    g.polygon("fill", -rLong, 0, 0, -rShort, rLong, 0, 0, rShort)
    g.polygon("fill", 0, -rLong, rShort, 0, 0, rLong, -rShort, 0)
    g.setColor(1, 1, 1, 0.98 * sparkAlpha)
    g.circle("fill", 0, 0, math.max(1.5, maxR * 0.22 * sparkAlpha))
    g.pop()
end

function Turret.impactRenderers.scatter_ring(g, explosion, radius, maxR, ease, alpha, glow, ring, core)
    g.setColor(glow[1], glow[2], glow[3], alpha * 0.20)
    g.circle("fill", explosion.x, explosion.y, radius * 0.85)
    g.setColor(ring[1], ring[2], ring[3], alpha * 0.90)
    g.setLineWidth(2.0 * alpha + 0.5)
    g.circle("line", explosion.x, explosion.y, radius)
    g.setColor(core[1], core[2], core[3], alpha * 0.58)
    g.setLineWidth(1.0 * alpha + 0.3)
    g.circle("line", explosion.x, explosion.y, radius * 0.58)
    g.setColor(core[1], core[2], core[3], alpha * 0.92)
    g.circle("fill", explosion.x, explosion.y, 6.5 * alpha)
end

Turret.impactRenderers.beam_impact = Turret.impactRenderers.scatter_ring

Turret.impactRenderers.rail_pierce = Turret.impactRenderers.scatter_ring
Turret.impactRenderers.plasma_burst = Turret.impactRenderers.scatter_ring
Turret.impactRenderers.mine_blast = Turret.impactRenderers.salvo_spark

function Turret.impactRenderers.emp_nova(g, explosion, radius, maxR, ease, alpha, glow, ring, core)
    local fade = alpha ^ 1.1
    g.setColor(glow[1], glow[2], glow[3], 0.14 * fade)
    g.circle("fill", explosion.x, explosion.y, radius)
    g.setLineWidth(3.2 * fade + 0.6)
    g.setColor(ring[1], ring[2], ring[3], 0.90 * fade)
    g.circle("line", explosion.x, explosion.y, radius)
    g.setLineWidth(1.6 * fade + 0.4)
    g.setColor(core[1], core[2], core[3], 0.65 * fade)
    g.circle("line", explosion.x, explosion.y, radius * 0.72)
    -- Electric arc spokes around perimeter
    local arcCount = 8
    g.setLineWidth(1.4 * fade + 0.3)
    for k = 0, arcCount - 1 do
        local a0 = k * (tau / arcCount) + ease * 2.4
        local a1 = a0 + 0.24
        local rIn = radius * 0.82
        local rOut = radius * 0.98
        g.setColor(core[1], core[2], core[3], 0.80 * fade)
        g.line(
            explosion.x + math.cos(a0) * rIn, explosion.y + math.sin(a0) * rIn,
            explosion.x + math.cos(a1) * rOut, explosion.y + math.sin(a1) * rOut
        )
    end
end

function Turret:drawEffects(camera, width, height)
    local g = love.graphics
    g.push("all")
    if self.slowFields and #self.slowFields > 0 then
        g.setBlendMode("add")
        for _, sf in ipairs(self.slowFields) do
            local t = sf.age or 0
            local life = math.max(0.01, sf.duration or 5.0)
            local rem = math.max(0, 1 - t / life)
            local fadeIn = math.min(1, t / 0.25)
            local fadeOut = math.min(1, rem / 0.25)
            local alpha = fadeIn * fadeOut
            local baseR = sf.radius or 260
            -- Subtle interior stasis haze
            g.setColor(0.36, 0.26, 0.94, 0.09 * alpha)
            g.circle("fill", sf.x, sf.y, baseR * 0.96)
            -- Fever-gauge-inspired rippling electric wave perimeter (seamless closed harmonics)
            local segs = 72
            local pts1, pts2 = {}, {}
            local surgeAngle = (t * 2.1) % tau
            for i = 0, segs do
                local theta = (i / segs) * tau
                local c, s = math.cos(theta), math.sin(theta)
                local dSurge = (theta - surgeAngle + math.pi) % tau - math.pi
                local crest = math.exp(-(dSurge * 2.4) ^ 2) * 5.2
                local wave1 = math.sin(theta * 7 - t * 5.4) * 5.2
                    + math.sin(theta * 13 + t * 8.6) * 2.6
                    + math.sin(theta * 21 - t * 12.8) * 1.2
                local r1 = baseR + wave1 + crest
                pts1[#pts1 + 1] = sf.x + c * r1
                pts1[#pts1 + 1] = sf.y + s * r1
                local wave2 = math.sin(theta * 9 + t * 6.8 + 1.3) * 4.4
                    + math.sin(theta * 17 - t * 10.2) * 2.2
                local r2 = baseR + wave2 - crest * 0.55
                pts2[#pts2 + 1] = sf.x + c * r2
                pts2[#pts2 + 1] = sf.y + s * r2
            end
            -- Wide soft Gaussian-like outer electric plume
            g.setLineWidth(14.0)
            g.setColor(0.34, 0.56, 1.0, 0.13 * alpha)
            g.line(pts1)
            -- Mid luminous violet-cyan bloom
            g.setLineWidth(6.5)
            g.setColor(0.56, 0.58, 1.0, 0.34 * alpha)
            g.line(pts1)
            -- Counter-flowing secondary electric filament
            g.setLineWidth(2.6)
            g.setColor(0.46, 0.86, 1.0, 0.55 * alpha)
            g.line(pts2)
            -- Crisp rippling electric core
            g.setLineWidth(1.7)
            g.setColor(0.90, 0.96, 1.0, 0.86 * alpha)
            g.line(pts1)
        end
        g.setBlendMode("alpha")
    end
    if self.chainArcs and #self.chainArcs > 0 then
        g.setBlendMode("add")
        for _, arc in ipairs(self.chainArcs) do
            local a = math.max(0, 1 - (arc.age or 0) / math.max(0.01, arc.lifetime or 0.22))
            local mx = (arc.x1 + arc.x2) * 0.5
            local my = (arc.y1 + arc.y2) * 0.5
            local dx, dy = arc.x2 - arc.x1, arc.y2 - arc.y1
            local len = math.sqrt(dx * dx + dy * dy)
            local ox, oy = 0, 0
            if len > 1e-3 then
                local jitter = math.sin((arc.age or 0) * 90 + arc.x1) * math.min(14, len * 0.14)
                ox, oy = (-dy / len) * jitter, (dx / len) * jitter
            end
            g.setLineWidth(5.5)
            g.setColor(0.24, 0.80, 1.0, 0.35 * a)
            g.line(arc.x1, arc.y1, mx + ox, my + oy, arc.x2, arc.y2)
            g.setLineWidth(2.0)
            g.setColor(0.88, 0.99, 1.0, 0.96 * a)
            g.line(arc.x1, arc.y1, mx + ox, my + oy, arc.x2, arc.y2)
        end
        g.setBlendMode("alpha")
    end
    if self.dustParticles and #self.dustParticles > 0 then
        g.setBlendMode("alpha")
        for _, p in ipairs(self.dustParticles) do
            local frac = math.max(0, math.min(1, p.age / p.lifetime))
            local a = ((1 - frac) ^ 1.3) * (p.alpha or 0.3)
            local r = p.size * (1 + (p.grow or 1) * frac)
            g.setColor(p.r, p.g, p.b, a * 0.35)
            g.circle("fill", p.x, p.y, r * 1.8)
            g.setColor(p.r, p.g, p.b, a)
            g.circle("fill", p.x, p.y, r)
        end
    end
    if self.salvoEmbers and #self.salvoEmbers > 0 then
        g.setBlendMode("add")
        for _, e in ipairs(self.salvoEmbers) do
            local p = math.max(0, math.min(1, e.age / e.lifetime))
            local a = (1 - p) ^ 1.5
            local r = e.size * (1 - 0.35 * p)
            g.setColor(e.r, e.g, e.b, 0.32 * a)
            g.circle("fill", e.x, e.y, r * 2.1)
            g.setColor(e.r, e.g, e.b, 0.95 * a)
            g.circle("fill", e.x, e.y, r)
        end
        g.setBlendMode("alpha")
    end
    if self.beamParticles and #self.beamParticles > 0 then
        g.setBlendMode("add")
        for _, p in ipairs(self.beamParticles) do
            local frac = math.max(0, math.min(1, p.age / p.lifetime))
            local a = (1 - frac) ^ 1.45
            local twinkle = 0.78 + 0.22 * math.sin(p.age * 38 + (p.seed or 0) * tau)
            if (p.streak or 0) > 0 then
                local spd = math.sqrt((p.vx or 0) ^ 2 + (p.vy or 0) ^ 2)
                local ux, uy
                if spd > 1e-3 then
                    ux, uy = p.vx / spd, p.vy / spd
                else
                    ux, uy = p.dx or 1, p.dy or 0
                end
                local px, py = -uy, ux
                local hl = p.streak * (0.45 + 0.55 * (1 - frac))
                local hw = p.size * (1 - 0.35 * frac)
                local hlO, hwO = hl * 1.45, hw * 2.0
                g.setColor(p.r, p.g, p.b, 0.30 * a * twinkle)
                g.polygon("fill",
                    p.x + ux * hlO, p.y + uy * hlO,
                    p.x + px * hwO, p.y + py * hwO,
                    p.x - ux * hlO, p.y - uy * hlO,
                    p.x - px * hwO, p.y - py * hwO)
                g.setColor(p.r, p.g, p.b, 0.95 * a * twinkle)
                g.polygon("fill",
                    p.x + ux * hl, p.y + uy * hl,
                    p.x + px * hw, p.y + py * hw,
                    p.x - ux * hl, p.y - uy * hl,
                    p.x - px * hw, p.y - py * hw)
            else
                local r = p.size * (1 - 0.30 * frac)
                g.setColor(p.r, p.g, p.b, 0.28 * a * twinkle)
                g.circle("fill", p.x, p.y, r * 2.2)
                g.setColor(p.r, p.g, p.b, 0.95 * a * twinkle)
                g.circle("fill", p.x, p.y, r)
            end
        end
        g.setBlendMode("alpha")
    end
    for _, missile in ipairs(self.missiles) do
        local fade = 1
        if missile.fading and missile.fadeEndAge then
            local span = math.max(1e-4, missile.fadeEndAge - (missile.fadeStartAge or 0))
            fade = math.max(0, math.min(1, (missile.fadeEndAge - missile.age) / span))
        end
        local speed = missile.speed > 0 and missile.speed or 1
        local dx, dy = missile.vx / speed, missile.vy / speed
        if missile.facingAngle then
            dx, dy = math.sin(missile.facingAngle), -math.cos(missile.facingAngle)
        end
        local style = missile.style or (missile.targetScreenX and "salvo_lance" or "twin_dart")
        local renderer = Turret.projectileRenderers[style] or Turret.projectileRenderers.twin_dart
        renderer(g, missile, dx, dy, fade)
    end
    local beamList = (self.beams and #self.beams > 0) and self.beams or (self.beam and { self.beam } or {})
    for _, beam in ipairs(beamList) do
        local x, y = beam.hitX, beam.hitY
        if not x then
            -- Recalculate the endpoint as the viewport pans, zooms or resizes.
            local _, exit = camera:clipRay(beam.x, beam.y, beam.dx, beam.dy, width, height)
            if exit then x, y = beam.x + beam.dx * exit, beam.y + beam.dy * exit end
        end
        if x then
            local renderer = Turret.beamRenderers[beam.style or "snap_beam"] or Turret.beamRenderers.snap_beam
            renderer(g, beam, x, y)
        end
    end
    for _, explosion in ipairs(self.explosions) do
        local progress = math.max(0, math.min(1, explosion.age / explosion.lifetime))
        local ease = 1 - (1 - progress) * (1 - progress)
        local maxR = explosion.radius or 41
        local radius = 6 + ease * (maxR - 6)
        local alpha = 1 - progress
        local colors = explosion.colors or explosionColors
        local glow, ring, core = colors.glow, colors.ring, colors.core
        local style = explosion.style or (explosion.isSalvo and "salvo_spark" or "scatter_ring")
        local renderer = Turret.impactRenderers[style] or Turret.impactRenderers.scatter_ring
        g.setBlendMode("add")
        renderer(g, explosion, radius, maxR, ease, alpha, glow, ring, core)
        g.setBlendMode("alpha")
    end
    g.pop()
end

local function blendWhite(r, g, b, amount)
    return r + (1 - r) * amount, g + (1 - g) * amount, b + (1 - b) * amount
end

local function blendColor(r1, g1, b1, r2, g2, b2, amount)
    return r1 + (r2 - r1) * amount, g1 + (g2 - g1) * amount, b1 + (b2 - b1) * amount
end

local function addQuad(verts, v1, v2, v3, v4)
    verts[#verts + 1] = v1
    verts[#verts + 1] = v2
    verts[#verts + 1] = v3
    verts[#verts + 1] = v1
    verts[#verts + 1] = v3
    verts[#verts + 1] = v4
end

local function buildFeatheredAimMesh(coreHalfFrac, taper, fadePower, segments)
    if not (love and love.graphics and love.graphics.newMesh) then return nil end
    local verts = {}
    for i = 0, segments - 1 do
        local t0 = i / segments
        local t1 = (i + 1) / segments
        local y0, y1 = -t0, -t1
        local w0 = 1 - taper * t0
        local w1 = 1 - taper * t1
        local a0 = (1 - t0) ^ fadePower
        local a1 = (1 - t1) ^ fadePower

        if coreHalfFrac <= 0 then
            local l0 = { -w0, y0, 0, t0, 1, 1, 1, 0 }
            local c0 = { 0, y0, 0.5, t0, 1, 1, 1, a0 }
            local r0 = { w0, y0, 1, t0, 1, 1, 1, 0 }
            local l1 = { -w1, y1, 0, t1, 1, 1, 1, 0 }
            local c1 = { 0, y1, 0.5, t1, 1, 1, 1, a1 }
            local r1 = { w1, y1, 1, t1, 1, 1, 1, 0 }
            addQuad(verts, l0, c0, c1, l1)
            addQuad(verts, c0, r0, r1, c1)
        else
            local cw0, cw1 = w0 * coreHalfFrac, w1 * coreHalfFrac
            local ol0 = { -w0, y0, 0, t0, 1, 1, 1, 0 }
            local il0 = { -cw0, y0, 0.35, t0, 1, 1, 1, a0 }
            local ir0 = { cw0, y0, 0.65, t0, 1, 1, 1, a0 }
            local or0 = { w0, y0, 1, t0, 1, 1, 1, 0 }
            local ol1 = { -w1, y1, 0, t1, 1, 1, 1, 0 }
            local il1 = { -cw1, y1, 0.35, t1, 1, 1, 1, a1 }
            local ir1 = { cw1, y1, 0.65, t1, 1, 1, 1, a1 }
            local or1 = { w1, y1, 1, t1, 1, 1, 1, 0 }
            addQuad(verts, ol0, il0, il1, ol1)
            addQuad(verts, il0, ir0, ir1, il1)
            addQuad(verts, ir0, or0, or1, ir1)
        end
    end
    local ok, mesh = pcall(love.graphics.newMesh, verts, "triangles", "static")
    if ok then return mesh end
    return nil
end

local function getAimMeshes()
    if not aimMeshesTried then
        aimMeshesTried = true
        aimGlowMesh = buildFeatheredAimMesh(0, 0.35, 1.45, 16)
        aimCoreMesh = buildFeatheredAimMesh(0.45, 0.45, 1.35, 16)
    end
    return aimGlowMesh, aimCoreMesh
end

function Turret:aimLineLength(screenWidth)
    local refWidth = screenWidth or Arena.width or 1280
    return refWidth * (self.aimLineWidthRatio or Turret.aimLineWidthRatio)
end

function Turret:drawMount(ship, time, screenWidth)
    local g = love.graphics
    local alpha, flash = 1, 0
    if ship and ship.invulnBlinkAlpha then
        alpha, flash = ship:invulnBlinkAlpha()
    end
    local pulse = 0.90 + math.sin((time or 0) * 6.5) * 0.10
    local fullAimLength = self:aimLineLength(screenWidth)
    -- [DISABLED] Legacy aim-line cooldown shrink effect (replaced by HUD outer semicircle gauge)
    -- local isCooldown = self.cooldownIndicatorActive
    --     and (self.cooldownIndicatorDuration or 0) > 0
    --     and (self.cooldownIndicatorRemaining or 0) > 0
    -- local aimLength = isCooldown and (fullAimLength * self:cooldownProgress()) or fullAimLength
    local aimLength = fullAimLength
    local glowMesh, coreMesh = getAimMeshes()
    local redMix = self:fireFailRedMix(time)

    g.push("all")
    g.translate(ship.x, ship.y)
    g.rotate(self.angle)

    local outerR, outerG, outerB = blendWhite(0.18, 0.78, 1.0, flash * 0.6)
    local innerR, innerG, innerB = blendWhite(0.45, 0.92, 1.0, flash * 0.7)
    local coreR, coreG, coreB = blendWhite(0.78, 0.97, 1.0, flash * 0.85)
    if redMix > 0 then
        outerR, outerG, outerB = blendColor(outerR, outerG, outerB, 0.95, 0.10, 0.14, redMix)
        innerR, innerG, innerB = blendColor(innerR, innerG, innerB, 1.00, 0.28, 0.26, redMix)
        coreR, coreG, coreB = blendColor(coreR, coreG, coreB, 1.00, 0.78, 0.74, redMix)
    end
    local widthBoost = 1 + 0.25 * redMix
    local alphaBoost = 1 + 0.30 * redMix

    if aimLength > 0.5 then
        if glowMesh and coreMesh then
            -- Soft layered additive glow ribbons fading smoothly to transparent toward the end.
            g.setBlendMode("add")
            g.setColor(outerR, outerG, outerB, 0.20 * pulse * alpha * alphaBoost)
            g.draw(glowMesh, 0, 0, 0, 7.5 * widthBoost, aimLength)

            g.setColor(innerR, innerG, innerB, 0.30 * pulse * alpha * alphaBoost)
            g.draw(glowMesh, 0, 0, 0, 3.0 * widthBoost, aimLength)

            -- Semi-transparent core aiming line extending from the ship center.
            g.setBlendMode("alpha")
            g.setColor(coreR, coreG, coreB, 0.50 * alpha * alphaBoost)
            g.draw(coreMesh, 0, 0, 0, 1.35 * widthBoost, aimLength)
        else
            local segments = 16
            for i = 0, segments - 1 do
                local t0 = i / segments
                local t1 = (i + 1) / segments
                local fade = (1 - (t0 + t1) * 0.5) ^ 1.4
                local y0, y1 = -aimLength * t0, -aimLength * t1
                g.setLineWidth(6.5 * widthBoost)
                g.setColor(outerR, outerG, outerB, 0.14 * fade * pulse * alpha * alphaBoost)
                g.line(0, y0, 0, y1)
                g.setLineWidth(3.0 * widthBoost)
                g.setColor(innerR, innerG, innerB, 0.24 * fade * pulse * alpha * alphaBoost)
                g.line(0, y0, 0, y1)
                g.setLineWidth(1.4 * widthBoost)
                g.setColor(coreR, coreG, coreB, 0.50 * fade * alpha * alphaBoost)
                g.line(0, y0, 0, y1)
            end
        end
    end

    local chargeRatio = math.max(0, math.min(1, self.activeChargeRatio or 0))
    if chargeRatio > 0.01 then
        g.setBlendMode("add")
        local glowR = 11 + 8 * chargeRatio
        g.setColor(0.28, 0.88, 1.0, (0.20 + 0.32 * chargeRatio) * alpha)
        g.circle("fill", 0, -6, glowR * 0.65)
        g.setLineWidth(2.4)
        g.setColor(0.56, 0.96, 1.0, 0.88 * alpha)
        local arcSpan = math.pi * 1.15 * chargeRatio
        g.arc("line", "open", 0, 0, 17, -math.pi * 0.5 - arcSpan * 0.5, -math.pi * 0.5 + arcSpan * 0.5)
        if chargeRatio >= 0.98 then
            g.setColor(1.0, 1.0, 1.0, (0.75 + 0.25 * math.sin((time or 0) * 18)) * alpha)
            g.circle("fill", 0, -14, 3.2)
        end
        g.setBlendMode("alpha")
    end

    g.pop()
end

function Turret:drawCooldownLabel(ship, camera, width, height, font, time)
    -- [DISABLED] Legacy aim-line cooldown text label (replaced by HUD outer semicircle gauge)
    --[[
    if not self.cooldownIndicatorActive or (self.cooldownIndicatorRemaining or 0) <= 0 then
        return
    end
    if not ship or (ship.isDestroyed and ship:isDestroyed()) then
        return
    end
    local g = love.graphics
    local alpha = 1
    if ship.invulnBlinkAlpha then
        alpha = ship:invulnBlinkAlpha()
    end

    local text = string.format("%.1fs", math.max(0, self.cooldownIndicatorRemaining))
    g.push("all")
    if font then g.setFont(font) end
    local activeFont = g.getFont()
    local tw = activeFont:getWidth(text)
    local th = activeFont:getHeight()

    local dx, dy = math.sin(self.angle), -math.cos(self.angle)
    local tipDist = self:aimDisplayLength(width)
    local labelDist = math.max(36, tipDist - tw * 0.5)
    local wx, wy = ship.x + dx * labelDist, ship.y + dy * labelDist
    local sx, sy = wx, wy
    if camera and camera.worldToScreen then
        sx, sy = camera:worldToScreen(wx, wy, width, height)
    end

    local pad = math.max(tw, th) * 0.5 + 14
    if width and width > pad * 2 then
        sx = math.max(pad, math.min(width - pad, sx))
    end
    if height and height > pad * 2 then
        sy = math.max(pad, math.min(height - pad, sy))
    end

    local textAngle = math.atan2(dy, dx)
    if textAngle > math.pi * 0.5 then
        textAngle = textAngle - math.pi
    elseif textAngle < -math.pi * 0.5 then
        textAngle = textAngle + math.pi
    end

    local redMix = self:fireFailRedMix(time)
    local cr, cg, cb = blendColor(0.82, 0.97, 1.0, 1.00, 0.34, 0.30, redMix)
    local sr, sg, sb = blendColor(0.02, 0.04, 0.08, 0.14, 0.02, 0.02, redMix)
    local shadowAlpha = (0.36 + 0.30 * redMix) * alpha
    local textAlpha = (0.40 + 0.45 * redMix) * alpha

    g.translate(sx, sy)
    g.rotate(textAngle)
    local tx = math.floor(-tw * 0.5 + 0.5)
    local ty = math.floor(-th - 4 + 0.5)
    g.setColor(sr, sg, sb, shadowAlpha)
    g.print(text, tx + 1, ty + 1)
    g.setColor(cr, cg, cb, textAlpha)
    g.print(text, tx, ty)
    g.pop()
    --]]
end

end
