-- Module definitions for the ship hardpoint slot assembly system.
-- Categories: primary_weapon (주무기), secondary_weapon (보조무기),
-- defense (방호), thruster (추진기), generator (제너레이터).

local Rarity = require("src.data.rarity")
local I18n = require("src.core.i18n")

local ModulesData = {}

ModulesData.categories = {
    { id = "primary_weapon", name = "Primary", nameEn = "Primary", nameKo = "주무기", tag = "MAIN" },
    { id = "secondary_weapon", name = "Secondary", nameEn = "Secondary", nameKo = "보조무기", tag = "SUB" },
    { id = "defense", name = "Defense", nameEn = "Defense", nameKo = "방호", tag = "DEF" },
    { id = "thruster", name = "Thruster", nameEn = "Thruster", nameKo = "추진기", tag = "THR" },
    { id = "generator", name = "Generator", nameEn = "Generator", nameKo = "제너레이터", tag = "GEN" },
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
        label = "Power",
        labelEn = "Power",
        labelKo = "위력",
        color = { 1.00, 0.44, 0.42 }, -- Coral Red
    },
    range = {
        id = "range",
        short = "Rng",
        name = "RANGE",
        label = "Range",
        labelEn = "Range",
        labelKo = "범위",
        color = { 0.40, 0.94, 0.62 }, -- Emerald Green
    },
    speed = {
        id = "speed",
        short = "Spd",
        name = "SPEED",
        label = "Speed",
        labelEn = "Speed",
        labelKo = "속도",
        color = { 1.00, 0.85, 0.36 }, -- Lightning Gold
    },
    count = {
        id = "count",
        short = "Cnt",
        name = "COUNT",
        label = "Count",
        labelEn = "Count",
        labelKo = "수량",
        color = { 0.78, 0.56, 1.00 }, -- Vivid Violet
    },
    cost = {
        id = "cost",
        short = "Cst",
        name = "COST",
        label = "Cost",
        labelEn = "Cost",
        labelKo = "소모",
        color = { 0.38, 0.78, 1.00 }, -- Sky Blue
    },
}

ModulesData.list = {
    -- =========================================================================
    -- Primary Weapons
    -- =========================================================================
    {
        id = "spread turret",
        name = "Spread Turret",
        nameEn = "Spread Turret",
        nameKo = "확산탄 포탑",
        category = "primary_weapon",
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
        description = "Standard spread turret that scatters bolts across a forward arc. Fires reliably without consuming energy.",
        descriptionEn = "Standard spread turret that scatters bolts across a forward arc. Fires reliably without consuming energy.",
        descriptionKo = "전방으로 탄환을 넓게 뿌리는 기본 포탑. 에너지를 소모하지 않아 안정적으로 사격할 수 있습니다.",
    },
    {
        id = "standard missile pod",
        name = "Standard Missile Pod",
        nameEn = "Standard Missile Pod",
        nameKo = "중형 미사일 포드",
        category = "primary_weapon",
        rarity = "NORMAL",
        weaponIndex = 2,
        fireMode = "rocket",
        projectileStyle = "salvo_lance",
        impactStyle = "salvo_spark",
        fireSfx = "missile",
        impactSfx = "impact_missile",
        damage = 80,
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
        description = "Missile pod that ejects curved-trajectory warheads exploding across a wide area on impact.",
        descriptionEn = "Missile pod that ejects curved-trajectory warheads exploding across a wide area on impact.",
        descriptionKo = "측면으로 사출된 뒤 곡선 궤도로 목표를 향해 날아가 폭발하는 미사일 포드.",
    },
    {
        id = "laser emitter",
        name = "Laser Emitter",
        nameEn = "Laser Emitter",
        nameKo = "레이저 이미터",
        category = "primary_weapon",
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
        maxSockets = 3,
        weight = 29,
        baseBatteryCost = 250,
        statTags = {
            power = { "damage" },
            speed = { "fireInterval"},
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "High-output emitter that projects a sustained beam inflicting continuous thermal damage.",
        descriptionEn = "High-output emitter that projects a sustained beam inflicting continuous thermal damage.",
        descriptionKo = "목표를 정밀하게 관통하며 지속적인 열 피해를 입히는 고출력 광선 병기.",
    },
    {
        id = "railgun",
        name = "Railgun",
        nameEn = "Railgun",
        nameKo = "레일건",
        category = "primary_weapon",
        rarity = "UNCOMMON",
        weaponIndex = 4,
        fireMode = "projectile",
        projectileStyle = "rail_slug",
        impactStyle = "rail_pierce",
        fireSfx = "laser",
        impactSfx = "impact_laser",
        damage = 120,
        shotCount = 1,
        fireInterval = 1.2,
        spreadDeg = 0,
        angleInaccuracy = 0,
        targetScatterRadius = 0,
        projectileSpeed = 1250,
        projectileRange = 450,
        chargeMaxTime = 1.5,
        maxSockets = 3,
        weight = 34,
        baseBatteryCost = 50,
        extraBatteryCost = 70,
        effects = {
            charge = {
                maxTime = 1.5,
                damageMultMax = 4.0,
                rangeMultMax = 2.5,
                speedMultMax = 2.2,
                extraBatteryCost = 70,
            },
            pierce = {
                count = math.huge,
            },
        },
        statTags = {
            power = { "damage" },
            range = { "projectileRange" },
            speed = { "fireInterval", "projectileSpeed" },
            count = { "shotCount" },
            cost = { "baseBatteryCost", "extraBatteryCost"},
        },
        description = "Electromagnetic cannon that charges to fire a high-velocity piercing slug. Longer charges amplify power, range, and speed.",
        descriptionEn = "Electromagnetic cannon that charges to fire a high-velocity piercing slug. Longer charges amplify power, range, and speed.",
        descriptionKo = "에너지를 응축해 고속 관통탄을 발사하는 전자기포. 오래 충전할수록 위력과 사거리, 탄속이 크게 강화됩니다.",
    },
    {
        id = "plasma claymore",
        name = "Plasma Claymore",
        nameEn = "Plasma Claymore",
        nameKo = "플라즈마 크레모어",
        category = "primary_weapon",
        rarity = "UNCOMMON",
        weaponIndex = 5,
        fireMode = "beam",
        projectileStyle = "plasma_beam",
        impactStyle = "plasma_burst",
        fireSfx = "laser",
        impactSfx = "impact_laser",
        damage = 62,
        shotCount = 9,
        fireInterval = 1.05,
        spreadDeg = 5.5,
        angleInaccuracy = 0.04,
        targetScatterRadius = 0,
        projectileRange = 220,
        maxSockets = 3,
        weight = 24,
        baseBatteryCost = 35,
        effects = {
            interceptProjectiles = { enabled = true, damage = 1, radiusBonus = 6, consumeOnHit = false },
        },
        statTags = {
            power = { "damage" },
            range = { "projectileRange" },
            speed = { "fireInterval" },
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "Short-range projector that unleashes a fan of plasma laser beams capable of overlapping hits and intercepting enemy fire.",
        descriptionEn = "Short-range projector that unleashes a fan of plasma laser beams capable of overlapping hits and intercepting enemy fire.",
        descriptionKo = "전방 근거리로 여러 줄기의 고밀도 플라즈마 광선을 산개 발사하는 무장. 근접 중복 타격은 물론 날아오는 적 탄환을 요격해 파괴할 수 있습니다.",
    },
    {
        id = "homing missile",
        name = "Homing Missile",
        nameEn = "Homing Missile",
        nameKo = "호밍 미사일",
        category = "primary_weapon",
        rarity = "RARE",
        weaponIndex = 6,
        fireMode = "projectile",
        projectileStyle = "homing_dart",
        impactStyle = "scatter_ring",
        fireSfx = "missile",
        impactSfx = "impact_missile",
        damage = 55,
        shotCount = 1,
        fireInterval = 0.1,
        ammoMax = 10,
        ammoRechargeInterval = 0.3,
        spreadDeg = 6,
        angleInaccuracy = 0.03,
        targetScatterRadius = 0,
        projectileSpeed = 620,
        projectileRange = 780,
        maxSockets = 3,
        weight = 28,
        baseBatteryCost = 12,
        stats = {
            batteryReserve = 40,
        },
        effects = {
            homing = {
                enabled = true,
                turnRate = 3.2,
                mode = "forward_random",
                coneHalfAngleRad = math.rad(65),
            },
            ammo = {
                max = 10,
                rechargeInterval = 0.3,
                fireInterval = 0.1,
            },
        },
        statTags = {
            power = { "damage" },
            range = { "projectileRange" },
            speed = { "ammoRechargeInterval", "projectileSpeed" },
            count = { "ammoMax" },
            cost = { "baseBatteryCost", "batteryReserve" },
        },
        description = "Reserves a share of energy to stockpile guided micro-missiles, launching rapid volleys toward targets in the forward aim cone.",
        descriptionEn = "Reserves a share of energy to stockpile guided micro-missiles, launching rapid volleys toward targets in the forward aim cone.",
        descriptionKo = "일정 에너지를 상시 점유해 유도탄을 자동 비축하며, 조준 방향 전방의 적을 무작위로 추적하는 소형 미사일을 연속 사출합니다.",
    },

    {
        id = "arc tesla coil",
        name = "Arc Tesla Coil",
        nameEn = "Arc Tesla Coil",
        nameKo = "아크 테슬라 코일",
        category = "primary_weapon",
        rarity = "RARE",
        weaponIndex = 7,
        fireMode = "beam",
        projectileStyle = "tesla_beam",
        impactStyle = "tesla_arc",
        fireSfx = "laser",
        impactSfx = "impact_laser",
        damage = 105,
        shotCount = 1,
        fireInterval = 1.25,
        spreadDeg = 0,
        angleInaccuracy = 0,
        targetScatterRadius = 0,
        projectileRange = 540,
        chainCount = 3,
        chainRadius = 200,
        maxSockets = 3,
        weight = 26,
        baseBatteryCost = 28,
        effects = {
            chain = {
                count = 3,
                radius = 200,
                damageMult = 1.0,
            },
        },
        statTags = {
            power = { "damage" },
            range = { "projectileRange", "chainRadius" },
            speed = { "fireInterval" },
            count = { "chainCount" },
            cost = { "baseBatteryCost" },
        },
        description = "Fires an instantaneous electric arc beam that chains to nearby enemies on hit.",
        descriptionEn = "Fires an instantaneous electric arc beam that chains to nearby enemies on hit.",
        descriptionKo = "적을 타격하면 주변의 다른 적에게 연쇄 전격이 튕기는 광선형 테슬라 코일.",
    },
    {
        id = "spinup accelerator cannon",
        name = "Spin-Up Accelerator Cannon",
        nameEn = "Spin-Up Accelerator Cannon",
        nameKo = "스핀업 가속 캐논",
        category = "primary_weapon",
        rarity = "UNCOMMON",
        weaponIndex = 8,
        fireMode = "projectile",
        projectileStyle = "twin_dart",
        impactStyle = "scatter_ring",
        fireSfx = "projectile",
        impactSfx = "impact_projectile",
        damage = 32,
        shotCount = 1,
        fireInterval = 0.26,
        spinUpMinInterval = 0.06,
        spinUpRampTime = 3.0,
        spinUpDrainPerSec = 75,
        spinUpDecayRate = 1.5,
        spreadDeg = 3,
        angleInaccuracy = 0.05,
        targetScatterRadius = 0,
        projectileSpeed = 1020,
        projectileRange = 640,
        maxSockets = 3,
        weight = 31,
        baseBatteryCost = 0,
        effects = {
            spinUp = {
                drainPerSec = 75,
                rampTime = 3.0,
                decayRate = 1.5,
                minInterval = 0.06,
            },
        },
        statTags = {
            power = { "damage" },
            range = { "projectileRange" },
            speed = { "fireInterval", "spinUpMinInterval" },
            count = { "shotCount" },
            cost = { "spinUpDrainPerSec" },
        },
        description = "Rotary cannon that drains energy continuously while firing to steadily accelerate its fire rate.",
        descriptionEn = "Rotary cannon that drains energy continuously while firing to steadily accelerate its fire rate.",
        descriptionKo = "발사 중 초당 에너지를 소모하며 연사 속도가 점차 가속되는 회전식 가속 캐논.",
    },

    -- =========================================================================
    -- Secondary Weapons
    -- =========================================================================
    {
        id = "space mine",
        name = "Space Mine",
        nameEn = "Space Mine",
        nameKo = "스페이스 마인",
        category = "secondary_weapon",
        rarity = "NORMAL",
        fireMode = "mine",
        projectileStyle = "space_mine",
        impactStyle = "mine_blast",
        fireSfx = "missile",
        impactSfx = "impact_missile",
        damage = 110,
        shotCount = 1,
        fireInterval = 0.2,
        ammoMax = 10,
        ammoRechargeInterval = 1.0,
        blastRadius = 78,
        maxSockets = 3,
        weight = 20,
        baseBatteryCost = 10,
        effects = {
            ammo = {
                max = 10,
                rechargeInterval = 1.0,
                fireInterval = 0.2,
            },
            mine = {
                randomDirection = true,
                ejectSpeedMin = 155,
                ejectSpeedMax = 245,
                drag = 4.0,
                armDelay = 0.22,
                triggerRadius = 26,
                blastRadius = 78,
                lifetime = 4.0,
            },
        },
        statTags = {
            power = { "damage" },
            range = { "blastRadius" },
            speed = { "ammoRechargeInterval", "fireInterval" },
            count = { "ammoMax" },
            cost = { "baseBatteryCost" },
        },
        description = "Stockpiles proximity mines over time and scatters them in random directions, detonating when hostiles draw near or after a short delay.",
        descriptionEn = "Stockpiles proximity mines over time and scatters them in random directions, detonating when hostiles draw near or after a short delay.",
        descriptionKo = "시간이 지남에 따라 기뢰를 자동 비축해 주변 무작위 방향으로 살포하는 장치. 적이 접근하거나 사출 후 일정 시간이 지나면 스스로 폭발합니다.",
    },
    {
        id = "emp bomb",
        name = "EMP Bomb",
        nameEn = "EMP Bomb",
        nameKo = "EMP 폭탄",
        category = "secondary_weapon",
        rarity = "UNCOMMON",
        fireMode = "rocket",
        projectileStyle = "emp_orb",
        impactStyle = "emp_nova",
        fireSfx = "missile",
        impactSfx = "impact_laser",
        damage = 35,
        shotCount = 1,
        fireInterval = 10.0,
        spreadDeg = 0,
        angleInaccuracy = 0,
        targetScatterRadius = 0,
        projectileSpeed = 260,
        projectileRange = 560,
        blastRadius = 220,
        empDuration = 3.0,
        maxSockets = 3,
        weight = 26,
        baseBatteryCost = 100,
        effects = {
            linearFlight = true,
            emp = {
                duration = 3.0,
            },
        },
        statTags = {
            power = { "damage", "empDuration" },
            range = { "projectileRange", "blastRadius" },
            speed = { "fireInterval", "projectileSpeed" },
            cost = { "baseBatteryCost" },
        },
        description = "Slow-moving warhead that detonates in a wide electromagnetic pulse, temporarily disabling enemy thrust and weapons.",
        descriptionEn = "Slow-moving warhead that detonates in a wide electromagnetic pulse, temporarily disabling enemy thrust and weapons.",
        descriptionKo = "느리게 비행한 뒤 광범위한 전자기 펄스를 방출하는 폭탄. 휘말린 적의 추진과 무장 시스템을 일시적으로 마비시킵니다.",
    },
    {
        id = "assault drone bay",
        name = "Assault Drone Bay",
        nameEn = "Assault Drone Bay",
        nameKo = "어설트 드론 베이",
        category = "secondary_weapon",
        rarity = "RARE",
        fireMode = "drone_bay",
        fireSfx = "missile",
        impactSfx = "impact_missile",
        damage = 35,
        fireInterval = 0.85,
        droneSpawnInterval = 5.0,
        droneMaxCount = 3,
        droneArmor = 180,
        projectileSpeed = 620,
        projectileRange = 520,
        maxSockets = 3,
        weight = 32,
        baseBatteryCost = 0,
        stats = {
            passiveBatteryDrain = 12,
        },
        effects = {
            droneBay = {
                autoDeploy = true,
                maxCount = 3,
                spawnInterval = 5.0,
                armor = 180,
                radius = 11,
                fireInterval = 0.85,
                damage = 35,
                projectileSpeed = 620,
                projectileRange = 520,
                homing = true,
                homingTurnRate = 2.6,
            },
        },
        statTags = {
            power = { "damage", "droneArmor" },
            range = { "projectileRange" },
            speed = { "droneSpawnInterval", "fireInterval" },
            count = { "droneMaxCount" },
            cost = { "passiveBatteryDrain" },
        },
        description = "Automatically deploys armored escort drones that engage nearby hostiles with guided fire while drawing continuous energy.",
        descriptionEn = "Automatically deploys armored escort drones that engage nearby hostiles with guided fire while drawing continuous energy.",
        descriptionKo = "별도 조작 없이 호위 드론을 자동 사출하는 격납 모듈. 자체 장갑을 갖춘 드론이 적을 추격하며, 가동 중 에너지를 상시 소모합니다.",
    },
    {
        id = "hologram decoy generator",
        name = "Hologram Decoy Generator",
        nameEn = "Hologram Decoy Generator",
        nameKo = "홀로그램 디코이 생성기",
        category = "secondary_weapon",
        rarity = "RARE",
        fireMode = "decoy",
        fireSfx = "warp_arrive",
        damage = 35,
        fireInterval = 12.0,
        decoyDuration = 10.0,
        decoyArmor = 350,
        decoyMaxActive = 1,
        maxSockets = 3,
        weight = 22,
        baseBatteryCost = 80,
        effects = {
            decoy = {
                maxActive = 1,
                duration = 10.0,
                armor = 350,
                aggroRadius = 540,
                canAttack = true,
                damageMult = 0.5,
                attackInterval = 0.6,
                attackDamage = 35,
                projectileSpeed = 760,
                projectileRange = 500,
            },
        },
        statTags = {
            power = { "decoyArmor" },
            range = { "decoyDuration" },
            speed = { "fireInterval" },
            count = { "decoyMaxActive" },
            cost = { "baseBatteryCost" },
        },
        description = "Projects a holographic decoy of your ship that draws enemy fire and fights using your current primary weapon with reduced damage.",
        descriptionEn = "Projects a holographic decoy of your ship that draws enemy fire and fights using your current primary weapon with reduced damage.",
        descriptionKo = "기체와 같은 홀로그램 디코이를 생성해 적의 시선을 끌고 현재 장착한 주무기로 함께 싸우게 하는 장치. 디코이가 주는 피해는 감소합니다.",
    },

    {
        id = "kinetic barrier",
        name = "Kinetic Barrier",
        nameEn = "Kinetic Barrier",
        nameKo = "키네틱 보호막",
        category = "secondary_weapon",
        rarity = "UNCOMMON",
        fireMode = "kinetic_barrier",
        fireSfx = "boost",
        damage = 0,
        fireInterval = 0.1,
        barrierArcDeg = 60,
        barrierDamageReduction = 0.20,
        barrierDrainPerSec = 35,
        maxSockets = 2,
        weight = 22,
        baseBatteryCost = 0,
        effects = {
            kineticBarrier = {
                halfAngleDeg = 60,
                damageReduction = 0.20,
                drainPerSec = 35,
            },
        },
        statTags = {
            power = { "barrierDamageReduction" },
            range = { "barrierArcDeg" },
            cost = { "barrierDrainPerSec" },
        },
        description = "Projects a narrow forward barrier while held, reducing damage from that direction.",
        descriptionEn = "Projects a narrow forward barrier while held, reducing damage from that direction.",
        descriptionKo = "발동 중 전방에 좁은 방어막을 펼쳐 해당 방향에서 들어오는 피해를 줄입니다.",
    },
    {
        id = "stasis field projector",
        name = "Stasis Field Projector",
        nameEn = "Stasis Field Projector",
        nameKo = "역장 전개",
        category = "secondary_weapon",
        rarity = "RARE",
        fireMode = "rocket",
        projectileStyle = "stasis_orb",
        impactStyle = "stasis_nova",
        fireSfx = "missile",
        impactSfx = "impact_laser",
        damage = 15,
        shotCount = 1,
        fireInterval = 11.0,
        spreadDeg = 0,
        angleInaccuracy = 0,
        targetScatterRadius = 0,
        projectileSpeed = 240,
        projectileRange = 540,
        blastRadius = 260,
        slowDuration = 5.0,
        slowSpeedMult = 0.30,
        maxSockets = 3,
        weight = 28,
        baseBatteryCost = 110,
        effects = {
            linearFlight = true,
            slowField = {
                radius = 260,
                duration = 5.0,
                speedMult = 0.30,
            },
        },
        statTags = {
            power = { "slowDuration" },
            range = { "projectileRange", "blastRadius" },
            speed = { "fireInterval", "projectileSpeed" },
            cost = { "baseBatteryCost" },
        },
        description = "Launches a slow-moving orb that unfolds a wide stasis field, slowing enemy ships and projectiles inside.",
        descriptionEn = "Launches a slow-moving orb that unfolds a wide stasis field, slowing enemy ships and projectiles inside.",
        descriptionKo = "느린 탄으로 넓은 역장을 펼쳐 범위 안의 적과 적 탄환을 느리게 만듭니다.",
    },
    {
        id = "minigun",
        name = "Minigun",
        nameEn = "Minigun",
        nameKo = "미니건",
        category = "secondary_weapon",
        rarity = "NORMAL",
        fireMode = "projectile",
        projectileStyle = "twin_dart",
        impactStyle = "scatter_ring",
        fireSfx = "projectile",
        impactSfx = "impact_projectile",
        damage = 14,
        shotCount = 1,
        fireInterval = 0.09,
        spreadDeg = 4,
        angleInaccuracy = 0.06,
        targetScatterRadius = 0,
        projectileSpeed = 960,
        projectileRange = 540,
        maxSockets = 2,
        weight = 6,
        baseBatteryCost = 0,
        statTags = {
            power = { "damage" },
            range = { "projectileRange" },
            speed = { "fireInterval", "projectileSpeed" },
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "Ultralight rotary secondary weapon that fires rapid, low-damage projectiles without consuming battery.",
        descriptionEn = "Ultralight rotary secondary weapon that fires rapid, low-damage projectiles without consuming battery.",
        descriptionKo = "피해량은 낮지만 배터리를 전혀 소모하지 않으며 극도로 가벼운 고속 연사 보조 투사체 무기.",
    },
    {
        id = "small ion bomb",
        name = "Small Ion Bomb",
        nameEn = "Small Ion Bomb",
        nameKo = "소형 이온 폭탄",
        category = "secondary_weapon",
        rarity = "UNCOMMON",
        fireMode = "rocket",
        projectileStyle = "emp_orb",
        impactStyle = "emp_nova",
        fireSfx = "missile",
        impactSfx = "impact_missile",
        damage = 160,
        shotCount = 1,
        fireInterval = 3.5,
        spreadDeg = 8,
        angleInaccuracy = 0,
        targetScatterRadius = 0,
        projectileSpeed = 300,
        projectileRange = 520,
        blastRadius = 200,
        maxSockets = 3,
        weight = 18,
        baseBatteryCost = 65,
        effects = {
            linearFlight = true,
        },
        statTags = {
            power = { "damage" },
            range = { "projectileRange", "blastRadius" },
            speed = { "fireInterval", "projectileSpeed" },
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "Compact ion bomb that travels at moderate speed and detonates across a 20 km blast radius.",
        descriptionEn = "Compact ion bomb that travels at moderate speed and detonates across a 20 km blast radius.",
        descriptionKo = "적당한 속도로 비행해 반경 20 km 범위에 광역 이온 피해를 입히는 소형 폭탄.",
    },

    -- =========================================================================
    -- Defense Modules
    -- =========================================================================
    {
        id = "small pulse shield",
        name = "Small Pulse Shield",
        nameEn = "Small Pulse Shield",
        nameKo = "소형 펄스 실드",
        category = "defense",
        rarity = "NORMAL",
        maxSockets = 2,
        weight = 15,
        stats = {
            maxShield = 200,
            shieldRegen = 10,
            shieldRegenBatteryCost = 50,
            shieldRegenDelayMod = 0.5,
        },
        statTags = {
            power = { "maxShield" },
            speed = { "shieldRegen" },
            cost = { "shieldRegenBatteryCost" },
        },
        description = "Standard energy barrier generator that absorbs incoming impacts and recharges over time.",
        descriptionEn = "Standard energy barrier generator that absorbs incoming impacts and recharges over time.",
        descriptionKo = "외부 충격을 흡수하고 시간이 지나면 에너지를 소모해 복구되는 기본형 방어막 발생기.",
    },
    {
        id = "light reactive armor",
        name = "Light Reactive Armor",
        nameEn = "Light Reactive Armor",
        nameKo = "경량화 반응형 장갑",
        category = "defense",
        rarity = "NORMAL",
        maxSockets = 2,
        weight = 18,
        stats = { maxArmor = 200 },
        statTags = {
            power = { "maxArmor" },
        },
        description = "Lightweight outer armor plating that reinforces ship durability without excessive mass.",
        descriptionEn = "Lightweight outer armor plating that reinforces ship durability without excessive mass.",
        descriptionKo = "가벼운 중량으로 기체 외피를 보강해 내구력을 높여주는 표준 장갑판.",
    },
    {
        id = "high speed plasma shield",
        name = "High Speed Plasma Shield",
        nameEn = "High Speed Plasma Shield",
        nameKo = "고속 플라스마 실드",
        category = "defense",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 22,
        stats = {
            maxShield = 150,
            shieldRegen = 90,
            shieldRegenBatteryCost = 70,
            shieldRegenDelayMod = 2.5,
        },
        statTags = {
            power = { "maxShield" },
            speed = { "shieldRegen"},
            cost = { "shieldRegenBatteryCost" },
        },
        description = "Compact barrier with a long recharge delay that rapidly restores shield integrity once regeneration begins.",
        descriptionEn = "Compact barrier with a long recharge delay that rapidly restores shield integrity once regeneration begins.",
        descriptionKo = "방어막 용량이 작고 복구 시작까지 시간이 걸리지만, 재생이 개시되면 매우 빠른 속도로 실드를 회복하는 특수 방어막.",
    },
    {
        id = "large energy shield",
        name = "Large Energy Shield",
        nameEn = "Large Energy Shield",
        nameKo = "대형 에너지 실드",
        category = "defense",
        rarity = "RARE",
        maxSockets = 3,
        weight = 34,
        stats = {
            maxShield = 550,
            shieldRegen = 12,
            shieldRegenBatteryCost = 20,
            shieldRegenDelayMod = -0.5,
        },
        statTags = {
            power = { "maxShield" },
            speed = { "shieldRegen" },
            cost = { "shieldRegenBatteryCost" },
        },
        description = "High-capacity energy barrier with a brief recharge delay and slow, steady regeneration.",
        descriptionEn = "High-capacity energy barrier with a brief recharge delay and slow, steady regeneration.",
        descriptionKo = "재생 속도는 완만하지만 피격 후 빠르게 복구를 시작하며 압도적인 방어 용량을 제공하는 대형 에너지 방어막.",
    },
    {
        id = "shock absorbing armor",
        name = "Shock-Absorbing Armor",
        nameEn = "Shock-Absorbing Armor",
        nameKo = "충격 흡수 장갑",
        category = "defense",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 24,
        stats = {
            maxArmor = 250,
            damageRecoveryRatio = 0.50,
            damageRecoveryDuration = 4.0,
        },
        effects = {
            damageRecovery = {
                ratio = 0.50,
                duration = 4.0,
                layer = "armor",
                stackMode = "highest_rate",
            },
        },
        statTags = {
            power = { "maxArmor", "damageRecoveryRatio" },
        },
        description = "Specialized plating that gradually restores a portion of incoming damage to armor over time.",
        descriptionEn = "Specialized plating that gradually restores a portion of incoming damage to armor over time.",
        descriptionKo = "입은 피해의 일부를 일정 시간에 걸쳐 회복하는 특수 장갑.",
    },
    {
        id = "hassium alloy armor",
        name = "Hassium Alloy Armor",
        nameEn = "Hassium Alloy Armor",
        nameKo = "하슘 합금 장갑",
        category = "defense",
        rarity = "RARE",
        maxSockets = 2,
        weight = 32,
        stats = {
            maxArmor = 520,
            damageReduction = 0.20,
        },
        statTags = {
            power = { "maxArmor", "damageReduction" },
        },
        description = "Superheavy alloy plating engineered to reduce all incoming damage across every layer.",
        descriptionEn = "Superheavy alloy plating engineered to reduce all incoming damage across every layer.",
        descriptionKo = "초고밀도 합금으로 제작되어 기체가 받는 모든 유형의 피해를 일정 비율 경감시키는 중장갑.",
    },
    {
        id = "emergency hull reinforcement",
        name = "Emergency Hull Reinforcement",
        nameEn = "Emergency Hull Reinforcement",
        nameKo = "긴급 선체보강제",
        category = "defense",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 38,
        stats = {
            maxHull = 5,
            hullHitArmorRegenPct = 0.10,
            hullHitArmorRegenDuration = 4.0,
        },
        effects = {
            onHullHitArmorRegen = {
                percent = 0.10,
                duration = 4.0,
                stackMode = "latest",
            },
        },
        statTags = {
            power = { "maxHull", "hullHitArmorRegenPct" },
            range = { "hullHitArmorRegenDuration" },
        },
        description = "Reinforces structural hull integrity and triggers emergency armor regeneration whenever the hull takes direct damage.",
        descriptionEn = "Reinforces structural hull integrity and triggers emergency armor regeneration whenever the hull takes direct damage.",
        descriptionKo = "기체 선체 구조를 보강하는 방호 장치. 선체가 직접 피해를 입으면 비상 복구가 작동해 장갑을 서서히 회복시킵니다.",
    },
    {
        id = "overcharge barrier coil",
        name = "Overcharge Barrier Coil",
        nameEn = "Overcharge Barrier Coil",
        nameKo = "과충전 배리어 코일",
        category = "defense",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 16,
        stats = {
            maxShield = 150,
            boostShieldRegenRate = 100,
            boostShieldRegenDuration = 0.5,
        },
        effects = {
            onBoostShieldRegen = {
                rate = 100,
                duration = 0.5,
                stackMode = "latest",
                uninterruptible = true,
            },
        },
        statTags = {
            power = { "maxShield", "boostShieldRegenRate" },
        },
        description = "Converts boost surge output into a brief, uninterruptible burst of shield regeneration whenever boost activates.",
        descriptionEn = "Converts boost surge output into a brief, uninterruptible burst of shield regeneration whenever boost activates.",
        descriptionKo = "부스트 발동 시 잉여 출력을 전환해 짧은 시간 동안 실드를 강제 회복하는 코일.",
    },

    {
        id = "defense drone bay",
        name = "Defense Drone",
        nameEn = "Defense Drone",
        nameKo = "디펜스 드론",
        category = "defense",
        rarity = "RARE",
        maxSockets = 3,
        weight = 28,
        stats = {
            maxShield = 80,
            passiveBatteryDrain = 10,
            droneSpawnInterval = 5.0,
            droneMaxCount = 2,
            droneArmor = 160,
            interceptRadius = 200,
            interceptCooldown = 0.45,
        },
        effects = {
            droneBay = {
                role = "defense",
                autoDeploy = true,
                maxCount = 2,
                spawnInterval = 5.0,
                armor = 160,
                radius = 11,
                interceptRadius = 200,
                interceptCooldown = 0.45,
                interceptDamage = 1,
            },
        },
        statTags = {
            power = { "maxShield", "droneArmor" },
            range = { "interceptRadius" },
            speed = { "droneSpawnInterval", "interceptCooldown" },
            count = { "droneMaxCount" },
            cost = { "passiveBatteryDrain" },
        },
        description = "Automatically deploys point-defense drones that intercept nearby hostile projectiles.",
        descriptionEn = "Automatically deploys point-defense drones that intercept nearby hostile projectiles.",
        descriptionKo = "방어 드론을 자동으로 전개해 주변의 적 탄환을 요격합니다.",
    },
    {
        id = "phase evasion membrane",
        name = "Phase Evasion Membrane",
        nameEn = "Phase Evasion Membrane",
        nameKo = "위상 회피막",
        category = "defense",
        rarity = "RARE",
        maxSockets = 2,
        weight = 12,
        stats = {
            maxShield = 100,
            evasionSpeedThreshold = 200,
            evasionChance = 0.50,
        },
        effects = {
            speedEvasion = {
                minSpeedPx = 200,
                chance = 0.50,
            },
        },
        statTags = {
            power = { "maxShield", "evasionChance" },
            speed = { "evasionSpeedThreshold" },
        },
        description = "Lightweight phase veil that grants a chance to evade enemy projectiles at high speed.",
        descriptionEn = "Lightweight phase veil that grants a chance to evade enemy projectiles at high speed.",
        descriptionKo = "고속 이동 중 적 탄환을 일정 확률로 회피하는 경량 위상막.",
    },

    -- =========================================================================
    -- Thruster Modules
    -- =========================================================================
    {
        id = "small drift thruster",
        name = "Small Drift Thruster",
        nameEn = "Small Drift Thruster",
        nameKo = "소형 드리프트 추진기",
        category = "thruster",
        rarity = "NORMAL",
        maxSockets = 1,
        weight = 7,
        stats = { thrust = 80, boostThrust = 300, boostDuration = 0.5, turnSpeed = 4.5, brake = 3.0, boostCost = 250, thrustBatteryCost = 20 },
        statTags = {
            power = { "boostThrust", "brake" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Standard thruster unit that balances acceleration, turning, braking, and boost control.",
        descriptionEn = "Standard thruster unit that balances acceleration, turning, braking, and boost control.",
        descriptionKo = "우주선의 가속과 회전, 감속을 균형 있게 제어하는 표준 추진기.",
    },
    {
        id = "phase shift thruster",
        name = "Phase Shift Thruster",
        nameEn = "Phase Shift Thruster",
        nameKo = "위상 이동 추진기",
        category = "thruster",
        rarity = "RARE",
        maxSockets = 2,
        weight = 12,
        stats = {
            thrust = 75,
            boostThrust = 0,
            boostDuration = 0.1,
            phaseShiftDistance = 100,
            turnSpeed = 5.0,
            brake = 3.2,
            boostCost = 700,
            thrustBatteryCost = 20,
        },
        effects = {
            phaseShift = {
                distance = 100,
                duration = 0.1,
            },
        },
        statTags = {
            power = { "phaseShiftDistance", "brake" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Specialized thruster that replaces standard boost acceleration with a rapid forward phase blink while still triggering boost effects.",
        descriptionEn = "Specialized thruster that replaces standard boost acceleration with a rapid forward phase blink while still triggering boost effects.",
        descriptionKo = "부스트 사용 시 일반 가속 대신 전방으로 짧게 위상 도약하는 특수 추진기. 부스트 발동 연계 효과도 정상적으로 적용됩니다.",
    },
    {
        id = "afterburner fuel thruster",
        name = "Afterburner Fuel Thruster",
        nameEn = "Afterburner Fuel Thruster",
        nameKo = "애프터버너 연료 추진기",
        category = "thruster",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 14,
        stats = {
            thrust = 75,
            boostThrust = 170,
            boostDuration = 2.0,
            turnSpeed = 4.2,
            brake = 2.8,
            boostCost = 140,
            thrustBatteryCost = 22,
            boostFlameDamage = 10,
            boostFlameLength = 190,
        },
        effects = {
            boostFlame = {
                damage = 10,
                tickInterval = 0.1,
                length = 190,
                width = 30,
                visualScale = 2.3,
            },
        },
        statTags = {
            power = { "boostThrust", "boostFlameDamage" },
            speed = { "thrust", "turnSpeed" },
            range = { "boostFlameLength" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Fuel-injected thruster delivering prolonged boost with a trailing superheated exhaust plume that burns enemies on contact.",
        descriptionEn = "Fuel-injected thruster delivering prolonged boost with a trailing superheated exhaust plume that burns enemies on contact.",
        descriptionKo = "가속력은 완만하지만 부스트를 길게 유지하는 연료식 추진기. 후방으로 길게 뿜어지는 고열 화염에 닿은 적에게 지속 피해를 입힙니다.",
    },
    {
        id = "inertial control thruster",
        name = "Inertial Control Thruster",
        nameEn = "Inertial Control Thruster",
        nameKo = "관성 제어 추진기",
        category = "thruster",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 11,
        stats = {
            thrust = 85,
            boostThrust = 0,
            boostDuration = 0,
            turnSpeed = 10.5,
            brake = 9.0,
            boostCost = 0,
            thrustBatteryCost = 18,
        },
        effects = {
            disableBoost = true,
        },
        statTags = {
            power = { "brake" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost" },
        },
        description = "Precision maneuvering thruster that trades away boost capability for overwhelming turn rate and instant inertial braking.",
        descriptionEn = "Precision maneuvering thruster that trades away boost capability for overwhelming turn rate and instant inertial braking.",
        descriptionKo = "부스트 기능을 제거한 대신 압도적인 선회력과 즉각적인 제동 성능을 구현한 정밀 기동 추진기.",
    },
    {
        id = "vector engine",
        name = "Vector Engine",
        nameEn = "Vector Engine",
        nameKo = "벡터 엔진",
        category = "thruster",
        rarity = "NORMAL",
        maxSockets = 2,
        weight = 9,
        stats = {
            thrust = 52,
            boostThrust = 280,
            boostDuration = 0.2,
            turnSpeed = 5.2,
            brake = 3.6,
            boostCost = 70,
            thrustBatteryCost = 6,
        },
        statTags = {
            power = { "boostThrust", "brake" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "High-efficiency thruster with modest cruise speed, minimal energy draw, and economical short micro-boosts.",
        descriptionEn = "High-efficiency thruster with modest cruise speed, minimal energy draw, and economical short micro-boosts.",
        descriptionKo = "순항 속도는 완만하지만 에너지 소비가 극도로 낮으며, 부담 없이 짧은 부스트를 반복할 수 있는 고효율 추진기.",
    },

    {
        id = "ultralight ion engine",
        name = "Ultralight Ion Engine",
        nameEn = "Ultralight Ion Engine",
        nameKo = "초경량 이온엔진",
        category = "thruster",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 3,
        stats = {
            thrust = 70,
            boostThrust = 220,
            boostDuration = 0.45,
            turnSpeed = 9.5,
            brake = 1.1,
            boostCost = 140,
            thrustBatteryCost = 4,
        },
        statTags = {
            power = { "boostThrust", "brake" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Featherweight ion thruster with minimal braking, blistering turn rate, and ultra-low cruise energy draw.",
        descriptionEn = "Featherweight ion thruster with minimal braking, blistering turn rate, and ultra-low cruise energy draw.",
        descriptionKo = "무게가 극도로 가볍고 순항 배터리 소모가 매우 낮은 이온엔진. 감속 성능은 낮지만 회전 속도가 매우 높습니다.",
    },
    {
        id = "heavy warp driver",
        name = "Heavy Warp Driver",
        nameEn = "Heavy Warp Driver",
        nameKo = "헤비 워프 드라이버",
        category = "thruster",
        rarity = "RARE",
        maxSockets = 2,
        weight = 48,
        stats = {
            thrust = 165,
            boostThrust = 380,
            boostDuration = 0.65,
            turnSpeed = 3.2,
            brake = 2.6,
            boostCost = 300,
            thrustBatteryCost = 32,
        },
        statTags = {
            power = { "brake" },
            speed = { "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Massive heavy-duty warp thruster whose untagged thrust output is completely immune to weight overload penalties.",
        descriptionEn = "Massive heavy-duty warp thruster whose untagged thrust output is completely immune to weight overload penalties.",
        descriptionKo = "매우 무겁지만 추진력에 스탯 태그가 없어 중량 과적 패널티의 영향을 전혀 받지 않는 중량급 추진기.",
    },

    -- =========================================================================
    -- Generator Modules
    -- =========================================================================
    {
        id = "core generator",
        name = "Core Generator",
        nameEn = "Core Generator",
        nameKo = "코어 제너레이터",
        category = "generator",
        rarity = "NORMAL",
        maxSockets = 2,
        weight = 8,
        stats = { maxBattery = 400, batteryRecharge = 50 },
        statTags = {
            power = { "maxBattery" },
            speed = { "batteryRecharge" },
        },
        description = "Standard compact reactor that supplies ship systems with steady energy capacity and recharge.",
        descriptionEn = "Standard compact reactor that supplies ship systems with steady energy capacity and recharge.",
        descriptionKo = "기체 전반에 안정적으로 동력을 공급하고 에너지를 충전하는 표준 소형 제너레이터.",
    },
    {
        id = "kinetic dynamo",
        name = "Kinetic Dynamo",
        nameEn = "Kinetic Dynamo",
        nameKo = "키네틱 다이나모",
        category = "generator",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 12,
        stats = {
            maxBattery = 380,
            batteryRecharge = 15,
            decelEnergyGain = 0.2,
        },
        effects = {
            decelEnergy = {
                ratio = 0.2,
            },
        },
        statTags = {
            power = { "maxBattery", "decelEnergyGain" },
            speed = { "batteryRecharge" },
        },
        description = "Regenerative dynamo with slow passive recharge that harvests kinetic energy whenever your ship decelerates.",
        descriptionEn = "Regenerative dynamo with slow passive recharge that harvests kinetic energy whenever your ship decelerates.",
        descriptionKo = "자연 충전 속도는 느리지만 기체가 감속할 때마다 운동 에너지를 회수해 동력으로 전환하는 회생 제너레이터.",
    },
    {
        id = "high capacity capacitor",
        name = "High-Capacity Capacitor",
        nameEn = "High-Capacity Capacitor",
        nameKo = "고용량 캐퍼시터",
        category = "generator",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 26,
        stats = {
            maxBattery = 1000,
            batteryRecharge = 30,
        },
        statTags = {
            power = { "maxBattery" },
            speed = { "batteryRecharge" },
        },
        description = "Oversized capacitor bank offering vast energy reserves at the cost of slower recharge.",
        descriptionEn = "Oversized capacitor bank offering vast energy reserves at the cost of slower recharge.",
        descriptionKo = "충전 속도는 완만하지만 방대한 에너지를 비축해 고출력 무장과 기동을 뒷받침하는 대용량 축전기.",
    },
    {
        id = "overdrive core",
        name = "Overdrive Core",
        nameEn = "Overdrive Core",
        nameKo = "오버드라이브 코어",
        category = "generator",
        rarity = "RARE",
        maxSockets = 2,
        weight = 17,
        stats = {
            maxBattery = 350,
            batteryRecharge = 85,
            overdriveDuration = 2.0,
            overdrivePenalty = 0.50,
        },
        effects = {
            overdrive = {
                maxDuration = 2.0,
                recoveryPenalty = 0.50,
            },
        },
        statTags = {
            power = { "maxBattery" },
            range = { "overdriveDuration" },
            speed = { "batteryRecharge" },
        },
        description = "High-risk core that can briefly draw power beyond depletion into Overdrive, imposing a heavy performance penalty until energy recovers.",
        descriptionEn = "High-risk core that can briefly draw power beyond depletion into Overdrive, imposing a heavy performance penalty until energy recovers.",
        descriptionKo = "에너지가 바닥나도 잠시 동안 한계를 넘어 동력을 인출할 수 있는 노심. 종료 후 에너지가 회복될 때까지 모듈 성능이 크게 저하됩니다.",
    },
    {
        id = "burst generator",
        name = "Burst Generator",
        nameEn = "Burst Generator",
        nameKo = "버스트 제너레이터",
        category = "generator",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 14,
        stats = {
            maxBattery = 400,
            batteryRecharge = 250,
            batteryRechargeDelay = 0.75,
        },
        effects = {
            batteryRechargeDelay = {
                duration = 0.75,
            },
        },
        statTags = {
            power = { "maxBattery" },
            speed = { "batteryRecharge" },
        },
        description = "Delivers exceptionally rapid battery recharge, but briefly pauses charging whenever energy is spent.",
        descriptionEn = "Delivers exceptionally rapid battery recharge, but briefly pauses charging whenever energy is spent.",
        descriptionKo = "배터리 충전 속도가 매우 높지만, 에너지를 소모할 때마다 충전이 잠시 중단됩니다.",
    },
    {
        id = "reactive pulse reactor",
        name = "Reactive Pulse Reactor",
        nameEn = "Reactive Pulse Reactor",
        nameKo = "리액티브 펄스 리액터",
        category = "generator",
        rarity = "RARE",
        maxSockets = 2,
        weight = 16,
        stats = {
            maxBattery = 380,
            batteryRecharge = 90,
            shieldRegenMultBonus = 1.0,
            shieldRegenCostMultBonus = 1.0,
            fullShieldRechargeBonus = 1.0,
        },
        effects = {
            reactivePulse = {
                shieldRegenMultBonus = 1.0,
                shieldRegenCostMultBonus = 1.0,
                fullShieldRechargeBonus = 1.0,
            },
        },
        statTags = {
            power = { "maxBattery" },
            speed = { "batteryRecharge", "shieldRegenMultBonus" },
        },
        description = "Speeds up shield regeneration at a higher energy cost and recharges the battery faster while shields are full.",
        descriptionEn = "Speeds up shield regeneration at a higher energy cost and recharges the battery faster while shields are full.",
        descriptionKo = "에너지를 더 소모해 실드를 빠르게 회복하며, 실드가 가득 차면 배터리 충전이 빨라집니다.",
    },
    {
        id = "impact converter",
        name = "Impact Converter",
        nameEn = "Impact Converter",
        nameKo = "임팩트 컨버터",
        category = "generator",
        rarity = "RARE",
        maxSockets = 2,
        weight = 34,
        stats = {
            maxBattery = 480,
            batteryRecharge = 32,
            damageReduction = 0.10,
            damageToBatteryRatio = 0.50,
            knockbackReduction = 0.50,
        },
        effects = {
            damageReduction = 0.10,
            damageToBattery = {
                ratio = 0.50,
            },
            knockbackReduction = 0.50,
        },
        statTags = {
            power = { "maxBattery", "damageToBatteryRatio" },
            speed = { "batteryRecharge" },
        },
        description = "Heavy, slow-recharging core that reduces incoming damage and knockback, and converts some damage taken into battery charge.",
        descriptionEn = "Heavy, slow-recharging core that reduces incoming damage and knockback, and converts some damage taken into battery charge.",
        descriptionKo = "무겁고 충전이 느리지만, 받는 피해와 피격 시 밀림을 줄이고 받은 피해의 일부를 배터리 충전으로 전환합니다.",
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
    assert(ModulesData.byId[def.id] == nil,
        string.format("Duplicate module id '%s'", tostring(def.id)))
    ModulesData.byId[def.id] = def
    if def.weaponIndex then
        ModulesData.byWeaponIndex[def.weaponIndex] = def
    end
end

function ModulesData.isWeaponCategory(categoryId)
    return categoryId == "primary_weapon" or categoryId == "secondary_weapon"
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
    ammoRechargeInterval = true,
    droneSpawnInterval = true,
    chargeMaxTime = true,
    spinUpMinInterval = true,
    interceptCooldown = true,
    batteryRechargeDelay = true,
    evasionSpeedThreshold = true,
}
ModulesData.SIGNED_DELAY_STATS = {
    shieldRegenDelayMod = true,
}
ModulesData.INTEGER_MIN1_STATS = {
    shotCount = true,
    burstCount = true,
    ammoMax = true,
    droneMaxCount = true,
    maxHull = true,
    decoyMaxActive = true,
    chainCount = true,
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

function ModulesData.applyTagPenalties(defOrId, statKey, value, overloadPenalty, extraPenalty)
    local v = ModulesData.applyOverloadPenalty(defOrId, statKey, value, overloadPenalty)
    if v ~= nil and (tonumber(extraPenalty) or 0) > 0 then
        v = ModulesData.applyOverloadPenalty(defOrId, statKey, v, extraPenalty)
    end
    return v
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

function ModulesData.getName(defOrId)
    local def = type(defOrId) == "table" and defOrId or ModulesData.get(defOrId)
    if not def then return "" end
    return I18n.pick(def.nameEn or def.name, def.nameKo or def.name)
end

function ModulesData.getDescription(defOrId)
    local def = type(defOrId) == "table" and defOrId or ModulesData.get(defOrId)
    if not def then return "" end
    return I18n.pick(def.descriptionEn or def.description, def.descriptionKo or def.description)
end

function ModulesData.getCategoryLabel(categoryId)
    local cat = ModulesData.categoryById[categoryId]
    if not cat then return tostring(categoryId or "") end
    return I18n.pick(cat.nameEn or cat.name, cat.nameKo or cat.name)
end

return ModulesData
