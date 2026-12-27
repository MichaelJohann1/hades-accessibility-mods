--[[
Mod: AccessiblePool
Author: Accessibility Layer
Version: 3

Provides screen reader accessibility for the Purging Pool (Sell Trait Menu).
- Uses component-name-filtered OnMouseOver for SellSlot1-3 buttons
- Speaks god name + trait name + rarity + sell value (Obols) on cursor navigation
- Filters out zero computed values
- Wraps OpenSellTraitMenu to speak screen name
- Wraps CreateSellButtons to label the Reroll button
- Wraps HandleSellChoiceSelection to speak sell confirmation
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- "Zeus - Lightning Strike"
local function BoonName(traitName)
    local name = GameTraitName(traitName) or traitName
    local god = GameTraitGods(traitName)
    return god and god .. " - " .. name or name
end

-- "Common. Zeus - Lightning Strike. <description>, Sell for 50 Obols"
local function BuildSellSpeech(button)
    local speech = BoonName(button.UpgradeName)
    if button.Rarity then
        speech = (GameTraitRarity(TraitData[button.UpgradeName] or {}, button.Rarity) or button.Rarity) .. ". " .. speech
    end
    local desc = GameTextBoxDescription(button.Id)
    if desc then speech = speech .. ". " .. desc end
    if (button.Value or 0) > 0 then
        speech = speech .. ", " .. string.format(UIStrings.SellForFmt, button.Value)
    end
    return speech
end

-- Suppress counter for first auto-hover when Pool opens
suppressSellHoverCount = 0

-- ============================================================
-- OnMouseOver handler for sell trait slots
-- ============================================================
OnMouseOver{ "SellSlot1 SellSlot2 SellSlot3",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then return end
        if suppressSellHoverCount > 0 then
            suppressSellHoverCount = suppressSellHoverCount - 1
            return
        end
        if not IsScreenOpen("SellTraitMenu") then return end
        if not triggerArgs or not triggerArgs.triggeredById then return end
        if not ScreenAnchors.SellTraitScreen or not ScreenAnchors.SellTraitScreen.Components then return end

        local components = ScreenAnchors.SellTraitScreen.Components
        -- Find which purchase button this is
        local button = nil
        for i = 1, 3 do
            local key = "PurchaseButton" .. i
            if components[key] and components[key].Id == triggerArgs.triggeredById then
                button = components[key]
                break
            end
        end
        if not button then return end

        GameTextSpeak(BuildSellSpeech(button), GameTextBoxTips(button.Id))
    end
}

-- ============================================================
-- Wrap OpenSellTraitMenu — set flag so CreateSellButtons can build speech
-- (baseFunc blocks; CreateTextBox captures flavor text during baseFunc)
-- ============================================================
_sellTraitOpening = false

ModUtil.WrapBaseFunction("OpenSellTraitMenu", function(baseFunc)
    _Log("[SCREEN-OPEN] Purging Pool (OpenSellTraitMenu)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        _sellTraitOpening = true
    end
    baseFunc()
    _sellTraitOpening = false
end)

-- ============================================================
-- Wrap CreateSellButtons to label the Reroll button and speak open announcement
-- (runs after CreateTextBox has captured the flavor text for GameTextTakeFlavor)
-- ============================================================
ModUtil.WrapBaseFunction("CreateSellButtons", function(baseFunc)
    baseFunc()

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not ScreenAnchors.SellTraitScreen or not ScreenAnchors.SellTraitScreen.Components then return end

    local components = ScreenAnchors.SellTraitScreen.Components
    local rerollPanel = components["RerollPanel"]
    if rerollPanel and rerollPanel.Id then
        rerollPanel.OnMouseOverFunctionName = "AccessibleRerollMouseOver"
        AttachLua({ Id = rerollPanel.Id, Table = rerollPanel })
    end

    -- Speak open announcement with correct (captured) flavor text + first item
    if _sellTraitOpening then
        local numOptions = 0
        if CurrentRun and CurrentRun.CurrentRoom and CurrentRun.CurrentRoom.SellOptions then
            for _ in pairs(CurrentRun.CurrentRoom.SellOptions) do
                numOptions = numOptions + 1
            end
        end

        local speech = GameTextName("SellTrait_Title")
        local flavor = GameTextTakeFlavor()
        if flavor then speech = speech .. ". " .. flavor end
        speech = GameTextSentence(speech) .. " "
        if numOptions > 0 then
            speech = speech .. string.format(UIStrings.BoonsToSellFmt, numOptions)
        else
            speech = speech .. UIStrings.SoldOut
        end

        -- Combine with first sell item
        local tips
        local firstButton = components["PurchaseButton1"]
        if firstButton and firstButton.UpgradeName then
            speech = speech .. ", " .. BuildSellSpeech(firstButton)
            tips = GameTextBoxTips(firstButton.Id)
        end

        GameTextSpeak(speech, tips)
        suppressSellHoverCount = 1
        _sellTraitOpening = false
    end
end)

-- ============================================================
-- Wrap HandleSellChoiceSelection to speak sell confirmation
-- ============================================================
ModUtil.WrapBaseFunction("HandleSellChoiceSelection", function(baseFunc, screen, button)
    local traitName = button and button.UpgradeName or ""
    local value = button and button.Value or 0
    baseFunc(screen, button)

    if AccessibilityEnabled and AccessibilityEnabled() then
        PrismSilence()
        PrismSpeak(string.format(UIStrings.SoldFmt, BoonName(traitName), value))
    end
end)
