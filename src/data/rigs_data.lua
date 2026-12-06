-- Mockup Rig definitions for in-run module socket tuning.
-- Replaces the retired Support Chip system; full Rig mechanics will be designed later.

local Rarity = require("src.data.rarity")

local RigsData = {}

RigsData.list = {
    {
        id = "mock_rig_overclock",
        name = "오버클럭 리그",
        rarity = "UNCOMMON",
        target = "any",
        tag = "RIG",
        description = "[목업] 추후 기획 예정",
        modifiers = {},
    },
    {
        id = "mock_rig_stabilizer",
        name = "스태빌라이저 리그",
        rarity = "NORMAL",
        target = "any",
        tag = "RIG",
        description = "[목업] 추후 기획 예정",
        modifiers = {},
    },
    {
        id = "mock_rig_capacitor",
        name = "캐패시터 리그",
        rarity = "RARE",
        target = "any",
        tag = "RIG",
        description = "[목업] 추후 기획 예정",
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

function RigsData.isCompatible(rigDef, moduleDef)
    if not rigDef or not moduleDef then return false end
    if rigDef.target == nil or rigDef.target == "any" then
        return true
    end
    return rigDef.target == moduleDef.category
end

return RigsData
