--[[
Mod: AccessibleBoonInfo
Author: Accessibility Layer
Version: 1

Provides screen reader accessibility for the Boon Info Screen (Codex boon detail).
- Accessed from Codex by pressing a button on a god's entry
- Wraps ShowBoonInfoScreen to announce screen name + god name
- Uses OnMouseOver handler for BoonInfoButton components to speak trait names
- Wraps BoonInfoScreenNext/Previous to announce page navigation
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- ============================================================
-- Wrap the existing OnMouseOver handler for BoonInfoButton to add speech
-- The game already has an OnMouseOver handler that updates requirements.
-- We add accessibility speech on top of it.
-- ============================================================
OnMouseOver{ "BoonInfoButton",
    function(triggerArgs)
        if not AccessibilityEnabled or not AccessibilityEnabled() then return end
        if not IsScreenOpen("BoonInfoScreen") then return end
        if not triggerArgs or not triggerArgs.triggeredById then return end
        if not ScreenAnchors.BoonInfoScreen then return end

        -- Find which boon this is
        local data = nil
        for i, boonData in pairs(ScreenAnchors.BoonInfoScreen.TraitContainers) do
            if boonData.DetailsBacking and boonData.DetailsBacking.Id == triggerArgs.triggeredById then
                data = boonData
                break
            end
        end
        if not data or not data.TraitName then return end

        local traitName = data.TraitName
        local traitData = TraitData[traitName]
        local speech = GameTraitName(traitName) or traitName

        -- Rarity info
        local levels = traitData and traitData.RarityLevels
        if levels and levels.Legendary then
            speech = speech .. ". " .. (GameTraitRarity(traitData, "Legendary") or "")
        elseif levels then
            local best = levels.Heroic and "Heroic" or levels.Epic and "Epic" or levels.Rare and "Rare"
            if best then speech = speech .. ". " .. string.format(UIStrings.UpToFmt, GameTextName(best) or best) end
        end

        local description = GameTextBoxDescription(data.DetailsBacking.Id)
        if description then speech = speech .. ". " .. description end

        -- Whether the player has used this boon before
        local taken = GameState and GameState.TraitsTaken and GameState.TraitsTaken[traitName]
        speech = GameTextSentence(speech) .. " " .. (taken and UIStrings.PreviouslyAcquired or UIStrings.NotYetAcquired)

        GameTextSpeak(speech, GameTextBoxTips(data.DetailsBacking.Id))
    end
}

-- ============================================================
-- Wrap ShowBoonInfoScreen to announce screen name + god
-- ============================================================
ModUtil.WrapBaseFunction("ShowBoonInfoScreen", function(baseFunc, lootName)
    _Log("[SCREEN-OPEN] Boon Info (ShowBoonInfoScreen) loot=" .. tostring(lootName))
    if AccessibilityEnabled and AccessibilityEnabled() then
        local godName = GameTextName(lootName) or lootName
        PrismSilence()
        PrismSpeak(UIStrings.BoonInfo .. ", " .. godName .. ". " .. UIStrings.UpDownBrowse .. ".")
    end

    baseFunc(lootName)
end)

-- ============================================================
-- Wrap BoonInfoScreenNext/Previous to announce page changes
-- ============================================================
ModUtil.WrapBaseFunction("BoonInfoScreenNext", function(baseFunc, screen, button)
    baseFunc(screen, button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not screen or not screen.StartingIndex or not screen.SortedTraitIndex then return end

    local totalTraits = #screen.SortedTraitIndex
    local numPerPage = BoonInfoScreenData and BoonInfoScreenData.NumPerPage or 4
    local currentPage = math.ceil(screen.StartingIndex / numPerPage)
    local totalPages = math.ceil(totalTraits / numPerPage)
    PrismSilence()
    PrismSpeak(string.format(UIStrings.PageFmt, currentPage, totalPages))
end)

ModUtil.WrapBaseFunction("BoonInfoScreenPrevious", function(baseFunc, screen, button)
    baseFunc(screen, button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not screen or not screen.StartingIndex or not screen.SortedTraitIndex then return end

    local totalTraits = #screen.SortedTraitIndex
    local numPerPage = BoonInfoScreenData and BoonInfoScreenData.NumPerPage or 4
    local currentPage = math.ceil(screen.StartingIndex / numPerPage)
    local totalPages = math.ceil(totalTraits / numPerPage)
    PrismSilence()
    PrismSpeak(string.format(UIStrings.PageFmt, currentPage, totalPages))
end)
