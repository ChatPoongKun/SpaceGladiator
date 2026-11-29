-- Ship chassis definitions for the Armory assembly system.
-- Each chassis defines its base hull/armor (and optional future shield or special
-- effects) plus the grid shape overlaid on top of the ship silhouette.

local ChassisData = {}

ChassisData.DEFAULT_ID = "striker"

ChassisData.list = {
    {
        id = "striker",
        code = "STR-01",
        name = "스트라이커 MK-I",
        locked = false,
        description = "균형 잡힌 삼각 날개 구조의 표준 글래디에이터 섀시. 기본 장갑과 선체만 제공하며 모듈 조립으로 완성됩니다.",
        specialEffect = nil,
        baseStats = {
            weight = 50,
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
            wrapBonusSpeed = 0,
            turnSpeed = 4.5,
            brake = 0,
        },
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
        },
    },
    {
        id = "vanguard",
        code = "VNG-02",
        name = "뱅가드",
        locked = true,
        description = "뛰어난 기동성과 방호력을 바탕으로 한 충각 전략에 특화된 섀시. 충돌 피해와 관련한 어드밴티지를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
        },
    },
    {
        id = "destroyer",
        code = "DST-03",
        name = "디스트로이어",
        locked = true,
        description = "안정적인 기동성과 높은 화력을 기반으로 원거리에서 다수의 탄막을 뿌려대는 전투에 특화된 섀시. 탄막 수 증가 효과들을 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
        },
    },
    {
        id = "juggernaut",
        code = "JUG-04",
        name = "저거넛",
        locked = true,
        description = "높은 아머와 헐을 보유해 느리지만 묵직한 전투 감각을 가진 섀시. 헐을 활용한 특수 효과들을 보유.",
        specialEffect = "???",
        baseStats = nil,
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
        },
    },
    {
        id = "hive",
        code = "HIV-05",
        name = "하이브",
        locked = true,
        description = "느리지만 높은 방호력을 기반으로 다양한 드론을 활용해 전투를 펼치는 섀시. 드론의 효과를 증가시키는 효과를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
        },
    },
    {
        id = "aegis",
        code = "AEG-06",
        name = "이지스",
        locked = true,
        description = "적을 느리게 만들거나 공격을 약화시키는 등 적을 무력화하는 전자전에 특화된 섀시. 적을 무력화하는 부가효과를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
        },
    },
    {
        id = "reaper",
        code = "RPR-07",
        name = "리퍼",
        locked = true,
        description = "높은 실드와 배터리를 기반으로 상대의 탄막을 제거하고 화려한 근접 범위 공격을 펼치는 데 특화된 섀시. 적과 거리가 가까울수록 어드밴티지를 얻는 효과를 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
        },
    },
    {
        id = "specter",
        code = "SPC-08",
        name = "스펙터",
        locked = true,
        description = "신출귀몰한 기동력으로 적의 공격을 회피하고 반격하는 데 특화된 섀시. 조건에 따라 적을 자동으로 공격하는 특수 효과들을 다수 보유.",
        specialEffect = "???",
        baseStats = nil,
        grid = {
            rows = 3,
            cols = 5,
            mask = {
                { 0, 0, 1, 0, 0 },
                { 0, 1, 1, 1, 0 },
                { 1, 1, 1, 1, 1 },
            },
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

return ChassisData
