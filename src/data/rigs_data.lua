-- Rig definitions for in-run module socket tuning.
-- Includes legacy mockup rigs for backwards compatibility and Striker tech-tree rigs.

local Rarity = require("src.data.rarity")
local I18n = require("src.core.i18n")

local RigsData = {}

RigsData.list = {
    -- =========================================================================
    -- Legacy Mockup Rigs (kept for backwards compatibility)
    -- =========================================================================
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

    -- =========================================================================
    -- Striker Tech Tree Rigs
    -- =========================================================================
    {
        id = "rig_barrel_extension",
        name = "Barrel Extension Rig",
        nameEn = "Barrel Extension Rig",
        nameKo = "포신 확장 리그",
        rarity = "UNCOMMON",
        target = "weapon",
        tag = "RIG",
        description = "Increases the mounted module's Count tag stats by +1.",
        descriptionEn = "Increases the mounted module's Count tag stats by +1.",
        descriptionKo = "장착된 모듈의 Count +1",
        modifiers = {
            tagAdd = { count = 1 },
        },
        specRows = {
            { labelEn = "Count", labelKo = "수량(Count)", value = 1, op = "add" },
        },
    },
    {
        id = "rig_aux_shield",
        name = "Auxiliary Shield Rig",
        nameEn = "Auxiliary Shield Rig",
        nameKo = "보조 방어막 전개 리그",
        rarity = "NORMAL",
        target = "any",
        tag = "RIG",
        description = "Adds +80 to maximum shield capacity.",
        descriptionEn = "Adds +80 to maximum shield capacity.",
        descriptionKo = "최대 실드 +80",
        modifiers = {},
        shipStats = {
            maxShield = 80,
        },
        specRows = {
            { labelEn = "Max Shield", labelKo = "최대 실드", value = 80, op = "add" },
        },
    },
    {
        id = "rig_emergency_brake",
        name = "Emergency Brake Rig",
        nameEn = "Emergency Brake Rig",
        nameKo = "긴급 제동 리그",
        rarity = "UNCOMMON",
        target = "thruster",
        tag = "RIG",
        description = "Reduces incoming damage by 20% while braking.",
        descriptionEn = "Reduces incoming damage by 20% while braking.",
        descriptionKo = "브레이크 작동 중 받는 피해 20% 감소.",
        modifiers = {},
        effects = {
            brakingDamageReduction = 0.20,
        },
        specRows = {
            { labelEn = "Braking DR", labelKo = "제동 중 피해 감소", value = 20, op = "percent" },
        },
    },
    {
        id = "rig_overload",
        name = "Overload Rig",
        nameEn = "Overload Rig",
        nameKo = "과부하 리그",
        rarity = "RARE",
        target = "weapon",
        tag = "RIG",
        description = "Increases the mounted module's Power as battery depletes (+5% at <=75%, up to +35% at <=15%).",
        descriptionEn = "Increases the mounted module's Power as battery depletes (+5% at <=75%, up to +35% at <=15%).",
        descriptionKo = "배터리 잔량이 부족해질수록 장착된 모듈의 Power가 증가합니다. (75% 이하 +5%, 15% 이하 최대 +35%)",
        modifiers = {},
        effects = {
            lowBatteryPower = {
                startRatio = 0.75,
                minBonus = 0.05,
                maxRatio = 0.15,
                maxBonus = 0.35,
            },
        },
        specRows = {
            { labelEn = "Power (<=75% En)", labelKo = "Power (배터리 <=75%)", text = "+5% ~ +35%" },
        },
    },
    {
        id = "rig_boost_shield",
        name = "Boost Shield Rig",
        nameEn = "Boost Shield Rig",
        nameKo = "부스트 실드 리그",
        rarity = "UNCOMMON",
        target = "any",
        tag = "RIG",
        description = "Triggers a brief uninterruptible shield regeneration burst on boost (+40/s for 0.5s, stacks additively).",
        descriptionEn = "Triggers a brief uninterruptible shield regeneration burst on boost (+40/s for 0.5s, stacks additively).",
        descriptionKo = "부스트 발동 시 소량 실드를 강제 회복합니다. (+40/s, 0.5초, 중첩 가산)",
        modifiers = {},
        effects = {
            onBoostShieldRegen = {
                rate = 40,
                duration = 0.5,
                stackMode = "sum",
                uninterruptible = true,
            },
        },
        specRows = {
            { labelEn = "Boost Shield", labelKo = "부스트 실드 회복", text = "+40/s (0.5s)" },
        },
    },
    {
        id = "rig_speed_evade",
        name = "High-Speed Evasion Rig",
        nameEn = "High-Speed Evasion Rig",
        nameKo = "고속 회피 리그",
        rarity = "RARE",
        target = "any",
        tag = "RIG",
        description = "Grants projectile evasion scaling with flight speed (10% at 10 km/s, up to 50% at 50 km/s).",
        descriptionEn = "Grants projectile evasion scaling with flight speed (10% at 10 km/s, up to 50% at 50 km/s).",
        descriptionKo = "이동 속력에 비례해 탄막 회피율이 증가합니다. (10 km/s에서 10%, 50 km/s에서 최대 50%)",
        modifiers = {},
        effects = {
            speedScaledEvasion = {
                minSpeedKm = 10,
                maxSpeedKm = 50,
                minChance = 0.10,
                maxChance = 0.50,
            },
        },
        specRows = {
            { labelEn = "Speed Evasion", labelKo = "고속 회피율", text = "10%~50% (10~50 km/s)" },
        },
    },
    {
        id = "rig_thrust_conservation",
        name = "Thrust Conservation Rig",
        nameEn = "Thrust Conservation Rig",
        nameKo = "추력 보존 리그",
        rarity = "UNCOMMON",
        target = "any",
        tag = "RIG",
        description = "Reduces thruster energy draw by 10 GJ/s (min 0) while reserving 10 GJ of generator capacity.",
        descriptionEn = "Reduces thruster energy draw by 10 GJ/s (min 0) while reserving 10 GJ of generator capacity.",
        descriptionKo = "추진기 소모 에너지 -10 GJ/s (최소 0), 제너레이터 에너지 점유 10 GJ",
        modifiers = {},
        shipStats = {
            thrustBatteryCost = -10,
            batteryReserve = 10,
        },
        specRows = {
            { labelEn = "Thrust Cost", labelKo = "추진기 에너지", text = "-10 GJ/s" },
            { labelEn = "Energy Reserve", labelKo = "에너지 점유", text = "10 GJ", isNegative = true },
        },
    },
    {
        id = "rig_phase_leap",
        name = "Phase Leap Rig",
        nameEn = "Phase Leap Rig",
        nameKo = "위상 도약 리그",
        rarity = "RARE",
        target = "thruster",
        tag = "RIG",
        description = "Cost +20% (multiplicative). Boosting performs a 10 km forward phase leap (distances stack additively).",
        descriptionEn = "Cost +20% (multiplicative). Boosting performs a 10 km forward phase leap (distances stack additively).",
        descriptionKo = "Cost +20% (곱연산). 부스터 사용 시 10 km만큼 위상 도약합니다. (도약 거리 합연산)",
        modifiers = {
            tagCostMult = 1.20,
            phaseShiftDistance = 100,
        },
        specRows = {
            { labelEn = "Phase Leap", labelKo = "위상 도약", text = "+10 km" },
            { labelEn = "Cost", labelKo = "소모(Cost)", value = 20, op = "percent", isNegative = true },
        },
    },
    {
        id = "rig_regen_brake",
        name = "Regenerative Braking Rig",
        nameEn = "Regenerative Braking Rig",
        nameKo = "회생 제동 리그",
        rarity = "UNCOMMON",
        target = "generator",
        tag = "RIG",
        description = "Recovers battery equal to 10% of speed lost during deceleration. Mounted module Speed -10%.",
        descriptionEn = "Recovers battery equal to 10% of speed lost during deceleration. Mounted module Speed -10%.",
        descriptionKo = "감속 시 줄어든 속력의 10%에 해당하는 배터리를 회복합니다. 장착된 모듈의 Speed -10%",
        modifiers = {
            decelEnergyGain = 0.10,
            tagPct = { speed = -0.10 },
        },
        specRows = {
            { labelEn = "Decel Energy", labelKo = "감속 에너지", value = 10, op = "percent" },
            { labelEn = "Speed", labelKo = "속도(Speed)", value = -10, op = "percent", isNegative = true },
        },
    },
    {
        id = "rig_awakening_trigger",
        name = "Awakening Trigger Rig",
        nameEn = "Awakening Trigger Rig",
        nameKo = "각성 트리거",
        rarity = "RARE",
        target = "weapon",
        tag = "RIG",
        description = "Automatically fires the mounted weapon whenever you gain awakening points (kills or near-miss evasions).",
        descriptionEn = "Automatically fires the mounted weapon whenever you gain awakening points (kills or near-miss evasions).",
        descriptionKo = "각성치를 획득할 때마다 장착된 모듈을 자동 발사합니다. (적 파괴·근접 회피)",
        modifiers = {},
        effects = {
            awakeningTrigger = { enabled = true },
        },
        specRows = {
            { labelEn = "On Awakening", labelKo = "각성치 획득 시", text = "Auto Fire" },
        },
    },
    {
        id = "rig_extreme_ultralight",
        name = "Extreme Ultralight Rig",
        nameEn = "Extreme Ultralight Rig",
        nameKo = "극단적 경량화 리그",
        rarity = "RARE",
        target = "any",
        tag = "RIG",
        description = "Reduces mounted module weight by 15%, applying a -10% penalty to all stat tags on that module.",
        descriptionEn = "Reduces mounted module weight by 15%, applying a -10% penalty to all stat tags on that module.",
        descriptionKo = "장착된 모듈의 중량 -15%, 장착된 모듈의 모든 태그에 -10%",
        modifiers = {
            weightMult = 0.85,
            allTagsPenalty = 0.10,
        },
        specRows = {
            { labelEn = "Weight", labelKo = "중량", value = -15, op = "percent", invertColor = true },
            { labelEn = "All Tags", labelKo = "모든 태그", value = -10, op = "percent", isNegative = true },
        },
    },
    {
        id = "rig_mass_optimization",
        name = "Mass Optimization Rig",
        nameEn = "Mass Optimization Rig",
        nameKo = "질량 최적화 리그",
        rarity = "UNCOMMON",
        target = "any",
        tag = "RIG",
        description = "Reduces mounted module weight by 10% and Power tag stats by 10%.",
        descriptionEn = "Reduces mounted module weight by 10% and Power tag stats by 10%.",
        descriptionKo = "장착된 모듈의 중량 -10%, 장착된 모듈의 Power -10%",
        modifiers = {
            weightMult = 0.90,
            tagPct = { power = -0.10 },
        },
        specRows = {
            { labelEn = "Weight", labelKo = "중량", value = -10, op = "percent", invertColor = true },
            { labelEn = "Power", labelKo = "위력(Power)", value = -10, op = "percent", isNegative = true },
        },
    },
    {
        id = "rig_fast_turret",
        name = "High-Speed Turret Rig",
        nameEn = "High-Speed Turret Rig",
        nameKo = "고속 포탑 리그",
        rarity = "UNCOMMON",
        target = "weapon",
        tag = "RIG",
        description = "Increases turret rotation speed by +20%.",
        descriptionEn = "Increases turret rotation speed by +20%.",
        descriptionKo = "포탑의 회전속도 +20%",
        modifiers = {},
        shipStats = {
            turretTurnSpeedMult = 0.20,
        },
        specRows = {
            { labelEn = "Turret Turn", labelKo = "포탑 회전속도", value = 20, op = "percent" },
        },
    },
    {
        id = "rig_rapid_regen",
        name = "Rapid Regen Rig",
        nameEn = "Rapid Regen Rig",
        nameKo = "신속 재생 리그",
        rarity = "UNCOMMON",
        target = "any",
        tag = "RIG",
        description = "Reduces shield regeneration delay by 50%, at the cost of -50% shield regeneration rate.",
        descriptionEn = "Reduces shield regeneration delay by 50%, at the cost of -50% shield regeneration rate.",
        descriptionKo = "실드 재생 지연시간 -50%, 실드 재생률 -50%",
        modifiers = {},
        shipStats = {
            shieldRegenMult = 0.50,
            shieldRegenDelayMult = 0.50,
        },
        specRows = {
            { labelEn = "Regen Delay", labelKo = "재생 지연", value = -50, op = "percent", invertColor = true },
            { labelEn = "Shield Regen", labelKo = "실드 재생률", value = -50, op = "percent", isNegative = true },
        },
    },
    {
        id = "rig_flywheel",
        name = "Flywheel Rig",
        nameEn = "Flywheel Rig",
        nameKo = "플라이 휠 리그",
        rarity = "UNCOMMON",
        target = "any",
        tag = "RIG",
        description = "Using brake grants the mounted module +25% Speed for 2 seconds.",
        descriptionEn = "Using brake grants the mounted module +25% Speed for 2 seconds.",
        descriptionKo = "브레이크 사용 시 2초간 장착된 모듈의 Speed +25%",
        modifiers = {
            onBrakeTagBuff = {
                duration = 2.0,
                tagPct = { speed = 0.25 },
            },
        },
        specRows = {
            { labelEn = "On Brake (2s)", labelKo = "제동 시 (2초)", text = "Speed +25%" },
        },
    },
    {
        id = "rig_velocity_ammo",
        name = "Velocity Ammo Rig",
        nameEn = "Velocity Ammo Rig",
        nameKo = "가속 탄환 리그",
        rarity = "RARE",
        target = "any",
        tag = "RIG",
        description = "Projectile weapons gain +1% damage per km/s of ship speed at the moment of firing (excludes beams and AoE).",
        descriptionEn = "Projectile weapons gain +1% damage per km/s of ship speed at the moment of firing (excludes beams and AoE).",
        descriptionKo = "발사 시점의 이동 속력(km/s)%만큼 투사체 무기의 피해량이 증가합니다. (레이저·범위 피해 제외)",
        modifiers = {},
        effects = {
            velocityAmmo = {
                pctPerKmPerSec = 0.01,
            },
        },
        specRows = {
            { labelEn = "Projectile DMG", labelKo = "투사체 피해", text = "+Speed(km/s)%" },
        },
    },
    {
        id = "rig_phase_amp",
        name = "Phase Amplification Rig",
        nameEn = "Phase Amplification Rig",
        nameKo = "위상 증폭 리그",
        rarity = "RARE",
        target = "any",
        tag = "RIG",
        description = "Activating a phase leap grants the mounted module +25% Power and +25% Range for 2 seconds.",
        descriptionEn = "Activating a phase leap grants the mounted module +25% Power and +25% Range for 2 seconds.",
        descriptionKo = "위상 도약 발동 시 2초간 장착된 모듈의 Power +25%, Range +25%",
        modifiers = {
            onPhaseShiftTagBuff = {
                duration = 2.0,
                tagPct = { power = 0.25, range = 0.25 },
            },
        },
        specRows = {
            { labelEn = "On Phase (2s)", labelKo = "위상 도약 시 (2초)", text = "Power/Range +25%" },
        },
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
