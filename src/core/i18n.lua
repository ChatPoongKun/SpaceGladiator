-- Lightweight EN/KO localization manager and persistent language settings.
-- Pure-Lua safe (guards love.filesystem so headless unit tests run cleanly).

local I18n = {}

I18n.LANGUAGES = { "en", "ko" }
I18n.DEFAULT_LANGUAGE = "en"
I18n.SETTINGS_FILE = "language_settings.txt"
I18n.LANGUAGE_LABELS = {
    en = "English",
    ko = "한국어",
}

I18n.language = I18n.DEFAULT_LANGUAGE

local STRINGS = {
    en = {
        -- Title & Common Menus
        ["menu.title.launch"] = "LAUNCH",
        ["menu.title.armory"] = "ARMORY",
        ["menu.title.anomaly"] = "ANOMALY",
        ["menu.title.settings"] = "SETTINGS",
        ["menu.title.exit"] = "EXIT",

        ["menu.pause.title"] = "PAUSED",
        ["menu.pause.resume"] = "Resume",
        ["menu.pause.settings"] = "Settings",
        ["menu.pause.abandon"] = "Abandon Run",
        ["menu.pause.quitToTitle"] = "Return to Title",

        ["menu.anomaly.title"] = "ANOMALY",
        ["menu.anomaly.subtitle"] = "Coming soon.",

        ["menu.common.back"] = "Back",
        ["menu.common.confirm"] = "Confirm",
        ["menu.common.cancel"] = "Cancel",

        ["confirm.defaultTitle"] = "Warning",

        -- Settings
        ["settings.title"] = "SETTINGS",
        ["settings.displayMode"] = "Display Mode",
        ["settings.displayMode.windowed"] = "Windowed",
        ["settings.displayMode.borderless"] = "Borderless",
        ["settings.displayMode.fullscreen"] = "Fullscreen",
        ["settings.resolution"] = "Resolution",
        ["settings.resolutionAuto"] = "%s (Auto)",
        ["settings.language"] = "Language",
        ["settings.font"] = "Font",
        ["settings.font.drift"] = "Noto Sans",
        ["settings.font.april16_promise"] = "April 16 Promise (Default)",
        ["settings.font.pretendard"] = "Pretendard",
        ["settings.masterVolume"] = "Master Volume",
        ["settings.bgmVolume"] = "BGM Volume",
        ["settings.sfxVolume"] = "SFX Volume",
        ["settings.resetSave"] = "Reset Save Data",
        ["settings.resetConfirm.title"] = "Reset Save Data",
        ["settings.resetConfirm.message"] = "Reset all saved progression data?",
        ["settings.resetConfirm.warning"] = "This action cannot be undone.",
        ["settings.resetConfirm.confirm"] = "Reset",
        ["settings.resetDone"] = "Save data has been reset.",
        ["settings.resetFailed"] = "Could not reset save data.",
        ["settings.error.displayMode"] = "Could not change display mode.",
        ["settings.error.saveDisplay"] = "Could not save display settings.",
        ["settings.error.borderlessRes"] = "Borderless uses the monitor's native resolution.",
        ["settings.error.saveLanguage"] = "Could not save language settings.",
        ["settings.error.saveFont"] = "Could not save font settings.",
        ["settings.error.saveAudio"] = "Could not save audio settings.",

        -- Pause / Game Over / Results / Stage Summary
        ["unfocused.title"] = "PAUSED",
        ["unfocused.subtitle"] = "Return to the game window to resume combat.",
        ["gameOver.subtitle"] = "Ship Destroyed",
        ["results.title"] = "COMBAT RESULTS",
        ["results.abandoned"] = "Run Abandoned",
        ["results.destroyed"] = "Ship Destroyed",
        ["results.watchHighlight"] = "Watch Highlight",
        ["results.gladiatorPoints"] = "Gladiator Points",
        ["results.combatScore"] = "Combat Score",
        ["results.enemiesDestroyed"] = "Enemies Destroyed",
        ["results.missileDodge"] = "Missile Dodge",
        ["results.aerobatics"] = "Aerobatics",
        ["results.feverTime"] = "Fever Time",
        ["results.maxFeverTime"] = "Max Fever Duration",
        ["results.damageTaken"] = "Damage Taken",
        ["results.shieldLost"] = "Shield Lost",
        ["results.armorLost"] = "Armor Lost",
        ["results.kills"] = "Hostiles Eliminated",
        ["results.bossKills"] = "Bosses Defeated",
        ["results.accuracy"] = "Accuracy",
        ["results.countPoints"] = "%d · %d pts",
        ["results.pointsValue"] = "%d pts",
        ["results.pointsDelta"] = "+%d pts",
        ["results.seconds"] = "%.1fs",
        ["results.unitCount"] = "%d",

        ["summary.title"] = "STAGE %02d SUMMARY",
        ["summary.reason.boss"] = "Boss Defeated",
        ["summary.reason.cleared"] = "All Hostiles Cleared",
        ["summary.reason.default"] = "Stage Clear",
        ["summary.feverBonus"] = "Fever Bonus",
        ["summary.basePoints"] = "Base Gladiator Points",
        ["summary.accuracyModifier"] = "Accuracy Bonus",
        ["summary.noShots"] = "No Shots",
        ["summary.noShotsValue"] = "No Shots (x1.00)",
        ["summary.stageBonus"] = "Stage Bonus",
        ["summary.totalMultiplier"] = "Total Multiplier",
        ["summary.earnedPoints"] = "Gladiator Points Earned",
        ["summary.totalPoints"] = "Total Gladiator Points",
        ["summary.goWarpGate"] = "Proceed to Warp Gate",

        -- Warp Select & Stage Clear
        ["warp.selectPrompt"] = "WARP GATES OPEN · FLY TO A BOUNDARY GATE FOR YOUR REWARD",
        ["warp.bossWarning"] = "WARNING · CAPITAL BOSS SIGNATURE DETECTED AHEAD",
        ["stageClear.reason.boss"] = "Boss Defeated · Proceeding to Settlement",
        ["stageClear.reason.cleared"] = "All Hostiles Cleared · Proceeding to Settlement",
        ["stageClear.reason.default"] = "Stage Clear · Proceeding to Settlement",

        -- Replay & Export
        ["replay.btn.pause"] = "Pause (SPACE)",
        ["replay.btn.play"] = "Play (SPACE)",
        ["replay.btn.restart"] = "Replay (R)",
        ["replay.btn.exporting"] = "Exporting %d%%",
        ["replay.btn.export"] = "Export MP4 (E)",
        ["replay.btn.back"] = "Results (ESC)",
        ["replay.export.cancelled"] = "Cancelled",
        ["replay.export.exportCancelled"] = "Export cancelled",
        ["replay.export.preparing"] = "Preparing MP4 encoding...",
        ["replay.export.encoding"] = "Encoding MP4...",
        ["replay.export.startFailed"] = "Failed to start MP4 export",
        ["replay.export.saved"] = "Saved: %s",
        ["replay.export.err.noClip"] = "No highlight data to export.",
        ["replay.export.err.noFfmpeg"] = "FFmpeg not found. Please install ffmpeg on PATH.",
        ["replay.export.err.audioTemp"] = "Failed to create temporary audio file: %s",
        ["replay.export.err.ffmpegStart"] = "Could not start FFmpeg process.",
        ["replay.export.err.ffmpegPipe"] = "Pipe error occurred during FFmpeg encoding.",

        -- Inventory / Loadout Validation
        ["inventory.booster"] = "Booster",
        ["inventory.weaponFallback"] = "Weapon",
        ["inventory.warn.lockedChassis"] = "This chassis is locked.",
        ["inventory.warn.missingPrimary"] = "At least 1 Primary Weapon module is required.",
        ["inventory.warn.missingThruster"] = "At least 1 Thruster module is required.",
        ["inventory.warn.missingGenerator"] = "At least 1 Generator module is required.",
        ["inventory.warn.overweight"] = "Insufficient thrust (%d) for total mass (%d).",
        ["inventory.warn.overloadBlocked"] = "Weight overload blocks sortie (Mass %dt / Max %dt, +%d%%).",
        ["inventory.warn.weaponBattery"] = "%s single-shot energy (%s) exceeds Capacitor (%s).",
        ["inventory.warn.boostBattery"] = "Max boost (%.2fs) energy (%s) exceeds Capacitor (%s).",

        -- Armory UI
        ["armory.title"] = "SHIP ASSEMBLY",
        ["armory.btn.starter"] = "Starter Set",
        ["armory.btn.saveExit"] = "Save & Exit",
        ["armory.btn.cannotSortie"] = "Cannot Sortie",
        ["armory.status.required"] = "REQUIRED",
        ["armory.status.none"] = "NONE",
        ["armory.brief.locked"] = "Locked chassis",
        ["armory.brief.empty"] = "Empty hardpoint · Click to mount a module",
        ["armory.parts.unitsCount"] = "%d UNITS",
        ["armory.parts.unequip"] = "Unequip",
        ["armory.parts.empty"] = "Empty",
        ["armory.parts.noSecondary"] = "No secondary weapon modules available",
        ["armory.parts.noSecondarySub"] = "Secondary gear planned · Optional for sortie",
        ["armory.parts.noCategory"] = "No modules available",
        ["armory.parts.noCategorySub"] = "Modules for this category are in development",
        ["armory.spec.compareTag"] = "COMPARE // [%s]",
        ["armory.spec.noPart"] = "No module specifications to display.",
        ["armory.spec.toggleFull"] = "[TAB] Full",
        ["armory.spec.toggleBrief"] = "[TAB] Brief",
        ["armory.guide.equip"] = "Mount",
        ["armory.guide.back"] = "Back",
        ["armory.guide.spec"] = "Specs",
        ["armory.guide.openSlot"] = "Open Slot",
        ["armory.guide.unequip"] = "Unequip",
        ["armory.guide.exit"] = "Exit",
        ["armory.guide.techTree"] = "Tech Tree",
        ["armory.guide.assembly"] = "Assembly",
        ["armory.tab.assembly"] = "ASSEMBLY",
        ["armory.tab.techTree"] = "TECH TREE",
        ["armory.modal.title"] = "Cannot sortie with current loadout",
        ["armory.modal.stay"] = "Continue Assembly",
        ["armory.modal.revertExit"] = "Revert & Exit",
        ["armory.mass.penaltyLabel"] = "OVERLOAD PENALTY",
        ["armory.mass.penaltyBlocked"] = "%s · BLOCKED",

        -- Tech Tree UI (Mockup)
        ["techTree.status.unlocked"] = "UNLOCKED",
        ["techTree.status.available"] = "AVAILABLE",
        ["techTree.status.locked"] = "LOCKED",
        ["techTree.scope.chassis"] = "CHASSIS",
        ["techTree.scope.account"] = "ACCOUNT",
        ["techTree.type.module"] = "MODULE",
        ["techTree.type.rig"] = "RIG",
        ["techTree.type.upgrade"] = "UPGRADE",
        ["techTree.cat.any"] = "ALL",
        ["techTree.cat.weapon"] = "WEAPONS",
        ["techTree.cat.primary_weapon"] = "PRIMARY",
        ["techTree.cat.secondary_weapon"] = "SECONDARY",
        ["techTree.cat.defense"] = "DEFENSE",
        ["techTree.cat.thruster"] = "THRUSTER",
        ["techTree.cat.generator"] = "GENERATOR",
        ["techTree.prereq.heading"] = "PREREQUISITES",
        ["techTree.prereq.andBadge"] = "ALL AND",
        ["techTree.hold.unlock"] = "HOLD LMB (1.0s) TO UNLOCK",
        ["techTree.hold.unassign"] = "HOLD LMB (1.0s) TO UNASSIGN",
        ["techTree.hold.blockedChild"] = "Unlock dependents must be unassigned first",
        ["techTree.hold.locked"] = "Unlock all prerequisites first",
        ["techTree.hold.start"] = "Chassis Core Node",
        ["techTree.mockup.badge"] = "MOCKUP · UNLIMITED",
        ["techTree.dummy.name"] = "NODE // %s",
        ["techTree.dummy.spec"] = "Specification under planning. (Mockup placeholder text)",
        ["techTree.dummy.emptyTree"] = "Tech tree data in preparation. (Mockup preview)",
        ["techTree.guide.hold"] = "Hold: Unlock/Undo",
        ["techTree.guide.pan"] = "Pan",
        ["techTree.guide.zoom"] = "Zoom",
        ["techTree.guide.fit"] = "Fit",
        ["techTree.spec.rigTarget"] = "Compatible",
        ["techTree.spec.unlocks"] = "UNLOCKS",

        -- Part Spec Rows
        ["spec.part.weightSlot"] = "Mass",
        ["spec.part.weightSlotVal"] = "%d t",
        ["spec.part.enCost"] = "Energy Cost",
        ["spec.part.scatterError"] = "Scatter %s",
        ["spec.part.accuracyPct"] = "Accuracy %d%% (Spread %s%%)",
        ["spec.part.accuracy100"] = "Accuracy 100%% (Spread 0%%)",
        ["spec.part.dmg"] = "Damage",
        ["spec.part.tick"] = "Tick",
        ["spec.part.dur"] = "Duration",
        ["spec.part.fireInterval"] = "Fire Interval",
        ["spec.part.beams"] = "Beams",
        ["spec.part.shotsCount"] = "%d",
        ["spec.part.accuracySpread"] = "Accuracy / Spread",
        ["spec.part.bursts"] = "Bursts",
        ["spec.part.burstVal"] = "%d-burst",
        ["spec.part.projSpeed"] = "Proj. Speed",
        ["spec.part.range"] = "Range",
        ["spec.part.blastRadius"] = "Blast Radius",
        ["spec.part.shots"] = "Shots",
        ["spec.part.rangeAcc"] = " / Accuracy",
        ["spec.part.delayNeg"] = "Delay -%s%%",
        ["spec.part.delayPos"] = "Delay +%s%%",
        ["spec.part.delayBase"] = "Delay Base",
        ["spec.part.shieldCap"] = "Shield Capacity",
        ["spec.part.shieldRegen"] = "Shield Regen",
        ["spec.part.delay"] = "Delay",
        ["spec.part.regenDrain"] = "Regen Drain",
        ["spec.part.armorCap"] = "Armor Capacity",
        ["spec.part.contDrain"] = "Continuous Drain",
        ["spec.part.cruise"] = "Cruise",
        ["spec.part.boostThrust"] = "Boost Thrust",
        ["spec.part.boostDur"] = "Boost Duration",
        ["spec.part.turnSpeed"] = "Turn Rate",
        ["spec.part.brake"] = "Decel Rate",
        ["spec.part.accel"] = "Accel",
        ["spec.part.boost"] = "Boost",
        ["spec.part.maxEnergy"] = "Max Energy",
        ["spec.part.enRecharge"] = "Energy Recharge",
        ["spec.part.chargeTime"] = "Charge Time",
        ["spec.part.pierce"] = "Pierce",
        ["spec.part.ammoCap"] = "Stockpile",
        ["spec.part.ammoRecharge"] = "Recharge",
        ["spec.part.empDuration"] = "EMP Disable",
        ["spec.part.droneCount"] = "Drones",
        ["spec.part.droneArmor"] = "Drone Armor",
        ["spec.part.droneSpawnInterval"] = "Deploy Interval",
        ["spec.part.decoyDuration"] = "Decoy Duration",
        ["spec.part.decoyArmor"] = "Decoy Armor",
        ["spec.part.decoyDamage"] = "Decoy Damage",
        ["spec.part.decoyDamageVal"] = "Primary %s%%",
        ["spec.part.hullCap"] = "Hull Bonus",
        ["spec.part.dmgReduction"] = "Dmg Reduction",
        ["spec.part.dmgRecovery"] = "Dmg Recovery",
        ["spec.part.hullArmorRegen"] = "Hull Hit Regen",
        ["spec.part.boostShieldRegen"] = "Boost Shield",
        ["spec.part.phaseDist"] = "Phase Blink",
        ["spec.part.flameDmg"] = "Flame Burn",
        ["spec.part.boostDisabled"] = "Boost",
        ["spec.part.disabledVal"] = "Disabled",
        ["spec.part.decelEnergy"] = "Decel Energy",
        ["spec.part.overdriveDur"] = "Overdrive",
        ["spec.part.batteryReserve"] = "Power Reserve",
        ["spec.part.passiveDrain"] = "Passive Drain",
        ["spec.part.interceptBullets"] = "Bullet Intercept",
        ["spec.part.interceptBulletsVal"] = "Enabled",

        -- Ship Spec Sections & Rows (Armory + Inventory)
        ["spec.sec.defenseFull"] = "DEFENSE PERFORMANCE",
        ["spec.sec.firepowerFull"] = "FIREPOWER",
        ["spec.sec.mobilityFull"] = "MOBILITY",
        ["spec.sec.energyFull"] = "ENERGY & REACTOR",
        ["spec.sec.defenseShort"] = "DEFENSE",
        ["spec.sec.firepowerShort"] = "FIREPOWER",
        ["spec.sec.mobilityShort"] = "MOBILITY",
        ["spec.sec.energyShort"] = "ENERGY",

        ["spec.row.hull"] = "Hull",
        ["spec.row.armor"] = "Armor",
        ["spec.row.shield"] = "Pulse Shield",
        ["spec.row.shieldRegen"] = "Shield Regen",
        ["spec.row.shieldDelay"] = "Regen Delay",
        ["spec.row.weapons"] = "Active Weapons",
        ["spec.row.fireRate"] = "Fire Rate",
        ["spec.row.maxDps"] = "Max DPS",
        ["spec.row.weaponPeakEn"] = "Shot Peak Cost",
        ["spec.row.cruiseSpeed"] = "Cruise Speed",
        ["spec.row.boostSpeed"] = "Boost Speed",
        ["spec.row.boostDuration"] = "Boost Time",
        ["spec.row.turnSpeed"] = "Turn Rate",
        ["spec.row.brake"] = "Decel Rate",
        ["spec.row.thrust"] = "Thrust",
        ["spec.row.maxEnergy"] = "Max Energy",
        ["spec.row.netSupply"] = "Net Supply",
        ["spec.row.boostCost"] = "Boost Drain",

        -- Inventory UI
        ["inv.title"] = "LOADOUT & RIGS",
        ["inv.readOnlyNote"] = "Modules locked in combat (Armory only)",
        ["inv.returnBattle"] = "Return to Battle",
        ["inv.unequipped"] = "No module mounted",
        ["inv.empty"] = "EMPTY",
        ["inv.selectedSockets"] = "SELECTED MODULE SOCKETS",
        ["inv.rigBayTag"] = "SOCKET TUNING",
        ["inv.socketUsage"] = "Mass %dt · %d/%d sockets used",
        ["inv.noSockets"] = "This module has no rig sockets.",
        ["inv.socketNum"] = "Socket %d · %s",
        ["inv.socketRemove"] = "Remove",
        ["inv.socketEmpty"] = "Socket %d  //  Empty",
        ["inv.emptySlotPrompt"] = "Empty hardpoint slot. Select a mounted module.",
        ["inv.heldRigsHeader"] = "HELD RIGS",
        ["inv.heldRigsCount"] = "%d held",
        ["inv.heldRigsHint"] = "Compatible rigs listed first · Scroll & click to mount",
        ["inv.noRigs"] = "No rigs in storage",
        ["inv.noRigsHint"] = "Right-click a socketed rig or click Remove to retrieve it",
        ["inv.noCompatRigs"] = "No compatible rigs for this module",
        ["inv.mountRig"] = "Mount",
        ["inv.incompatibleRig"] = "N/A",
        ["inv.filterAll"] = "ALL %d",
        ["inv.filterCompat"] = "FIT %d",
        ["inv.overloadFooter"] = "OVERLOAD: %d%% (%d%% module penalty)",
        ["inv.guide.selectMount"] = "Select / Mount",
        ["inv.guide.unequip"] = "Remove Rig",
        ["inv.guide.scroll"] = "Scroll Rigs",
        ["inv.guide.close"] = "Close",
        ["inv.msg.default"] = "Select a mounted module and socket rigs from your inventory.",
        ["inv.msg.removed"] = "Removed %s from socket.",
        ["inv.msg.selectSocketModule"] = "Select a mounted module with sockets first.",
        ["inv.msg.equipped"] = "Mounted %s into socket.",
        ["inv.msg.incompatible"] = "%s is not compatible with the selected module.",
        ["inv.rigFallback"] = "Rig",

        -- Bosses & Boss HUD
        ["boss.hud.warningBanner"] = "WARNING  //  HOSTILE CAPITAL SIGNATURE DETECTED",
        ["boss.status.overloaded"] = "OVERLOAD",
        ["boss.status.destroyed"] = "DOWN",

        ["boss.dreadnought.subtitle"] = "Modular Heavy-Armored Flagship",
        ["boss.dreadnought.core"] = "Central Core",
        ["boss.dreadnought.prow"] = "Prow Armor",
        ["boss.dreadnought.stern"] = "Stern Thrusters",
        ["boss.dreadnought.part.port_rail"] = "Port Rail",
        ["boss.dreadnought.part.starboard_mortar"] = "Stbd Mortar",
        ["boss.dreadnought.part.dorsal_hangar"] = "Dorsal Bay",
        ["boss.dreadnought.part.ventral_aegis"] = "Bow Aegis",
        ["boss.dreadnought.state.overdrive"] = "OVERDRIVE · ALL BATTERIES",
        ["boss.dreadnought.state.phase2"] = "SPINAL OPEN · HULL BREACHED",
        ["boss.dreadnought.state.aegisUp"] = "AEGIS SHIELD ACTIVE",
        ["boss.dreadnought.state.coreExposed"] = "AEGIS DOWN · CORE EXPOSED",

        ["boss.ouroboros.subtitle"] = "Dimensional Rift Leviathan",
        ["boss.ouroboros.head"] = "Head",
        ["boss.ouroboros.node"] = "Node %d",
        ["boss.ouroboros.state.cruise"] = "RIFT SALVO",
        ["boss.ouroboros.state.lunge"] = "RIFT BREACH",
        ["boss.ouroboros.state.ambush"] = "SUBSPACE AMBUSH",
        ["boss.ouroboros.state.maw"] = "ABYSSAL MAW",

        ["boss.citadel.subtitle"] = "Modular Tri-Split Fortress Core",
        ["boss.citadel.core"] = "Singularity Core",
        ["boss.citadel.sector1"] = "Alpha Sector",
        ["boss.citadel.sector2"] = "Beta Sector",
        ["boss.citadel.sector3"] = "Gamma Sector",
        ["boss.citadel.state.citadel"] = "CITADEL FORM · INNER CORRIDOR",
        ["boss.citadel.state.splitting"] = "TRI-SPLIT DEPLOYING",
        ["boss.citadel.state.split"] = "SPLIT FORMATION · BARRIER",
        ["boss.citadel.state.combining"] = "RECOMBINING CITADEL",
    },

    ko = {
        -- Title & Common Menus
        ["menu.title.launch"] = "출격",
        ["menu.title.armory"] = "아머리",
        ["menu.title.anomaly"] = "어노말리",
        ["menu.title.settings"] = "설정",
        ["menu.title.exit"] = "게임 종료",

        ["menu.pause.title"] = "일시정지",
        ["menu.pause.resume"] = "계속하기",
        ["menu.pause.settings"] = "설정",
        ["menu.pause.abandon"] = "포기하기",
        ["menu.pause.quitToTitle"] = "타이틀로 나가기",

        ["menu.anomaly.title"] = "어노말리",
        ["menu.anomaly.subtitle"] = "준비 중입니다.",

        ["menu.common.back"] = "뒤로",
        ["menu.common.confirm"] = "확인",
        ["menu.common.cancel"] = "취소",

        ["confirm.defaultTitle"] = "경고",

        -- Settings
        ["settings.title"] = "설정",
        ["settings.displayMode"] = "화면 모드",
        ["settings.displayMode.windowed"] = "창모드",
        ["settings.displayMode.borderless"] = "전체창모드",
        ["settings.displayMode.fullscreen"] = "전체화면",
        ["settings.resolution"] = "해상도",
        ["settings.resolutionAuto"] = "%s (자동)",
        ["settings.language"] = "언어",
        ["settings.font"] = "폰트",
        ["settings.font.drift"] = "노토산스",
        ["settings.font.april16_promise"] = "사월십육일 약속 (기본)",
        ["settings.font.pretendard"] = "프리텐다드",
        ["settings.masterVolume"] = "전체 음량",
        ["settings.bgmVolume"] = "BGM 음량",
        ["settings.sfxVolume"] = "효과음 음량",
        ["settings.resetSave"] = "저장 데이터 초기화",
        ["settings.resetConfirm.title"] = "저장 데이터 초기화",
        ["settings.resetConfirm.message"] = "정말로 모든 데이터를 초기화하시겠습니까?",
        ["settings.resetConfirm.warning"] = "초기화된 데이터는 되돌릴 수 없습니다.",
        ["settings.resetConfirm.confirm"] = "초기화",
        ["settings.resetDone"] = "저장 데이터가 초기화되었습니다.",
        ["settings.resetFailed"] = "저장 데이터를 초기화할 수 없습니다.",
        ["settings.error.displayMode"] = "화면 모드를 변경할 수 없습니다.",
        ["settings.error.saveDisplay"] = "화면 설정을 저장할 수 없습니다.",
        ["settings.error.borderlessRes"] = "전체창모드는 모니터 기본 해상도를 사용합니다.",
        ["settings.error.saveLanguage"] = "언어 설정을 저장할 수 없습니다.",
        ["settings.error.saveFont"] = "폰트 설정을 저장할 수 없습니다.",
        ["settings.error.saveAudio"] = "오디오 설정을 저장할 수 없습니다.",

        -- Pause / Game Over / Results / Stage Summary
        ["unfocused.title"] = "일시정지",
        ["unfocused.subtitle"] = "게임 창으로 돌아오면 전투를 계속합니다.",
        ["gameOver.subtitle"] = "기체 파괴",
        ["results.title"] = "전투 정산",
        ["results.abandoned"] = "전투 포기",
        ["results.destroyed"] = "기체 파괴",
        ["results.watchHighlight"] = "하이라이트 보기",
        ["results.gladiatorPoints"] = "글레디에이터 포인트",
        ["results.combatScore"] = "컴뱃 스코어",
        ["results.enemiesDestroyed"] = "적 파괴",
        ["results.missileDodge"] = "미사일 회피",
        ["results.aerobatics"] = "곡예비행",
        ["results.feverTime"] = "피버타임 유지시간",
        ["results.maxFeverTime"] = "피버타임 최대 지속시간",
        ["results.damageTaken"] = "입은 피해",
        ["results.shieldLost"] = "실드 손실",
        ["results.armorLost"] = "장갑 손실",
        ["results.kills"] = "격추한 적",
        ["results.bossKills"] = "보스 격파",
        ["results.accuracy"] = "명중률",
        ["results.countPoints"] = "%d회 · %d점",
        ["results.pointsValue"] = "%d점",
        ["results.pointsDelta"] = "+%d점",
        ["results.seconds"] = "%.1f초",
        ["results.unitCount"] = "%d기",

        ["summary.title"] = "STAGE %02d 정산",
        ["summary.reason.boss"] = "보스 격파 완료",
        ["summary.reason.cleared"] = "모든 적 섬멸 완료",
        ["summary.reason.default"] = "스테이지 클리어",
        ["summary.feverBonus"] = "피버 보너스",
        ["summary.basePoints"] = "기본 글레디에이터 포인트",
        ["summary.accuracyModifier"] = "명중률 보정",
        ["summary.noShots"] = "사격 없음",
        ["summary.noShotsValue"] = "사격 없음 (x1.00)",
        ["summary.stageBonus"] = "스테이지 보너스",
        ["summary.totalMultiplier"] = "총 정산 배율",
        ["summary.earnedPoints"] = "획득 글레디에이터 포인트",
        ["summary.totalPoints"] = "누적 글레디에이터 포인트",
        ["summary.goWarpGate"] = "워프 게이트로 이동",

        -- Warp Select & Stage Clear
        ["warp.selectPrompt"] = "다음 스테이지 워프 개방 · 원하는 보상의 경계로 비행하세요",
        ["warp.bossWarning"] = "경고 · 다음 구역에 거대 보스 출현 감지",
        ["stageClear.reason.boss"] = "보스 격파 완료 · 스테이지 정산으로 이동합니다",
        ["stageClear.reason.cleared"] = "모든 적 섬멸 완료 · 스테이지 정산으로 이동합니다",
        ["stageClear.reason.default"] = "스테이지 클리어 · 스테이지 정산으로 이동합니다",

        -- Replay & Export
        ["replay.btn.pause"] = "일시정지 (SPACE)",
        ["replay.btn.play"] = "재생 (SPACE)",
        ["replay.btn.restart"] = "다시 보기 (R)",
        ["replay.btn.exporting"] = "내보내는 중 %d%%",
        ["replay.btn.export"] = "MP4 내보내기 (E)",
        ["replay.btn.back"] = "정산으로 (ESC)",
        ["replay.export.cancelled"] = "취소됨",
        ["replay.export.exportCancelled"] = "내보내기 취소됨",
        ["replay.export.preparing"] = "MP4 인코딩 준비 중...",
        ["replay.export.encoding"] = "MP4 인코딩 중...",
        ["replay.export.startFailed"] = "MP4 내보내기 시작 실패",
        ["replay.export.saved"] = "저장 완료: %s",
        ["replay.export.err.noClip"] = "내보낼 하이라이트 데이터가 없습니다.",
        ["replay.export.err.noFfmpeg"] = "FFmpeg를 찾을 수 없습니다. PATH에 ffmpeg를 설치해 주세요.",
        ["replay.export.err.audioTemp"] = "오디오 임시 파일 생성 실패: %s",
        ["replay.export.err.ffmpegStart"] = "FFmpeg 프로세스를 시작할 수 없습니다.",
        ["replay.export.err.ffmpegPipe"] = "FFmpeg 인코딩 중 파이프 오류가 발생했습니다.",

        -- Inventory / Loadout Validation
        ["inventory.booster"] = "부스터",
        ["inventory.weaponFallback"] = "무기",
        ["inventory.warn.lockedChassis"] = "해금되지 않은 섀시입니다.",
        ["inventory.warn.missingPrimary"] = "주무기 모듈을 최소 1개 이상 장착해야 합니다.",
        ["inventory.warn.missingThruster"] = "추진기 모듈을 최소 1개 이상 장착해야 합니다.",
        ["inventory.warn.missingGenerator"] = "제너레이터 모듈을 최소 1개 이상 장착해야 합니다.",
        ["inventory.warn.overweight"] = "추진력(%d)이 부족하여 이동할 수 없습니다. (총 무게: %d)",
        ["inventory.warn.overloadBlocked"] = "과적으로 인해 출격할 수 없습니다. (총 무게 %dt / 한계 %dt, 과적 %d%%)",
        ["inventory.warn.weaponBattery"] = "%s의 1회 발사 에너지(%s)가 배터리 총량(%s)을 초과했습니다.",
        ["inventory.warn.boostBattery"] = "부스터 최대 지속(%.2fs) 필요 에너지(%s)가 배터리 총량(%s)을 초과했습니다.",

        -- Armory UI
        ["armory.title"] = "기체 조립",
        ["armory.btn.starter"] = "기본 세팅",
        ["armory.btn.saveExit"] = "저장 후 나가기",
        ["armory.btn.cannotSortie"] = "출격 불가",
        ["armory.status.required"] = "필수 · 미장착",
        ["armory.status.none"] = "빈 슬롯",
        ["armory.brief.locked"] = "해금되지 않은 섀시입니다",
        ["armory.brief.empty"] = "비어 있는 하드포인트입니다 · 클릭하여 모듈 장착",
        ["armory.parts.unitsCount"] = "%d종",
        ["armory.parts.unequip"] = "장착 해제",
        ["armory.parts.empty"] = "비어 있음",
        ["armory.parts.noSecondary"] = "장착 가능한 보조무기 모듈이 없습니다",
        ["armory.parts.noSecondarySub"] = "전투 보조 장비 추가 예정 · 비워두고 출격 가능",
        ["armory.parts.noCategory"] = "장착 가능한 모듈이 없습니다",
        ["armory.parts.noCategorySub"] = "해당 슬롯 카테고리의 모듈이 준비 중입니다",
        ["armory.spec.compareTag"] = "비교 // [%s]",
        ["armory.spec.noPart"] = "표시할 모듈 제원이 없습니다.",
        ["armory.spec.toggleFull"] = "[TAB] 전체",
        ["armory.spec.toggleBrief"] = "[TAB] 요약",
        ["armory.guide.equip"] = "장착",
        ["armory.guide.back"] = "뒤로",
        ["armory.guide.spec"] = "제원",
        ["armory.guide.openSlot"] = "슬롯 열기",
        ["armory.guide.unequip"] = "해제",
        ["armory.guide.exit"] = "나가기",
        ["armory.guide.techTree"] = "테크트리",
        ["armory.guide.assembly"] = "기체 조립",
        ["armory.tab.assembly"] = "기체 조립",
        ["armory.tab.techTree"] = "테크트리",
        ["armory.modal.title"] = "이대로는 출격할 수 없습니다",
        ["armory.modal.stay"] = "계속 조립",
        ["armory.modal.revertExit"] = "이전 세팅 복원 후 나가기",
        ["armory.mass.penaltyLabel"] = "과적 패널티",
        ["armory.mass.penaltyBlocked"] = "%s · 출격 불가",

        -- Tech Tree UI (Mockup)
        ["techTree.status.unlocked"] = "해금 완료",
        ["techTree.status.available"] = "해금 가능",
        ["techTree.status.locked"] = "잠금",
        ["techTree.scope.chassis"] = "섀시 귀속",
        ["techTree.scope.account"] = "계정 공용",
        ["techTree.type.module"] = "모듈 해금",
        ["techTree.type.rig"] = "리그 해금",
        ["techTree.type.upgrade"] = "강화",
        ["techTree.cat.any"] = "공용",
        ["techTree.cat.weapon"] = "무기 공용",
        ["techTree.cat.primary_weapon"] = "주무기",
        ["techTree.cat.secondary_weapon"] = "보조무기",
        ["techTree.cat.defense"] = "방호",
        ["techTree.cat.thruster"] = "추진기",
        ["techTree.cat.generator"] = "제너레이터",
        ["techTree.prereq.heading"] = "선행 조건",
        ["techTree.prereq.andBadge"] = "모두 필요",
        ["techTree.hold.unlock"] = "좌클릭 길게 누르기 (1초) · 해금",
        ["techTree.hold.unassign"] = "좌클릭 길게 누르기 (1초) · 할당 취소",
        ["techTree.hold.blockedChild"] = "후행 해금 노드가 있어 취소할 수 없습니다",
        ["techTree.hold.locked"] = "선행 조건을 모두 해금해야 합니다",
        ["techTree.hold.start"] = "섀시 시작 코어 노드",
        ["techTree.mockup.badge"] = "목업 테스트 · 무한 할당",
        ["techTree.dummy.name"] = "미정 노드 // %s",
        ["techTree.dummy.spec"] = "상세 효과 기획 중입니다. (목업 테스트 더미 텍스트)",
        ["techTree.dummy.emptyTree"] = "해당 섀시 테크트리 기획 중입니다. (목업 미리보기)",
        ["techTree.guide.hold"] = "길게 누르기: 해금/취소",
        ["techTree.guide.pan"] = "이동",
        ["techTree.guide.zoom"] = "확대/축소",
        ["techTree.guide.fit"] = "화면 맞춤",
        ["techTree.spec.rigTarget"] = "장착 대상",
        ["techTree.spec.unlocks"] = "해금 대상",

        -- Part Spec Rows
        ["spec.part.weightSlot"] = "중량",
        ["spec.part.weightSlotVal"] = "%d t",
        ["spec.part.enCost"] = "에너지 소비",
        ["spec.part.scatterError"] = "착탄 오차 %s",
        ["spec.part.accuracyPct"] = "정확도 %d%% (오차 %s%%)",
        ["spec.part.accuracy100"] = "정확도 100%% (오차 0%%)",
        ["spec.part.dmg"] = "피해",
        ["spec.part.tick"] = "틱",
        ["spec.part.dur"] = "지속",
        ["spec.part.fireInterval"] = "발사 간격",
        ["spec.part.beams"] = "광선수",
        ["spec.part.shotsCount"] = "%d발",
        ["spec.part.accuracySpread"] = "정확도 / 오차",
        ["spec.part.bursts"] = "연발수",
        ["spec.part.burstVal"] = "%d연발",
        ["spec.part.projSpeed"] = "탄속",
        ["spec.part.range"] = "사거리",
        ["spec.part.blastRadius"] = "폭발 반경",
        ["spec.part.shots"] = "발사수",
        ["spec.part.rangeAcc"] = " / 정확도",
        ["spec.part.delayNeg"] = "지연 -%s%%",
        ["spec.part.delayPos"] = "지연 +%s%%",
        ["spec.part.delayBase"] = "지연 기본",
        ["spec.part.shieldCap"] = "실드 내구도",
        ["spec.part.shieldRegen"] = "실드 재생률",
        ["spec.part.delay"] = "지연",
        ["spec.part.regenDrain"] = "재생 에너지 부하",
        ["spec.part.armorCap"] = "장갑 내구도",
        ["spec.part.contDrain"] = "지속 에너지 부하",
        ["spec.part.cruise"] = "순항",
        ["spec.part.boostThrust"] = "부스트 추력",
        ["spec.part.boostDur"] = "부스트 지속",
        ["spec.part.turnSpeed"] = "선회 성능",
        ["spec.part.brake"] = "감속 성능",
        ["spec.part.accel"] = "가속",
        ["spec.part.boost"] = "부스트",
        ["spec.part.maxEnergy"] = "최대 에너지",
        ["spec.part.enRecharge"] = "에너지 충전 속력",
        ["spec.part.chargeTime"] = "차지 시간",
        ["spec.part.pierce"] = "관통",
        ["spec.part.ammoCap"] = "장탄수",
        ["spec.part.ammoRecharge"] = "재충전",
        ["spec.part.empDuration"] = "EMP 무력화",
        ["spec.part.droneCount"] = "드론 수",
        ["spec.part.droneArmor"] = "드론 장갑",
        ["spec.part.droneSpawnInterval"] = "사출 간격",
        ["spec.part.decoyDuration"] = "디코이 지속",
        ["spec.part.decoyArmor"] = "디코이 장갑",
        ["spec.part.decoyDamage"] = "디코이 피해",
        ["spec.part.decoyDamageVal"] = "주무기 %s%%",
        ["spec.part.hullCap"] = "선체 보강",
        ["spec.part.dmgReduction"] = "피해 경감",
        ["spec.part.dmgRecovery"] = "충격 회복",
        ["spec.part.hullArmorRegen"] = "선체 피격 회복",
        ["spec.part.boostShieldRegen"] = "부스트 실드 회복",
        ["spec.part.phaseDist"] = "위상 도약",
        ["spec.part.flameDmg"] = "화염 피해",
        ["spec.part.boostDisabled"] = "부스트",
        ["spec.part.disabledVal"] = "사용 불가",
        ["spec.part.decelEnergy"] = "감속 에너지",
        ["spec.part.overdriveDur"] = "오버드라이브",
        ["spec.part.batteryReserve"] = "상시 에너지 점유",
        ["spec.part.passiveDrain"] = "상시 에너지 소비",
        ["spec.part.interceptBullets"] = "적 탄환 파괴",
        ["spec.part.interceptBulletsVal"] = "가능",

        -- Ship Spec Sections & Rows (Armory + Inventory)
        ["spec.sec.defenseFull"] = "방호 성능",
        ["spec.sec.firepowerFull"] = "화력 관제",
        ["spec.sec.mobilityFull"] = "기동 성능",
        ["spec.sec.energyFull"] = "에너지 수지",
        ["spec.sec.defenseShort"] = "방호",
        ["spec.sec.firepowerShort"] = "화력",
        ["spec.sec.mobilityShort"] = "기동",
        ["spec.sec.energyShort"] = "동력",

        ["spec.row.hull"] = "선체 내구",
        ["spec.row.armor"] = "장갑 내구",
        ["spec.row.shield"] = "펄스 실드",
        ["spec.row.shieldRegen"] = "실드 재생률",
        ["spec.row.shieldDelay"] = "실드 재생 지연",
        ["spec.row.weapons"] = "가동 무장 수",
        ["spec.row.fireRate"] = "통합 연사율",
        ["spec.row.maxDps"] = "최대 DPS",
        ["spec.row.weaponPeakEn"] = "사격 피크 소비",
        ["spec.row.cruiseSpeed"] = "순항 속력",
        ["spec.row.boostSpeed"] = "부스트 속력",
        ["spec.row.boostDuration"] = "부스트 지속",
        ["spec.row.turnSpeed"] = "선회 성능",
        ["spec.row.brake"] = "감속 성능",
        ["spec.row.thrust"] = "추진 출력",
        ["spec.row.maxEnergy"] = "최대 에너지",
        ["spec.row.netSupply"] = "에너지 공급 효율",
        ["spec.row.boostCost"] = "부스트 소비",

        -- Inventory UI
        ["inv.title"] = "기체 세팅 및 리그",
        ["inv.readOnlyNote"] = "모듈 변경 불가 (아머리 전용)",
        ["inv.returnBattle"] = "전투 복귀",
        ["inv.unequipped"] = "모듈 미장착",
        ["inv.empty"] = "비어 있음",
        ["inv.selectedSockets"] = "선택 모듈 소켓",
        ["inv.rigBayTag"] = "소켓 튜닝",
        ["inv.socketUsage"] = "중량 %dt · 소켓 %d/%d 사용",
        ["inv.noSockets"] = "이 모듈에는 리그 소켓이 없습니다.",
        ["inv.socketNum"] = "소켓 %d · %s",
        ["inv.socketRemove"] = "해제",
        ["inv.socketEmpty"] = "소켓 %d  //  비어 있음",
        ["inv.emptySlotPrompt"] = "빈 하드포인트 슬롯입니다. 모듈이 장착된 슬롯을 선택하세요.",
        ["inv.heldRigsHeader"] = "보유 리그",
        ["inv.heldRigsCount"] = "%d개 보유",
        ["inv.heldRigsHint"] = "호환 리그 우선 정렬 · 스크롤 후 클릭하여 소켓에 장착",
        ["inv.noRigs"] = "보유 중인 리그가 없습니다",
        ["inv.noRigsHint"] = "장착된 소켓을 우클릭하거나 해제 버튼을 눌러 회수할 수 있습니다",
        ["inv.noCompatRigs"] = "현재 선택한 모듈에 호환되는 리그가 없습니다",
        ["inv.mountRig"] = "장착",
        ["inv.incompatibleRig"] = "불가",
        ["inv.filterAll"] = "전체 %d",
        ["inv.filterCompat"] = "호환 %d",
        ["inv.overloadFooter"] = "과적 %d%% (모듈 패널티 %d%%)",
        ["inv.guide.selectMount"] = "선택/장착",
        ["inv.guide.unequip"] = "리그 해제",
        ["inv.guide.scroll"] = "목록 스크롤",
        ["inv.guide.close"] = "닫기",
        ["inv.msg.default"] = "장착 모듈을 선택하고 보유 리그를 소켓에 배치할 수 있습니다.",
        ["inv.msg.removed"] = "%s을(를) 소켓에서 해제했습니다.",
        ["inv.msg.selectSocketModule"] = "소켓이 있는 장착 모듈을 먼저 선택하세요.",
        ["inv.msg.equipped"] = "%s을(를) 소켓에 장착했습니다.",
        ["inv.msg.incompatible"] = "%s은(는) 선택한 모듈에 장착할 수 없습니다.",
        ["inv.rigFallback"] = "리그",

        -- Bosses & Boss HUD
        ["boss.hud.warningBanner"] = "경고  //  적 기함급 개체 출현 감지",
        ["boss.status.overloaded"] = "과부하",
        ["boss.status.destroyed"] = "파괴",

        ["boss.dreadnought.subtitle"] = "아우렐리아 드레드노트 · 모듈식 중장갑 기함",
        ["boss.dreadnought.core"] = "중앙 코어",
        ["boss.dreadnought.prow"] = "함수 장갑",
        ["boss.dreadnought.stern"] = "함미 추진부",
        ["boss.dreadnought.part.port_rail"] = "좌현 레일포",
        ["boss.dreadnought.part.starboard_mortar"] = "우현 공성포",
        ["boss.dreadnought.part.dorsal_hangar"] = "상부 격납고",
        ["boss.dreadnought.part.ventral_aegis"] = "전방 방벽기",
        ["boss.dreadnought.state.overdrive"] = "과부하 · 전 주포 개방",
        ["boss.dreadnought.state.phase2"] = "주포 개방 · 방어선 붕괴",
        ["boss.dreadnought.state.aegisUp"] = "방벽 가동 중",
        ["boss.dreadnought.state.coreExposed"] = "방벽 파괴 · 코어 노출",

        ["boss.ouroboros.subtitle"] = "우로보로스 · 차원 균열의 거대 리바이어던",
        ["boss.ouroboros.head"] = "두부",
        ["boss.ouroboros.node"] = "공명 노드 %d",
        ["boss.ouroboros.state.cruise"] = "유영 포격",
        ["boss.ouroboros.state.lunge"] = "차원 균열 돌파",
        ["boss.ouroboros.state.ambush"] = "아공간 잠행 기습",
        ["boss.ouroboros.state.maw"] = "심연 포효 사격",

        ["boss.citadel.subtitle"] = "트리니티 이지스 시타델 · 합체·분리 요새 코어",
        ["boss.citadel.core"] = "특이점 코어",
        ["boss.citadel.sector1"] = "알파 섹터",
        ["boss.citadel.sector2"] = "베타 섹터",
        ["boss.citadel.sector3"] = "감마 섹터",
        ["boss.citadel.state.citadel"] = "성채 형태 · 내부 회랑",
        ["boss.citadel.state.splitting"] = "삼위 분리 전개 중",
        ["boss.citadel.state.split"] = "분리 편대 · 결계 포위",
        ["boss.citadel.state.combining"] = "성채 재합체 중",
    },
}

function I18n.isValidLanguage(lang)
    return lang == "en" or lang == "ko"
end

function I18n.getLanguage()
    return I18n.language
end

function I18n.setLanguage(lang)
    if not I18n.isValidLanguage(lang) then
        return false
    end
    I18n.language = lang
    return true
end

function I18n.nextLanguage(dir)
    dir = (dir and dir < 0) and -1 or 1
    local idx = 1
    for i, lang in ipairs(I18n.LANGUAGES) do
        if lang == I18n.language then
            idx = i
            break
        end
    end
    local nextIdx = ((idx - 1 + dir) % #I18n.LANGUAGES) + 1
    return I18n.LANGUAGES[nextIdx]
end

function I18n.getLanguageLabel(lang)
    local target = lang or I18n.language
    return I18n.LANGUAGE_LABELS[target] or tostring(target)
end

function I18n.serializeSettings(lang)
    local valid = I18n.isValidLanguage(lang) and lang or I18n.DEFAULT_LANGUAGE
    return string.format("language=%s\n", valid)
end

function I18n.parseSettings(content)
    if type(content) ~= "string" then return nil end
    for line in content:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k == "language" and I18n.isValidLanguage(v) then
            return v
        end
    end
    return nil
end

function I18n.loadSettings()
    if not (love and love.filesystem) then
        return I18n.DEFAULT_LANGUAGE
    end
    if love.filesystem.getInfo(I18n.SETTINGS_FILE) then
        local content = love.filesystem.read(I18n.SETTINGS_FILE)
        local parsed = I18n.parseSettings(content)
        if parsed then
            return parsed
        end
    end
    return I18n.DEFAULT_LANGUAGE
end

function I18n.saveSettings()
    if not (love and love.filesystem and love.filesystem.write) then
        return false
    end
    local payload = I18n.serializeSettings(I18n.language)
    return love.filesystem.write(I18n.SETTINGS_FILE, payload) == true
end

function I18n.pick(enText, koText)
    if I18n.language == "ko" then
        return koText ~= nil and koText or enText
    end
    return enText ~= nil and enText or koText
end

function I18n.t(key, ...)
    local langTbl = STRINGS[I18n.language] or STRINGS[I18n.DEFAULT_LANGUAGE]
    local tpl = (langTbl and langTbl[key]) or STRINGS[I18n.DEFAULT_LANGUAGE][key] or key
    if select("#", ...) > 0 then
        return string.format(tpl, ...)
    end
    return tpl
end

return I18n
