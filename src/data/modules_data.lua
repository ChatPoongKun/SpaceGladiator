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
        description = "Standard 3-shot spread turret. Fires reliably with zero energy cost.",
        descriptionEn = "Standard 3-shot spread turret. Fires reliably with zero energy cost.",
        descriptionKo = "기본 3발 확산탄. 발사 시 배터리 소모 없이 안정적으로 사격합니다.",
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
        description = "Launches a 6-missile curved salvo that explodes on impact.",
        descriptionEn = "Launches a 6-missile curved salvo that explodes on impact.",
        descriptionKo = "6발의 곡선 폭발 로켓을 연달아 사출합니다.",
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
            range = { "beamDuration" },
            speed = { "fireInterval", "beamTickInterval" },
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "Emits a sustained beam that inflicts continuous damage.",
        descriptionEn = "Emits a sustained beam that inflicts continuous damage.",
        descriptionKo = "지속적인 피해를 입히는 광선을 발사합니다.",
    },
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
        description = "Max Shield +400",
        descriptionEn = "Max Shield +400",
        descriptionKo = "최대 실드 +400",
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
        stats = { maxArmor = 700 },
        statTags = {
            power = { "maxArmor" },
        },
        description = "Max Armor +700",
        descriptionEn = "Max Armor +700",
        descriptionKo = "최대 아머 +700",
    },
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
            range = { "boostDuration" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Main propulsion unit. Provides thrust, boost (0.5s), turn rate (4.5 rad/s), and deceleration (550%/s); consumes 20/s EN during thrust and 250/s during boost.",
        descriptionEn = "Main propulsion unit. Provides thrust, boost (0.5s), turn rate (4.5 rad/s), and deceleration (550%/s); consumes 20/s EN during thrust and 250/s during boost.",
        descriptionKo = "메인 추진 모듈. 추진력·부스트(지속 0.5s)·선회 성능(4.5 rad/s)·감속 성능(550%/s)을 제공하며(속력 = 200*(추진력^0.8)/(무게^1.2) km/s), 가속 시 20/s, 부스트 시 250/s의 배터리를 소모합니다.",
    },
    {
        id = "core generator",
        name = "Core Generator",
        nameEn = "Core Generator",
        nameKo = "코어 제너레이터",
        category = "generator",
        rarity = "NORMAL",
        maxSockets = 2,
        weight = 16,
        stats = { maxBattery = 400, batteryRecharge = 100 },
        statTags = {
            power = { "maxBattery" },
            speed = { "batteryRecharge" },
        },
        description = "Compact reactor suited for lightweight hulls.",
        descriptionEn = "Compact reactor suited for lightweight hulls.",
        descriptionKo = "경량 기체에 어울리는 소형 제너레이터.",
    },

    -- =========================================================================
    -- Primary Weapons (New)
    -- =========================================================================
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
        fireInterval = 0.6,
        spreadDeg = 0,
        angleInaccuracy = 0,
        targetScatterRadius = 0,
        projectileSpeed = 950,
        projectileRange = 450,
        chargeMaxTime = 1.5,
        maxSockets = 3,
        weight = 34,
        baseBatteryCost = 50,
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
            cost = { "baseBatteryCost" },
        },
        description = "Charge up to 1.5s to fire a high-velocity piercing slug. Longer charges boost damage, range, and projectile speed.",
        descriptionEn = "Charge up to 1.5s to fire a high-velocity piercing slug. Longer charges boost damage, range, and projectile speed.",
        descriptionKo = "최대 1.5초간 에너지를 모아 강력한 관통탄을 발사합니다. 충전 시간이 길수록 피해량·사거리·탄속이 증가합니다.",
    },
    {
        id = "plasma claymore",
        name = "Plasma Claymore",
        nameEn = "Plasma Claymore",
        nameKo = "플라즈마 크레모어",
        category = "primary_weapon",
        rarity = "UNCOMMON",
        weaponIndex = 5,
        fireMode = "projectile",
        projectileStyle = "plasma_pellet",
        impactStyle = "plasma_burst",
        fireSfx = "projectile",
        impactSfx = "impact_projectile",
        damage = 38,
        shotCount = 9,
        fireInterval = 0.75,
        spreadDeg = 5.5,
        angleInaccuracy = 0.04,
        targetScatterRadius = 0,
        projectileSpeed = 760,
        projectileRange = 220,
        maxSockets = 3,
        weight = 24,
        baseBatteryCost = 35,
        effects = {
            projectileSpeedJitter = 0.12,
            pierce = { count = 0 },
            interceptProjectiles = { enabled = true, damage = 1, radiusBonus = 6, consumeOnHit = true },
        },
        statTags = {
            power = { "damage" },
            range = { "projectileRange" },
            speed = { "fireInterval", "projectileSpeed" },
            count = { "shotCount" },
            cost = { "baseBatteryCost" },
        },
        description = "Unleashes a dense forward burst of short-range plasma bolts capable of overlapping hits and destroying enemy projectiles.",
        descriptionEn = "Unleashes a dense forward burst of short-range plasma bolts capable of overlapping hits and destroying enemy projectiles.",
        descriptionKo = "전방을 향해 짧은 사거리의 플라즈마를 다수 발사합니다. 근접 중복 타격과 적 탄환 요격 및 파괴가 가능합니다.",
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
        description = "Reserves 40 EN and stocks up to 10 guided micro-missiles (1 per 0.3s), launching every 0.1s toward random targets in the aim cone.",
        descriptionEn = "Reserves 40 EN and stocks up to 10 guided micro-missiles (1 per 0.3s), launching every 0.1s toward random targets in the aim cone.",
        descriptionKo = "에너지를 상시 40 점유하며 0.3초마다 최대 10발까지 충전, 조준 방향 전방의 적을 무작위로 추적하는 미사일을 0.1초 간격으로 발사합니다.",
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
                lifetime = 14.0,
            },
        },
        statTags = {
            power = { "damage" },
            range = { "blastRadius" },
            speed = { "ammoRechargeInterval", "fireInterval" },
            count = { "ammoMax" },
            cost = { "baseBatteryCost" },
        },
        description = "Charges 1 proximity mine per 1.0s (up to 10) and ejects them in random directions every 0.2s. Detonates in a small area on contact.",
        descriptionEn = "Charges 1 proximity mine per 1.0s (up to 10) and ejects them in random directions every 0.2s. Detonates in a small area on contact.",
        descriptionKo = "1초마다 최대 10개까지 충전되며 발동 시 0.2초 간격으로 무작위 방향에 기폭 지뢰를 살포합니다.",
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
        description = "Fires a slow electromagnetic warhead that detonates across a wide radius, disabling enemy thrust and weapons for 3s.",
        descriptionEn = "Fires a slow electromagnetic warhead that detonates across a wide radius, disabling enemy thrust and weapons for 3s.",
        descriptionKo = "느리게 비행해 광범위하게 폭발하는 EMP탄을 발사합니다. 피격된 적은 3초간 공격과 추진이 불가능해집니다.",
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
        description = "Automatically deploys an escort assault drone every 5s (up to 3) that fires missiles at nearby hostiles. Consumes EN continuously.",
        descriptionEn = "Automatically deploys an escort assault drone every 5s (up to 3) that fires missiles at nearby hostiles. Consumes EN continuously.",
        descriptionKo = "조작 없이 5초마다 최대 3기까지 공격 드론을 자동 사출합니다. 드론은 독립 아머를 지니며 배터리를 상시 소모합니다.",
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
                canAttack = false,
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
        description = "Projects a roaming holographic duplicate of your ship that draws enemy targeting and fire. Passive until upgraded via Rigs.",
        descriptionEn = "Projects a roaming holographic duplicate of your ship that draws enemy targeting and fire. Passive until upgraded via Rigs.",
        descriptionKo = "적의 시선과 공격을 유인하는 기체 홀로그램 복제체를 전개합니다. (기본 상태에서는 공격하지 않음)",
    },

    -- =========================================================================
    -- Defense Modules
    -- =========================================================================
    {
        id = "medium plasma shield",
        name = "Medium Plasma Shield",
        nameEn = "Medium Plasma Shield",
        nameKo = "중형 플라스마 실드",
        category = "defense",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 22,
        stats = {
            maxShield = 350,
            shieldRegen = 95,
            shieldRegenBatteryCost = 75,
            shieldRegenDelayMod = 1.5,
        },
        statTags = {
            power = { "maxShield" },
            speed = { "shieldRegen", "shieldRegenDelayMod" },
            cost = { "shieldRegenBatteryCost" },
        },
        description = "Compact shield with a long recharge delay but exceptionally rapid shield regeneration rate.",
        descriptionEn = "Compact shield with a long recharge delay but exceptionally rapid shield regeneration rate.",
        descriptionKo = "총량은 낮고 재생 지연이 길지만, 재생 시작 시 매우 빠르게 실드를 복구하는 실드 모듈.",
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
            maxShield = 950,
            shieldRegen = 12,
            shieldRegenBatteryCost = 20,
            shieldRegenDelayMod = -0.5,
        },
        statTags = {
            power = { "maxShield" },
            speed = { "shieldRegen", "shieldRegenDelayMod" },
            cost = { "shieldRegenBatteryCost" },
        },
        description = "High-capacity shield barrier with a short recharge delay and slow, steady regeneration.",
        descriptionEn = "High-capacity shield barrier with a short recharge delay and slow, steady regeneration.",
        descriptionKo = "재생 속도는 매우 느리지만 재생 지연이 짧고 최대 용량이 매우 높은 대형 실드 모듈.",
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
            maxArmor = 550,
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
            range = { "damageRecoveryDuration" },
        },
        description = "Restores 50% of damage taken to armor over 4s. Only the highest-rate recovery stack ticks at a time; queued stacks take over on expiry.",
        descriptionEn = "Restores 50% of damage taken to armor over 4s. Only the highest-rate recovery stack ticks at a time; queued stacks take over on expiry.",
        descriptionKo = "피해를 받으면 받은 피해의 50%를 4초에 걸쳐 회복합니다. 중첩 시 가장 회복 속도가 높은 효과 하나만 적용되며 만료 시 다음 효과가 이어집니다.",
    },
    {
        id = "hassium alloy armor",
        name = "Hassium Alloy Armor",
        nameEn = "Hassium Alloy Armor",
        nameKo = "하슘 합금 장갑",
        category = "defense",
        rarity = "RARE",
        maxSockets = 2,
        weight = 28,
        stats = {
            maxArmor = 500,
            damageReduction = 0.20,
        },
        statTags = {
            power = { "maxArmor", "damageReduction" },
        },
        description = "Dense superheavy alloy plating that reduces all incoming damage by 20%.",
        descriptionEn = "Dense superheavy alloy plating that reduces all incoming damage by 20%.",
        descriptionKo = "아머 상승치는 평범하지만 받는 모든 피해를 20% 경감시켜주는 초고밀도 장갑.",
    },
    {
        id = "emergency hull reinforcement",
        name = "Emergency Hull Reinforcement",
        nameEn = "Emergency Hull Reinforcement",
        nameKo = "긴급 선체보강제",
        category = "defense",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 22,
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
        description = "Max Hull +5. On hull damage, restores 10% max armor over 4s (only the most recent trigger stays active).",
        descriptionEn = "Max Hull +5. On hull damage, restores 10% max armor over 4s (only the most recent trigger stays active).",
        descriptionKo = "선체(헐) +5. 헐 피격 시 4초에 걸쳐 최대 아머의 10%를 회복합니다. (가장 마지막 효과만 유지)",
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
            range = { "boostShieldRegenDuration" },
        },
        description = "Restores 100/s shield for 0.5s whenever boost activates. Uninterrupted by incoming hits; latest trigger refreshes duration.",
        descriptionEn = "Restores 100/s shield for 0.5s whenever boost activates. Uninterrupted by incoming hits; latest trigger refreshes duration.",
        descriptionKo = "부스터 발동 시 0.5초 동안 초당 100의 실드를 회복합니다. 피격당해도 중단되지 않으며 마지막 발동만 유지됩니다.",
    },

    -- =========================================================================
    -- Thruster Modules
    -- =========================================================================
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
            range = { "boostDuration" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Replaces boost acceleration with a 100px forward phase blink over 0.1s while still triggering boost effects.",
        descriptionEn = "Replaces boost acceleration with a 100px forward phase blink over 0.1s while still triggering boost effects.",
        descriptionKo = "부스트 사용 시 가속 대신 0.1초에 걸쳐 전방 100px로 위상 순간이동합니다. 부스트 발동 효과는 정상 적용됩니다.",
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
            range = { "boostDuration", "boostFlameLength" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Long 2.0s boost with moderate thrust and an extended afterburner exhaust plume that deals 10 damage every 0.1s.",
        descriptionEn = "Long 2.0s boost with moderate thrust and an extended afterburner exhaust plume that deals 10 damage every 0.1s.",
        descriptionKo = "부스트 추가 추진력은 낮지만 지속시간이 2초로 길며, 길어진 화염에 닿은 적에게 0.1초마다 10의 피해를 입힙니다.",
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
        description = "Disables boost in exchange for overwhelming turn rate and instant inertial braking control.",
        descriptionEn = "Disables boost in exchange for overwhelming turn rate and instant inertial braking control.",
        descriptionKo = "부스터 사용이 불가능한 대신 압도적인 선회 속도와 브레이크 감속 성능을 제공하는 추진기.",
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
            range = { "boostDuration" },
            speed = { "thrust", "turnSpeed" },
            cost = { "thrustBatteryCost", "boostCost" },
        },
        description = "Low-drain vector thruster with modest cruise speed, 0.2s micro-boosts, and minimal EN consumption.",
        descriptionEn = "Low-drain vector thruster with modest cruise speed, 0.2s micro-boosts, and minimal EN consumption.",
        descriptionKo = "순항 속도는 낮지만 에너지 소모가 매우 적으며 0.2초의 저비용 단기 부스트를 구사하는 고효율 엔진.",
    },

    -- =========================================================================
    -- Generator Modules
    -- =========================================================================
    {
        id = "kinetic dynamo",
        name = "Kinetic Dynamo",
        nameEn = "Kinetic Dynamo",
        nameKo = "키네틱 다이나모",
        category = "generator",
        rarity = "UNCOMMON",
        maxSockets = 2,
        weight = 18,
        stats = {
            maxBattery = 380,
            batteryRecharge = 25,
            decelEnergyGain = 1.0,
        },
        effects = {
            decelEnergy = {
                ratio = 1.0,
            },
        },
        statTags = {
            power = { "maxBattery", "decelEnergyGain" },
            speed = { "batteryRecharge" },
        },
        description = "Low passive recharge, but harvests kinetic energy equal to speed lost whenever your ship decelerates.",
        descriptionEn = "Low passive recharge, but harvests kinetic energy equal to speed lost whenever your ship decelerates.",
        descriptionKo = "기본 충전 속도는 매우 느리지만 기체 속력이 감소할 때마다 감소한 속력만큼 추가 에너지를 획득합니다.",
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
            batteryRecharge = 55,
        },
        statTags = {
            power = { "maxBattery" },
            speed = { "batteryRecharge" },
        },
        description = "Oversized capacitor bank offering massive energy storage at the cost of slower recharge.",
        descriptionEn = "Oversized capacitor bank offering massive energy storage at the cost of slower recharge.",
        descriptionKo = "재생 속도는 느리지만 압도적인 최대 에너지 총량을 제공하는 대용량 제너레이터.",
    },
    {
        id = "overdrive core",
        name = "Overdrive Core",
        nameEn = "Overdrive Core",
        nameKo = "오버드라이브 코어",
        category = "generator",
        rarity = "RARE",
        maxSockets = 2,
        weight = 20,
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
        description = "Allows drawing energy below 0 for up to 2s of Overdrive. Afterward, all module tagged stats suffer a 50% penalty until EN recovers above 0.",
        descriptionEn = "Allows drawing energy below 0 for up to 2s of Overdrive. Afterward, all module tagged stats suffer a 50% penalty until EN recovers above 0.",
        descriptionKo = "배터리가 0이 되어도 최대 2초간 오버드라이브로 에너지를 초과 소모할 수 있습니다. 종료 후 0 이상 회복 전까지 모든 모듈 태그 성능이 50% 감소합니다.",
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
