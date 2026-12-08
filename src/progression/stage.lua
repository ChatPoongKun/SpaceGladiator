-- Stage progression manager for SpaceGladiator.
-- Each level spans 3 stages of 6 sequential waves (18 waves per level) with
-- staggered reinforcements and kill-triggered spawns. Every 3rd stage
-- (stage 3, 6, 9, ...) summons the level boss on wave 6.
-- Passing opts.bossId or opts.isBoss = true launches a direct boss-only stage
-- (e.g. CLI --boss=dreadnought).

local Stage = {}
Stage.__index = Stage

Stage.DEFAULT_LEVEL = 1
Stage.DEFAULT_DURATION = 45
Stage.WAVES_PER_STAGE = 6
Stage.STAGES_PER_LEVEL = 3
Stage.BOSS_WAVE = 6
Stage.WAVE_INTERVAL = 16.0
Stage.INITIAL_WAVE_DELAY = 0
Stage.BASE_SQUADS = Stage.WAVES_PER_STAGE
Stage.BOSS_INTERVAL = Stage.STAGES_PER_LEVEL
Stage.BOSS_ORDER = { "dreadnought", "ouroboros", "citadel" }

function Stage.isBossStageNumber(stageNumber)
    local num = math.max(1, math.floor(tonumber(stageNumber) or 1))
    return num >= Stage.BOSS_INTERVAL and (num % Stage.BOSS_INTERVAL) == 0
end

function Stage.levelForStage(stageNumber)
    local num = math.max(1, math.floor(tonumber(stageNumber) or 1))
    local levelIdx = math.floor((num - 1) / Stage.STAGES_PER_LEVEL)
    return (levelIdx % 3) + 1
end

function Stage.bossIdForStage(stageNumber)
    local num = math.max(1, math.floor(tonumber(stageNumber) or Stage.BOSS_INTERVAL))
    local bossIdx = math.max(1, math.ceil(num / Stage.BOSS_INTERVAL))
    return Stage.BOSS_ORDER[((bossIdx - 1) % #Stage.BOSS_ORDER) + 1]
end

function Stage.new(stageNumber, opts)
    opts = opts or {}
    local num = math.max(1, math.floor(tonumber(stageNumber) or 1))
    -- Direct boss-only stage is used only when explicitly requested (e.g. --boss=...).
    -- Normal 3rd stages run 6 waves with the boss arriving on wave 6.
    local isBoss = opts.isBoss
    if isBoss == nil then
        isBoss = (opts.bossId ~= nil)
    end
    local hasBossWave = (not isBoss) and (opts.bossWave ~= nil and opts.bossWave > 0 or Stage.isBossStageNumber(num))
    local bossId = (isBoss or hasBossWave) and (opts.bossId or Stage.bossIdForStage(num)) or nil
    local level = opts.level or Stage.levelForStage(num)
    local totalWaves = opts.totalWaves or (isBoss and 0 or Stage.WAVES_PER_STAGE)
    local bossWave
    if isBoss then
        bossWave = 0
    elseif opts.bossWave ~= nil then
        bossWave = opts.bossWave
    elseif Stage.isBossStageNumber(num) and totalWaves > 0 then
        bossWave = math.min(Stage.BOSS_WAVE, totalWaves)
    else
        bossWave = 0
    end
    local waveInterval = opts.waveInterval or Stage.WAVE_INTERVAL
    local initialWaveDelay = opts.initialWaveDelay ~= nil and opts.initialWaveDelay or Stage.INITIAL_WAVE_DELAY
    local totalSquads = opts.totalSquads or totalWaves
    local duration = opts.duration or math.huge
    local featuredReward = opts.featuredReward or nil
    local defaultMult = (featuredReward and featuredReward.id == "coin_jackpot" and 1.5)
        or ((isBoss or bossWave > 0) and 1.5 or 1)
    local scoreMultiplier = opts.scoreMultiplier or defaultMult
    return setmetatable({
        number = num,
        level = level,
        duration = duration,
        elapsed = 0,
        totalWaves = totalWaves,
        bossWave = bossWave,
        waveInterval = waveInterval,
        initialWaveDelay = initialWaveDelay,
        totalSquads = totalSquads,
        isBoss = isBoss == true,
        bossId = bossId,
        cleared = false,
        clearReason = nil,
        featuredReward = featuredReward,
        scoreMultiplier = scoreMultiplier,
    }, Stage)
end

function Stage:remainingTime()
    if self.duration == math.huge then return math.huge end
    return math.max(0, self.duration - self.elapsed)
end

function Stage:isOvertime()
    return not self.cleared and self.elapsed >= self.duration
end

function Stage:configureEnemies(enemies)
    if not enemies then return end
    enemies.waveMode = not self.isBoss
    enemies.totalWaves = self.totalWaves
    enemies.bossWave = self.bossWave or 0
    enemies.bossId = self.bossId
    enemies.bossWaveSpawned = false
    enemies.currentWave = 0
    enemies.waveInterval = self.waveInterval
    enemies.waveTimer = self.initialWaveDelay
    enemies.squadsRemaining = self.totalSquads
    enemies.stageNumber = self.number or 1
    enemies.stageLevel = self.level or Stage.DEFAULT_LEVEL
    enemies.waveIndex = 0
    enemies.stageEnemiesDestroyed = 0
    enemies.stageEnemiesDeparted = 0
    enemies.isBossStage = self.isBoss == true
    if enemies.resetWaveSchedule then
        enemies:resetWaveSchedule()
    end
    if enemies.bosses then
        if self.isBoss and self.bossId then
            enemies.bosses:spawn(self.bossId, { stageNumber = self.number })
        else
            enemies.bosses:clear()
        end
    end
end

function Stage:update(dt, enemies)
    if self.cleared or dt <= 0 then return false end
    self.elapsed = self.elapsed + dt

    if self.isBoss then
        local activeCount = (enemies and enemies.items) and #enemies.items or 0
        if activeCount == 0 and enemies and enemies.bosses and enemies.bosses:isDefeatedAndSettled() then
            self.cleared = true
            self.clearReason = "BOSS DEFEATED"
            return true
        end
        return false
    end

    local activeCount = (enemies and enemies.items) and #enemies.items or 0
    local hasPendingSpawns = enemies and enemies.hasPendingWaveSpawns and enemies:hasPendingWaveSpawns() or false
    local hasBossWave = (self.bossWave or 0) > 0
    local bossSpawned = enemies and enemies.bossWaveSpawned == true
    local bossSettled = (not enemies) or (not enemies.bosses) or enemies.bosses:isDefeatedAndSettled()
    local timeUp = self.duration ~= math.huge and self.elapsed >= self.duration

    -- If a finite duration cap was specified, stop scheduling additional waves after expiry.
    if timeUp and enemies then
        if enemies.squadsRemaining ~= nil and enemies.squadsRemaining > 0 then
            enemies.squadsRemaining = 0
        end
        if enemies.waveMode then
            enemies.currentWave = enemies.totalWaves or 0
        end
        if enemies.resetWaveSchedule then
            enemies:resetWaveSchedule()
        end
    end

    -- Never end the stage while active enemies, queued reinforcements, or an active/dying boss remain.
    if activeCount > 0 or hasPendingSpawns or not bossSettled then
        return false
    end

    -- All waves spawned (including boss wave on stage 3/6/9...) and zero active hostiles remain
    local wavesDone = enemies and (
        (enemies.waveMode and (enemies.currentWave or 0) >= (enemies.totalWaves or 0))
        or (not enemies.waveMode and enemies.squadsRemaining == 0)
    )
    if hasBossWave and not bossSpawned and not timeUp then
        return false
    end

    if wavesDone and not timeUp then
        self.cleared = true
        self.clearReason = hasBossWave and "BOSS DEFEATED" or "ALL HOSTILES CLEARED"
        return true
    end

    -- Finite time limit reached and zero enemies remain
    if timeUp then
        self.cleared = true
        self.clearReason = "STAGE TIME COMPLETE"
        return true
    end

    return false
end

function Stage:nextStage(opts)
    local nextOpts = {}
    if opts then
        for k, v in pairs(opts) do nextOpts[k] = v end
    end
    local nextNum = (self.number or 1) + 1
    if nextOpts.level == nil then
        nextOpts.level = Stage.levelForStage(nextNum)
    end
    return Stage.new(nextNum, nextOpts)
end

return Stage
