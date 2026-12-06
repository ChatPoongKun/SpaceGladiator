-- Level background music (BGM) controller.
-- Starts the matching level track on combat entry and loops continuously across
-- stage transitions (including inventory and warp selection) until
-- the run ends or the level changes.

local Bgm = {}

Bgm.LEVEL_PATHS = {
    [1] = "assets/audio/BGM/BGM_Level_1.mp3",
}
Bgm.DEFAULT_VOLUME = 0.45

local tracks = {}
local currentLevel = nil
local playing = false
local paused = false
local volume = Bgm.DEFAULT_VOLUME
local volumeScale = 1.0

local function clamp(value, lo, hi)
    return math.max(lo, math.min(hi, value))
end

local function effectiveVolume()
    return clamp(volume * volumeScale, 0, 1)
end

function Bgm.load()
    Bgm.stop()
    tracks = {}
    if not (love and love.audio and love.audio.newSource) then return end
    for level, path in pairs(Bgm.LEVEL_PATHS) do
        local ok, src = pcall(love.audio.newSource, path, "stream")
        if ok and src then
            if src.setLooping then src:setLooping(true) end
            if src.setVolume then src:setVolume(effectiveVolume()) end
            tracks[level] = src
        end
    end
end

function Bgm.hasTrack(level)
    return level ~= nil and tracks[level] ~= nil
end

function Bgm.getTrackPath(level)
    return level and Bgm.LEVEL_PATHS[level] or nil
end

function Bgm.getDuration(level)
    local lv = level or currentLevel
    local track = lv and tracks[lv] or nil
    if track and track.getDuration then
        local ok, dur = pcall(track.getDuration, track, "seconds")
        if ok and type(dur) == "number" and dur > 0 then
            return dur
        end
    end
    return nil
end

function Bgm.getPosition(level)
    local lv = level or currentLevel
    local track = lv and tracks[lv] or nil
    if track and track.tell then
        local ok, pos = pcall(track.tell, track, "seconds")
        if ok and type(pos) == "number" and pos >= 0 then
            return pos
        end
    end
    return 0
end

function Bgm.setPitch(pitch, level)
    local lv = level or currentLevel
    local track = lv and tracks[lv] or nil
    if track and track.setPitch then
        track:setPitch(math.max(0.35, pitch or 1))
    end
end

function Bgm.getVolume()
    return volume
end

function Bgm.setVolume(nextVolume)
    if type(nextVolume) ~= "number" or nextVolume ~= nextVolume then return end
    volume = clamp(nextVolume, 0, 1)
    local eff = effectiveVolume()
    for _, src in pairs(tracks) do
        if src.setVolume then src:setVolume(eff) end
    end
end

function Bgm.getVolumeScale()
    return volumeScale
end

function Bgm.setVolumeScale(nextScale)
    if type(nextScale) ~= "number" or nextScale ~= nextScale then return end
    volumeScale = clamp(nextScale, 0, 1)
    local eff = effectiveVolume()
    for _, src in pairs(tracks) do
        if src.setVolume then src:setVolume(eff) end
    end
end

function Bgm.getEffectiveVolume()
    return effectiveVolume()
end

function Bgm.playForLevel(level, opts)
    opts = opts or {}
    local track = level and tracks[level] or nil
    if not track then
        Bgm.stop()
        return false
    end

    if currentLevel and currentLevel ~= level then
        local prev = tracks[currentLevel]
        if prev then
            if prev.setPitch then prev:setPitch(1) end
            if prev.stop then prev:stop() end
        end
        playing = false
        paused = false
    end

    if currentLevel == level and playing and not opts.restart then
        if opts.pitch ~= nil and track.setPitch then
            track:setPitch(math.max(0.35, opts.pitch))
        end
        if track.isPlaying and not track:isPlaying() and track.play then
            track:play()
        end
        return true
    end

    if opts.restart or not (currentLevel == level and paused) then
        if track.stop then track:stop() end
    end

    if track.setLooping then track:setLooping(true) end
    if track.setVolume then track:setVolume(effectiveVolume()) end
    if track.setPitch then track:setPitch(math.max(0.35, opts.pitch or 1)) end
    if opts.seek ~= nil and track.seek then
        local pos = math.max(0, opts.seek)
        local dur = Bgm.getDuration(level)
        if dur and dur > 0 then
            pos = pos % dur
        end
        pcall(track.seek, track, pos, "seconds")
    end
    if track.play then track:play() end

    currentLevel = level
    playing = true
    paused = false
    return true
end

function Bgm.pause()
    if not (currentLevel and playing) then return end
    local track = tracks[currentLevel]
    if track and track.pause then
        track:pause()
    end
    playing = false
    paused = true
end

function Bgm.resume()
    if not (currentLevel and paused) then return false end
    local track = tracks[currentLevel]
    if not track then
        Bgm.stop()
        return false
    end
    if track.setLooping then track:setLooping(true) end
    if track.setVolume then track:setVolume(effectiveVolume()) end
    if track.play then track:play() end
    playing = true
    paused = false
    return true
end

function Bgm.stop()
    for _, track in pairs(tracks) do
        if track.setPitch then track:setPitch(1) end
        if track.stop then track:stop() end
    end
    currentLevel = nil
    playing = false
    paused = false
end

function Bgm.isPlaying(level)
    if level ~= nil then
        return playing and currentLevel == level
    end
    return playing
end

function Bgm.isPaused(level)
    if level ~= nil then
        return paused and currentLevel == level
    end
    return paused
end

function Bgm.getCurrentLevel()
    return currentLevel
end

local CONTINUE_SCREENS = {
    stageClear = true,
    stageSummary = true,
    warpSelect = true,
    warping = true,
    inventory = true,
}

-- Synchronizes BGM state to the active game screen and stage level.
-- Active combat ("playing") ensures the level's BGM is looping; run-flow screens
-- ("stageClear", "stageSummary", "warpSelect", "warping", "inventory") keep the active
-- level's BGM looping continuously; pause/settings pause it; title/armory/gameOver/results/replay stop it.
function Bgm.syncScreen(screen, stageLevel, opts)
    opts = opts or {}
    local isFocused = (opts.focused ~= false)
    if screen == "playing" then
        if not stageLevel or not tracks[stageLevel] then
            Bgm.stop()
            return false
        end
        if not isFocused then
            if currentLevel == stageLevel and playing then
                Bgm.pause()
            elseif currentLevel ~= stageLevel then
                Bgm.stop()
            end
            return false
        end
        return Bgm.playForLevel(stageLevel, { restart = opts.restart })
    elseif CONTINUE_SCREENS[screen] then
        if not stageLevel or not tracks[stageLevel] then
            Bgm.stop()
            return false
        end
        if currentLevel == stageLevel and (playing or paused) then
            if not isFocused then
                Bgm.pause()
                return false
            end
            return Bgm.playForLevel(stageLevel, { restart = false })
        end
        if currentLevel and currentLevel ~= stageLevel then
            Bgm.stop()
        end
        return false
    elseif screen == "pause" or screen == "settings" then
        Bgm.pause()
        return false
    else
        Bgm.stop()
        return false
    end
end

return Bgm
