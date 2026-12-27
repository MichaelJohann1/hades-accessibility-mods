--[[
Mod: AccessibleBoons
Author: Accessibility Layer
Version: 15

Speaks the screens where Zagreus picks a boon, a hammer upgrade, a Chaos boon or a
Pom of Power upgrade (UpgradeChoice.lua). Opening one speaks the title and the quote
at the top, then the first choice. Moving between choices speaks the rarity, name and
description with its values, then each tooltip the game shows beside it. All of that
is the game's own text (see GameText.lua). Also speaks the reroll button.
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- The trait as Zagreus has it now, or nil.
local function OwnedTrait(traitName)
    local traits = CurrentRun.Hero.TraitDictionary and CurrentRun.Hero.TraitDictionary[traitName]
    return traits and traits[1]
end

-- The entry of LootData.UpgradeOptions the game made this button from.
local function OptionOf(button)
    local components = ScreenAnchors.ChoiceScreen and ScreenAnchors.ChoiceScreen.Components or {}
    for i, option in ipairs(button.LootData and button.LootData.UpgradeOptions or {}) do
        if components["PurchaseButton" .. i] == button then return option end
    end
    return {}
end

-- A prophecy on the Fated List asks for this boon, which the game marks with an icon.
local function IsWantedByQuest(traitName)
    return traitName ~= nil and not GameState.TraitsTaken[traitName] and HasActiveQuestForTrait(traitName)
end

-- "Rare. Lightning Strike. <description>", and with a Pom of Power "Rare. Lightning
-- Strike lv.1 to lv.2. ...". Second result: the tooltips to speak after it.
local function BuildBoonSpeech(button)
    local data = button and button.Data
    if not data then return nil end

    local option = OptionOf(button)
    local rarity = GameTraitRarity(data) or GameTextName(option.Rarity)
    if button.LootData and button.LootData.StackOnly then
        -- data has the rarity a new boon would get, not that of the one he has.
        local owned = OwnedTrait(data.Name)
        if owned then rarity = GameTraitRarity(owned) end
    elseif button.Type == "Consumable" or data.Frame == "Hammer" then
        rarity = nil
    end
    local parts = { rarity or "" }

    -- The game writes the levels after the name, and has a name for each Chaos pair.
    local _, values = GameTextBox(button.Id)
    values = type(values) == "table" and values or {}
    local name
    if values.NewLevel then
        name = GameTextName("TraitLevel_Upgrade", values)
    elseif data.TraitToReplace and values.Level then
        name = GameTextName("TraitLevel_Exchange", values)
    elseif values.Curse and values.Blessing then
        name = GameTextName("ChaosCombo_" .. values.Curse .. "_" .. values.Blessing)
    end
    parts[2] = name or GameTraitName(data) or GameTextName(data.Name) or data.Name or ""

    if data.TraitToReplace then
        parts[3] = GameTextName("ReplaceTraitPrefix") .. " " .. (GameTraitName(data.TraitToReplace) or "")
            .. ", " .. (GameTextName(data.OldRarity) or "")
    end
    parts[#parts + 1] = GameTextBoxDescription(button.Id) or GameTraitDescription(data.Name) or ""

    local speech = ""
    for _, part in ipairs(parts) do
        if part ~= "" then speech = (speech ~= "" and GameTextSentence(speech) .. " " or "") .. part end
    end

    -- With the Approval Process condition some choices are locked, and the game shows
    -- no tooltips for them.
    if option.Blocked then return UIStrings.Blocked .. ". " .. speech, {} end

    local tips = GameTextBoxTips(button.Id)
    local blessing = data.OnExpire and data.OnExpire.TraitData
    if IsWantedByQuest(data.Name) or IsWantedByQuest(blessing and blessing.Name) then
        tips[#tips + 1] = GameTextSentence(GameTextName("QuestItem")) .. " " .. (GameTextDescription("QuestItem") or "")
    end
    return speech, tips
end

-- Hovers to skip after the screen opens, so placing the cursor does not cut off the
-- opening line. Other mods set it too.
suppressBoonHoverCount = 0

function AccessibleBoonMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() or not button then
        return
    end

    if suppressBoonHoverCount > 0 then
        suppressBoonHoverCount = suppressBoonHoverCount - 1
        return
    end

    local speech, tips = BuildBoonSpeech(button)
    if speech and speech ~= "" then
        _Log("[NAV] BoonMenu item: " .. speech)
        GameTextSpeak(speech, tips)
    end
end

-- Wrap CreateBoonLootButtons to add OnMouseOverFunctionName + AttachLua
ModUtil.WrapBaseFunction("CreateBoonLootButtons", function(baseFunc, lootData, reroll)
    baseFunc(lootData, reroll)

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return
    end

    _Log("[SCREEN-OPEN] BoonMenu (CreateBoonLootButtons fired, reroll=" .. tostring(reroll) .. ")")

    local screen = ScreenAnchors and ScreenAnchors.ChoiceScreen
    if not screen or not screen.Components then
        return
    end

    local components = screen.Components
    local firstButton = nil
    for i = 1, 5 do
        local comp = components["PurchaseButton" .. i]
        if comp and comp.Id then
            comp.OnMouseOverFunctionName = "AccessibleBoonMouseOver"
            AttachLua({ Id = comp.Id, Table = comp })
            firstButton = firstButton or comp
        end
    end

    local rerollPanel = components["RerollPanel"]
    if rerollPanel and rerollPanel.Id then
        rerollPanel.OnMouseOverFunctionName = "AccessibleRerollMouseOver"
        AttachLua({ Id = rerollPanel.Id, Table = rerollPanel })
    end

    suppressBoonHoverCount = 1

    -- The title, the quote, then the first choice, in one go.
    local title = LootData[lootData.Name].MenuTitle or "UpgradeChoiceMenu_Title_" .. lootData.Name
    local speech = GameTextName(title) or GameTextName(lootData.Name) or ""
    local flavor = GameTextTakeFlavor()
    if flavor then speech = speech .. (speech ~= "" and ". " or "") .. flavor end
    local boonSpeech, tips = BuildBoonSpeech(firstButton)
    if boonSpeech then speech = speech .. (speech ~= "" and ". " or "") .. boonSpeech end
    if speech ~= "" then
        GameTextSpeak((speech:gsub("([%.!%?])%. ", "%1 ")), tips)
    end
end)

-- Mouse over handler for the Reroll (Fated Persuasion) button. The Well of Charon and
-- the Pool of Purging use it too.
function AccessibleRerollMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() or not button then
        return
    end
    local speech = GameTextName("RerollPanelMetaUpgrade")
    if button.Cost and button.Cost < 0 then
        speech = speech .. ", " .. UIStrings.Blocked
    elseif button.Cost then
        speech = speech .. ", " .. string.format(UIStrings.RerollCostFmt, button.Cost, CurrentRun.NumRerolls or 0)
    end
    PrismSilence()
    PrismSpeak(speech)
end
