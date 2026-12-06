local Sfx = {}
Sfx.SUSTAINED_FADE_OUT = 0.08
local pools = {}
local lastPlayed = {}
local sustainedStates = {}
local queuedStates = {}
local shortPlayStates = {}
local nextSustainedId = 0
local listener = nil
local muted = false
local volumeScale = 1.0

local function clamp(value, lo, hi)
    return math.max(lo, math.min(hi, value))
end

local function scaledVolume(baseVolume)
    return clamp((baseVolume or 0.6) * volumeScale, 0, 1)
end

-- Cue format: { asset, volume, basePitch, voices, minInterval, jitter }
local cues = {
    -- Combat (upgraded & separated)
    projectile      = { "projectile",   0.48, 1.00, 3, 0.03, 0.04 },
    missile         = { "rocket",       0.64, 1.00, 3, 0.04, 0.04 },
    laser           = { "laser",        0.54, 1.00, 2, 0.04, 0.03 },
    enemyProjectile = { "enemy_projectile", 0.34, 1.00, 4, 0.045, 0.05 },
    enemyLaser      = { "enemy_laser",      0.36, 1.00, 4, 0.04, 0.03 },
    enemyOrb        = { "enemy_orb",        0.32, 1.00, 4, 0.05, 0.04 },
    impact          = { "impact",       0.68, 1.00, 3, 0.03, 0.06 },
    impact_projectile = { "impact_projectile", 0.56, 1.00, 4, 0.025, 0.07 },
    impact_missile    = { "impact_missile",    0.72, 1.00, 4, 0.035, 0.05 },
    impact_laser      = { "impact_laser",      0.50, 1.00, 3, 0.04, 0.06 },
    player_hit_shield = { "player_hit_shield", 0.72, 1.00, 3, 0.04, 0.04 },
    player_hit_armor  = { "player_hit_armor",  0.82, 1.00, 2, 0.05, 0.03 },
    player_hit_hull   = { "player_hit_hull",   0.92, 1.00, 2, 0.05, 0.02 },
    low_shield        = { "low_shield",        0.58, 1.00, 1, 0.40, 0.00 },
    low_armor         = { "low_armor",         0.68, 1.00, 1, 0.50, 0.00 },
    boost           = { "boost",        0.60, 1.00, 1, 0.08, 0.02 },
    boost_fail      = { "boost_fail",   0.58, 1.00, 1, 0.12, 0.03 },
    weapon_fail     = { "weapon_fail",  0.46, 1.00, 1, 0.16, 0.02 },
    ship_destroy    = { "ship_destroy", 0.82, 1.00, 1, 0.10, 0.00 },
    enemy_destroy   = { "enemy_destroy",0.72, 1.00, 4, 0.035, 0.08 },
    enemy_warp_arrive = { "enemy_warp_arrive", 0.44, 1.00, 3, 0.08, 0.05 },

    -- Gladiator / Stage feel
    evasion         = { "evasion",      0.56, 1.00, 3, 0.05, 0.05 },
    fever_start     = { "fever_start",  0.76, 1.00, 1, 0.20, 0.00 },
    stage_clear     = { "stage_clear",  0.72, 1.00, 1, 0.20, 0.00 },
    shutter_close   = { "shutter_close",0.68, 1.00, 1, 0.15, 0.00 },
    shutter_open    = { "shutter_open", 0.62, 1.00, 1, 0.15, 0.00 },
    warp_jump       = { "warp_jump",    0.76, 1.00, 1, 0.20, 0.00 },
    warp_arrive     = { "warp_arrive",  0.68, 1.00, 1, 0.20, 0.00 },

    -- UI interaction
    ui_hover        = { "ui_hover",     0.38, 1.00, 2, 0.03, 0.02 },
    ui_click        = { "ui_click",     0.54, 1.00, 2, 0.03, 0.02 },
    ui_equip        = { "ui_equip",     0.60, 1.00, 2, 0.04, 0.03 },
    ui_error        = { "ui_error",     0.54, 1.00, 1, 0.06, 0.00 },
}

Sfx.cues = cues

local function now()
    if love and love.timer and love.timer.getTime then
        return love.timer.getTime()
    end
    return os.clock()
end

function Sfx.assetPath(asset)
    if not asset then return nil end
    return "assets/audio/" .. asset .. ".wav"
end

function Sfx.load()
    if not (love and love.audio) then return end
    pools = {}
    lastPlayed = {}
    sustainedStates = {}
    queuedStates = {}
    nextSustainedId = 0
    local loaded = {}
    for name, cue in pairs(cues) do
        local asset, volume, basePitch, voices = cue[1], cue[2], cue[3] or 1, cue[4] or 1
        local base = loaded[asset]
        if not base then
            base = love.audio.newSource(Sfx.assetPath(asset), "static")
            loaded[asset] = base
        end
        local list = {}
        for i = 1, voices do
            local src = base:clone()
            src:setVolume(scaledVolume(volume))
            src:setPitch(basePitch)
            list[i] = src
        end
        pools[name] = { list = list, cursor = 1, cue = cue }
    end
end

function Sfx.getCues()
    return cues
end

function Sfx.getCueSpec(name)
    local cue = name and cues[name] or nil
    if not cue then return nil end
    return {
        name = name,
        asset = cue[1],
        path = Sfx.assetPath(cue[1]),
        volume = cue[2] or 0.6,
        basePitch = cue[3] or 1.0,
        voices = cue[4] or 1,
        minInterval = cue[5] or 0,
        jitter = cue[6] or 0,
    }
end

function Sfx.setListener(fn)
    listener = fn
end

function Sfx.setMuted(value)
    muted = value == true
end

function Sfx.isMuted()
    return muted
end

function Sfx.getVolumeScale()
    return volumeScale
end

function Sfx.setVolumeScale(nextScale)
    if type(nextScale) ~= "number" or nextScale ~= nextScale then return end
    volumeScale = clamp(nextScale, 0, 1)
    local sustainedSources = {}
    for _, state in pairs(sustainedStates) do
        if state.source then
            sustainedSources[state.source] = true
            state.source:setVolume(scaledVolume(state.currentVolume or state.baseVolume))
        end
    end
    for _, st in ipairs(shortPlayStates) do
        if st.source then
            sustainedSources[st.source] = true
            st.source:setVolume(scaledVolume(st.currentVolume or st.baseVolume))
        end
    end
    for _, pool in pairs(pools) do
        local baseVol = pool.cue and pool.cue[2] or 0.6
        local vol = scaledVolume(baseVol)
        for _, source in ipairs(pool.list) do
            if not sustainedSources[source] then
                source:setVolume(vol)
            end
        end
    end
end

function Sfx.getEffectiveCueVolume(name)
    local cue = name and cues[name] or nil
    if not cue then return nil end
    return scaledVolume(cue[2])
end

local function computePitch(cue, pitchScale, opts)
    local effectiveScale = pitchScale or 1
    local basePitch = cue[3] or 1
    local jitter = (opts and opts.noJitter) and 0 or (cue[6] or 0)
    local offset = jitter > 0 and ((math.random() * 2 - 1) * jitter) or 0
    local pitch
    if opts and opts.exactPitch then
        pitch = math.max(0.35, opts.exactPitch * effectiveScale)
    else
        pitch = math.max(0.35, (basePitch + offset) * effectiveScale)
    end
    return effectiveScale, pitch
end

local function stopSourceImmediately(source)
    if not source then return end
    source:setVolume(0)
    source:stop()
    if source.setLooping then source:setLooping(false) end
end

local function isSourcePlaying(source)
    return source ~= nil and source.isPlaying ~= nil and source:isPlaying() == true
end

local function acquireOneShotSource(name, pool)
    local list = pool.list
    local activeState = sustainedStates[name]
    local activeSrc = activeState and activeState.source or nil
    local source = list[pool.cursor]
    pool.cursor = (pool.cursor % #list) + 1
    if activeSrc and source == activeSrc and #list > 1 then
        source = list[pool.cursor]
        pool.cursor = (pool.cursor % #list) + 1
    end
    if activeSrc and source == activeSrc then
        sustainedStates[name] = nil
    end
    return source
end

local function playOneShotSource(source, cue, pitch)
    if source.setLooping then source:setLooping(false) end
    source:setVolume(scaledVolume(cue[2]))
    source:setPitch(pitch)
    source:stop()
    source:play()
end

local function playCue(name, pitchScale, notify, opts)
    if muted then return end
    local pool = pools[name]
    local cue = (pool and pool.cue) or cues[name]
    if not cue then return end

    if pool then
        local minInterval = cue[5] or 0
        local t = now()
        if minInterval > 0 and lastPlayed[name] and (t - lastPlayed[name]) < minInterval then
            return
        end
        lastPlayed[name] = t
    end

    local effectiveScale, pitch = computePitch(cue, pitchScale, opts)

    if notify and listener then
        listener(name, effectiveScale, pitch)
    end
    if not pool then return end

    local source = acquireOneShotSource(name, pool)
    playOneShotSource(source, cue, pitch)
end

local function startQueuedEntry(name, pool, cue, state, entry)
    local effectiveScale, pitch = computePitch(cue, entry.pitchScale, entry.opts)
    if entry.notify and listener then
        listener(name, effectiveScale, pitch)
    end
    local source = acquireOneShotSource(name, pool)
    playOneShotSource(source, cue, pitch)
    lastPlayed[name] = now()
    state.activeSource = source
end

local function advanceQueuedCue(name, state)
    if isSourcePlaying(state.activeSource) then return end
    state.activeSource = nil
    if muted then
        queuedStates[name] = nil
        return
    end
    local pool = pools[name]
    local cue = (pool and pool.cue) or cues[name]
    if pool and cue and #state.queue > 0 then
        local entry = table.remove(state.queue, 1)
        startQueuedEntry(name, pool, cue, state, entry)
    else
        queuedStates[name] = nil
    end
end

function Sfx.play(name, pitchScale)
    playCue(name, pitchScale, true)
end

function Sfx.playShort(name, duration, pitchScale, fadeOut)
    if muted then return end
    local dur = math.max(0.03, tonumber(duration) or 0.30)
    local fade = math.min(dur * 0.5, math.max(0.01, tonumber(fadeOut) or 0.06))
    local pool = pools[name]
    local cue = (pool and pool.cue) or cues[name]
    if not cue then return end

    local effectiveScale, pitch = computePitch(cue, pitchScale)
    if not pool or #pool.list == 0 then
        if listener then
            listener(name, effectiveScale, pitch)
        end
        return
    end

    local source = acquireOneShotSource(name, pool)
    -- Remove any previous shortPlayState referencing the same pooled source
    for i = #shortPlayStates, 1, -1 do
        if shortPlayStates[i].source == source then
            table.remove(shortPlayStates, i)
        end
    end

    local baseVol = cue[2] or 0.6
    playOneShotSource(source, cue, pitch)
    shortPlayStates[#shortPlayStates + 1] = {
        cueName = name,
        source = source,
        baseVolume = baseVol,
        currentVolume = baseVol,
        elapsed = 0,
        duration = dur,
        fadeOut = fade,
    }
    if listener then
        listener(name, effectiveScale, pitch)
    end
end

function Sfx.playQueued(name, pitchScale)
    if muted then return end
    local pool = pools[name]
    local cue = (pool and pool.cue) or cues[name]
    if not cue then return end

    if not pool then
        local effectiveScale, pitch = computePitch(cue, pitchScale)
        if listener then
            listener(name, effectiveScale, pitch)
        end
        return
    end

    local state = queuedStates[name]
    if not state then
        state = { activeSource = nil, queue = {} }
        queuedStates[name] = state
    end
    state.queue[#state.queue + 1] = {
        pitchScale = pitchScale,
        notify = true,
    }
    advanceQueuedCue(name, state)
end

function Sfx.stopCue(name)
    if not name then return end
    lastPlayed[name] = nil
    local pool = pools[name]
    if pool then
        for _, source in ipairs(pool.list) do
            source:stop()
            if source.setLooping then source:setLooping(false) end
        end
    end
    local sustained = sustainedStates[name]
    if sustained then
        stopSourceImmediately(sustained.source)
        sustainedStates[name] = nil
    end
    for i = #shortPlayStates, 1, -1 do
        if shortPlayStates[i].cueName == name then
            stopSourceImmediately(shortPlayStates[i].source)
            table.remove(shortPlayStates, i)
        end
    end
    local queued = queuedStates[name]
    if queued then
        if queued.activeSource then
            queued.activeSource:stop()
            if queued.activeSource.setLooping then queued.activeSource:setLooping(false) end
        end
        queuedStates[name] = nil
    end
end

function Sfx.playWithPitchScale(name, pitchScale)
    playCue(name, pitchScale, false)
end

function Sfx.playReplay(name, recordedPitch, speedPitchScale)
    playCue(name, speedPitchScale or 1, false, {
        exactPitch = recordedPitch,
        noJitter = true,
    })
end

function Sfx.startSustained(name, opts)
    if muted then return nil end
    local pool = pools[name]
    local cue = (pool and pool.cue) or cues[name]
    if not cue then return nil end

    local fadeOut = (opts and opts.fadeOut ~= nil) and opts.fadeOut or Sfx.SUSTAINED_FADE_OUT
    local handle = { cue = name, fadeOut = fadeOut }
    local existing = sustainedStates[name]

    if existing and existing.activeCount > 0 and not existing.fading then
        existing.activeHandles[handle] = true
        existing.activeCount = existing.activeCount + 1
        existing.currentVolume = existing.baseVolume
        if existing.source then
            if existing.source.setLooping then existing.source:setLooping(existing.loop) end
            existing.source:setVolume(scaledVolume(existing.baseVolume))
            if existing.source.isPlaying and not existing.source:isPlaying() then
                existing.source:play()
            end
        end
        return handle
    end

    local source = nil
    if pool and #pool.list > 0 then
        if existing and existing.source then
            source = existing.source
        else
            source = pool.list[pool.cursor]
            pool.cursor = (pool.cursor % #pool.list) + 1
        end
    end

    local effectiveScale, pitch = computePitch(cue, opts and opts.pitchScale, opts)
    local baseVolume = cue[2] or 0.6
    local loop = not (opts and opts.loop == false)
    local autoFade = (opts and opts.autoFade) == true
    local notify = not (opts and opts.notify == false)

    nextSustainedId = nextSustainedId + 1
    local state = {
        id = nextSustainedId,
        cueName = name,
        source = source,
        baseVolume = baseVolume,
        currentVolume = baseVolume,
        activeHandles = { [handle] = true },
        activeCount = 1,
        fading = false,
        fadeElapsed = 0,
        fadeDuration = fadeOut,
        fadeStartVolume = baseVolume,
        timedRemaining = autoFade and (opts and opts.duration or 0) or nil,
        loop = loop,
        notify = notify,
    }
    sustainedStates[name] = state

    if source then
        source:stop()
        if source.setLooping then source:setLooping(loop) end
        source:setVolume(scaledVolume(baseVolume))
        source:setPitch(pitch)
        source:play()
    end

    if notify and listener then
        listener(name, effectiveScale, pitch, {
            action = "start",
            id = state.id,
            duration = opts and opts.duration,
            fadeOut = fadeOut,
            loop = loop,
        })
    end
    return handle
end

function Sfx.stopSustained(handle, fadeOut)
    if not handle or not handle.cue then return end
    local state = sustainedStates[handle.cue]
    if not state or not state.activeHandles[handle] then return end

    state.activeHandles[handle] = nil
    state.activeCount = math.max(0, state.activeCount - 1)
    if state.activeCount > 0 then return end

    local fade = (fadeOut ~= nil) and fadeOut or handle.fadeOut or state.fadeDuration or Sfx.SUSTAINED_FADE_OUT
    if state.notify and listener then
        listener(state.cueName, 1, nil, {
            action = "fadeOut",
            id = state.id,
            fadeOut = fade,
        })
    end

    if fade <= 0 or not state.source then
        stopSourceImmediately(state.source)
        sustainedStates[state.cueName] = nil
        return
    end

    state.fading = true
    state.fadeElapsed = 0
    state.fadeDuration = fade
    state.fadeStartVolume = state.currentVolume or state.baseVolume
end

function Sfx.playReplaySustained(name, recordedPitch, speedPitchScale, opts)
    return Sfx.startSustained(name, {
        pitchScale = speedPitchScale or 1,
        exactPitch = recordedPitch,
        noJitter = true,
        duration = opts and opts.duration or 0,
        fadeOut = opts and opts.fadeOut,
        loop = not (opts and opts.loop == false),
        autoFade = true,
        notify = false,
    })
end

function Sfx.update(dt)
    if not dt or dt <= 0 then return end
    for i = #shortPlayStates, 1, -1 do
        local st = shortPlayStates[i]
        st.elapsed = st.elapsed + dt
        if st.elapsed >= st.duration or not isSourcePlaying(st.source) then
            stopSourceImmediately(st.source)
            table.remove(shortPlayStates, i)
        else
            local rem = st.duration - st.elapsed
            if rem < st.fadeOut then
                local frac = math.max(0, rem / st.fadeOut)
                st.currentVolume = st.baseVolume * frac
                if st.source then
                    st.source:setVolume(scaledVolume(st.currentVolume))
                end
            end
        end
    end
    for name, state in pairs(sustainedStates) do
        if not state.fading and state.timedRemaining ~= nil then
            state.timedRemaining = state.timedRemaining - dt
            if state.timedRemaining <= 0 then
                state.timedRemaining = nil
                state.activeHandles = {}
                state.activeCount = 0
                local fade = state.fadeDuration or Sfx.SUSTAINED_FADE_OUT
                if fade <= 0 or not state.source then
                    stopSourceImmediately(state.source)
                    sustainedStates[name] = nil
                else
                    state.fading = true
                    state.fadeElapsed = 0
                    state.fadeDuration = fade
                    state.fadeStartVolume = state.currentVolume or state.baseVolume
                end
            end
        end
        if sustainedStates[name] == state and state.fading then
            state.fadeElapsed = state.fadeElapsed + dt
            local t = math.min(1, state.fadeElapsed / math.max(1e-6, state.fadeDuration))
            local nextVol = state.fadeStartVolume * (1 - t)
            state.currentVolume = nextVol
            if state.source then
                state.source:setVolume(scaledVolume(nextVol))
            end
            if t >= 1 or nextVol <= 1e-4 then
                stopSourceImmediately(state.source)
                sustainedStates[name] = nil
            end
        end
    end
    for name, state in pairs(queuedStates) do
        advanceQueuedCue(name, state)
    end
end

function Sfx.stop(opts)
    local except = opts and opts.except or nil
    for name, pool in pairs(pools) do
        if not (except and except[name]) then
            lastPlayed[name] = nil
            for _, source in ipairs(pool.list) do
                source:stop()
                if source.setLooping then source:setLooping(false) end
            end
        end
    end
    for name, state in pairs(sustainedStates) do
        if not (except and except[name]) then
            stopSourceImmediately(state.source)
            sustainedStates[name] = nil
        end
    end
    for name, state in pairs(queuedStates) do
        if not (except and except[name]) then
            if state.activeSource then
                state.activeSource:stop()
                if state.activeSource.setLooping then state.activeSource:setLooping(false) end
            end
            queuedStates[name] = nil
        end
    end
    if not except then
        lastPlayed = {}
        sustainedStates = {}
        queuedStates = {}
    end
end

return Sfx
