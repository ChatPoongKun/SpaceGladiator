local Display = require("src.core.display")
local I18n = require("src.core.i18n")
local Fonts = require("src.core.fonts")
local AudioSettings = require("src.audio.audio_settings")
local Sfx = require("src.audio.sfx")

local SettingsController = {}
SettingsController.__index = SettingsController

function SettingsController.new(deps)
    return setmetatable({
        deps = deps,
        audioSettingsDirty = false,
        lastSliderSfxTime = -1,
    }, SettingsController)
end

function SettingsController:commitAudioSettings()
    if not self.audioSettingsDirty then return end
    self.audioSettingsDirty = false
    if not AudioSettings.saveSettings() then
        self.deps.getSettingsMenu().subtitle = I18n.t("settings.error.saveAudio")
    end
end

function SettingsController:close()
    self.deps.setConfirmDialog(nil)
    self.deps.setScreen(self.deps.hasShip() and "pause" or "title")
end

function SettingsController:resetSaveData()
    local removedOk = true
    for _, filename in ipairs(self.deps.saveDataFiles or {}) do
        if love.filesystem.getInfo(filename) then
            local ok, removed = pcall(love.filesystem.remove, filename)
            if not ok or not removed then
                removedOk = false
            end
        end
    end
    self.deps.onResetSaveData()
    local settingsMenu = self.deps.getSettingsMenu()
    if removedOk then
        settingsMenu.subtitle = I18n.t("settings.resetDone")
        local backIdx = 1
        for i, btn in ipairs(settingsMenu.buttons or {}) do
            if btn.id == "back" then
                backIdx = i
                break
            end
        end
        self.deps.setSelectedButton(backIdx)
    else
        settingsMenu.subtitle = I18n.t("settings.resetFailed")
        Sfx.play("ui_error")
    end
end

function SettingsController:openResetSaveConfirm()
    self.deps.setConfirmDialog({
        title = I18n.t("settings.resetConfirm.title"),
        message = I18n.t("settings.resetConfirm.message"),
        warning = I18n.t("settings.resetConfirm.warning"),
        selected = 1,
        buttons = {
            {
                label = I18n.t("menu.common.cancel"),
                action = function()
                    self.deps.setConfirmDialog(nil)
                end,
            },
            {
                label = I18n.t("settings.resetConfirm.confirm"),
                danger = true,
                action = function()
                    self.deps.setConfirmDialog(nil)
                    self:resetSaveData()
                end,
            },
        },
    })
end

local function displayModeValue()
    return "< " .. Display.getModeLabel(Display.mode) .. " >"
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

function SettingsController:applyDisplayChange(mode, resW, resH)
    local settingsMenu = self.deps.getSettingsMenu()
    local ok, err = Display.applyMode(mode, resW, resH)
    if not ok then
        settingsMenu.subtitle = err or I18n.t("settings.error.displayMode")
        return
    end
    self.deps.onDisplayResized(love.graphics.getDimensions())
    settingsMenu.subtitle = nil
    if not Display.saveSettings() then
        settingsMenu.subtitle = I18n.t("settings.error.saveDisplay")
    end
end

function SettingsController:changeDisplayMode(dir)
    local nextMode = Display.nextMode(dir)
    self:applyDisplayChange(nextMode, Display.selectedWidth, Display.selectedHeight)
end

function SettingsController:changeResolution(dir)
    if Display.mode == "borderless" then
        self.deps.getSettingsMenu().subtitle = I18n.t("settings.error.borderlessRes")
        return
    end
    local nextRes = Display.nextResolution(dir)
    self:applyDisplayChange(Display.mode, nextRes.w, nextRes.h)
end

function SettingsController:changeLanguage(dir)
    local nextLang = I18n.nextLanguage(dir)
    I18n.setLanguage(nextLang)
    local settingsMenu = self.deps.getSettingsMenu()
    settingsMenu.subtitle = nil
    if not I18n.saveSettings() then
        settingsMenu.subtitle = I18n.t("settings.error.saveLanguage")
    end
end

function SettingsController:changeFont(dir)
    local nextFont = Fonts.nextFont(dir)
    Fonts.setFont(nextFont)
    self.deps.rebuildFonts()
    local settingsMenu = self.deps.getSettingsMenu()
    settingsMenu.subtitle = nil
    if not Fonts.saveSettings() then
        settingsMenu.subtitle = I18n.t("settings.error.saveFont")
    end
end

function SettingsController:playSliderFeedback(force)
    local nowTime = (love and love.timer and love.timer.getTime) and love.timer.getTime() or os.clock()
    if force or self.lastSliderSfxTime < 0 or (nowTime - self.lastSliderSfxTime) >= 0.07 then
        self.lastSliderSfxTime = nowTime
        Sfx.play("ui_click")
    end
end

function SettingsController:applyVolumeStep(channel, dir)
    local changed = AudioSettings.stepVolume(channel, dir)
    local settingsMenu = self.deps.getSettingsMenu()
    settingsMenu.subtitle = nil
    if changed then
        if not AudioSettings.saveSettings() then
            settingsMenu.subtitle = I18n.t("settings.error.saveAudio")
        end
        self:playSliderFeedback(true)
    end
end

function SettingsController:applyVolumeRatio(channel, ratio)
    local changed = AudioSettings.setVolume(channel, ratio)
    self.deps.getSettingsMenu().subtitle = nil
    if changed then
        self.audioSettingsDirty = true
        self:playSliderFeedback(false)
    end
end

function SettingsController:buildButtons(fromTitle)
    local buttons = {
        {
            label = function() return I18n.t("settings.displayMode") end,
            value = displayModeValue,
            action = function() self:changeDisplayMode(1) end,
            onLeft = function() self:changeDisplayMode(-1) end,
            onRight = function() self:changeDisplayMode(1) end,
        },
        {
            label = function() return I18n.t("settings.resolution") end,
            value = resolutionValue,
            action = function() self:changeResolution(1) end,
            onLeft = function() self:changeResolution(-1) end,
            onRight = function() self:changeResolution(1) end,
        },
        {
            label = function() return I18n.t("settings.language") end,
            value = languageValue,
            action = function() self:changeLanguage(1) end,
            onLeft = function() self:changeLanguage(-1) end,
            onRight = function() self:changeLanguage(1) end,
        },
        {
            label = function() return I18n.t("settings.font") end,
            value = fontValue,
            action = function() self:changeFont(1) end,
            onLeft = function() self:changeFont(-1) end,
            onRight = function() self:changeFont(1) end,
        },
        {
            id = "masterVolume",
            slider = true,
            dividerBefore = true,
            label = function() return I18n.t("settings.masterVolume") end,
            value = function() return AudioSettings.formatPercent(AudioSettings.master) end,
            sliderValue = function() return AudioSettings.master end,
            onSliderChange = function(ratio) self:applyVolumeRatio("master", ratio) end,
            onLeft = function() self:applyVolumeStep("master", -1) end,
            onRight = function() self:applyVolumeStep("master", 1) end,
            action = function() end,
        },
        {
            id = "bgmVolume",
            slider = true,
            label = function() return I18n.t("settings.bgmVolume") end,
            value = function() return AudioSettings.formatPercent(AudioSettings.bgm) end,
            sliderValue = function() return AudioSettings.bgm end,
            dimmed = function() return AudioSettings.master <= 0 end,
            onSliderChange = function(ratio) self:applyVolumeRatio("bgm", ratio) end,
            onLeft = function() self:applyVolumeStep("bgm", -1) end,
            onRight = function() self:applyVolumeStep("bgm", 1) end,
            action = function() end,
        },
        {
            id = "sfxVolume",
            slider = true,
            label = function() return I18n.t("settings.sfxVolume") end,
            value = function() return AudioSettings.formatPercent(AudioSettings.sfx) end,
            sliderValue = function() return AudioSettings.sfx end,
            dimmed = function() return AudioSettings.master <= 0 end,
            onSliderChange = function(ratio) self:applyVolumeRatio("sfx", ratio) end,
            onLeft = function() self:applyVolumeStep("sfx", -1) end,
            onRight = function() self:applyVolumeStep("sfx", 1) end,
            action = function() end,
        },
        {
            id = "back",
            label = function() return I18n.t("menu.common.back") end,
            compact = true,
            align = "right",
            dividerBefore = true,
            action = function() self:close() end,
        },
    }
    if fromTitle then
        buttons[#buttons + 1] = {
            label = function() return I18n.t("settings.resetSave") end,
            small = true,
            align = "left",
            sameRow = true,
            danger = true,
            action = function() self:openResetSaveConfirm() end,
        }
    end
    return buttons
end

function SettingsController:open()
    self.deps.setConfirmDialog(nil)
    local settingsMenu = self.deps.getSettingsMenu()
    settingsMenu.subtitle = nil
    settingsMenu.buttons = self:buildButtons(not self.deps.hasShip())
    self.deps.setScreen("settings")
end

return SettingsController
