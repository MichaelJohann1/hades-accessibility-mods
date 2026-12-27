--[[
Mod: AccessibleWell
Author: Accessibility Layer
Version: 1

Provides screen reader accessibility for the Well of Charon shop screen ("Store").
- Wraps CreateStoreButtons to add OnMouseOverFunctionName + AttachLua to PurchaseButtons
- Speaks item name + description + cost + duration + affordability on cursor navigation
- Names and descriptions are the game's own text (GameText.lua)
- Speaks "Well of Charon" on screen open
- Labels the Reroll button
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- Suppress counter for first auto-hover when Well opens
suppressWellHoverCount = 0

-- Pending open speech — first item handler combines it with first item
_wellOpenSpeech = nil

-- Mouse over handler for Well of Charon purchase buttons
function AccessibleWellItemMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() or not button then
        return
    end

    if suppressWellHoverCount > 0 then
        suppressWellHoverCount = suppressWellHoverCount - 1
        if not _wellOpenSpeech then return end
    end

    local upgradeData = button.Data
    if not upgradeData then
        -- Even without Data, still consume pending open speech
        if _wellOpenSpeech then
            PrismSilence()
            PrismSpeak(_wellOpenSpeech)
            _wellOpenSpeech = nil
        end
        return
    end

    local speech = GameTextName(upgradeData.Name) or GameTraitName(upgradeData) or upgradeData.Name or ""
    local description = GameTextBoxDescription(button.Id)
    if description then speech = speech .. ". " .. description end

    -- Add cost (cost may be on button directly or on button.Data)
    local itemCost = button.Cost or (upgradeData and upgradeData.Cost) or 0
    local healthCost = button.HealthCost or (upgradeData and upgradeData.HealthCost) or 0
    if itemCost > 0 then
        speech = speech .. " " .. GameResourceAmount("Money", itemCost)
    elseif healthCost > 0 then
        speech = speech .. " " .. string.format(UIStrings.CostHealthFmt, healthCost)
    end

    -- Check affordability
    if itemCost > 0 then
        local currentMoney = 0
        if CurrentRun and CurrentRun.Money then
            currentMoney = CurrentRun.Money
        end
        if currentMoney < itemCost then
            speech = speech .. ", " .. UIStrings.CannotAfford
        end
    end

    -- Sold out check
    if button.SoldOut or (upgradeData and upgradeData.SoldOut) then
        speech = speech .. ", " .. UIStrings.SoldOut
    end

    if speech ~= "" then
        if _wellOpenSpeech then
            speech = GameTextSentence(_wellOpenSpeech) .. " " .. speech
            _wellOpenSpeech = nil
        end
        GameTextSpeak(speech, GameTextBoxTips(button.Id))
    end
end

-- Wrap CreateStoreButtons to add accessibility to Well of Charon
ModUtil.WrapBaseFunction("CreateStoreButtons", function(baseFunc)
    baseFunc()

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return
    end

    -- Access the store screen
    local store = nil
    if CurrentRun and CurrentRun.CurrentRoom and CurrentRun.CurrentRoom.Store then
        store = CurrentRun.CurrentRoom.Store
    end
    if not store or not store.Screen or not store.Screen.Components then
        return
    end

    local components = store.Screen.Components
    local storeOptions = store.StoreOptions
    if not storeOptions then return end

    local firstButtonId = nil

    for itemIndex = 1, #storeOptions do
        local purchaseKey = "PurchaseButton" .. itemIndex
        local comp = components[purchaseKey]
        if comp and comp.Id then
            -- Store cost and health cost on button for the handler
            local upgradeData = storeOptions[itemIndex]
            if upgradeData then
                -- Cost info is calculated in CreateStoreButtons — read from component
                -- The cost is stored on comp.Cost or computed from upgradeData
                if not comp.Cost and upgradeData.Cost then
                    comp.Cost = upgradeData.Cost
                end
                if not comp.HealthCost and upgradeData.HealthCost then
                    comp.HealthCost = upgradeData.HealthCost
                end
            end

            comp.OnMouseOverFunctionName = "AccessibleWellItemMouseOver"
            AttachLua({ Id = comp.Id, Table = comp })

            if not firstButtonId then
                firstButtonId = comp.Id
            end
        end
    end

    -- Label the Reroll button if present
    local rerollPanel = components["RerollPanel"]
    if rerollPanel and rerollPanel.Id then
        rerollPanel.OnMouseOverFunctionName = "AccessibleRerollMouseOver"
        AttachLua({ Id = rerollPanel.Id, Table = rerollPanel })
    end

    -- Build open speech with captured flavor text (CreateTextBox already fired during baseFunc)
    if _wellOpening then
        local currentMoney = 0
        if CurrentRun and CurrentRun.Money then
            currentMoney = CurrentRun.Money
        end
        local speech = UIStrings.WellOfCharon .. ", " .. string.format(UIStrings.ObolsAvailableFmt, currentMoney)
        local flavor = GameTextTakeFlavor()
        if flavor then speech = speech .. ". " .. flavor end
        _wellOpenSpeech = speech
        _wellOpening = false
    end

    -- Suppress the first OnMouseOver so initial cursor doesn't interrupt flavor text
    suppressWellHoverCount = 1
end)

-- ============================================================
-- Announce what was received from Fateful Twist (RandomStoreItem)
-- and other consumable purchases.
-- AwardRandomStoreItem picks a random trait or consumable and
-- grants it. We set a flag so AccessibleNotifications' AddTraitToHero
-- wrapper doesn't suppress the "Acquired:" speech (it normally
-- suppresses when Store screen is open).
-- ============================================================
_wellAwardingRandomItem = false

ModUtil.WrapBaseFunction("AwardRandomStoreItem", function(baseFunc, consumableItem, useFunctionArgs, user)
    _wellAwardingRandomItem = true
    baseFunc(consumableItem, useFunctionArgs, user)
    _wellAwardingRandomItem = false
end)

-- ============================================================
-- Wrap PurchaseConsumableItem to announce consumable effects
-- (heal amount, max health gain, resource gains, etc.)
-- This fires when the player picks up/uses a consumable drop.
-- ============================================================
ModUtil.WrapBaseFunction("PurchaseConsumableItem", function(baseFunc, currentRun, consumableItem, args)
    -- Only announce during Store purchases (Well of Charon / Charon shop)
    -- Regular room pickups are already handled by AccessibleNotifications wrappers
    if not IsScreenOpen or not IsScreenOpen("Store") then
        baseFunc(currentRun, consumableItem, args)
        return
    end

    -- Record health before purchase for heal tracking
    local healthBefore = 0
    local maxHealthBefore = 0
    if CurrentRun and CurrentRun.Hero then
        healthBefore = CurrentRun.Hero.Health or 0
        maxHealthBefore = CurrentRun.Hero.MaxHealth or 0
    end

    baseFunc(currentRun, consumableItem, args)

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return
    end

    if not consumableItem then return end

    -- Check what changed
    local health = CurrentRun and CurrentRun.Hero and CurrentRun.Hero.Health or 0
    local maxHealth = CurrentRun and CurrentRun.Hero and CurrentRun.Hero.MaxHealth or 0
    local healed = math.floor(health - healthBefore)
    local change = nil
    if maxHealth > maxHealthBefore then
        change = string.format(UIStrings.MaxHealthGainFmt, math.floor(maxHealth - maxHealthBefore))
    elseif healed > 0 then
        change = string.format(UIStrings.HealedFmt, healed, math.floor(health))
    elseif healed < 0 then
        -- Price of Midas
        change = string.format(UIStrings.LostHealthFmt, -healed, math.floor(health))
    end

    -- Resource gains (Gems, Darkness) are handled by AccessibleNotifications AddResource wrapper
    -- Obol gains (Price of Midas payout) are handled by AccessibleNotifications AddMoney wrapper

    if change then
        local itemName = GameTextName(consumableItem.Name)
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak((itemName and itemName .. ": " or "") .. change)
    end
end)

-- Wrap ShowStoreScreen — set flag so CreateStoreButtons wrapper can build speech
-- (baseFunc blocks in HandleScreenInput; CreateTextBox captures flavor text during baseFunc)
_wellOpening = false

ModUtil.WrapBaseFunction("ShowStoreScreen", function(baseFunc)
    _Log("[SCREEN-OPEN] Well of Charon (ShowStoreScreen)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        _wellOpening = true
    end
    baseFunc()
    _wellOpening = false
end)
