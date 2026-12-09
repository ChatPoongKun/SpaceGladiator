local Arena = require("src.core.arena")
local MathUtil = require("src.core.math_util")
local Ship = require("src.combat.ship")
local Collision = require("src.core.collision")
local EnemyFire = require("src.combat.enemy_fire")
local Bosses = require("src.combat.bosses")
local Sfx = require("src.audio.sfx")
local Enemies = {}
Enemies.__index = Enemies
local tau = 2 * math.pi
local exitMargin = 155
local collisionIterations = 4
local playerPushBase = 110
local collisionRestitution = 0.30
local enemyMaxPushSpeed = 240
local playerMaxPushSpeed = 260

Enemies.spawnRate = 1 / 4
Enemies.maxCount = 15
Enemies.waveMaxCount = 40
Enemies.maxActiveWedges = 10
Enemies.waveOverlapThreshold = 8
Enemies.wedgeFormationMaxSize = 5
Enemies.wedgeMaxFormations = 2
Enemies.defaultWaveInterval = 16.0
Enemies.patrolDuration = math.huge
Enemies.flybyPatrolDuration = 10
Enemies.warpDuration = 0.90
Enemies.edgeWarningDuration = 0.60
Enemies.flybyEntrySpeed = 280
Enemies.collisionMinSpeed = 60
Enemies.collisionRefSpeed = 300
Enemies.collisionSpeedExponent = 1.25
Enemies.collisionMaxSpeedFactor = 2.6
Enemies.collisionMomentumBaseSpeed = 120
Enemies.collisionRefMass = 100 / 60
Enemies.collisionEnemyDamageScale = 140
Enemies.collisionPlayerDamageScale = 180
Enemies.collisionCooldown = 0.30
Enemies.collisionRamKillKnockMult = 0.40
Enemies.wedgeTelegraphDuration = 0.45
Enemies.wedgeDiveDuration = 0.56
Enemies.wedgeRecoverDuration = 0.72
Enemies.wedgeSalvoTelegraphDuration = 0.40
Enemies.laserTrackDuration = 0.65
Enemies.laserLockDuration = 0.25
Enemies.laserRecoilDuration = 0.30
Enemies.laserRecoilSpeed = 95
Enemies.obtuseCurtainTelegraph = 0.38
Enemies.spinnerSpiralTelegraph = 0.45
Enemies.spinnerRingTelegraph = 0.50
Enemies.maxConcurrentLasers = 2
Enemies.maxConcurrentDives = 2
Enemies.obtuseAttackGap = 1.2
Enemies.spinnerAttackGap = 1.1
Enemies.wrapGraceDuration = 0.35
Enemies.driftThreshold = 50
Enemies.driftDeceleration = 100
Enemies.brakeStopSpeed = 10
Enemies.types = {
    {
        name = "WEDGE", vertices = {0, -15, 10, 10, 0, 5, -10, 10},
        radius = 16, mass = 1.0, evadeSpeed = 94, turnSpeed = 3.0,
        thrust = 285, brake = 5.0, maxSpeed = 500,
        patrolMin = 55, patrolMax = 110, arrivalRadius = 32,
        combatPower = 40, maxHp = 100,
    },
    {
        name = "EQUILATERAL", vertices = {0, -24, -12 * math.sqrt(3), 12, 12 * math.sqrt(3), 12},
        radius = 24, mass = 1.8, evadeSpeed = 78,
        turnSpeed = 3.5, thrust = 255, brake = 2.5, maxSpeed = 320,
        patrolMin = 120, patrolMax = 185, arrivalRadius = 40,
        combatPower = 70, maxHp = 200,
    },
    {
        name = "OBTUSE", vertices = {0, -12, -26, 10, 26, 10},
        radius = 28, mass = 3.0, evadeSpeed = 62, turnSpeed = 2.5, thrust = 218, brake = 4.0, maxSpeed = 200,
        patrolMin = 195, patrolMax = 290, arrivalRadius = 48,
        combatPower = 100, maxHp = 500,
    },
    {
        name = "SPINNER", vertices = {0, -22, 16, -6, 22, 0, 16, 6, 0, 22, -16, 6, -22, 0, -16, -6},
        radius = 22, mass = 2.0, evadeSpeed = 0, turnSpeed = 2.8, thrust = 180, brake = 3.0, maxSpeed = 160,
        patrolMin = 170, patrolMax = 280, arrivalRadius = 40,
        combatPower = 85, maxHp = 350,
    },
}

local escortSpread, escortTrail = 82, 34
local wingSpread, wingTrail = 114, 62
local entryMargin, entrySpeed = 44, 120
local entryAngles = {math.pi / 2, math.pi * 1.5, math.pi, 0}
local departureAngles = {math.pi * 1.5, math.pi / 2, 0, math.pi}
local formation = {
    { kind = 2, slot = -1, right = -escortSpread, forward = -escortTrail },
    { kind = 2, slot = 1, right = escortSpread, forward = -escortTrail },
    { kind = 1, slot = -1, right = -wingSpread, forward = -wingTrail },
    { kind = 1, slot = 1, right = wingSpread, forward = -wingTrail },
}
local squadSize = #formation + 1

local clamp = MathUtil.clamp

local function compareByT(a, b)
    return a.t < b.t
end

local function limitVector(x, y, maxLen)
    local len = math.sqrt(x * x + y * y)
    if len > maxLen and len > 0 then
        return x * maxLen / len, y * maxLen / len
    end
    return x, y
end

function Enemies.new(rng, gladiator)
    local self = setmetatable({
        items = {}, kills = 0, killsByKind = {},
        nextEnemyId = 0,
        spawnAccumulator = 0.5, rng = rng or math.random,
        view = {left = 0, top = 0, right = Arena.width, bottom = Arena.height},
        fire = EnemyFire.new(),
        gladiator = gladiator,
        playerCombatPower = Ship.combatPower,
        deathParticles = {},
        deathBursts = {},
        waveIndex = 0,
        stageNumber = 1,
        stageLevel = 1,
        isBossStage = false,
        waveMode = false,
        totalWaves = 0,
        bossWave = 0,
        bossId = nil,
        bossWaveSpawned = false,
        currentWave = 0,
        waveInterval = Enemies.defaultWaveInterval,
        waveTimer = 0,
        pendingSpawns = {},
        waveTriggers = {},
        wedgeFormations = {},
        nextWedgeFormationId = 0,
        onWaveStart = nil,
        director = {
            obtuseCooldown = 0,
            spinnerCooldown = 0,
            wrapGrace = 0,
            lastWrapEvents = nil,
        },
    }, Enemies)
    self.bosses = Bosses.new(self)
    return self
end

function Enemies.isIntangible(enemy)
    return enemy ~= nil and (enemy.phase == "warping" or enemy.phase == "edge_warning")
end

function Enemies:countActiveLasers()
    local n = 0
    for _, enemy in ipairs(self.items) do
        if enemy.kind == 2 and not enemy.dead and enemy.ai
            and (enemy.ai.state == "track" or enemy.ai.state == "lock") then
            n = n + 1
        end
    end
    return n
end

function Enemies:countActiveDives()
    local n = 0
    for _, enemy in ipairs(self.items) do
        if enemy.kind == 1 and not enemy.dead and enemy.ai
            and (enemy.ai.state == "telegraph" or enemy.ai.state == "dive") then
            n = n + 1
        end
    end
    return n
end

function Enemies:canStartAttack(enemy)
    local d = self.director
    if d and (d.wrapGrace or 0) > 0 then
        return false
    end
    if not enemy then return true end
    if enemy.kind == 1 then
        return self:countActiveDives() < self.maxConcurrentDives
    elseif enemy.kind == 2 then
        return self:countActiveLasers() < self.maxConcurrentLasers
    elseif enemy.kind == 3 then
        return not d or (d.obtuseCooldown or 0) <= 0
    elseif enemy.kind == 4 then
        return not d or (d.spinnerCooldown or 0) <= 0
    end
    return true
end

function Enemies:notifyAttackStarted(enemy)
    local d = self.director
    if not d or not enemy then return end
    if enemy.kind == 3 then
        d.obtuseCooldown = math.max(d.obtuseCooldown or 0, self.obtuseAttackGap)
    elseif enemy.kind == 4 then
        d.spinnerCooldown = math.max(d.spinnerCooldown or 0, self.spinnerAttackGap)
    end
end

local function formationPosition(x, y, angle, right, forward)
    local fx, fy = math.sin(angle), -math.cos(angle)
    return x - fy * right + fx * forward, y + fx * right + fy * forward
end

local function spawnPoint(rng, ship)
    local edge = math.min(4, 1 + math.floor(rng() * 4))
    local t = 0.24 + rng() * 0.52
    local x, y = t * Arena.width, t * Arena.height
    if edge == 1 then x = 124
    elseif edge == 2 then x = Arena.width - 124
    elseif edge == 3 then y = 98
    else y = Arena.height - 98 end
    if (x - ship.x) ^ 2 + (y - ship.y) ^ 2 < 260 ^ 2 then
        x = ship.x < Arena.width / 2 and Arena.width - 124 or 124
    end
    return x, y, edge
end

function Enemies:effectiveMaxCount()
    if self.waveMode then
        return math.max(self.maxCount, self.waveMaxCount or 30)
    end
    return self.maxCount
end

function Enemies:spawn(ship, kindIndex, options)
    if #self.items >= self:effectiveMaxCount() then return nil end
    local kind = kindIndex or math.min(#self.types, 1 + math.floor(self.rng() * #self.types))
    local definition = self.types[kind]
    local enemy = Ship.new(Arena.width, Arena.height)
    if options and options.x and options.y then
        enemy.x, enemy.y = options.x, options.y
    else
        enemy.x, enemy.y = spawnPoint(self.rng, ship)
    end
    enemy.kind, enemy.radius = kind, definition.radius
    self.nextEnemyId = (self.nextEnemyId or 0) + 1
    enemy.id = self.nextEnemyId
    enemy.mass = definition.mass or 1.0
    enemy.combatPower = definition.combatPower
    enemy.maxHp = (options and options.maxHp) or definition.maxHp or 100
    enemy.hp = (options and options.hp) or enemy.maxHp
    enemy.hitFlash = 0
    enemy.maxSpeed, enemy.thrust, enemy.turnSpeed = definition.maxSpeed, definition.thrust, definition.turnSpeed
    enemy.brake = definition.brake
    -- Give lighter thrust the same time to build momentum out of low-speed drag.
    local thrustRatio = enemy.thrust / Ship.thrust
    enemy.driftThreshold = self.driftThreshold * thrustRatio
    enemy.driftDeceleration = self.driftDeceleration * thrustRatio
    enemy.brakeStopSpeed = self.brakeStopSpeed
    enemy.vx, enemy.vy = limitVector(options and options.vx or 0, options and options.vy or 0, enemy.maxSpeed)
    enemy.pushVx, enemy.pushVy = 0, 0
    enemy.prevX, enemy.prevY = enemy.x, enemy.y
    enemy.angle = (options and options.angle or math.atan2(ship.x - enemy.x, enemy.y - ship.y)) % tau
    enemy.wave = options and options.wave or {}
    enemy.slot = options and options.slot or (self.rng() < 0.5 and -1 or 1)
    enemy.evadeTime, enemy.evadeCooldown = 0, 0
    enemy.sepX, enemy.sepY = 0, 0
    enemy.aimed = false
    enemy.diving = false
    enemy.telegraph = nil
    enemy.ai = nil
    enemy.aiDelay = options and options.aiDelay or 0
    enemy.collisionCooldown = 0
    enemy.patrolDuration = options and options.patrolDuration or nil
    enemy.entrySpeed = options and options.entrySpeed or entrySpeed
    local warpTime = options and options.warpTime
    local edgeWarningTime = options and options.edgeWarningTime
    local entryTime = options and options.entryTime
    if warpTime and warpTime > 0 then
        enemy.phase = "warping"
        enemy.phaseRemaining = warpTime
        enemy.warpDuration = warpTime
        enemy.vx, enemy.vy = 0, 0
    elseif edgeWarningTime and edgeWarningTime > 0 then
        enemy.phase = "edge_warning"
        enemy.phaseRemaining = edgeWarningTime
        enemy.edgeWarningDuration = edgeWarningTime
        enemy.entryDuration = entryTime or 0.75
        enemy.entryEdge = options and options.edge
        enemy.vx, enemy.vy = 0, 0
    elseif entryTime then
        enemy.phase = "entering"
        enemy.phaseRemaining = entryTime
    else
        enemy.phase = "patrol"
        enemy.phaseRemaining = enemy.patrolDuration or self.patrolDuration
    end

    self.items[#self.items + 1] = enemy
    return enemy
end

local function safeWarpPoint(group, ship, anchorX, anchorY, occupied)
    local margin = 95
    local minX, maxX = margin, Arena.width - margin
    local minY, maxY = margin, Arena.height - margin
    local function isClear(px, py)
        if (px - ship.x) ^ 2 + (py - ship.y) ^ 2 < 280 ^ 2 then return false end
        for _, pt in ipairs(occupied or {}) do
            if (px - pt.x) ^ 2 + (py - pt.y) ^ 2 < 90 ^ 2 then return false end
        end
        return true
    end
    if anchorX and anchorY then
        local cx, cy = clamp(anchorX, minX, maxX), clamp(anchorY, minY, maxY)
        if isClear(cx, cy) then return cx, cy end
    end
    local baseAngle = math.atan2(Arena.height * 0.5 - ship.y, Arena.width * 0.5 - ship.x) + (group.rng() - 0.5) * 0.7
    local bestX, bestY, bestScore = clamp(Arena.width - ship.x, minX, maxX), clamp(Arena.height - ship.y, minY, maxY), -1
    for attempt = 0, 11 do
        local a = baseAngle + attempt * tau / 12
        local dist = 310 + (attempt % 3) * 35
        local px = clamp(ship.x + math.cos(a) * dist, minX, maxX)
        local py = clamp(ship.y + math.sin(a) * dist, minY, maxY)
        if isClear(px, py) then return px, py end
        local minD = (px - ship.x) ^ 2 + (py - ship.y) ^ 2
        for _, pt in ipairs(occupied or {}) do
            minD = math.min(minD, (px - pt.x) ^ 2 + (py - pt.y) ^ 2)
        end
        if minD > bestScore then
            bestX, bestY, bestScore = px, py, minD
        end
    end
    return bestX, bestY
end

local function edgeStagingPose(group, edge, tAlong, speed, extraDist)
    local view = group.view
    local margin = entryMargin + (extraDist or 0)
    local t = clamp(tAlong, 0.14, 0.86)
    local x, y
    if edge == 1 then
        x, y = view.left - margin, view.top + t * (view.bottom - view.top)
    elseif edge == 2 then
        x, y = view.right + margin, view.top + t * (view.bottom - view.top)
    elseif edge == 3 then
        x, y = view.left + t * (view.right - view.left), view.top - margin
    else
        x, y = view.left + t * (view.right - view.left), view.bottom + margin
    end
    local angle = entryAngles[edge]
    local entryTime = (margin + 56) / speed
    return x, y, angle, entryTime
end

Enemies.waveThemes = {
    bulwark_escort = true,
    interceptor_pack = true,
    crossfire_line = true,
    spiral_siege = true,
    pincer_assault = true,
    classic = true,
}

local stage1Deck = { "bulwark_escort", "interceptor_pack", "crossfire_line" }
local stage2Deck = { "bulwark_escort", "spiral_siege", "crossfire_line", "interceptor_pack", "pincer_assault" }
local stage1WaveDeck = {
    "interceptor_pack",
    "bulwark_escort",
    "crossfire_line",
    "spiral_siege",
    "pincer_assault",
    "pincer_assault",
}
local stage2WaveDeck = {
    "bulwark_escort",
    "crossfire_line",
    "spiral_siege",
    "interceptor_pack",
    "pincer_assault",
    "pincer_assault",
}

local function spawnClassicSquad(self, ship)
    local lx, ly, edge = spawnPoint(self.rng, ship)
    local view = self.view
    if edge == 1 then lx = view.left - entryMargin
    elseif edge == 2 then lx = view.right + entryMargin
    elseif edge == 3 then ly = view.top - entryMargin
    else ly = view.bottom + entryMargin end
    local angle = entryAngles[edge]
    local fx, fy = math.sin(angle), -math.cos(angle)
    local vx, vy = fx * entrySpeed, fy * entrySpeed
    local entryTime = (entryMargin + wingTrail + self.types[3].radius) / entrySpeed
    local wave = { entryAngle = angle, theme = "classic" }
    local leader = self:spawn(ship, 3, {
        x = lx, y = ly, vx = vx, vy = vy, angle = angle, entryTime = entryTime, wave = wave,
    })
    wave.leader = leader
    local squad = { leader }
    for _, member in ipairs(formation) do
        local x, y = formationPosition(lx, ly, angle, member.right, member.forward)
        local aiDelay = member.slot == 1 and (member.kind == 1 and 0.55 or 0.35) or 0
        squad[#squad + 1] = self:spawn(ship, member.kind, {
            x = x, y = y, vx = vx, vy = vy, angle = angle, entryTime = entryTime, wave = wave,
            slot = member.slot, aiDelay = aiDelay,
        })
    end
    return squad
end

function Enemies:spawnSquad(ship, themeName)
    if #self.items + squadSize > self:effectiveMaxCount() then return {} end
    self.waveIndex = (self.waveIndex or 0) + 1
    if themeName == "classic" then
        return spawnClassicSquad(self, ship)
    end
    local deck = (self.stageNumber or 1) >= 2 and stage2Deck or stage1Deck
    local theme = themeName
    if not theme or not Enemies.waveThemes[theme] then
        theme = deck[((self.waveIndex - 1) % #deck) + 1]
    end

    local wave = { theme = theme }
    local squad = {}
    local occupied = {}
    local _, _, primaryEdge = spawnPoint(self.rng, ship)
    local oppEdge = primaryEdge == 1 and 2 or (primaryEdge == 2 and 1 or (primaryEdge == 3 and 4 or 3))

    local function addWarp(kind, ax, ay, slot, aiDelay)
        local wx, wy = safeWarpPoint(self, ship, ax, ay, occupied)
        occupied[#occupied + 1] = { x = wx, y = wy }
        local e = self:spawn(ship, kind, {
            x = wx, y = wy, warpTime = Enemies.warpDuration, wave = wave, slot = slot, aiDelay = aiDelay,
        })
        squad[#squad + 1] = e
        return e
    end

    local function addEdge(kind, edge, tAlong, speed, extraDist, slot, aiDelay)
        local ex, ey, angle, entryTime = edgeStagingPose(self, edge, tAlong, speed, extraDist)
        local e = self:spawn(ship, kind, {
            x = ex, y = ey, angle = angle, entrySpeed = speed, entryTime = entryTime,
            edgeWarningTime = Enemies.edgeWarningDuration, edge = edge,
            wave = wave, slot = slot, aiDelay = aiDelay,
        })
        squad[#squad + 1] = e
        return e
    end

    if theme == "interceptor_pack" then
        local baseT = 0.28 + self.rng() * 0.44
        local offsets = {
            { dt = 0, extra = 0, slot = 1, delay = 0 },
            { dt = -0.14, extra = 34, slot = -1, delay = 0.25 },
            { dt = 0.14, extra = 34, slot = 1, delay = 0.45 },
            { dt = -0.24, extra = 68, slot = -1, delay = 0.65 },
            { dt = 0.24, extra = 68, slot = 1, delay = 0.85 },
        }
        for _, spec in ipairs(offsets) do
            addEdge(1, primaryEdge, baseT + spec.dt, Enemies.flybyEntrySpeed, spec.extra, spec.slot, spec.delay)
        end
    elseif theme == "crossfire_line" then
        addWarp(2, Arena.width * 0.24, Arena.height * 0.26, -1, 0)
        addWarp(2, Arena.width * 0.76, Arena.height * 0.28, 1, 0.35)
        addWarp(2, Arena.width * 0.50, Arena.height * 0.76, -1, 0.65)
        addEdge(1, primaryEdge, 0.32, 260, 0, -1, 0.15)
        addEdge(1, oppEdge, 0.68, 260, 0, 1, 0.50)
    elseif theme == "spiral_siege" then
        addWarp(4, Arena.width * 0.26, Arena.height * 0.30, -1, 0)
        addWarp(4, Arena.width * 0.74, Arena.height * 0.70, 1, 0.45)
        addWarp(2, Arena.width * 0.50, Arena.height * 0.26, 1, 0.35)
        addEdge(1, primaryEdge, 0.35, 260, 0, -1, 0.15)
        addEdge(1, oppEdge, 0.65, 260, 0, 1, 0.55)
    elseif theme == "pincer_assault" then
        addWarp(3, Arena.width * 0.25, Arena.height * 0.50, -1, 0)
        addWarp(4, Arena.width * 0.75, Arena.height * 0.30, 1, 0.35)
        addWarp(2, Arena.width * 0.72, Arena.height * 0.72, -1, 0.60)
        addEdge(1, 3, 0.38, 260, 0, -1, 0.20)
        addEdge(1, 4, 0.62, 260, 0, 1, 0.55)
    else
        -- bulwark_escort
        addWarp(3, Arena.width * 0.50, Arena.height * 0.44, 1, 0)
        addWarp(2, Arena.width * 0.28, Arena.height * 0.34, -1, 0.30)
        addEdge(1, primaryEdge, 0.28, 260, 0, -1, 0.10)
        addEdge(1, primaryEdge, 0.50, 260, 28, 1, 0.40)
        addEdge(1, primaryEdge, 0.72, 260, 56, -1, 0.70)
    end

    wave.leader = squad[1]
    wave.entryAngle = squad[1] and squad[1].angle or entryAngles[primaryEdge]
    return squad
end

-- Enemy kind indices: 1=WEDGE, 2=EQUILATERAL, 3=OBTUSE, 4=SPINNER
local KIND_WEDGE = 1
local KIND_EQUILATERAL = 2
local KIND_OBTUSE = 3
local KIND_SPINNER = 4

local function warpSpec(kind, rx, ry, slot, aiDelay)
    return { mode = "warp", kind = kind, rx = rx, ry = ry, slot = slot, aiDelay = aiDelay or 0 }
end

local function edgeSpec(kind, edge, t, speed, extra, slot, aiDelay)
    return {
        mode = "edge",
        kind = kind,
        edge = edge or "primary",
        t = t or 0.5,
        speed = speed or Enemies.flybyEntrySpeed,
        extra = extra or 0,
        slot = slot,
        aiDelay = aiDelay or 0,
    }
end

-- Six-wedge ambush spawned in two staggered bursts from opposing edges
-- (used when an OBTUSE is destroyed).
local function wedgeSixAmbushBatches()
    return {
        {
            delay = 0.20,
            spawns = {
                edgeSpec(KIND_WEDGE, "primary", 0.24, 285, 0, -1, 0.05),
                edgeSpec(KIND_WEDGE, "primary", 0.50, 290, 26, 1, 0.20),
                edgeSpec(KIND_WEDGE, "primary", 0.76, 285, 52, -1, 0.35),
            },
        },
        {
            delay = 0.80,
            spawns = {
                edgeSpec(KIND_WEDGE, "opposite", 0.24, 285, 0, 1, 0.05),
                edgeSpec(KIND_WEDGE, "opposite", 0.50, 290, 26, -1, 0.20),
                edgeSpec(KIND_WEDGE, "opposite", 0.76, 285, 52, 1, 0.35),
            },
        },
    }
end

local function obtuseKillWedgeTrigger(maxTriggers)
    return {
        event = "kill",
        kind = KIND_OBTUSE,
        threshold = 1,
        maxTriggers = maxTriggers or 1,
        batches = wedgeSixAmbushBatches(),
    }
end

-- Stage 1 (Level 1) 18-wave progression:
--   Waves  1-2 : Relaxed opening with a few staggered EQUILATERAL units only.
--   Waves  3-5 : Small fast WEDGE units join from multiple edges to disrupt vision.
--   Waves  6-11: OBTUSE unlocks at wave 6 (with kill-triggered 6-WEDGE reinforcements); no SPINNER yet.
--   Waves 12-17: SPINNER unlocks at wave 12; full multi-phase staggered & triggered waves.
--   Wave  18   : Stage Boss (mandatory).
local STAGE1_WAVES = {
    -- Wave 1: Calm opening — 3 EQUILATERAL in two staggered warps
    [1] = {
        name = "s1_w01_equilateral_intro",
        interval = 14.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.28, 0.30, -1, 0.15),
                    warpSpec(KIND_EQUILATERAL, 0.72, 0.68, 1, 0.45),
                },
            },
            {
                delay = 3.2,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.24, 1, 0.25),
                },
            },
        },
    },
    -- Wave 2: Still relaxed — 4 EQUILATERAL in two staggered pairs
    [2] = {
        name = "s1_w02_equilateral_pair",
        interval = 14.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.24, 0.28, -1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.76, 0.28, 1, 0.40),
                },
            },
            {
                delay = 2.8,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.30, 0.74, -1, 0.20),
                    warpSpec(KIND_EQUILATERAL, 0.70, 0.74, 1, 0.50),
                },
            },
        },
    },
    -- Wave 3: WEDGE debut — small interceptors begin crossing the screen
    [3] = {
        name = "s1_w03_wedge_harass",
        interval = 15.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.32, 0.30, -1, 0.15),
                    warpSpec(KIND_EQUILATERAL, 0.68, 0.70, 1, 0.45),
                },
            },
            {
                delay = 2.0,
                spawns = {
                    edgeSpec(KIND_WEDGE, "primary", 0.30, 275, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "primary", 0.52, 280, 28, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "primary", 0.74, 275, 56, -1, 0.50),
                },
            },
            {
                delay = 4.4,
                spawns = {
                    edgeSpec(KIND_WEDGE, "opposite", 0.36, 280, 0, 1, 0.15),
                    edgeSpec(KIND_WEDGE, "opposite", 0.64, 280, 28, -1, 0.40),
                },
            },
        },
    },
    -- Wave 4: Cross-edge WEDGE distraction + EQUILATERAL sniper support
    [4] = {
        name = "s1_w04_cross_distraction",
        interval = 15.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.24, 0.26, -1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.76, 0.26, 1, 0.40),
                    edgeSpec(KIND_WEDGE, "left", 0.35, 280, 0, -1, 0.15),
                    edgeSpec(KIND_WEDGE, "right", 0.65, 280, 0, 1, 0.35),
                },
            },
            {
                delay = 2.4,
                spawns = {
                    edgeSpec(KIND_WEDGE, "top", 0.28, 285, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "top", 0.52, 285, 26, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "bottom", 0.70, 285, 0, -1, 0.45),
                },
            },
            {
                delay = 4.8,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.76, 1, 0.20),
                    edgeSpec(KIND_WEDGE, "primary", 0.40, 280, 0, -1, 0.25),
                    edgeSpec(KIND_WEDGE, "opposite", 0.60, 280, 24, 1, 0.45),
                },
            },
        },
    },
    -- Wave 5: Dense WEDGE swarm from all four sides + laser triangulation
    [5] = {
        name = "s1_w05_wedge_swarm",
        interval = 16.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.26, 0.28, -1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.74, 0.28, 1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.74, -1, 0.60),
                },
            },
            {
                delay = 1.8,
                spawns = {
                    edgeSpec(KIND_WEDGE, "left", 0.28, 285, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "left", 0.72, 285, 24, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "right", 0.28, 285, 0, 1, 0.20),
                    edgeSpec(KIND_WEDGE, "right", 0.72, 285, 24, -1, 0.40),
                },
            },
            {
                delay = 4.2,
                spawns = {
                    edgeSpec(KIND_WEDGE, "top", 0.32, 290, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "top", 0.68, 290, 24, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "bottom", 0.32, 290, 0, 1, 0.20),
                    edgeSpec(KIND_WEDGE, "bottom", 0.68, 290, 24, -1, 0.40),
                },
            },
        },
    },
    -- Wave 6: OBTUSE unlocks! Destroying OBTUSE triggers 6 WEDGE reinforcements.
    [6] = {
        name = "s1_w06_obtuse_debut",
        interval = 17.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.50, 0.34, 1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.26, 0.66, -1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.74, 0.66, 1, 0.60),
                },
            },
            {
                delay = 3.0,
                spawns = {
                    edgeSpec(KIND_WEDGE, "primary", 0.34, 280, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "opposite", 0.66, 280, 0, 1, 0.35),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(1),
        },
    },
    -- Wave 7: OBTUSE escort + kill-triggered flankers on EQUILATERAL clear
    [7] = {
        name = "s1_w07_bulwark_escort",
        interval = 17.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.30, 0.44, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "primary", 0.28, 280, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "primary", 0.50, 280, 26, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "primary", 0.72, 280, 52, -1, 0.50),
                },
            },
            {
                delay = 2.8,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.72, 0.28, 1, 0.15),
                    warpSpec(KIND_EQUILATERAL, 0.72, 0.72, -1, 0.45),
                },
            },
            {
                delay = 5.2,
                spawns = {
                    edgeSpec(KIND_WEDGE, "opposite", 0.32, 285, 0, 1, 0.10),
                    edgeSpec(KIND_WEDGE, "opposite", 0.68, 285, 24, -1, 0.35),
                },
            },
        },
        triggers = {
            {
                event = "kill",
                kind = KIND_EQUILATERAL,
                threshold = 2,
                maxTriggers = 1,
                batches = {
                    {
                        delay = 0.25,
                        spawns = {
                            edgeSpec(KIND_WEDGE, "top", 0.30, 290, 0, -1, 0.05),
                            edgeSpec(KIND_WEDGE, "top", 0.70, 290, 24, 1, 0.20),
                            edgeSpec(KIND_WEDGE, "bottom", 0.30, 290, 0, 1, 0.15),
                            edgeSpec(KIND_WEDGE, "bottom", 0.70, 290, 24, -1, 0.30),
                        },
                    },
                },
            },
        },
    },
    -- Wave 8: Staggered twin OBTUSE + 6-WEDGE ambush on first OBTUSE kill
    [8] = {
        name = "s1_w08_twin_bulwark",
        interval = 18.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.26, 0.34, -1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.74, 0.32, 1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.74, -1, 0.60),
                },
            },
            {
                delay = 3.6,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.74, 0.66, 1, 0.15),
                    edgeSpec(KIND_WEDGE, "primary", 0.30, 280, 0, -1, 0.15),
                    edgeSpec(KIND_WEDGE, "primary", 0.54, 280, 26, 1, 0.35),
                    edgeSpec(KIND_WEDGE, "primary", 0.78, 280, 52, -1, 0.55),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(1),
        },
    },
    -- Wave 9: Omni-directional WEDGE rush + OBTUSE curtain + reinforcement counter
    [9] = {
        name = "s1_w09_omni_rush",
        interval = 17.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    edgeSpec(KIND_WEDGE, "left", 0.34, 285, 0, -1, 0.05),
                    edgeSpec(KIND_WEDGE, "right", 0.66, 285, 0, 1, 0.20),
                    edgeSpec(KIND_WEDGE, "top", 0.42, 285, 0, -1, 0.35),
                    edgeSpec(KIND_WEDGE, "bottom", 0.58, 285, 0, 1, 0.50),
                },
            },
            {
                delay = 2.2,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.50, 0.36, 1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.24, 0.68, -1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.76, 0.68, 1, 0.55),
                },
            },
            {
                delay = 4.8,
                spawns = {
                    edgeSpec(KIND_WEDGE, "left", 0.66, 290, 0, 1, 0.10),
                    edgeSpec(KIND_WEDGE, "right", 0.34, 290, 0, -1, 0.25),
                    edgeSpec(KIND_WEDGE, "top", 0.65, 290, 24, 1, 0.40),
                    edgeSpec(KIND_WEDGE, "bottom", 0.35, 290, 24, -1, 0.55),
                },
            },
        },
        triggers = {
            {
                event = "kill",
                kind = KIND_OBTUSE,
                threshold = 1,
                maxTriggers = 1,
                batches = {
                    {
                        delay = 0.25,
                        spawns = {
                            warpSpec(KIND_EQUILATERAL, 0.30, 0.30, -1, 0.15),
                            warpSpec(KIND_EQUILATERAL, 0.70, 0.70, 1, 0.40),
                            edgeSpec(KIND_WEDGE, "primary", 0.35, 285, 0, -1, 0.15),
                            edgeSpec(KIND_WEDGE, "opposite", 0.65, 285, 0, 1, 0.35),
                        },
                    },
                },
            },
        },
    },
    -- Wave 10: Mid-stage spike — two staggered OBTUSE, each triggering 6 WEDGE on kill
    [10] = {
        name = "s1_w10_double_ambush",
        interval = 18.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.28, 0.50, -1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.68, 0.26, 1, 0.30),
                    warpSpec(KIND_EQUILATERAL, 0.68, 0.74, -1, 0.55),
                    edgeSpec(KIND_WEDGE, "primary", 0.38, 280, 0, -1, 0.20),
                    edgeSpec(KIND_WEDGE, "primary", 0.62, 280, 24, 1, 0.40),
                },
            },
            {
                delay = 3.4,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.72, 0.50, 1, 0.15),
                    edgeSpec(KIND_WEDGE, "opposite", 0.26, 285, 0, 1, 0.10),
                    edgeSpec(KIND_WEDGE, "opposite", 0.50, 285, 26, -1, 0.30),
                    edgeSpec(KIND_WEDGE, "opposite", 0.74, 285, 52, 1, 0.50),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(2),
        },
    },
    -- Wave 11: Final pre-SPINNER gauntlet — fast laser/wedge tempo + OBTUSE trigger
    [11] = {
        name = "s1_w11_pre_spinner_gauntlet",
        interval = 18.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.24, 0.26, -1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.76, 0.26, 1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.76, -1, 0.60),
                    edgeSpec(KIND_WEDGE, "primary", 0.30, 285, 0, -1, 0.15),
                    edgeSpec(KIND_WEDGE, "primary", 0.52, 285, 24, 1, 0.35),
                    edgeSpec(KIND_WEDGE, "primary", 0.74, 285, 48, -1, 0.55),
                },
            },
            {
                delay = 2.8,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.50, 0.36, 1, 0.10),
                    edgeSpec(KIND_WEDGE, "opposite", 0.34, 290, 0, 1, 0.15),
                    edgeSpec(KIND_WEDGE, "opposite", 0.66, 290, 24, -1, 0.35),
                },
            },
            {
                delay = 5.2,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.28, 0.70, -1, 0.20),
                    warpSpec(KIND_EQUILATERAL, 0.72, 0.70, 1, 0.45),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(1),
        },
    },
    -- Wave 12: SPINNER unlocks! Staggered spinners + cross-edge WEDGE distraction
    [12] = {
        name = "s1_w12_spinner_debut",
        interval = 18.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_SPINNER, 0.50, 0.36, 1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.26, 0.68, -1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.74, 0.68, 1, 0.60),
                },
            },
            {
                delay = 2.8,
                spawns = {
                    edgeSpec(KIND_WEDGE, "left", 0.30, 285, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "left", 0.70, 285, 24, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "right", 0.30, 285, 0, 1, 0.20),
                    edgeSpec(KIND_WEDGE, "right", 0.70, 285, 24, -1, 0.40),
                },
            },
            {
                delay = 5.2,
                spawns = {
                    warpSpec(KIND_SPINNER, 0.50, 0.68, -1, 0.20),
                },
            },
        },
        triggers = {
            {
                event = "kill",
                kind = KIND_SPINNER,
                threshold = 1,
                maxTriggers = 1,
                batches = {
                    {
                        delay = 0.25,
                        spawns = {
                            edgeSpec(KIND_WEDGE, "top", 0.28, 290, 0, -1, 0.05),
                            edgeSpec(KIND_WEDGE, "top", 0.72, 290, 24, 1, 0.25),
                            edgeSpec(KIND_WEDGE, "bottom", 0.28, 290, 0, 1, 0.15),
                            edgeSpec(KIND_WEDGE, "bottom", 0.72, 290, 24, -1, 0.35),
                        },
                    },
                },
            },
        },
    },
    -- Wave 13: SPINNER + OBTUSE combo with 6-WEDGE trigger on OBTUSE kill
    [13] = {
        name = "s1_w13_spiral_bulwark",
        interval = 18.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_SPINNER, 0.28, 0.32, -1, 0.10),
                    warpSpec(KIND_OBTUSE, 0.72, 0.66, 1, 0.30),
                },
            },
            {
                delay = 2.8,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.72, 0.28, 1, 0.15),
                    warpSpec(KIND_EQUILATERAL, 0.28, 0.72, -1, 0.45),
                    edgeSpec(KIND_WEDGE, "primary", 0.32, 285, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "primary", 0.52, 285, 24, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "primary", 0.72, 285, 48, -1, 0.50),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(1),
        },
    },
    -- Wave 14: Dual SPINNER cross-spiral; killing both triggers an OBTUSE counter-wave
    [14] = {
        name = "s1_w14_twin_spinner",
        interval = 18.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_SPINNER, 0.26, 0.30, -1, 0.10),
                    warpSpec(KIND_SPINNER, 0.74, 0.70, 1, 0.40),
                },
            },
            {
                delay = 2.2,
                spawns = {
                    edgeSpec(KIND_WEDGE, "top", 0.30, 290, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "top", 0.70, 290, 24, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "bottom", 0.30, 290, 0, 1, 0.20),
                    edgeSpec(KIND_WEDGE, "bottom", 0.70, 290, 24, -1, 0.40),
                },
            },
            {
                delay = 4.6,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.74, 0.28, 1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.26, 0.72, -1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.24, 1, 0.60),
                },
            },
        },
        triggers = {
            {
                event = "kill",
                kind = KIND_SPINNER,
                threshold = 2,
                maxTriggers = 1,
                batches = {
                    {
                        delay = 0.30,
                        spawns = {
                            warpSpec(KIND_OBTUSE, 0.50, 0.38, 1, 0.15),
                            edgeSpec(KIND_WEDGE, "left", 0.40, 290, 0, -1, 0.10),
                            edgeSpec(KIND_WEDGE, "right", 0.60, 290, 0, 1, 0.25),
                            edgeSpec(KIND_WEDGE, "top", 0.50, 290, 20, -1, 0.40),
                        },
                    },
                },
            },
        },
    },
    -- Wave 15: Combined-arms assault across three staggered waves + OBTUSE 6-WEDGE trigger
    [15] = {
        name = "s1_w15_combined_assault",
        interval = 19.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.26, 0.50, -1, 0.10),
                    warpSpec(KIND_SPINNER, 0.74, 0.30, 1, 0.35),
                    edgeSpec(KIND_WEDGE, "primary", 0.30, 285, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "primary", 0.52, 285, 24, 1, 0.30),
                    edgeSpec(KIND_WEDGE, "primary", 0.74, 285, 48, -1, 0.50),
                },
            },
            {
                delay = 3.0,
                spawns = {
                    warpSpec(KIND_SPINNER, 0.74, 0.72, -1, 0.15),
                    warpSpec(KIND_EQUILATERAL, 0.30, 0.26, -1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.30, 0.74, 1, 0.60),
                },
            },
            {
                delay = 5.4,
                spawns = {
                    edgeSpec(KIND_WEDGE, "opposite", 0.26, 290, 0, 1, 0.10),
                    edgeSpec(KIND_WEDGE, "opposite", 0.46, 290, 24, -1, 0.25),
                    edgeSpec(KIND_WEDGE, "opposite", 0.66, 290, 48, 1, 0.40),
                    edgeSpec(KIND_WEDGE, "opposite", 0.84, 290, 72, -1, 0.55),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(1),
        },
    },
    -- Wave 16: High-density bullet curtains & dual staggered OBTUSE
    [16] = {
        name = "s1_w16_siege_barrage",
        interval = 19.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_SPINNER, 0.26, 0.28, -1, 0.10),
                    warpSpec(KIND_SPINNER, 0.74, 0.28, 1, 0.35),
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.74, -1, 0.55),
                },
            },
            {
                delay = 2.6,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.30, 0.66, -1, 0.15),
                    edgeSpec(KIND_WEDGE, "left", 0.34, 290, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "right", 0.66, 290, 0, 1, 0.25),
                    edgeSpec(KIND_WEDGE, "top", 0.42, 290, 20, -1, 0.40),
                    edgeSpec(KIND_WEDGE, "bottom", 0.58, 290, 20, 1, 0.55),
                },
            },
            {
                delay = 5.2,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.70, 0.66, 1, 0.15),
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.24, 1, 0.40),
                    edgeSpec(KIND_WEDGE, "primary", 0.38, 290, 0, -1, 0.20),
                    edgeSpec(KIND_WEDGE, "opposite", 0.62, 290, 0, 1, 0.40),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(1),
        },
    },
    -- Wave 17: Pre-boss climax — multi-tier assault; each OBTUSE kill spawns 6 WEDGEs
    [17] = {
        name = "s1_w17_final_vanguard",
        interval = 20.0,
        batches = {
            {
                delay = 0.0,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.26, 0.36, -1, 0.10),
                    warpSpec(KIND_SPINNER, 0.74, 0.32, 1, 0.35),
                    warpSpec(KIND_SPINNER, 0.50, 0.74, -1, 0.60),
                },
            },
            {
                delay = 2.8,
                spawns = {
                    warpSpec(KIND_EQUILATERAL, 0.24, 0.72, -1, 0.10),
                    warpSpec(KIND_EQUILATERAL, 0.76, 0.72, 1, 0.35),
                    edgeSpec(KIND_WEDGE, "left", 0.30, 290, 0, -1, 0.10),
                    edgeSpec(KIND_WEDGE, "left", 0.70, 290, 24, 1, 0.25),
                    edgeSpec(KIND_WEDGE, "right", 0.30, 290, 0, 1, 0.20),
                    edgeSpec(KIND_WEDGE, "right", 0.70, 290, 24, -1, 0.35),
                },
            },
            {
                delay = 5.4,
                spawns = {
                    warpSpec(KIND_OBTUSE, 0.74, 0.64, 1, 0.15),
                    warpSpec(KIND_SPINNER, 0.30, 0.30, -1, 0.40),
                    warpSpec(KIND_EQUILATERAL, 0.50, 0.24, 1, 0.60),
                },
            },
        },
        triggers = {
            obtuseKillWedgeTrigger(2),
        },
    },
    -- Wave 18: Mandatory Stage Boss
    [18] = {
        name = "boss_wave",
        isBoss = true,
    },
}

-- Stage 2+ (Level 2, 3, ...) escalated 18-wave blueprints:
-- Faster escalation from wave 1 with staggered multi-angle reinforcements and kill triggers;
-- wave 18 always summons the stage boss (Ouroboros on Stage 2, Citadel on Stage 3, etc.).
local function buildStage2PlusWave(waveNum, stageNum)
    if waveNum == 18 then
        return { name = "boss_wave", isBoss = true }
    end
    local tier = math.max(1, (stageNum or 2) - 1)
    if waveNum <= 3 then
        return {
            name = string.format("s%d_w%02d_skirmish", stageNum, waveNum),
            interval = 15.0,
            batches = {
                {
                    delay = 0.0,
                    spawns = {
                        warpSpec(KIND_EQUILATERAL, 0.26, 0.28, -1, 0.10),
                        warpSpec(KIND_EQUILATERAL, 0.74, 0.28, 1, 0.35),
                        edgeSpec(KIND_WEDGE, "primary", 0.34, 285, 0, -1, 0.10),
                        edgeSpec(KIND_WEDGE, "primary", 0.66, 285, 24, 1, 0.30),
                    },
                },
                {
                    delay = 2.6,
                    spawns = {
                        warpSpec(KIND_EQUILATERAL, 0.50, 0.74, 1, 0.20),
                        edgeSpec(KIND_WEDGE, "opposite", 0.28, 290, 0, 1, 0.10),
                        edgeSpec(KIND_WEDGE, "opposite", 0.52, 290, 24, -1, 0.30),
                        edgeSpec(KIND_WEDGE, "opposite", 0.76, 290, 48, 1, 0.50),
                    },
                },
            },
        }
    elseif waveNum <= 7 then
        local secondDelay = 3.0 - math.min(0.6, tier * 0.2)
        return {
            name = string.format("s%d_w%02d_bulwark_push", stageNum, waveNum),
            interval = 17.0,
            batches = {
                {
                    delay = 0.0,
                    spawns = {
                        warpSpec(KIND_OBTUSE, 0.30, 0.38, -1, 0.10),
                        warpSpec(KIND_EQUILATERAL, 0.72, 0.30, 1, 0.35),
                        edgeSpec(KIND_WEDGE, "primary", 0.30, 285, 0, -1, 0.10),
                        edgeSpec(KIND_WEDGE, "primary", 0.70, 285, 24, 1, 0.35),
                    },
                },
                {
                    delay = secondDelay,
                    spawns = {
                        warpSpec(waveNum >= 6 and KIND_SPINNER or KIND_EQUILATERAL, 0.70, 0.70, 1, 0.15),
                        edgeSpec(KIND_WEDGE, "opposite", 0.32, 290, 0, 1, 0.10),
                        edgeSpec(KIND_WEDGE, "opposite", 0.52, 290, 24, -1, 0.25),
                        edgeSpec(KIND_WEDGE, "opposite", 0.72, 290, 48, 1, 0.45),
                    },
                },
            },
            triggers = {
                obtuseKillWedgeTrigger(1),
            },
        }
    elseif waveNum <= 12 then
        return {
            name = string.format("s%d_w%02d_spiral_ambush", stageNum, waveNum),
            interval = 18.0,
            batches = {
                {
                    delay = 0.0,
                    spawns = {
                        warpSpec(KIND_SPINNER, 0.28, 0.30, -1, 0.10),
                        warpSpec(KIND_OBTUSE, 0.72, 0.66, 1, 0.30),
                        edgeSpec(KIND_WEDGE, "left", 0.34, 290, 0, -1, 0.15),
                        edgeSpec(KIND_WEDGE, "right", 0.66, 290, 0, 1, 0.35),
                    },
                },
                {
                    delay = 2.6,
                    spawns = {
                        warpSpec(KIND_EQUILATERAL, 0.72, 0.28, 1, 0.15),
                        warpSpec(KIND_EQUILATERAL, 0.28, 0.72, -1, 0.40),
                        edgeSpec(KIND_WEDGE, "top", 0.34, 295, 0, -1, 0.15),
                        edgeSpec(KIND_WEDGE, "bottom", 0.66, 295, 0, 1, 0.35),
                    },
                },
                {
                    delay = 5.0,
                    spawns = {
                        warpSpec(KIND_SPINNER, 0.50, 0.26, 1, 0.20),
                        edgeSpec(KIND_WEDGE, "primary", 0.36, 295, 0, -1, 0.15),
                        edgeSpec(KIND_WEDGE, "opposite", 0.64, 295, 24, 1, 0.35),
                    },
                },
            },
            triggers = {
                obtuseKillWedgeTrigger(1),
            },
        }
    else
        return {
            name = string.format("s%d_w%02d_overwhelming_siege", stageNum, waveNum),
            interval = 19.0,
            batches = {
                {
                    delay = 0.0,
                    spawns = {
                        warpSpec(KIND_OBTUSE, 0.26, 0.36, -1, 0.10),
                        warpSpec(KIND_SPINNER, 0.74, 0.30, 1, 0.30),
                        warpSpec(KIND_SPINNER, 0.50, 0.74, -1, 0.55),
                    },
                },
                {
                    delay = 2.5,
                    spawns = {
                        warpSpec(KIND_EQUILATERAL, 0.26, 0.72, -1, 0.15),
                        warpSpec(KIND_EQUILATERAL, 0.74, 0.72, 1, 0.40),
                        edgeSpec(KIND_WEDGE, "left", 0.30, 295, 0, -1, 0.10),
                        edgeSpec(KIND_WEDGE, "left", 0.70, 295, 24, 1, 0.25),
                        edgeSpec(KIND_WEDGE, "right", 0.30, 295, 0, 1, 0.20),
                        edgeSpec(KIND_WEDGE, "right", 0.70, 295, 24, -1, 0.35),
                    },
                },
                {
                    delay = 5.0,
                    spawns = {
                        warpSpec(KIND_OBTUSE, 0.74, 0.64, 1, 0.15),
                        warpSpec(KIND_SPINNER, 0.30, 0.28, -1, 0.40),
                    },
                },
            },
            triggers = {
                obtuseKillWedgeTrigger(2),
            },
        }
    end
end

function Enemies.getWaveBlueprint(stageNumber, waveNumber)
    local sNum = math.max(1, math.floor(tonumber(stageNumber) or 1))
    local wNum = math.max(1, math.floor(tonumber(waveNumber) or 1))
    local stageInLevel = ((sNum - 1) % 3) + 1
    local levelIdx = math.floor((sNum - 1) / 3) + 1
    local globalWave = (stageInLevel - 1) * 6 + wNum
    if levelIdx == 1 then
        return STAGE1_WAVES[globalWave] or STAGE1_WAVES[((globalWave - 1) % #STAGE1_WAVES) + 1]
    end
    return buildStage2PlusWave(globalWave, levelIdx)
end

local function resolveEdgeIndex(edgeSpecVal, primaryEdge, rng)
    if type(edgeSpecVal) == "number" then
        return clamp(math.floor(edgeSpecVal), 1, 4)
    end
    if edgeSpecVal == "left" then return 1
    elseif edgeSpecVal == "right" then return 2
    elseif edgeSpecVal == "top" then return 3
    elseif edgeSpecVal == "bottom" then return 4
    elseif edgeSpecVal == "opposite" then
        return primaryEdge == 1 and 2 or (primaryEdge == 2 and 1 or (primaryEdge == 3 and 4 or 3))
    elseif edgeSpecVal == "random" then
        return math.min(4, 1 + math.floor((rng or math.random)() * 4))
    end
    return primaryEdge or 1
end

function Enemies:resetWaveSchedule()
    self.pendingSpawns = {}
    self.waveTriggers = {}
    self.wedgeFormations = {}
end

function Enemies:hasPendingWaveSpawns()
    return #(self.pendingSpawns or {}) > 0
end

function Enemies:countActiveByKind(kind)
    local count = 0
    for _, enemy in ipairs(self.items or {}) do
        if enemy.kind == kind and not enemy.dead then
            count = count + 1
        end
    end
    return count
end

function Enemies:spawnBatchFromSpecs(ship, specs, wave, primaryEdge)
    local spawned = {}
    if not specs or #specs == 0 then return spawned end
    local occupied = {}
    for _, existing in ipairs(self.items) do
        occupied[#occupied + 1] = { x = existing.x, y = existing.y }
    end
    local pEdge = primaryEdge
    if not pEdge then
        local _, _, picked = spawnPoint(self.rng, ship)
        pEdge = picked
    end
    for _, spec in ipairs(specs) do
        if #self.items >= self:effectiveMaxCount() then
            break
        end
        local e
        if spec.mode == "edge" then
            local edgeIdx = resolveEdgeIndex(spec.edge, pEdge, self.rng)
            local speed = spec.speed or Enemies.flybyEntrySpeed
            local ex, ey, angle, entryTime = edgeStagingPose(self, edgeIdx, spec.t or 0.5, speed, spec.extra or 0)
            e = self:spawn(ship, spec.kind, {
                x = ex, y = ey, angle = angle, entrySpeed = speed, entryTime = entryTime,
                edgeWarningTime = Enemies.edgeWarningDuration, edge = edgeIdx,
                wave = wave, slot = spec.slot, aiDelay = spec.aiDelay or 0,
            })
        else
            local ax = spec.rx and (Arena.width * spec.rx) or nil
            local ay = spec.ry and (Arena.height * spec.ry) or nil
            local wx, wy = safeWarpPoint(self, ship, ax, ay, occupied)
            occupied[#occupied + 1] = { x = wx, y = wy }
            e = self:spawn(ship, spec.kind, {
                x = wx, y = wy, warpTime = Enemies.warpDuration,
                wave = wave, slot = spec.slot, aiDelay = spec.aiDelay or 0,
            })
        end
        if e then
            spawned[#spawned + 1] = e
        end
    end
    if wave and not wave.leader and spawned[1] then
        wave.leader = spawned[1]
        wave.entryAngle = spawned[1].angle or entryAngles[pEdge]
    end
    return spawned
end

function Enemies:enqueueWaveBatch(delay, specs, wave, primaryEdge)
    if not specs or #specs == 0 then return end
    self.pendingSpawns = self.pendingSpawns or {}
    self.pendingSpawns[#self.pendingSpawns + 1] = {
        delay = math.max(0, delay or 0),
        spawns = specs,
        wave = wave or {},
        primaryEdge = primaryEdge,
    }
end

function Enemies:registerWaveTrigger(triggerDef, waveNumber, wave, primaryEdge)
    if not triggerDef then return end
    self.waveTriggers = self.waveTriggers or {}
    self.waveTriggers[#self.waveTriggers + 1] = {
        event = triggerDef.event or "kill",
        kind = triggerDef.kind,
        waveNumber = triggerDef.waveNumber ~= nil and triggerDef.waveNumber or waveNumber,
        threshold = math.max(1, triggerDef.threshold or 1),
        count = 0,
        maxTriggers = math.max(1, triggerDef.maxTriggers or 1),
        triggered = 0,
        batches = triggerDef.batches,
        spawns = triggerDef.spawns,
        delay = triggerDef.delay or 0.25,
        wave = wave or { number = waveNumber },
        primaryEdge = primaryEdge,
    }
end

function Enemies:handleEnemyKilled(enemy)
    if not enemy or not self.waveTriggers or #self.waveTriggers == 0 then return end
    local enemyWaveNum = enemy.wave and enemy.wave.number or nil
    for i = #self.waveTriggers, 1, -1 do
        local tr = self.waveTriggers[i]
        if tr.event == "kill" and tr.triggered < tr.maxTriggers then
            local kindOk = (tr.kind == nil) or (tr.kind == enemy.kind)
            local waveOk = (tr.waveNumber == nil) or (enemyWaveNum == tr.waveNumber)
            if kindOk and waveOk then
                tr.count = tr.count + 1
                if tr.count >= tr.threshold then
                    tr.count = 0
                    tr.triggered = tr.triggered + 1
                    if tr.batches then
                        for _, b in ipairs(tr.batches) do
                            self:enqueueWaveBatch(b.delay or 0, b.spawns, tr.wave, tr.primaryEdge)
                        end
                    elseif tr.spawns then
                        self:enqueueWaveBatch(tr.delay or 0.25, tr.spawns, tr.wave, tr.primaryEdge)
                    end
                    if tr.triggered >= tr.maxTriggers then
                        table.remove(self.waveTriggers, i)
                    end
                end
            end
        end
    end
end

function Enemies:updatePendingSpawns(dt, ship)
    if not self.pendingSpawns or #self.pendingSpawns == 0 then return end
    -- If the arena is completely empty (no active enemies or boss), pull the earliest
    -- pending reinforcement batch forward immediately so the player never waits on an empty screen.
    local bossActive = self.bosses and self.bosses.hasActiveBoss and self.bosses:hasActiveBoss()
    if #self.items == 0 and not bossActive then
        local minDelay = math.huge
        for _, entry in ipairs(self.pendingSpawns) do
            if entry.delay < minDelay then
                minDelay = entry.delay
            end
        end
        if minDelay > 0 and minDelay < math.huge then
            for _, entry in ipairs(self.pendingSpawns) do
                entry.delay = math.max(0, entry.delay - minDelay)
            end
        end
    end

    local i = 1
    while i <= #self.pendingSpawns do
        local entry = self.pendingSpawns[i]
        entry.delay = math.max(0, (entry.delay or 0) - dt)
        if entry.delay <= 0 then
            local cap = self:effectiveMaxCount()
            local wedgeCap = self.maxActiveWedges or 10
            local activeWedges = self:countActiveByKind(KIND_WEDGE)
            local room = math.max(0, cap - #self.items)
            if room > 0 then
                local nowSpecs, restSpecs = {}, {}
                local usedRoom = 0
                for k = 1, #entry.spawns do
                    local sp = entry.spawns[k]
                    local isWedge = (sp.kind == KIND_WEDGE)
                    local canSpawn = (usedRoom < room) and (not isWedge or activeWedges < wedgeCap)
                    if canSpawn then
                        nowSpecs[#nowSpecs + 1] = sp
                        usedRoom = usedRoom + 1
                        if isWedge then
                            activeWedges = activeWedges + 1
                        end
                    else
                        restSpecs[#restSpecs + 1] = sp
                    end
                end
                if #nowSpecs > 0 then
                    self:spawnBatchFromSpecs(ship, nowSpecs, entry.wave, entry.primaryEdge)
                end
                if #restSpecs == 0 then
                    table.remove(self.pendingSpawns, i)
                else
                    entry.spawns = restSpecs
                    i = i + 1
                end
            else
                i = i + 1
            end
        else
            i = i + 1
        end
    end
end

function Enemies:spawnWave(ship, waveNum)
    local nextWave = waveNum or ((self.currentWave or 0) + 1)
    local blueprint = Enemies.getWaveBlueprint(self.stageNumber or 1, nextWave)
    local isBossWave = ((self.bossWave or 0) > 0 and nextWave == self.bossWave)
        or (blueprint and blueprint.isBoss == true)

    if isBossWave then
        self.currentWave = nextWave
        if self.totalWaves and self.totalWaves > 0 then
            self.squadsRemaining = math.max(0, self.totalWaves - self.currentWave)
        end
        self.waveTimer = self.waveInterval or Enemies.defaultWaveInterval
        self.bossWaveSpawned = true
        local bossIdx = math.max(1, math.ceil((self.stageNumber or 3) / 3))
        local bossId = self.bossId or Bosses.resolveId(bossIdx)
        local boss = nil
        if self.bosses then
            boss = self.bosses:spawn(bossId, { stageNumber = self.stageNumber or 1 })
        end
        if type(self.onWaveStart) == "function" then
            self.onWaveStart(self.currentWave, self.totalWaves or self.currentWave, "boss", {
                isBossWave = true,
                bossId = bossId,
            })
        end
        return boss and { boss } or {}
    end

    local _, _, primaryEdge = spawnPoint(self.rng, ship)
    local wave = { theme = blueprint and blueprint.name or "custom", number = nextWave }
    local spawned = {}

    if blueprint and blueprint.triggers then
        for _, tr in ipairs(blueprint.triggers) do
            self:registerWaveTrigger(tr, nextWave, wave, primaryEdge)
        end
    end

    if blueprint and blueprint.batches and #blueprint.batches > 0 then
        for _, batch in ipairs(blueprint.batches) do
            if (batch.delay or 0) <= 0 then
                local s = self:spawnBatchFromSpecs(ship, batch.spawns, wave, primaryEdge)
                for _, e in ipairs(s) do
                    spawned[#spawned + 1] = e
                end
            else
                self:enqueueWaveBatch(batch.delay, batch.spawns, wave, primaryEdge)
            end
        end
    else
        local waveDeck = (self.stageNumber or 1) >= 2 and stage2WaveDeck or stage1WaveDeck
        local theme = waveDeck[((nextWave - 1) % #waveDeck) + 1]
        spawned = self:spawnSquad(ship, theme)
    end

    if #spawned == 0 and not self:hasPendingWaveSpawns() then
        return spawned
    end
    self.currentWave = nextWave
    if self.totalWaves and self.totalWaves > 0 then
        self.squadsRemaining = math.max(0, self.totalWaves - self.currentWave)
    end
    self.waveTimer = (blueprint and blueprint.interval) or self.waveInterval or Enemies.defaultWaveInterval
    if type(self.onWaveStart) == "function" then
        self.onWaveStart(self.currentWave, self.totalWaves or self.currentWave, wave.theme, {
            isBossWave = false,
        })
    end
    return spawned
end

local function aimEvasion(enemy, ship, aimAngle, step)
    enemy.evadeTime = math.max(0, enemy.evadeTime - step)
    enemy.evadeCooldown = math.max(0, enemy.evadeCooldown - step)
    if aimAngle then
        local aimX, aimY = math.sin(aimAngle), -math.cos(aimAngle)
        local dx, dy = enemy.x - ship.x, enemy.y - ship.y
        local along = dx * aimX + dy * aimY
        local across = dy * aimX - dx * aimY
        if enemy.evadeCooldown == 0 and along > 0 and along < 700 and math.abs(across) < 48 + enemy.radius then
            local side = math.abs(across) < 4 and enemy.slot or (across >= 0 and 1 or -1)
            enemy.evadeX, enemy.evadeY = -aimY * side, aimX * side
            enemy.evadeTime, enemy.evadeCooldown = 0.45, 1.8
        end
    end
    enemy.aimed = enemy.evadeTime > 0
    if enemy.aimed then return enemy.evadeX, enemy.evadeY end
    return 0, 0
end

local function turnError(enemy, angle)
    return (angle - enemy.angle + math.pi) % tau - math.pi
end

local function pilot(enemy, dt, targetVx, targetVy, angle, brakeOverride)
    local targetSpeed = math.sqrt(targetVx * targetVx + targetVy * targetVy)
    local speed = enemy:speed()
    local brake = brakeOverride
    if brake == nil then brake = speed > targetSpeed + 6 end
    local thrust = false
    if targetSpeed > 9 then
        local forwardSpeed = (enemy.vx * targetVx + enemy.vy * targetVy) / targetSpeed
        if brakeOverride == nil and speed > 18 and forwardSpeed < speed * 0.35 then brake = true end
        if brake then
            angle = math.atan2(targetVx, -targetVy)
        else
            -- Point into the turn to correct sideways drift with forward thrust.
            angle = math.atan2(targetVx - enemy.vx * 0.65, enemy.vy * 0.65 - targetVy)
            thrust = forwardSpeed < targetSpeed - 4
        end
    end

    local error = turnError(enemy, angle)
    enemy:turn(dt, clamp(error / (enemy.turnSpeed * dt), -1, 1))
    local oldVx, oldVy = enemy:updateVelocity(dt, thrust and math.abs(error) < 0.6, brake, enemy.maxSpeed)
    enemy.x = enemy.x + (oldVx + enemy.vx) * 0.5 * dt
    enemy.y = enemy.y + (oldVy + enemy.vy) * 0.5 * dt
end

local function flyTo(enemy, dt, x, y, speed, steerX, steerY, brakeOverride)
    local dx, dy = x - enemy.x, y - enemy.y
    local response = brakeOverride ~= nil and speed / math.max(math.sqrt(dx * dx + dy * dy), 1) or 2.6
    local vx, vy = limitVector(dx * response, dy * response, speed)
    vx, vy = limitVector(vx + steerX, vy + steerY, speed)
    pilot(enemy, dt, vx, vy, math.atan2(dx, -dy), brakeOverride)
end

local function patrolBounds(group, enemy)
    local view = group.view
    local margin = enemy.radius + 2
    return math.max(0, view.left) + margin, math.min(Arena.width, view.right) - margin,
        math.max(0, view.top) + margin, math.min(Arena.height, view.bottom) - margin
end

local addEntityPush

local function clampToBounds(group, enemy, x, y)
    local left, right, top, bottom = patrolBounds(group, enemy)
    if left > right then left, right = right, left end
    if top > bottom then top, bottom = bottom, top end
    return clamp(x, left, right), clamp(y, top, bottom)
end

local function isInsideBounds(group, enemy)
    local left, right, top, bottom = patrolBounds(group, enemy)
    return enemy.x >= left and enemy.x <= right and enemy.y >= top and enemy.y <= bottom
end

local function angleToShip(enemy, ship)
    local dx, dy = ship.x - enemy.x, ship.y - enemy.y
    if dx * dx + dy * dy < 1e-12 then return enemy.angle end
    return math.atan2(dx, -dy) % tau
end



-- Crisp V-formation wingman offsets relative to the formation heading
-- Neighbor spacing (~62.5px) is nearly 2x WEDGE diameter (32px) so units never overlap.
local WEDGE_FORMATION_SLOTS = {
    { right = -48, forward = -40 },
    { right =  48, forward = -40 },
    { right = -94, forward = -82 },
    { right =  94, forward = -82 },
}

local WEDGE_FORM_TELEGRAPH_DURATION = 0.50
local WEDGE_FORM_DIVE_DURATION = 0.58
local WEDGE_FORM_RECOVER_DURATION = 0.78
local WEDGE_FORM_SALVO_TELEGRAPH_DURATION = 0.44
local WEDGE_DIVE_SPEED_MULT = 1.18
local WEDGE_WING_DIVE_SPEED_MULT = 1.32

local function findWedgeFormation(group, formId)
    if not formId or not group or not group.wedgeFormations then return nil end
    for _, f in ipairs(group.wedgeFormations) do
        if f.id == formId then
            return f
        end
    end
    return nil
end

local function isOtherFormationAttacking(group, selfForm)
    for _, f in ipairs(group.wedgeFormations or {}) do
        if f ~= selfForm and (f.state == "telegraph" or f.state == "dive" or f.state == "salvo_telegraph") then
            return true
        end
    end
    return false
end

local function pickWedgePattern(group, lastPattern, streak, distSq)
    local nextPattern
    if not lastPattern then
        nextPattern = (group.rng() < 0.55) and "salvo" or "dive"
    elseif (streak or 0) >= 2 then
        nextPattern = (lastPattern == "dive") and "salvo" or "dive"
    else
        local switchChance = 0.70
        if distSq and distSq > 540 * 540 and lastPattern == "dive" then
            switchChance = 0.85
        elseif distSq and distSq < 210 * 210 and lastPattern == "salvo" then
            switchChance = 0.80
        end
        if group.rng() < switchChance then
            nextPattern = (lastPattern == "dive") and "salvo" or "dive"
        else
            nextPattern = lastPattern
        end
    end
    local nextStreak = (nextPattern == lastPattern) and ((streak or 0) + 1) or 1
    return nextPattern, nextStreak
end

local function smoothAngle(current, target, rate, dt)
    local diff = (target - current + math.pi) % tau - math.pi
    local step = math.min(1, dt * rate)
    return (current + diff * step) % tau
end

local function updateWedgeFormations(group, dt, ship)
    group.wedgeFormations = group.wedgeFormations or {}
    local formations = group.wedgeFormations
    local maxSize = math.min(1 + #WEDGE_FORMATION_SLOTS, group.wedgeFormationMaxSize or 5)
    local maxFormations = group.wedgeMaxFormations or 2
    local maxSlots = math.max(0, maxSize - 1)

    local alive = {}
    for _, e in ipairs(group.items) do
        if e.kind == 1 and not e.dead then
            alive[e] = true
        end
    end

    -- 1. Prune dead members and promote a surviving wingman if the leader was destroyed
    for fi = #formations, 1, -1 do
        local f = formations[fi]
        if f.leader and not alive[f.leader] then
            f.leader = nil
        end
        for s = 1, maxSlots do
            local m = f.slots[s]
            if m and not alive[m] then
                f.slots[s] = nil
            end
        end
        if not f.leader then
            for s = 1, maxSlots do
                local candidate = f.slots[s]
                if candidate then
                    f.leader = candidate
                    f.slots[s] = nil
                    candidate.wedgeSlotIndex = 0
                    break
                end
            end
        end
        if not f.leader then
            table.remove(formations, fi)
        else
            f.leader.wedgeFormationId = f.id
            f.leader.wedgeSlotIndex = 0
            local count = 1
            for s = 1, maxSlots do
                local m = f.slots[s]
                if m then
                    m.wedgeFormationId = f.id
                    m.wedgeSlotIndex = s
                    count = count + 1
                end
            end
            f.memberCount = count
        end
    end

    -- 2. Assign unassigned patrol WEDGEs (even across different waves) into open V-formation slots
    for _, e in ipairs(group.items) do
        if e.kind == 1 and not e.dead and e.phase == "patrol" then
            local existing = findWedgeFormation(group, e.wedgeFormationId)
            if not existing then
                e.wedgeFormationId = nil
                e.wedgeSlotIndex = nil
                local bestForm, bestSlot, bestDistSq = nil, nil, math.huge
                for _, f in ipairs(formations) do
                    if (f.memberCount or 1) < maxSize and f.leader then
                        local openSlot = nil
                        for s = 1, maxSlots do
                            if not f.slots[s] then
                                openSlot = s
                                break
                            end
                        end
                        if openSlot then
                            local dx = e.x - f.leader.x
                            local dy = e.y - f.leader.y
                            local d2 = dx * dx + dy * dy
                            if d2 < bestDistSq then
                                bestDistSq = d2
                                bestForm = f
                                bestSlot = openSlot
                            end
                        end
                    end
                end
                if bestForm and bestSlot then
                    bestForm.slots[bestSlot] = e
                    bestForm.memberCount = (bestForm.memberCount or 1) + 1
                    e.wedgeFormationId = bestForm.id
                    e.wedgeSlotIndex = bestSlot
                elseif #formations < maxFormations then
                    group.nextWedgeFormationId = (group.nextWedgeFormationId or 0) + 1
                    local side = (#formations == 0) and (e.slot or 1) or -((formations[1] and formations[1].side) or 1)
                    local newForm = {
                        id = group.nextWedgeFormationId,
                        leader = e,
                        slots = {},
                        memberCount = 1,
                        orbitRadius = 255 + group.rng() * 35,
                        side = side,
                        state = "orbit",
                        timer = 1.25 + group.rng() * 0.55 + (e.aiDelay or 0),
                        heading = e.angle or 0,
                        diveDirX = math.sin(e.angle or 0),
                        diveDirY = -math.cos(e.angle or 0),
                        lastPattern = nil,
                        patternStreak = 0,
                    }
                    formations[#formations + 1] = newForm
                    e.wedgeFormationId = newForm.id
                    e.wedgeSlotIndex = 0
                end
            end
        end
    end

    -- 2b. Compact front V-slots while orbiting so destroyed inner wingmen are replaced cleanly
    for _, f in ipairs(formations) do
        if f.state == "orbit" then
            local writeSlot = 1
            for readSlot = 1, maxSlots do
                local m = f.slots[readSlot]
                if m then
                    if readSlot ~= writeSlot then
                        f.slots[writeSlot] = m
                        f.slots[readSlot] = nil
                        m.wedgeSlotIndex = writeSlot
                    end
                    writeSlot = writeSlot + 1
                end
            end
        end
    end

    -- 2c. Merge depleted orbiting formations whenever their combined size fits in one V-formation (O(1))
    if #formations >= 2 then
        local merged = true
        while merged and #formations >= 2 do
            merged = false
            for i = 1, #formations - 1 do
                local a = formations[i]
                if a.state == "orbit" then
                    for j = i + 1, #formations do
                        local b = formations[j]
                        if b.state == "orbit" and (a.memberCount + b.memberCount) <= maxSize then
                            local target, donor, donorIdx
                            if a.memberCount >= b.memberCount then
                                target, donor, donorIdx = a, b, j
                            else
                                target, donor, donorIdx = b, a, i
                            end
                            local transfer = {}
                            if donor.leader then transfer[#transfer + 1] = donor.leader end
                            for s = 1, maxSlots do
                                if donor.slots[s] then transfer[#transfer + 1] = donor.slots[s] end
                            end
                            for _, member in ipairs(transfer) do
                                for s = 1, maxSlots do
                                    if not target.slots[s] then
                                        target.slots[s] = member
                                        member.wedgeFormationId = target.id
                                        member.wedgeSlotIndex = s
                                        target.memberCount = target.memberCount + 1
                                        break
                                    end
                                end
                            end
                            table.remove(formations, donorIdx)
                            merged = true
                            break
                        end
                    end
                end
                if merged then break end
            end
        end
    end

    -- 3. Advance synchronized formation state machine:
    --    Pattern 1 (salvo): orbit -> salvo_telegraph (cruise) -> fire missiles -> orbit
    --    Pattern 2 (dive):  orbit -> telegraph -> fast dive (no missiles) -> recover -> orbit
    if not dt or dt <= 0 or not ship then return end
    local wrapGrace = group.director and (group.director.wrapGrace or 0) > 0
    for _, f in ipairs(formations) do
        local leader = f.leader
        if leader and leader.phase == "patrol" and not leader.dead then
            f.timer = (f.timer or 0) - dt
            if f.state == "orbit" then
                local spdSq = (leader.vx or 0) ^ 2 + (leader.vy or 0) ^ 2
                local rawHeading = spdSq > 225 and math.atan2(leader.vx, -leader.vy) or leader.angle
                f.heading = smoothAngle(f.heading or rawHeading, rawHeading, 7.0, dt)
                local dx, dy = ship.x - leader.x, ship.y - leader.y
                local distSq = dx * dx + dy * dy
                if f.timer <= 0 and not wrapGrace and isInsideBounds(group, leader)
                    and distSq <= 640 * 640 and not isOtherFormationAttacking(group, f) then
                    local pattern, streak = pickWedgePattern(group, f.lastPattern, f.patternStreak, distSq)
                    f.lastPattern = pattern
                    f.patternStreak = streak
                    if pattern == "salvo" then
                        f.state = "salvo_telegraph"
                        f.timer = WEDGE_FORM_SALVO_TELEGRAPH_DURATION
                    else
                        f.state = "telegraph"
                        f.timer = WEDGE_FORM_TELEGRAPH_DURATION
                        local len = math.sqrt(distSq)
                        if len > 1e-4 then
                            f.diveDirX, f.diveDirY = dx / len, dy / len
                        else
                            f.diveDirX, f.diveDirY = math.sin(f.heading), -math.cos(f.heading)
                        end
                        f.heading = math.atan2(f.diveDirX, -f.diveDirY) % tau
                    end
                end
            elseif f.state == "salvo_telegraph" then
                local spdSq = (leader.vx or 0) ^ 2 + (leader.vy or 0) ^ 2
                local rawHeading = spdSq > 225 and math.atan2(leader.vx, -leader.vy) or leader.angle
                f.heading = smoothAngle(f.heading or rawHeading, rawHeading, 7.0, dt)
                if f.timer <= 0 then
                    -- Cruise-fire synchronized formation missile salvo without diving
                    if not leader.dead and (leader.empTimer or 0) <= 0 then
                        group.fire:shoot(leader, ship)
                    end
                    for s = 1, maxSlots do
                        local m = f.slots[s]
                        if m and not m.dead and m.phase == "patrol" and (m.empTimer or 0) <= 0 then
                            group.fire:shoot(m, ship)
                        end
                    end
                    if group.rng() < 0.30 then
                        f.side = -(f.side or 1)
                    end
                    f.state = "orbit"
                    f.timer = 1.15 + group.rng() * 0.55
                end
            elseif f.state == "telegraph" then
                local svx = (ship.vx or 0) + (ship.wrapVx or 0)
                local svy = (ship.vy or 0) + (ship.wrapVy or 0)
                local dx = (ship.x + svx * 0.22) - leader.x
                local dy = (ship.y + svy * 0.22) - leader.y
                local len = math.sqrt(dx * dx + dy * dy)
                if len > 1e-4 then
                    f.diveDirX, f.diveDirY = dx / len, dy / len
                end
                f.heading = math.atan2(f.diveDirX, -f.diveDirY) % tau
                if f.timer <= 0 then
                    f.state = "dive"
                    f.timer = WEDGE_FORM_DIVE_DURATION
                end
            elseif f.state == "dive" then
                f.heading = math.atan2(f.diveDirX, -f.diveDirY) % tau
                local along = (ship.x - leader.x) * f.diveDirX + (ship.y - leader.y) * f.diveDirY
                local left, right, top, bottom = patrolBounds(group, leader)
                local outFar = leader.x < left - 30 or leader.x > right + 30
                    or leader.y < top - 30 or leader.y > bottom + 30
                local passedTarget = f.timer <= WEDGE_FORM_DIVE_DURATION - 0.25 and along <= -120
                if f.timer <= 0 or outFar or passedTarget then
                    f.state = "recover"
                    f.timer = WEDGE_FORM_RECOVER_DURATION
                end
            else
                -- recover
                local spdSq = (leader.vx or 0) ^ 2 + (leader.vy or 0) ^ 2
                local rawHeading = spdSq > 225 and math.atan2(leader.vx, -leader.vy) or leader.angle
                f.heading = smoothAngle(f.heading or rawHeading, rawHeading, 6.0, dt)
                if f.timer <= 0 then
                    if group.rng() < 0.35 then
                        f.side = -(f.side or 1)
                    end
                    f.state = "orbit"
                    f.timer = 1.35 + group.rng() * 0.60
                end
            end
        end
    end
end

local function steerWingmanSmooth(enemy, dt, targetX, targetY, leaderVx, leaderVy, formationHeading, maxSpeed)
    local errX = targetX - enemy.x
    local errY = targetY - enemy.y
    local dist = math.sqrt(errX * errX + errY * errY)
    local desiredVx, desiredVy
    if dist > 26 then
        local catchSpeed = math.min(maxSpeed, 210 + dist * 1.45)
        desiredVx = leaderVx + (errX / dist) * catchSpeed
        desiredVy = leaderVy + (errY / dist) * catchSpeed
    else
        -- Tight spring lock to leader velocity + slot position (zero brake jitter)
        desiredVx = leaderVx + errX * 6.5
        desiredVy = leaderVy + errY * 6.5
    end
    desiredVx, desiredVy = limitVector(desiredVx, desiredVy, maxSpeed)
    local blend = math.min(1, dt * 9.0)
    enemy.vx = enemy.vx + (desiredVx - enemy.vx) * blend
    enemy.vy = enemy.vy + (desiredVy - enemy.vy) * blend
    enemy.x = enemy.x + enemy.vx * dt
    enemy.y = enemy.y + enemy.vy * dt

    local spdSq = enemy.vx * enemy.vx + enemy.vy * enemy.vy
    local desiredAngle = (dist <= 65 or spdSq < 225) and formationHeading or math.atan2(enemy.vx, -enemy.vy)
    enemy.angle = smoothAngle(enemy.angle, desiredAngle, 9.5, dt)
end

local function patrolWedge(group, enemy, dt, ship, aimAngle, definition)
    local ai = enemy.ai
    local formation = findWedgeFormation(group, enemy.wedgeFormationId)
    if not ai then
        ai = {
            state = "orbit",
            timer = 1.2 + group.rng() * 0.6 + (enemy.aiDelay or 0),
            orbitRadius = (formation and formation.orbitRadius) or (240 + group.rng() * 40),
            side = (formation and formation.side) or enemy.slot or 1,
            lastPattern = nil,
            patternStreak = 0,
        }
        enemy.ai = ai
    end

    -- Synchronized V-formation behavior (mixes cruising missile salvos and fast dives)
    if formation and formation.leader and not formation.leader.dead then
        local leader = formation.leader
        local isLeader = (leader == enemy)
        local fState = formation.state or "orbit"
        ai.state = fState

        if fState == "salvo_telegraph" then
            local progress = clamp(1 - (formation.timer or 0) / WEDGE_FORM_SALVO_TELEGRAPH_DURATION, 0, 1)
            enemy.diving = false
            enemy.telegraph = {
                kind = "salvo",
                progress = progress,
                angle = math.atan2(ship.y - enemy.y, ship.x - enemy.x),
            }
        elseif fState == "telegraph" then
            local progress = clamp(1 - (formation.timer or 0) / WEDGE_FORM_TELEGRAPH_DURATION, 0, 1)
            enemy.diving = false
            enemy.telegraph = { kind = "dive", progress = progress, dirX = formation.diveDirX, dirY = formation.diveDirY }
        elseif fState == "dive" then
            enemy.diving = true
            enemy.telegraph = nil
        else
            enemy.diving = false
            enemy.telegraph = nil
        end

        if isLeader then
            -- Leader flies at a steady, readable cruise speed so wingmen lock into crisp V-slots
            if fState == "orbit" or fState == "recover" or fState == "salvo_telegraph" then
                local dx, dy = enemy.x - ship.x, enemy.y - ship.y
                local distSq = dx * dx + dy * dy
                local baseBearing = distSq > 1e-4 and math.atan2(dy, dx) or (enemy.angle - math.pi / 2)
                local orbitAngle = baseBearing + (formation.side or 1) * math.rad(38)
                local radius = formation.orbitRadius or 255
                local tx, ty = clampToBounds(group, enemy,
                    ship.x + math.cos(orbitAngle) * radius,
                    ship.y + math.sin(orbitAngle) * radius)
                local cruise
                if fState == "recover" then
                    cruise = enemy.maxSpeed * 0.44
                elseif fState == "salvo_telegraph" then
                    cruise = enemy.maxSpeed * 0.42
                else
                    cruise = enemy.maxSpeed * 0.38
                end
                flyTo(enemy, dt, tx, ty, cruise, enemy.sepX * 0.5, enemy.sepY * 0.5, false)
            elseif fState == "telegraph" then
                local tx = enemy.x + formation.diveDirX * 240
                local ty = enemy.y + formation.diveDirY * 240
                flyTo(enemy, dt, tx, ty, enemy.maxSpeed * 0.20, 0, 0, nil)
                enemy.angle = smoothAngle(enemy.angle, formation.heading, 11.0, dt)
            else
                -- Synchronized fast formation dive (no missiles)
                local diveSpeed = enemy.maxSpeed * WEDGE_DIVE_SPEED_MULT
                local dvx = formation.diveDirX * diveSpeed
                local dvy = formation.diveDirY * diveSpeed
                local blend = math.min(1, dt * 11.0)
                enemy.vx = enemy.vx + (dvx - enemy.vx) * blend
                enemy.vy = enemy.vy + (dvy - enemy.vy) * blend
                enemy.x = enemy.x + enemy.vx * dt
                enemy.y = enemy.y + enemy.vy * dt
                enemy.angle = smoothAngle(enemy.angle, formation.heading, 14.0, dt)
            end
            return
        else
            -- Wingman locks cleanly onto its V-formation slot relative to the leader
            local slotDef = WEDGE_FORMATION_SLOTS[enemy.wedgeSlotIndex or 1] or WEDGE_FORMATION_SLOTS[1]
            local fx, fy = formationPosition(leader.x, leader.y, formation.heading or leader.angle, slotDef.right, slotDef.forward)
            local tx, ty = clampToBounds(group, enemy, fx, fy)
            local maxWingSpeed = (fState == "dive") and (enemy.maxSpeed * WEDGE_WING_DIVE_SPEED_MULT) or (enemy.maxSpeed * 0.86)
            steerWingmanSmooth(enemy, dt, tx, ty, leader.vx or 0, leader.vy or 0, formation.heading or leader.angle, maxWingSpeed)
            return
        end
    end

    -- Fallback for solo WEDGEs if all formation slots are full (also mixes cruise-salvo and fast dive)
    local evadeX, evadeY = aimEvasion(enemy, ship, aimAngle, dt)
    local steerX = enemy.sepX + evadeX * definition.evadeSpeed
    local steerY = enemy.sepY + evadeY * definition.evadeSpeed
    local wrapGrace = group.director and (group.director.wrapGrace or 0) > 0

    local function cruiseOrbit(speedMult)
        local dx, dy = enemy.x - ship.x, enemy.y - ship.y
        local baseBearing = (dx * dx + dy * dy > 1e-4) and math.atan2(dy, dx) or (enemy.angle - math.pi / 2)
        local orbitAngle = baseBearing + ai.side * math.rad(42)
        local tx, ty = clampToBounds(group, enemy,
            ship.x + math.cos(orbitAngle) * ai.orbitRadius,
            ship.y + math.sin(orbitAngle) * ai.orbitRadius)
        flyTo(enemy, dt, tx, ty, enemy.maxSpeed * speedMult, steerX, steerY, false)
    end

    ai.timer = (ai.timer or 0) - dt
    if ai.state == "salvo_telegraph" then
        enemy.diving = false
        local progress = clamp(1 - ai.timer / Enemies.wedgeSalvoTelegraphDuration, 0, 1)
        enemy.telegraph = {
            kind = "salvo",
            progress = progress,
            angle = math.atan2(ship.y - enemy.y, ship.x - enemy.x),
        }
        cruiseOrbit(0.52)
        if ai.timer <= 0 then
            group.fire:shoot(enemy, ship)
            enemy.telegraph = nil
            if group.rng() < 0.30 then ai.side = -ai.side end
            ai.state = "orbit"
            ai.timer = 1.15 + group.rng() * 0.55
        end
    elseif ai.state == "telegraph" then
        enemy.diving = false
        local svx = (ship.vx or 0) + (ship.wrapVx or 0)
        local svy = (ship.vy or 0) + (ship.wrapVy or 0)
        local dx = (ship.x + svx * 0.20) - enemy.x
        local dy = (ship.y + svy * 0.20) - enemy.y
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 1e-4 then
            ai.diveDirX, ai.diveDirY = dx / len, dy / len
        end
        local heading = math.atan2(ai.diveDirX or math.sin(enemy.angle), -(ai.diveDirY or -math.cos(enemy.angle))) % tau
        local progress = clamp(1 - ai.timer / Enemies.wedgeTelegraphDuration, 0, 1)
        enemy.telegraph = { kind = "dive", progress = progress, dirX = ai.diveDirX, dirY = ai.diveDirY }
        local tx = enemy.x + (ai.diveDirX or 0) * 220
        local ty = enemy.y + (ai.diveDirY or 0) * 220
        flyTo(enemy, dt, tx, ty, enemy.maxSpeed * 0.22, 0, 0, nil)
        enemy.angle = smoothAngle(enemy.angle, heading, 11.0, dt)
        if ai.timer <= 0 then
            ai.state = "dive"
            ai.timer = Enemies.wedgeDiveDuration
        end
    elseif ai.state == "dive" then
        enemy.diving = true
        enemy.telegraph = nil
        local dirX = ai.diveDirX or math.sin(enemy.angle)
        local dirY = ai.diveDirY or -math.cos(enemy.angle)
        local diveSpeed = enemy.maxSpeed * WEDGE_DIVE_SPEED_MULT
        local blend = math.min(1, dt * 11.0)
        enemy.vx = enemy.vx + (dirX * diveSpeed - enemy.vx) * blend
        enemy.vy = enemy.vy + (dirY * diveSpeed - enemy.vy) * blend
        enemy.x = enemy.x + enemy.vx * dt
        enemy.y = enemy.y + enemy.vy * dt
        local heading = math.atan2(dirX, -dirY) % tau
        enemy.angle = smoothAngle(enemy.angle, heading, 14.0, dt)
        local along = (ship.x - enemy.x) * dirX + (ship.y - enemy.y) * dirY
        local left, right, top, bottom = patrolBounds(group, enemy)
        local outFar = enemy.x < left - 30 or enemy.x > right + 30
            or enemy.y < top - 30 or enemy.y > bottom + 30
        local passedTarget = ai.timer <= Enemies.wedgeDiveDuration - 0.22 and along <= -120
        if ai.timer <= 0 or outFar or passedTarget then
            ai.state = "recover"
            ai.timer = Enemies.wedgeRecoverDuration
        end
    elseif ai.state == "recover" then
        enemy.diving = false
        enemy.telegraph = nil
        cruiseOrbit(0.48)
        if ai.timer <= 0 then
            if group.rng() < 0.35 then ai.side = -ai.side end
            ai.state = "orbit"
            ai.timer = 1.35 + group.rng() * 0.60
        end
    else
        enemy.diving = false
        enemy.telegraph = nil
        cruiseOrbit(0.52)
        local dx, dy = ship.x - enemy.x, ship.y - enemy.y
        local distSq = dx * dx + dy * dy
        if ai.timer <= 0 and not wrapGrace and isInsideBounds(group, enemy) and distSq <= 640 * 640 then
            local pattern, streak = pickWedgePattern(group, ai.lastPattern, ai.patternStreak, distSq)
            if pattern == "dive" and not group:canStartAttack(enemy) then
                pattern = "salvo"
                streak = (ai.lastPattern == "salvo") and ((ai.patternStreak or 0) + 1) or 1
            end
            ai.lastPattern = pattern
            ai.patternStreak = streak
            if pattern == "salvo" then
                ai.state = "salvo_telegraph"
                ai.timer = Enemies.wedgeSalvoTelegraphDuration
            else
                local len = math.sqrt(distSq)
                if len > 1e-4 then
                    ai.diveDirX, ai.diveDirY = dx / len, dy / len
                else
                    ai.diveDirX, ai.diveDirY = math.sin(enemy.angle), -math.cos(enemy.angle)
                end
                ai.state = "telegraph"
                ai.timer = Enemies.wedgeTelegraphDuration
            end
        end
    end
end

local function equilateralStrafeTarget(group, enemy, ship, ai)
    local dx, dy = enemy.x - ship.x, enemy.y - ship.y
    local baseAngle = (dx * dx + dy * dy > 1e-4) and math.atan2(dy, dx) or (enemy.angle - math.pi / 2)
    local targetAngle = baseAngle + ai.strafeDir * math.rad(35)
    local tx, ty = clampToBounds(group, enemy,
        ship.x + math.cos(targetAngle) * ai.preferredDist,
        ship.y + math.sin(targetAngle) * ai.preferredDist)
    if (tx - ship.x) ^ 2 + (ty - ship.y) ^ 2 < 180 * 180 then
        local inAngle = math.atan2(Arena.height * 0.5 - ship.y, Arena.width * 0.5 - ship.x) + ai.strafeDir * math.rad(25)
        tx, ty = clampToBounds(group, enemy,
            ship.x + math.cos(inAngle) * ai.preferredDist,
            ship.y + math.sin(inAngle) * ai.preferredDist)
    end
    return tx, ty
end

local function patrolEquilateral(group, enemy, dt, ship)
    enemy.aimed = false
    enemy.diving = false
    local ai = enemy.ai
    if not ai then
        ai = {
            state = "reposition",
            timer = 0.85 + group.rng() * 0.8 + (enemy.aiDelay or 0),
            preferredDist = 285 + group.rng() * 115,
            strafeDir = enemy.slot or 1,
        }
        enemy.ai = ai
    end

    if ai.state == "reposition" then
        enemy.telegraph = nil
        ai.timer = ai.timer - dt
        local tx, ty = equilateralStrafeTarget(group, enemy, ship, ai)
        flyTo(enemy, dt, tx, ty, enemy.maxSpeed * 0.62, enemy.sepX, enemy.sepY, false)
        if ai.timer <= 0 and isInsideBounds(group, enemy) and group:canStartAttack(enemy) then
            ai.state = "track"
            ai.timer = Enemies.laserTrackDuration
            ai.lockGrace = 0.35
            enemy.telegraph = { kind = "laser_track", progress = 0, angle = enemy.angle - math.pi / 2, locked = false }
        end
    elseif ai.state == "track" then
        ai.timer = ai.timer - dt
        local aimShipAngle = angleToShip(enemy, ship)
        pilot(enemy, dt, 0, 0, aimShipAngle, true)
        local progress = clamp(1 - ai.timer / Enemies.laserTrackDuration, 0, 1)
        enemy.telegraph = { kind = "laser_track", progress = progress, angle = enemy.angle - math.pi / 2, locked = false }
        if ai.timer <= 0 then
            if math.abs(turnError(enemy, aimShipAngle)) <= math.rad(10) or ai.lockGrace <= 0 then
                ai.lockAngle = enemy.angle - math.pi / 2
                ai.state = "lock"
                ai.timer = Enemies.laserLockDuration
                enemy.telegraph = { kind = "laser_lock", progress = 0, angle = ai.lockAngle, locked = true }
            else
                ai.lockGrace = ai.lockGrace - dt
            end
        end
    elseif ai.state == "lock" then
        ai.timer = ai.timer - dt
        pilot(enemy, dt, 0, 0, ai.lockAngle + math.pi / 2, true)
        local progress = clamp(1 - ai.timer / Enemies.laserLockDuration, 0, 1)
        enemy.telegraph = { kind = "laser_lock", progress = progress, angle = ai.lockAngle, locked = true }
        if ai.timer <= 0 then
            group.fire:shoot(enemy, ship, { angle = ai.lockAngle })
            addEntityPush(enemy, -math.cos(ai.lockAngle) * Enemies.laserRecoilSpeed,
                -math.sin(ai.lockAngle) * Enemies.laserRecoilSpeed, enemyMaxPushSpeed)
            enemy.telegraph = nil
            ai.state = "recoil"
            ai.timer = Enemies.laserRecoilDuration
        end
    else
        enemy.telegraph = nil
        ai.timer = ai.timer - dt
        pilot(enemy, dt, 0, 0, (ai.lockAngle or (enemy.angle - math.pi / 2)) + math.pi / 2, false)
        if ai.timer <= 0 then
            if group.rng() < 0.5 then ai.strafeDir = -ai.strafeDir end
            ai.state = "reposition"
            ai.timer = 1.2 + group.rng() * 0.8
        end
    end
end

local function obtuseVantage(group, enemy, ship, ai)
    local dx, dy = enemy.x - ship.x, enemy.y - ship.y
    local baseAngle = (dx * dx + dy * dy > 1e-4) and math.atan2(dy, dx) or (enemy.angle - math.pi / 2)
    local targetAngle = baseAngle + ai.strafeDir * math.rad(28)
    local ringDist = 285
    local rx = ship.x + math.cos(targetAngle) * ringDist
    local ry = ship.y + math.sin(targetAngle) * ringDist
    local vx = rx * 0.70 + (Arena.width * 0.5) * 0.30
    local vy = ry * 0.70 + (Arena.height * 0.5) * 0.30
    return clampToBounds(group, enemy, vx, vy)
end

local function patrolObtuse(group, enemy, dt, ship)
    enemy.aimed = false
    enemy.diving = false
    local ai = enemy.ai
    if not ai then
        ai = {
            state = "advance",
            timer = 1.0 + group.rng() * 0.5 + (enemy.aiDelay or 0),
            attackIndex = 0,
            strafeDir = enemy.slot or 1,
        }
        enemy.ai = ai
    end

    if ai.state == "advance" then
        enemy.telegraph = nil
        ai.timer = ai.timer - dt
        local tx, ty = obtuseVantage(group, enemy, ship, ai)
        flyTo(enemy, dt, tx, ty, enemy.maxSpeed * 0.58, enemy.sepX, enemy.sepY, false)
        if ai.timer <= 0 and isInsideBounds(group, enemy) and group:canStartAttack(enemy) then
            group:notifyAttackStarted(enemy)
            ai.attackIndex = ai.attackIndex + 1
            ai.nextPattern = "curtain"
            ai.telegraphDuration = Enemies.obtuseCurtainTelegraph
            ai.state = "telegraph"
            ai.timer = ai.telegraphDuration
            enemy.telegraph = {
                kind = "curtain",
                progress = 0,
                angle = math.atan2(ship.y - enemy.y, ship.x - enemy.x),
            }
        end
    elseif ai.state == "telegraph" then
        ai.timer = ai.timer - dt
        local tx, ty = obtuseVantage(group, enemy, ship, ai)
        flyTo(enemy, dt, tx, ty, enemy.maxSpeed * 0.34, enemy.sepX, enemy.sepY, false)
        local progress = clamp(1 - ai.timer / ai.telegraphDuration, 0, 1)
        enemy.telegraph = {
            kind = "curtain",
            progress = progress,
            angle = math.atan2(ship.y - enemy.y, ship.x - enemy.x),
        }
        if ai.timer <= 0 then
            ai.burst = group.fire:shoot(enemy, ship, { pattern = ai.nextPattern })
            enemy.telegraph = nil
            ai.state = "firing"
            ai.timer = 1.1
        end
    else
        enemy.telegraph = nil
        ai.timer = ai.timer - dt
        local tx, ty = obtuseVantage(group, enemy, ship, ai)
        flyTo(enemy, dt, tx, ty, enemy.maxSpeed * 0.40, enemy.sepX, enemy.sepY, false)
        if not ai.burst or (ai.burst.remaining or 0) <= 0 or ai.timer <= 0 then
            ai.burst = nil
            if group.rng() < 0.4 then ai.strafeDir = -ai.strafeDir end
            ai.state = "advance"
            ai.timer = 1.55 + group.rng() * 0.65
        end
    end
end

local function spinnerAnchor(group, enemy, ship, ai)
    local left, right, top, bottom = patrolBounds(group, enemy)
    local minX = math.max(left, math.min(right, 175))
    local maxX = math.max(minX, math.min(right, Arena.width - 175))
    local minY = math.max(top, math.min(bottom, 150))
    local maxY = math.max(minY, math.min(bottom, Arena.height - 150))
    local ax = clamp(ai.anchorX or enemy.x, minX, maxX)
    local ay = clamp(ai.anchorY or enemy.y, minY, maxY)
    local dx, dy = ax - ship.x, ay - ship.y
    local distSq = dx * dx + dy * dy
    if distSq < 160 * 160 then
        local oppX = ship.x < Arena.width * 0.5 and (Arena.width * 0.72) or (Arena.width * 0.28)
        local oppY = ship.y < Arena.height * 0.5 and (Arena.height * 0.72) or (Arena.height * 0.28)
        ax = clamp(oppX + ai.spinDir * 45, minX, maxX)
        ay = clamp(oppY - ai.spinDir * 35, minY, maxY)
        ai.anchorX, ai.anchorY = ax, ay
    end
    return ax, ay
end

local function patrolSpinner(group, enemy, dt, ship)
    enemy.aimed = false
    enemy.diving = false
    local ai = enemy.ai
    if not ai then
        local ax = clamp(enemy.x, 175, Arena.width - 175)
        local ay = clamp(enemy.y, 150, Arena.height - 150)
        ai = {
            state = "drift",
            timer = 0.8 + group.rng() * 0.6 + (enemy.aiDelay or 0),
            attackIndex = 0,
            spinDir = enemy.slot or 1,
            anchorX = ax,
            anchorY = ay,
        }
        enemy.ai = ai
    end

    if ai.state == "drift" then
        enemy.telegraph = nil
        ai.timer = ai.timer - dt
        local tx, ty = spinnerAnchor(group, enemy, ship, ai)
        flyTo(enemy, dt, tx, ty, enemy.maxSpeed * 0.62, enemy.sepX, enemy.sepY, false)
        if ai.timer <= 0 and isInsideBounds(group, enemy) and group:canStartAttack(enemy) then
            group:notifyAttackStarted(enemy)
            ai.attackIndex = ai.attackIndex + 1
            ai.nextPattern = (ai.attackIndex % 2 == 1) and "spiral" or "ring"
            ai.telegraphDuration = (ai.nextPattern == "spiral")
                and Enemies.spinnerSpiralTelegraph or Enemies.spinnerRingTelegraph
            ai.state = "telegraph"
            ai.timer = ai.telegraphDuration
            enemy.telegraph = {
                kind = ai.nextPattern,
                progress = 0,
                angle = enemy.angle - math.pi / 2,
            }
        end
    elseif ai.state == "telegraph" then
        ai.timer = ai.timer - dt
        pilot(enemy, dt, 0, 0, enemy.angle + ai.spinDir * 0.45, false)
        local progress = clamp(1 - ai.timer / ai.telegraphDuration, 0, 1)
        enemy.telegraph = {
            kind = ai.nextPattern,
            progress = progress,
            angle = enemy.angle - math.pi / 2,
        }
        if ai.timer <= 0 then
            ai.burst = group.fire:shoot(enemy, ship, {
                pattern = ai.nextPattern,
                angle = enemy.angle - math.pi / 2,
            })
            enemy.telegraph = nil
            ai.state = "firing"
            ai.timer = 1.05
        end
    else
        enemy.telegraph = nil
        ai.timer = ai.timer - dt
        pilot(enemy, dt, 0, 0, enemy.angle + ai.spinDir * 0.45, false)
        if not ai.burst or (ai.burst.remaining or 0) <= 0 or ai.timer <= 0 then
            ai.burst = nil
            if group.rng() < 0.4 then ai.spinDir = -ai.spinDir end
            ai.state = "drift"
            ai.timer = 1.35 + group.rng() * 0.65
        end
    end
end

local function patrol(group, enemy, dt, ship, aimAngle, definition)
    if enemy.kind == 1 then
        patrolWedge(group, enemy, dt, ship, aimAngle, definition)
    elseif enemy.kind == 2 then
        patrolEquilateral(group, enemy, dt, ship)
    elseif enemy.kind == 3 then
        patrolObtuse(group, enemy, dt, ship)
    else
        patrolSpinner(group, enemy, dt, ship)
    end
end

local function departureGoal(enemy, view)
    local wave = enemy.wave
    if not wave.exit then
        local leader = wave.leader
        local reference = leader and not leader.dead and leader or enemy
        local distances = {reference.x - view.left, view.right - reference.x,
            reference.y - view.top, view.bottom - reference.y}
        local bestCost, bestEdge = math.huge, 1
        for edge, angle in ipairs(departureAngles) do
            local turn = math.abs((angle - reference.angle + math.pi) % tau - math.pi)
            local cost = distances[edge] + turn * reference.maxSpeed / reference.turnSpeed
            if cost < bestCost then bestCost, bestEdge = cost, edge end
        end
        wave.exit = {
            edge = bestEdge,
            x = clamp(reference.x, view.left, view.right),
            y = clamp(reference.y, view.top, view.bottom),
        }
    end

    -- If the viewport expands, extend the same exit so all ships can still clear it.
    local exit = wave.exit
    if exit.edge == 1 then exit.x = math.min(exit.x, view.left - exitMargin)
    elseif exit.edge == 2 then exit.x = math.max(exit.x, view.right + exitMargin)
    elseif exit.edge == 3 then exit.y = math.min(exit.y, view.top - exitMargin)
    else exit.y = math.max(exit.y, view.bottom + exitMargin) end
    return exit
end

local function clearedExit(enemy, view, edge)
    local radius = enemy.radius + 2
    if edge == 1 then return enemy.x + radius < view.left end
    if edge == 2 then return enemy.x - radius > view.right end
    if edge == 3 then return enemy.y + radius < view.top end
    return enemy.y - radius > view.bottom
end

local wrappedDelta = MathUtil.wrappedDelta

function Enemies.computeCollisionDamage(ship, enemy, shipVx, shipVy, enemyVx, enemyVy, nx, ny)
    local nLenSq = (nx or 0) * (nx or 0) + (ny or 0) * (ny or 0)
    if nLenSq <= 1e-8 then return 0, 0, 0 end
    if math.abs(nLenSq - 1) > 1e-6 then
        local nLen = math.sqrt(nLenSq)
        nx, ny = nx / nLen, ny / nLen
    end
    local svx, svy = shipVx or 0, shipVy or 0
    local evx, evy = enemyVx or 0, enemyVy or 0
    local closingSpeed = math.max(0, -((svx - evx) * nx + (svy - evy) * ny))
    if closingSpeed < Enemies.collisionMinSpeed then
        return 0, 0, closingSpeed
    end
    local speedFactor = math.min(Enemies.collisionMaxSpeedFactor,
        ((closingSpeed - Enemies.collisionMinSpeed) / Enemies.collisionRefSpeed) ^ Enemies.collisionSpeedExponent)
    local playerIn = math.max(0, -(svx * nx + svy * ny))
    local enemyIn = math.max(0, evx * nx + evy * ny)
    local playerMass = math.max(Ship.minMass or 0.5, (ship and ship.mass) or Ship.mass)
    local enemyMass = math.max(0.1, (enemy and enemy.mass) or 1.0)
    local v0 = Enemies.collisionMomentumBaseSpeed
    local pPlayer = playerMass * (v0 + playerIn)
    local pEnemy = enemyMass * (v0 + enemyIn)
    local pSum = pPlayer + pEnemy
    local ratioToEnemy = pSum > 0 and (2 * pPlayer / pSum) or 1
    local ratioToPlayer = pSum > 0 and (2 * pEnemy / pSum) or 1
    local mRef = Enemies.collisionRefMass
    local rawEnemyDmg = Enemies.collisionEnemyDamageScale * speedFactor * math.sqrt(playerMass / mRef) * ratioToEnemy
    local rawPlayerDmg = Enemies.collisionPlayerDamageScale * speedFactor * math.sqrt(enemyMass / mRef) * ratioToPlayer
    local enemyDmg = rawEnemyDmg > 0 and math.max(1, math.floor(rawEnemyDmg + 0.5)) or 0
    local playerDmg = rawPlayerDmg > 0 and math.max(1, math.floor(rawPlayerDmg + 0.5)) or 0
    return playerDmg, enemyDmg, closingSpeed
end

local function checkContact(group, enemy, enemyIndex, ship, x, y, motion, elapsed, step, gladiator)
    if ship:isDestroyed() then return false end
    if Enemies.isIntangible(enemy) or ship:isInvulnerable() then
        enemy.contactRadius = nil
        enemy.nearMiss = nil
        return false
    end
    local dx, dy = enemy.x - x, enemy.y - y
    local margin = enemy.radius
    -- An enemy moving outside the arena can only hit the player if its hitbox reaches inside.
    local near, far = Collision.rectangleInterval(x + margin, y + margin, dx, dy,
        Arena.width + 2 * margin, Arena.height + 2 * margin)
    local first, last = math.max(0, near), math.min(1, far)
    if first > last then
        enemy.contactRadius = nil
        if gladiator then gladiator:finishNearMiss(enemy, "aerobatics", ship.x, ship.y - ship:hitRadius() - 8) end
        return false
    end

    local shipX, shipY = motion.x + motion.vx * elapsed, motion.y + motion.vy * elapsed
    local vx, vy = dx - motion.vx * step, dy - motion.vy * step
    local middle = (first + last) * 0.5
    local rx = wrappedDelta(x - shipX + vx * middle, Arena.width) - vx * middle
    local ry = wrappedDelta(y - shipY + vy * middle, Arena.height) - vy * middle
    local radius = enemy.contactRadius or ship:hitRadius() + margin
    local span = last - first
    local startRx, startRy = rx + vx * first, ry + vy * first
    local segVx, segVy = vx * span, vy * span
    local collided = enemy.contactRadius ~= nil
    local contactT = nil
    local barrierGeom = (not enemy.contactRadius and ship.getKineticBarrierGeom) and ship:getKineticBarrierGeom() or nil
    if barrierGeom then
        local bRadius = barrierGeom.radius + margin
        local bt = Collision.circleEntry(startRx, startRy, segVx, segVy, bRadius)
        if bt then
            local crx = startRx + segVx * bt
            local cry = startRy + segVy * bt
            local inward = (crx * segVx + cry * segVy) <= 0
            local onOuterArc = (bt > 1e-9) or ((crx * crx + cry * cry) >= (bRadius - 4) * (bRadius - 4))
            if inward and onOuterArc and ship:isPointInKineticBarrierArc(crx, cry) then
                contactT = bt
                radius = bRadius
            end
        end
    end
    if not contactT and not enemy.contactRadius then
        contactT = Collision.circleEntry(startRx, startRy, segVx, segVy, radius)
    end
    if contactT then
        collided = true
        local barrierBlock = barrierGeom ~= nil and radius > (ship:hitRadius() + margin + 1e-3)
        if (barrierBlock or not ship:hasShield()) and not ship:isInvulnerable() and (enemy.collisionCooldown or 0) <= 0 then
            local svx, svy = motion.vx or 0, motion.vy or 0
            if svx * svx + svy * svy < 1e-6 then
                svx, svy = ship:worldVelocity()
            end
            local evx = step > 0 and (dx / step) or 0
            local evy = step > 0 and (dy / step) or 0
            if evx * evx + evy * evy < 1e-6 then
                evx = (enemy.vx or 0) + (enemy.pushVx or 0)
                evy = (enemy.vy or 0) + (enemy.pushVy or 0)
            end
            local knockX = -(startRx + segVx * contactT)
            local knockY = -(startRy + segVy * contactT)
            local nLenSq = knockX * knockX + knockY * knockY
            local nx, ny
            if nLenSq > 1e-8 then
                local nLen = math.sqrt(nLenSq)
                nx, ny = knockX / nLen, knockY / nLen
            else
                local rvx, rvy = -(svx - evx), -(svy - evy)
                local rLenSq = rvx * rvx + rvy * rvy
                if rLenSq > 1e-8 then
                    local rLen = math.sqrt(rLenSq)
                    nx, ny = rvx / rLen, rvy / rLen
                else
                    nx, ny = 1, 0
                end
            end
            knockX, knockY = nx, ny

            local playerDmg, enemyDmg = Enemies.computeCollisionDamage(ship, enemy, svx, svy, evx, evy, nx, ny)
            if enemyDmg > 0 or playerDmg > 0 then
                enemy.collisionCooldown = Enemies.collisionCooldown
                local idx = (group.items[enemyIndex] == enemy) and enemyIndex or nil
                if not idx then
                    for k = 1, #group.items do
                        if group.items[k] == enemy then
                            idx = k
                            break
                        end
                    end
                end
                local destroyed = false
                if enemyDmg > 0 and idx then
                    _, destroyed = group:damage(idx, enemyDmg)
                    if not destroyed then
                        Sfx.play("impact")
                    end
                end
                if playerDmg > 0 then
                    local knockMult = destroyed and Enemies.collisionRamKillKnockMult or 1
                    ship:takeDamage(playerDmg, knockX, knockY, knockMult)
                    if gladiator then gladiator:syncPlayerDamage(ship) end
                end
                if destroyed then
                    return true
                end
            end
        end
    end

    -- Keep the contact latched until separation, even if the shield broke on impact.
    local endX, endY = rx + vx, ry + vy
    local endDistSq = endX * endX + endY * endY
    enemy.contactRadius = (not ship:isInvulnerable()) and last == 1 and endDistSq <= radius * radius and radius or nil
    if gladiator and not ship:isDestroyed() then
        local minDist, minT = Collision.closestDistance(startRx, startRy, segVx, segVy)
        local endDist = math.sqrt(endDistSq)
        local relativeSpeed = step > 0 and math.sqrt(vx * vx + vy * vy) / step or 0
        local at = elapsed + step * (first + span * minT)
        local px = (motion.x + motion.vx * at) % Arena.width
        local py = (motion.y + motion.vy * at) % Arena.height
        local grazeX = px + (startRx + segVx * minT) * 0.5
        local grazeY = py + (startRy + segVy * minT) * 0.5
        gladiator:trackNearMiss(enemy, minDist, endDist, radius, relativeSpeed, "aerobatics", collided,
            grazeX, grazeY)
    end
    return false
end

function addEntityPush(entity, dvx, dvy, maxSpeed)
    if not dvx or not dvy then return end
    if entity.addPush then
        entity:addPush(dvx, dvy, maxSpeed)
        return
    end
    local vx = (entity.pushVx or 0) + dvx
    local vy = (entity.pushVy or 0) + dvy
    local cap = maxSpeed or entity.maxPushSpeed or Ship.maxPushSpeed
    if cap and cap > 0 then
        local lenSq = vx * vx + vy * vy
        if lenSq > cap * cap then
            local scale = cap / math.sqrt(lenSq)
            vx, vy = vx * scale, vy * scale
        end
    end
    entity.pushVx, entity.pushVy = vx, vy
end

local function integrateEnemyPush(enemy, dt)
    local pOldX, pOldY = enemy.pushVx or 0, enemy.pushVy or 0
    if pOldX == 0 and pOldY == 0 then return end
    local pDecay = math.exp(-(enemy.pushDecay or Ship.pushDecay) * dt)
    local pNewX, pNewY = pOldX * pDecay, pOldY * pDecay
    if pNewX * pNewX + pNewY * pNewY < 4 then
        pNewX, pNewY = 0, 0
    end
    enemy.pushVx, enemy.pushVy = pNewX, pNewY
    enemy.x = enemy.x + (pOldX + pNewX) * 0.5 * dt
    enemy.y = enemy.y + (pOldY + pNewY) * 0.5 * dt
end

local function resolvePlayerEnemy(items, ship, contacted)
    if not ship or ship:isDestroyed() then return false end
    local shipRadius = ship:hitRadius()
    local invShip = 1 / (ship.mass or Ship.mass)
    local moved = false
    for i = 1, #items do
        local enemy = items[i]
        local er = enemy.radius or 0
        if not Enemies.isIntangible(enemy)
            and enemy.x + er >= 0 and enemy.x - er <= Arena.width
            and enemy.y + er >= 0 and enemy.y - er <= Arena.height then
            local minDist = shipRadius + er
            local dx = wrappedDelta(ship.x - enemy.x, Arena.width)
            local dy = wrappedDelta(ship.y - enemy.y, Arena.height)
            local distSq = dx * dx + dy * dy
            if distSq < minDist * minDist then
                local dist = math.sqrt(distSq)
                local nx, ny
                if dist > 1e-6 then
                    nx, ny = dx / dist, dy / dist
                else
                    nx, ny = 1, 0
                end
                local overlap = minDist - dist
                local invEnemy = 1 / (enemy.mass or 1)
                local invSum = invShip + invEnemy
                local shareShip, shareEnemy = invShip / invSum, invEnemy / invSum
                ship:displaceWrapped(nx * overlap * shareShip, ny * overlap * shareShip, Arena.width, Arena.height)
                enemy.x = enemy.x - nx * overlap * shareEnemy
                enemy.y = enemy.y - ny * overlap * shareEnemy

                local pairKey = -i
                if not contacted[pairKey] then
                    contacted[pairKey] = true
                    local svxNoKnock = (ship.vx or 0) + (ship.wrapVx or 0) + (ship.pushVx or 0)
                    local svyNoKnock = (ship.vy or 0) + (ship.wrapVy or 0) + (ship.pushVy or 0)
                    local svxFull, svyFull = svxNoKnock + (ship.knockVx or 0), svyNoKnock + (ship.knockVy or 0)
                    local evx, evy = (enemy.vx or 0) + (enemy.pushVx or 0), (enemy.vy or 0) + (enemy.pushVy or 0)
                    local relVnNoKnock = (svxNoKnock - evx) * nx + (svyNoKnock - evy) * ny
                    local relVnFull = (svxFull - evx) * nx + (svyFull - evy) * ny
                    local targetSep = math.min(playerMaxPushSpeed,
                        playerPushBase + math.max(0, -relVnNoKnock) * collisionRestitution)

                    local enemyImpulse = math.max(playerPushBase * shareEnemy,
                        (targetSep - relVnNoKnock) * shareEnemy)
                    addEntityPush(enemy, -nx * enemyImpulse, -ny * enemyImpulse, enemyMaxPushSpeed)

                    if relVnFull < targetSep then
                        local playerImpulse = (targetSep - relVnFull) * shareShip
                        addEntityPush(ship, nx * playerImpulse, ny * playerImpulse, playerMaxPushSpeed)
                    end
                end
                moved = true
            end
        end
    end
    return moved
end

local function resolveCollisions(items, ship)
    if #items == 0 then return end
    local contacted = {}
    for _ = 1, collisionIterations do
        if not resolvePlayerEnemy(items, ship, contacted) then
            break
        end
    end
end

local deathPalettes = {
    [1] = { { 1.0, 0.588, 0.471 }, { 1.0, 0.910, 0.820 }, { 0.729, 0.176, 0.275 } },
    [2] = { { 1.0, 0.24, 0.62 }, { 1.0, 0.78, 0.92 }, { 0.68, 0.22, 0.36 } },
    [3] = { { 1.0, 0.78, 0.28 }, { 1.0, 0.96, 0.74 }, { 1.0, 0.36, 0.22 } },
    [4] = { { 0.84, 0.36, 1.0 }, { 0.96, 0.88, 1.0 }, { 0.48, 0.14, 0.68 } },
}

local function moveEnemyStep(group, enemy, enemyIndex, dt, ship, aimAngle, motion, elapsed, companions)
    local definition = group.types[enemy.kind]
    local view = group.view
    local remaining = dt
    local localElapsed = elapsed
    while remaining > 1e-9 do
        local x, y = enemy.x, enemy.y
        local step = remaining
        if enemy.phase == "departing" then
            local exit = departureGoal(enemy, view)
            if clearedExit(enemy, view, exit.edge) then return true end
            flyTo(enemy, step, exit.x, exit.y, enemy.maxSpeed, 0, 0)
            integrateEnemyPush(enemy, step)
        elseif enemy.phase == "warping" then
            step = math.min(remaining, enemy.phaseRemaining)
            enemy.vx, enemy.vy = 0, 0
            enemy.accelerating, enemy.braking = false, false
            enemy.phaseRemaining = enemy.phaseRemaining - step
            if enemy.phaseRemaining <= 1e-9 then
                enemy.phase = "patrol"
                enemy.phaseRemaining = enemy.patrolDuration or group.patrolDuration
                enemy.angle = angleToShip(enemy, ship)
                group.deathBursts = group.deathBursts or {}
                local palette = deathPalettes[enemy.kind] or deathPalettes[1]
                group.deathBursts[#group.deathBursts + 1] = {
                    x = enemy.x, y = enemy.y, maxRadius = (enemy.radius or 20) * 2.1,
                    age = 0, duration = 0.28, color = palette[1],
                }
                Sfx.play("enemy_warp_arrive")
            end
        elseif enemy.phase == "edge_warning" then
            step = math.min(remaining, enemy.phaseRemaining)
            enemy.vx, enemy.vy = 0, 0
            enemy.accelerating, enemy.braking = false, false
            enemy.phaseRemaining = enemy.phaseRemaining - step
            if enemy.phaseRemaining <= 1e-9 then
                enemy.phase = "entering"
                enemy.phaseRemaining = enemy.entryDuration or 0.75
                local spd = enemy.entrySpeed or entrySpeed
                enemy.vx = math.sin(enemy.angle) * spd
                enemy.vy = -math.cos(enemy.angle) * spd
            end
        elseif enemy.phase == "entering" then
            step = math.min(remaining, enemy.phaseRemaining)
            if step > 0 then
                local angle = enemy.angle
                local spd = enemy.entrySpeed or entrySpeed
                pilot(enemy, step, math.sin(angle) * spd, -math.cos(angle) * spd, angle)
                integrateEnemyPush(enemy, step)
            end
            enemy.phaseRemaining = enemy.phaseRemaining - step
            if enemy.phaseRemaining <= 1e-9 then
                enemy.phase, enemy.phaseRemaining = "patrol", enemy.patrolDuration or group.patrolDuration
            end
        else
            if (enemy.empTimer or 0) > 0 then
                step = math.min(remaining, enemy.empTimer)
                enemy.empTimer = math.max(0, enemy.empTimer - step)
                enemy.telegraph = nil
                enemy.diving = false
                enemy.aimed = false
                enemy.accelerating = false
                enemy.braking = false
                local oldVx, oldVy = enemy:updateFlightVelocity(step, false, false, 0, 0)
                enemy.x = enemy.x + (oldVx + enemy.vx) * 0.5 * step
                enemy.y = enemy.y + (oldVy + enemy.vy) * 0.5 * step
                integrateEnemyPush(enemy, step)
            elseif enemy.phaseRemaining == math.huge then
                local moveStep = step
                if (enemy.slowTimer or 0) > 0 then
                    moveStep = step * (enemy.slowMult or 1.0)
                    enemy.slowTimer = math.max(0, enemy.slowTimer - step)
                    if enemy.slowTimer <= 1e-9 then
                        enemy.slowTimer = 0
                        enemy.slowMult = nil
                    end
                end
                local aiTarget = (companions and companions.getAggroTarget and companions:getAggroTarget(ship, enemy.x, enemy.y)) or ship
                patrol(group, enemy, moveStep, aiTarget, aimAngle, definition)
                integrateEnemyPush(enemy, moveStep)
            else
                step = math.min(remaining, enemy.phaseRemaining)
                if step > 0 then
                    local moveStep = step
                    if (enemy.slowTimer or 0) > 0 then
                        moveStep = step * (enemy.slowMult or 1.0)
                        enemy.slowTimer = math.max(0, enemy.slowTimer - step)
                        if enemy.slowTimer <= 1e-9 then
                            enemy.slowTimer = 0
                            enemy.slowMult = nil
                        end
                    end
                    local aiTarget = (companions and companions.getAggroTarget and companions:getAggroTarget(ship, enemy.x, enemy.y)) or ship
                    patrol(group, enemy, moveStep, aiTarget, aimAngle, definition)
                    integrateEnemyPush(enemy, moveStep)
                end
                enemy.phaseRemaining = enemy.phaseRemaining - step
                if enemy.phaseRemaining <= 1e-9 then
                    enemy.phase, enemy.goal, enemy.aimed = "departing", nil, false
                    enemy.telegraph, enemy.diving, enemy.ai = nil, false, nil
                    departureGoal(enemy, view)
                end
            end
        end
        if step > 0 then
            enemy.collisionCooldown = math.max(0, (enemy.collisionCooldown or 0) - step)
            if checkContact(group, enemy, enemyIndex, ship, x, y, motion, localElapsed, step, group.gladiator) or enemy.dead then
                return false
            end
        end
        localElapsed = localElapsed + step
        remaining = remaining - step
    end
    return enemy.phase == "departing" and clearedExit(enemy, view, enemy.wave.exit.edge)
end

local function advance(group, first, totalDt, ship, aimAngle, motion, companions)
    for i = first, #group.items do
        local enemy = group.items[i]
        enemy.prevX, enemy.prevY = enemy.x, enemy.y
    end
    local remaining = totalDt
    local elapsed = motion.duration - totalDt
    while remaining > 1e-9 do
        local substep = math.min(remaining, 1 / 60)
        for i = #group.items, first, -1 do
            local enemy = group.items[i]
            if moveEnemyStep(group, enemy, i, substep, ship, aimAngle, motion, elapsed, companions) then
                enemy.dead = true
                table.remove(group.items, i)
            end
        end
        elapsed = elapsed + substep
        remaining = remaining - substep
    end
    resolveCollisions(group.items, ship)
end

local function computeSeparation(items)
    local count = #items
    for i = 1, count do
        items[i].sepX, items[i].sepY = 0, 0
    end
    for i = 1, count - 1 do
        local a = items[i]
        if not Enemies.isIntangible(a) then
            for j = i + 1, count do
                local b = items[j]
                if not Enemies.isIntangible(b) then
                    local sameWedgeForm = (a.kind == 1 and b.kind == 1
                        and a.wedgeFormationId ~= nil and a.wedgeFormationId == b.wedgeFormationId)
                    if not sameWedgeForm then
                        local dx, dy = a.x - b.x, a.y - b.y
                        local minDist = a.radius + b.radius + 26
                        local distSq = dx * dx + dy * dy
                        if distSq < minDist * minDist then
                            local dist = math.sqrt(distSq)
                            local ux, uy
                            if dist > 1e-4 then
                                ux, uy = dx / dist, dy / dist
                            else
                                local fallback = (i * 1.7 + j * 2.3) % tau
                                ux, uy = math.cos(fallback), math.sin(fallback)
                            end
                            local push = (minDist - dist) / minDist * 86
                            a.sepX, a.sepY = a.sepX + ux * push, a.sepY + uy * push
                            b.sepX, b.sepY = b.sepX - ux * push, b.sepY - uy * push
                        end
                    end
                end
            end
        end
    end
end

function Enemies:update(dt, ship, aimAngle, camera, width, height, companions)
    if dt <= 0 then return end
    self:updateEffects(dt)
    if self.director then
        local d = self.director
        d.obtuseCooldown = math.max(0, (d.obtuseCooldown or 0) - dt)
        d.spinnerCooldown = math.max(0, (d.spinnerCooldown or 0) - dt)
        d.wrapGrace = math.max(0, (d.wrapGrace or 0) - dt)
        local wrapCount = (ship and ship.wrapEvents) or 0
        if d.lastWrapEvents == nil then
            d.lastWrapEvents = wrapCount
        elseif wrapCount > d.lastWrapEvents then
            d.lastWrapEvents = wrapCount
            d.wrapGrace = math.max(d.wrapGrace, self.wrapGraceDuration)
        end
    end
    if camera then
        self.view.left, self.view.top = camera:screenToWorld(0, 0, width, height)
        self.view.right, self.view.bottom = camera:screenToWorld(width, height, width, height)
    end
    for _, enemy in ipairs(self.items) do
        if (enemy.hitFlash or 0) > 0 then
            enemy.hitFlash = math.max(0, enemy.hitFlash - dt)
        end
    end
    self.playerCombatPower = ship.combatPower or Ship.combatPower
    if self.gladiator then self.gladiator:beginEvasionBatch(ship) end
    self.fire:update(dt, ship, self.gladiator, companions)
    updateWedgeFormations(self, dt, ship)
    computeSeparation(self.items)
    local x, y = ship.prevX or ship.x, ship.prevY or ship.y
    local motion = {x = x, y = y, duration = dt,
        vx = wrappedDelta(ship.x - x, Arena.width) / dt, vy = wrappedDelta(ship.y - y, Arena.height) / dt}
    advance(self, 1, dt, ship, aimAngle, motion, companions)
    if self.bosses then
        self.bosses:update(dt, ship, camera, width, height, companions)
    end

    if self.waveMode then
        if (self.spawnRate or 0) <= 0 then
            if self.gladiator then self.gladiator:endEvasionBatch(ship) end
            return
        end
        self:updatePendingSpawns(dt, ship)
        local totalWaves = self.totalWaves or 0
        local currentWave = self.currentWave or 0
        if currentWave < totalWaves then
            local nextWave = currentWave + 1
            local hasPending = self:hasPendingWaveSpawns()
            local isNextBossWave = (self.bossWave or 0) > 0 and nextWave == self.bossWave
            local shouldSpawn = false
            if currentWave == 0 then
                self.waveTimer = (self.waveTimer or 0) - dt
                if self.waveTimer <= 0 then
                    shouldSpawn = true
                end
            elseif isNextBossWave then
                -- Summon the wave-18 boss cleanly once the preceding wave and its reinforcements are cleared.
                if #self.items == 0 and not hasPending then
                    shouldSpawn = true
                end
            else
                if #self.items == 0 and not hasPending then
                    shouldSpawn = true
                else
                    self.waveTimer = (self.waveTimer or 0) - dt
                    local overlapLimit = self.waveOverlapThreshold or 8
                    if self.waveTimer <= 0 and not hasPending and #self.items < overlapLimit then
                        shouldSpawn = true
                    end
                end
            end
            if shouldSpawn then
                if isNextBossWave or #self.items < self:effectiveMaxCount() then
                    local over = math.max(0, -(self.waveTimer or 0))
                    local first = #self.items + 1
                    self:spawnWave(ship, nextWave)
                    if over > 0 and currentWave == 0 and not isNextBossWave then
                        advance(self, first, math.min(dt, over), ship, aimAngle, motion)
                    end
                else
                    self.waveTimer = 0
                end
            end
        end
        if self.gladiator then self.gladiator:endEvasionBatch(ship) end
        return
    end

    if self.squadsRemaining ~= nil and self.squadsRemaining <= 0 then
        self.spawnAccumulator = 0
        if self.gladiator then self.gladiator:endEvasionBatch(ship) end
        return
    end
    if #self.items + squadSize > self.maxCount then
        self.spawnAccumulator = 0
        if self.gladiator then self.gladiator:endEvasionBatch(ship) end
        return
    end
    self.spawnAccumulator = self.spawnAccumulator + dt * self.spawnRate
    local count = math.floor(self.spawnAccumulator + 1e-9)
    self.spawnAccumulator = math.max(0, self.spawnAccumulator - count)
    for i = 1, count do
        if #self.items + squadSize > self.maxCount then break end
        if self.squadsRemaining ~= nil and self.squadsRemaining <= 0 then break end
        local first = #self.items + 1
        self:spawnSquad(ship)
        if self.squadsRemaining ~= nil then
            self.squadsRemaining = math.max(0, self.squadsRemaining - 1)
        end
        local slice = (count - i + self.spawnAccumulator) / self.spawnRate
        -- A new arrival moves only for the portion of the frame after its birth.
        advance(self, first, slice, ship, aimAngle, motion)
    end
    if self.gladiator then self.gladiator:endEvasionBatch(ship) end
end

local function positionAt(enemy, fraction)
    local x, y = enemy.prevX or enemy.x, enemy.prevY or enemy.y
    return x + (enemy.x - x) * fraction, y + (enemy.y - y) * fraction
end

function Enemies:spawnDeathEffect(enemy)
    if not enemy then return end
    local rng = self.rng or math.random
    local palette = deathPalettes[enemy.kind] or deathPalettes[1]
    self.deathBursts = self.deathBursts or {}
    self.deathParticles = self.deathParticles or {}

    self.deathBursts[#self.deathBursts + 1] = {
        x = enemy.x or 0,
        y = enemy.y or 0,
        maxRadius = (enemy.radius or 20) * 2.3,
        age = 0,
        duration = 0.28,
        color = palette[1],
    }

    local count = enemy.kind == 3 and 30 or (enemy.kind == 4 and 24 or (enemy.kind == 2 and 20 or 14))
    local speedScale = enemy.kind == 3 and 1.2 or 1.0
    local evx, evy = (enemy.vx or 0) * 0.3, (enemy.vy or 0) * 0.3
    local ex, ey = enemy.x or 0, enemy.y or 0
    for i = 1, count do
        local angle = (i / count) * tau + (rng() - 0.5) * 0.45
        local speed = (85 + rng() * 195) * speedScale
        local shape = (i % 3 == 0) and "shard" or "spark"
        local color = palette[((i - 1) % #palette) + 1]
        self.deathParticles[#self.deathParticles + 1] = {
            x = ex + math.cos(angle) * (rng() * (enemy.radius or 16) * 0.45),
            y = ey + math.sin(angle) * (rng() * (enemy.radius or 16) * 0.45),
            vx = math.cos(angle) * speed + evx,
            vy = math.sin(angle) * speed + evy,
            drag = 2.4 + rng() * 1.4,
            age = 0,
            lifetime = 0.38 + rng() * 0.40,
            size = shape == "shard" and (3.2 + rng() * 2.3) or (2.2 + rng() * 2.0),
            shape = shape,
            angle = rng() * tau,
            spin = (rng() - 0.5) * 14,
            r = color[1],
            g = color[2],
            b = color[3],
        }
    end
end

function Enemies:updateEffects(dt)
    if not dt or dt <= 0 then return end
    if self.deathBursts then
        for i = #self.deathBursts, 1, -1 do
            local burst = self.deathBursts[i]
            burst.age = burst.age + dt
            if burst.age >= burst.duration then
                table.remove(self.deathBursts, i)
            end
        end
    end
    if self.deathParticles then
        for i = #self.deathParticles, 1, -1 do
            local p = self.deathParticles[i]
            p.age = p.age + dt
            if p.age >= p.lifetime then
                table.remove(self.deathParticles, i)
            else
                local damp = math.exp(-p.drag * dt)
                p.vx = p.vx * damp
                p.vy = p.vy * damp
                p.x = p.x + p.vx * dt
                p.y = p.y + p.vy * dt
                p.angle = p.angle + p.spin * dt
            end
        end
    end
end

function Enemies:clearEffects()
    self.deathParticles = {}
    self.deathBursts = {}
end

function Enemies:destroy(index, opts)
    local enemy = self.items[index]
    if not enemy then return end
    enemy.dead = true
    enemy.nearMiss = nil
    enemy.telegraph = nil
    enemy.diving = false
    self:spawnDeathEffect(enemy)
    local pitchScale = enemy.kind == 1 and 1.14 or (enemy.kind == 3 and 0.80 or (enemy.kind == 4 and 0.92 or 1.0))
    Sfx.play("enemy_destroy", pitchScale)
    table.remove(self.items, index)
    self.kills = self.kills + 1
    if enemy.kind then
        self.killsByKind[enemy.kind] = (self.killsByKind[enemy.kind] or 0) + 1
    end
    if self.gladiator then
        local enemyPower = enemy.combatPower
            or (enemy.kind and self.types[enemy.kind] and self.types[enemy.kind].combatPower)
            or Ship.combatPower
        self.gladiator:recordDestroy(enemyPower, self.playerCombatPower or Ship.combatPower, enemy.x, enemy.y)
    end
    if not (opts and opts.suppressTriggers) then
        self:handleEnemyKilled(enemy)
    end
end

function Enemies:damage(index, amount)
    local enemy = self.items[index]
    if not enemy then return false, false end
    if enemy.hp == nil or amount == nil then
        self:destroy(index)
        return true, true
    end
    enemy.hp = enemy.hp - math.max(0, amount)
    if enemy.hp <= 0 then
        self:destroy(index)
        return true, true
    end
    enemy.hitFlash = 0.09
    return true, false
end

function Enemies:damageEntity(target, amount, hitX, hitY)
    if not target then return false, false end
    if target.isBoss and target.collider and self.bosses then
        return self.bosses:applyDamage(target.collider, amount, hitX, hitY)
    end
    for i = #self.items, 1, -1 do
        if self.items[i] == target then
            return self:damage(i, amount)
        end
    end
    return false, false
end

function Enemies:applySlow(enemy, speedMult, duration)
    if not enemy or enemy.dead then return false end
    local mult = math.max(0.05, math.min(1.0, speedMult or 0.30))
    local dur = math.max(0.05, duration or 0.15)
    enemy.slowTimer = math.max(enemy.slowTimer or 0, dur)
    enemy.slowMult = enemy.slowMult and math.min(enemy.slowMult, mult) or mult
    return true
end

function Enemies:applySlowArea(x, y, radius, speedMult, duration)
    local affected = 0
    local r = radius or 0
    for _, enemy in ipairs(self.items or {}) do
        if enemy and not enemy.dead and enemy.phase ~= "warping" and enemy.phase ~= "edge_warning" then
            local limit = r + (enemy.radius or 16)
            local dx, dy = enemy.x - x, enemy.y - y
            if dx * dx + dy * dy <= limit * limit then
                if self:applySlow(enemy, speedMult, duration) then
                    affected = affected + 1
                end
            end
        end
    end
    return affected
end

function Enemies:applyEmp(enemy, duration)
    if not enemy or not duration or duration <= 0 then return false end
    if Enemies.isIntangible(enemy) then return false end
    enemy.empTimer = math.max(enemy.empTimer or 0, duration)
    enemy.telegraph = nil
    enemy.diving = false
    enemy.aimed = false
    enemy.accelerating = false
    enemy.braking = false
    if enemy.ai then
        enemy.ai.burst = nil
        if enemy.kind == 1 then
            enemy.ai.state = "orbit"
            enemy.ai.timer = 0.8
        elseif enemy.kind == 2 then
            enemy.ai.state = "reposition"
            enemy.ai.timer = 0.9
        elseif enemy.kind == 3 then
            enemy.ai.state = "advance"
            enemy.ai.timer = 1.0
        else
            enemy.ai.state = "drift"
            enemy.ai.timer = 0.9
        end
    end
    if self.fire and self.fire.cancelBurstsForEnemy then
        self.fire:cancelBurstsForEnemy(enemy)
    end
    return true
end

local function resolveView(group, viewOrCamera, width, height)
    if viewOrCamera then
        if viewOrCamera.screenToWorld and width and height then
            local left, top = viewOrCamera:screenToWorld(0, 0, width, height)
            local right, bottom = viewOrCamera:screenToWorld(width, height, width, height)
            return left, top, right, bottom
        elseif viewOrCamera.left then
            return viewOrCamera.left, viewOrCamera.top, viewOrCamera.right, viewOrCamera.bottom
        end
    end
    local view = group.view
    return view.left, view.top, view.right, view.bottom
end

function Enemies:isOnScreen(x, y, viewOrCamera, width, height)
    local left, top, right, bottom = resolveView(self, viewOrCamera, width, height)
    local eps = 1e-6
    return x >= left - eps and x <= right + eps and y >= top - eps and y <= bottom + eps
end

function Enemies:hitArea(x, y, radius, fraction, viewOrCamera, width, height, damage)
    local left, top, right, bottom = resolveView(self, viewOrCamera, width, height)
    local eps = 1e-6
    local hit = false
    for i = #self.items, 1, -1 do
        local enemy = self.items[i]
        if not Enemies.isIntangible(enemy) then
            local ex, ey = positionAt(enemy, fraction or 1)
            if ex >= left - eps and ex <= right + eps and ey >= top - eps and ey <= bottom + eps
                and (ex - x) ^ 2 + (ey - y) ^ 2 <= (radius + enemy.radius) ^ 2 then
                self:damage(i, damage)
                hit = true
            end
        end
    end
    if self.bosses and self.bosses:hitArea(x, y, radius, fraction, left, top, right, bottom, damage) then
        hit = true
    end
    return hit
end

function Enemies:applyEmpArea(x, y, radius, fraction, viewOrCamera, width, height, duration)
    if not duration or duration <= 0 then return false end
    local left, top, right, bottom = resolveView(self, viewOrCamera, width, height)
    local eps = 1e-6
    local affected = false
    for i = #self.items, 1, -1 do
        local enemy = self.items[i]
        if not Enemies.isIntangible(enemy) then
            local ex, ey = positionAt(enemy, fraction or 1)
            if ex >= left - eps and ex <= right + eps and ey >= top - eps and ey <= bottom + eps
                and (ex - x) ^ 2 + (ey - y) ^ 2 <= (radius + enemy.radius) ^ 2 then
                if self:applyEmp(enemy, duration) then
                    affected = true
                end
            end
        end
    end
    if self.bosses and self.bosses.applyEmpArea then
        if self.bosses:applyEmpArea(x, y, radius, fraction, left, top, right, bottom, duration) then
            affected = true
        end
    end
    return affected
end

function Enemies:findSegmentHitsAll(x1, y1, x2, y2, startFraction, endFraction, viewOrCamera, width, height, hitSet)
    startFraction, endFraction = startFraction or 0, endFraction or 1
    local left, top, right, bottom = resolveView(self, viewOrCamera, width, height)
    local eps = 1e-6
    local dx, dy = x2 - x1, y2 - y1
    local near, far = Collision.rectangleInterval(
        x1 - (left - eps), y1 - (top - eps), dx, dy,
        (right - left) + 2 * eps, (bottom - top) + 2 * eps)
    local segStart, segEnd = math.max(0, near), math.min(1, far)
    if segStart > segEnd then return {} end

    local cx1, cy1 = x1 + dx * segStart, y1 + dy * segStart
    local span = segEnd - segStart
    local cdx, cdy = dx * span, dy * span
    local fStart = startFraction + (endFraction - startFraction) * segStart
    local fEnd = startFraction + (endFraction - startFraction) * segEnd

    local hits = {}
    for _, enemy in ipairs(self.items) do
        if (not hitSet or not hitSet[enemy]) and not Enemies.isIntangible(enemy) then
            local startX, startY = positionAt(enemy, fStart)
            local endX, endY = positionAt(enemy, fEnd)
            local rx, ry = cx1 - startX, cy1 - startY
            local vx, vy = cdx - (endX - startX), cdy - (endY - startY)
            local localT = Collision.circleEntry(rx, ry, vx, vy, enemy.radius + 2)
            if localT then
                local t = segStart + span * localT
                local ex = startX + (endX - startX) * localT
                local ey = startY + (endY - startY) * localT
                if ex >= left - eps and ex <= right + eps and ey >= top - eps and ey <= bottom + eps then
                    hits[#hits + 1] = {
                        x = x1 + dx * t,
                        y = y1 + dy * t,
                        t = t,
                        enemy = enemy,
                        target = enemy,
                    }
                end
            end
        end
    end

    if self.bosses and self.bosses.getPrimaryBoss and self.bosses:getPrimaryBoss() then
        local colliders = self.bosses:getActiveColliders()
        for _, c in ipairs(colliders) do
            if c.hittable ~= false and (not hitSet or not hitSet[c]) then
                local px0, py0 = c.prevX or c.x, c.prevY or c.y
                local sX = px0 + (c.x - px0) * fStart
                local sY = py0 + (c.y - py0) * fStart
                local eX = px0 + (c.x - px0) * fEnd
                local eY = py0 + (c.y - py0) * fEnd
                local r = c.radius or 20
                if c.x + r >= left - eps and c.x - r <= right + eps and c.y + r >= top - eps and c.y - r <= bottom + eps then
                    local rx, ry = cx1 - sX, cy1 - sY
                    local vx, vy = cdx - (eX - sX), cdy - (eY - sY)
                    local localT = Collision.circleEntry(rx, ry, vx, vy, r + 2)
                    if localT then
                        local t = segStart + span * localT
                        local hx, hy = x1 + dx * t, y1 + dy * t
                        if hx >= left - eps and hx <= right + eps and hy >= top - eps and hy <= bottom + eps then
                            hits[#hits + 1] = {
                                x = hx,
                                y = hy,
                                t = t,
                                enemy = c,
                                target = { isBoss = true, collider = c },
                            }
                        end
                    end
                end
            end
        end
    end

    if #hits > 1 then
        table.sort(hits, compareByT)
    end
    return hits
end

function Enemies:findSegmentHit(x1, y1, x2, y2, startFraction, endFraction, viewOrCamera, width, height, excludeEnemy)
    startFraction, endFraction = startFraction or 0, endFraction or 1
    local left, top, right, bottom = resolveView(self, viewOrCamera, width, height)
    local eps = 1e-6
    local dx, dy = x2 - x1, y2 - y1
    local near, far = Collision.rectangleInterval(
        x1 - (left - eps), y1 - (top - eps), dx, dy,
        (right - left) + 2 * eps, (bottom - top) + 2 * eps)
    local segStart, segEnd = math.max(0, near), math.min(1, far)
    if segStart > segEnd then return nil end

    local cx1, cy1 = x1 + dx * segStart, y1 + dy * segStart
    local span = segEnd - segStart
    local cdx, cdy = dx * span, dy * span
    local fStart = startFraction + (endFraction - startFraction) * segStart
    local fEnd = startFraction + (endFraction - startFraction) * segEnd

    local nearest, hitIndex = math.huge, nil
    for i, enemy in ipairs(self.items) do
        if enemy ~= excludeEnemy and not Enemies.isIntangible(enemy) then
            local startX, startY = positionAt(enemy, fStart)
            local endX, endY = positionAt(enemy, fEnd)
            local rx, ry = cx1 - startX, cy1 - startY
            local vx, vy = cdx - (endX - startX), cdy - (endY - startY)
            local localT = Collision.circleEntry(rx, ry, vx, vy, enemy.radius + 2)
            if localT then
                local t = segStart + span * localT
                if t < nearest then
                    local ex = startX + (endX - startX) * localT
                    local ey = startY + (endY - startY) * localT
                    if ex >= left - eps and ex <= right + eps and ey >= top - eps and ey <= bottom + eps then
                        nearest, hitIndex = t, i
                    end
                end
            end
        end
    end
    local bossX, bossY, bossT, bossCol
    if self.bosses then
        bossX, bossY, bossT, bossCol = self.bosses:findSegmentHit(
            x1, y1, x2, y2, startFraction, endFraction, left, top, right, bottom, excludeEnemy
        )
    end
    if bossCol and (not hitIndex or bossT < nearest) then
        return bossX, bossY, bossT, { isBoss = true, collider = bossCol }, bossCol
    end
    if hitIndex then
        return x1 + dx * nearest, y1 + dy * nearest, nearest, hitIndex, self.items[hitIndex]
    end
end

function Enemies:hitSegment(x1, y1, x2, y2, startFraction, endFraction, viewOrCamera, width, height, damage, excludeEnemy)
    local hitX, hitY, nearest, hitIndex, hitEnemy = self:findSegmentHit(
        x1, y1, x2, y2, startFraction, endFraction, viewOrCamera, width, height, excludeEnemy)
    if hitIndex then
        if type(hitIndex) == "table" and hitIndex.isBoss and self.bosses then
            local _, destroyed = self.bosses:applyDamage(hitIndex.collider, damage, hitX, hitY)
            return hitX, hitY, nearest, hitEnemy, destroyed
        end
        local _, destroyed = self:damage(hitIndex, damage)
        return hitX, hitY, nearest, hitEnemy, destroyed
    end
end


require("src.combat.enemies_render")(Enemies, {
    deathPalettes = deathPalettes,
})
require("src.combat.enemies_replay")(Enemies)

return Enemies
