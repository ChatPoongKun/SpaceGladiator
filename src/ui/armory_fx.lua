-- Perspective 3D panel projection, genuine frosted-glass blur shaders,
-- and Daemon X Machina-inspired technical grid backdrop for ArmoryUI.

local Display = require("src.core.display")
local Theme = require("src.ui.theme")

local ArmoryFX = {}
ArmoryFX.__index = ArmoryFX

ArmoryFX.CONFIG = {
    focalLength = 1000,
    baseYaw = 0.4,
    hoverYaw = 0.4,
    hoverScale = 1.0,
    introExtraYaw = 0.085,
    introStartScale = 0.965,
    introDuration = 0.36,
    globalYawResponse = 0.018,
    globalPitchResponse = 0.014,
    localYawResponse = 0.012,
    localPitchResponse = 0.006,
    panelParallaxX = 4.5,
    panelParallaxY = 3.2,
    hoverShiftX = 0.0,
    bgParallaxX = 9.0,
    bgParallaxY = 6.0,
    gridParallaxX = 12.0,
    gridParallaxY = 8.0,
    centerParallaxX = 5.0,
    centerParallaxY = 3.5,
    gridAngleDeg = -14,
    gridMinorStep = 34,
    gridMajorEvery = 4,
    blurW = 320,
    blurH = 180,
    blurSpread = 1.35,
    canvasMargin = 24,
}

local PROJ_VERTEX_FORMAT = {
    { "VertexPosition", "float", 2 },
    { "VertexTexCoord", "float", 2 },
    { "VertexColor", "byte", 4 },
    { "VertexProj", "float", 3 },
}

local BLUR_SHADER_CODE = [[
extern vec2 u_dir;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec4 sum = Texel(tex, tc) * 0.227027;
    sum += Texel(tex, clamp(tc + u_dir * 1.0, vec2(0.001), vec2(0.999))) * 0.1945946;
    sum += Texel(tex, clamp(tc - u_dir * 1.0, vec2(0.001), vec2(0.999))) * 0.1945946;
    sum += Texel(tex, clamp(tc + u_dir * 2.0, vec2(0.001), vec2(0.999))) * 0.1216216;
    sum += Texel(tex, clamp(tc - u_dir * 2.0, vec2(0.001), vec2(0.999))) * 0.1216216;
    sum += Texel(tex, clamp(tc + u_dir * 3.0, vec2(0.001), vec2(0.999))) * 0.054054;
    sum += Texel(tex, clamp(tc - u_dir * 3.0, vec2(0.001), vec2(0.999))) * 0.054054;
    sum += Texel(tex, clamp(tc + u_dir * 4.0, vec2(0.001), vec2(0.999))) * 0.016216;
    sum += Texel(tex, clamp(tc - u_dir * 4.0, vec2(0.001), vec2(0.999))) * 0.016216;
    return sum * color;
}
]]

local FROSTED_GLASS_SHADER_CODE = [[
#ifdef VERTEX
attribute vec3 VertexProj;
extern vec2 u_virtualSize;
varying vec3 v_proj;
varying vec2 v_virtualUV;

vec4 position(mat4 transform_projection, vec4 vertex_position) {
    v_proj = VertexProj;
    v_virtualUV = vertex_position.xy / max(u_virtualSize, vec2(1.0));
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
extern vec2 u_paneSize;
extern vec2 u_cursorUV;
extern vec2 u_refract;
extern float u_hoverMix;
varying vec3 v_proj;
varying vec2 v_virtualUV;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 uv = v_proj.xy / max(v_proj.z, 0.0001);
    vec2 px = uv * u_paneSize;

    // Subtle 45-degree bottom-right corner chamfer (~10px)
    float chamferDist = (u_paneSize.x - px.x) + (u_paneSize.y - px.y);
    float chamferMask = smoothstep(9.0, 10.4, chamferDist);

    vec2 refrOffset = u_refract + (uv - 0.5) * 0.0035;
    vec2 bgUV = clamp(v_virtualUV + refrOffset, vec2(0.002), vec2(0.998));
    vec3 bg = Texel(tex, bgUV).rgb;

    // Cool and lift blurred backdrop to icy translucent space glass
    vec3 glassBg = bg * vec3(0.74, 0.86, 1.00) + vec3(0.018, 0.036, 0.064);

    // Theme.menuPalette plateLeft -> plateDark vertical/diagonal wash
    vec3 plateTop = vec3(0.095, 0.205, 0.330);
    vec3 plateBot = vec3(0.028, 0.050, 0.088);
    float gradT = clamp(uv.y * 0.72 + uv.x * 0.28, 0.0, 1.0);
    vec3 tint = mix(plateTop, plateBot, gradT);

    float tintMix = mix(0.56, 0.50, u_hoverMix);
    vec3 col = mix(glassBg, tint, tintMix);

    // Etched frosted micro-grain
    vec2 grainCell = floor(px * 0.85);
    float noise = fract(sin(dot(grainCell, vec2(12.9898, 78.233))) * 43758.5453);
    col += (noise - 0.5) * 0.024;

    // Cursor-reactive diagonal specular sheen
    vec2 reflDir = normalize(vec2(0.62, 0.78));
    float bandCoord = dot(uv - u_cursorUV * 0.45, reflDir);
    float sheen = exp(-pow((bandCoord - 0.18) * 3.8, 2.0));
    float sheen2 = exp(-pow((bandCoord + 0.36) * 5.2, 2.0)) * 0.45;
    col += vec3(0.74, 0.90, 1.00) * (sheen + sheen2) * (0.055 + 0.045 * u_hoverMix);

    // Inner Fresnel rim glow (iceGlow & iceBright)
    float dx = min(px.x, u_paneSize.x - px.x);
    float dy = min(px.y, u_paneSize.y - px.y);
    float edgeDist = min(dx, dy);
    float rim = exp(-edgeDist * 0.14);
    float topRim = exp(-px.y * 0.10);
    col += vec3(0.36, 0.74, 1.00) * rim * (0.075 + 0.075 * u_hoverMix);
    col += vec3(0.56, 0.90, 1.00) * topRim * (0.045 + 0.035 * u_hoverMix);

    float alpha = mix(0.92, 0.97, u_hoverMix) * chamferMask * color.a;
    return vec4(col, alpha);
}
#endif
]]

local PERSP_CONTENT_SHADER_CODE = [[
#ifdef VERTEX
attribute vec3 VertexProj;
varying vec3 v_proj;

vec4 position(mat4 transform_projection, vec4 vertex_position) {
    v_proj = VertexProj;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
varying vec3 v_proj;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 uv = v_proj.xy / max(v_proj.z, 0.0001);
    return Texel(tex, uv) * color;
}
#endif
]]

local CARD_BLUR_SHADER_CODE = [[
#ifdef VERTEX
attribute vec3 VertexProj;
extern vec2 u_virtualSize;
varying vec3 v_proj;
varying vec2 v_virtualUV;

vec4 position(mat4 transform_projection, vec4 vertex_position) {
    v_proj = VertexProj;
    v_virtualUV = vertex_position.xy / max(u_virtualSize, vec2(1.0));
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
extern Image u_panelBlur;
extern vec4 u_cardRect;
extern vec2 u_leftOrigin;
extern vec2 u_leftSize;
extern float u_hm;
varying vec3 v_proj;
varying vec2 v_virtualUV;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 uv = v_proj.xy / max(v_proj.z, 0.0001);
    vec2 localVirt = u_cardRect.xy + uv * u_cardRect.zw;
    vec2 panelUV = (localVirt - u_leftOrigin) / max(u_leftSize, vec2(1.0));

    vec3 bgBlur = Texel(tex, clamp(v_virtualUV, vec2(0.002), vec2(0.998))).rgb;
    vec4 pb = Texel(u_panelBlur, clamp(panelUV, vec2(0.002), vec2(0.998)));

    vec3 glassBase = mix(
        bgBlur * vec3(0.76, 0.88, 1.00) + vec3(0.018, 0.036, 0.064),
        vec3(0.034, 0.064, 0.112),
        0.46
    );
    vec3 blurredBehind = pb.rgb + glassBase * (1.0 - pb.a);

    vec3 col = mix(blurredBehind, vec3(0.028, 0.056, 0.098), 0.30);
    col += vec3(0.62, 0.90, 1.00) * exp(-uv.y * 4.5) * 0.065 * u_hm;

    float alpha = clamp(u_hm * 1.15, 0.0, 1.0) * 0.96 * color.a;
    return vec4(col, alpha);
}
#endif
]]

local FLAT_GLASS_SHADER_CODE = [[
extern vec2 u_virtualSize;
extern vec4 u_paneRect;
extern float u_radius;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 px = tc * u_paneRect.zw;
    vec2 halfSize = u_paneRect.zw * 0.5;
    float r = min(u_radius, min(halfSize.x, halfSize.y));
    vec2 q = abs(px - halfSize) - (halfSize - vec2(r));
    float sdf = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
    float mask = 1.0 - smoothstep(-0.75, 0.75, sdf);

    vec2 virtPos = u_paneRect.xy + px;
    vec2 bgUV = clamp(virtPos / max(u_virtualSize, vec2(1.0)), vec2(0.002), vec2(0.998));
    vec3 bg = Texel(tex, bgUV).rgb;

    vec3 glassBg = bg * vec3(0.80, 0.90, 1.00) + vec3(0.016, 0.032, 0.056);
    vec3 plateTop = vec3(0.095, 0.195, 0.315);
    vec3 plateBot = vec3(0.024, 0.046, 0.082);
    vec3 tint = mix(plateTop, plateBot, clamp(tc.y * 0.78 + tc.x * 0.22, 0.0, 1.0));
    vec3 col = mix(glassBg, tint, 0.44);

    vec2 grainCell = floor(px * 0.85);
    float noise = fract(sin(dot(grainCell, vec2(12.9898, 78.233))) * 43758.5453);
    col += (noise - 0.5) * 0.018;

    vec2 reflDir = normalize(vec2(0.62, 0.78));
    float bandCoord = dot(tc, reflDir);
    float sheen = exp(-pow((bandCoord - 0.42) * 4.2, 2.0));
    col += vec3(0.76, 0.92, 1.00) * sheen * 0.048;

    float alpha = 0.76 * mask * color.a;
    return vec4(col, alpha);
}
]]

local function tryCompileShader(code)
    if not (love and love.graphics and love.graphics.newShader) then
        return nil
    end
    local ok, shader = pcall(love.graphics.newShader, code)
    if ok and shader then
        return shader
    end
    return nil
end

local function createCanvas(w, h)
    if not (love and love.graphics and love.graphics.newCanvas) then
        return nil
    end
    local cw = math.max(1, math.floor(w + 0.5))
    local ch = math.max(1, math.floor(h + 0.5))
    local ok, canvas = pcall(love.graphics.newCanvas, cw, ch, { dpiscale = 1 })
    if ok and canvas then
        if canvas.setFilter then
            canvas:setFilter("linear", "linear")
        end
        return canvas
    end
    return nil
end

function ArmoryFX.computePanelTransform(side, rect, opts)
    local cfg = ArmoryFX.CONFIG
    opts = opts or {}
    local sign = (side == "right") and -1 or 1
    local hoverMix = Theme.clamp(opts.hoverMix or 0, 0, 1)
    local introP = Theme.clamp(opts.introP == nil and 1 or opts.introP, 0, 1)
    local introRem = 1 - Theme.easeOutCubic(introP)
    local parallaxX = opts.parallaxX or 0
    local parallaxY = opts.parallaxY or 0
    local localNx = opts.localNx or 0
    local localNy = opts.localNy or 0

    local cx = rect.x + rect.w * 0.5
    local cy = rect.y + rect.h * 0.5
    local baseYaw = sign * (Theme.lerp(cfg.baseYaw, cfg.hoverYaw, hoverMix) + cfg.introExtraYaw * introRem)
    local yaw = baseYaw + (-parallaxX * cfg.globalYawResponse) + (-localNx * cfg.localYawResponse * hoverMix)
    local pitch = (parallaxY * cfg.globalPitchResponse) + (-localNy * cfg.localPitchResponse * hoverMix)
    local scale = Theme.lerp(1.0, cfg.hoverScale, hoverMix) * Theme.lerp(1.0, cfg.introStartScale, introRem)
    local shiftX = parallaxX * cfg.panelParallaxX + sign * cfg.hoverShiftX * hoverMix - sign * 14 * introRem
    local shiftY = parallaxY * cfg.panelParallaxY

    local cosY, sinY = math.cos(yaw), math.sin(yaw)
    local cosP, sinP = math.cos(pitch), math.sin(pitch)

    return {
        side = side,
        rect = rect,
        cx = cx,
        cy = cy,
        shiftX = shiftX,
        shiftY = shiftY,
        yaw = yaw,
        pitch = pitch,
        scale = scale,
        focalLength = cfg.focalLength,
        hoverMix = hoverMix,
        A = cosY,
        B = -sinY * sinP,
        C = cosP,
        D = sinY * cosP,
        E = sinP,
    }
end

function ArmoryFX.projectPoint(t, vx, vy)
    local x0 = (vx - t.cx) * t.scale
    local y0 = (vy - t.cy) * t.scale
    local x2 = t.A * x0
    local y2 = t.B * x0 + t.C * y0
    local z2 = t.D * x0 + t.E * y0
    local w = t.focalLength / math.max(100, t.focalLength + z2)
    return t.cx + t.shiftX + x2 * w, t.cy + t.shiftY + y2 * w, w
end

function ArmoryFX.unprojectPoint(t, sx, sy)
    local dx = sx - (t.cx + t.shiftX)
    local dy = sy - (t.cy + t.shiftY)
    local F = t.focalLength

    local a11 = dx * t.D - F * t.A
    local a12 = dx * t.E
    local b1 = -dx * F

    local a21 = dy * t.D - F * t.B
    local a22 = dy * t.E - F * t.C
    local b2 = -dy * F

    local det = a11 * a22 - a12 * a21
    if math.abs(det) < 1e-6 then
        return sx, sy
    end

    local x0 = (b1 * a22 - b2 * a12) / det
    local y0 = (a11 * b2 - a21 * b1) / det
    return t.cx + x0 / t.scale, t.cy + y0 / t.scale
end

local function updateProjMesh(mesh, transform, rx, ry, rw, rh)
    local x1, y1, w1 = ArmoryFX.projectPoint(transform, rx, ry)
    local x2, y2, w2 = ArmoryFX.projectPoint(transform, rx + rw, ry)
    local x3, y3, w3 = ArmoryFX.projectPoint(transform, rx + rw, ry + rh)
    local x4, y4, w4 = ArmoryFX.projectPoint(transform, rx, ry + rh)
    mesh:setVertices({
        { x1, y1, 0, 0, 1, 1, 1, 1, 0,  0,  w1 },
        { x2, y2, 1, 0, 1, 1, 1, 1, w2, 0,  w2 },
        { x3, y3, 1, 1, 1, 1, 1, 1, w3, w3, w3 },
        { x4, y4, 0, 1, 1, 1, 1, 1, 0,  w4, w4 },
    })
end

function ArmoryFX.new()
    return setmetatable({
        shadersInit = false,
        blurShader = nil,
        frostedShader = nil,
        contentShader = nil,
        cardBlurShader = nil,
        flatGlassShader = nil,
        projMesh = nil,
        backdropCanvas = nil,
        backdropW = 0,
        backdropH = 0,
        blurCanvasA = nil,
        blurCanvasB = nil,
        leftCanvas = nil,
        elevatedCanvas = nil,
        leftBlurA = nil,
        leftBlurB = nil,
        leftBlurW = 0,
        leftBlurH = 0,
        rightCanvas = nil,
        panelCanvasScale = 1,
        leftCanvasW = 0,
        leftCanvasH = 0,
        rightCanvasW = 0,
        rightCanvasH = 0,
        headerTitleCanvas = nil,
        headerTitleCanvasW = 0,
        headerTitleCanvasH = 0,
        headerActionCanvas = nil,
        headerActionCanvasW = 0,
        headerActionCanvasH = 0,
        footerGuideCanvas = nil,
        footerGuideCanvasW = 0,
        footerGuideCanvasH = 0,
        scrimLeft = nil,
        scrimRight = nil,
    }, ArmoryFX)
end

function ArmoryFX:_ensureShadersAndMeshes()
    if not self.shadersInit then
        self.shadersInit = true
        self.blurShader = tryCompileShader(BLUR_SHADER_CODE)
        self.frostedShader = tryCompileShader(FROSTED_GLASS_SHADER_CODE)
        self.contentShader = tryCompileShader(PERSP_CONTENT_SHADER_CODE)
        self.cardBlurShader = tryCompileShader(CARD_BLUR_SHADER_CODE)
        self.flatGlassShader = tryCompileShader(FLAT_GLASS_SHADER_CODE)
        if love and love.graphics and love.graphics.newMesh then
            local ok, mesh = pcall(love.graphics.newMesh, PROJ_VERTEX_FORMAT, {
                { 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 1 },
                { 1, 0, 1, 0, 1, 1, 1, 1, 1, 0, 1 },
                { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 },
                { 0, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1 },
            }, "fan", "stream")
            if ok and mesh then
                self.projMesh = mesh
            end
        end
    end

    if not self.scrimLeft then
        local deep = Theme.colors.bgOverlay
        self.scrimLeft = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.44 },
            { pos = 0.60, deep[1], deep[2], deep[3], 0.18 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.00 },
        }, true)
        self.scrimRight = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.00 },
            { pos = 0.40, deep[1], deep[2], deep[3], 0.18 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.44 },
        }, true)
    end
end

function ArmoryFX:ensureBackdropCanvas(vpW, vpH)
    self:_ensureShadersAndMeshes()
    local w = math.max(1, math.floor((vpW or Display.VIRTUAL_WIDTH) + 0.5))
    local h = math.max(1, math.floor((vpH or Display.VIRTUAL_HEIGHT) + 0.5))
    if not self.backdropCanvas or self.backdropW ~= w or self.backdropH ~= h then
        self.backdropCanvas = createCanvas(w, h)
        self.backdropW = w
        self.backdropH = h
    end
    return self.backdropCanvas
end

function ArmoryFX:ensureReady(vpW, vpH, leftW, leftH, rightW, rightH)
    self:_ensureShadersAndMeshes()
    if not (self.blurShader and self.frostedShader and self.contentShader and self.projMesh) then
        return false
    end

    local cfg = ArmoryFX.CONFIG
    self:ensureBackdropCanvas(vpW, vpH)
    if not self.backdropCanvas then
        return false
    end

    if not self.blurCanvasA then
        self.blurCanvasA = createCanvas(cfg.blurW, cfg.blurH)
    end
    if not self.blurCanvasB then
        self.blurCanvasB = createCanvas(cfg.blurW, cfg.blurH)
    end
    if not (self.blurCanvasA and self.blurCanvasB) then
        return false
    end

    local panelScale = math.max(1, math.min(2.5, Display.fontDpiScale()))
    local margin = cfg.canvasMargin
    local lw = math.ceil((leftW + margin * 2) * panelScale)
    local lh = math.ceil((leftH + margin * 2) * panelScale)
    local rw = math.ceil((rightW + margin * 2) * panelScale)
    local rh = math.ceil((rightH + margin * 2) * panelScale)

    if not self.leftCanvas or self.leftCanvasW ~= lw or self.leftCanvasH ~= lh or self.panelCanvasScale ~= panelScale then
        self.leftCanvas = createCanvas(lw, lh)
        self.elevatedCanvas = createCanvas(lw, lh)
        local lbw = math.max(1, math.floor(lw * 0.5))
        local lbh = math.max(1, math.floor(lh * 0.5))
        self.leftBlurA = createCanvas(lbw, lbh)
        self.leftBlurB = createCanvas(lbw, lbh)
        self.leftBlurW = lbw
        self.leftBlurH = lbh
        self.leftCanvasW = lw
        self.leftCanvasH = lh
    end
    if not self.rightCanvas or self.rightCanvasW ~= rw or self.rightCanvasH ~= rh or self.panelCanvasScale ~= panelScale then
        self.rightCanvas = createCanvas(rw, rh)
        self.rightCanvasW = rw
        self.rightCanvasH = rh
    end
    self.panelCanvasScale = panelScale

    return self.leftCanvas ~= nil and self.rightCanvas ~= nil
end

function ArmoryFX:ensureAuxCanvas(key, virtW, virtH)
    local scale = self.panelCanvasScale or math.max(1, math.min(2.5, Display.fontDpiScale()))
    local cw = math.max(1, math.ceil(virtW * scale))
    local ch = math.max(1, math.ceil(virtH * scale))
    local wKey = key .. "W"
    local hKey = key .. "H"
    if not self[key] or self[wKey] ~= cw or self[hKey] ~= ch then
        self[key] = createCanvas(cw, ch)
        self[wKey] = cw
        self[hKey] = ch
    end
    return self[key], scale
end

function ArmoryFX:blurBackdrop()
    if not (self.backdropCanvas and self.blurCanvasA and self.blurCanvasB and self.blurShader) then
        return false
    end
    local g = love.graphics
    local cfg = ArmoryFX.CONFIG
    local bw, bh = cfg.blurW, cfg.blurH

    g.push("all")
    g.origin()
    g.setScissor()
    g.setBlendMode("replace")
    g.setColor(1, 1, 1, 1)
    g.setShader(self.blurShader)

    -- Pass 1: backdropCanvas -> blurCanvasA (horizontal)
    g.setCanvas(self.blurCanvasA)
    self.blurShader:send("u_dir", { cfg.blurSpread / bw, 0 })
    g.draw(self.backdropCanvas, 0, 0, 0, bw / self.backdropW, bh / self.backdropH)

    -- Pass 2: blurCanvasA -> blurCanvasB (vertical)
    g.setCanvas(self.blurCanvasB)
    self.blurShader:send("u_dir", { 0, cfg.blurSpread / bh })
    g.draw(self.blurCanvasA, 0, 0)

    g.pop()
    return true
end

function ArmoryFX:blurLeftCanvas(spreadScale)
    if not (self.leftCanvas and self.leftBlurA and self.leftBlurB and self.blurShader) then
        return false
    end
    local g = love.graphics
    local bw, bh = self.leftBlurW, self.leftBlurH
    if bw <= 0 or bh <= 0 then return false end
    local spread = 1.6 + 1.4 * Theme.clamp(spreadScale or 1, 0, 1)

    g.push("all")
    g.origin()
    g.setScissor()
    g.setBlendMode("replace")
    g.setColor(1, 1, 1, 1)
    g.setShader(self.blurShader)

    -- Pass 1: leftCanvas -> leftBlurA (horizontal)
    g.setCanvas(self.leftBlurA)
    self.blurShader:send("u_dir", { spread / bw, 0 })
    g.draw(self.leftCanvas, 0, 0, 0, bw / self.leftCanvasW, bh / self.leftCanvasH)

    -- Pass 2: leftBlurA -> leftBlurB (vertical)
    g.setCanvas(self.leftBlurB)
    self.blurShader:send("u_dir", { 0, spread / bh })
    g.draw(self.leftBlurA, 0, 0)

    g.pop()
    return true
end

function ArmoryFX:drawPerspectiveCardBlurBackdrop(transform, cardRect, leftOriginX, leftOriginY, leftVirtW, leftVirtH, hm, shearX)
    if not hm or hm <= 0.02 then return end
    local g = love.graphics
    local x, y, w, h = cardRect.x, cardRect.y, cardRect.w, cardRect.h
    local topShift = -(shearX or 0) * h * 0.5
    local botShift = (shearX or 0) * h * 0.5

    local x1, y1, w1 = ArmoryFX.projectPoint(transform, x + topShift, y)
    local x2, y2, w2 = ArmoryFX.projectPoint(transform, x + w + topShift, y)
    local x3, y3, w3 = ArmoryFX.projectPoint(transform, x + w + botShift, y + h)
    local x4, y4, w4 = ArmoryFX.projectPoint(transform, x + botShift, y + h)

    -- Soft projected 2-layer elevation shadow behind the lifted card
    g.push("all")
    for _, sh in ipairs({ { dx = -2 * hm, dy = 5 * hm, a = 0.24 * hm }, { dx = -1 * hm, dy = 2.5 * hm, a = 0.36 * hm } }) do
        local sx1, sy1 = ArmoryFX.projectPoint(transform, x + topShift + sh.dx, y + sh.dy)
        local sx2, sy2 = ArmoryFX.projectPoint(transform, x + w + topShift + sh.dx, y + sh.dy)
        local sx3, sy3 = ArmoryFX.projectPoint(transform, x + w + botShift + sh.dx, y + h + sh.dy)
        local sx4, sy4 = ArmoryFX.projectPoint(transform, x + botShift + sh.dx, y + h + sh.dy)
        g.setColor(0.004, 0.010, 0.022, sh.a)
        g.polygon("fill", sx1, sy1, sx2, sy2, sx3, sy3, sx4, sy4)
    end
    g.pop()

    if self.cardBlurShader and self.projMesh and self.blurCanvasB and self.leftBlurB then
        self.projMesh:setVertices({
            { x1, y1, 0, 0, 1, 1, 1, 1, 0,  0,  w1 },
            { x2, y2, 1, 0, 1, 1, 1, 1, w2, 0,  w2 },
            { x3, y3, 1, 1, 1, 1, 1, 1, w3, w3, w3 },
            { x4, y4, 0, 1, 1, 1, 1, 1, 0,  w4, w4 },
        })
        self.projMesh:setTexture(self.blurCanvasB)

        g.push("all")
        g.setBlendMode("alpha")
        g.setColor(1, 1, 1, 1)
        g.setShader(self.cardBlurShader)
        self.cardBlurShader:send("u_virtualSize", { Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT })
        self.cardBlurShader:send("u_panelBlur", self.leftBlurB)
        self.cardBlurShader:send("u_cardRect", { x, y, w, h })
        self.cardBlurShader:send("u_leftOrigin", { leftOriginX, leftOriginY })
        self.cardBlurShader:send("u_leftSize", { leftVirtW, leftVirtH })
        self.cardBlurShader:send("u_hm", hm)
        g.draw(self.projMesh)
        g.pop()
    end
end

function ArmoryFX:drawPerspectiveGlassPane(transform, paneRect, cursorLocalUV, time, alpha)
    local g = love.graphics
    local px, py, pw, ph = paneRect.x, paneRect.y, paneRect.w, paneRect.h
    local a = alpha == nil and 1 or alpha

    if self.frostedShader and self.projMesh and self.blurCanvasB then
        updateProjMesh(self.projMesh, transform, px, py, pw, ph)
        self.projMesh:setTexture(self.blurCanvasB)

        g.push("all")
        g.setBlendMode("alpha")
        g.setColor(1, 1, 1, a)
        g.setShader(self.frostedShader)
        self.frostedShader:send("u_virtualSize", { Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT })
        self.frostedShader:send("u_paneSize", { pw, ph })
        self.frostedShader:send("u_cursorUV", { cursorLocalUV and cursorLocalUV[1] or 0, cursorLocalUV and cursorLocalUV[2] or 0 })
        self.frostedShader:send("u_refract", {
            -(transform.yaw or 0) * 0.032,
            (transform.pitch or 0) * 0.032,
        })
        self.frostedShader:send("u_hoverMix", transform.hoverMix or 0)
        g.draw(self.projMesh)
        g.pop()
        return
    end

    -- Fallback: projected translucent polygon
    local p = Theme.menuPalette
    local x1, y1 = ArmoryFX.projectPoint(transform, px, py)
    local x2, y2 = ArmoryFX.projectPoint(transform, px + pw, py)
    local x3, y3 = ArmoryFX.projectPoint(transform, px + pw, py + ph)
    local x4, y4 = ArmoryFX.projectPoint(transform, px, py + ph)
    g.push("all")
    g.setColor(p.plateDark[1], p.plateDark[2], p.plateDark[3], 0.80 * a)
    g.polygon("fill", x1, y1, x2, y2, x3, y3, x4, y4)
    g.pop()
end

function ArmoryFX:drawPerspectiveCanvas(transform, canvas, ox, oy, cw, ch, alpha)
    if not (self.contentShader and self.projMesh and canvas) then
        return
    end
    local g = love.graphics
    local a = alpha == nil and 1 or alpha
    updateProjMesh(self.projMesh, transform, ox, oy, cw, ch)
    self.projMesh:setTexture(canvas)

    g.push("all")
    g.setBlendMode("alpha", "premultiplied")
    g.setColor(a, a, a, a)
    g.setShader(self.contentShader)
    g.draw(self.projMesh)
    g.pop()
end

function ArmoryFX:drawBorderlessGlass(x, y, w, h, offsetX, offsetY, alpha, radius)
    local g = love.graphics
    local a = alpha == nil and 1 or alpha
    local r = radius or 6

    if self.flatGlassShader and self.blurCanvasB then
        local bw, bh = self.blurCanvasB:getDimensions()
        if bw > 0 and bh > 0 then
            g.push("all")
            g.setBlendMode("alpha")
            g.setColor(1, 1, 1, a)
            g.setShader(self.flatGlassShader)
            self.flatGlassShader:send("u_virtualSize", { Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT })
            self.flatGlassShader:send("u_paneRect", { x + (offsetX or 0), y + (offsetY or 0), w, h })
            self.flatGlassShader:send("u_radius", r)
            g.draw(self.blurCanvasB, x, y, 0, w / bw, h / bh)
            g.pop()
            return
        end
    end

    local p = Theme.menuPalette
    g.push("all")
    g.setColor(p.plateDark[1], p.plateDark[2], p.plateDark[3], 0.56 * a)
    g.rectangle("fill", x, y, w, h, r, r)
    g.pop()
end

function ArmoryFX:drawBackdropGrid(width, height, time, parallaxX, parallaxY, lightMeshes)
    local g = love.graphics
    local p = Theme.menuPalette
    local cfg = ArmoryFX.CONFIG
    local px = parallaxX or 0
    local py = parallaxY or 0
    local t = time or 0

    self:_ensureShadersAndMeshes()

    g.push("all")

    -- 1. Atmospheric icy-navy veil over the live space/planet backdrop + side scrims
    g.setColor(0.010, 0.018, 0.038, 0.46)
    g.rectangle("fill", 0, 0, width, height)
    if self.scrimLeft then
        Theme.drawGradientRect(self.scrimLeft, 0, 0, 440, height, 1)
    end
    if self.scrimRight then
        Theme.drawGradientRect(self.scrimRight, width - 440, 0, 440, height, 1)
    end

    -- 2. Rotated technical engineering grid (minor cells, major cells, + crosshairs)
    do
        local gpx = px * cfg.gridParallaxX
        local gpy = py * cfg.gridParallaxY
        local step = cfg.gridMinorStep
        local majorEvery = cfg.gridMajorEvery
        local angleRad = math.rad(cfg.gridAngleDeg)
        local span = 980

        g.push()
        g.translate(width * 0.5 + gpx, height * 0.5 + gpy)
        g.rotate(angleRad)

        local minIdx = -math.ceil(span / step)
        local maxIdx = math.ceil(span / step)

        -- Minor grid lines
        g.setLineWidth(1)
        Theme.setColor(p.railLine, 0.065)
        for i = minIdx, maxIdx do
            if (i % majorEvery) ~= 0 then
                local pos = i * step
                g.line(pos, -span, pos, span)
                g.line(-span, pos, span, pos)
            end
        end

        -- Major grid lines
        Theme.setColor(p.iceBright, 0.125)
        for i = minIdx, maxIdx do
            if (i % majorEvery) == 0 then
                local pos = i * step
                g.line(pos, -span, pos, span)
                g.line(-span, pos, span, pos)
            end
        end

        -- Crisp '+' intersection crosshairs at major nodes
        Theme.setColor(p.iceBright, 0.24)
        local cross = 3.8
        for ix = minIdx, maxIdx, majorEvery do
            local gx = ix * step
            for iy = minIdx, maxIdx, majorEvery do
                local gy = iy * step
                g.line(gx - cross, gy, gx + cross, gy)
                g.line(gx, gy - cross, gx, gy + cross)
            end
        end

        g.pop()
    end

    -- 4. Subtle living horizontal telemetry scan pulse
    do
        local scanY = ((t * 48) % (height + 160)) - 80
        Theme.setColor(p.iceGlow, 0.04)
        g.setLineWidth(1.5)
        g.line(0, scanY, width, scanY)
        Theme.setColor(p.iceBright, 0.02)
        g.rectangle("fill", 0, scanY - 12, width, 12)
    end

    -- 5. TitleScreen-cohesive outer perimeter telemetry rails & corner nodes
    do
        local rxL = 12 + px * 1.4
        local rxR = width - 12 + px * 1.4
        local topY = 60 + py * 1.1
        local botY = height - 34 + py * 1.1

        g.setLineWidth(1)
        Theme.setColor(p.railLine, 0.20)
        g.line(rxL, topY + 18, rxL, botY - 18, rxL + 10, botY - 8)
        g.line(rxR, topY + 18, rxR, botY - 18, rxR - 10, botY - 8)

        -- Subtle tick marks along outer rails
        Theme.setColor(p.railLine, 0.14)
        for ty = topY + 48, botY - 48, 44 do
            g.line(rxL, ty, rxL + 4, ty)
            g.line(rxR - 4, ty, rxR, ty)
        end

        -- Luminous node pips at outer rail joints
        if lightMeshes and lightMeshes.flareHalo then
            g.setBlendMode("add")
            Theme.drawRadialHalo(lightMeshes.flareHalo, rxL, botY - 18, 5, 5, 0.42)
            Theme.drawRadialHalo(lightMeshes.flareHalo, rxR, botY - 18, 5, 5, 0.42)
            g.setBlendMode("alpha")
        end
        Theme.setColor(p.iceBright, 0.72)
        g.circle("fill", rxL, botY - 18, 1.3)
        g.circle("fill", rxR, botY - 18, 1.3)
    end

    g.pop()
end

return ArmoryFX
