local Ship = require("src.combat.ship")
local Arena = require("src.core.arena")
local Display = require("src.core.display")
local I18n = require("src.core.i18n")
local Fonts = require("src.core.fonts")
local Controls = require("src.core.controls")
local Starfield = require("src.visual.starfield")
local StageBackground = require("src.visual.stage_background")
local BattleScene = require("src.visual.battle_scene")
local Camera = require("src.core.camera")
local Turret = require("src.combat.turret")
local Companions = require("src.combat.companions")
local Enemies = require("src.combat.enemies")
local Gladiator = require("src.combat.gladiator")
local Hud = require("src.ui.hud")
local FeverBar = require("src.ui.fever_bar")
local BossHud = require("src.ui.boss_hud")
local WaveBanner = require("src.ui.wave_banner")
local Menu = require("src.ui.menu")
local TitleScreen = require("src.ui.title_screen")
local TitleDemo = require("src.ui.title_demo")
local Sfx = require("src.audio.sfx")
local Bgm = require("src.audio.bgm")
local AudioSettings = require("src.audio.audio_settings")
local Inventory = require("src.progression.inventory")
local InventoryUI = require("src.ui.inventory_ui")
local ArmoryUI = require("src.ui.armory_ui")
local Stage = require("src.progression.stage")
local StageTransition = require("src.progression.stage_transition")
local Replay = require("src.replay.replay")
local ReplayExport = require("src.replay.replay_export")

local ship, stars, stageBackground, fonts, camera, turret, enemies, hud, feverBar, bossHud, waveBanner, gladiator, titleScreen, titleDemo
local inventory, inventoryUI, currentBuild
local armoryInventory, armoryUI
local stage
local stageClearState, warpShutter, warpGates, warpState
local replay, activeExporter
local stageStartShotsFired, stageStartShotsHit = 0, 0
local stageSettlement = nil
local menus = {}
local inventoryReturnScreen = "playing"
local inventoryStageEndMode = false
local pauseReturnScreen = "playing"
local armoryLoadoutFile = "armory_loadout.txt"
local saveDataFiles = { armoryLoadoutFile }
local lastStats = { fever = false, overdriveExhausted = false, evasion = 0, wrap = 0, damage = 0, feedbackDamage = 0, hullDamage = 0 }
local hitstopTimer = 0
local hullFlashTimer, hullFlashDuration = 0, 0.34
local HULL_HITSTOP_DURATION = 0.085
local HIT_SHAKE_AMP = 5.0
local HIT_SHAKE_DURATION = 0.16
local HULL_SHAKE_AMP = 16.0
local HULL_SHAKE_DURATION = 0.40
local LOW_SHIELD_THRESHOLD = 0.30
local LOW_ARMOR_THRESHOLD = 0.30
local LOW_ARMOR_SHIELD_SUPPRESS_THRESHOLD = 0.10
local LOW_ARMOR_ALERT_INTERVAL = 3.2
local lowWarn = { shield = false, armor = false, cooldown = 0 }
local lowArmorAura = 0
local wrapTriggerCooldown, shockwaveCooldown = 0, 0
local width, height, time = Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT, 0
local currentFontScale = nil
local currentFontId = nil
local screen, selectedButton
local confirmDialog = nil
local draggingSliderIndex = nil
local audioSettingsDirty = false
local lastSliderSfxTime = -1
local focused = true
local gameOverHold = 1.25
local input = { turn = 0, thrust = false, brake = false, boost = false }
local rawKeys = { w = false, a = false, s = false, d = false, space = false }
local testFlags = {}
local launchBossId = nil
local mouseX, mouseY, firingPrimary, firingSecondary = 0, 0, false, false
local defaultErrorHandler = love.errorhandler or love.errhand

function love.errorhandler(message)
    if next(testFlags) == nil then
        if defaultErrorHandler then
            return defaultErrorHandler(message)
        end
        print(debug.traceback("Error: " .. tostring(message), 2))
        return function() return 1 end
    end
    print(debug.traceback("FAIL: " .. tostring(message), 2))
    return function() return 1 end
end

local function commitAudioSettings()
    if not audioSettingsDirty then return end
    audioSettingsDirty = false
    if not AudioSettings.saveSettings() then
        menus.settings.subtitle = I18n.t("settings.error.saveAudio")
    end
end

local function setScreen(nextScreen)
    local prevScreen = screen
    if prevScreen == "settings" and nextScreen ~= "settings" then
        commitAudioSettings()
    end
    draggingSliderIndex = nil
    screen, selectedButton = nextScreen, 1
    confirmDialog = nil
    rawKeys.space, input.boost, firingPrimary, firingSecondary = false, false, false, false
    if ship and ship.stopBoost and screen ~= "warping" and screen ~= "stageClear" then
        ship:stopBoost(false)
    end
    local preserveSfx = (screen == "gameOver" or screen == "stageClear" or screen == "stageSummary"
        or screen == "warpSelect" or screen == "warping" or screen == "playing")
    if not preserveSfx then
        if prevScreen == "gameOver" and screen == "results" then
            Sfx.stop({ except = { ship_destroy = true } })
        else
            Sfx.stop()
        end
    end
    if screen == "playing" and replay then
        Sfx.setListener(function(cue, pitchScale, pitch, meta)
            if screen == "playing" and replay then replay:recordSfxEvent(cue, pitchScale, pitch, meta) end
        end)
    else
        Sfx.setListener(nil)
    end
    local hideMouse = (screen == "playing" or screen == "gameOver"
        or screen == "stageClear" or screen == "warpSelect" or screen == "warping")
    love.mouse.setVisible(not hideMouse)
    if screen == "title" then
        if activeExporter then
            activeExporter:finish(I18n.t("replay.export.cancelled"))
            activeExporter = nil
        end
        replay = nil
        if stageBackground then
            stageBackground:setLevel(StageBackground.DEFAULT_LEVEL, true)
            stageBackground:setTitle(true)
        end
        if titleScreen then
            titleScreen:reset({
                quick = (prevScreen == "settings" or prevScreen == "armory" or prevScreen == "anomaly"),
                keepParallax = (prevScreen == "settings" or prevScreen == "armory" or prevScreen == "anomaly"),
            })
        end
        if titleDemo then
            titleDemo:syncBuild(armoryInventory)
        end
    end
    if screen == "title" or screen == "results" then
        Arena.setScale(1.0)
        ship, camera, turret, enemies, gladiator = nil, nil, nil, nil, nil
        currentBuild, stage = nil, nil
        stageClearState, warpShutter, warpGates, warpState = nil, nil, nil, nil
        stageStartShotsFired, stageStartShotsHit = 0, 0
        stageSettlement = nil
        lastStats.feedbackDamage, lastStats.hullDamage = 0, 0
        hitstopTimer, hullFlashTimer = 0, 0
        lowWarn.shield, lowWarn.armor = false, false
        lowWarn.cooldown, lowArmorAura = 0, 0
        pauseReturnScreen = "playing"
        if feverBar then feverBar:reset() end
        if bossHud then bossHud:reset() end
    end
    Bgm.syncScreen(screen, stage and stage.level or nil, {
        focused = focused,
    })
end

local function syncInventoryBuild(opts)
    if not inventory or not ship or not gladiator then return end
    local extraPen = (ship and ship.overdriveExhausted) and (ship.overdrivePenalty or 0.5) or 0
    currentBuild = inventory:computeBuild(gladiator.feverActive, { extraPenalty = extraPen })
    ship:applyBuild(currentBuild, opts)
    gladiator.scoreMultiplier = 1
    lastStats.fever = gladiator.feverActive
    lastStats.overdriveExhausted = ship.overdriveExhausted == true
end

local function isAnyTestActive()
    return next(testFlags) ~= nil
end

local function saveArmoryLoadout()
    if not armoryInventory or isAnyTestActive() then return end
    local valid = armoryInventory:validateLoadout(false)
    if not valid then return end
    local ok, written, err = pcall(love.filesystem.write, armoryLoadoutFile, armoryInventory:serializeLoadout())
    if not ok then
        io.stderr:write(string.format("[Armory] Failed to write loadout: %s\n", tostring(written)))
    elseif not written then
        io.stderr:write(string.format("[Armory] Failed to write loadout: %s\n", tostring(err or "unknown error")))
    end
end

local function loadArmoryLoadout()
    if not isAnyTestActive() and love.filesystem.getInfo(armoryLoadoutFile) then
        local data = love.filesystem.read(armoryLoadoutFile)
        local loaded = Inventory.deserializeLoadout(data)
        if loaded then
            return loaded
        end
    end
    return Inventory.newStarter()
end

local function bindWaveBannerCallback()
    if enemies then
        enemies.onWaveStart = function(waveNumber, totalWaves)
            if waveBanner and not (stage and stage.isBoss) then
                waveBanner:trigger(waveNumber, totalWaves)
            end
        end
    end
end

local function startRun(opts)
    local requestedBossId = opts and opts.bossId or nil
    stage = requestedBossId and Stage.new(3, { bossId = requestedBossId }) or Stage.new(1)
    Arena.setScale(stage.isBoss and Arena.BOSS_SCALE or 1.0)
    ship = Ship.new(Arena.width, Arena.height)
    if stage.isBoss then
        ship.x, ship.y = Arena.width * 0.5, Arena.height * 0.80
    end
    camera = Camera.new(ship.x, ship.y)
    camera:update(0, ship, width, height, { snapZoom = true })
    turret = Turret.new(ship.angle)
    turret.companions = Companions.new()
    if activeExporter then
        activeExporter:finish(I18n.t("replay.export.cancelled"))
        activeExporter = nil
    end
    replay = Replay.new()
    gladiator = Gladiator.new()
    gladiator.onAward = function(category, points, x, y, fever, basePoints)
        if replay then replay:recordPointEvent(category, points, x, y, fever, basePoints) end
    end
    enemies = Enemies.new(nil, gladiator)
    inventory = armoryInventory and armoryInventory:clone() or Inventory.newStarter()
    inventory:addRig("mock_rig_overclock")
    inventory:addRig("mock_rig_stabilizer")
    inventory:addRig("mock_rig_capacitor")
    Sfx.stop()
    Bgm.stop()
    inventoryUI = InventoryUI.new()
    stageClearState, warpShutter, warpGates, warpState = nil, nil, nil, nil
    stageStartShotsFired, stageStartShotsHit = 0, 0
    stageSettlement = nil
    inventoryReturnScreen = "playing"
    inventoryStageEndMode = false
    pauseReturnScreen = "playing"
    if stageBackground then
        if opts and opts.entryWarp then
            stageBackground:setTitle(true)
        else
            stageBackground:setLevel(stage.level, true)
        end
    end
    if not isAnyTestActive() then
        stage:configureEnemies(enemies)
    end
    bindWaveBannerCallback()
    lastStats.evasion, lastStats.wrap, lastStats.damage = 0, 0, 0
    lastStats.feedbackDamage, lastStats.hullDamage = 0, 0
    hitstopTimer, hullFlashTimer = 0, 0
    lowWarn.shield, lowWarn.armor = false, false
    lowWarn.cooldown, lowArmorAura = 0, 0
    wrapTriggerCooldown, shockwaveCooldown = 0, 0
    syncInventoryBuild({ resetVitals = true })
    if hud then hud:reset() end
    if feverBar then feverBar:reset() end
    if bossHud then bossHud:reset() end
    if waveBanner then waveBanner:reset() end
    input.turn, input.thrust, input.brake, input.boost = 0, false, false, false
    rawKeys.space = false
    time = 0
    if opts and opts.entryWarp then
        warpState = StageTransition.newEntryWarp(stage.number, ship, width, height, nil, opts.entryPose)
        warpState.jumpSfxPlayed = true
        setScreen("warping")
        Sfx.play("warp_jump")
    else
        setScreen("playing")
    end
end

local function beginStageClear()
    if replay then replay:finalizeStage() end
    if ship then
        lastStats.wrap = ship.wrapEvents or 0
        lastStats.damage = ship.damageCount or 0
        lastStats.feedbackDamage = ship.damageCount or 0
        lastStats.hullDamage = ship.hullDamageCount or 0
    end
    hitstopTimer, hullFlashTimer = 0, 0
    lowWarn.cooldown = 0
    if gladiator then
        lastStats.evasion = gladiator.evasionCount or 0
    end
    if enemies then
        enemies.items = {}
        if enemies.bosses then enemies.bosses:clear() end
        if enemies.fire then enemies.fire:beginHarmlessExpiry() end
    end
    if turret then
        turret:beginStageClear()
        if turret.companions then turret.companions:clear() end
    end
    if waveBanner then waveBanner:reset() end
    stageClearState = StageTransition.newStageClear(stage)
    setScreen("stageClear")
    Sfx.play("stage_clear")
end

local function enterWarpSelect(keepExistingGates)
    inventoryStageEndMode = false
    inventoryReturnScreen = "warpSelect"
    Arena.setScale(1.0)
    if bossHud then bossHud:reset() end
    if enemies then
        enemies.items = {}
        if enemies.bosses then enemies.bosses:clear() end
        if enemies.fire then enemies.fire:clear() end
        if enemies.clearEffects then enemies:clearEffects() end
    end
    if not keepExistingGates and turret then
        turret:clearEffects()
    end
    if not keepExistingGates or not warpGates then
        if ship then
            ship.x, ship.y = Arena.width * 0.5, Arena.height * 0.5
            ship.vx, ship.vy, ship.wrapVx, ship.wrapVy = 0, 0, 0, 0
            ship.knockVx, ship.knockVy = 0, 0
            ship.pushVx, ship.pushVy = 0, 0
            ship.invulnTimer, ship.invulnDuration = 0, 0
            if ship.stopBoost then
                ship:stopBoost(false)
            else
                ship.boostRemaining, ship.boostLevel = 0, 0
            end
            ship.boostFailTimer = 0
            ship.boostCooldownTimer = 0
            ship.accelerating, ship.braking = false, false
        end
        warpGates = StageTransition.generateWarpGates(Arena.width, Arena.height)
    end
    syncInventoryBuild()
    setScreen("warpSelect")
end

local function settleCurrentStage(completed, reason)
    if not gladiator then return nil end
    local fired = math.max(0, (turret and turret.shotsFired or 0) - stageStartShotsFired)
    local hit = math.max(0, (turret and turret.shotsHit or 0) - stageStartShotsHit)
    local stageMult = (stage and stage.scoreMultiplier) or 1
    local rewardTitle = stage and stage.featuredReward and StageTransition.getRewardTitle(stage.featuredReward) or ""
    local stageMultLabel = (rewardTitle ~= "") and rewardTitle or I18n.t("summary.stageBonus")
    return gladiator:settleStage({
        stageNumber = stage and stage.number or 1,
        clearReason = reason or (stage and stage.clearReason),
        completed = completed,
        shotsFired = fired,
        shotsHit = hit,
        stageMultiplier = stageMult,
        stageMultiplierLabel = stageMultLabel,
    })
end

local function enterWarpSelectFromStageSummary()
    stageSettlement = nil
    warpShutter = StageTransition.newShutterOpen()
    enterWarpSelect(false)
end

local function buildStageSummaryMenu(report)
    if not report then return end
    local rows = {
        { label = I18n.t("results.combatScore"), value = I18n.t("results.pointsValue", report.combatScore), heading = true },
        { label = I18n.t("results.enemiesDestroyed"), value = I18n.t("results.countPoints", report.destroy.count, report.destroy.score) },
        { label = I18n.t("results.missileDodge"), value = I18n.t("results.countPoints", report.missileDodge.count, report.missileDodge.score) },
        { label = I18n.t("results.aerobatics"), value = I18n.t("results.countPoints", report.aerobatics.count, report.aerobatics.score) },
    }
    if (report.feverBonus or 0) > 0 then
        rows[#rows + 1] = { label = I18n.t("summary.feverBonus"), value = I18n.t("results.pointsDelta", report.feverBonus) }
    end
    rows[#rows + 1] = { label = I18n.t("summary.basePoints"), value = I18n.t("results.pointsValue", report.basePoints), heading = true }
    for _, mod in ipairs(report.modifiers or {}) do
        local valStr
        if mod.id == "accuracy" then
            valStr = mod.noShots and I18n.t("summary.noShotsValue") or string.format("%s (x%.2f)", mod.detail, mod.multiplier)
        else
            valStr = string.format("x%.2f", mod.multiplier)
        end
        rows[#rows + 1] = { label = mod.label, value = valStr }
    end
    if #(report.modifiers or {}) > 1 then
        rows[#rows + 1] = { label = I18n.t("summary.totalMultiplier"), value = string.format("x%.2f", report.totalMultiplier) }
    end
    rows[#rows + 1] = { label = I18n.t("summary.earnedPoints"), value = I18n.t("results.pointsDelta", report.finalPoints), heading = true }
    rows[#rows + 1] = { label = I18n.t("summary.totalPoints"), value = I18n.t("results.pointsValue", report.runSettledTotal) }

    menus.stageSummary = {
        title = I18n.t("summary.title", report.stageNumber or 1),
        subtitle = (report.clearReason == "BOSS DEFEATED") and I18n.t("summary.reason.boss")
            or ((report.clearReason == "ALL HOSTILES CLEARED") and I18n.t("summary.reason.cleared") or I18n.t("summary.reason.default")),
        panelWidth = 468,
        rows = rows,
        buttons = {
            { label = I18n.t("summary.goWarpGate"), action = enterWarpSelectFromStageSummary },
        },
    }
end

local function enterStageSummaryFromStageClear()
    if gladiator then
        gladiator:clearFever()
        gladiator.popups = {}
        gladiator.lastEvent = nil
    end
    if feverBar then feverBar:reset() end
    syncInventoryBuild()
    if enemies then
        if enemies.fire then enemies.fire:clear() end
        if enemies.clearEffects then enemies:clearEffects() end
    end
    hitstopTimer, hullFlashTimer = 0, 0
    lowWarn.shield, lowWarn.armor = false, false
    lowWarn.cooldown, lowArmorAura = 0, 0
    if turret then turret:clearEffects() end
    stageClearState = nil
    stageSettlement = settleCurrentStage(true, stage and stage.clearReason)
    buildStageSummaryMenu(stageSettlement)
    setScreen("stageSummary")
end

local function beginWarpToNextStage(gate)
    warpState = StageTransition.newWarp(gate, (stage and stage.number or 1) + 1, ship, width, height)
    warpGates = nil
    setScreen("warping")
    if (warpState.alignDuration or 0) <= 0 then
        warpState.jumpSfxPlayed = true
        Sfx.play("warp_jump")
    end
end

local function completeEntryWarpAndStartStage()
    warpState = nil
    warpGates = nil
    if stageBackground then
        stageBackground:setLevel(stage and stage.level or StageBackground.DEFAULT_LEVEL, true)
    end
    if ship then
        ship.invulnTimer, ship.invulnDuration = 0, 0
        lastStats.wrap = ship.wrapEvents or 0
        lastStats.damage = ship.damageCount or 0
        lastStats.feedbackDamage = ship.damageCount or 0
        lastStats.hullDamage = ship.hullDamageCount or 0
        lowWarn.shield = (ship.maxShield or 0) > 0 and (ship.shield / ship.maxShield) < LOW_SHIELD_THRESHOLD
        lowWarn.armor = false
    else
        lowWarn.shield, lowWarn.armor = false, false
    end
    hitstopTimer, hullFlashTimer = 0, 0
    lowWarn.cooldown, lowArmorAura = 0, 0
    if turret and ship then
        turret.angle = ship.angle
    end
    if turret and turret.companions then
        turret.companions:clear()
    end
    if gladiator then
        lastStats.evasion = gladiator.evasionCount or 0
    end
    wrapTriggerCooldown, shockwaveCooldown = 0, 0
    if camera and ship then
        camera.pullback = 0
        camera:update(0, ship, width, height)
    end
    syncInventoryBuild()
    if waveBanner then waveBanner:reset() end
    setScreen("playing")
end

local function completeWarpAndStartStage(gate)
    local reward = gate and gate.reward or nil
    stage = stage and stage:nextStage({ featuredReward = reward }) or Stage.new(2, { featuredReward = reward })
    Arena.setScale(stage.isBoss and Arena.BOSS_SCALE or 1.0)
    if stageBackground then
        local changedLevel = (stageBackground.level ~= stage.level)
        stageBackground:setLevel(stage.level, changedLevel)
    end
    StageTransition.applyRewardOnArrival(reward, inventory, ship)
    enemies.items = {}
    if enemies.fire then enemies.fire:clear() end
    if turret then turret:clearEffects() end
    enemies.spawnAccumulator = 0.5
    stage:configureEnemies(enemies)
    if gladiator then
        gladiator:beginStage(stage.number)
    end
    if feverBar then feverBar:reset() end
    if bossHud then bossHud:reset() end
    if waveBanner then waveBanner:reset() end
    bindWaveBannerCallback()
    stageStartShotsFired = turret and turret.shotsFired or 0
    stageStartShotsHit = turret and turret.shotsHit or 0
    stageSettlement = nil
    warpState = nil
    warpGates = nil
    if ship then
        if stage.isBoss then
            ship.x, ship.y = Arena.width * 0.5, Arena.height * 0.80
        end
        ship.invulnTimer, ship.invulnDuration = 0, 0
        lastStats.wrap = ship.wrapEvents or 0
        lastStats.damage = ship.damageCount or 0
        lastStats.feedbackDamage = ship.damageCount or 0
        lastStats.hullDamage = ship.hullDamageCount or 0
        lowWarn.shield = (ship.maxShield or 0) > 0 and (ship.shield / ship.maxShield) < LOW_SHIELD_THRESHOLD
        lowWarn.armor = false
    else
        lowWarn.shield, lowWarn.armor = false, false
    end
    hitstopTimer, hullFlashTimer = 0, 0
    lowWarn.cooldown, lowArmorAura = 0, 0
    if turret and ship then
        turret.angle = ship.angle
    end
    if turret and turret.companions then
        turret.companions:clear()
    end
    if gladiator then
        lastStats.evasion = gladiator.evasionCount or 0
    end
    wrapTriggerCooldown, shockwaveCooldown = 0, 0
    if camera and ship then
        camera.pullback = 0
        if stage.isBoss then
            camera.arenaZoom = 1.0
            camera:update(0, ship, width, height, { keepZoom = true })
        else
            camera:update(0, ship, width, height, { snapZoom = true })
        end
    end
    syncInventoryBuild()
    setScreen("playing")
end

local function closeInventoryScreen()
    syncInventoryBuild()
    if inventoryReturnScreen == "warpSelect" then
        enterWarpSelect(warpGates ~= nil)
        return
    end
    inventoryStageEndMode = false
    setScreen(inventoryReturnScreen or "playing")
end

local function closeReplay()
    if activeExporter then
        activeExporter:finish(I18n.t("replay.export.exportCancelled"))
        activeExporter = nil
        if replay then replay.exporting = false end
    end
    if replay then replay:closePlayback() end
    setScreen("results")
end

local function openReplay()
    local _, _, vpW, vpH = Display.viewportRect()
    if replay and replay:hasHighlight() then
        setScreen("replay")
        replay:openPlayback(vpW, vpH, { focused = focused })
    end
end

local function startReplayExport()
    if activeExporter or not replay or not replay:hasHighlight() then return end
    replay.exportError = nil
    replay.exportStatus = I18n.t("replay.export.preparing")
    local exporter, err = ReplayExport.start(replay.bestClip, fonts)
    if not exporter then
        replay.exportStatus = nil
        replay.exportError = err or I18n.t("replay.export.startFailed")
        return
    end
    activeExporter = exporter
    replay.exporting = true
    replay.exportProgress = 0
    replay.exportStatus = I18n.t("replay.export.encoding")
    replay.playing = false
    Sfx.stop()
    Bgm.stop()
end

local function showResults(reason)
    if replay then replay:finalizeStage() end
    if gladiator and gladiator.stage and not gladiator.stage.settled then
        settleCurrentStage(false, reason)
    end
    local shield = math.floor((ship.shieldDamageTaken or 0) + 0.5)
    local armor = math.floor((ship.armorDamageTaken or 0) + 0.5)
    local rows = {
        {label = I18n.t("results.gladiatorPoints"), value = I18n.t("results.pointsValue", gladiator.settledPoints or 0), heading = true},
        {label = I18n.t("results.combatScore"), value = I18n.t("results.pointsValue", gladiator.combatScore or 0), heading = true},
        {label = I18n.t("results.enemiesDestroyed"), value = I18n.t("results.countPoints", gladiator.destroy.count, gladiator.destroy.score or 0)},
        {label = I18n.t("results.missileDodge"), value = I18n.t("results.countPoints", gladiator.missileDodge.count, gladiator.missileDodge.score or 0)},
        {label = I18n.t("results.aerobatics"), value = I18n.t("results.countPoints", gladiator.aerobatics.count, gladiator.aerobatics.score or 0)},
        {label = I18n.t("results.feverTime"), value = I18n.t("results.seconds", gladiator.feverTotalTime)},
        {label = I18n.t("results.maxFeverTime"), value = I18n.t("results.seconds", gladiator.feverMaxDuration)},
        {label = I18n.t("results.damageTaken"), value = string.format("%d", shield + armor), heading = true},
        {label = I18n.t("results.shieldLost"), value = string.format("%d", shield)},
        {label = I18n.t("results.armorLost"), value = string.format("%d", armor)},
        {label = I18n.t("results.kills"), value = I18n.t("results.unitCount", enemies.kills), heading = true},
    }
    for i, kind in ipairs(Enemies.types) do
        rows[#rows + 1] = {label = kind.name, value = I18n.t("results.unitCount", enemies.killsByKind[i] or 0), vertices = kind.vertices, enemyKind = i}
    end
    local bossKills = (enemies and enemies.bosses and enemies.bosses.kills) or 0
    if bossKills > 0 then
        rows[#rows + 1] = {label = I18n.t("results.bossKills"), value = I18n.t("results.unitCount", bossKills), heading = true}
    end
    local accuracy = turret.shotsFired > 0 and 100 * turret.shotsHit / turret.shotsFired or 0
    rows[#rows + 1] = {label = I18n.t("results.accuracy"), value = string.format("%.1f%%", accuracy), heading = true}
    local resultButtons = {}
    if replay and replay:hasHighlight() then
        resultButtons[#resultButtons + 1] = {label = I18n.t("results.watchHighlight"), action = openReplay}
    end
    resultButtons[#resultButtons + 1] = {label = I18n.t("menu.common.confirm"), action = function() setScreen("title") end}
    menus.results.buttons = resultButtons
    menus.results.subtitle, menus.results.rows = reason, rows
    setScreen("results")
end

local function buildFonts(dpiScale)
    local scale = math.max(1, dpiScale or 1)
    local fontId = Fonts.getFont()
    if currentFontScale == scale and currentFontId == fontId and fonts then return end
    local sameScale = (currentFontScale == scale and fonts ~= nil)
    currentFontScale = scale
    currentFontId = fontId
    local titleFont = Fonts.TITLE_FONT_PATH
    fonts = {
        micro = sameScale and fonts.micro or love.graphics.newFont(9, "normal", scale),
        small = sameScale and fonts.small or love.graphics.newFont(11, "normal", scale),
        body = sameScale and fonts.body or love.graphics.newFont(13, "normal", scale),
        title = sameScale and fonts.title or love.graphics.newFont(30, "normal", scale),
        menuTitle = Fonts.newUIFont(34, scale, fontId),
        menuButton = Fonts.newUIFont(18, scale, fontId),
        menuBody = Fonts.newUIFont(15, scale, fontId),
        menuSmall = Fonts.newUIFont(12, scale, fontId),
        titleHero = sameScale and fonts.titleHero or love.graphics.newFont(titleFont, 72, "normal", scale),
        titleSub = sameScale and fonts.titleSub or love.graphics.newFont(titleFont, 28, "normal", scale),
        titlePrimary = Fonts.newUIFont(23, scale, fontId),
        titleButton = Fonts.newUIFont(19, scale, fontId),
        titleMicro = Fonts.newUIFont(11, scale, fontId),
    }
    if hud and hud.setFontScale then
        hud:setFontScale(scale)
    end
end

local function rebuildFontsIfNeeded()
    buildFonts(Display.fontDpiScale())
end

local function closeSettings()
    confirmDialog = nil
    setScreen(ship and "pause" or "title")
end

local function resetSaveData()
    local removedOk = true
    for _, filename in ipairs(saveDataFiles) do
        if love.filesystem.getInfo(filename) then
            local ok, removed = pcall(love.filesystem.remove, filename)
            if not ok or not removed then
                removedOk = false
            end
        end
    end
    inventory = nil
    armoryInventory = Inventory.newStarter()
    if titleDemo then titleDemo:syncBuild(armoryInventory) end
    if removedOk then
        menus.settings.subtitle = I18n.t("settings.resetDone")
        selectedButton = 1
        for i, btn in ipairs(menus.settings.buttons or {}) do
            if btn.id == "back" then
                selectedButton = i
                break
            end
        end
    else
        menus.settings.subtitle = I18n.t("settings.resetFailed")
        Sfx.play("ui_error")
    end
end

local function openResetSaveConfirm()
    confirmDialog = {
        title = I18n.t("settings.resetConfirm.title"),
        message = I18n.t("settings.resetConfirm.message"),
        warning = I18n.t("settings.resetConfirm.warning"),
        selected = 1,
        buttons = {
            {
                label = I18n.t("menu.common.cancel"),
                action = function()
                    confirmDialog = nil
                end,
            },
            {
                label = I18n.t("settings.resetConfirm.confirm"),
                danger = true,
                action = function()
                    confirmDialog = nil
                    resetSaveData()
                end,
            },
        },
    }
end

local function displayModeValue()
    local label = Display.getModeLabel(Display.mode)
    return "< " .. label .. " >"
end

local function resolutionValue()
    if Display.mode == "borderless" then
        local rw, rh = Display.displayResolution()
        return I18n.t("settings.resolutionAuto", Display.formatResolution(rw, rh))
    end
    return "< " .. Display.formatResolution(Display.selectedWidth, Display.selectedHeight) .. " >"
end

local function languageValue()
    return "< " .. I18n.getLanguageLabel() .. " >"
end

local function fontValue()
    return "< " .. Fonts.getFontLabel() .. " >"
end

local function applyDisplayChange(mode, resW, resH)
    local ok, err = Display.applyMode(mode, resW, resH)
    if not ok then
        menus.settings.subtitle = err or I18n.t("settings.error.displayMode")
        return
    end
    love.resize(love.graphics.getDimensions())
    menus.settings.subtitle = nil
    if not Display.saveSettings() then
        menus.settings.subtitle = I18n.t("settings.error.saveDisplay")
    end
end

local function changeDisplayMode(dir)
    local nextMode = Display.nextMode(dir)
    applyDisplayChange(nextMode, Display.selectedWidth, Display.selectedHeight)
end

local function changeResolution(dir)
    if Display.mode == "borderless" then
        menus.settings.subtitle = I18n.t("settings.error.borderlessRes")
        return
    end
    local nextRes = Display.nextResolution(dir)
    applyDisplayChange(Display.mode, nextRes.w, nextRes.h)
end

local function changeLanguage(dir)
    local nextLang = I18n.nextLanguage(dir)
    I18n.setLanguage(nextLang)
    menus.settings.subtitle = nil
    if not I18n.saveSettings() then
        menus.settings.subtitle = I18n.t("settings.error.saveLanguage")
    end
end

local function changeFont(dir)
    local nextFont = Fonts.nextFont(dir)
    Fonts.setFont(nextFont)
    rebuildFontsIfNeeded()
    menus.settings.subtitle = nil
    if not Fonts.saveSettings() then
        menus.settings.subtitle = I18n.t("settings.error.saveFont")
    end
end

local function playSliderFeedback(force)
    local nowTime = (love and love.timer and love.timer.getTime) and love.timer.getTime() or os.clock()
    if force or lastSliderSfxTime < 0 or (nowTime - lastSliderSfxTime) >= 0.07 then
        lastSliderSfxTime = nowTime
        Sfx.play("ui_click")
    end
end

local function applyVolumeStep(channel, dir)
    local changed = AudioSettings.stepVolume(channel, dir)
    menus.settings.subtitle = nil
    if changed then
        if not AudioSettings.saveSettings() then
            menus.settings.subtitle = I18n.t("settings.error.saveAudio")
        end
        playSliderFeedback(true)
    end
end

local function applyVolumeRatio(channel, ratio)
    local changed = AudioSettings.setVolume(channel, ratio)
    menus.settings.subtitle = nil
    if changed then
        audioSettingsDirty = true
        playSliderFeedback(false)
    end
end

local function buildSettingsButtons(fromTitle)
    local buttons = {
        {
            label = function() return I18n.t("settings.displayMode") end,
            value = displayModeValue,
            action = function() changeDisplayMode(1) end,
            onLeft = function() changeDisplayMode(-1) end,
            onRight = function() changeDisplayMode(1) end,
        },
        {
            label = function() return I18n.t("settings.resolution") end,
            value = resolutionValue,
            action = function() changeResolution(1) end,
            onLeft = function() changeResolution(-1) end,
            onRight = function() changeResolution(1) end,
        },
        {
            label = function() return I18n.t("settings.language") end,
            value = languageValue,
            action = function() changeLanguage(1) end,
            onLeft = function() changeLanguage(-1) end,
            onRight = function() changeLanguage(1) end,
        },
        {
            label = function() return I18n.t("settings.font") end,
            value = fontValue,
            action = function() changeFont(1) end,
            onLeft = function() changeFont(-1) end,
            onRight = function() changeFont(1) end,
        },
        {
            id = "masterVolume",
            slider = true,
            dividerBefore = true,
            label = function() return I18n.t("settings.masterVolume") end,
            value = function() return AudioSettings.formatPercent(AudioSettings.master) end,
            sliderValue = function() return AudioSettings.master end,
            onSliderChange = function(ratio) applyVolumeRatio("master", ratio) end,
            onLeft = function() applyVolumeStep("master", -1) end,
            onRight = function() applyVolumeStep("master", 1) end,
            action = function() end,
        },
        {
            id = "bgmVolume",
            slider = true,
            label = function() return I18n.t("settings.bgmVolume") end,
            value = function() return AudioSettings.formatPercent(AudioSettings.bgm) end,
            sliderValue = function() return AudioSettings.bgm end,
            dimmed = function() return AudioSettings.master <= 0 end,
            onSliderChange = function(ratio) applyVolumeRatio("bgm", ratio) end,
            onLeft = function() applyVolumeStep("bgm", -1) end,
            onRight = function() applyVolumeStep("bgm", 1) end,
            action = function() end,
        },
        {
            id = "sfxVolume",
            slider = true,
            label = function() return I18n.t("settings.sfxVolume") end,
            value = function() return AudioSettings.formatPercent(AudioSettings.sfx) end,
            sliderValue = function() return AudioSettings.sfx end,
            dimmed = function() return AudioSettings.master <= 0 end,
            onSliderChange = function(ratio) applyVolumeRatio("sfx", ratio) end,
            onLeft = function() applyVolumeStep("sfx", -1) end,
            onRight = function() applyVolumeStep("sfx", 1) end,
            action = function() end,
        },
        {
            id = "back",
            label = function() return I18n.t("menu.common.back") end,
            compact = true,
            align = "right",
            dividerBefore = true,
            action = closeSettings,
        },
    }
    if fromTitle then
        buttons[#buttons + 1] = {
            label = function() return I18n.t("settings.resetSave") end,
            small = true,
            align = "left",
            sameRow = true,
            danger = true,
            action = openResetSaveConfirm,
        }
    end
    return buttons
end

local function openSettings()
    confirmDialog = nil
    menus.settings.subtitle = nil
    menus.settings.buttons = buildSettingsButtons(ship == nil)
    setScreen("settings")
end

local function openArmory()
    confirmDialog = nil
    if not armoryUI then
        armoryUI = ArmoryUI.new()
    end
    if not armoryInventory then
        armoryInventory = Inventory.newStarter()
    end
    armoryInventory = armoryUI:open(armoryInventory)
    setScreen("armory")
end

local function closeArmory(nextInv, saveChanges)
    if nextInv then
        armoryInventory = nextInv
    end
    if saveChanges then
        saveArmoryLoadout()
    end
    setScreen("title")
end

local function openAnomaly()
    confirmDialog = nil
    setScreen("anomaly")
end

local function closeAnomaly()
    confirmDialog = nil
    setScreen("title")
end

menus.title = {title = "SPACE GLADIATOR", buttons = {
    {label = function() return I18n.t("menu.title.launch") end, sublabel = "LAUNCH", primary = true, action = function()
        local entryPose = titleDemo and titleDemo:getShipPose() or nil
        if titleScreen then titleScreen:beginLaunch(menus.title, selectedButton) end
        startRun({ entryWarp = true, entryPose = entryPose })
    end},
    {label = function() return I18n.t("menu.title.armory") end, sublabel = "ARMORY", action = openArmory},
    {label = function() return I18n.t("menu.title.anomaly") end, sublabel = "ANOMALY", action = openAnomaly},
    {label = function() return I18n.t("menu.title.settings") end, sublabel = "SETTINGS", action = openSettings},
    {label = function() return I18n.t("menu.title.exit") end, sublabel = "EXIT", action = function() love.event.quit() end},
}}
menus.pause = {title = function() return I18n.t("menu.pause.title") end, buttons = {
    {label = function() return I18n.t("menu.pause.resume") end, action = function() setScreen(pauseReturnScreen or "playing") end},
    {label = function() return I18n.t("menu.pause.settings") end, action = openSettings},
    {label = function() return I18n.t("menu.pause.abandon") end, action = function() showResults(I18n.t("results.abandoned")) end},
    {label = function() return I18n.t("menu.pause.quitToTitle") end, action = function() setScreen("title") end},
}}
menus.settings = {title = function() return I18n.t("settings.title") end, panelWidth = 520, buttons = buildSettingsButtons(true)}
menus.anomaly = {title = function() return I18n.t("menu.anomaly.title") end, subtitle = function() return I18n.t("menu.anomaly.subtitle") end, buttons = {
    {label = function() return I18n.t("menu.common.back") end, action = closeAnomaly},
}}
menus.results = {title = function() return I18n.t("results.title") end, buttons = {
    {label = function() return I18n.t("menu.common.confirm") end, action = function() setScreen("title") end},
}}
local gameOverMenu = {title = "GAME OVER", subtitle = function() return I18n.t("gameOver.subtitle") end}
local unfocusedMenu = {title = function() return I18n.t("unfocused.title") end, subtitle = function() return I18n.t("unfocused.subtitle") end}

local function runTestModule(moduleName, ...)
    local ok, mod = pcall(require, moduleName)
    if not ok then
        io.stderr:write(string.format("[TestRunner] Failed to load %s: %s\n", moduleName, tostring(mod)))
        love.event.quit(1)
        return true
    end
    mod(...)
    love.event.quit(0)
    return true
end

local function dispatchRequestedTests()
    if testFlags.inventory then
        return runTestModule("tests.inventory", Inventory, Ship, Turret, Gladiator)
    end
    if testFlags.modules then
        return runTestModule("tests.modules", Inventory, Ship, Turret, Enemies, Companions)
    end
    if testFlags.flow then
        return runTestModule("tests.flow", function()
            return screen, ship, enemies, turret, gladiator, beginStageClear, inventory, warpGates, syncInventoryBuild, lowArmorAura
        end)
    end
    if testFlags.bosses then
        return runTestModule("tests.bosses", fonts)
    end
    if testFlags.waves then
        return runTestModule("tests.waves")
    end
    if testFlags.replay then
        return runTestModule("tests.replay", Replay, ReplayExport)
    end
    if testFlags.hudWeapons then
        return runTestModule("tests.hud_weapons", Inventory, Ship, Turret, Enemies, Companions, Hud, fonts)
    end
    return false
end

function love.load(args)
    for _, arg in ipairs(args or {}) do
        if arg == "--test-inventory" then testFlags.inventory = true end
        if arg == "--test-modules" then testFlags.modules = true end
        if arg == "--test-flow" then testFlags.flow = true end
        if arg == "--test-bosses" then testFlags.bosses = true end
        if arg == "--test-waves" then testFlags.waves = true end
        if arg == "--test-replay" then testFlags.replay = true end
        if arg == "--test-hud-weapons" then testFlags.hudWeapons = true end
        local bossArg = type(arg) == "string" and arg:match("^%-%-boss=(.+)$")
        if bossArg then launchBossId = bossArg end
    end
    love.graphics.setBackgroundColor(0, 0, 0)
    love.graphics.setLineStyle("smooth")
    if love.keyboard and love.keyboard.setKeyRepeat then
        love.keyboard.setKeyRepeat(true)
    end
    local anyTest = isAnyTestActive()
    if not anyTest then
        I18n.setLanguage(I18n.loadSettings())
        Fonts.setFont(Fonts.loadSettings())
        AudioSettings.setAll(AudioSettings.loadSettings())
        local saved = Display.loadSettings()
        Display.applyMode(saved.mode, saved.width, saved.height)
    else
        I18n.setLanguage(I18n.DEFAULT_LANGUAGE)
        Fonts.setFont(Fonts.DEFAULT_FONT)
        AudioSettings.resetDefaults()
    end
    Display.syncFromWindow()
    if not anyTest and love.window and love.window.hasFocus then
        focused = love.window.hasFocus()
    end
    width, height = Display.VIRTUAL_WIDTH, Display.VIRTUAL_HEIGHT
    Arena.resize()
    hud = Hud.new(Display.fontDpiScale())
    feverBar = FeverBar.new()
    bossHud = BossHud.new()
    waveBanner = WaveBanner.new()
    titleScreen = TitleScreen.new()
    armoryUI = ArmoryUI.new()
    armoryInventory = loadArmoryLoadout()
    titleDemo = TitleDemo.new(armoryInventory)
    buildFonts(Display.fontDpiScale())
    local _, _, vpW, vpH = Display.viewportRect()
    stars = Starfield.new(vpW, vpH)
    stageBackground = StageBackground.new(vpW, vpH)
    if not anyTest or testFlags.replay then
        Sfx.load()
        Bgm.load()
        AudioSettings.apply()
    end
    setScreen("title")
    if dispatchRequestedTests() then
        return
    end
    if launchBossId and not anyTest then
        startRun({ bossId = launchBossId })
        return
    end
end

local function processPlayerDamageFeedback()
    if not ship or not camera then return end
    if (ship.hullDamageCount or 0) > lastStats.hullDamage then
        lastStats.hullDamage = ship.hullDamageCount
        lastStats.feedbackDamage = ship.damageCount or lastStats.feedbackDamage
        camera:addShake(HULL_SHAKE_AMP, HULL_SHAKE_DURATION)
        hullFlashTimer = hullFlashDuration
        hitstopTimer = HULL_HITSTOP_DURATION
        camera:update(0, ship, width, height, { freezeDecay = true })
    elseif (ship.damageCount or 0) > lastStats.feedbackDamage then
        lastStats.feedbackDamage = ship.damageCount
        camera:addShake(HIT_SHAKE_AMP, HIT_SHAKE_DURATION)
    end
end

local function updateLowStatusWarnings(dt)
    if not ship or ship:isDestroyed() then
        lowWarn.shield, lowWarn.armor = false, false
        lowWarn.cooldown = 0
        return
    end
    local hasShieldCap = (ship.maxShield or 0) > 0
    local shieldRatio = hasShieldCap and ((ship.shield or 0) / ship.maxShield) or 0
    local shieldLow = hasShieldCap and shieldRatio < LOW_SHIELD_THRESHOLD
    local armorLow = (ship.maxArmor or 0) > 0 and ((ship.armor or 0) / ship.maxArmor) < LOW_ARMOR_THRESHOLD
    local shieldSuppressed = hasShieldCap and shieldRatio >= LOW_ARMOR_SHIELD_SUPPRESS_THRESHOLD
    local shieldDepleted = (not hasShieldCap) or (ship.shield or 0) <= 0
    local armorWarnActive = false
    if armorLow then
        if lowWarn.armor then
            armorWarnActive = not shieldSuppressed
        else
            armorWarnActive = shieldDepleted
        end
    end
    local armorJustTriggered = armorWarnActive and not lowWarn.armor

    if armorWarnActive then
        if not lowWarn.armor then
            lowWarn.armor = true
            Sfx.play("low_armor")
            lowWarn.cooldown = LOW_ARMOR_ALERT_INTERVAL
        else
            lowWarn.cooldown = lowWarn.cooldown - dt
            if lowWarn.cooldown <= 0 then
                Sfx.play("low_armor")
                lowWarn.cooldown = LOW_ARMOR_ALERT_INTERVAL
            end
        end
    else
        lowWarn.armor = false
        lowWarn.cooldown = 0
    end

    if shieldLow then
        if not lowWarn.shield then
            lowWarn.shield = true
            if not armorJustTriggered then
                Sfx.play("low_shield")
            end
        end
    else
        lowWarn.shield = false
    end

    local targetAura = armorWarnActive and 1 or 0
    local auraRate = armorWarnActive and 5.0 or 3.5
    lowArmorAura = lowArmorAura + (targetAura - lowArmorAura) * math.min(1, dt * auraRate)
    if not armorWarnActive and lowArmorAura < 0.005 then lowArmorAura = 0 end
end

local function updateHudProximity(dt)
    if not hud then return end
    hud:update(dt, {
        ship = ship,
        enemies = enemies,
        turret = turret,
        build = currentBuild,
        companions = turret and turret.companions or nil,
        warpGates = screen == "warpSelect" and warpGates or nil,
        camera = camera,
        arenaWidth = Arena.width,
        arenaHeight = Arena.height,
    }, width, height)
end

local function updateBuildTriggers(dt, worldX, worldY)
    if not currentBuild then return end
    wrapTriggerCooldown = math.max(0, wrapTriggerCooldown - dt)
    shockwaveCooldown = math.max(0, shockwaveCooldown - dt)
end

local function updateReplayScreen(dt)
    if activeExporter then
        local finished = activeExporter:step()
        replay.exportProgress = activeExporter:progress()
        if finished then
            replay.exporting = false
            if activeExporter.error then
                replay.exportStatus = nil
                replay.exportError = activeExporter.error
            else
                replay.exportError = nil
                replay.lastExportPath = activeExporter.mp4Path
                replay.exportStatus = I18n.t("replay.export.saved", activeExporter.mp4Path or ("SpaceGladiator/" .. activeExporter.filename))
            end
            activeExporter = nil
        end
    else
        local _, _, vpW, vpH = Display.viewportRect()
        replay:updatePlayback(dt, vpW, vpH)
    end
end

local function updateStageClearScreen(dt, bgScale, bgW, bgH)
    if lowArmorAura > 0 then
        lowArmorAura = lowArmorAura * math.max(0, 1 - math.min(1, dt * 3.5))
        if lowArmorAura < 0.005 then lowArmorAura = 0 end
    end
    ship:update(dt, { turn = 0, thrust = false, brake = true, boost = false }, { disableWrapDetection = true })
    if enemies then
        if enemies.fire then enemies.fire:updateHarmless(dt) end
        if enemies.updateEffects then enemies:updateEffects(dt) end
    end
    camera:update(dt, ship, width, height)
    if turret then
        turret:updateEffects(dt, camera, width, height)
    end
    if gladiator then
        gladiator:updateVisuals(dt)
    end
    updateHudProximity(dt)
    if feverBar then feverBar:update(dt, gladiator) end
    local vx, vy = ship:worldVelocity()
    if stageBackground then stageBackground:update(dt, vx * bgScale, vy * bgScale, bgW, bgH) end
    stars:update(dt, (90 + vx * 1.8) * bgScale, (-210 + vy * 1.8) * bgScale, 0, bgW, bgH, 0)
    if StageTransition.updateStageClear(stageClearState, dt) then
        enterStageSummaryFromStageClear()
    end
end

function love.update(dt)
    local isFrontendScreen = (screen == "title" or screen == "armory" or screen == "anomaly" or screen == "settings" or screen == "results")
    if not focused and not isFrontendScreen then return end
    dt = math.min(dt, 1 / 20)
    if dt <= 0 then return end
    if screen == "replay" and replay then
        updateReplayScreen(dt)
        return
    end
    if Sfx.update then Sfx.update(dt) end
    local _, _, bgW, bgH = Display.viewportRect()
    local bgScale = Display.scale or 1
    if not ship then
        if stageBackground then stageBackground:update(dt, 0, 0, bgW, bgH) end
        stars:update(dt, 12 * bgScale, -18 * bgScale, 0, bgW, bgH, 0)
        if screen == "title" then
            if titleDemo then titleDemo:update(dt, width, height) end
            if titleScreen then titleScreen:update(dt, menus.title, selectedButton) end
        elseif screen == "armory" and armoryUI then
            armoryUI:update(dt)
        end
        return
    end
    if screen == "pause" or screen == "settings" or screen == "inventory" or screen == "stageSummary" then return end
    time = time + dt
    if screen == "stageClear" then
        updateStageClearScreen(dt, bgScale, bgW, bgH)
        return
    end
    if screen == "warping" then
        local finished = StageTransition.updateWarp(warpState, dt, ship, stars, camera, width, height, turret)
        if titleScreen and titleScreen:isLaunching() then
            titleScreen:update(dt, menus.title, selectedButton)
        end
        if stageBackground and warpState then
            local warpDrift = 140 * (warpState.speedFactor or 0)
            stageBackground:update(dt, warpState.dirX * warpDrift * bgScale, warpState.dirY * warpDrift * bgScale, bgW, bgH)
        end
        if finished then
            if warpState and warpState.mode == "entry" then
                completeEntryWarpAndStartStage()
            else
                completeWarpAndStartStage(warpState.gate)
            end
        end
        return
    end
    if screen == "gameOver" then
        if hitstopTimer > 0 then
            hitstopTimer = math.max(0, hitstopTimer - dt)
            if camera and ship then
                camera:update(dt, ship, width, height, { freezeDecay = true })
            end
            return
        end
        hullFlashTimer = math.max(0, hullFlashTimer - dt)
        if lowArmorAura > 0 then
            lowArmorAura = lowArmorAura * math.max(0, 1 - math.min(1, dt * 3.5))
            if lowArmorAura < 0.005 then lowArmorAura = 0 end
        end
        ship:update(dt, input)
        if camera then camera:update(dt, ship, width, height) end
        if enemies and enemies.updateEffects then enemies:updateEffects(dt) end
        gladiator:update(dt, ship)
        updateHudProximity(dt)
        if feverBar then feverBar:update(dt, gladiator) end
        if ship.destructionAge >= Ship.destructionDuration + gameOverHold then
            showResults(I18n.t("results.destroyed"))
        end
        return
    end
    rawKeys.w = love.keyboard.isDown("w")
    rawKeys.a = love.keyboard.isDown("a")
    rawKeys.s = love.keyboard.isDown("s")
    rawKeys.d = love.keyboard.isDown("d")
    if not love.keyboard.isDown("space") then
        rawKeys.space = false
    end
    input.turn, input.thrust, input.brake = Controls.resolveFlightInput(ship, dt, rawKeys)
    input.boost = rawKeys.space
    mouseX, mouseY = Display.getMousePosition()

    if screen == "warpSelect" then
        if warpShutter and StageTransition.updateShutterOpen(warpShutter, dt) then
            warpShutter = nil
        end
        StageTransition.updateWarpGates(warpGates, dt)
        local preGate = StageTransition.checkGateTrigger(warpGates, ship)
        if preGate then
            beginWarpToNextStage(preGate)
            return
        end
        ship:update(dt, input, { disableWrapDetection = true })
        local postGate = StageTransition.checkGateTrigger(warpGates, ship)
        if postGate then
            beginWarpToNextStage(postGate)
            return
        end
        camera:update(dt, ship, width, height)
        BattleScene.updateEnvironment(dt, {
            ship = ship,
            stageBackground = stageBackground,
            stars = stars,
        }, bgW, bgH, { scale = bgScale })
        local worldX, worldY = camera:screenToWorld(mouseX, mouseY, width, height)
        turret:update(dt, ship, worldX, worldY, { primary = firingPrimary, secondary = firingSecondary },
            enemies, camera, width, height, currentBuild)
        updateHudProximity(dt)
        return
    end

    if hitstopTimer > 0 then
        hitstopTimer = math.max(0, hitstopTimer - dt)
        if camera and ship then
            camera:update(dt, ship, width, height, { freezeDecay = true })
        end
        return
    end
    hullFlashTimer = math.max(0, hullFlashTimer - dt)

    ship:update(dt, input)
    if ship.updateBoostFlame then
        ship:updateBoostFlame(dt, enemies, camera, width, height)
    end
    camera:update(dt, ship, width, height)
    BattleScene.updateEnvironment(dt, {
        ship = ship,
        stageBackground = stageBackground,
        stars = stars,
    }, bgW, bgH, { scale = bgScale })
    local activeCompanions = turret and turret.companions or nil
    enemies:update(dt, ship, turret.angle, camera, width, height, activeCompanions)
    processPlayerDamageFeedback()
    if ship:isDestroyed() then
        if turret and turret.stopActiveBeams then turret:stopActiveBeams() end
        setScreen("gameOver")
        return
    end
    updateLowStatusWarnings(dt)
    local worldX, worldY = camera:screenToWorld(mouseX, mouseY, width, height)
    if currentBuild and (gladiator.feverActive ~= lastStats.fever or (ship.overdriveExhausted == true) ~= (lastStats.overdriveExhausted == true)) then
        syncInventoryBuild({ overdriveSync = true })
    end
    turret:update(dt, ship, worldX, worldY, { primary = firingPrimary, secondary = firingSecondary },
        enemies, camera, width, height, currentBuild, activeCompanions)
    if activeCompanions then
        activeCompanions:update(dt, ship, turret, enemies, camera, width, height, currentBuild)
    end
    gladiator:update(dt, ship)
    updateHudProximity(dt)
    if feverBar then feverBar:update(dt, gladiator) end
    if bossHud then bossHud:update(dt, enemies and enemies.bosses, ship, camera, width, height) end
    if waveBanner then waveBanner:update(dt) end
    if replay then
        replay:recordFrame(dt, ship, camera, turret, enemies, gladiator, stage, {
            companions = activeCompanions,
            stageBackground = stageBackground,
            lowArmorAura = lowArmorAura,
            hullFlashTimer = hullFlashTimer,
            hullFlashDuration = hullFlashDuration,
            bgmLevel = Bgm.getCurrentLevel(),
            bgmPosition = Bgm.getPosition(),
        })
    end

    -- Check stage completion (timer or all squads cleared)
    if stage and not isAnyTestActive() then
        if stage:update(dt, enemies) then
            beginStageClear()
            return
        end
    end

    updateBuildTriggers(dt, worldX, worldY)
end

local function drawHud()
    if feverBar and gladiator and screen ~= "warpSelect" then
        feverBar:draw(gladiator, width, height)
    end
    if screen == "playing" and bossHud and enemies and enemies.bosses then
        bossHud:draw(enemies.bosses, fonts, width, height, time)
    end
    if screen == "playing" and waveBanner then
        waveBanner:draw(width, height)
    end
    hud:draw(ship, width, height, time, {
        turret = turret,
        build = currentBuild,
        companions = turret and turret.companions or nil,
    })
end

local function drawFlight()
    local sceneState = {
        ship = ship,
        camera = camera,
        turret = turret,
        companions = turret and turret.companions or nil,
        enemies = enemies,
        gladiator = gladiator,
        lowArmorAura = lowArmorAura,
        hullFlashTimer = hullFlashTimer,
        hullFlashDuration = hullFlashDuration,
    }
    BattleScene.drawWorld(sceneState, width, height, time)
    if screen == "warpSelect" and warpGates then
        StageTransition.drawWarpGates(warpGates, ship, time, fonts, width, height)
    end
    BattleScene.drawScreenEffects(sceneState, width, height, time, fonts)
    drawHud()
    if screen == "warpSelect" then
        local g = love.graphics
        local bw, bh = math.min(540, width - 80), 32
        local bx, by = math.floor((width - bw) * 0.5), 110
        g.setColor(0.024, 0.056, 0.094, 0.88)
        g.rectangle("fill", bx, by, bw, bh, 6, 6)
        g.setColor(0.45, 0.92, 0.84, 0.72)
        g.setLineWidth(1.2)
        g.rectangle("line", bx, by, bw, bh, 6, 6)
        g.setFont(fonts.menuBody)
        g.setColor(0.86, 0.98, 0.95, 1)
        g.printf(I18n.t("warp.selectPrompt"), bx + 10, by + 7, bw - 20, "center")
        if stage and Stage.isBossStageNumber((stage.number or 1) + 1) then
            local wbW, wbH = 380, 24
            local wbX, wbY = math.floor((width - wbW) * 0.5), by + bh + 6
            g.setColor(0.14, 0.03, 0.04, 0.90)
            g.rectangle("fill", wbX, wbY, wbW, wbH, 5, 5)
            g.setColor(1.0, 0.42, 0.28, 0.85)
            g.setLineWidth(1.2)
            g.rectangle("line", wbX, wbY, wbW, wbH, 5, 5)
            g.setFont(fonts.menuSmall or fonts.menuBody)
            g.setColor(1.0, 0.78, 0.44, 1)
            g.printf(I18n.t("warp.bossWarning"), wbX + 8, wbY + 5, wbW - 16, "center")
        end
    end
    if (screen == "playing" or screen == "warpSelect") and focused then
        local g = love.graphics
        local x, y = Display.getMousePosition()
        g.setLineWidth(1)
        if firingPrimary or firingSecondary then g.setColor(1, 0.72, 0.36, 0.8)
        else g.setColor(0.48, 0.88, 0.94, 0.7) end
        g.circle("line", x, y, 7)
        g.line(x - 12, y, x - 9, y)
        g.line(x + 9, y, x + 12, y)
        g.line(x, y - 12, x, y - 9)
        g.line(x, y + 9, x, y + 12)
    end
end

function love.draw()
    local gw, gh = love.graphics.getDimensions()
    if gw > 0 and gh > 0 and (gw ~= Display.windowWidth or gh ~= Display.windowHeight) then
        love.resize(gw, gh)
    end
    local vpX, vpY, bgW, bgH = Display.viewportRect()
    Display.applyViewportScissor()
    if screen == "replay" and replay then
        replay:drawPlayback(width, height, fonts)
        Display.drawLetterboxFrame()
        love.graphics.setScissor()
        return
    end
    if screen == "warping" and warpState then
        if stageBackground then
            local p = StageTransition.warpProgress(warpState)
            local isEntry = (warpState.mode == "entry")
            local bgBlend = isEntry
                and math.max(0, math.min(1, (p - 0.05) / 0.90))
                or math.max(0, math.min(1, (p - 0.30) / 0.40))
            local warpSpeed = warpState.speedFactor or 0
            local pullback = math.max(camera and camera.pullback or 0, warpSpeed)
            local titleVisible = stageBackground.titleActive and (not isEntry or p < 0.37)
            local tpx, tpy = 0, 0
            if titleVisible and titleScreen then
                tpx, tpy = titleScreen:getBackgroundParallax()
                local s = Display.scale or 1
                tpx, tpy = tpx * s, tpy * s
            end
            local planetMask = titleVisible and stageBackground:titlePlanetMask(bgW, bgH, tpx, tpy) or nil
            stageBackground:draw(bgW, bgH, {
                originX = vpX,
                originY = vpY,
                nextLevel = stage and stage.level or StageBackground.DEFAULT_LEVEL,
                blend = bgBlend,
                fadeThroughBlack = isEntry,
                pullback = pullback,
                shake = warpSpeed * warpSpeed,
                titleParallaxX = tpx,
                titleParallaxY = tpy,
            })
            stars:draw({ transparent = true, originX = vpX, originY = vpY, excludeZone = planetMask })
        else
            stars:draw({ originX = vpX, originY = vpY })
        end
        love.graphics.push("all")
        Display.applyTransform()
        StageTransition.drawWarp(warpState, ship, camera, width, height, time, fonts, turret)
        if warpState.mode == "entry" and titleScreen and titleScreen:isLaunching() then
            titleScreen:drawLaunchOverlay(fonts, width, height)
        end
        love.graphics.pop()
        Display.drawLetterboxFrame()
        love.graphics.setScissor()
        return
    end
    local tpx, tpy = 0, 0
    if stageBackground and stageBackground.titleActive then
        if screen == "armory" and armoryUI then
            tpx, tpy = armoryUI:getBackgroundParallax()
        elseif titleScreen then
            tpx, tpy = titleScreen:getBackgroundParallax()
        end
        local s = Display.scale or 1
        tpx, tpy = tpx * s, tpy * s
    end
    local planetMask = (stageBackground and stageBackground.titleActive)
        and stageBackground:titlePlanetMask(bgW, bgH, tpx, tpy) or nil
    local armoryBackdropCaptured = false
    if screen == "armory" and armoryUI and armoryUI.beginBackdropCapture then
        armoryBackdropCaptured = armoryUI:beginBackdropCapture(bgW, bgH)
    end
    if armoryBackdropCaptured then
        BattleScene.drawBackground({
            stageBackground = stageBackground,
            stars = stars,
            camera = camera,
        }, { x = 0, y = 0, w = bgW, h = bgH }, {
            titleParallaxX = tpx,
            titleParallaxY = tpy,
            excludeZone = planetMask,
        })
        armoryUI:endBackdropCapture()
    else
        BattleScene.drawBackground({
            stageBackground = stageBackground,
            stars = stars,
            camera = camera,
        }, { x = vpX, y = vpY, w = bgW, h = bgH }, {
            titleParallaxX = tpx,
            titleParallaxY = tpy,
            excludeZone = planetMask,
        })
    end
    love.graphics.push("all")
    Display.applyTransform()
    if ship then drawFlight() end
    local menu = menus[screen]
    if screen == "gameOver" and ship.destructionAge >= Ship.destructionDuration then
        menu = gameOverMenu
    elseif (screen == "playing" or screen == "warpSelect") and not focused then
        menu = unfocusedMenu
    end
    if screen == "stageClear" and stageClearState then
        StageTransition.drawStageClearOverlay(stageClearState, width, height, fonts)
    elseif screen == "stageSummary" and menu then
        StageTransition.drawClosedShutters(width, height)
        Menu.draw(menu, fonts, selectedButton, width, height, true)
    elseif screen == "warpSelect" and warpShutter then
        StageTransition.drawShutterOpen(warpShutter, width, height)
    elseif screen == "inventory" and inventory and inventoryUI then
        inventoryUI:draw(inventory, fonts, width, height, gladiator and gladiator.feverActive, {
            stageEndMode = inventoryStageEndMode,
            returnTarget = inventoryReturnScreen,
        })
    elseif screen == "armory" and armoryUI then
        armoryInventory = armoryUI:draw(armoryInventory, fonts, width, height)
    elseif screen == "title" and titleScreen then
        if titleDemo then
            titleDemo:draw(titleDemo.time, width, height)
        end
        titleScreen:draw(menu, fonts, selectedButton, width, height)
    elseif menu then
        Menu.draw(menu, fonts, selectedButton, width, height, ship ~= nil)
        if confirmDialog then
            Menu.drawConfirm(confirmDialog, fonts, confirmDialog.selected, width, height)
        end
    end
    love.graphics.pop()
    Display.drawLetterboxFrame()
    love.graphics.setScissor()
end

function love.keypressed(key, _, isRepeat)
    if isRepeat then
        local activeMenu = menus[screen]
        local activeBtn = activeMenu and activeMenu.buttons and activeMenu.buttons[selectedButton]
        local allowRepeat = (screen == "settings" and not confirmDialog and activeBtn and activeBtn.slider == true and (key == "left" or key == "right"))
        if not allowRepeat then return end
    end
    if not focused and love.window and love.window.hasFocus and love.window.hasFocus() then
        focused = true
    end
    if confirmDialog then
        local count = #(confirmDialog.buttons or {})
        if key == "escape" then
            confirmDialog = nil
            Sfx.play("ui_click")
        elseif (key == "left" or key == "up" or key == "a" or key == "w") and count > 0 then
            confirmDialog.selected = (confirmDialog.selected - 2) % count + 1
            Sfx.play("ui_hover")
        elseif (key == "right" or key == "down" or key == "d" or key == "s" or key == "tab") and count > 0 then
            confirmDialog.selected = confirmDialog.selected % count + 1
            Sfx.play("ui_hover")
        elseif (key == "return" or key == "kpenter") and confirmDialog.buttons[confirmDialog.selected] then
            Sfx.play("ui_click")
            confirmDialog.buttons[confirmDialog.selected].action()
        end
        return
    end
    if screen == "replay" and replay then
        if key == "escape" then
            closeReplay()
        elseif key == "space" and not activeExporter then
            replay:togglePlay()
        elseif key == "r" and not activeExporter then
            replay:restartPlayback()
        elseif key == "e" then
            startReplayExport()
        end
        return
    end
    if screen == "stageClear" or screen == "warping" then
        return
    end
    if screen == "stageSummary" then
        if key == "return" or key == "kpenter" or key == "space" then
            local menu = menus.stageSummary
            if menu and menu.buttons and menu.buttons[selectedButton] then
                Sfx.play("ui_click")
                menu.buttons[selectedButton].action()
            end
        end
        return
    end
    if key == "tab" or key == "i" then
        if screen == "playing" or screen == "warpSelect" then
            inventoryReturnScreen = screen
            inventoryStageEndMode = false
            setScreen("inventory")
            return
        elseif screen == "inventory" then
            if inventoryUI and inventoryUI:hasWarningPopup() then
                inventoryUI:dismissWarningPopup()
                Sfx.play("ui_click")
            else
                closeInventoryScreen()
            end
            return
        end
    end
    if screen == "armory" and armoryUI then
        local nextInv, action = armoryUI:keypressed(armoryInventory, key)
        if nextInv then armoryInventory = nextInv end
        if action == "saveAndExit" then
            closeArmory(armoryInventory, true)
        elseif action == "cancelExit" then
            closeArmory(armoryInventory, false)
        end
        return
    end
    if screen == "inventory" then
        if inventoryUI and inventoryUI:hasWarningPopup() then
            inventoryUI:keypressed(inventory, key)
            return
        end
        if key == "escape" then
            closeInventoryScreen()
        elseif (key == "return" or key == "kpenter") and inventoryReturnScreen == "warpSelect" then
            closeInventoryScreen()
        elseif inventoryUI and inventory then
            if inventoryUI:keypressed(inventory, key) == "changed" then
                syncInventoryBuild()
            end
        end
        return
    end
    if key == "escape" or key == "p" then
        if screen == "title" and titleScreen and titleScreen:isIntroActive() then
            titleScreen:skipIntro()
            return
        elseif screen == "playing" or screen == "warpSelect" then
            pauseReturnScreen = screen
            setScreen("pause")
        elseif screen == "pause" then
            setScreen(pauseReturnScreen or "playing")
        elseif screen == "settings" and key == "escape" then
            closeSettings()
        elseif screen == "anomaly" and key == "escape" then
            closeAnomaly()
        end
        return
    end

    local menu = menus[screen]
    if menu then
        local isTitle = (screen == "title" and titleScreen ~= nil)
        if key == "up" or (isTitle and key == "w") then
            if isTitle then titleScreen:skipIntro() end
            selectedButton = (selectedButton - 2) % #menu.buttons + 1
            Sfx.play("ui_hover")
        elseif key == "down" or (isTitle and key == "s") then
            if isTitle then titleScreen:skipIntro() end
            selectedButton = selectedButton % #menu.buttons + 1
            Sfx.play("ui_hover")
        elseif key == "left" or key == "right" then
            local btn = menu.buttons[selectedButton]
            if key == "left" and btn and btn.onLeft then
                if not btn.slider then Sfx.play("ui_click") end
                btn.onLeft()
            elseif key == "right" and btn and btn.onRight then
                if not btn.slider then Sfx.play("ui_click") end
                btn.onRight()
            elseif not isTitle then
                local nextIndex = Menu.adjacentButton(menu, selectedButton, key == "right" and 1 or -1)
                if nextIndex and nextIndex ~= selectedButton then
                    selectedButton = nextIndex
                    Sfx.play("ui_hover")
                end
            end
        elseif key == "return" or key == "kpenter" then
            if isTitle then titleScreen:skipIntro() end
            local btn = menu.buttons[selectedButton]
            if btn and not btn.slider then
                Sfx.play("ui_click")
                btn.action()
            end
        elseif isTitle and titleScreen:isIntroActive() then
            titleScreen:skipIntro()
        end
        return
    end

    if screen ~= "playing" and screen ~= "warpSelect" then return end
    if key == "r" then startRun(launchBossId and { bossId = launchBossId } or nil)
    elseif key == "space" and focused then
        rawKeys.space = true
        input.boost = true
    end
end

function love.keyreleased(key)
    if key == "space" then
        rawKeys.space = false
        input.boost = false
    end
end

function love.mousemoved(x, y)
    x, y = Display.windowToVirtual(x, y)
    if confirmDialog then
        local hovered = Menu.confirmButtonAt(confirmDialog, width, height, x, y)
        if hovered and hovered ~= confirmDialog.selected then
            confirmDialog.selected = hovered
            Sfx.play("ui_hover")
        end
        return
    end
    if screen == "armory" and armoryUI then
        armoryUI:mousemoved(armoryInventory, x, y)
        return
    end
    if screen == "inventory" and inventoryUI then
        inventoryUI:mousemoved(x, y)
        return
    end
    if draggingSliderIndex and screen == "settings" and menus.settings then
        local btn = menus.settings.buttons and menus.settings.buttons[draggingSliderIndex]
        if btn and btn.onSliderChange then
            local ratio = Menu.sliderValueAt(menus.settings, width, height, draggingSliderIndex, x)
            if ratio ~= nil then
                btn.onSliderChange(ratio)
            end
        end
        return
    end
    local menu = menus[screen]
    if menu then
        local hovered
        if screen == "title" and titleScreen then
            titleScreen:setMouse(x, y, width, height)
            hovered = titleScreen:buttonAt(menu, width, height, x, y)
        else
            hovered = Menu.buttonAt(menu, width, height, x, y)
        end
        if hovered and hovered ~= selectedButton then
            selectedButton = hovered
            Sfx.play("ui_hover")
        end
    end
end

function love.mousepressed(x, y, button)
    if not focused and love.window and love.window.hasFocus and love.window.hasFocus() then
        focused = true
    end
    x, y = Display.windowToVirtual(x, y)
    if confirmDialog then
        if button ~= 1 then return end
        local index = Menu.confirmButtonAt(confirmDialog, width, height, x, y)
        if index and confirmDialog.buttons[index] then
            confirmDialog.selected = index
            Sfx.play("ui_click")
            confirmDialog.buttons[index].action()
        end
        return
    end
    if screen == "armory" and armoryUI then
        local nextInv, action = armoryUI:mousepressed(armoryInventory, x, y, button)
        if nextInv then armoryInventory = nextInv end
        if action == "saveAndExit" then
            closeArmory(armoryInventory, true)
        elseif action == "cancelExit" then
            closeArmory(armoryInventory, false)
        end
        return
    end
    if screen == "inventory" and inventory and inventoryUI then
        local action = inventoryUI:mousepressed(inventory, x, y, button)
        if action == "close" then
            closeInventoryScreen()
        elseif action == "changed" then
            syncInventoryBuild()
        end
        return
    end
    if screen == "playing" or screen == "warpSelect" then
        if button == 1 then
            firingPrimary = focused
        elseif button == 2 then
            firingSecondary = focused
        end
        return
    end
    if button ~= 1 then return end
    if screen == "replay" and replay then
        local action = replay:buttonAt(x, y)
        if action == "toggle" and not activeExporter then
            replay:togglePlay()
        elseif action == "restart" and not activeExporter then
            replay:restartPlayback()
        elseif action == "export" then
            startReplayExport()
        elseif action == "back" then
            closeReplay()
        end
        return
    end
    local menu = menus[screen]
    if not menu then return end
    local index
    if screen == "title" and titleScreen then
        index = titleScreen:buttonAt(menu, width, height, x, y)
        if not index and titleScreen:isIntroActive() then
            titleScreen:skipIntro()
            return
        end
    else
        local sliderIdx, ratio = Menu.sliderHitTest(menu, width, height, x, y)
        if sliderIdx and menu.buttons[sliderIdx] and menu.buttons[sliderIdx].onSliderChange then
            selectedButton = sliderIdx
            draggingSliderIndex = sliderIdx
            menu.buttons[sliderIdx].onSliderChange(ratio)
            return
        end
        index = Menu.buttonAt(menu, width, height, x, y)
    end
    if index then
        if screen == "title" and titleScreen then
            titleScreen:skipIntro()
        end
        selectedButton = index
        local btn = menu.buttons[index]
        if not (btn and btn.slider) then
            Sfx.play("ui_click")
            btn.action()
        end
    end
end

function love.mousereleased(x, y, button)
    x, y = Display.windowToVirtual(x, y)
    if screen == "armory" and armoryUI then
        local nextInv, action = armoryUI:mousereleased(armoryInventory, x, y, button)
        if nextInv then armoryInventory = nextInv end
        if action == "saveAndExit" then
            closeArmory(armoryInventory, true)
        end
        return
    end
    if screen == "inventory" and inventory and inventoryUI then
        local action = inventoryUI:mousereleased(inventory, x, y, button)
        if action == "close" then
            closeInventoryScreen()
        elseif action == "changed" then
            syncInventoryBuild()
        end
        return
    end
    if button == 1 and draggingSliderIndex then
        draggingSliderIndex = nil
        commitAudioSettings()
    end
    if button == 1 then firingPrimary = false end
    if button == 2 then firingSecondary = false end
end

function love.wheelmoved(wx, wy)
    if screen == "armory" and armoryUI then
        local mx, my = Display.getMousePosition()
        armoryUI:wheelmoved(mx, my, wx, wy)
        return
    end
    if screen == "settings" and not confirmDialog and wy ~= 0 and menus.settings then
        local mx, my = Display.getMousePosition()
        local index = Menu.buttonAt(menus.settings, width, height, mx, my)
        local btn = index and menus.settings.buttons and menus.settings.buttons[index]
        if btn and btn.slider then
            selectedButton = index
            if wy > 0 and btn.onRight then
                btn.onRight()
            elseif wy < 0 and btn.onLeft then
                btn.onLeft()
            end
        end
    end
end

function love.focus(hasFocus)
    focused = hasFocus
    if not focused then
        if draggingSliderIndex then
            draggingSliderIndex = nil
            commitAudioSettings()
        end
        rawKeys.space, input.boost, firingPrimary, firingSecondary = false, false, false, false
        if ship and ship.stopBoost then ship:stopBoost(false) end
        Sfx.stop()
    end
    if screen == "replay" and replay then
        replay:setFocused(focused)
        return
    end
    Bgm.syncScreen(screen, stage and stage.level or nil, { focused = focused })
end

function love.resize(w, h)
    if love and love.graphics and love.graphics.getDimensions then
        local gw, gh = love.graphics.getDimensions()
        if gw and gh and gw > 0 and gh > 0 then
            w, h = gw, gh
        end
    end
    Display.resize(w, h)
    Arena.resize()
    rebuildFontsIfNeeded()
    local _, _, vpW, vpH = Display.viewportRect()
    if stars then stars:resize(vpW, vpH) end
    if stageBackground then stageBackground:resize(vpW, vpH) end
    if replay and replay.stars then replay.stars:resize(vpW, vpH) end
    if replay and replay.stageBackground then replay.stageBackground:resize(vpW, vpH) end
    if camera and ship then camera:update(0, ship, width, height) end
end
