--[[
Mod: AccessibleContractor
Author: Accessibility Layer
Version: 9

Provides screen reader accessibility for the House Contractor (GhostAdmin) screen.
- Speaks item name and cost when cursor moves over items
- Press Special (Y button on controller / Right Click on keyboard) to hear item description
- Speaks category name when switching categories
- Names and descriptions are the game's own text (GameText.lua)
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- Text id of the item on a button. Music tracks have another name than their data.
local function ItemTextId(button)
    return GameTextBox(button.Id) or button.DisplayName or button.Data and button.Data.Name
end

-- Suppress counter for first auto-focused item after category switch / screen open
-- (prevents the category/open announcement from being interrupted)
suppressContractorHoverCount = 0

-- Wrap the existing MouseOverGhostAdminItem to add speech
ModUtil.WrapBaseFunction("MouseOverGhostAdminItem", function(baseFunc, button)
    baseFunc(button)

    if not AccessibilityEnabled or not AccessibilityEnabled() or not button then
        return
    end

    if suppressContractorHoverCount > 0 then
        suppressContractorHoverCount = suppressContractorHoverCount - 1
        return
    end

    local textId = ItemTextId(button)
    local speech = GameTextName(textId)
    if not speech then return end

    local item = button.Data
    if item then
        if GameState.CosmeticsAdded[item.Name] then
            speech = speech .. ", " .. UIStrings.Purchased
            if item.Removable then
                local active = GameState.Cosmetics and GameState.Cosmetics[item.Name]
                speech = speech .. ", " .. (active and UIStrings.ActiveRemovable or UIStrings.CanReAdd)
            end
        elseif button.Free then
            speech = speech .. ", " .. UIStrings.Free
        elseif item.ResourceCost then
            speech = speech .. ", " .. GameResourceAmount(item.ResourceName, item.ResourceCost)
            if not HasResource(item.ResourceName, item.ResourceCost) then
                speech = speech .. ", " .. UIStrings.CannotAfford
            end
        end
    end

    local description = GameTextBoxDescription(button.Id) or GameTextDescription(textId, item)
    if description then speech = speech .. ". " .. description end

    PrismSilence()
    PrismSpeak(speech)
end)

-- Speak category name + first item name when switching categories
ModUtil.WrapBaseFunction("DisplayCosmetics", function(baseFunc, screen, slotName)
    _Log("[WRAP] DisplayCosmetics category: " .. tostring(slotName))
    baseFunc(screen, slotName)

    -- Fix: Add OnMouseOverFunctionName + AttachLua to ALL PurchaseButton components
    -- The base game only sets this on AVAILABLE (unpurchased) items.
    -- Purchased items don't get OnMouseOverFunctionName, so in endgame saves where
    -- most items are purchased, the accessibility mod can't read them.
    if AccessibilityEnabled and AccessibilityEnabled() and screen and screen.Components then
        local components = screen.Components
        for i = 1, screen.NumItems or 0 do
            local key = "PurchaseButton" .. i
            local comp = components[key]
            if comp and comp.Id and not comp.OnMouseOverFunctionName then
                comp.OnMouseOverFunctionName = "MouseOverGhostAdminItem"
                AttachLua({ Id = comp.Id, Table = comp })
            end
        end
    end

    if AccessibilityEnabled and AccessibilityEnabled() and slotName then
        local speech = string.format(UIStrings.CategoryFmt, GameTextName(slotName) or slotName)
        -- Get first item name to combine with category name
        local firstComp = screen and screen.Components and screen.Components["PurchaseButton1"]
        local firstName = firstComp and GameTextName(ItemTextId(firstComp))
        if firstName then speech = speech .. ", " .. firstName end
        -- Prepend open speech if this is the first category after screen open
        if _contractorOpenSpeech then
            speech = _contractorOpenSpeech .. ", " .. speech
            _contractorOpenSpeech = nil
        end
        PrismSilence()
        PrismSpeak(speech)
        -- Suppress the first auto-focused item so category announcement isn't interrupted
        suppressContractorHoverCount = 1
    end
end)

-- Store open speech text; DisplayCosmetics will combine it with category + first item
_contractorOpenSpeech = nil

-- Speak when the House Contractor screen opens
ModUtil.WrapBaseFunction("OpenGhostAdminScreen", function(baseFunc, defaultCategory)
    _Log("[SCREEN-OPEN] House Contractor (OpenGhostAdminScreen)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        local openText = UIStrings.HouseContractor
        if GameState and GameState.Resources and GameState.Resources.Gems then
            openText = openText .. ", " .. string.format(UIStrings.GemsAvailableFmt, GameState.Resources.Gems)
        end
        _contractorOpenSpeech = openText
    end
    return baseFunc(defaultCategory)
end)
