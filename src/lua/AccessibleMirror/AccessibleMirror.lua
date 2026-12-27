--[[
Mod: AccessibleMirror
Author: Accessibility Layer
Version: 10

Provides screen reader accessibility for the Mirror of Night (MetaUpgrade) screen
and shares the CreateMetaUpgradeEntry wrapper with the Pact of Punishment (ShrineUpgrade).
- Speaks upgrade name, description, current level, cost, and affordability
- Uses component-name-filtered OnMouseOver handlers (same pattern as native MetaUpgrades.lua)
- Also uses a BackingTooltip ID map for invisible hover targets (no native lookup exists)
- Wraps HandleMetaUpgradeInput for post-purchase speech feedback
- Re-builds ID map after UpdateButtonStates (button destruction/recreation)
- Detects locked upgrades and speaks Chthonic Key cost to unlock
- Names, descriptions and totals are the game's own text (see GameText)
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- The other talent of a Mirror pair
local function PairedUpgrade(name)
    for _, pair in ipairs(MetaUpgradeOrder) do
        if pair[1] == name then return pair[2] end
        if pair[2] == name then return pair[1] end
    end
end

-- Map of BackingTooltip component ID -> upgradeData
-- Only needed for invisible hover targets since they have no .Data property
-- Arrow buttons can use FindMetaUpgradeButton (game function) which returns .Data
local BackingTooltipMap = {}

-- Build speech text for a given upgrade (global so AccessiblePact can call it)
function BuildUpgradeSpeech(upgradeData, resourceName, handleType)
    if not upgradeData or not upgradeData.Name then
        return nil
    end

    -- Build readable speech: name + level + cost + description + affordability
    local numUpgrades = 0
    if GetNumMetaUpgrades then
        local ok, val = pcall(GetNumMetaUpgrades, upgradeData.Name)
        if ok and val then numUpgrades = val end
    end
    local speech = GameTextName(upgradeData.Name) or upgradeData.Name

    -- Check if this upgrade is locked (needs Chthonic Keys to unlock)
    local isLocked = false
    if GameState and GameState.MetaUpgradesUnlocked then
        if GameState.MetaUpgradesUnlocked[upgradeData.Name] == nil or
           GameState.MetaUpgradesUnlocked[upgradeData.Name] == false then
            -- Check if this upgrade appears in the selected list
            -- (Pact upgrades use ShrineUpgradeOrder, not MetaUpgradesSelected)
            local isPact = resourceName == "ShrinePoints" or IsScreenOpen("ShrineUpgrade")
            if not isPact then
                isLocked = true
            end
        end
    end

    if isLocked then
        speech = speech .. ", " .. UIStrings.Locked
        -- Try to determine the unlock cost
        if upgradeData.UnlockCost then
            speech = speech .. ", " .. string.format(UIStrings.UnlockCostFmt, GameResourceAmount(upgradeData.ResourceName or "LockKeys", upgradeData.UnlockCost))
            if HasResource and upgradeData.ResourceName then
                if not HasResource(upgradeData.ResourceName, upgradeData.UnlockCost) then
                    speech = speech .. ", " .. UIStrings.CannotAfford
                end
            end
        end
        -- Add description even for locked upgrades
        local desc = GameMetaUpgradeDescription(upgradeData.Name)
        if desc then speech = speech .. ". " .. desc end
        return speech
    end

    -- Determine resource label and whether this is the Pact
    local isPact = resourceName == "ShrinePoints" or IsScreenOpen("ShrineUpgrade")
    if isPact then
        resourceName = "ShrinePoints"
    else
        resourceName = resourceName or "MetaPoints"
    end

    -- Refresh cost/refund data FIRST (before level display, to detect max via cost)
    if GetMetaUpgradePurchasePrice then
        local ok, val = pcall(GetMetaUpgradePurchasePrice, upgradeData)
        if ok and val then upgradeData.NextCost = val end
    end
    if GetMetaUpgradeRefundPrice then
        local ok, val = pcall(GetMetaUpgradeRefundPrice, upgradeData)
        if ok and val then upgradeData.NextRefund = val end
    end

    -- Check if max level (try MaxInvestment first, then global MetaUpgradeData, then cost fallback)
    local maxInvestment = upgradeData.MaxInvestment
    if not maxInvestment and MetaUpgradeData and MetaUpgradeData[upgradeData.Name] then
        maxInvestment = MetaUpgradeData[upgradeData.Name].MaxInvestment
    end
    local isMaxLevel = maxInvestment and numUpgrades >= maxInvestment
    -- Fallback: if MaxInvestment not found, detect max via next cost being nil/0
    if not isMaxLevel and not maxInvestment and handleType == "Add" then
        if not upgradeData.NextCost or upgradeData.NextCost <= 0 then
            isMaxLevel = true
        end
    end

    -- When handleType == "Add" and not at max, show the NEXT level (what you're buying)
    -- The cost shown is for the next level, so the level number and description should match
    local ranks = numUpgrades
    if handleType == "Add" and not isMaxLevel then
        local nextLevel = numUpgrades + 1
        speech = speech .. ", " .. string.format(UIStrings.LevelFmt, nextLevel)
        ranks = nextLevel
    elseif numUpgrades > 0 then
        speech = speech .. ", " .. string.format(UIStrings.LevelFmt, numUpgrades)
    end

    local total = GameMetaUpgradeTotal(upgradeData.Name, ranks)
    if total then speech = speech .. ", " .. total end

    -- Show cost/refund and affordability
    if isPact then
        -- Pact: "Adds Heat" only on right arrow, "Removes Heat" only on left arrow
        -- When browsing (no handleType), just show level — no add/remove
        if handleType == "Add" then
            if upgradeData.NextCost and upgradeData.NextCost > 0 and not isMaxLevel then
                speech = speech .. ", " .. string.format(UIStrings.AddHeatFmt, upgradeData.NextCost)
            end
        elseif handleType == "Remove" then
            if numUpgrades > 0 and upgradeData.NextRefund and upgradeData.NextRefund > 0 then
                speech = speech .. ", " .. string.format(UIStrings.RemoveHeatFmt, upgradeData.NextRefund)
            end
        end
    else
        -- Mirror: upgrades cost Darkness
        if handleType == "Add" then
            if upgradeData.NextCost and not isMaxLevel then
                speech = speech .. ", " .. string.format(UIStrings.CostFmt, GameResourceAmount(resourceName, upgradeData.NextCost))
                if not HasResource(resourceName, upgradeData.NextCost) then
                    speech = speech .. ", " .. UIStrings.CannotAfford
                end
            end
        elseif handleType == "Remove" then
            if upgradeData.NextRefund then
                speech = speech .. ", " .. string.format(UIStrings.RefundFmt, GameResourceAmount(resourceName, upgradeData.NextRefund))
            end
        else
            -- No HandleType (e.g. BackingTooltip, generic hover)
            if upgradeData.NextCost and not isMaxLevel then
                speech = speech .. ", " .. string.format(UIStrings.CostFmt, GameResourceAmount(resourceName, upgradeData.NextCost))
                if not HasResource(resourceName, upgradeData.NextCost) then
                    speech = speech .. ", " .. UIStrings.CannotAfford
                end
            end
        end
    end

    if isMaxLevel then
        speech = speech .. ", " .. UIStrings.MaxLevel
    end

    local desc = GameMetaUpgradeDescription(upgradeData.Name)
    if desc then speech = speech .. ". " .. desc end

    return speech
end

-- Helper: speak upgrade from a button component (arrow buttons have .Data, .HandleType, .ResourceName)
local function SpeakFromButton(button)
    if not button or not button.Data then
        return
    end
    local speech = BuildUpgradeSpeech(button.Data, button.ResourceName, button.HandleType)
    if speech then
        PrismSilence()
        PrismSpeak(speech)
    end
end

-- Helper: speak upgrade from a BackingTooltip ID lookup
local function SpeakFromTooltipId(compId)
    local upgradeData = BackingTooltipMap[compId]
    if not upgradeData then
        return
    end
    local screen = ScreenAnchors.LevelUpScreen or ScreenAnchors.ShrineScreen
    local resourceName = screen and screen.ResourceName or nil
    local speech = BuildUpgradeSpeech(upgradeData, resourceName, nil)
    if speech then
        PrismSilence()
        PrismSpeak(speech)
    end
end

-- Register BackingTooltip IDs for a single upgrade row
local function RegisterTooltipId(components, k, upgradeData)
    local tooltipKey = "BackingTooltip" .. k
    if components[tooltipKey] and components[tooltipKey].Id then
        BackingTooltipMap[components[tooltipKey].Id] = upgradeData
    end
end

-- Suppress counter for first auto-hover when Mirror/Pact screen opens
-- (prevents the opening announcement from being interrupted)
-- Set to a small number on screen open; each OnMouseOver decrements it.
-- Once it reaches 0, speech resumes normally.
suppressMirrorHoverCount = 0

-- OnMouseOver for RIGHT arrow buttons (increase level)
-- Filter matches the same component names the native code uses
OnMouseOver{ "LevelUpArrowRight LevelUpArrowRightDisabled",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if suppressMirrorHoverCount > 0 then
            suppressMirrorHoverCount = suppressMirrorHoverCount - 1
            return
        end
        if not triggerArgs.triggeredById then
            return
        end
        -- FindMetaUpgradeButton is a native game function that searches screen.Components by Id
        local button = FindMetaUpgradeButton(triggerArgs.triggeredById)
        if button then
            SpeakFromButton(button)
        end
    end
}

-- OnMouseOver for LEFT arrow buttons (decrease level)
OnMouseOver{ "LevelUpArrowLeft LevelUpArrowLeftDisabled",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if suppressMirrorHoverCount > 0 then
            suppressMirrorHoverCount = suppressMirrorHoverCount - 1
            return
        end
        if not triggerArgs.triggeredById then
            return
        end
        local button = FindMetaUpgradeButton(triggerArgs.triggeredById)
        if button then
            SpeakFromButton(button)
        end
    end
}

-- OnMouseOver for upgrade plus buttons (level up)
OnMouseOver{ "LevelUpPlus LevelUpPlusDisabled",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if suppressMirrorHoverCount > 0 then
            suppressMirrorHoverCount = suppressMirrorHoverCount - 1
            return
        end
        if not triggerArgs.triggeredById then
            return
        end
        local button = FindMetaUpgradeButton(triggerArgs.triggeredById)
        if button then
            SpeakFromButton(button)
        end
    end
}

-- ", Level 3, +30%. Description" for a talent Zagreus could switch to or just did
local function TalentDetails(name)
    local speech = ""
    local level = GameState.MetaUpgradeState and GameState.MetaUpgradeState[name] or 0
    if level > 0 then speech = ", " .. string.format(UIStrings.LevelFmt, level) end
    local total = GameMetaUpgradeTotal(name, level)
    if total then speech = speech .. ", " .. total end
    local desc = GameMetaUpgradeDescription(name)
    if desc then speech = speech .. ". " .. desc end
    return speech
end

-- OnMouseOver for exchange/swap button (switch between paired talents)
-- Speaks the ALTERNATE talent you would switch TO, not the current one
OnMouseOver{ "ExchangeMetaupgrade",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if suppressMirrorHoverCount > 0 then
            suppressMirrorHoverCount = suppressMirrorHoverCount - 1
            return
        end
        if not triggerArgs.triggeredById then
            return
        end
        local button = FindMetaUpgradeButton(triggerArgs.triggeredById)
        if not button then
            return
        end
        -- Exchange button has .Name directly (not .Data.Name like arrow buttons)
        local currentName = button.Name or (button.Data and button.Data.Name)
        if not currentName then
            return
        end
        -- Look up the alternate talent in this pair
        local altName = PairedUpgrade(currentName)
        if not altName then
            return
        end
        local speech = string.format(UIStrings.SwitchToFmt, GameTextName(altName) or altName) .. TalentDetails(altName)
        PrismSilence()
        PrismSpeak(speech)
    end
}

-- "Unlock Talents, 5 Chthonic Keys. What it does"
local function SpeakKeyCost(id, cost)
    local speech = GameTextName(id) .. ", " .. GameResourceAmount("LockKeys", cost)
    if not HasResource("LockKeys", cost) then
        speech = speech .. ", " .. UIStrings.CannotAfford
    end
    PrismSilence()
    PrismSpeak(speech .. ". " .. (GameTextDescription(id) or ""))
end

-- OnMouseOver for the Mirror refund/reset button (costs 1 Chthonic Key to reset all upgrades)
OnMouseOver{ "ButtonRefund",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if suppressMirrorHoverCount > 0 then
            suppressMirrorHoverCount = suppressMirrorHoverCount - 1
            return
        end
        local screen = ScreenAnchors.LevelUpScreen
        if not screen or not screen.Components then return end
        local button = screen.Components.RefundButton
        if button and button.Cost then
            SpeakKeyCost("MetaUpgradeRefund", button.Cost)
        end
    end
}

-- OnMouseOver for invisible hover targets (BackingTooltip)
-- These have no .Data property, so we use our own BackingTooltipMap
OnMouseOver{ "MetaUpgradeInvisibleHoverTarget",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        if suppressMirrorHoverCount > 0 then
            suppressMirrorHoverCount = suppressMirrorHoverCount - 1
            return
        end
        if not triggerArgs.triggeredById then
            return
        end
        SpeakFromTooltipId(triggerArgs.triggeredById)
    end
}

-- OnMouseOver for the unlock panel button (Chthonic Keys unlock)
OnMouseOver{ "ButtonMetaUpgradeUnlockPanel",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        -- The unlock panel button has .Cost set on it
        local screen = ScreenAnchors.LevelUpScreen or ScreenAnchors.ShrineScreen
        if not screen or not screen.Components then return end
        local button = screen.Components.UnlockNextPanelButton
        if button and button.Cost then
            SpeakKeyCost("MetaUpgradeUnlock", button.Cost)
        end
    end
}

-- Suppress counter for Pact confirm button (to avoid interrupting heat announcement)
-- Global so AccessiblePact can set it from OpenShrineUpgradeMenu wrapper
suppressConfirmHoverCount = 0

-- OnMouseOver for the Pact "Start Run" confirm button
OnMouseOver{ "ShrineUpgradeMenuConfirm",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        -- Skip the first hover after screen open so the heat announcement isn't interrupted
        if suppressConfirmHoverCount > 0 then
            suppressConfirmHoverCount = suppressConfirmHoverCount - 1
            return
        end
        local screen = ScreenAnchors.ShrineScreen
        if not screen or not screen.Components then return end
        local speech = GameTextName("ShrineMenu_Confirm")
        -- Check if blocked (heat too high for current weapon)
        if GameState and GameState.Flags and GameState.Flags.HardMode then
            local currentPoints = GetTotalSpentShrinePoints and GetTotalSpentShrinePoints() or 0
            local maxPoints = GetMaximumAllocatableShrinePoints and GetMaximumAllocatableShrinePoints() or 0
            if currentPoints > maxPoints then
                speech = UIStrings.HeatTooHigh
            end
        end
        PrismSilence()
        PrismSpeak(speech)
    end
}

-- OnMouseOver for the Pact info button
OnMouseOver{ "ShrineUpgradeMenuInfo",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then
            return
        end
        PrismSilence()
        PrismSpeak(GameTextName("ShrineMenu_Info"))
    end
}

-- Wrap ShowShrineInfo to speak the Pact explanation (AnnouncementScreen text is suppressed
-- because ShrineUpgrade is still open when the announcement displays)
ModUtil.WrapBaseFunction("ShowShrineInfo", function(baseFunc, screen, button)
    if AccessibilityEnabled and AccessibilityEnabled() then
        local id = GameState.Flags.HardMode and "ShrineIntro_HardMode" or "ShrineIntro_ReturningPlayers"
        PrismSilence()
        PrismSpeak((GameTextName(id) or "") .. ". " .. (GameTextDescription(id) or ""))
    end
    baseFunc(screen, button)
end)

-- Wrap CreateMetaUpgradeEntry to register BackingTooltip IDs in our map
-- Arrow buttons don't need registration — FindMetaUpgradeButton handles them
ModUtil.WrapBaseFunction("CreateMetaUpgradeEntry", function(baseFunc, args)
    baseFunc(args)
    RegisterTooltipId(args.Components, args.Index, args.Data)
end)

-- Wrap UpdateButtonStates to re-register BackingTooltip IDs after button recreation
-- CreateArrowButton DESTROYS and RECREATES components, getting new IDs
-- BackingTooltip also gets recreated in CreateTooltipTarget
ModUtil.WrapBaseFunction("UpdateButtonStates", function(baseFunc, screen)
    baseFunc(screen)

    if not screen or not screen.Components then
        return
    end

    local components = screen.Components

    -- Clear old tooltip entries (IDs changed due to destruction/recreation)
    BackingTooltipMap = {}

    -- Re-register BackingTooltip IDs for all upgrade rows
    if IsScreenOpen("ShrineUpgrade") and ShrineUpgradeOrder then
        for k, upgradeName in ipairs(ShrineUpgradeOrder) do
            local upgradeData = MetaUpgradeData[upgradeName]
            if upgradeData then
                RegisterTooltipId(components, k, upgradeData)
            end
        end
    elseif GameState and GameState.MetaUpgradesSelected then
        for k, upgradeName in ipairs(GameState.MetaUpgradesSelected) do
            local upgradeData = MetaUpgradeData[upgradeName]
            if upgradeData then
                RegisterTooltipId(components, k, upgradeData)
            end
        end
    end
end)

-- Wrap HandleMetaUpgradeInput to speak the updated state after Left/Right purchase
-- This fires when the user presses A/Enter on an arrow button to change upgrade level
ModUtil.WrapBaseFunction("HandleMetaUpgradeInput", function(baseFunc, screen, button)
    baseFunc(screen, button)
    _Log("[WRAP] HandleMetaUpgradeInput: " .. (button and button.Data and button.Data.Name or "unknown"))

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return
    end
    if not button or not button.Data then
        return
    end

    local upgradeData = button.Data
    local resourceName = nil
    if screen then
        resourceName = screen.ResourceName
    end

    -- Speak the updated state after the purchase/refund
    -- Pass the original handleType so "Add" shows the next purchasable level
    -- BuildUpgradeSpeech caps at MaxInvestment, so it won't go beyond max
    local handleType = button.HandleType or nil
    local speech = BuildUpgradeSpeech(upgradeData, resourceName, handleType)
    if speech then
        PrismSilence()
        PrismSpeak(speech)
    end
    -- Suppress the OnMouseOver that fires when UpdateButtonStates recreates buttons
    suppressMirrorHoverCount = 1
end)

-- Wrap SwapMetaupgrade to announce the newly active talent after pressing the exchange button
-- button.Index = pair position (1-12), button.Name = upgrade name BEFORE swap
ModUtil.WrapBaseFunction("SwapMetaupgrade", function(baseFunc, screen, button)
    baseFunc(screen, button)
    _Log("[WRAP] SwapMetaupgrade: " .. (button and button.Name or "unknown") .. " index=" .. (button and button.Index or "?"))

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return
    end
    if not button or not button.Index then
        return
    end

    -- After baseFunc, GameState.MetaUpgradesSelected[button.Index] has the NEW upgrade name
    local newName = nil
    if GameState and GameState.MetaUpgradesSelected then
        newName = GameState.MetaUpgradesSelected[button.Index]
    end
    if not newName then
        return
    end

    local speech = string.format(UIStrings.SwitchedToFmt, GameTextName(newName) or newName) .. TalentDetails(newName)

    PrismSilence()
    PrismSpeak(speech)
end)

-- Speak when the MetaUpgrade (Mirror of Night) screen opens
ModUtil.WrapBaseFunction("OpenMetaUpgradeMenu", function(baseFunc, args)
    _Log("[SCREEN-OPEN] Mirror of Night (OpenMetaUpgradeMenu)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        local darkness = 0
        local keys = 0
        if GameState and GameState.Resources then
            darkness = GameState.Resources.MetaPoints or 0
            keys = GameState.Resources.LockKeys or 0
        end
        local openSpeech = GameTextName("MetaUpgradeMenu")

        openSpeech = openSpeech .. ". " .. GameTextName("MetaUpgradeMenu_Flavor")

        openSpeech = openSpeech .. ". " .. GameResourceAmount("MetaPoints", darkness) .. ", " .. GameResourceAmount("LockKeys", keys)

        -- Combine with first upgrade name + level
        if GameState and GameState.MetaUpgradesSelected then
            local firstName = GameState.MetaUpgradesSelected[1]
            if firstName then
                local displayName = GameTextName(firstName) or firstName
                local level = 0
                if GetNumMetaUpgrades then
                    local ok, val = pcall(GetNumMetaUpgrades, firstName)
                    if ok and val then level = val end
                end
                if level > 0 then
                    openSpeech = openSpeech .. ", " .. displayName .. ", " .. string.format(UIStrings.LevelFmt, level)
                else
                    openSpeech = openSpeech .. ", " .. displayName
                end
            end
        end

        PrismSilence()
        PrismSpeak(openSpeech)
        suppressMirrorHoverCount = 1
    end
    baseFunc(args)
end)
