-- Persistent Master, BGM, and SFX volume settings with perceptual loudness scaling.
-- Pure-Lua safe (guards love.filesystem so headless unit tests run cleanly).

local Bgm = require("src.audio.bgm")
local Sfx = require("src.audio.sfx")

local AudioSettings = {}

AudioSettings.SETTINGS_FILE = "audio_settings.txt"
AudioSettings.DEFAULT_MASTER = 1.0
AudioSettings.DEFAULT_BGM = 1.0
AudioSettings.DEFAULT_SFX = 1.0
AudioSettings.STEP = 0.05
AudioSettings.GAIN_EXPONENT = 1.5

AudioSettings.master = AudioSettings.DEFAULT_MASTER
AudioSettings.bgm = AudioSettings.DEFAULT_BGM
AudioSettings.sfx = AudioSettings.DEFAULT_SFX

local function clamp(value, lo, hi)
    return math.max(lo, math.min(hi, value))
end

local function isFiniteNumber(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function AudioSettings.isValidChannel(channel)
    return channel == "master" or channel == "bgm" or channel == "sfx"
end

function AudioSettings.roundPercent(value)
    if not isFiniteNumber(value) then return 1.0 end
    local clamped = clamp(value, 0, 1)
    return math.floor(clamped * 100 + 0.5) / 100
end

function AudioSettings.toGain(level)
    if not isFiniteNumber(level) then return 1.0 end
    local clamped = clamp(level, 0, 1)
    if clamped <= 0 then return 0 end
    if clamped >= 1 then return 1 end
    return clamped ^ AudioSettings.GAIN_EXPONENT
end

function AudioSettings.getEffectiveBgmScale()
    return AudioSettings.toGain(AudioSettings.master * AudioSettings.bgm)
end

function AudioSettings.getEffectiveSfxScale()
    return AudioSettings.toGain(AudioSettings.master * AudioSettings.sfx)
end

function AudioSettings.apply()
    if Bgm and Bgm.setVolumeScale then
        Bgm.setVolumeScale(AudioSettings.getEffectiveBgmScale())
    end
    if Sfx and Sfx.setVolumeScale then
        Sfx.setVolumeScale(AudioSettings.getEffectiveSfxScale())
    end
end

function AudioSettings.getVolume(channel)
    if not AudioSettings.isValidChannel(channel) then
        return nil
    end
    return AudioSettings[channel]
end

function AudioSettings.setVolume(channel, value)
    if not AudioSettings.isValidChannel(channel) or not isFiniteNumber(value) then
        return false, AudioSettings.getVolume(channel)
    end
    local quantized = AudioSettings.roundPercent(value)
    local changed = (AudioSettings[channel] ~= quantized)
    AudioSettings[channel] = quantized
    AudioSettings.apply()
    return changed, quantized
end

function AudioSettings.stepVolume(channel, dir, step)
    if not AudioSettings.isValidChannel(channel) then
        return false, nil
    end
    local sign = (dir and dir < 0) and -1 or 1
    local delta = isFiniteNumber(step) and step or AudioSettings.STEP
    local current = AudioSettings[channel] or 1.0
    return AudioSettings.setVolume(channel, current + sign * delta)
end

function AudioSettings.setAll(values)
    values = type(values) == "table" and values or {}
    local function resolve(val, default)
        if isFiniteNumber(val) and val >= 0 and val <= 1 then
            return AudioSettings.roundPercent(val)
        end
        return default
    end
    AudioSettings.master = resolve(values.master, AudioSettings.DEFAULT_MASTER)
    AudioSettings.bgm = resolve(values.bgm, AudioSettings.DEFAULT_BGM)
    AudioSettings.sfx = resolve(values.sfx, AudioSettings.DEFAULT_SFX)
    AudioSettings.apply()
end

function AudioSettings.resetDefaults()
    AudioSettings.master = AudioSettings.DEFAULT_MASTER
    AudioSettings.bgm = AudioSettings.DEFAULT_BGM
    AudioSettings.sfx = AudioSettings.DEFAULT_SFX
    AudioSettings.apply()
end

function AudioSettings.formatPercent(value)
    local clamped = isFiniteNumber(value) and clamp(value, 0, 1) or 0
    return string.format("%d%%", math.floor(clamped * 100 + 0.5))
end

function AudioSettings.serializeSettings(masterOrTable, bgm, sfx)
    local m, b, s
    if type(masterOrTable) == "table" then
        m = masterOrTable.master
        b = masterOrTable.bgm
        s = masterOrTable.sfx
    else
        m, b, s = masterOrTable, bgm, sfx
    end
    m = isFiniteNumber(m) and AudioSettings.roundPercent(m) or AudioSettings.DEFAULT_MASTER
    b = isFiniteNumber(b) and AudioSettings.roundPercent(b) or AudioSettings.DEFAULT_BGM
    s = isFiniteNumber(s) and AudioSettings.roundPercent(s) or AudioSettings.DEFAULT_SFX
    return string.format("master=%.2f\nbgm=%.2f\nsfx=%.2f\n", m, b, s)
end

function AudioSettings.parseSettings(content)
    if type(content) ~= "string" then return nil end
    local parsed = {}
    local foundAny = false
    for line in content:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if AudioSettings.isValidChannel(k) then
            local num = tonumber(v)
            if isFiniteNumber(num) and num >= 0 and num <= 1 then
                parsed[k] = AudioSettings.roundPercent(num)
                foundAny = true
            end
        end
    end
    if not foundAny then return nil end
    return {
        master = parsed.master ~= nil and parsed.master or AudioSettings.DEFAULT_MASTER,
        bgm = parsed.bgm ~= nil and parsed.bgm or AudioSettings.DEFAULT_BGM,
        sfx = parsed.sfx ~= nil and parsed.sfx or AudioSettings.DEFAULT_SFX,
    }
end

function AudioSettings.loadSettings()
    local defaults = {
        master = AudioSettings.DEFAULT_MASTER,
        bgm = AudioSettings.DEFAULT_BGM,
        sfx = AudioSettings.DEFAULT_SFX,
    }
    if not (love and love.filesystem) then
        return defaults
    end
    if love.filesystem.getInfo(AudioSettings.SETTINGS_FILE) then
        local content = love.filesystem.read(AudioSettings.SETTINGS_FILE)
        local parsed = AudioSettings.parseSettings(content)
        if parsed then
            return parsed
        end
    end
    return defaults
end

function AudioSettings.saveSettings()
    if not (love and love.filesystem and love.filesystem.write) then
        return false
    end
    local payload = AudioSettings.serializeSettings(AudioSettings.master, AudioSettings.bgm, AudioSettings.sfx)
    return love.filesystem.write(AudioSettings.SETTINGS_FILE, payload) == true
end

return AudioSettings
