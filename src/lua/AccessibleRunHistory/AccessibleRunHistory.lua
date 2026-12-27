--[[
Mod: AccessibleRunHistory
Author: Accessibility Layer
Version: 1

Provides screen reader accessibility for the Run History Screen.
- Wraps ShowRunHistoryScreen to announce screen name + total runs
- Wraps RunHistoryPrevRun/RunHistoryNextRun to speak run stats on navigation
- Reads: run number, result (cleared or death biome), time, weapon, aspect,
  keepsake, companion, boon count, heat level, darkness invested, clear message
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- ============================================================
-- Get result text for a run
-- ============================================================
local function GetRunResult(run)
    local id = "RunHistoryScreen_Cleared"
    if not run.Cleared then
        local room = RoomData[run.EndingRoomName]
        id = room and room.ResultText
    end
    return GameTextName(id) or UIStrings.Died
end

-- ============================================================
-- Get weapon name from run data
-- ============================================================
local function GetRunWeapon(run)
    if not run.WeaponsCache then return nil end
    if not WeaponSets or not WeaponSets.HeroMeleeWeapons then return nil end

    for _, weaponName in ipairs(WeaponSets.HeroMeleeWeapons) do
        if run.WeaponsCache[weaponName] then
            return GameTextName(weaponName) or weaponName
        end
    end
    return nil
end

-- ============================================================
-- Get aspect name from run data
-- ============================================================
local function GetRunAspect(run)
    if not run.TraitCache then return nil end

    for traitName, count in pairs(run.TraitCache) do
        local traitData = TraitData and TraitData[traitName]
        if traitData and traitData.IsWeaponEnchantment then
            return GameTraitName(traitName) or traitName
        end
    end
    return nil
end

-- ============================================================
-- Get keepsake name from run data
-- ============================================================
local function GetRunKeepsake(run)
    local keepsakeName = run.EndingKeepsakeName
    if not keepsakeName and run.TraitCache then
        for traitName, count in pairs(run.TraitCache) do
            local traitData = TraitData and TraitData[traitName]
            if traitData and traitData.Slot == "Keepsake" then
                keepsakeName = traitName
                break
            end
        end
    end
    if not keepsakeName then return nil end

    local traitData = TraitData[keepsakeName]
    return traitData and GameTextName(traitData.InRackTitle) or GameTraitName(keepsakeName) or keepsakeName
end

-- ============================================================
-- Get companion (assist) name from run data
-- ============================================================
local function GetRunCompanion(run)
    if not run.TraitCache then return nil end

    for traitName, count in pairs(run.TraitCache) do
        local traitData = TraitData and TraitData[traitName]
        if traitData and traitData.Slot == "Assist" then
            return GameTraitName(traitName) or traitName
        end
    end
    return nil
end

-- ============================================================
-- Count boons (non-keepsake, non-assist, non-aspect traits)
-- ============================================================
local function GetRunBoonCount(run)
    if not run.TraitCache then return 0 end
    local count = 0
    for traitName, traitCount in pairs(run.TraitCache) do
        local traitData = TraitData and TraitData[traitName]
        if traitData and traitData.Icon and not traitData.IsWeaponEnchantment
           and traitData.Slot ~= "Keepsake" and traitData.Slot ~= "Assist" then
            count = count + 1
        end
    end
    return count
end

-- ============================================================
-- Build speech for a single run
-- ============================================================
local function BuildRunSpeech(run, index)
    if not run then return "" end

    local parts = {}

    -- Run number
    local totalRuns = 0
    if GameState and GameState.RunHistory then
        totalRuns = #GameState.RunHistory
    end
    if index and index <= totalRuns then
        parts[#parts + 1] = string.format(UIStrings.RunOfFmt, index, totalRuns)
    elseif index then
        parts[#parts + 1] = UIStrings.CurrentRun
    end

    -- Result
    parts[#parts + 1] = GetRunResult(run)

    -- Clear message
    if run.RunClearMessage and run.RunClearMessage.Name then
        local msgName = GameTextName(run.RunClearMessage.Name)
        if msgName then
            parts[#parts + 1] = msgName
        end
    end

    -- Easy Mode level
    if run.EasyModeLevel then
        parts[#parts + 1] = string.format(UIStrings.GodModeFmt, run.EasyModeLevel)
    end

    -- Time
    if run.GameplayTime then
        local ok, timeStr = pcall(GetTimerString, run.GameplayTime, 2)
        if ok and timeStr then
            parts[#parts + 1] = string.format(UIStrings.TimeFmt, timeStr)
        end
    end

    -- Weapon
    local weapon = GetRunWeapon(run)
    if weapon then
        parts[#parts + 1] = string.format(UIStrings.WeaponFmt, weapon)
    end

    -- Aspect
    local aspect = GetRunAspect(run)
    if aspect then
        parts[#parts + 1] = aspect
    end

    -- Keepsake
    local keepsake = GetRunKeepsake(run)
    if keepsake then
        parts[#parts + 1] = string.format(UIStrings.KeepsakeFmt, keepsake)
    end

    -- Companion
    local companion = GetRunCompanion(run)
    if companion then
        parts[#parts + 1] = string.format(UIStrings.CompanionFmt, companion)
    end

    -- Boon count
    local boonCount = GetRunBoonCount(run)
    if boonCount > 0 then
        parts[#parts + 1] = string.format(UIStrings.BoonCountFmt, boonCount)
    end

    -- Heat (Shrine Points)
    if run.ShrinePointsCache and run.ShrinePointsCache > 0 then
        parts[#parts + 1] = string.format(UIStrings.HeatLabelFmt, run.ShrinePointsCache)
    end

    -- Darkness invested (Meta Points)
    if run.MetaPointsCache and run.MetaPointsCache > 0 then
        parts[#parts + 1] = string.format(UIStrings.DarknessLabelFmt, run.MetaPointsCache)
    end

    -- Build speech
    local speech = ""
    for i, part in ipairs(parts) do
        if i == 1 then
            speech = part
        else
            speech = speech .. ". " .. part
        end
    end
    return speech
end

-- ============================================================
-- Wrap ShowRunHistoryScreen to announce screen + initial run
-- ============================================================
ModUtil.WrapBaseFunction("ShowRunHistoryScreen", function(baseFunc)
    _Log("[SCREEN-OPEN] Run History (ShowRunHistoryScreen)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        local totalRuns = 0
        if GameState and GameState.RunHistory then
            totalRuns = #GameState.RunHistory
        end

        -- Build initial run speech (screen starts at most recent / current run)
        local initialIndex = totalRuns + 1
        local initialRun = CurrentRun
        if totalRuns > 0 and not initialRun then
            initialRun = GameState.RunHistory[totalRuns]
            initialIndex = totalRuns
        end

        local speech = string.format(UIStrings.RunHistoryOpenFmt, totalRuns)
        if initialRun then
            speech = speech .. " " .. BuildRunSpeech(initialRun, initialIndex)
        end

        PrismSilence()
        PrismSpeak(speech)
    end

    baseFunc()
end)

-- ============================================================
-- Wrap RunHistoryPrevRun to speak run stats on navigation
-- ============================================================
ModUtil.WrapBaseFunction("RunHistoryPrevRun", function(baseFunc, screen, button)
    local prevIndex = screen.RunIndex

    baseFunc(screen, button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end

    -- Check if navigation actually happened
    if screen.RunIndex == prevIndex then
        PrismSilence()
        PrismSpeak(UIStrings.NoEarlierRuns)
        return
    end

    local run = GameState.RunHistory[screen.RunIndex] or CurrentRun
    local speech = BuildRunSpeech(run, screen.RunIndex)
    PrismSilence()
    PrismSpeak(speech)
end)

-- ============================================================
-- Wrap RunHistoryNextRun to speak run stats on navigation
-- ============================================================
ModUtil.WrapBaseFunction("RunHistoryNextRun", function(baseFunc, screen, button)
    local prevIndex = screen.RunIndex

    baseFunc(screen, button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end

    -- Check if navigation actually happened
    if screen.RunIndex == prevIndex then
        PrismSilence()
        PrismSpeak(UIStrings.NoLaterRuns)
        return
    end

    local run = GameState.RunHistory[screen.RunIndex] or CurrentRun
    local speech = BuildRunSpeech(run, screen.RunIndex)
    PrismSilence()
    PrismSpeak(speech)
end)
