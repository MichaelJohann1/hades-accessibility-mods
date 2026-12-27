--[[
Mod: AccessibleKeepsakes
Author: Accessibility Layer
Version: 5

Provides screen reader accessibility for the Keepsake Display Case (AwardMenu) screen.
- Speaks keepsake name, level, equipped status, progress, and description when cursor moves between keepsakes
- Locked keepsakes just say "Locked keepsake" (matches native game hiding info until unlocked)
- Hardcoded descriptions from Hades Wiki (GetTraitTooltip returns keys GetDisplayName can't resolve)
- Registers a global OnMouseOver handler for RadioButton components (same pattern as native game)
- Also handles locked legendary keepsakes (LegendaryKeepsakeLockedButton)
- Uses ScreenAnchors.AwardMenuScreen[triggeredById] lookup (native game pattern)
- Announces screen name on open
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

local function KeepsakeName(traitData)
    return GameTextName(traitData.InRackTitle) or GameTextName(traitData.Name) or traitData.Name
end

-- A name and description from the game's text files.
local function TextEntry(id)
    return (GameTextName(id) or "") .. ". " .. (GameTextDescription(id) or "")
end

-- Says what the info panel shows for a keepsake (SetCursorFrame in AwardMenuScripts.lua).
local function BuildKeepsakeSpeech(button)
    local traitData = button.TraitData
    if not traitData or button.Data and button.Data.Unlocked == false then
        return TextEntry("UnknownAward")
    end

    local name = traitData.Name
    local speech = KeepsakeName(traitData)
    local level = GetKeepsakeLevel(name)
    if level and level > 0 then
        speech = speech .. ", " .. string.format(UIStrings.LevelFmt, level)
    end
    if GameState.LastAwardTrait == name or GameState.LastAssistTrait == name then
        speech = speech .. ", " .. UIStrings.Equipped
    end
    if button.Blocked then
        local hadesBlocked = name == "HadesShoutKeepsake" and HeroSlotFilled("Shout") and not HeroHasTrait("HadesShoutTrait")
        speech = speech .. ", " .. GameTextName(hadesBlocked and "Hades_Keepsake_Blocked_Subtitle" or "Keepsake_Blocked_Subtitle")
    end

    local tooltip = GetTraitTooltip(traitData, { UnequippedKeepsakePreview = true, InKeepsakePreview = true })
    local description = GameTextDescription(tooltip, traitData) or GameTextDescription(name, traitData)
    if description then speech = speech .. ". " .. description end

    if IsKeepsakeMaxed(name) then
        return speech .. " " .. UIStrings.MaxLevel
    elseif traitData.KeepsakeRarityGameStateRequirements then
        return speech .. " " .. GameTextName("Legendary_Keepsake_Level_Progress")
    end
    return speech .. " " .. GameTextName("Keepsake_Level_Progress", { Chambers = GetKeepsakeChambersToNextLevel(name) })
end

-- Register a global OnMouseOver handler for RadioButton components
-- This fires alongside the native handler (Hades supports multiple handlers per event type)
-- Pending open speech — first OnMouseOver combines it with first keepsake
_keepsakeOpenSpeech = nil

OnMouseOver{ "RadioButton",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if not triggerArgs or not triggerArgs.triggeredById then
            return
        end
        if not IsScreenOpen("AwardMenu") then
            return
        end
        if not ScreenAnchors or not ScreenAnchors.AwardMenuScreen then
            return
        end
        local button = ScreenAnchors.AwardMenuScreen[triggerArgs.triggeredById]
        if not button then
            return
        end

        local speech = BuildKeepsakeSpeech(button)
        if speech and speech ~= "" then
            if _keepsakeOpenSpeech then
                speech = _keepsakeOpenSpeech .. ", " .. speech
                _keepsakeOpenSpeech = nil
            end
            PrismSilence()
            PrismSpeak(speech)
        end
    end
}

-- Also handle locked legendary keepsakes (LegendaryKeepsakeLockedButton type)
OnMouseOver{ "LegendaryKeepsakeLockedButton",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if not triggerArgs or not triggerArgs.triggeredById then
            return
        end
        if not IsScreenOpen("AwardMenu") then
            return
        end
        if not ScreenAnchors or not ScreenAnchors.AwardMenuScreen then
            return
        end
        local button = ScreenAnchors.AwardMenuScreen[triggerArgs.triggeredById]
        if button then
            -- Same choice as SetLegendaryFrame in AwardMenuScripts.lua
            local id = "UnknownLegendaryAward"
            if button.Unavailable then id = id .. "_Locked" end
            if not UIData.AwardMenu.FirstNewLegendary then id = id .. "_Hidden" end
            local speech = TextEntry(id)
            PrismSilence()
            PrismSpeak(speech)
        end
    end
}

-- Companion upgrade buttons (spend Ambrosia to raise a Companion's level).
-- The native game leaves these silent for screen readers, so announce the
-- target level and Ambrosia cost. button.GiftName / button.ParentButton are
-- set by CreateKeepsakeIcon (AwardMenuScripts.lua).
OnMouseOver{ "AssistUpgradeButton",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if not triggerArgs or not triggerArgs.triggeredById then
            return
        end
        if not IsScreenOpen("AwardMenu") then
            return
        end
        if not ScreenAnchors or not ScreenAnchors.AwardMenuScreen then
            return
        end
        local button = ScreenAnchors.AwardMenuScreen[triggerArgs.triggeredById]
        if not button or not button.GiftName then
            return
        end
        local giftName = button.GiftName

        local traitData = button.ParentButton and button.ParentButton.TraitData
        local displayName = traitData and KeepsakeName(traitData) or GameTextName(giftName) or giftName

        local speech
        local maxed = false
        if IsKeepsakeMaxed then
            local ok, m = pcall(IsKeepsakeMaxed, giftName)
            if ok then maxed = m end
        end

        if maxed then
            speech = string.format(UIStrings.CompanionMaxed, displayName)
        else
            -- Current Companion level is 1-5; the upgrade moves it to level + 1.
            local level = 1
            if GetAssistKeepsakeLevel then
                local ok, lvl = pcall(GetAssistKeepsakeLevel, giftName)
                if ok and lvl then level = lvl end
            end
            local cost = nil
            if GetAssistKeepsakeUpgradeCost then
                local ok, c = pcall(GetAssistKeepsakeUpgradeCost, giftName)
                if ok then cost = c end
            end
            if cost then
                speech = string.format(UIStrings.UpgradeCompanion, displayName, level + 1, cost)
                -- Flag when the player can't afford the upgrade.
                local affordable = true
                if HasResource then
                    local ok, has = pcall(HasResource, "SuperGiftPoints", cost)
                    if ok then affordable = has end
                end
                if not affordable then
                    speech = speech .. ", " .. UIStrings.NotEnoughAmbrosia
                end
                -- A Companion must be equipped before it can be upgraded; otherwise
                -- the first press just equips it (UpgradeAssistKeepsake in
                -- AwardMenuScripts.lua returns early when it isn't the equipped one).
                if not (GameState and GameState.LastAssistTrait == giftName) then
                    speech = speech .. ", " .. UIStrings.EquipFirstToUpgrade
                end
            else
                speech = displayName
            end
        end

        if speech and speech ~= "" then
            PrismSilence()
            PrismSpeak(speech)
        end
    end
}

-- Speak when the AwardMenu screen opens
ModUtil.WrapBaseFunction("ShowAwardMenu", function(baseFunc)
    _Log("[SCREEN-OPEN] Keepsake Display Case (ShowAwardMenu)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        _keepsakeOpenSpeech = UIStrings.KeepsakeDisplayCase
    end
    return baseFunc()
end)
