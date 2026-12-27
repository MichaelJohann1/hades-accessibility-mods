--[[
Mod: AccessibleRunClear
Author: Accessibility Layer
Version: 2

Provides screen reader accessibility for the Run Clear (Victory) Screen.
- Wraps ShowRunClearScreen to speak run completion stats
- Reads: clear time, record time, heat level, record heat, weapon stats,
  total clears, clear streak, new records, and contextual clear message
- Speaks the message the game picks (e.g. "The First of Many?", "Perfect Clear")
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- The accolade the game picked, "The First of Many?". It comes after the stats.
-- The run history screen shows it too, with args, and reads it itself.
ModUtil.WrapBaseFunction("RunClearMessagePresentation", function(baseFunc, screen, message, args)
    if not args and message and AccessibilityEnabled and AccessibilityEnabled() then
        local name = GameTextName(message.Name)
        if name then PrismSpeak(name) end
    end
    return baseFunc(screen, message, args)
end)

-- ============================================================
-- Wrap ShowRunClearScreen to speak all stats
-- ============================================================
ModUtil.WrapBaseFunction("ShowRunClearScreen", function(baseFunc)
    _Log("[SCREEN-OPEN] Run Clear (ShowRunClearScreen)")
    -- Collect stats BEFORE calling base function (which blocks in HandleScreenInput)
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        baseFunc()
        return
    end

    local parts = {}
    parts[#parts + 1] = GameTextName("RunClearScreen_Title")

    -- Current clear time
    if CurrentRun and CurrentRun.GameplayTime then
        local ok, timeStr = pcall(GetTimerString, CurrentRun.GameplayTime, 2)
        if ok and timeStr then
            parts[#parts + 1] = string.format(UIStrings.ClearTimeFmt, timeStr)
        end
    end

    -- Record clear time
    local recordTime = nil
    if GetFastestRunClearTime then
        local ok, rt = pcall(GetFastestRunClearTime, CurrentRun)
        if ok and rt then
            recordTime = rt
            local ok2, timeStr = pcall(GetTimerString, rt, 2)
            if ok2 and timeStr then
                parts[#parts + 1] = string.format(UIStrings.RecordTimeFmt, timeStr)
            end
        end
    end

    -- Check if new time record
    if CurrentRun and CurrentRun.GameplayTime and recordTime then
        if CurrentRun.GameplayTime <= recordTime then
            parts[#parts + 1] = GameTextName("RunClearScreen_NewRecord")
        end
    end

    -- Heat (Shrine Points)
    if CurrentRun and CurrentRun.ShrinePointsCache then
        parts[#parts + 1] = string.format(UIStrings.HeatLabelFmt, CurrentRun.ShrinePointsCache)
    end

    -- Record heat
    local prevRecordHeat = 0
    if GetHighestShrinePointRunClear then
        local ok, rh = pcall(GetHighestShrinePointRunClear)
        if ok and rh then
            prevRecordHeat = rh
            parts[#parts + 1] = string.format(UIStrings.RecordHeatFmt, math.max(CurrentRun.ShrinePointsCache or 0, rh))
        end
    end

    -- Check if new heat record
    if CurrentRun and CurrentRun.ShrinePointsCache and CurrentRun.ShrinePointsCache > prevRecordHeat then
        parts[#parts + 1] = GameTextName("RunClearScreen_NewRecord")
    end

    -- Weapon stats summary
    if WeaponSets and WeaponSets.HeroMeleeWeapons then
        for _, weaponName in ipairs(WeaponSets.HeroMeleeWeapons) do
            local isCurrentWeapon = CurrentRun and CurrentRun.Hero and CurrentRun.Hero.Weapons and CurrentRun.Hero.Weapons[weaponName]
            if isCurrentWeapon then
                local displayName = GameTextName(weaponName) or weaponName
                local clears = 0
                if GetNumRunsClearedWithWeapon then
                    local ok, c = pcall(GetNumRunsClearedWithWeapon, weaponName)
                    if ok and c then clears = c end
                end
                parts[#parts + 1] = string.format(UIStrings.WeaponClearsFmt, displayName, clears)
            end
        end
    end

    -- Total clears
    if GameState and GameState.TimesCleared then
        parts[#parts + 1] = string.format(UIStrings.TotalClearsFmt, GameState.TimesCleared)
    end

    -- Clear streak
    if GameState and GameState.ConsecutiveClears then
        parts[#parts + 1] = string.format(UIStrings.ClearStreakFmt, GameState.ConsecutiveClears)
        if GameState.ConsecutiveClearsRecord and GameState.ConsecutiveClears >= GameState.ConsecutiveClearsRecord then
            parts[#parts + 1] = GameTextName("RunClearScreen_NewRecord")
        end
    end

    -- Speak all stats as one message
    local speech = ""
    for i, part in ipairs(parts) do
        if i == 1 then
            speech = part
        else
            speech = GameTextSentence(speech) .. " " .. part
        end
    end

    PrismSilence()
    PrismSpeak(speech)

    baseFunc()
end)
