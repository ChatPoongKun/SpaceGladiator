-- Armored Core VI-inspired Holo-Glass Armory screen for assembling the player's ship.
-- Layout (1280x720 virtual canvas):
--   Left column (376px):
--     - Overview mode: CHASSIS switcher + AC6 grouped assembly tree (UNIT / FRAME / INNER) + PART BRIEF
--     - Part Select mode: Back/slot stepper + currently equipped bar + candidate part cards + PART SPEC
--   Center stage (unobstructed hangar):
--     - Large hero ship silhouette, calibration gantry, diegetic hardpoint callout pin, module description glass panel
--   Right column (392px):
--     - Persistent AC6 SHIP SPEC (4-section telemetry, live delta bars, EN/Mass meters, sortie status)

local Display = require("src.core.display")
local I18n = require("src.core.i18n")
local Fonts = require("src.core.fonts")
local Units = require("src.core.units")
local ChassisData = require("src.data.chassis_data")
local ModulesData = require("src.data.modules_data")
local Rarity = require("src.data.rarity")
local Inventory = require("src.progression.inventory")
local Ship = require("src.combat.ship")
local Theme = require("src.ui.theme")
local Sfx = require("src.audio.sfx")
local ArmoryFX = require("src.ui.armory_fx")
local PartSpecView = require("src.ui.part_spec_view")
local Widgets = require("src.ui.widgets")
local TechTree = require("src.progression.tech_tree")
local TechTreeUI = require("src.ui.tech_tree_ui")

local ArmoryUI = {}
ArmoryUI.__index = ArmoryUI

local P = Theme.menuPalette

local LEFT_PANEL_RECT          = { x = 24,  y = 82,  w = 376, h = 568 }
local RIGHT_PANEL_RECT         = { x = 864, y = 82,  w = 392, h = 568 }
local LEFT_OVERVIEW_TOP_RECT   = { x = 24,  y = 82,  w = 376, h = 444 }
local LEFT_OVERVIEW_BRIEF_RECT = { x = 24,  y = 532, w = 376, h = 118 }
local LEFT_PARTS_LIST_RECT     = { x = 24,  y = 82,  w = 376, h = 336 }
local LEFT_PARTS_SPEC_RECT     = { x = 24,  y = 424, w = 376, h = 226 }

ArmoryUI.LEFT_PANEL_RECT = LEFT_PANEL_RECT
ArmoryUI.RIGHT_PANEL_RECT = RIGHT_PANEL_RECT
ArmoryUI.WEIGHT_OVERLOAD_DANGER_PCT = 250
ArmoryUI.TEXT_LINE_HEIGHT = 1.35

local getWrappedTextHeight = Widgets.getWrappedTextHeight

-- Returns "normal" (<=200%), "warning" (orange, 201%..250%), or "danger" (red, >250% or blocked).
function ArmoryUI.getWeightOverloadTone(weightStatus, weightPct)
    if weightStatus == "blocked" then
        return "danger"
    elseif weightStatus == "overload" then
        if (tonumber(weightPct) or 0) > ArmoryUI.WEIGHT_OVERLOAD_DANGER_PCT then
            return "danger"
        end
        return "warning"
    end
    return "normal"
end

local ASSEMBLY_GROUPS = {
    { id = "UNIT",  label = "ARMAMENT", slotTypes = { "primary_weapon", "secondary_weapon" } },
    { id = "FRAME", label = "DEFENSE",  slotTypes = { "defense" } },
    { id = "INNER", label = "INTERNAL", slotTypes = { "thruster", "generator" } },
}

local SHIP_CALLOUT_ANCHORS = {
    primary_weapon   = { ox = 0,   oy = -68, lx = 84,  ly = -102, align = "left" },
    secondary_weapon = { ox = 60,  oy = 12,  lx = 104, ly = 42,   align = "left" },
    defense          = { ox = -60, oy = -14, lx = -104, ly = -44, align = "right" },
    thruster         = { ox = 0,   oy = 76,  lx = 84,  ly = 112,  align = "left" },
    generator        = { ox = 20,  oy = 14,  lx = 98,  ly = -14,  align = "left" },
}

local pointInRect = Widgets.pointInRect

local function compareByHm(a, b)
    return a.hm < b.hm
end

local formatNum = PartSpecView.formatNum
local drawModuleArtOrFallback = PartSpecView.drawModuleArtOrFallback
local drawDiamond = PartSpecView.drawDiamond
local drawSocketDiamonds = PartSpecView.drawSocketDiamonds
local drawColoredSegments = PartSpecView.drawColoredSegments
local getModuleQuickSummary = PartSpecView.getModuleQuickSummary
local buildPartSpecRows = PartSpecView.buildPartSpecRows

local formatStatValue = Widgets.formatStatValue

local function drawDeltaTriangle(cx, cy, size, up)
    local g = love.graphics
    if up then
        g.polygon("fill", cx, cy - size * 0.72, cx + size * 0.72, cy + size * 0.52, cx - size * 0.72, cy + size * 0.52)
    else
        g.polygon("fill", cx, cy + size * 0.72, cx + size * 0.72, cy - size * 0.52, cx - size * 0.72, cy - size * 0.52)
    end
end

local function drawChevron(cx, cy, size, dir)
    local g = love.graphics
    local s = size
    if dir < 0 then
        g.line(cx + s * 0.4, cy - s * 0.75, cx - s * 0.45, cy, cx + s * 0.4, cy + s * 0.75)
    else
        g.line(cx - s * 0.4, cy - s * 0.75, cx + s * 0.45, cy, cx - s * 0.4, cy + s * 0.75)
    end
end

local drawStatusMark = Widgets.drawStatusMark

local function drawWarningTriangle(cx, cy, r)
    love.graphics.polygon("fill", cx, cy - r, cx + r * 0.95, cy + r * 0.75, cx - r * 0.95, cy + r * 0.75)
end

local function pushItemTransform(x, y, w, h, hm, opts)
    if not hm or hm <= 0.002 then return false end
    opts = opts or {}
    local g = love.graphics
    local cx = x + w * 0.5
    local cy = y + h * 0.5
    local scale = 1 + (opts.scaleAmp or 0.022) * hm
    local glideX = (opts.glideX or 0) * hm
    local liftY = (opts.liftY or 0) * hm
    local shearX = (opts.shearX or 0) * hm
    g.push()
    g.translate(cx + glideX, cy + liftY)
    g.scale(scale, scale)
    if shearX ~= 0 then
        g.shear(shearX, 0)
    end
    g.translate(-cx, -cy)
    return true
end

local function drawButtonElevationShadow(x, y, w, h, hm)
    if not hm or hm <= 0.02 then return end
    local g = love.graphics
    g.setColor(0.004, 0.010, 0.022, 0.24 * hm)
    g.rectangle("fill", x - 3 * hm, y + 6 * hm, w + 6 * hm, h + 4 * hm, 3, 3)
    g.setColor(0.004, 0.010, 0.022, 0.36 * hm)
    g.rectangle("fill", x - 1 * hm, y + 3 * hm, w + 2 * hm, h + 2 * hm, 2, 2)
end

local function drawKeycap(x, y, w, h, label, font, alpha)
    Widgets.drawKeycap(x, y, w, h, label, font, alpha, "menu")
end

local function drawGlassPlane(self, x, y, w, h, title, rightText, rightColor)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local chamfer = 10

    if self._frostedActive then
        if m and m.planeFill then
            Theme.drawGradientRect(m.planeFill, x, y, w, h, 1)
        end
    else
        if m and m.planeFillFallback then
            Theme.drawGradientRect(m.planeFillFallback, x, y, w, h, 1)
        else
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.72)
            g.rectangle("fill", x, y, w, h)
        end
    end

    -- Top & bottom hairlines with subtle bottom-right chamfer matching frosted shader
    Theme.setColor(P.iceBright, 0.44)
    g.setLineWidth(1)
    g.line(x, y + 0.5, x + w, y + 0.5)
    Theme.setColor(P.railLine, 0.22)
    g.line(x, y + h - 0.5, x + w - chamfer, y + h - 0.5, x + w - 0.5, y + h - chamfer)
    Theme.setColor(P.railLine, 0.14)
    g.line(x + 0.5, y, x + 0.5, y + h)
    g.line(x + w - 0.5, y, x + w - 0.5, y + h - chamfer)

    -- TitleScreen-inspired stepped top-left flange & crisp right corner tip
    Theme.setColor(P.iceGlow, 0.18)
    g.polygon("fill", x + 1, y + 1, x + 52, y + 1, x + 48, y + 4.5, x + 1, y + 4.5)
    g.setLineWidth(1.5)
    Theme.setColor(P.iceWhite, 0.88)
    g.line(x, y + 0.5, x + 14, y + 0.5)
    Theme.setColor(P.iceBright, 0.62)
    g.line(x + w - 10, y + 0.5, x + w, y + 0.5)

    local hdrH = 28
    if m and m.planeHdrWash then
        Theme.drawGradientRect(m.planeHdrWash, x, y + 1, w, hdrH - 1, 1)
    end
    Theme.setColor(P.railLine, 0.22)
    g.setLineWidth(1)
    g.line(x, y + hdrH, x + w, y + hdrH)

    if m and m.lightMeshes then
        Theme.drawMenuLightFlare(m.lightMeshes, x + 2, y + 1, {
            haloRx = 14, haloRy = 6, outerAlpha = 0.36,
            innerRx = 6, innerRy = 3.5, innerAlpha = 0.54,
            coreRx = 2.6, coreRy = 1.8, coreAlpha = 0.78,
            horizW = 36, horizH = 2.2, horizAlpha = 0.46,
            vertW = 1.6, vertH = 12, vertAlpha = 0.40,
        })
    end

    local fMicro = self.localFonts.micro10
    g.setFont(fMicro)
    Theme.setColor(P.iceBright, 0.96)
    g.print(title, x + 10, y + math.floor((hdrH - fMicro:getHeight()) * 0.5))
    if rightText and rightText ~= "" then
        if rightColor then
            g.setColor(rightColor[1], rightColor[2], rightColor[3], 0.92)
        else
            Theme.setColor(c.textMuted, 0.90)
        end
        g.printf(rightText, x + 10, y + math.floor((hdrH - fMicro:getHeight()) * 0.5), w - 20, "right")
    end
end

function ArmoryUI.new()
    return setmetatable({
        time = 0,
        openTime = 0,
        viewMode = "overview",
        activeCategory = "primary_weapon",
        selectedSlotId = nil,
        selectedPartIndex = 1,
        slotScroll = 0,
        slotScrollTarget = 0,
        slotMaxScroll = 0,
        slotListRect = nil,
        catalogScroll = 0,
        catalogScrollTarget = 0,
        catalogMaxScroll = 0,
        catalogListRect = nil,
        _wheelScrollCooldown = 0,
        _autoScrollHoveredKey = nil,
        chassisIndex = 1,
        chassisDrafts = {},
        baselineInventory = nil,
        hoveredCatalogDef = nil,
        hoveredSlotId = nil,
        hoveredUnequip = false,
        hoveredRegionIndex = nil,
        mouseX = Display.VIRTUAL_WIDTH * 0.5,
        mouseY = Display.VIRTUAL_HEIGHT * 0.5,
        parallaxX = 0,
        parallaxY = 0,
        targetParallaxX = 0,
        targetParallaxY = 0,
        panelHoverMix = { left = 0, right = 0 },
        panelLocalCursor = { left = { 0, 0 }, right = { 0, 0 } },
        itemHoverMix = {},
        _hoveredItemKeys = {},
        panelTransforms = { left = nil, right = nil },
        _drawMouseX = 0,
        _drawMouseY = 0,
        _activeRegionSpace = "screen",
        _activeCanvasTransform = nil,
        _backdropCaptured = false,
        _frostedActive = false,
        fx = ArmoryFX.new(),
        staticFrame = nil,
        hitRegions = {},
        exitModal = nil,
        specMode = "full",
        localFonts = nil,
        localFontScale = nil,
        localFontId = nil,
        meshes = nil,
        simCache = nil,
        techTree = TechTree.new(),
        techTreeUI = nil,
        techTreeProgress = 0,
        techTreeMix = 0,
        lastAssemblyMode = "overview",
    }, ArmoryUI)
end

function ArmoryUI:_ensureFonts(fallbackFonts)
    local scale = math.max(1, Display.fontDpiScale())
    local fontId = Fonts.getFont()
    if self.localFonts and self.localFontScale == scale and self.localFontId == fontId then
        return self.localFonts
    end
    self.localFontScale = scale
    self.localFontId = fontId
    local function mk(size, fb)
        local ok, f = pcall(Fonts.newUIFont, size, scale, fontId)
        if ok and f then
            if f.setLineHeight then
                f:setLineHeight(ArmoryUI.TEXT_LINE_HEIGHT)
            end
            return f
        end
        return fb
    end
    local fb = fallbackFonts or {}
    self.localFonts = {
        micro10 = mk(10, fb.titleMicro or fb.menuSmall),
        spec12  = mk(12, fb.menuSmall or fb.menuBody),
        row13   = mk(13, fb.menuBody or fb.menuSmall),
        title21 = mk(21, fb.titlePrimary or fb.menuTitle),
    }
    return self.localFonts
end

function ArmoryUI:_ensureMeshes()
    if self.meshes then return self.meshes end
    local deep = Theme.colors.bgDeep
    local danger = Theme.colors.danger
    local lightMeshes = Theme.createMenuLightMeshes()
    self.meshes = {
        lightMeshes = lightMeshes,
        leftScrim = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.86 },
            { pos = 0.62, deep[1], deep[2], deep[3], 0.56 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.00 },
        }, true),
        rightScrim = Theme.createGradientMesh({
            { pos = 0.00, deep[1], deep[2], deep[3], 0.00 },
            { pos = 0.36, deep[1], deep[2], deep[3], 0.58 },
            { pos = 1.00, deep[1], deep[2], deep[3], 0.86 },
        }, true),
        centerHalo = Theme.createRadialGradientMesh(P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.17, nil, 40),
        planeFill = Theme.createGradientMesh({
            { pos = 0.00, P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.18 },
            { pos = 1.00, P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.06 },
        }, false),
        planeFillFallback = Theme.createGradientMesh({
            { pos = 0.00, P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.78 },
            { pos = 1.00, P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.58 },
        }, false),
        planeHdrWash = Theme.createGradientMesh({
            { pos = 0.00, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.18 },
            { pos = 0.85, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.00 },
            { pos = 1.00, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.00 },
        }, true),
        rowWash = Theme.createGradientMesh({
            { pos = 0.00, P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.76 },
            { pos = 0.45, P.iceGlow[1],   P.iceGlow[2],   P.iceGlow[3],   0.18 },
            { pos = 1.00, P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.08 },
        }, true),
        fadingRule = Theme.createGradientMesh({
            { pos = 0.00, P.railLine[1], P.railLine[2], P.railLine[3], 0.00 },
            { pos = 0.10, P.railLine[1], P.railLine[2], P.railLine[3], 0.28 },
            { pos = 0.90, P.railLine[1], P.railLine[2], P.railLine[3], 0.28 },
            { pos = 1.00, P.railLine[1], P.railLine[2], P.railLine[3], 0.00 },
        }, true),
        sortieWash = Theme.createGradientMesh({
            { pos = 0.00, P.iceGlow[1], P.iceGlow[2], P.iceGlow[3], 0.36 },
            { pos = 1.00, P.iceDeep[1], P.iceDeep[2], P.iceDeep[3], 0.14 },
        }, true),
        dangerWash = Theme.createGradientMesh({
            { pos = 0.00, danger[1], danger[2], danger[3], 0.38 },
            { pos = 1.00, danger[1], danger[2], danger[3], 0.10 },
        }, true),
    }
    return self.meshes
end

function ArmoryUI:_syncSlotSelection(inv, preferredSlotId)
    local slot = preferredSlotId and inv:getSlot(preferredSlotId) or nil
    if not slot and self.selectedSlotId then
        slot = inv:getSlot(self.selectedSlotId)
    end
    if not slot then
        slot = inv:findFirstSlotForCategory(self.activeCategory, false) or (inv.slots and inv.slots[1])
    end
    if slot then
        self.selectedSlotId = slot.id
        self.activeCategory = slot.slotType
    else
        self.selectedSlotId = nil
    end
    return slot
end

function ArmoryUI:open(sourceInventory)
    local base = sourceInventory and sourceInventory:clone() or Inventory.newStarter()
    self.baselineInventory = base:clone()
    self.chassisDrafts = {}
    self.chassisDrafts[base.chassisId] = base:clone()

    local ch = ChassisData.get(base.chassisId)
    self.chassisIndex = (ch and ch.index) or 1
    self.viewMode = "overview"
    self.lastAssemblyMode = "overview"
    self.techTreeProgress = 0
    self.techTreeMix = 0
    if not self.techTreeUI then
        self.techTreeUI = TechTreeUI.new(self.techTree)
    end
    self.techTree:ensureChassisInit(base.chassisId)
    self.techTreeUI:onEnter(base.chassisId)
    self.activeCategory = "primary_weapon"
    self.selectedSlotId = nil
    self.selectedPartIndex = 1
    self:_syncSlotSelection(base)
    self.slotScroll = 0
    self.slotScrollTarget = 0
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.hoveredCatalogDef = nil
    self.hoveredSlotId = nil
    self.hoveredUnequip = false
    self.hoveredRegionIndex = nil
    self.exitModal = nil
    self.simCache = nil
    self.openTime = 0
    self.panelHoverMix = { left = 0, right = 0 }
    self.panelLocalCursor = { left = { 0, 0 }, right = { 0, 0 } }
    self.itemHoverMix = {}
    self._hoveredItemKeys = {}
    self:_updateTransforms(0)
    return base
end

function ArmoryUI:activeInventory(inv)
    local ch = ChassisData.list[self.chassisIndex] or ChassisData.getUnlockedDefault()
    if inv and inv.chassisId == ch.id then
        self.chassisDrafts[ch.id] = inv
        return inv
    end
    if self.chassisDrafts[ch.id] then
        return self.chassisDrafts[ch.id]
    end
    local draft = Inventory.new({ chassisId = ch.id })
    self.chassisDrafts[ch.id] = draft
    return draft
end

function ArmoryUI:switchChassis(inv, dir)
    if inv then
        self.chassisDrafts[inv.chassisId] = inv
    end
    local wasTechTree = (self.viewMode == "techtree")
    self.viewMode = wasTechTree and "techtree" or "overview"
    self.hoveredCatalogDef = nil
    self.hoveredSlotId = nil
    self.hoveredUnequip = false
    self.simCache = nil
    self.slotScroll = 0
    self.slotScrollTarget = 0
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.chassisIndex = ChassisData.nextIndex(self.chassisIndex, dir)
    local ch = ChassisData.list[self.chassisIndex]
    local nextInv = self.chassisDrafts[ch.id]
    if not nextInv then
        nextInv = Inventory.new({ chassisId = ch.id })
        self.chassisDrafts[ch.id] = nextInv
    end
    self.selectedSlotId = nil
    self:_syncSlotSelection(nextInv)
    if wasTechTree and self.techTreeUI then
        self.techTreeUI:onChassisChanged(ch.id)
    end
    Sfx.play("ui_click")
    return nextInv
end

function ArmoryUI:setViewMode(inv, nextMode)
    local activeInv = self:activeInventory(inv)
    if nextMode == self.viewMode then
        return activeInv
    end
    if self.viewMode ~= "techtree" then
        self.lastAssemblyMode = self.viewMode
    end
    self.viewMode = nextMode
    if nextMode == "techtree" then
        if not self.techTreeUI then
            self.techTreeUI = TechTreeUI.new(self.techTree)
        end
        self.techTreeUI:onEnter(activeInv.chassisId)
    else
        if self.techTreeUI then
            self.techTreeUI:cancelHold()
            self.techTreeUI.isPanning = false
        end
    end
    Sfx.play("ui_click")
    return activeInv
end

function ArmoryUI:_enterPartSelect(inv, slot)
    if not slot then return end
    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    if ch and ch.locked then
        Sfx.play("ui_error")
        return
    end
    self.selectedSlotId = slot.id
    self.activeCategory = slot.slotType
    self.viewMode = "parts"
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.hoveredCatalogDef = nil
    self.hoveredUnequip = false
    self.selectedPartIndex = 1
    local defs = ModulesData.getByCategory(slot.slotType)
    if slot.module then
        for i, d in ipairs(defs) do
            if d.id == slot.module.defId then
                self.selectedPartIndex = i
                break
            end
        end
    end
    self.simCache = nil
    Sfx.play("ui_click")
end

function ArmoryUI:_stepSlot(inv, dir)
    local slots = inv.slots or {}
    if #slots == 0 then return end
    local curIdx = 1
    for i, s in ipairs(slots) do
        if s.id == self.selectedSlotId then
            curIdx = i
            break
        end
    end
    local nextIdx = ((curIdx - 1 + (dir < 0 and -1 or 1)) % #slots) + 1
    local nextSlot = slots[nextIdx]
    self.selectedSlotId = nextSlot.id
    self.activeCategory = nextSlot.slotType
    self.catalogScroll = 0
    self.catalogScrollTarget = 0
    self._wheelScrollCooldown = 0
    self._autoScrollHoveredKey = nil
    self.hoveredCatalogDef = nil
    self.hoveredUnequip = false
    self.selectedPartIndex = 1
    self.simCache = nil
    Sfx.play("ui_hover")
end

function ArmoryUI:addRegion(x, y, w, h, action)
    self.hitRegions[#self.hitRegions + 1] = {
        x = x,
        y = y,
        w = w,
        h = h,
        action = action,
        space = self._activeRegionSpace or "screen",
    }
end

function ArmoryUI:_updateTransforms(dt)
    local vw, vh = Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT
    local mx = self.mouseX or (vw * 0.5)
    local my = self.mouseY or (vh * 0.5)
    local nx = Theme.clamp((mx / vw) * 2 - 1, -1, 1)
    local ny = Theme.clamp((my / vh) * 2 - 1, -1, 1)
    self.targetParallaxX = -nx
    self.targetParallaxY = -ny

    if dt and dt > 0 then
        self.parallaxX = Theme.expLerp(self.parallaxX, self.targetParallaxX, 6.0, dt)
        self.parallaxY = Theme.expLerp(self.parallaxY, self.targetParallaxY, 6.0, dt)
    end

    local pad = 6
    local leftHover = (not self.exitModal) and pointInRect(mx, my,
        LEFT_PANEL_RECT.x - pad, LEFT_PANEL_RECT.y - pad,
        LEFT_PANEL_RECT.w + pad * 2, LEFT_PANEL_RECT.h + pad * 2)
    local rightHover = (not self.exitModal) and pointInRect(mx, my,
        RIGHT_PANEL_RECT.x - pad, RIGHT_PANEL_RECT.y - pad,
        RIGHT_PANEL_RECT.w + pad * 2, RIGHT_PANEL_RECT.h + pad * 2)

    local targetL = leftHover and 1 or 0
    local targetR = rightHover and 1 or 0
    local targetLocLX, targetLocLY = 0, 0
    if leftHover then
        targetLocLX = Theme.clamp(((mx - LEFT_PANEL_RECT.x) / LEFT_PANEL_RECT.w) * 2 - 1, -1, 1)
        targetLocLY = Theme.clamp(((my - LEFT_PANEL_RECT.y) / LEFT_PANEL_RECT.h) * 2 - 1, -1, 1)
    end
    local targetLocRX, targetLocRY = 0, 0
    if rightHover then
        targetLocRX = Theme.clamp(((mx - RIGHT_PANEL_RECT.x) / RIGHT_PANEL_RECT.w) * 2 - 1, -1, 1)
        targetLocRY = Theme.clamp(((my - RIGHT_PANEL_RECT.y) / RIGHT_PANEL_RECT.h) * 2 - 1, -1, 1)
    end

    if dt and dt > 0 then
        self.panelHoverMix.left = Theme.expLerp(self.panelHoverMix.left or 0, targetL, 10.0, dt)
        self.panelHoverMix.right = Theme.expLerp(self.panelHoverMix.right or 0, targetR, 10.0, dt)
        self.panelLocalCursor.left[1] = Theme.expLerp(self.panelLocalCursor.left[1] or 0, targetLocLX, 9.0, dt)
        self.panelLocalCursor.left[2] = Theme.expLerp(self.panelLocalCursor.left[2] or 0, targetLocLY, 9.0, dt)
        self.panelLocalCursor.right[1] = Theme.expLerp(self.panelLocalCursor.right[1] or 0, targetLocRX, 9.0, dt)
        self.panelLocalCursor.right[2] = Theme.expLerp(self.panelLocalCursor.right[2] or 0, targetLocRY, 9.0, dt)
    end

    local introP = Theme.clamp((self.openTime or 0) / math.max(0.01, ArmoryFX.CONFIG.introDuration), 0, 1)
    self.panelTransforms.left = ArmoryFX.computePanelTransform("left", LEFT_PANEL_RECT, {
        hoverMix = self.panelHoverMix.left or 0,
        introP = introP,
        parallaxX = self.parallaxX,
        parallaxY = self.parallaxY,
        localNx = self.panelLocalCursor.left[1] or 0,
        localNy = self.panelLocalCursor.left[2] or 0,
    })
    self.panelTransforms.right = ArmoryFX.computePanelTransform("right", RIGHT_PANEL_RECT, {
        hoverMix = self.panelHoverMix.right or 0,
        introP = introP,
        parallaxX = self.parallaxX,
        parallaxY = self.parallaxY,
        localNx = self.panelLocalCursor.right[1] or 0,
        localNy = self.panelLocalCursor.right[2] or 0,
    })
end

function ArmoryUI:_itemHover(key, isHovered)
    if isHovered then
        self._hoveredItemKeys[key] = true
    end
    local v = self.itemHoverMix[key]
    if v == nil then
        return isHovered and 1 or 0
    end
    return v
end

function ArmoryUI:_getStaticFrame()
    if self.staticFrame then
        return self.staticFrame
    end
    local neutralOpts = {
        hoverMix = 0,
        introP = 1,
        parallaxX = 0,
        parallaxY = 0,
        localNx = 0,
        localNy = 0,
    }
    local tLeft = ArmoryFX.computePanelTransform("left", LEFT_PANEL_RECT, neutralOpts)
    local tRight = ArmoryFX.computePanelTransform("right", RIGHT_PANEL_RECT, neutralOpts)

    local lineGap = 8
    local topLineVY = LEFT_PANEL_RECT.y - lineGap
    local botLineVY = LEFT_PANEL_RECT.y + LEFT_PANEL_RECT.h + lineGap

    local lt0x, lt0y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x, topLineVY)
    local lt1x, lt1y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x + LEFT_PANEL_RECT.w, topLineVY)
    local rt0x, rt0y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x, topLineVY)
    local rt1x, rt1y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w, topLineVY)

    local lb0x, lb0y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x, botLineVY)
    local lb1x, lb1y = ArmoryFX.projectPoint(tLeft, LEFT_PANEL_RECT.x + LEFT_PANEL_RECT.w, botLineVY)
    local rb0x, rb0y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x, botLineVY)
    local rb1x, rb1y = ArmoryFX.projectPoint(tRight, RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w, botLineVY)

    local midTopY = math.floor((lt1y + rt0y) * 0.5) + 0.5
    local dyLT = midTopY - lt1y
    local dyRT = midTopY - rt0y
    local topPts = { lt0x, lt0y + dyLT, lt1x, midTopY, rt0x, midTopY, rt1x, rt1y + dyRT }

    local midBotY = math.floor((lb1y + rb0y) * 0.5) + 0.5
    local dyLB = midBotY - lb1y
    local dyRB = midBotY - rb0y
    local botPts = { lb0x, lb0y + dyLB, lb1x, midBotY, rb0x, midBotY, rb1x, rb1y + dyRB }

    self.staticFrame = {
        leftTransform = tLeft,
        rightTransform = tRight,
        topLineVY = topLineVY,
        botLineVY = botLineVY,
        midTopY = midTopY,
        midBotY = midBotY,
        leftInnerX = lt1x,
        rightInnerX = rt0x,
        leftTopSlope = (lt1y - lt0y) / (lt1x - lt0x),
        rightTopSlope = (rt1y - rt0y) / (rt1x - rt0x),
        rightBotSlope = (rb1y - rb0y) / (rb1x - rb0x),
        topPts = topPts,
        botPts = botPts,
    }
    return self.staticFrame
end

function ArmoryUI:_screenToPanel(space, sx, sy)
    if space == "left" and self.panelTransforms.left and self._frostedActive then
        return ArmoryFX.unprojectPoint(self.panelTransforms.left, sx, sy)
    elseif space == "right" and self.panelTransforms.right and self._frostedActive then
        return ArmoryFX.unprojectPoint(self.panelTransforms.right, sx, sy)
    elseif space == "rightStatic" and self._frostedActive then
        return ArmoryFX.unprojectPoint(self:_getStaticFrame().rightTransform, sx, sy)
    end
    return sx, sy
end

function ArmoryUI:_applyListScissor(listX, listY, listW, listH, padX, padY)
    local g = love.graphics
    padX = padX or 0
    padY = padY or 0
    if self._activeCanvasTransform then
        local ct = self._activeCanvasTransform
        g.intersectScissor(
            (listX - padX - ct.ox) * ct.scale,
            (listY - padY - ct.oy) * ct.scale,
            (listW + padX * 2) * ct.scale,
            (listH + padY * 2) * ct.scale
        )
    else
        local sx, sy, sw, sh = Display.virtualRectToWindow(listX - padX, listY - padY, listW + padX * 2, listH + padY * 2)
        g.intersectScissor(sx, sy, sw, sh)
    end
end

function ArmoryUI:_ensureHoveredVisible(scrollKey, targetKey, maxScroll, listY, listH, itemY, itemH, itemKey)
    if (self._wheelScrollCooldown or 0) > 0 or (maxScroll or 0) <= 0 then
        return
    end
    local curScroll = self[scrollKey] or 0
    local overflowTop = listY - itemY
    local overflowBot = (itemY + itemH) - (listY + listH)
    if overflowTop > 0.05 then
        self[targetKey] = Theme.clamp(curScroll - overflowTop, 0, maxScroll)
    elseif overflowBot > 0.05 then
        self[targetKey] = Theme.clamp(curScroll + overflowBot, 0, maxScroll)
    elseif self._autoScrollHoveredKey ~= itemKey then
        self[targetKey] = curScroll
    end
    self._autoScrollHoveredKey = itemKey
end

function ArmoryUI:getBackgroundParallax()
    local cfg = ArmoryFX.CONFIG
    return (self.parallaxX or 0) * cfg.bgParallaxX, (self.parallaxY or 0) * cfg.bgParallaxY
end

function ArmoryUI:beginBackdropCapture(vpW, vpH)
    if not self.fx then return false end
    local canvas = self.fx:ensureBackdropCanvas(vpW, vpH)
    if not canvas then return false end
    local g = love.graphics
    g.push("all")
    g.setCanvas(canvas)
    g.origin()
    g.setScissor()
    g.clear(0.010, 0.018, 0.040, 1)
    self._backdropCaptured = true
    return true
end

function ArmoryUI:endBackdropCapture()
    if self._backdropCaptured then
        love.graphics.pop()
    end
end

function ArmoryUI:update(dt)
    if dt and dt > 0 then
        self.time = self.time + dt
        self.openTime = self.openTime + dt
        self._wheelScrollCooldown = math.max(0, (self._wheelScrollCooldown or 0) - dt)
        self:_updateTransforms(dt)

        local targetProgress = (self.viewMode == "techtree") and 1 or 0
        local curProgress = self.techTreeProgress or 0
        local rate = dt / 0.42
        if curProgress < targetProgress then
            curProgress = math.min(targetProgress, curProgress + rate)
        elseif curProgress > targetProgress then
            curProgress = math.max(targetProgress, curProgress - rate)
        end
        self.techTreeProgress = curProgress
        self.techTreeMix = Theme.easeInCubic(curProgress)
        if self.techTreeUI then
            local ch = ChassisData.list[self.chassisIndex] or ChassisData.getUnlockedDefault()
            self.techTreeUI:update(dt, ch and ch.id or ChassisData.DEFAULT_ID, self.viewMode == "techtree" and not self.exitModal)
        end

        for _, pair in ipairs({
            { "slotScroll", "slotScrollTarget", "slotMaxScroll" },
            { "catalogScroll", "catalogScrollTarget", "catalogMaxScroll" },
        }) do
            local sKey, tKey, mKey = pair[1], pair[2], pair[3]
            local maxS = self[mKey] or 0
            local target = Theme.clamp(self[tKey] or 0, 0, maxS)
            self[tKey] = target
            local cur = self[sKey] or 0
            if math.abs(target - cur) <= 0.35 then
                self[sKey] = target
            else
                self[sKey] = Theme.clamp(Theme.expLerp(cur, target, 24, dt), 0, maxS)
            end
        end

        local hovered = self._hoveredItemKeys or {}
        for k in pairs(hovered) do
            local cur = self.itemHoverMix[k] or 0
            self.itemHoverMix[k] = Theme.expLerp(cur, 1, 15, dt)
        end
        for k, cur in pairs(self.itemHoverMix) do
            if not hovered[k] then
                local nxt = Theme.expLerp(cur, 0, 11, dt)
                if nxt < 0.002 then
                    self.itemHoverMix[k] = nil
                else
                    self.itemHoverMix[k] = nxt
                end
            end
        end
    end
end

function ArmoryUI:_buildCatalogModules()
    return ModulesData.getByCategory(self.activeCategory)
end

function ArmoryUI:_extractMetrics(inv, build)
    local weaponCount = 0
    local fireRate = 0
    local totalSockets = 0

    for _, slot in ipairs(inv.slots or {}) do
        local mod = slot.module
        if mod and mod.def then
            totalSockets = totalSockets + (mod.maxSockets or mod.def.maxSockets or 0)
            if Inventory.isWeaponModule(mod) then
                weaponCount = weaponCount + 1
                local iv = mod.def.fireInterval or 0
                if iv > 0 then fireRate = fireRate + 1 / iv end
            end
        end
    end
    if build and build.weaponModules then
        weaponCount = #build.weaponModules
        fireRate = 0
        for _, mCfg in ipairs(build.weaponModules) do
            local iv = mCfg.fireInterval or 0
            if iv > 0 then
                fireRate = fireRate + 1 / iv
            end
        end
    end

    local continuousDrain = (build.thrustBatteryCost or 0) + (build.shieldRegenBatteryCost or 0) + (build.passiveBatteryDrain or 0)
    local recharge = build.batteryRecharge or 0
    return {
        maxHull = build.maxHull or 0,
        maxArmor = build.maxArmor or 0,
        maxShield = build.maxShield or 0,
        shieldRegen = build.shieldRegen or 0,
        shieldRegenDelay = build.shieldRegenDelay or Inventory.BASE_SHIELD_REGEN_DELAY,
        weaponCount = weaponCount,
        fireRate = fireRate,
        maxDps = Inventory.computeBuildDps(build),
        maxWeaponBatteryCost = build.maxWeaponBatteryCost or 0,
        totalSockets = totalSockets,
        maxSpeed = build.maxSpeed or 0,
        boostSpeed = build.boostSpeed or 0,
        boostDuration = build.boostDuration or 0,
        turnSpeed = build.turnSpeed or 0,
        brake = build.brake or 0,
        thrust = build.thrust or 0,
        totalMaxBattery = build.maxBattery or 0,
        batteryReserve = build.batteryReserve or 0,
        usableMaxBattery = (build.usableMaxBattery ~= nil) and build.usableMaxBattery or math.max(0, (build.maxBattery or 0) - (build.batteryReserve or 0)),
        maxBattery = (build.usableMaxBattery ~= nil) and build.usableMaxBattery or (build.maxBattery or 0),
        batteryRecharge = recharge,
        boostCost = build.boostCost or 0,
        continuousDrain = continuousDrain,
        netSupply = recharge - continuousDrain,
        peakCost = build.maxSingleActionBatteryCost or 0,
        totalWeight = build.totalWeight or 0,
        chassisWeight = build.chassisWeight or 0,
        weightStatus = build.weightStatus or "normal",
        weightPct = build.weightPct or 0,
        weightWarnLimit = build.weightWarnLimit or 0,
        weightMaxLimit = build.weightMaxLimit or 0,
        overloadExcessPct = build.overloadExcessPct or 0,
        overloadPenalty = build.overloadPenalty or 0,
        overloadPenaltyPct = build.overloadPenaltyPct or 0,
        usedSlots = inv:equippedSlotCount(),
        totalSlots = inv:totalSlotCount(),
    }
end

function ArmoryUI:_computeCompareMetrics(activeInv)
    if self.viewMode ~= "parts" then return nil end
    local ch = activeInv.chassis or ChassisData.get(activeInv.chassisId)
    if ch and ch.locked then return nil end

    local selectedSlot = self.selectedSlotId and activeInv:getSlot(self.selectedSlotId) or nil
    if not selectedSlot then return nil end

    local simMode, simTargetDef = nil, nil
    if self.hoveredUnequip and selectedSlot.module then
        simMode = "unequip"
    elseif self.hoveredCatalogDef and self.hoveredCatalogDef.category == selectedSlot.slotType then
        local currentDefId = selectedSlot.module and selectedSlot.module.defId or nil
        if currentDefId ~= self.hoveredCatalogDef.id then
            simMode = "equip"
            simTargetDef = self.hoveredCatalogDef
        end
    end

    if not simMode then
        return nil
    end

    local sigParts = { tostring(activeInv.chassisId or "") }
    for _, slot in ipairs(activeInv.slots or {}) do
        sigParts[#sigParts + 1] = slot.id .. "=" .. tostring(slot.module and slot.module.defId or "")
    end
    local simKey = simMode .. ":" .. selectedSlot.id .. ":" .. tostring(simTargetDef and simTargetDef.id or "none")
    local fullKey = table.concat(sigParts, ";") .. "|" .. simKey

    if self.simCache and self.simCache.key == fullKey then
        return self.simCache.metrics
    end

    local simInv = activeInv:clone()
    if simMode == "unequip" then
        simInv:unequipModule(selectedSlot.id)
    else
        simInv:equipModule(selectedSlot.id, simTargetDef.id)
    end
    local simBuild = simInv:computeBuild(false)
    local metrics = self:_extractMetrics(simInv, simBuild)
    self.simCache = { key = fullKey, metrics = metrics }
    return metrics
end

function ArmoryUI:_drawHeader(inv, fonts, width, isValid)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local sf = self:_getStaticFrame()

    -- Static concave top divider line & glowing corner joint nodes
    Theme.setColor(P.railLine, 0.28)
    g.setLineWidth(1)
    g.line((table.unpack or unpack)(sf.topPts))
    if m and m.lightMeshes and m.lightMeshes.flareHalo then
        g.setBlendMode("add")
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.leftInnerX, sf.midTopY, 5, 5, 0.48)
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.rightInnerX, sf.midTopY, 5, 5, 0.48)
        g.setBlendMode("alpha")
    end
    Theme.setColor(P.iceWhite, 0.88)
    g.circle("fill", sf.leftInnerX, sf.midTopY, 1.4)
    g.circle("fill", sf.rightInnerX, sf.midTopY, 1.4)

    -- Tilted top-left ARMORY title aligned with the top-left panel slope
    do
        local fTitle = self.localFonts.title21
        local titleText = "ARMORY"
        local titleW = fTitle:getWidth(titleText) + 8
        local titleH = fTitle:getHeight()
        local titleX = LEFT_PANEL_RECT.x
        local titleY = sf.topLineVY - 8 - titleH

        local function drawHeaderTitleContent()
            g.setFont(fTitle)
            Theme.setColor(P.iceWhite, 0.96)
            g.print(titleText, titleX, titleY)
        end

        if self._frostedActive and self.fx then
            local margin = 12
            local ox, oy = titleX - margin, titleY - margin
            local cw, ch = titleW + margin * 2, titleH + margin * 2
            local canvas, pScale = self.fx:ensureAuxCanvas("headerTitleCanvas", cw, ch)
            if canvas then
                g.push("all")
                g.setCanvas(canvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(-ox, -oy)
                drawHeaderTitleContent()
                g.pop()
                self.fx:drawPerspectiveCanvas(sf.leftTransform, canvas, ox, oy, cw, ch, 1)
            else
                drawHeaderTitleContent()
            end
        else
            g.push()
            g.translate(titleX, titleY + titleH)
            g.shear(0, sf.leftTopSlope)
            g.translate(-titleX, -(titleY + titleH))
            drawHeaderTitleContent()
            g.pop()
        end
    end

    -- Tilted Save & Exit CTA aligned with the top-right panel slope
    local exitW, exitH = 168, 32
    local exitX = RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w - exitW
    local exitY = sf.topLineVY - 6 - exitH

    local function drawExitButtonContent(hmExit)
        local pushedExit = pushItemTransform(exitX, exitY, exitW, exitH, hmExit, { scaleAmp = 0.036 })
        if isValid then
            if m and m.sortieWash then
                Theme.drawGradientRect(m.sortieWash, exitX, exitY, exitW, exitH, Theme.lerp(0.92, 1.30, hmExit))
            end
            Theme.setColor(hmExit > 0.2 and P.iceWhite or P.iceBright, Theme.lerp(0.72, 0.98, hmExit))
            g.setLineWidth(1)
            g.rectangle("line", exitX + 0.5, exitY + 0.5, exitW - 1, exitH - 1, 2, 2)
            Theme.setColor(P.iceWhite, 0.98)
            g.rectangle("fill", exitX, exitY, 3, exitH)
            if m and m.lightMeshes then
                Theme.drawMenuLightFlare(m.lightMeshes, exitX + 1.5, exitY + exitH * 0.5, {
                    haloRx = 14, haloRy = 14, outerAlpha = 0.34 + 0.26 * hmExit,
                    innerRx = 6, innerRy = 8, innerAlpha = 0.50 + 0.25 * hmExit,
                    coreRx = 2.6, coreRy = 3.5, coreAlpha = 0.72 + 0.22 * hmExit,
                    horizW = 24, horizH = 2.0, horizAlpha = 0.36 + 0.26 * hmExit,
                    vertW = 2.0, vertH = 26, vertAlpha = 0.52 + 0.25 * hmExit,
                })
            end
        else
            if m and m.dangerWash then
                Theme.drawGradientRect(m.dangerWash, exitX, exitY, exitW, exitH, Theme.lerp(0.95, 1.25, hmExit))
            end
            Theme.setColor(c.dangerBright, Theme.lerp(0.78, 0.98, hmExit))
            g.setLineWidth(1)
            g.rectangle("line", exitX + 0.5, exitY + 0.5, exitW - 1, exitH - 1, 2, 2)
            Theme.setColor(c.dangerBright, 0.98)
            g.rectangle("fill", exitX, exitY, 3, exitH)
        end
        g.setFont(fSpec)
        Theme.setColor(isValid and P.iceWhite or c.dangerSelectedText, 1)
        local exitLabel = isValid and I18n.t("armory.btn.saveExit") or I18n.t("armory.btn.cannotSortie")
        g.printf(exitLabel, exitX + 4, exitY + math.floor((exitH - fSpec:getHeight()) * 0.5), exitW - 4, "center")
        if pushedExit then g.pop() end
    end

    if self._frostedActive and self.fx then
        local mx, my = self:_screenToPanel("rightStatic", self.mouseX, self.mouseY)
        local hoverExit = (not self.exitModal) and pointInRect(mx, my, exitX, exitY, exitW, exitH)
        local hmExit = self:_itemHover("btn:exit", hoverExit)

        local margin = 20
        local ox, oy = exitX - margin, exitY - margin
        local cw, ch = exitW + margin * 2, exitH + margin * 2
        local canvas, pScale = self.fx:ensureAuxCanvas("headerActionCanvas", cw, ch)
        if canvas then
            g.push("all")
            g.setCanvas(canvas)
            g.origin()
            g.setScissor()
            g.clear(0, 0, 0, 0)
            g.scale(pScale, pScale)
            g.translate(-ox, -oy)
            drawExitButtonContent(hmExit)
            g.pop()
            self.fx:drawPerspectiveCanvas(sf.rightTransform, canvas, ox, oy, cw, ch, 1)
        else
            drawExitButtonContent(hmExit)
        end

        local prevSpace = self._activeRegionSpace
        self._activeRegionSpace = "rightStatic"
        self:addRegion(exitX, exitY, exitW, exitH, { type = "saveAndExit" })
        self._activeRegionSpace = prevSpace
    else
        local hoverExit = (not self.exitModal) and pointInRect(self._drawMouseX, self._drawMouseY, exitX, exitY, exitW, exitH)
        local hmExit = self:_itemHover("btn:exit", hoverExit)
        g.push()
        g.translate(exitX + exitW, exitY + exitH)
        g.shear(0, sf.rightTopSlope)
        g.translate(-(exitX + exitW), -(exitY + exitH))
        drawExitButtonContent(hmExit)
        g.pop()
        self:addRegion(exitX, exitY, exitW, exitH, { type = "saveAndExit" })
    end

    -- Top-center Dual Mode Tabs ([ ASSEMBLY ] | [ TECH TREE ]) aligned along midTopY
    do
        local isTech = (self.viewMode == "techtree")
        local unlockedCnt = self.techTree and inv and self.techTree:getUnlockedCount(inv.chassisId) or 0
        local techLabel = I18n.t("armory.tab.techTree")
        if unlockedCnt > 0 then
            techLabel = string.format("%s  ◈ %d", techLabel, unlockedCnt)
        end
        local tabs = {
            { id = "assembly", mode = self.lastAssemblyMode or "overview", label = I18n.t("armory.tab.assembly"), active = not isTech },
            { id = "techtree", mode = "techtree", label = techLabel, active = isTech },
        }
        g.setFont(fSpec)
        local tabH = 28
        local tabGap = 10
        local totalTabW = 0
        for i, tab in ipairs(tabs) do
            tab.w = math.max(134, fSpec:getWidth(tab.label) + 32)
            totalTabW = totalTabW + tab.w + (i < #tabs and tabGap or 0)
        end
        local centerMidX = (sf.leftInnerX + sf.rightInnerX) * 0.5
        local curTabX = math.floor(centerMidX - totalTabW * 0.5)
        local tabY = math.floor(sf.midTopY - tabH - 6)

        for _, tab in ipairs(tabs) do
            local hover = (not self.exitModal) and pointInRect(self._drawMouseX, self._drawMouseY, curTabX, tabY, tab.w, tabH)
            local hm = self:_itemHover("tab:" .. tab.id, hover)
            local pushed = pushItemTransform(curTabX, tabY, tab.w, tabH, hm, { scaleAmp = 0.032 })

            if tab.active then
                if m and m.sortieWash then
                    Theme.drawGradientRect(m.sortieWash, curTabX, tabY, tab.w, tabH, Theme.lerp(0.95, 1.25, hm))
                else
                    g.setColor(P.plateLeft[1], P.plateLeft[2], P.plateLeft[3], 0.88)
                    g.rectangle("fill", curTabX, tabY, tab.w, tabH, 2, 2)
                end
                Theme.setColor(P.iceWhite, Theme.lerp(0.82, 0.98, hm))
            else
                g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], Theme.lerp(0.68, 0.88, hm))
                g.rectangle("fill", curTabX, tabY, tab.w, tabH, 2, 2)
                Theme.setColor(hm > 0.2 and P.iceBright or P.railLine, Theme.lerp(0.32, 0.78, hm))
            end

            g.setLineWidth(1)
            g.rectangle("line", curTabX + 0.5, tabY + 0.5, tab.w - 1, tabH - 1, 2, 2)

            if tab.active then
                Theme.setColor(P.iceWhite, 0.98)
                g.rectangle("fill", curTabX, tabY, 3, tabH)
                if m and m.lightMeshes then
                    Theme.drawMenuLightFlare(m.lightMeshes, curTabX + 1.5, tabY + tabH * 0.5, {
                        haloRx = 12, haloRy = 12, outerAlpha = 0.34,
                        innerRx = 5, innerRy = 6, innerAlpha = 0.50,
                        coreRx = 2.2, coreRy = 2.8, coreAlpha = 0.75,
                        horizW = 20, horizH = 1.6, horizAlpha = 0.36,
                        vertW = 1.6, vertH = 22, vertAlpha = 0.48,
                    })
                end
            end

            g.setFont(fSpec)
            Theme.setColor(tab.active and P.iceWhite or (hm > 0.2 and P.iceBright or c.textMuted), tab.active and 1 or 0.92)
            g.printf(tab.label, curTabX + 3, tabY + math.floor((tabH - fSpec:getHeight()) * 0.5), tab.w - 3, "center")

            if pushed then g.pop() end
            self:addRegion(curTabX, tabY, tab.w, tabH, { type = "switchModeTab", mode = tab.mode })
            curTabX = curTabX + tab.w + tabGap
        end

        -- Compact centered chassis switcher visible while inside Tech Tree
        local progress = self.techTreeProgress or 0
        if progress > 0.35 and inv then
            local swAlpha = Theme.smoothstep(0.35, 0.92, progress)
            local ch = inv.chassis or ChassisData.get(inv.chassisId)
            local swW, swH = 310, 28
            local swX = math.floor(centerMidX - swW * 0.5)
            local swY = math.floor(sf.midTopY + 10)
            local navW, navH = 24, 20
            local prevX = swX + 6
            local nextX = swX + swW - 6 - navW
            local navY = swY + math.floor((swH - navH) * 0.5)

            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.78 * swAlpha)
            g.rectangle("fill", swX, swY, swW, swH, 2, 2)
            Theme.setColor(P.iceGlow, 0.32 * swAlpha)
            g.setLineWidth(1)
            g.rectangle("line", swX + 0.5, swY + 0.5, swW - 1, swH - 1, 2, 2)

            for _, nav in ipairs({ { x = prevX, dir = -1 }, { x = nextX, dir = 1 } }) do
                local hover = (not self.exitModal) and pointInRect(self._drawMouseX, self._drawMouseY, nav.x, navY, navW, navH)
                local hmNav = self:_itemHover("techChassis" .. (nav.dir < 0 and "Prev" or "Next"), hover)
                local pushed = pushItemTransform(nav.x, navY, navW, navH, hmNav, { scaleAmp = 0.06 })
                if hmNav > 0.02 then
                    Theme.setColor(P.iceGlow, 0.25 * hmNav * swAlpha)
                    g.rectangle("fill", nav.x, navY, navW, navH, 2, 2)
                end
                Theme.setColor(hmNav > 0.2 and P.iceBright or P.iceGlow, Theme.lerp(0.32, 0.92, hmNav) * swAlpha)
                g.rectangle("line", nav.x + 0.5, navY + 0.5, navW - 1, navH - 1, 2, 2)
                Theme.setColor(P.iceWhite, 0.94 * swAlpha)
                g.setLineWidth(1.4)
                drawChevron(nav.x + navW * 0.5, navY + navH * 0.5, 4.0, nav.dir)
                if pushed then g.pop() end
                self:addRegion(nav.x, navY, navW, navH, { type = "switchChassis", dir = nav.dir })
            end

            local titleStr = string.format("%s · %s  (%02d/%02d)", ch.code or "STR", ChassisData.getName(ch), self.chassisIndex, #ChassisData.list)
            g.setFont(fMicro)
            Theme.setColor(ch.locked and c.textMuted or P.iceWhite, 0.95 * swAlpha)
            g.printf(titleStr, swX + navW + 10, swY + math.floor((swH - fMicro:getHeight()) * 0.5), swW - (navW + 10) * 2, "center")
        end
    end
end

function ArmoryUI:_getInspectedModuleDef(inv)
    local ch = inv and (inv.chassis or ChassisData.get(inv.chassisId)) or nil
    if ch and ch.locked then
        return nil
    end
    if self.viewMode == "parts" then
        local slot = self:_syncSlotSelection(inv)
        local inspectDef = self.hoveredCatalogDef
        if not inspectDef then
            local defs = ModulesData.getByCategory(slot and slot.slotType or self.activeCategory)
            local equippedDef = slot and slot.module and slot.module.def or nil
            if equippedDef then
                inspectDef = equippedDef
            elseif defs[self.selectedPartIndex] then
                inspectDef = defs[self.selectedPartIndex]
            else
                inspectDef = defs[1]
            end
        end
        return inspectDef
    end
    local inspectSlotId = self.hoveredSlotId or self.selectedSlotId
    local slot = inspectSlotId and inv:getSlot(inspectSlotId) or nil
    return slot and slot.module and slot.module.def or nil
end

function ArmoryUI:_drawCenterHangar(inv, summary, hangarAlpha)
    local a = hangarAlpha == nil and 1 or hangarAlpha
    if a <= 0.01 then return end
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13
    local cfg = ArmoryFX.CONFIG

    local cpx = (self.parallaxX or 0) * cfg.centerParallaxX
    local cpy = (self.parallaxY or 0) * cfg.centerParallaxY

    local sf = self:_getStaticFrame()
    local px, pw = 412, 440
    local py = math.floor(sf.midTopY + 8)
    local ph = math.floor(sf.midBotY - 8) - py
    local ch = inv.chassis or ChassisData.get(inv.chassisId)
    local shipCx = px + pw * 0.5
    local shipCy = math.floor(py + ph * 0.5)

    g.push("all")
    g.translate(cpx, cpy)

    -- Subtle corner rangefinder L-brackets framing the unobstructed hangar bay
    local br = 14
    Theme.setColor(P.iceGlow, 0.34 * a)
    g.setLineWidth(1.2)
    g.line(px, py + br, px, py, px + br, py)
    g.line(px + pw - br, py, px + pw, py, px + pw, py + br)
    g.line(px, py + ph - br, px, py + ph, px + br, py + ph)
    g.line(px + pw - br, py + ph, px + pw, py + ph, px + pw, py + ph - br)

    -- Top-left hangar telemetry stamp
    g.setFont(fMicro)
    Theme.setColor(P.iceBright, 0.86 * a)
    g.print(string.format("HANGAR BAY // %s", ch.code or "STR-01"), px + 10, py + 8)

    -- Ambient halo + AC6 calibration rings + TitleScreen dotted telemetry arc
    if m and m.centerHalo then
        Theme.drawRadialHalo(m.centerHalo, shipCx, shipCy, 215, 205, 0.92 * a)
    end

    g.setLineWidth(1)
    Theme.setColor(P.iceGlow, 0.18 * a)
    local ringSegs = 60
    for i = 0, ringSegs - 1 do
        local a0 = (i / ringSegs) * math.pi * 2
        local a1 = a0 + (math.pi * 2 / ringSegs) * 0.35
        g.arc("line", "open", shipCx, shipCy, 178, a0, a1)
    end
    Theme.setColor(P.railLine, 0.14 * a)
    g.circle("line", shipCx, shipCy, 140)

    -- Rotating dotted telemetry ring (cohesive with TitleScreen)
    local dotCount = 72
    local arcR = 160
    local rot = self.time * 0.045
    for i = 0, dotCount - 1 do
        local ang = (i / dotCount) * (math.pi * 2) + rot
        local cosA, sinA = math.cos(ang), math.sin(ang)
        if i % 6 == 0 then
            Theme.setColor(P.iceBright, 0.38 * a)
            g.circle("fill", shipCx + cosA * arcR, shipCy + sinA * arcR, 1.35)
        else
            Theme.setColor(P.railLine, 0.18 * a)
            g.circle("fill", shipCx + cosA * arcR, shipCy + sinA * arcR, 0.85)
        end
    end

    Theme.setColor(P.iceBright, 0.45 * a)
    g.line(shipCx, shipCy - 190, shipCx, shipCy - 180)
    g.line(shipCx, shipCy + 180, shipCx, shipCy + 190)
    g.line(shipCx - 190, shipCy, shipCx - 180, shipCy)
    g.line(shipCx + 180, shipCy, shipCx + 190, shipCy)

    -- Hand off ship silhouette to TechTreeUI as soon as techTreeProgress leaves 0
    if (self.techTreeProgress or 0) <= 0 then
        Ship.drawChassis(ch.id, shipCx, shipCy + 6, 0, 6.2, self.time, { locked = ch.locked })
    end

    if ch.locked then
        local bw, bh = 232, 34
        local bx, by = math.floor(shipCx - bw * 0.5), math.floor(shipCy - bh * 0.5)
        g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.90 * a)
        g.rectangle("fill", bx, by, bw, bh)
        Theme.setColor(P.iceGlow, 0.50 * a)
        g.setLineWidth(1)
        g.line(bx, by + 0.5, bx + bw, by + 0.5)
        Theme.setColor(P.railLine, 0.28 * a)
        g.line(bx, by + bh - 0.5, bx + bw, by + bh - 0.5)
        g.setFont(fSpec)
        Theme.setColor(P.iceBright, 0.96 * a)
        g.printf("LOCKED // ???", bx, by + math.floor((bh - fSpec:getHeight()) * 0.5), bw, "center")
    elseif a > 0.15 then
        -- Diegetic hardpoint callout pin for hovered or selected slot
        local focusSlotId = self.hoveredSlotId or self.selectedSlotId
        local focusSlot = focusSlotId and inv:getSlot(focusSlotId) or nil
        if focusSlot then
            local anchor = SHIP_CALLOUT_ANCHORS[focusSlot.slotType] or SHIP_CALLOUT_ANCHORS.primary_weapon
            local ax = shipCx + anchor.ox
            local ay = shipCy + anchor.oy
            local lx = shipCx + anchor.lx
            local ly = shipCy + anchor.ly
            local mod = focusSlot.module
            local def = mod and mod.def or nil
            local modName = (def and ModulesData.getName(def)) or "EMPTY"

            g.setFont(fMicro)
            local titleStr = string.format("[%s] %s", focusSlot.tag, ChassisData.getSlotLabel(focusSlot))
            local boxW = math.max(118, math.max(fMicro:getWidth(titleStr), fSpec:getWidth(modName)) + 18)
            local boxH = 38
            local bx = (anchor.align == "right") and (lx - boxW) or lx
            local by = ly - boxH * 0.5

            Theme.setColor(P.iceBright, 0.82 * a)
            g.setLineWidth(1.2)
            g.line(ax, ay, lx + (anchor.align == "right" and 12 or -12), ly, lx, ly)
            if m and m.lightMeshes then
                Theme.drawMenuLightFlare(m.lightMeshes, ax, ay, {
                    haloRx = 10, haloRy = 10, outerAlpha = 0.48 * a,
                    innerRx = 4.5, innerRy = 4.5, innerAlpha = 0.68 * a,
                    coreRx = 2.0, coreRy = 2.0, coreAlpha = 0.90 * a,
                    horizW = 20, horizH = 1.8, horizAlpha = 0.45 * a,
                    vertW = 1.8, vertH = 20, vertAlpha = 0.45 * a,
                })
            end
            Theme.setColor(P.iceWhite, 0.95 * a)
            drawDiamond(ax, ay, 3.0)

            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.86 * a)
            g.rectangle("fill", bx, by, boxW, boxH, 2, 2)
            Theme.setColor(P.iceBright, 0.68 * a)
            g.setLineWidth(1)
            g.rectangle("line", bx + 0.5, by + 0.5, boxW - 1, boxH - 1, 2, 2)
            Theme.setColor(P.iceWhite, 0.94 * a)
            g.rectangle("fill", anchor.align == "right" and (bx + boxW - 2.5) or bx, by, 2.5, boxH)

            g.setFont(fMicro)
            Theme.setColor(P.iceBright, 0.95 * a)
            g.print(titleStr, bx + 8, by + 4)
            g.setFont(fSpec)
            Theme.setColor(def and P.iceWhite or c.textMuted, 0.96 * a)
            g.print(modName, bx + 8, by + 19)
        end
    end

    -- Borderless translucent glass module description panel
    local inspectDef = self:_getInspectedModuleDef(inv)
    local desc = inspectDef and ModulesData.getDescription(inspectDef) or ""
    if inspectDef and desc ~= "" and a > 0.05 then
        local padX, padY = 18, 10
        local bw = pw
        local textW = bw - padX * 2
        local lines = nil
        if fSpec.getWrap then
            local _, wrapped = fSpec:getWrap(desc, textW)
            lines = wrapped
        end
        local lineCount = (lines and #lines > 0) and #lines or 1
        local titleH = fMicro:getHeight() + 6
        local bodyH = getWrappedTextHeight(fSpec, lineCount)
        local bh = math.max(56, padY * 2 + titleH + bodyH)
        local bx = px
        local by = py + ph - 6 - bh

        if self._frostedActive and self.fx then
            self.fx:drawBorderlessGlass(bx, by, bw, bh, cpx, cpy, a, 6)
        else
            g.setColor(P.plateDark[1], P.plateDark[2], P.plateDark[3], 0.56 * a)
            g.rectangle("fill", bx, by, bw, bh, 6, 6)
        end

        local startY = by + math.floor((bh - (titleH + bodyH)) * 0.5)
        g.setFont(fMicro)
        Theme.setColor(P.iceBright, 0.86 * a)
        g.print(ModulesData.getName(inspectDef), bx + padX, startY)

        g.setFont(fSpec)
        Theme.setColor(P.iceWhite, 0.94 * a)
        g.printf(desc, bx + padX, startY + titleH, textW, "left")
    end

    g.pop()
end

function ArmoryUI:_drawFooter(inv, width)
    local g = love.graphics
    local c = Theme.colors
    local m = self.meshes
    local fMicro = self.localFonts.micro10
    local sf = self:_getStaticFrame()

    -- Static concave bottom divider line & glowing corner joint nodes
    Theme.setColor(P.railLine, 0.28)
    g.setLineWidth(1)
    g.line((table.unpack or unpack)(sf.botPts))
    if m and m.lightMeshes and m.lightMeshes.flareHalo then
        g.setBlendMode("add")
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.leftInnerX, sf.midBotY, 4.5, 4.5, 0.48)
        Theme.drawRadialHalo(m.lightMeshes.flareHalo, sf.rightInnerX, sf.midBotY, 4.5, 4.5, 0.48)
        g.setBlendMode("alpha")
    end
    Theme.setColor(P.iceWhite, 0.86)
    g.circle("fill", sf.leftInnerX, sf.midBotY, 1.35)
    g.circle("fill", sf.rightInnerX, sf.midBotY, 1.35)

    local guides
    if self.viewMode == "techtree" then
        guides = {
            { key = "LMB", label = I18n.t("techTree.guide.hold") },
            { key = "DRAG", label = I18n.t("techTree.guide.pan") },
            { key = "WHEEL", label = I18n.t("techTree.guide.zoom") },
            { key = "F", label = I18n.t("techTree.guide.fit") },
            { key = "C", label = I18n.t("armory.guide.assembly") },
            { key = "ESC", label = I18n.t("armory.guide.back") },
        }
    elseif self.viewMode == "parts" then
        guides = {
            { key = "LMB", label = I18n.t("armory.guide.equip") },
            { key = "RMB/ESC", label = I18n.t("armory.guide.back") },
            { key = "TAB", label = I18n.t("armory.guide.spec") },
            { key = "C", label = I18n.t("armory.guide.techTree") },
        }
    else
        guides = {
            { key = "LMB", label = I18n.t("armory.guide.openSlot") },
            { key = "RMB", label = I18n.t("armory.guide.unequip") },
            { key = "TAB", label = I18n.t("armory.guide.spec") },
            { key = "C", label = I18n.t("armory.guide.techTree") },
            { key = "ESC", label = I18n.t("armory.guide.exit") },
        }
    end

    local totalW = 0
    for i, item in ipairs(guides) do
        local kw = math.max(22, fMicro:getWidth(item.key) + 10)
        local lw = fMicro:getWidth(item.label)
        item.kw = kw
        item.lw = lw
        totalW = totalW + kw + 5 + lw + (i < #guides and 14 or 0)
    end

    local rightEdge = RIGHT_PANEL_RECT.x + RIGHT_PANEL_RECT.w
    local gx0 = rightEdge - totalW
    local ky = sf.botLineVY + 6

    local function drawGuidesContent()
        local gx = gx0
        for _, item in ipairs(guides) do
            drawKeycap(gx, ky, item.kw, 16, item.key, fMicro, 0.92)
            g.setFont(fMicro)
            Theme.setColor(c.textMuted, 0.90)
            g.print(item.label, gx + item.kw + 5, ky + math.floor((16 - fMicro:getHeight()) * 0.5))
            gx = gx + item.kw + 5 + item.lw + 14
        end
    end

    if self._frostedActive and self.fx then
        local margin = 12
        local ox = math.min(RIGHT_PANEL_RECT.x, gx0) - margin
        local oy = ky - margin
        local cw = rightEdge - ox + margin
        local ch = 16 + margin * 2
        local canvas, pScale = self.fx:ensureAuxCanvas("footerGuideCanvas", cw, ch)
        if canvas then
            g.push("all")
            g.setCanvas(canvas)
            g.origin()
            g.setScissor()
            g.clear(0, 0, 0, 0)
            g.scale(pScale, pScale)
            g.translate(-ox, -oy)
            drawGuidesContent()
            g.pop()
            self.fx:drawPerspectiveCanvas(sf.rightTransform, canvas, ox, oy, cw, ch, 1)
        else
            drawGuidesContent()
        end
    else
        g.push()
        g.translate(rightEdge, ky)
        g.shear(0, sf.rightBotSlope)
        g.translate(-rightEdge, -ky)
        drawGuidesContent()
        g.pop()
    end
end

function ArmoryUI:_drawExitModal(width, height)
    if not self.exitModal then return end
    local g = love.graphics
    local c = Theme.colors
    local fSpec = self.localFonts.spec12
    local fRow = self.localFonts.row13
    local ox, oy, ow, oh = Display.virtualOverscanBounds()

    g.setColor(0.01, 0.015, 0.03, 0.80)
    g.rectangle("fill", math.min(0, ox), math.min(0, oy), math.max(width, ow), math.max(height, oh))

    local mw, mh = 520, 248
    local mx = math.floor((width - mw) * 0.5)
    local my = math.floor((height - mh) * 0.5)

    g.setColor(0.035, 0.025, 0.042, 0.96)
    g.rectangle("fill", mx, my, mw, mh)
    Theme.setColor(c.dangerBright, 0.90)
    g.setLineWidth(1.5)
    g.line(mx, my + 0.5, mx + mw, my + 0.5)
    Theme.setColor(c.danger, 0.45)
    g.setLineWidth(1)
    g.line(mx, my + mh - 0.5, mx + mw, my + mh - 0.5)

    g.setColor(c.dangerBright[1], c.dangerBright[2], c.dangerBright[3], 0.95)
    drawWarningTriangle(mx + 30, my + 30, 8)

    g.setFont(fRow)
    Theme.setColor(c.dangerText, 1)
    g.print(I18n.t("armory.modal.title"), mx + 50, my + 21)

    g.setFont(fSpec)
    Theme.setColor(c.textPrimary, 0.94)
    local y = my + 62
    for i = 1, math.min(4, #(self.exitModal.warnings or {})) do
        g.print("· " .. self.exitModal.warnings[i].message, mx + 24, y)
        y = y + 24
    end

    local btnY = my + mh - 52
    local btnW = 216
    local stayX = mx + 26
    local revertX = mx + mw - btnW - 26

    local hoverStay = pointInRect(self._drawMouseX, self._drawMouseY, stayX, btnY, btnW, 34)
    local hmStay = self:_itemHover("btn:modalStay", hoverStay)
    local pushedStay = pushItemTransform(stayX, btnY, btnW, 34, hmStay, { scaleAmp = 0.032 })
    g.setColor(
        Theme.lerp(P.plateDark[1], P.plateLeft[1], hmStay),
        Theme.lerp(P.plateDark[2], P.plateLeft[2], hmStay),
        Theme.lerp(P.plateDark[3], P.plateLeft[3], hmStay),
        0.92
    )
    g.rectangle("fill", stayX, btnY, btnW, 34)
    Theme.setColor(hmStay > 0.2 and P.iceBright or P.iceGlow, 0.88)
    g.setLineWidth(1)
    g.rectangle("line", stayX + 0.5, btnY + 0.5, btnW - 1, 33)
    Theme.setColor(P.iceWhite, 0.96)
    g.rectangle("fill", stayX, btnY, 3, 34)
    g.setFont(fSpec)
    Theme.setColor(P.iceWhite, 1)
    g.printf(I18n.t("armory.modal.stay"), stayX, btnY + math.floor((34 - fSpec:getHeight()) * 0.5), btnW, "center")
    if pushedStay then g.pop() end
    self:addRegion(stayX, btnY, btnW, 34, { type = "modalStay" })

    local hoverRevert = pointInRect(self._drawMouseX, self._drawMouseY, revertX, btnY, btnW, 34)
    local hmRev = self:_itemHover("btn:modalRevert", hoverRevert)
    local pushedRev = pushItemTransform(revertX, btnY, btnW, 34, hmRev, { scaleAmp = 0.032 })
    Theme.setColor(hmRev > 0.2 and c.dangerSelectedBg or c.dangerBg, 0.96)
    g.rectangle("fill", revertX, btnY, btnW, 34)
    Theme.setColor(hmRev > 0.2 and c.dangerBright or c.dangerBorder, 0.92)
    g.setLineWidth(1)
    g.rectangle("line", revertX + 0.5, btnY + 0.5, btnW - 1, 33)
    Theme.setColor(c.dangerBright, 0.96)
    g.rectangle("fill", revertX, btnY, 3, 34)
    Theme.setColor(c.dangerSelectedText, 1)
    g.printf(I18n.t("armory.modal.revertExit"), revertX, btnY + math.floor((34 - fSpec:getHeight()) * 0.5), btnW, "center")
    if pushedRev then g.pop() end
    self:addRegion(revertX, btnY, btnW, 34, { type = "modalRevertExit" })
end

function ArmoryUI:draw(inv, fonts, width, height)
    self:_ensureFonts(fonts)
    local m = self:_ensureMeshes()
    self._hoveredItemKeys = {}
    self:_updateTransforms(0)

    local activeInv = self:activeInventory(inv)
    self:_syncSlotSelection(activeInv)
    local isValid, _, summary = activeInv:validateLoadout(false)
    local g = love.graphics
    self.hitRegions = {}

    local _, _, vpW, vpH = Display.viewportRect()
    local fxReady = self.fx ~= nil and self.fx:ensureReady(
        vpW, vpH,
        LEFT_PANEL_RECT.w, LEFT_PANEL_RECT.h,
        RIGHT_PANEL_RECT.w, RIGHT_PANEL_RECT.h
    )

    g.push("all")

    -- 1. Backdrop + Daemon X Machina technical grid + Gaussian blur pass
    if fxReady and self._backdropCaptured then
        g.push("all")
        g.setCanvas(self.fx.backdropCanvas)
        g.origin()
        g.setScissor()
        g.scale(vpW / width, vpH / height)
        self.fx:drawBackdropGrid(width, height, self.time, self.parallaxX, self.parallaxY, m.lightMeshes)
        g.pop()

        self.fx:blurBackdrop()

        g.push("all")
        g.setBlendMode("alpha")
        g.setColor(1, 1, 1, 1)
        g.draw(self.fx.backdropCanvas, 0, 0, 0, width / vpW, height / vpH)
        g.pop()
        self._backdropCaptured = false
    else
        self.fx:drawBackdropGrid(width, height, self.time, self.parallaxX, self.parallaxY, m.lightMeshes)
        if fxReady then
            g.push("all")
            g.setCanvas(self.fx.backdropCanvas)
            g.origin()
            g.setScissor()
            g.clear(0.010, 0.018, 0.040, 1)
            g.scale(vpW / width, vpH / height)
            self.fx:drawBackdropGrid(width, height, self.time, self.parallaxX, self.parallaxY, m.lightMeshes)
            g.pop()
            self.fx:blurBackdrop()
        end
    end

    -- 2. Center Hangar & Tech Tree transition layer
    self._frostedActive = fxReady
    local rawProgress = self.techTreeProgress or 0
    local easedT = self.techTreeMix or 0
    local assemblyAlpha = 1 - Theme.smoothstep(0.0, 0.58, rawProgress)

    if assemblyAlpha > 0.01 then
        self:_drawCenterHangar(activeInv, summary, assemblyAlpha)
    end

    if rawProgress > 0 and self.techTreeUI then
        local sf = self:_getStaticFrame()
        local hpy = math.floor(sf.midTopY + 8)
        local hph = math.floor(sf.midBotY - 8) - hpy
        local hangarShipX = 632 + (self.parallaxX or 0) * ArmoryFX.CONFIG.centerParallaxX
        local hangarShipY = math.floor(hpy + hph * 0.5) + 6 + (self.parallaxY or 0) * ArmoryFX.CONFIG.centerParallaxY
        self.techTreeUI:draw(
            activeInv,
            easedT,
            rawProgress,
            self.fx,
            fxReady,
            self.localFonts,
            m,
            self.parallaxX,
            self.parallaxY,
            self.panelTransforms.right,
            self.panelLocalCursor.right,
            hangarShipX,
            hangarShipY,
            sf,
            self.panelTransforms.left,
            self.panelLocalCursor.left
        )
    end

    -- 3. Tilted Frosted-Glass Side Panels (fade out smoothly when entering Tech Tree)
    if assemblyAlpha > 0.01 then
        if fxReady then
            local cfg = ArmoryFX.CONFIG
            local margin = cfg.canvasMargin
            local pScale = self.fx.panelCanvasScale or 1

            -- Left Wing Frosted Panes
            local tLeft = self.panelTransforms.left
            local curLeft = self.panelLocalCursor.left
            if self.viewMode == "parts" then
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_PARTS_LIST_RECT, curLeft, self.time, assemblyAlpha)
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_PARTS_SPEC_RECT, curLeft, self.time, assemblyAlpha)
            else
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_OVERVIEW_TOP_RECT, curLeft, self.time, assemblyAlpha)
                self.fx:drawPerspectiveGlassPane(tLeft, LEFT_OVERVIEW_BRIEF_RECT, curLeft, self.time, assemblyAlpha)
            end

            -- Left Wing UI Content -> Offscreen Canvas -> Perspective Composite
            do
                local ox = LEFT_PANEL_RECT.x - margin
                local oy = LEFT_PANEL_RECT.y - margin
                local cw = LEFT_PANEL_RECT.w + margin * 2
                local ch = LEFT_PANEL_RECT.h + margin * 2
                self._activeRegionSpace = "left"
                self._activeCanvasTransform = { ox = ox, oy = oy, scale = pScale }
                self._drawMouseX, self._drawMouseY = self:_screenToPanel("left", self.mouseX, self.mouseY)
                self._elevatedLeftCards = {}

                g.push("all")
                g.setCanvas(self.fx.leftCanvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(-ox, -oy)
                if self.viewMode == "parts" then
                    self:_drawPartSelectList(activeInv)
                    self:_drawPartSpecPanel(activeInv, summary)
                else
                    self:_drawOverviewLeft(activeInv, summary)
                    self:_drawOverviewBrief(activeInv, summary)
                end
                g.pop()

                self.fx:drawPerspectiveCanvas(tLeft, self.fx.leftCanvas, ox, oy, cw, ch, assemblyAlpha)

                if self._elevatedLeftCards and #self._elevatedLeftCards > 0 then
                    local elevList = self._elevatedLeftCards
                    table.sort(elevList, compareByHm)
                    local maxHm = elevList[#elevList].hm
                    self.fx:blurLeftCanvas(maxHm)

                    for _, e in ipairs(elevList) do
                        local sc = 1 + 0.048 * e.hm
                        local ew = e.listW * sc
                        local eh = e.rowH * sc
                        local ex = e.listX + e.listW * 0.5 + 5.5 * e.hm - ew * 0.5
                        local ey = e.y + e.rowH * 0.5 - 1.5 * e.hm - eh * 0.5
                        local clipTop = e.listY - 4
                        local clipBot = e.listY + e.listH + 4
                        local cy0 = math.max(clipTop, ey)
                        local cy1 = math.min(clipBot, ey + eh)
                        if cy1 > cy0 then
                            self.fx:drawPerspectiveCardBlurBackdrop(
                                tLeft,
                                { x = ex, y = cy0, w = ew, h = cy1 - cy0 },
                                ox, oy, cw, ch,
                                e.hm * assemblyAlpha, -0.018 * e.hm
                            )
                        end
                    end

                    if self.fx.elevatedCanvas then
                        local e0 = elevList[1]
                        g.push("all")
                        g.setCanvas(self.fx.elevatedCanvas)
                        g.origin()
                        g.setScissor()
                        g.clear(0, 0, 0, 0)
                        g.scale(pScale, pScale)
                        g.translate(-ox, -oy)
                        self:_applyListScissor(e0.listX, e0.listY, e0.listW, e0.listH, 18, 4)
                        for _, e in ipairs(elevList) do
                            e.drawFn(e)
                        end
                        g.pop()

                        self.fx:drawPerspectiveCanvas(tLeft, self.fx.elevatedCanvas, ox, oy, cw, ch, assemblyAlpha)
                    end
                end
                self._elevatedLeftCards = nil
            end

            -- Right Wing Frosted Pane
            local tRight = self.panelTransforms.right
            local curRight = self.panelLocalCursor.right
            self.fx:drawPerspectiveGlassPane(tRight, RIGHT_PANEL_RECT, curRight, self.time, assemblyAlpha)

            -- Right Wing UI Content -> Offscreen Canvas -> Perspective Composite
            do
                local ox = RIGHT_PANEL_RECT.x - margin
                local oy = RIGHT_PANEL_RECT.y - margin
                local cw = RIGHT_PANEL_RECT.w + margin * 2
                local ch = RIGHT_PANEL_RECT.h + margin * 2
                self._activeRegionSpace = "right"
                self._activeCanvasTransform = { ox = ox, oy = oy, scale = pScale }
                self._drawMouseX, self._drawMouseY = self:_screenToPanel("right", self.mouseX, self.mouseY)

                g.push("all")
                g.setCanvas(self.fx.rightCanvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(-ox, -oy)
                self:_drawShipSpecPanel(activeInv, isValid, summary)
                g.pop()

                self.fx:drawPerspectiveCanvas(tRight, self.fx.rightCanvas, ox, oy, cw, ch, assemblyAlpha)
            end

            self._activeRegionSpace = "screen"
            self._activeCanvasTransform = nil
            self._drawMouseX, self._drawMouseY = self.mouseX, self.mouseY
        elseif assemblyAlpha > 0.35 then
            self._activeRegionSpace = "screen"
            self._activeCanvasTransform = nil
            self._drawMouseX, self._drawMouseY = self.mouseX, self.mouseY
            if self.viewMode == "parts" then
                self:_drawPartSelectList(activeInv)
                self:_drawPartSpecPanel(activeInv, summary)
            else
                self:_drawOverviewLeft(activeInv, summary)
                self:_drawOverviewBrief(activeInv, summary)
            end
            self:_drawShipSpecPanel(activeInv, isValid, summary)
        end
    end

    -- 4. Header, Footer & Modal in screen space
    self._activeRegionSpace = "screen"
    self._activeCanvasTransform = nil
    self._drawMouseX, self._drawMouseY = self.mouseX, self.mouseY
    self:_drawHeader(activeInv, fonts, width, isValid)
    self:_drawFooter(activeInv, width)
    if assemblyAlpha > 0.01 then
        if fxReady and assemblyAlpha < 0.99 then
            local deckY = math.floor(self:_getStaticFrame().midBotY)
            local deckH = math.max(80, height - deckY)
            local deckCanvas, pScale = self.fx:ensureAuxCanvas("bottomDeckCanvas", width, deckH)
            if deckCanvas then
                g.push("all")
                g.setCanvas(deckCanvas)
                g.origin()
                g.setScissor()
                g.clear(0, 0, 0, 0)
                g.scale(pScale, pScale)
                g.translate(0, -deckY)
                self:_drawBottomReadinessDeck(activeInv, isValid, summary)
                g.pop()

                g.push("all")
                g.setBlendMode("alpha", "premultiplied")
                g.setColor(assemblyAlpha, assemblyAlpha, assemblyAlpha, assemblyAlpha)
                g.draw(deckCanvas, 0, deckY, 0, 1 / pScale, 1 / pScale)
                g.pop()
            else
                self:_drawBottomReadinessDeck(activeInv, isValid, summary)
            end
        else
            self:_drawBottomReadinessDeck(activeInv, isValid, summary)
        end
    end
    self:_drawExitModal(width, height)
    g.pop()
    return activeInv
end

function ArmoryUI:tryExit(inv)
    local activeInv = self:activeInventory(inv)
    local isValid, warnings = activeInv:validateLoadout(false)
    if isValid then
        Sfx.play("ui_click")
        return activeInv, "saveAndExit"
    end
    Sfx.play("ui_error")
    self.exitModal = { warnings = warnings }
    return activeInv, nil
end

function ArmoryUI:mousemoved(inv, x, y)
    if math.abs(x - (self.mouseX or x)) > 0.5 or math.abs(y - (self.mouseY or y)) > 0.5 then
        self._wheelScrollCooldown = 0
    end
    self.mouseX, self.mouseY = x, y
    self:_updateTransforms(0)

    if self.exitModal then
        self.hoveredCatalogDef = nil
        self.hoveredSlotId = nil
        self.hoveredUnequip = false
        return
    end

    local foundIdx = nil
    local foundCatalogDef = nil
    local foundSlotId = nil
    local foundUnequip = false
    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        local lx, ly = self:_screenToPanel(r.space, x, y)
        if pointInRect(lx, ly, r.x, r.y, r.w, r.h) then
            foundIdx = i
            if r.action then
                if r.action.type == "catalogItem" then
                    foundCatalogDef = r.action.def
                    self.selectedPartIndex = r.action.index or self.selectedPartIndex
                elseif r.action.type == "overviewSlot" then
                    foundSlotId = r.action.slotId
                elseif r.action.type == "unequipSelectedSlot" then
                    foundUnequip = true
                end
            end
            break
        end
    end
    if foundIdx and foundIdx ~= self.hoveredRegionIndex then
        Sfx.play("ui_hover")
    end
    self.hoveredRegionIndex = foundIdx
    self.hoveredCatalogDef = foundCatalogDef
    self.hoveredSlotId = foundSlotId
    self.hoveredUnequip = foundUnequip

    if self.viewMode == "techtree" and self.techTreeUI then
        self.techTreeUI:mousemoved(x, y)
    end
end

function ArmoryUI:mousepressed(inv, x, y, button)
    self.mouseX, self.mouseY = x, y
    local activeInv = self:activeInventory(inv)

    if self.exitModal then
        if button == 2 then
            self.exitModal = nil
            Sfx.play("ui_click")
            return activeInv, nil
        end
        if button == 1 then
            for i = #self.hitRegions, 1, -1 do
                local r = self.hitRegions[i]
                local lx, ly = self:_screenToPanel(r.space, x, y)
                if pointInRect(lx, ly, r.x, r.y, r.w, r.h) and r.action then
                    if r.action.type == "modalStay" then
                        self.exitModal = nil
                        Sfx.play("ui_click")
                        return activeInv, nil
                    elseif r.action.type == "modalRevertExit" then
                        self.exitModal = nil
                        Sfx.play("ui_click")
                        return self.baselineInventory:clone(), "cancelExit"
                    end
                end
            end
        end
        return activeInv, nil
    end

    if self.viewMode == "techtree" then
        if button == 1 then
            for i = #self.hitRegions, 1, -1 do
                local r = self.hitRegions[i]
                local lx, ly = self:_screenToPanel(r.space, x, y)
                if pointInRect(lx, ly, r.x, r.y, r.w, r.h) and r.action then
                    local a = r.action
                    if a.type == "saveAndExit" then
                        return self:tryExit(activeInv)
                    elseif a.type == "switchModeTab" then
                        return self:setViewMode(activeInv, a.mode), nil
                    elseif a.type == "switchChassis" then
                        local nextInv = self:switchChassis(activeInv, a.dir)
                        return nextInv, "chassisChanged"
                    end
                end
            end
        end
        if self.techTreeUI then
            self.techTreeUI:mousepressed(activeInv.chassisId, x, y, button)
        end
        return activeInv, nil
    end

    if button == 2 then
        if self.viewMode == "parts" then
            self.viewMode = "overview"
            self.hoveredCatalogDef = nil
            self.hoveredUnequip = false
            self.simCache = nil
            Sfx.play("ui_click")
            return activeInv, nil
        end
        for i = #self.hitRegions, 1, -1 do
            local r = self.hitRegions[i]
            local lx, ly = self:_screenToPanel(r.space, x, y)
            if pointInRect(lx, ly, r.x, r.y, r.w, r.h) and r.action and r.action.type == "overviewSlot" then
                local slot = r.action.slot
                if slot and slot.module then
                    if activeInv.chassis and activeInv.chassis.locked then
                        Sfx.play("ui_error")
                        return activeInv, nil
                    end
                    activeInv:unequipModule(slot.id)
                    self.selectedSlotId = slot.id
                    self.activeCategory = slot.slotType
                    self.simCache = nil
                    Sfx.play("ui_click")
                    return activeInv, "changed"
                end
                return activeInv, nil
            end
        end
        return activeInv, nil
    end

    if button ~= 1 then return activeInv, nil end

    for i = #self.hitRegions, 1, -1 do
        local r = self.hitRegions[i]
        local lx, ly = self:_screenToPanel(r.space, x, y)
        if pointInRect(lx, ly, r.x, r.y, r.w, r.h) then
            local a = r.action
            if a.type == "saveAndExit" then
                return self:tryExit(activeInv)
            elseif a.type == "switchModeTab" then
                return self:setViewMode(activeInv, a.mode), nil
            elseif a.type == "resetStarter" then
                local resetInv = Inventory.newStarter({ chassisId = ChassisData.DEFAULT_ID })
                self.chassisDrafts[resetInv.chassisId] = resetInv
                self.chassisIndex = ChassisData.get(resetInv.chassisId).index or 1
                self.viewMode = "overview"
                self.selectedSlotId = nil
                self:_syncSlotSelection(resetInv)
                self.hoveredCatalogDef = nil
                self.hoveredSlotId = nil
                self.hoveredUnequip = false
                self.simCache = nil
                Sfx.play("ui_equip")
                return resetInv, "changed"
            elseif a.type == "toggleSpecMode" then
                self.specMode = (self.specMode == "full") and "compact" or "full"
                Sfx.play("ui_click")
                return activeInv, nil
            elseif a.type == "switchChassis" then
                local nextInv = self:switchChassis(activeInv, a.dir)
                return nextInv, "chassisChanged"
            elseif a.type == "overviewSlot" then
                self.selectedSlotId = a.slotId
                if a.slot then
                    self.activeCategory = a.slot.slotType
                end
                self:_enterPartSelect(activeInv, a.slot)
                return activeInv, nil
            elseif a.type == "backToOverview" then
                self.viewMode = "overview"
                self.hoveredCatalogDef = nil
                self.hoveredUnequip = false
                self.simCache = nil
                Sfx.play("ui_click")
                return activeInv, nil
            elseif a.type == "stepSlot" then
                self:_stepSlot(activeInv, a.dir)
                return activeInv, nil
            elseif a.type == "unequipSelectedSlot" then
                if activeInv.chassis and activeInv.chassis.locked then
                    Sfx.play("ui_error")
                    return activeInv, nil
                end
                if self.selectedSlotId and activeInv:unequipModule(self.selectedSlotId) then
                    self.hoveredUnequip = false
                    self.simCache = nil
                    Sfx.play("ui_click")
                    return activeInv, "changed"
                end
                return activeInv, nil
            elseif a.type == "catalogItem" then
                if activeInv.chassis and activeInv.chassis.locked then
                    Sfx.play("ui_error")
                    return activeInv, nil
                end
                local targetSlot = self.selectedSlotId and activeInv:getSlot(self.selectedSlotId) or nil
                if targetSlot and targetSlot.slotType == a.def.category then
                    local ok = activeInv:equipModule(targetSlot.id, a.def.id)
                    if ok then
                        self.selectedPartIndex = a.index or self.selectedPartIndex
                        self.simCache = nil
                        Sfx.play("ui_equip")
                        return activeInv, "changed"
                    end
                end
                Sfx.play("ui_error")
                return activeInv, nil
            end
        end
    end

    return activeInv, nil
end

function ArmoryUI:mousereleased(inv, x, y, button)
    self.mouseX, self.mouseY = x, y
    if self.techTreeUI then
        self.techTreeUI:mousereleased(x, y, button)
    end
    return self:activeInventory(inv), nil
end

function ArmoryUI:wheelmoved(x, y, wx, wy)
    if self.exitModal then return end
    if self.viewMode == "techtree" and self.techTreeUI then
        self.techTreeUI:wheelmoved(x, y, wx, wy)
        return
    end
    local lx, ly = self:_screenToPanel("left", self.mouseX, self.mouseY)
    if self.viewMode == "parts" and self.catalogListRect then
        if pointInRect(lx, ly,
                self.catalogListRect.x, self.catalogListRect.y,
                self.catalogListRect.w, self.catalogListRect.h) then
            self.catalogScroll = Theme.clamp(self.catalogScroll - (wy or 0) * 44, 0, self.catalogMaxScroll)
            self.catalogScrollTarget = self.catalogScroll
            self._wheelScrollCooldown = 0.14
            self._autoScrollHoveredKey = nil
        end
    elseif self.viewMode == "overview" and self.slotListRect then
        if pointInRect(lx, ly,
                self.slotListRect.x, self.slotListRect.y,
                self.slotListRect.w, self.slotListRect.h) then
            self.slotScroll = Theme.clamp(self.slotScroll - (wy or 0) * 44, 0, self.slotMaxScroll)
            self.slotScrollTarget = self.slotScroll
            self._wheelScrollCooldown = 0.14
            self._autoScrollHoveredKey = nil
        end
    end
end

function ArmoryUI:keypressed(inv, key)
    local activeInv = self:activeInventory(inv)
    if self.exitModal then
        if key == "escape" or key == "return" or key == "kpenter" then
            self.exitModal = nil
            Sfx.play("ui_click")
        end
        return activeInv, nil
    end

    if key == "c" then
        local nextMode = (self.viewMode == "techtree") and (self.lastAssemblyMode or "overview") or "techtree"
        self:setViewMode(activeInv, nextMode)
        return activeInv, nil
    end

    if self.viewMode == "techtree" then
        if key == "escape" then
            self:setViewMode(activeInv, self.lastAssemblyMode or "overview")
            return activeInv, nil
        elseif key == "left" then
            local nextInv = self:switchChassis(activeInv, -1)
            return nextInv, "chassisChanged"
        elseif key == "right" then
            local nextInv = self:switchChassis(activeInv, 1)
            return nextInv, "chassisChanged"
        elseif key == "f" and self.techTreeUI then
            self.techTreeUI:fitView(false)
            Sfx.play("ui_click")
            return activeInv, nil
        end
        return activeInv, nil
    end

    if key == "tab" then
        self.specMode = (self.specMode == "full") and "compact" or "full"
        Sfx.play("ui_click")
        return activeInv, nil
    end

    if self.viewMode == "parts" then
        local slot = self:_syncSlotSelection(activeInv)
        local defs = ModulesData.getByCategory(slot and slot.slotType or self.activeCategory)
        if key == "escape" then
            self.viewMode = "overview"
            self.hoveredCatalogDef = nil
            self.hoveredUnequip = false
            self.simCache = nil
            Sfx.play("ui_click")
            return activeInv, nil
        elseif key == "left" then
            self:_stepSlot(activeInv, -1)
            return activeInv, nil
        elseif key == "right" then
            self:_stepSlot(activeInv, 1)
            return activeInv, nil
        elseif key == "up" and #defs > 0 then
            self.selectedPartIndex = ((self.selectedPartIndex - 2) % #defs) + 1
            self.hoveredCatalogDef = nil
            self.simCache = nil
            Sfx.play("ui_hover")
            return activeInv, nil
        elseif key == "down" and #defs > 0 then
            self.selectedPartIndex = (self.selectedPartIndex % #defs) + 1
            self.hoveredCatalogDef = nil
            self.simCache = nil
            Sfx.play("ui_hover")
            return activeInv, nil
        elseif (key == "return" or key == "kpenter") and #defs > 0 then
            local def = self.hoveredCatalogDef or defs[self.selectedPartIndex]
            if def and slot and slot.slotType == def.category then
                if activeInv:equipModule(slot.id, def.id) then
                    self.simCache = nil
                    Sfx.play("ui_equip")
                    return activeInv, "changed"
                end
            end
            return activeInv, nil
        end
    else
        if key == "escape" then
            return self:tryExit(activeInv)
        elseif key == "left" then
            local nextInv = self:switchChassis(activeInv, -1)
            return nextInv, "chassisChanged"
        elseif key == "right" then
            local nextInv = self:switchChassis(activeInv, 1)
            return nextInv, "chassisChanged"
        elseif key == "up" then
            self:_stepSlot(activeInv, -1)
            return activeInv, nil
        elseif key == "down" then
            self:_stepSlot(activeInv, 1)
            return activeInv, nil
        elseif key == "return" or key == "kpenter" then
            local slot = self:_syncSlotSelection(activeInv)
            if slot then
                self:_enterPartSelect(activeInv, slot)
            end
            return activeInv, nil
        end
    end

    return activeInv, nil
end


local panelCtx = {
    LEFT_OVERVIEW_TOP_RECT = LEFT_OVERVIEW_TOP_RECT,
    LEFT_OVERVIEW_BRIEF_RECT = LEFT_OVERVIEW_BRIEF_RECT,
    LEFT_PARTS_LIST_RECT = LEFT_PARTS_LIST_RECT,
    LEFT_PARTS_SPEC_RECT = LEFT_PARTS_SPEC_RECT,
    RIGHT_PANEL_RECT = RIGHT_PANEL_RECT,
    ASSEMBLY_GROUPS = ASSEMBLY_GROUPS,
    compareByHm = compareByHm,
    drawGlassPlane = drawGlassPlane,
    drawChevron = drawChevron,
    drawDeltaTriangle = drawDeltaTriangle,
    pushItemTransform = pushItemTransform,
    drawButtonElevationShadow = drawButtonElevationShadow,
}
require("src.ui.armory_panels")(ArmoryUI, panelCtx)
require("src.ui.armory_spec")(ArmoryUI, panelCtx)

return ArmoryUI
