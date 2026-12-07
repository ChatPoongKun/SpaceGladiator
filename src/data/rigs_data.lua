-- Mockup Rig definitions for in-run module socket tuning.
-- Replaces the retired Support Chip system; full Rig mechanics will be designed later.

local Rarity = require("src.data.rarity")
local I18n = require("src.core.i18n")

local RigsData = {}

RigsData.list = {
    {
        id = "mock_rig_overclock",
        name = "Overclock Rig",
        nameEn = "Overclock Rig",
        nameKo = "오버클럭 리그",
        rarity = "UNCOMMON",
        target = "any",
        tag = "RIG",
        description = "[Mockup] Planned feature",
        descriptionEn = "[Mockup] Planned feature",
        descriptionKo = "[목업] 추후 기획 예정",
        modifiers = {},
    },
    {
        id = "mock_rig_stabilizer",
        name = "Stabilizer Rig",
        nameEn = "Stabilizer Rig",
        nameKo = "스태빌라이저 리그",
        rarity = "NORMAL",
        target = "any",
        tag = "RIG",
        description = "[Mockup] Planned feature",
        descriptionEn = "[Mockup] Planned feature",
        descriptionKo = "[목업] 추후 기획 예정",
        modifiers = {},
    },
    {
        id = "mock_rig_capacitor",
        name = "Capacitor Rig",
        nameEn = "Capacitor Rig",
        nameKo = "캐패시터 리그",
        rarity = "RARE",
        target = "any",
        tag = "RIG",
        description = "[Mockup] Planned feature",
        descriptionEn = "[Mockup] Planned feature",
        descriptionKo = "[목업] 추후 기획 예정",
        modifiers = {},
    },
}

RigsData.byId = {}
for _, def in ipairs(RigsData.list) do
    def.rarity = Rarity.normalize(def.rarity)
    RigsData.byId[def.id] = def
end

function RigsData.get(id)
    return RigsData.byId[id]
end

function RigsData.getName(defOrId)
    local def = type(defOrId) == "table" and defOrId or RigsData.get(defOrId)
    if not def then return "" end
    return I18n.pick(def.nameEn or def.name, def.nameKo or def.name)
end

function RigsData.getDescription(defOrId)
    local def = type(defOrId) == "table" and defOrId or RigsData.get(defOrId)
    if not def then return "" end
    return I18n.pick(def.descriptionEn or def.description, def.descriptionKo or def.description)
end

function RigsData.isCompatible(rigDef, moduleDef)
    if not rigDef or not moduleDef then return false end
    if rigDef.target == nil or rigDef.target == "any" then
        return true
    end
    if rigDef.target == "weapon" then
        return moduleDef.category == "primary_weapon" or moduleDef.category == "secondary_weapon"
    end
    return rigDef.target == moduleDef.category
end

return RigsData
