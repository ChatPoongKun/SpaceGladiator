-- Ship chassis definitions for the Armory Hardpoint assembly system.
-- Each chassis defines its base stats and hardpoint slot counts across the
-- 5 slot categories: primary_weapon, secondary_weapon, defense, thruster, generator.

local I18n = require("src.core.i18n")

local ChassisData = {}

ChassisData.DEFAULT_ID = "striker"

ChassisData.SLOT_ORDER = {
    "primary_weapon",
    "secondary_weapon",
    "defense",
    "thruster",
    "generator",
}

ChassisData.SLOT_TYPES = {
    primary_weapon = {
        id = "primary_weapon",
        name = "Primary",
        nameEn = "Primary",
        nameKo = "주무기",
        tag = "MAIN",
        en = "PRIMARY",
        inputHint = "LMB",
        required = true,
    },
    secondary_weapon = {
        id = "secondary_weapon",
        name = "Secondary",
        nameEn = "Secondary",
        nameKo = "보조무기",
        tag = "SUB",
        en = "SECONDARY",
        inputHint = "RMB",
        required = false,
    },
    defense = {
        id = "defense",
        name = "Defense",
        nameEn = "Defense",
        nameKo = "방호",
        tag = "DEF",
        en = "DEFENSE",
        required = false,
    },
    thruster = {
        id = "thruster",
        name = "Thruster",
        nameEn = "Thruster",
        nameKo = "추진기",
        tag = "THR",
        en = "THRUSTER",
        required = true,
    },
    generator = {
        id = "generator",
        name = "Generator",
        nameEn = "Generator",
        nameKo = "제너레이터",
        tag = "GEN",
        en = "GENERATOR",
        required = true,
    },
}

ChassisData.list = {
    {
        id = "striker",
        code = "STR-01",
        name = "Striker MK-I",
        nameEn = "Striker MK-I",
        nameKo = "스트라이커 MK-I",
        locked = false,
        description = "High-mobility chassis specialized in dodging and countering enemy fire, with advantages tied to speed and projectile velocity.",
        descriptionEn = "High-mobility chassis specialized in dodging and countering enemy fire, with advantages tied to speed and projectile velocity.",
        descriptionKo = "높은 기동성을 바탕으로 적의 공격을 회피하고 반격하는 데 특화된 섀시. 기동 속력이나 탄속에 따른 어드밴티지를 보유.",
        specialEffect = nil,
        baseStats = {
            weight = 55,
            maxShield = 200,
            maxArmor = 500,
            maxHull = 3,
            maxBattery = 20,
            batteryRecharge = 4,
            thrust = 0,
            boostThrust = 0,
            boostDuration = 0,
            boostCost = 0,
            thrustBatteryCost = 0,
            shieldRegen = 10,
            shieldRegenBatteryCost = 0,
            turnSpeed = 4.5,
            brake = 0,
        },
        hardpoints = {
            primary_weapon = 1,
            secondary_weapon = 1,
            defense = 1,
            thruster = 1,
            generator = 1,
        },
    },
    {
        id = "vanguard",
        code = "VNG-02",
        name = "Vanguard",
        nameEn = "Vanguard",
        nameKo = "뱅가드",
        locked = true,
        description = "Ramming-focused chassis with strong mobility and armor, featuring multiple collision damage advantages.",
        descriptionEn = "Ramming-focused chassis with strong mobility and armor, featuring multiple collision damage advantages.",
        descriptionKo = "뛰어난 기동성과 방호력을 바탕으로 한 충각 전략에 특화된 섀시. 충돌 피해와 관련한 어드밴티지를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        hardpoints = {
            primary_weapon = 1,
            secondary_weapon = 1,
            defense = 2,
            thruster = 2,
            generator = 1,
        },
    },
    {
        id = "reaper",
        code = "RPR-03",
        name = "Reaper",
        nameEn = "Reaper",
        nameKo = "리퍼",
        locked = true,
        description = "Close-quarters chassis built to clear enemy fire and unleash wide melee sweeps, gaining bonuses at short range.",
        descriptionEn = "Close-quarters chassis built to clear enemy fire and unleash wide melee sweeps, gaining bonuses at short range.",
        descriptionKo = "상대의 탄막을 제거하고 화려한 근접 범위 공격을 펼치는 데 특화된 섀시. 적과 거리가 가까울수록 어드밴티지를 얻는 효과를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        hardpoints = {
            primary_weapon = 2,
            secondary_weapon = 2,
            defense = 1,
            thruster = 1,
            generator = 1,
        },
    },
    {
        id = "juggernaut",
        code = "JUG-04",
        name = "Juggernaut",
        nameEn = "Juggernaut",
        nameKo = "저거넛",
        locked = true,
        description = "Heavy, slow-moving fortress chassis with high armor and hull, featuring unique hull-based effects.",
        descriptionEn = "Heavy, slow-moving fortress chassis with high armor and hull, featuring unique hull-based effects.",
        descriptionKo = "높은 아머와 헐을 보유해 느리지만 묵직한 전투 감각을 가진 섀시. 헐을 활용한 특수 효과들을 보유.",
        specialEffect = "???",
        baseStats = nil,
        hardpoints = {
            primary_weapon = 1,
            secondary_weapon = 2,
            defense = 3,
            thruster = 1,
            generator = 2,
        },
    },
    {
        id = "hive",
        code = "HIV-05",
        name = "Hive",
        nameEn = "Hive",
        nameKo = "하이브",
        locked = true,
        description = "Drone-carrier chassis with strong defenses and multiple effects that amplify autonomous drone performance.",
        descriptionEn = "Drone-carrier chassis with strong defenses and multiple effects that amplify autonomous drone performance.",
        descriptionKo = "느리지만 높은 방호력을 기반으로 다양한 드론을 활용해 전투를 펼치는 섀시. 드론의 효과를 증가시키는 효과를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        hardpoints = {
            primary_weapon = 1,
            secondary_weapon = 3,
            defense = 2,
            thruster = 1,
            generator = 2,
        },
    },
    {
        id = "aegis",
        code = "AEG-06",
        name = "Aegis",
        nameEn = "Aegis",
        nameKo = "이지스",
        locked = true,
        description = "Electronic-warfare chassis built to slow, weaken, and disrupt enemies with debilitating status effects.",
        descriptionEn = "Electronic-warfare chassis built to slow, weaken, and disrupt enemies with debilitating status effects.",
        descriptionKo = "적을 느리게 만들거나 공격을 약화시키는 등 적을 무력화하는 전자전에 특화된 섀시. 적을 무력화하는 부가효과를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        hardpoints = {
            primary_weapon = 1,
            secondary_weapon = 2,
            defense = 2,
            thruster = 1,
            generator = 2,
        },
    },
    {
        id = "destroyer",
        code = "DST-07",
        name = "Destroyer",
        nameEn = "Destroyer",
        nameKo = "디스트로이어",
        locked = true,
        description = "Long-range firepower chassis with steady handling and multiple effects that expand projectile salvos.",
        descriptionEn = "Long-range firepower chassis with steady handling and multiple effects that expand projectile salvos.",
        descriptionKo = "안정적인 기동성과 높은 화력을 기반으로 원거리에서 다수의 탄막을 뿌려대는 전투에 특화된 섀시. 탄막 수 증가 효과들을 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        hardpoints = {
            primary_weapon = 3,
            secondary_weapon = 2,
            defense = 1,
            thruster = 1,
            generator = 2,
        },
    },
    {
        id = "specter",
        code = "SPC-08",
        name = "Specter",
        nameEn = "Specter",
        nameKo = "스펙터",
        locked = true,
        description = "Deception-focused chassis specializing in deploying mines and afterimages to mislead enemies.",
        descriptionEn = "Deception-focused chassis specializing in deploying mines and afterimages to mislead enemies.",
        descriptionKo = "기뢰를 뿌리거나 잔상을 남기는 등 적을 기만하는 전투에 특화된 섀시.",
        specialEffect = "???",
        baseStats = nil,
        hardpoints = {
            primary_weapon = 1,
            secondary_weapon = 2,
            defense = 1,
            thruster = 2,
            generator = 1,
        },
    },
}

ChassisData.byId = {}
for i, def in ipairs(ChassisData.list) do
    def.index = i
    ChassisData.byId[def.id] = def
end

function ChassisData.get(id)
    if id and ChassisData.byId[id] then
        return ChassisData.byId[id]
    end
    return ChassisData.byId[ChassisData.DEFAULT_ID]
end

function ChassisData.getName(defOrId)
    local def = type(defOrId) == "table" and defOrId or ChassisData.get(defOrId)
    if not def then return "" end
    return I18n.pick(def.nameEn or def.name, def.nameKo or def.name)
end

function ChassisData.getDescription(defOrId)
    local def = type(defOrId) == "table" and defOrId or ChassisData.get(defOrId)
    if not def then return "" end
    return I18n.pick(def.descriptionEn or def.description, def.descriptionKo or def.description)
end

function ChassisData.getSlotTypeName(slotType)
    local meta = ChassisData.SLOT_TYPES[slotType]
    if not meta then return tostring(slotType or "") end
    return I18n.pick(meta.nameEn or meta.name, meta.nameKo or meta.name)
end

function ChassisData.getSlotLabel(slot)
    if not slot then return "" end
    local base = ChassisData.getSlotTypeName(slot.slotType)
    if (slot.typeCount or 1) > 1 and slot.typeIndex then
        return base .. " " .. tostring(slot.typeIndex)
    end
    return base
end

function ChassisData.getUnlockedDefault()
    for _, def in ipairs(ChassisData.list) do
        if not def.locked then
            return def
        end
    end
    return ChassisData.list[1]
end

function ChassisData.nextIndex(currentIndex, dir)
    local count = #ChassisData.list
    if count == 0 then return 1 end
    local idx = math.floor(tonumber(currentIndex) or 1)
    local step = (dir and dir < 0) and -1 or 1
    return ((idx - 1 + step) % count) + 1
end

function ChassisData.buildSlots(chassisOrId)
    local chassis = type(chassisOrId) == "table" and chassisOrId or ChassisData.get(chassisOrId)
    local hp = (chassis and chassis.hardpoints) or {}
    local slots = {}
    local idx = 0
    for _, slotType in ipairs(ChassisData.SLOT_ORDER) do
        local meta = ChassisData.SLOT_TYPES[slotType]
        local typeCount = math.max(0, math.floor(tonumber(hp[slotType]) or 0))
        for typeIndex = 1, typeCount do
            idx = idx + 1
            local label = typeCount > 1 and (meta.name .. " " .. typeIndex) or meta.name
            local tag = typeCount > 1 and (meta.tag .. "-" .. typeIndex) or meta.tag
            slots[idx] = {
                id = slotType .. "_" .. typeIndex,
                index = idx,
                slotType = slotType,
                typeIndex = typeIndex,
                typeCount = typeCount,
                label = label,
                tag = tag,
                en = meta.en,
                inputHint = meta.inputHint,
                required = meta.required == true,
            }
        end
    end
    return slots
end

function ChassisData.totalHardpoints(chassisOrId)
    local chassis = type(chassisOrId) == "table" and chassisOrId or ChassisData.get(chassisOrId)
    local hp = (chassis and chassis.hardpoints) or {}
    local total = 0
    for _, slotType in ipairs(ChassisData.SLOT_ORDER) do
        total = total + math.max(0, math.floor(tonumber(hp[slotType]) or 0))
    end
    return total
end

return ChassisData
