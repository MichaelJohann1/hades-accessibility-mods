--[[
Mod: AccessibleQuestLog
Author: Accessibility Layer
Version: 2

Provides screen reader accessibility for the Fated List of Minor Prophecies (QuestLog) screen.
- Speaks quest name, description, status, and reward when cursor moves over quest entries
- Names and descriptions are the game's own text (GameText.lua)
- Speaks "Fated List" when screen opens
- Speaks page info when scrolling
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- Pending open speech — first MouseOverQuest combines it with first quest
_questLogOpenSpeech = nil

-- Wrap MouseOverQuest to add speech (the game already sets OnMouseOverFunctionName on quest buttons)
ModUtil.WrapBaseFunction("MouseOverQuest", function(baseFunc, button)
    baseFunc(button)

    if not AccessibilityEnabled or not AccessibilityEnabled() or not button then
        return
    end

    local questData = button.Data
    if not questData or not questData.Name then
        return
    end

    local speech = GameTextName(questData.Name) or questData.Name
    local description = GameTextDescription(questData.Name, questData)
    if description then speech = GameTextSentence(speech) .. " " .. description end
    speech = GameTextSentence(speech)

    -- Add status
    if GameState and GameState.QuestStatus then
        local status = GameState.QuestStatus[questData.Name]
        if status == "CashedOut" then
            speech = speech .. " " .. UIStrings.Completed
        elseif IsGameStateEligible and IsGameStateEligible(CurrentRun, questData, questData.CompleteGameStateRequirements) then
            speech = speech .. " " .. UIStrings.ReadyToCollect
        else
            speech = speech .. " " .. UIStrings.InProgress
        end
    end

    -- Add reward info
    if questData.RewardResourceName and questData.RewardResourceAmount then
        speech = speech .. ", " .. string.format(UIStrings.RewardFmt, GameResourceAmount(questData.RewardResourceName, questData.RewardResourceAmount))
    end

    if _questLogOpenSpeech then
        speech = _questLogOpenSpeech .. ", " .. speech
        _questLogOpenSpeech = nil
    end
    PrismSilence()
    PrismSpeak(speech)
end)

-- Speak when the QuestLog screen opens
ModUtil.WrapBaseFunction("OpenQuestLogScreen", function(baseFunc, args)
    _Log("[SCREEN-OPEN] Fated List (OpenQuestLogScreen)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        _questLogOpenSpeech = UIStrings.FatedList
    end
    return baseFunc(args)
end)

-- Speak page info when scrolling
ModUtil.WrapBaseFunction("QuestLogScrollUp", function(baseFunc, screen, button)
    baseFunc(screen, button)
    if AccessibilityEnabled and AccessibilityEnabled() and screen then
        local page = math.floor(screen.ScrollOffset / screen.ItemsPerPage) + 1
        local totalPages = math.ceil(screen.NumItems / screen.ItemsPerPage)
        PrismSpeak(string.format(UIStrings.PageFmt, page, totalPages))
    end
end)

ModUtil.WrapBaseFunction("QuestLogScrollDown", function(baseFunc, screen, button)
    baseFunc(screen, button)
    if AccessibilityEnabled and AccessibilityEnabled() and screen then
        local page = math.floor(screen.ScrollOffset / screen.ItemsPerPage) + 1
        local totalPages = math.ceil(screen.NumItems / screen.ItemsPerPage)
        PrismSpeak(string.format(UIStrings.PageFmt, page, totalPages))
    end
end)
