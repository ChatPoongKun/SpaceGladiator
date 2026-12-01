-- Stage progression manager for SpaceGladiator.
-- Each normal stage runs 6 sequential waves (either on a fixed wave timer or
-- immediately when all active enemies are destroyed). The stage never ends while
-- active hostiles remain, clearing once all scheduled waves are defeated.

local Stage = {}
Stage.__index = Stage

Stage.DEFAULT_LEVEL = 1
Stage.DEFAULT_DURATION = 45
Stage.WAVES_PER_STAGE = 6
Stage.WAVE_INTERVAL = 12.0
Stage.INITIAL_WAVE_DELAY = 0.25
Stage.BASE_SQUADS = Stage.WAVES_PER_STAGE
Stage.BOSS_INTERVAL = 3
Stage.BOSS_ORDER = { "dreadnought", "ouroboros", "citadel" }

function Stage.isBossStageNumber(stageNumber)
    local num = tonumber(stageNumber) or 1
    return num >= Stage.BOSS_INTERVAL and (num % Stage.BOSS_INTERVAL) == 0
end

function Stage.bossIdForStage(stageNumber)
    local num = tonumber(stageNumber) or Stage.BOSS_INTERVAL
    local bossIdx = math.max(1, math.floor(num / Stage.BOSS_INTERVAL))
    return Stage.BOSS_ORDER[((bossIdx - 1) % #Stage.BOSS_ORDER) + 1]
end

function Stage.new(stageNumber, opts)
    opts = opts or {}
    local num = stageNumber or 1
    local isBoss = opts.isBoss
    if isBoss == nil then
        isBoss = (opts.bossId ~= nil) or Stage.isBossStageNumber(num)
    end
    local bossId = isBoss and (opts.bossId or Stage.bossIdForStage(num)) or nil
    local level = opts.level or Stage.DEFAULT_LEVEL
    local totalWaves = opts.totalWaves or (isBoss and 0 or Stage.WAVES_PER_STAGE)
    local waveInterval = opts.waveInterval or Stage.WAVE_INTERVAL
    local initialWaveDelay = opts.initialWaveDelay ~= nil and opts.initialWaveDelay or Stage.INITIAL_WAVE_DELAY
    local totalSquads = opts.totalSquads or totalWaves
    local duration = opts.duration or math.huge
    local featuredReward = opts.featuredReward or nil
    local defaultMult = (featuredReward and featuredReward.id == "coin_jackpot" and 1.5) or (isBoss and 1.5 or 1)
    local scoreMultiplier = opts.scoreMultiplier or defaultMult
    return setmetatable({
        number = num,
        level = level,
        duration = duration,
        elapsed = 0,
        totalWaves = totalWaves,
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
    enemies.currentWave = 0
    enemies.waveInterval = self.waveInterval
    enemies.waveTimer = self.initialWaveDelay
    enemies.squadsRemaining = self.totalSquads
    enemies.stageNumber = self.number or 1
    enemies.waveIndex = 0
    enemies.stageEnemiesDestroyed = 0
    enemies.stageEnemiesDeparted = 0
    enemies.isBossStage = self.isBoss == true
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
    local timeUp = self.duration ~= math.huge and self.elapsed >= self.duration

    -- If a finite duration cap was specified, stop scheduling additional waves after expiry.
    if timeUp and enemies then
        if enemies.squadsRemaining ~= nil and enemies.squadsRemaining > 0 then
            enemies.squadsRemaining = 0
        end
        if enemies.waveMode then
            enemies.currentWave = enemies.totalWaves or 0
        end
    end

    -- Never end the stage as long as any enemies remain.
    if activeCount > 0 then
        return false
    end

    -- All waves spawned (or legacy squads exhausted) and zero active hostiles remain
    local wavesDone = enemies and (
        (enemies.waveMode and (enemies.currentWave or 0) >= (enemies.totalWaves or 0))
        or (not enemies.waveMode and enemies.squadsRemaining == 0)
    )
    if wavesDone and not timeUp then
        self.cleared = true
        self.clearReason = "ALL HOSTILES CLEARED"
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
    if nextOpts.level == nil then
        if self.isBoss then
            nextOpts.level = ((self.level or Stage.DEFAULT_LEVEL) % 3) + 1
        else
            nextOpts.level = self.level or Stage.DEFAULT_LEVEL
        end
    end
    return Stage.new(self.number + 1, nextOpts)
end

return Stage
