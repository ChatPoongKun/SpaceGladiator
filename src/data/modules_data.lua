-- Module definitions for the ship chassis grid inventory.
-- Categories: weapon (무기), defense (방호), thruster (추진기), generator (제너레이터).
-- Each module has a grid shape (list of 0-indexed {dr, dc} cells), a bounding
-- box (w x h), and a socket layout (1 open socket per cell).

local Rarity = require("src.data.rarity")

local ModulesData = {}

ModulesData.categories = {
    { id = "weapon", name = "무기", tag = "WPN" },
    { id = "defense", name = "방호", tag = "DEF" },
    { id = "thruster", name = "추진기", tag = "THR" },
    { id = "generator", name = "제너레이터", tag = "GEN" },
}

ModulesData.categoryById = {}
for i, cat in ipairs(ModulesData.categories) do
    cat.order = i
    ModulesData.categoryById[cat.id] = cat
end

ModulesData.MAX_STATS_PER_TAG = 2

ModulesData.statTagOrder = { "power", "range", "speed", "count", "cost" }

ModulesData.statTags = {
    power = {
        id = "power",
        short = "Pwr",
        name = "POWER",
        label = "위력",
        color = { 1.00, 0.44, 0.42 }, -- Coral Red
    },
    range = {
        id = "range",
        short = "Rng",
        name = "RANGE",
        label = "범위",
        color = { 0.40, 0.94, 0.62 }, -- Emerald Green
    },
    speed = {
        id = "speed",
        short = "Spd",
        name = "SPEED",
        label = "속도",
        color = { 1.00, 0.85, 0.36 }, -- Lightning Gold
    },
    count = {
        id = "count",
        short = "Cnt",
        name = "COUNT",
        label = "수량",
        color = { 0.78, 0.56, 1.00 }, -- Vivid Violet
    },
    cost = {
        id = "cost",
        short = "Cst",
        name = "COST",
        label = "소모",
        color = { 0.38, 0.78, 1.00 }, -- Sky Blue
    },
}

ModulesData.list = {
    {
        id = "spread turret",
        name = "확산탄 포탑",
        category = "weapon",
        rarity = "NORMAL",
        weaponIndex = 1,
        fireMode = "projectile",
        projectileStyle = "twin_dart",
        impactStyle = "scatter_ring",
        fireSfx = "projectile",
        impactSfx = "impact_projectile",
        damage = 50,
        shotCount = 3,
        fireInterval = 0.18,
        spreadDeg = 5,
        angleInaccuracy = 0.03,
        targetScatterRadius = 0,
        projectileSpeed = 900,
        projectileRange = 600,
        w = 1,
        h = 2,
        shape = { { 0, 0 }, { 1, 0 } },
        maxSockets = 2,
        weight = 17,
        baseBatteryCost = 0,
        statTags = {
            power = { "damage" },
            range = { "projectileRange" },
            speed = { "fireInterval", "projectileSpeed" },
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "기본 3발 확산탄. 발사 시 배터리 소모 없이 안정적으로 사격합니다.",
    },
    {
        id = "standard missile pod",
        name = "중형 미사일 포드",
        category = "weapon",
        rarity = "NORMAL",
        weaponIndex = 2,
        fireMode = "rocket",
        projectileStyle = "salvo_lance",
        impactStyle = "salvo_spark",
        fireSfx = "missile",
        impactSfx = "impact_missile",
        damage = 50,
        shotCount = 1,
        burstCount = 6,
        burstInterval = 0.1,
        ejectAnglesDeg = { 85, -85, 50, -50, 120, -120 },
        ejectBend = 48,
        fireInterval = 3.0,
        spreadDeg = 20,
        angleInaccuracy = 0,
        targetScatterRadius = 60,
        projectileSpeed = 600,
        projectileRange = 600,
        blastRadius = 120,
        w = 2,
        h = 2,
        shape = { { 0, 0 }, { 0, 1 }, { 1, 1 }, { 1, 0 } },
        maxSockets = 4,
        weight = 42,
        baseBatteryCost = 40,
        statTags = {
            power = { "damage" },
            range = { "projectileRange", "blastRadius" },
            speed = { "fireInterval", "projectileSpeed" },
            count = { "burstCount" },
            cost = { "baseBatteryCost" },
        },
        description = "6발의 곡선 폭발 로켓을 연달아 사출합니다.",
    },
    {
        id = "laser emitter",
        name = "레이저 이미터",
        category = "weapon",
        rarity = "NORMAL",
        weaponIndex = 3,
        fireMode = "beam",
        projectileStyle = "snap_beam",
        impactStyle = "beam_impact",
        fireSfx = "laser",
        impactSfx = "impact_laser",
        damage = 80,
        shotCount = 1,
        fireInterval = 2.0,
        beamDuration = 1.0,
        beamTickInterval = 0.1,
        spreadDeg = 7,
        angleInaccuracy = 0,
        targetScatterRadius = 0,
        w = 1,
        h = 3,
        shape = { { 0, 0 }, { 1, 0 }, { 2, 0 } },
        maxSockets = 3,
        weight = 29,
        baseBatteryCost = 250,
        statTags = {
            power = { "damage" },
            range = { "beamDuration" },
            speed = { "fireInterval", "beamTickInterval" },
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "지속적인 피해를 입히는 광선을 발사합니다.",
    },
    {
        id = "small pulse shield",
        name = "소형 펄스 실드",
        category = "defense",
        rarity = "NORMAL",
        w = 2,
        h = 1,
        shape = { { 0, 0 }, { 0, 1 } },
        maxSockets = 2,
        weight = 15,
        stats = {
            maxShield = 400,
            shieldRegen = 30,
            shieldRegenBatteryCost = 50,
            shieldRegenDelayMod = 0.5,
        },
        statTags = {
            power = { "maxShield" },
            speed = { "shieldRegen", "shieldRegenDelayMod" },
            cost = { "shieldRegenBatteryCost" },
        },
        description = "최대 실드 +400",
    },
    {
        id = "light reactive armor",
        name = "경량화 반응형 장갑",
        category = "defense",
        rarity = "NORMAL",
        w = 1,
        h = 2,
        shape = { { 0, 0 }, { 1, 0 } },
        maxSockets = 2,
        weight = 18,
        stats = { maxArmor = 700 },
        statTags = {
            power = { "maxArmor" },
        },
        description = "최대 아머 +700",
    },
    {
        id = "small drift thruster",
        name = "소형 드리프트 추진기",
        category = "thruster",
        rarity = "NORMAL",
        w = 1,
        h = 1,
        shape = { { 0, 0 } },
        maxSockets = 1,
        weight = 7,
        stats = { thrust = 80, boostThrust = 300, boostDuration = 0.5, brake = 5.5, wrapBonusSpeed = 100, boostCost = 250, thrustBatteryCost = 20 },
        statTags = {
            power = { "boostThrust", "brake" },
            range = { "boostDuration" },
            speed = { "thrust", "wrapBonusSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "1x1 메인 추진 모듈. 추진력·부스트(지속 0.5s)와 브레이크(5.5)를 제공하며(속력 = 200*(추진력^0.8)/(무게^1.2) km/s), 가속 시 20/s, 부스트 시 250/s의 배터리를 소모합니다.",
    },
    {
        id = "core generator",
        name = "코어 제너레이터",
        category = "generator",
        rarity = "NORMAL",
        w = 1,
        h = 2,
        shape = { { 0, 0 }, { 1, 0 } },
        maxSockets = 2,
        weight = 16,
        stats = { maxBattery = 400, batteryRecharge = 100 },
        statTags = {
            power = { "maxBattery" },
            speed = { "batteryRecharge" },
        },
        description = "경량 기체에 어울리는 소형 제너레이터.",
    },
}

ModulesData.byId = {}
ModulesData.byWeaponIndex = {}
for _, def in ipairs(ModulesData.list) do
    def.rarity = Rarity.normalize(def.rarity)
    def.image = def.image or ("assets/items/modules/" .. def.id .. ".png")
    def.statTags = def.statTags or {}
    def.tagByStat = {}
    for tagId, statList in pairs(def.statTags) do
        assert(ModulesData.statTags[tagId],
            string.format("Module '%s' references unknown stat tag '%s'", tostring(def.id), tostring(tagId)))
        assert(type(statList) == "table" and #statList <= ModulesData.MAX_STATS_PER_TAG,
            string.format("Module '%s' tag '%s' exceeds max %d stats per tag",
                tostring(def.id), tostring(tagId), ModulesData.MAX_STATS_PER_TAG))
        for _, statKey in ipairs(statList) do
            local exists = (def[statKey] ~= nil) or (def.stats ~= nil and def.stats[statKey] ~= nil)
            assert(exists,
                string.format("Module '%s' tag '%s' references missing stat '%s'",
                    tostring(def.id), tostring(tagId), tostring(statKey)))
            assert(def.tagByStat[statKey] == nil,
                string.format("Module '%s' assigns stat '%s' to multiple tags",
                    tostring(def.id), tostring(statKey)))
            def.tagByStat[statKey] = tagId
        end
    end
    ModulesData.byId[def.id] = def
    if def.weaponIndex then
        ModulesData.byWeaponIndex[def.weaponIndex] = def
    end
end

function ModulesData.get(id)
    if id == "generator" then
        return ModulesData.byId["core generator"]
    end
    return ModulesData.byId[id]
end

ModulesData.INCREASE_PENALTY_STATS = {
    fireInterval = true,
    beamTickInterval = true,
}
ModulesData.SIGNED_DELAY_STATS = {
    shieldRegenDelayMod = true,
}
ModulesData.INTEGER_MIN1_STATS = {
    shotCount = true,
    burstCount = true,
}

function ModulesData.getStatTagDef(tagId)
    return ModulesData.statTags[tagId]
end

function ModulesData.getStatTagShort(tagId)
    local tagDef = ModulesData.statTags[tagId]
    return tagDef and (tagDef.short or tagDef.name) or nil
end

function ModulesData.getStatTagColor(tagId)
    local tagDef = ModulesData.statTags[tagId]
    return tagDef and tagDef.color or nil
end

function ModulesData.getModuleStatTag(defOrId, statKey)
    local def = type(defOrId) == "table" and defOrId or ModulesData.get(defOrId)
    return def and def.tagByStat and def.tagByStat[statKey] or nil
end

function ModulesData.getStatPenaltyMode(defOrId, statKey)
    local tagId = ModulesData.getModuleStatTag(defOrId, statKey)
    if not tagId then
        return nil
    end
    if ModulesData.SIGNED_DELAY_STATS[statKey] then
        return "signed_delay"
    end
    if tagId == "cost" or ModulesData.INCREASE_PENALTY_STATS[statKey] then
        return "increase"
    end
    return "decrease"
end

function ModulesData.applyOverloadPenalty(defOrId, statKey, value, penaltyRatio)
    if value == nil then
        return nil
    end
    local p = tonumber(penaltyRatio) or 0
    if p <= 0 then
        return value
    end
    local mode = ModulesData.getStatPenaltyMode(defOrId, statKey)
    if not mode then
        return value
    end
    local result
    if mode == "increase" then
        result = value * (1 + p)
    elseif mode == "signed_delay" then
        if value > 0 then
            result = value * (1 + p)
        elseif value < 0 then
            result = value * (1 - p)
        else
            result = 0
        end
    else
        result = value * (1 - p)
    end
    if ModulesData.INTEGER_MIN1_STATS[statKey] then
        if value <= 0 then
            return 0
        end
        return math.max(1, math.floor(result + 0.5))
    end
    return result
end

function ModulesData.getModuleStatsByTag(defOrId, tagId)
    local def = type(defOrId) == "table" and defOrId or ModulesData.get(defOrId)
    return (def and def.statTags and def.statTags[tagId]) or {}
end

function ModulesData.getModuleActiveTags(defOrId)
    local def = type(defOrId) == "table" and defOrId or ModulesData.get(defOrId)
    local result = {}
    if not def or not def.statTags then
        return result
    end
    for _, tagId in ipairs(ModulesData.statTagOrder) do
        local list = def.statTags[tagId]
        if list and #list > 0 then
            result[#result + 1] = tagId
        end
    end
    return result
end

function ModulesData.getByWeaponIndex(weaponIndex)
    return ModulesData.byWeaponIndex[weaponIndex]
end

function ModulesData.getByCategory(categoryId)
    local result = {}
    for _, def in ipairs(ModulesData.list) do
        if def.category == categoryId then
            result[#result + 1] = def
        end
    end
    return result
end

function ModulesData.getCategoryLabel(categoryId)
    local cat = ModulesData.categoryById[categoryId]
    return cat and cat.name or tostring(categoryId or "")
end

return ModulesData
