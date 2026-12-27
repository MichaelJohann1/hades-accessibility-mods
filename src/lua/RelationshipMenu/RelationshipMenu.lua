--[[
Mod: RelationshipMenu
Author: hllf
Version: 26

Intended as an accessibility mod. Places Zagreus's relationship status with other NPCs and other related information in a menu.
Use the mod importer to import this mod.
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

OnControlPressed{ "Gift", function(triggerArgs)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    -- Open from the Codex with Gift button (RT/R2 trigger), then close Codex and show relationships
    if IsScreenOpen("Codex") and GameState.Gift ~= nil and NumNPCWithHearts() > 0 then
        wait(0.1)
        CloseCodexScreen()
        OpenRelationshipMenu()
    end
end}

local _relationshipMenuOpen = false

function OpenRelationshipMenu(usee)
    local screen = { Components = {} }
    screen.Name = "BlindAccessibilityRelationshipMenu"
    if _relationshipMenuOpen then
        return
    end
    _relationshipMenuOpen = true
    _Log("[MENU-OPEN] RelationshipMenu (BlindAccessibilityRelationshipMenu)")
    OnScreenOpened({ Flag = screen.Name, PersistCombatUI = false })
    HideCombatUI()
    FreezePlayerUnit()
    EnableShopGamepadCursor()
    PlaySound({ Name = "/SFX/Menu Sounds/ContractorMenuOpen" })
    local components = screen.Components
    components.ShopBackgroundDim = CreateScreenComponent({ Name = "rectangle01", Group = "Asses_UI" })
    -- Close button moved off-screen (Cancel hotkey still works for closing)
    components.CloseButton = CreateScreenComponent({ Name = "ButtonClose", Group = "Asses_UI_Backing", Scale = 0.7 })
    Attach({ Id = components.CloseButton.Id, DestinationId = components.ShopBackgroundDim.Id, OffsetX = -5000, OffsetY = -5000 })
    components.CloseButton.OnPressedFunctionName = "CloseRelationshipScreen"
    components.CloseButton.ControlHotkey = "Cancel"
    SetScale({ Id = components.ShopBackgroundDim.Id, Fraction = 4 })
    SetColor({ Id = components.ShopBackgroundDim.Id, Color = {0, 0, 0, 1} })
    CreateRelationshipText(screen)

    -- TeleportCursor to first button and speak screen name + first item
    if screen.FirstButtonId then
        TeleportCursor({ DestinationId = screen.FirstButtonId })
        if AccessibilityEnabled and AccessibilityEnabled() and screen.FirstSpeechText then
            PrismSilence()
            PrismSpeak(UIStrings.Relationships .. ", " .. screen.FirstSpeechText)
        end
    end

    screen.KeepOpen = true
    HandleScreenInput( screen )
end

local giftNPCNames = {
    "NPC_Cerberus_01",
    "NPC_Achilles_01",
    "NPC_Nyx_01",
    "NPC_Thanatos_01",
    "NPC_Charon_01",
    "NPC_Hypnos_01",
    "NPC_FurySister_01",
    "NPC_Orpheus_01",
    "NPC_Dusa_01",
    "NPC_Skelly_01",
    "ZeusUpgrade",
    "PoseidonUpgrade",
    "AthenaUpgrade",
    "AphroditeUpgrade",
    "AresUpgrade",
    "ArtemisUpgrade",
    "DionysusUpgrade",
    "HermesUpgrade",
    "DemeterUpgrade",
    "TrialUpgrade",
    "NPC_Sisyphus_01",
    "NPC_Eurydice_01",
    "NPC_Patroclus_01",
    "NPC_Persephone_Home_01",
    "NPC_Hades_01",
}

function NumNPCWithHearts()
    local num = 0
    for _, npcName in ipairs(giftNPCNames) do
        if GetGiftLevel(npcName) > 0 and GetMaxGiftLevel(npcName) > 0 then
            num = num + 1
        end
    end
    return num
end

function OnRelationshipItemMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() or not button then return end
    local speech = button.displayText or ""
    _Log("[NAV] RelationshipMenu item: " .. speech)
    PrismSilence()
    PrismSpeak(speech)
end

function CreateRelationshipText(screen)
    local startY = 300
    local yIncrement = 55
    local curY = startY
    local components = screen.Components
    local itemIndex = 0

    -- Helper to create one navigable line
    local function addLine(displayText)
        itemIndex = itemIndex + 1
        local key = "RelationshipItem" .. itemIndex
        components[key] = CreateScreenComponent({
            Name = "MarketSlot",
            Group = "Asses_UI",
            Scale = 0.8,
            X = 960,
            Y = curY
        })
        components[key].displayText = displayText
        components[key].OnMouseOverFunctionName = "OnRelationshipItemMouseOver"
        AttachLua({ Id = components[key].Id, Table = components[key] })
        CreateTextBox({
            Id = components[key].Id,
            Text = displayText,
            FontSize = 24,
            Width = 720,
            OffsetX = -320,
            OffsetY = 0,
            Color = Color.White,
            Font = "AlegreyaSansSCLight",
            Group = "Asses_UI",
            ShadowBlur = 0, ShadowColor = {0,0,0,1}, ShadowOffset={0, 2},
            Justification = "Left",
        })
        if not screen.FirstButtonId then
            screen.FirstButtonId = components[key].Id
            screen.FirstSpeechText = displayText
        end
        curY = curY + yIncrement
    end

    for _, npcName in ipairs(giftNPCNames) do
        local numHearts = GetGiftLevel(npcName)
        local maxHearts = GetMaxGiftLevel(npcName)
        if numHearts > 0 and maxHearts > 0 then
            local displayText = GameTextName(npcName) .. ": "
            if IsGiftBarCompletelyUnlocked(npcName) then
                displayText = displayText .. string.format(UIStrings.HeartsOfFmt, numHearts, maxHearts)
                if numHearts == maxHearts then
                    displayText = displayText .. ", " .. GameTextName("MaxedRelationship")
                else
                    local nextGift = GiftData[npcName][numHearts + 1]
                    local resource = nextGift and nextGift.RequiredResource or "GiftPoints"
                    displayText = displayText .. ", " .. string.format(UIStrings.NextGiftFmt, GameResourceAmount(resource, GetNextGiftResourceQuantity(npcName)))
                end
            else
                displayText = displayText .. string.format(UIStrings.HeartsFmt, numHearts)
                if numHearts == GetLockedLevel(npcName) - 1 then
                    displayText = displayText .. ", " .. UIStrings.Locked
                end
            end
            addLine(displayText)
        end
    end

end

function CloseRelationshipScreen( screen, button )
    _Log("[MENU-CLOSE] RelationshipMenu (BlindAccessibilityRelationshipMenu)")
    PlaySound({ Name = "/SFX/Menu Sounds/ContractorMenuClose" })
    CloseScreen( GetAllIds( screen.Components ) )
    UnfreezePlayerUnit()
    screen.KeepOpen = false
    _relationshipMenuOpen = false
    OnScreenClosed({ Flag = screen.Name })
end
