--[[
Mod: AccessibleTraitTray
Author: Accessibility Layer
Version: 2

Provides screen reader accessibility for the TraitTrayScreen (boon inventory, B/Select during runs).
- Speaks rarity, god name, boon name, level, description with values, then the tooltips
- Shows encounters remaining for Well of Charon items and Chaos curses
- Shows keepsake descriptions with level-appropriate values
- Handles god boons, hammer upgrades, Chaos blessings, keepsakes, weapon aspects, Well items
- Speaks Mirror/Pact upgrade names and levels when hovering their icons
- Announces trait count on screen open ("Boon Tray, N boons")
- Uses global tables from AccessibleBoons (BoonDisplayNames, GodBoonDescriptions, HammerDescriptions,
  ChaosBlessingDescriptions, ChaosCurseDescriptions), AccessibleWell (WellItemNames, WellItemDescriptions),
  and AccessibleKeepsakes (KeepsakeDescriptions)
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- "Zeus", "Daedalus Hammer", "Chaos", "Well of Charon", or nil
local function TraitSource(trait)
    if trait.Frame == "Chaos" then return GameTextName("TrialUpgrade") end
    if trait.Frame == "Hammer" then return GameTextName("WeaponUpgrade") end
    if trait.Name:find("^Temporary") then return GameTextName("Store_Title") end
    return GameTraitGods(trait.Name)
end

-- "Epic. Zeus - Lightning Strike lv.2. <description>"
local TrayArgs = { ForTraitTray = true, Initial = true }
local function BuildTraitTrayItemSpeech(trait)
    if not trait or not trait.Name then return nil end

    local speech = GameTraitName(trait) or trait.Name
    local weaponName = GameAspectWeapon(trait.Name)
    if weaponName then
        speech = speech .. ", " .. (GameTextName(weaponName) or "")
    elseif trait.Slot == "Assist" then
        speech = speech .. ", " .. GameTextName("RunHistoryScreen_Assist")
    elseif trait.Slot == "Keepsake" then
        speech = speech .. ", " .. GameTextName("RunHistoryScreen_Keepsake") .. ", "
            .. string.format(UIStrings.LevelFmt, GetKeepsakeLevel(trait.Name))
    else
        local source = TraitSource(trait)
        local level = GetTraitCount(CurrentRun.Hero, trait)
        if level > 1 then speech = GameTextName("TraitLevel_Exchange", { Title = speech, Level = level }) end
        if source then
            speech = source .. " - " .. speech
            local rarity = trait.Frame ~= "Hammer" and not trait.OnExpire and GameTraitRarity(trait)
            if rarity then speech = rarity .. ". " .. speech end
        end
    end

    local desc = GameTraitDescription(trait, TrayArgs)
    return desc and speech .. ". " .. desc or speech
end

-- ============================================================
-- OnMouseOver handler for trait tray icons
-- ============================================================
function AccessibleTraitTrayMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not button or not button.TraitData then return end

    local speech = BuildTraitTrayItemSpeech(button.TraitData)
    if speech then
        _Log("[NAV] TraitTray: " .. speech)
        GameTextSpeak(speech, GameTraitTips(button.TraitData, TrayArgs))
    end
end

-- ============================================================
-- OnMouseOver handler for close button
-- ============================================================
function AccessibleTraitTrayCloseMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    _Log("[NAV] TraitTray: Close")
    PrismSilence()
    PrismSpeak(UIStrings.Close)
end

-- ============================================================
-- Wrap ShowAdvancedTooltipScreen to add accessibility to trait icons
-- NOTE: baseFunc calls HandleScreenInput() which BLOCKS (yields) until screen closes.
-- Our accessibility setup must run as a separate thread that executes while
-- HandleScreenInput is yielded, after all icons have been created.
-- ============================================================
ModUtil.WrapBaseFunction("ShowAdvancedTooltipScreen", function(baseFunc, args)
    -- Start a thread to set up accessibility AFTER icons are created
    -- The thread will run when baseFunc yields at HandleScreenInput
    thread(function()
        wait(0.1)  -- Brief delay to ensure all icons are created

        if not AccessibilityEnabled or not AccessibilityEnabled() then return end
        if not ScreenAnchors or not ScreenAnchors.TraitTrayScreen then return end

        _Log("[SCREEN-OPEN] TraitTrayScreen")

        -- Count visible traits and add OnMouseOver to each icon
        local traitCount = 0
        local icons = ScreenAnchors.TraitTrayScreen.Icons
        if icons then
            for iconId, icon in pairs(icons) do
                if icon and icon.TraitData and not icon.TraitData.Hidden then
                    traitCount = traitCount + 1
                    icon.OnMouseOverFunctionName = "AccessibleTraitTrayMouseOver"
                    AttachLua({ Id = icon.Id, Table = icon })
                end
            end
        end

        -- Add OnMouseOver to close button
        local components = ScreenAnchors.TraitTrayScreen.Components
        if components and components.CloseButton then
            components.CloseButton.OnMouseOverFunctionName = "AccessibleTraitTrayCloseMouseOver"
            AttachLua({ Id = components.CloseButton.Id, Table = components.CloseButton })
        end

        -- Announce screen open with trait count
        if traitCount > 0 then
            PrismSilence()
            PrismSpeak(string.format(UIStrings.BoonTrayFmt, traitCount))
        end
    end)

    baseFunc(args)  -- This blocks until screen closes (HandleScreenInput yields)
end)

-- ============================================================
-- Wrap SetupMetaIconTrayTooltip to store upgrade name on button
-- ============================================================
ModUtil.WrapBaseFunction("SetupMetaIconTrayTooltip", function(baseFunc, button, upgradeName, upgradeData, offsetX, args)
    baseFunc(button, upgradeName, upgradeData, offsetX, args)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end

    -- Store the upgrade name on the button for later lookup
    if button then
        button._accessUpgradeName = upgradeName
    end
end)

-- ============================================================
-- Wrap MouseOverMetaIconTray to speak Mirror/Pact upgrade info
-- ============================================================
ModUtil.WrapBaseFunction("MouseOverMetaIconTray", function(baseFunc, button)
    baseFunc(button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not button then return end

    local upgradeName = button._accessUpgradeName
    if not upgradeName then return end

    local speech = GameTextName(upgradeName) or upgradeName
    local level = GetNumMetaUpgrades(upgradeName)
    if level > 0 then
        speech = speech .. ", " .. string.format(UIStrings.LevelFmt, level)
    end
    local desc = GameMetaUpgradeDescription(upgradeName, true)
    if desc then speech = speech .. ". " .. desc end

    _Log("[NAV] TraitTray Meta: " .. speech)
    PrismSilence()
    PrismSpeak(speech)
end)
