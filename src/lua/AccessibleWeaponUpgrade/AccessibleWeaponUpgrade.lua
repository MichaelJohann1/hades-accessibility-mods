--[[
Mod: AccessibleWeaponUpgrade
Author: Accessibility Layer
Version: 1

Provides screen reader accessibility for the Weapon Upgrade Screen (weapon aspects).
- Wraps ShowWeaponUpgradeScreen to speak screen name + weapon + Titan Blood count
- Uses component-name-filtered OnMouseOver for PurchaseButton slots (BoonSlot1-4)
- Speaks aspect name + level + equipped status + cost + affordability + description
- Speaks upgrade confirmation after HandleUpgradeWeaponUpgradeSelection
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- The component of an aspect's row. The game writes the name and description of
-- the aspect, or of the riddle that stands in for a hidden one, into its box.
local function AspectRow(itemIndex)
    local screen = ScreenAnchors.WeaponUpgradeScreen
    return screen and screen.Components and screen.Components["PurchaseButton" .. itemIndex]
end

local function AspectName(weaponName, itemIndex)
    local row = AspectRow(itemIndex)
    local itemData = WeaponUpgradeData[weaponName][itemIndex]
    return row and GameTextName((GameTextBox(row.Id)))
        or GameTraitName(itemData.TraitName or itemData.RequiredInvestmentTraitName)
        or string.format(UIStrings.AspectFmt, itemIndex)
end

-- "Aspect of Nemesis. Equipped. Level 2. Upgrade: 3 Titan Blood. <description>"
local function BuildAspectSpeech(weaponName, itemIndex)
    if not WeaponUpgradeData[weaponName] or not WeaponUpgradeData[weaponName][itemIndex] then return "" end

    local speech = AspectName(weaponName, itemIndex)
    if IsBuyWeaponUpgradeDisabled(weaponName, itemIndex) then
        speech = GameTextSentence(speech) .. " " .. UIStrings.Locked
    else
        local unlocked = IsWeaponUpgradeUnlocked(weaponName, itemIndex)
        local level = GetWeaponUpgradeLevel(weaponName, itemIndex) or 0
        if IsWeaponUpgradeEquipped(weaponName, itemIndex) then
            speech = speech .. ". " .. UIStrings.Equipped
        end
        if not unlocked then
            speech = speech .. ". " .. UIStrings.NotUnlocked
        elseif level > 0 then
            speech = speech .. ". " .. string.format(UIStrings.LevelFmt, level)
        end
        if unlocked and IsWeaponUpgradeMaxed(weaponName, itemIndex) then
            speech = speech .. ", " .. UIStrings.MaxLevel
        elseif not unlocked or CanUpgradeWeaponUpgrade(weaponName, itemIndex) then
            local cost = GetNextWeaponUpgradeKeyCost(weaponName, itemIndex) or 0
            if cost > 0 then
                speech = speech .. ". " .. string.format(unlocked and UIStrings.TitanBloodUpgradeFmt or UIStrings.TitanBloodUnlockFmt, cost)
                if not HasResource("SuperLockKeys", cost) then
                    speech = speech .. ". " .. UIStrings.CannotAfford
                end
            end
        end
    end

    local row = AspectRow(itemIndex)
    local desc = row and GameTextBoxDescription(row.Id)
    return desc and speech .. ". " .. desc or speech
end

-- ============================================================
-- Track which weapon is being shown (set by ShowWeaponUpgradeScreen wrapper)
-- ============================================================
local _currentUpgradeWeapon = nil

-- ============================================================
-- OnMouseOver handler for weapon aspect slots
-- Component names: BoonSlot1_WeaponSelect through BoonSlot4_WeaponSelect
-- ============================================================
OnMouseOver{ "BoonSlot1_WeaponSelect BoonSlot2_WeaponSelect BoonSlot3_WeaponSelect BoonSlot4_WeaponSelect",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then return end
        if not IsScreenOpen("WeaponUpgradeScreen") then return end
        if not triggerArgs or not triggerArgs.triggeredById then return end
        if not ScreenAnchors.WeaponUpgradeScreen or not ScreenAnchors.WeaponUpgradeScreen.Components then return end

        local weaponName = _currentUpgradeWeapon
        if not weaponName then return end

        -- Find which item index this component belongs to
        local components = ScreenAnchors.WeaponUpgradeScreen.Components
        local itemIndex = nil
        for i = 1, 4 do
            local key = "PurchaseButton" .. i
            if components[key] and components[key].Id == triggerArgs.triggeredById then
                itemIndex = i
                break
            end
        end
        if not itemIndex then return end

        local speech = BuildAspectSpeech(weaponName, itemIndex)
        if speech ~= "" then
            PrismSilence()
            PrismSpeak(speech)
        end
    end
}

-- ============================================================
-- OnMouseOver handler for upgrade arrows (WeaponLevelUpArrowRight, WeaponUnlockRight)
-- ============================================================
OnMouseOver{ "WeaponLevelUpArrowRight WeaponUnlockRight",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then return end
        if not IsScreenOpen("WeaponUpgradeScreen") then return end
        if not triggerArgs or not triggerArgs.triggeredById then return end
        if not ScreenAnchors.WeaponUpgradeScreen or not ScreenAnchors.WeaponUpgradeScreen.Components then return end

        local weaponName = _currentUpgradeWeapon
        if not weaponName then return end

        -- Find which upgrade button this is
        local components = ScreenAnchors.WeaponUpgradeScreen.Components
        local itemIndex = nil
        for i = 1, 4 do
            local key = "PurchaseButton" .. i .. "Upgrade"
            if components[key] and components[key].Id == triggerArgs.triggeredById then
                itemIndex = i
                break
            end
        end
        if not itemIndex then return end

        local isUnlocked = IsWeaponUpgradeUnlocked and IsWeaponUpgradeUnlocked(weaponName, itemIndex)
        local aspectName = AspectName(weaponName, itemIndex)
        local cost = GetNextWeaponUpgradeKeyCost and GetNextWeaponUpgradeKeyCost(weaponName, itemIndex) or 0
        local canAfford = HasResource and HasResource("SuperLockKeys", cost)

        local speech = ""
        if isUnlocked then
            speech = string.format(UIStrings.UpgradeAspectFmt, aspectName, cost)
        else
            speech = string.format(UIStrings.UnlockAspectFmt, aspectName, cost)
        end
        if not canAfford then
            speech = speech .. ", " .. UIStrings.CannotAfford
        end

        PrismSilence()
        PrismSpeak(speech)
    end
}

-- ============================================================
-- Wrap ShowWeaponUpgradeScreen to announce screen + weapon
-- ============================================================
ModUtil.WrapBaseFunction("ShowWeaponUpgradeScreen", function(baseFunc, args)
    _Log("[SCREEN-OPEN] Weapon Upgrade (ShowWeaponUpgradeScreen) weapon=" .. tostring(args and args.WeaponName or "nil"))
    local weaponName = args and args.WeaponName or "Unknown"
    _currentUpgradeWeapon = weaponName

    if AccessibilityEnabled and AccessibilityEnabled() then
        local displayName = GameTextName(weaponName) or weaponName
        local titanBlood = 0
        if GameState and GameState.Resources and GameState.Resources.SuperLockKeys then
            titanBlood = GameState.Resources.SuperLockKeys
        end
        PrismSilence()
        PrismSpeak(string.format(UIStrings.WeaponAspectsOpenFmt, displayName, titanBlood))
    end

    baseFunc(args)
end)

-- ============================================================
-- Wrap HandleUpgradeWeaponUpgradeSelection to speak result
-- ============================================================
ModUtil.WrapBaseFunction("HandleUpgradeWeaponUpgradeSelection", function(baseFunc, screen, button)
    baseFunc(screen, button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not button then return end

    local weaponName = button.WeaponName
    local itemIndex = button.Index
    if not weaponName or not itemIndex then return end

    -- After the base function, speak updated state
    wait(0.1)
    local speech = BuildAspectSpeech(weaponName, itemIndex)
    if speech ~= "" then
        PrismSilence()
        PrismSpeak(speech)
    end
end)

-- ============================================================
-- Wrap HandleWeaponUpgradeSelection to speak equip result
-- ============================================================
ModUtil.WrapBaseFunction("HandleWeaponUpgradeSelection", function(baseFunc, screen, button)
    local prevEquipped = GetEquippedWeaponTraitIndex and GetEquippedWeaponTraitIndex(button.WeaponName)
    baseFunc(screen, button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not button then return end

    local weaponName = button.WeaponName
    local itemIndex = button.Index
    if not weaponName or not itemIndex then return end

    local nowEquipped = GetEquippedWeaponTraitIndex and GetEquippedWeaponTraitIndex(weaponName)
    if nowEquipped ~= prevEquipped and nowEquipped == itemIndex then
        local aspectName = AspectName(weaponName, itemIndex)
        PrismSilence()
        PrismSpeak(string.format(UIStrings.EquippedFmt, aspectName))
    end
end)
