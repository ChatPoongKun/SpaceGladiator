-- Headless Lua->JSON SSOT exporter for Unity migration (Phase 0).
-- Converts Y-down coordinates/angles into Unity +Y Up, CCW convention.

local function jsonEscape(s)
    local map = {
        ['"'] = '\\"',
        ['\\'] = '\\\\',
        ['\b'] = '\\b',
        ['\f'] = '\\f',
        ['\n'] = '\\n',
        ['\r'] = '\\r',
        ['\t'] = '\\t',
    }
    return s:gsub('[%z\1-\31\\"]', function(c)
        return map[c] or string.format("\\u%04x", string.byte(c))
    end)
end

local function isArray(tbl)
    local maxIdx = 0
    local count = 0
    for k, _ in pairs(tbl) do
        if type(k) ~= "number" or k <= 0 or math.floor(k) ~= k then
            return false, 0
        end
        if k > maxIdx then maxIdx = k end
        count = count + 1
    end
    if count == 0 then
        return true, 0
    end
    return maxIdx == count, count
end

local OBJECT_KEYS = {
    modifiers = true,
    shipStats = true,
    effects = true,
    statTags = true,
    hardpoints = true,
    strings = true,
    en = true,
    ko = true,
    tagAdd = true,
    tagPct = true,
    onBrakeTagBuff = true,
    onPhaseShiftTagBuff = true,
}

local function encodeValue(val, indent, keyName)
    local t = type(val)
    if val == nil then
        return "null"
    elseif t == "boolean" then
        return val and "true" or "false"
    elseif t == "number" then
        if val ~= val or val == math.huge or val == -math.huge then
            return "null"
        end
        if math.floor(val) == val and math.abs(val) < 9007199254740992 then
            return string.format("%d", val)
        end
        return string.format("%.10g", val)
    elseif t == "string" then
        return '"' .. jsonEscape(val) .. '"'
    elseif t == "table" then
        local arr, count = isArray(val)
        local pad = string.rep("  ", indent)
        local innerPad = string.rep("  ", indent + 1)
        if arr then
            if count == 0 then
                if keyName and OBJECT_KEYS[keyName] then
                    return "{}"
                end
                return "[]"
            end
            local allPrimitive = true
            for i = 1, count do
                if type(val[i]) == "table" then
                    allPrimitive = false
                    break
                end
            end
            local parts = {}
            for i = 1, count do
                parts[i] = encodeValue(val[i], indent + 1, nil)
            end
            if allPrimitive and count <= 16 then
                return "[" .. table.concat(parts, ", ") .. "]"
            end
            return "[\n" .. innerPad .. table.concat(parts, ",\n" .. innerPad) .. "\n" .. pad .. "]"
        else
            local keys = {}
            for k, v in pairs(val) do
                if v ~= nil and type(v) ~= "function" and type(v) ~= "userdata" and type(v) ~= "thread" then
                    keys[#keys + 1] = tostring(k)
                end
            end
            if #keys == 0 then
                return "{}"
            end
            table.sort(keys)
            local parts = {}
            for _, k in ipairs(keys) do
                local rawVal = val[k]
                if rawVal == nil and tonumber(k) ~= nil then
                    rawVal = val[tonumber(k)]
                end
                parts[#parts + 1] = innerPad .. '"' .. jsonEscape(k) .. '": ' .. encodeValue(rawVal, indent + 1, k)
            end
            return "{\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "}"
        end
    end
    return "null"
end

local function writeJsonFile(path, data)
    local f, err = io.open(path, "wb")
    if not f then
        error("Failed to open output file '" .. tostring(path) .. "': " .. tostring(err))
    end
    f:write(encodeValue(data, 0))
    f:write("\n")
    f:close()
    print("[export] wrote " .. path)
end

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local copy = {}
    for k, item in pairs(v) do
        if type(item) ~= "function" and type(item) ~= "userdata" and type(item) ~= "thread" then
            copy[k] = deepCopy(item)
        end
    end
    return copy
end

local function extractI18nStrings(I18n)
    local idx = 1
    while true do
        local name, val = debug.getupvalue(I18n.t, idx)
        if not name then break end
        if type(val) == "table" and type(val.en) == "table" and type(val.ko) == "table" then
            return deepCopy(val)
        end
        idx = idx + 1
    end
    error("Could not locate STRINGS upvalue on I18n.t")
end

local function normalizeCcwDeg(deg)
    local v = tonumber(deg) or 0
    local r = (-v) % 360
    if r < 0 then r = r + 360 end
    if math.abs(r - 360) < 1e-6 or math.abs(r) < 1e-6 then r = 0 end
    return r
end

local function runExport()
    package.path = "./?.lua;./?/init.lua;../../?.lua;../../?/init.lua;" .. package.path

    local Rarity = require("src.data.rarity")
    local ChassisData = require("src.data.chassis_data")
    local ModulesData = require("src.data.modules_data")
    local RigsData = require("src.data.rigs_data")
    local TechTreeData = require("src.data.tech_tree_data")
    local I18n = require("src.core.i18n")
    local Enemies = require("src.combat.enemies")

    local outDir = "unity/Assets/Resources/Data"

    -- 1. rarity.json
    local rarityItems = {}
    for _, id in ipairs(Rarity.order) do
        rarityItems[#rarityItems + 1] = deepCopy(Rarity.defs[id])
    end
    writeJsonFile(outDir .. "/rarity.json", {
        order = deepCopy(Rarity.order),
        items = rarityItems,
    })

    -- 2. chassis.json
    local slotTypes = {}
    for _, slotTypeId in ipairs(ChassisData.SLOT_ORDER) do
        slotTypes[#slotTypes + 1] = deepCopy(ChassisData.SLOT_TYPES[slotTypeId])
    end
    writeJsonFile(outDir .. "/chassis.json", {
        defaultId = ChassisData.DEFAULT_ID,
        slotOrder = deepCopy(ChassisData.SLOT_ORDER),
        slotTypes = slotTypes,
        items = deepCopy(ChassisData.list),
    })

    -- 3. modules.json
    local statTags = {}
    for _, tagId in ipairs(ModulesData.statTagOrder) do
        statTags[#statTags + 1] = deepCopy(ModulesData.statTags[tagId])
    end
    local increasePenaltyStats = {}
    for k, enabled in pairs(ModulesData.INCREASE_PENALTY_STATS or {}) do
        if enabled then increasePenaltyStats[#increasePenaltyStats + 1] = k end
    end
    table.sort(increasePenaltyStats)

    local signedDelayStats = {}
    for k, enabled in pairs(ModulesData.SIGNED_DELAY_STATS or {}) do
        if enabled then signedDelayStats[#signedDelayStats + 1] = k end
    end
    table.sort(signedDelayStats)

    local integerMin1Stats = {}
    for k, enabled in pairs(ModulesData.INTEGER_MIN1_STATS or {}) do
        if enabled then integerMin1Stats[#integerMin1Stats + 1] = k end
    end
    table.sort(integerMin1Stats)

    local modulesList = {}
    for _, mod in ipairs(ModulesData.list) do
        local m = deepCopy(mod)
        -- tagByStat is a derived runtime lookup rebuilt by SG.Data; omit redundant copy if desired or keep clean
        m.tagByStat = nil
        modulesList[#modulesList + 1] = m
    end
    writeJsonFile(outDir .. "/modules.json", {
        maxStatsPerTag = ModulesData.MAX_STATS_PER_TAG,
        statTagOrder = deepCopy(ModulesData.statTagOrder),
        statTags = statTags,
        categories = deepCopy(ModulesData.categories),
        increasePenaltyStats = increasePenaltyStats,
        signedDelayStats = signedDelayStats,
        integerMin1Stats = integerMin1Stats,
        items = modulesList,
    })

    -- 4. rigs.json
    writeJsonFile(outDir .. "/rigs.json", {
        items = deepCopy(RigsData.list),
    })

    -- 5. tech_trees.json (converted from +Y Down CW to Unity +Y Up CCW)
    local treeIds = {}
    for id, _ in pairs(TechTreeData.trees) do
        treeIds[#treeIds + 1] = id
    end
    table.sort(treeIds)
    local trees = {}
    for _, treeId in ipairs(treeIds) do
        local srcTree = TechTreeData.trees[treeId]
        local nodes = {}
        for _, n in ipairs(srcTree.nodes or {}) do
            local cn = deepCopy(n)
            cn.y = -(tonumber(n.y) or 0)
            cn.angleDeg = normalizeCcwDeg(n.angleDeg)
            nodes[#nodes + 1] = cn
        end
        trees[#trees + 1] = {
            id = treeId,
            code = srcTree.code,
            name = srcTree.name,
            color = srcTree.color,
            nodes = nodes,
            edges = deepCopy(srcTree.edges or {}),
        }
    end
    writeJsonFile(outDir .. "/tech_trees.json", {
        coordinateSystem = "unity_y_up_ccw",
        ringStep = TechTreeData.RING_STEP,
        spokeStepDeg = TechTreeData.SPOKE_STEP_DEG,
        trees = trees,
    })

    -- 6. i18n.json
    local strings = extractI18nStrings(I18n)
    writeJsonFile(outDir .. "/i18n.json", {
        languages = deepCopy(I18n.LANGUAGES),
        defaultLanguage = I18n.DEFAULT_LANGUAGE,
        strings = strings,
    })

    -- 7. enemy_types.json (vertices converted from +Y Down to Unity +Y Up)
    local enemyItems = {}
    for i, et in ipairs(Enemies.types) do
        local ce = deepCopy(et)
        ce.index = i
        local verts = {}
        for vi = 1, #(et.vertices or {}), 2 do
            verts[#verts + 1] = et.vertices[vi]
            verts[#verts + 1] = -(et.vertices[vi + 1] or 0)
        end
        ce.vertices = verts
        enemyItems[#enemyItems + 1] = ce
    end
    writeJsonFile(outDir .. "/enemy_types.json", {
        coordinateSystem = "unity_y_up_ccw",
        items = enemyItems,
    })
end

function love.load()
    runExport()
    os.exit(0)
end
