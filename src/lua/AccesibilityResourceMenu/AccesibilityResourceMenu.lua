--[[
Mod: ResourceMenu
Author: hllf & JLove
Version: 27

Intended as an accessibility mod. Places game resources and other related information in a menu.
Use the mod importer to import this mod.
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- Navigation: same approach as AccessibleBroker (simple OnMouseOver + PrismSpeak).
-- No FreeFormSelect config overrides, no boundary threads.

OnControlPressed{ "MoveUp", function(triggerArgs)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if IsScreenOpen("TraitTrayScreen") then
        CloseAdvancedTooltipScreen()
        OpenAssesResourceShowerMenu()
    end
end}

OnControlPressed{ "Attack3", function(triggerArgs)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    local curMap = GetMapName({})
    if curMap:find("DeathArea", 1, true) == 1 or curMap:find("E_", 1, true) == 1 then
        OpenAssesResourceShowerMenu()
    end
end}

OnControlPressed{ "AdvancedTooltip", function(triggerArgs)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    -- When Codex is open, let the native UIScripts.lua handler open boon info.
    -- Do NOT call AttemptOpenCodexBoonInfo — handlers stack, so duplicating
    -- the call creates duplicate BoonInfoScreens.
    if IsScreenOpen("Codex") then
        return
    end
    local curMap = GetMapName({})
    if curMap:find("DeathArea", 1, true) == 1 or curMap:find("E_", 1, true) == 1 then
        return
    end
    if ( not IsInputAllowed({}) and not GameState.WaitingForChoice ) or ( CurrentDeathAreaRoom ~= nil and CurrentDeathAreaRoom.ShowResourceUIOnly ) then
        return
    end
    if ( CurrentRun ~= nil and CurrentRun.Hero ~= nil and ( IsEmpty( CurrentRun.Hero.Traits ) and GetTotalSpentMetaPoints() == 0 ) ) then
        if ScreenAnchors.TraitTrayScreen ~= nil and ScreenAnchors.TraitTrayScreen.CanClose then
            CloseAdvancedTooltipScreen()
        else
            ShowDepthCounter()
            ShowAdvancedTooltip( { AutoPin = false, } )
        end
    end
end}

local _resourceMenuOpen = false

function OpenAssesResourceShowerMenu(usee)
	local screen = { Components = {} }
	screen.Name = "BlindAccesibilityResourceMenu"

	if _resourceMenuOpen then
		return
	end
	_resourceMenuOpen = true
    _Log("[MENU-OPEN] ResourceMenu (BlindAccesibilityResourceMenu)")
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
	components.CloseButton.OnPressedFunctionName = "CloseAssesResourceShowerScreen"
	components.CloseButton.ControlHotkey = "Cancel"

	SetScale({ Id = components.ShopBackgroundDim.Id, Fraction = 4 })
	SetColor({ Id = components.ShopBackgroundDim.Id, Color = {0, 0, 0, 1} })

    CreateAssesResourceText(screen)

    -- TeleportCursor to first button and speak screen name + first item
    if screen.FirstButtonId then
        TeleportCursor({ DestinationId = screen.FirstButtonId })
        if AccessibilityEnabled and AccessibilityEnabled() and screen.FirstSpeechText then
            PrismSilence()
            PrismSpeak(UIStrings.ResourceInfo .. ", " .. screen.FirstSpeechText)
        end
    end

	screen.KeepOpen = true
	HandleScreenInput( screen )

end

function OnResourceItemMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() or not button then return end
    local speech = button.displayText or ""
    _Log("[NAV] ResourceMenu item: " .. speech)
    PrismSilence()
    PrismSpeak(speech)
end

function CreateAssesResourceText(screen)
    local startY = 300
    local yIncrement = 55
    local curY = startY
    local components = screen.Components
    local itemIndex = 0

    -- Helper to create one navigable line
    local function addLine(displayText)
        itemIndex = itemIndex + 1
        local key = "ResourceItem" .. itemIndex
        components[key] = CreateScreenComponent({
            Name = "MarketSlot",
            Group = "Asses_UI",
            Scale = 0.8,
            X = 960,
            Y = curY
        })
        components[key].displayText = displayText
        components[key].OnMouseOverFunctionName = "OnResourceItemMouseOver"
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

    local curMap = GetMapName({})
    local isRun = not string.find(curMap, "RoomPreRun") and curMap:find("DeathArea", 1, true) ~= 1 and curMap:find("E_", 1, true) ~= 1

    if isRun then
        addLine(string.format(UIStrings.ChamberFmt, GetRunDepth( CurrentRun )))
    end

    addLine(string.format(UIStrings.HealthOfFmt, CurrentRun.Hero.Health or 0, CurrentRun.Hero.MaxHealth or 0))

    if not string.find(curMap, "RoomPreRun") and curMap:find("DeathArea", 1, true) ~= 1 then
        addLine(GameTextName("ExtraChance") .. ": " .. #(CurrentRun.Hero.LastStands or {}))
        -- Fated Authority and Fated Persuasion share their charges. The Mirror allows one.
        local reroll = GetNumMetaUpgrades("RerollMetaUpgrade") > 0 and "RerollMetaUpgrade" or "RerollPanelMetaUpgrade"
        if GetNumMetaUpgrades(reroll) > 0 then
            addLine(GameTextName(reroll) .. ": " .. (CurrentRun.NumRerolls or 0))
        end
        addLine(GameResourceAmount("Money", CurrentRun.Money or 0))
    end
    if GameState.LastAwardTrait ~= nil and HeroHasTrait(GameState.LastAwardTrait) then
        local keepsake = GameState.LastAwardTrait
        addLine(string.format(UIStrings.KeepsakeFmt, GameTraitName(keepsake) or keepsake))
        local levelText = string.format(UIStrings.LevelFmt, GetKeepsakeLevel(keepsake)) .. ". "
        if IsKeepsakeMaxed(keepsake) then
            levelText = levelText .. UIStrings.MaxLevel
        else
            levelText = levelText .. GameTextName("Keepsake_Level_Progress", { Chambers = GetKeepsakeChambersToNextLevel(keepsake) })
        end
        addLine(levelText)
    end
    if GameState.LastAssistTrait ~= nil and HeroHasTrait(GameState.LastAssistTrait) then
        local remainingUses = 0
        for i, traitData in pairs( CurrentRun.Hero.Traits ) do
            if traitData.AddAssist and traitData.RemainingUses ~= nil then
                remainingUses = traitData.RemainingUses
            end
        end
        addLine(string.format(UIStrings.CompanionFmt, GameTraitName(GameState.LastAssistTrait) or GameState.LastAssistTrait)
            .. ", " .. string.format(UIStrings.LevelFmt, GetKeepsakeLevel(GameState.LastAssistTrait))
            .. ", " .. string.format(UIStrings.UsesLeftFmt, remainingUses))
    end
    local weapon = GetEquippedWeapon()
    if weapon ~= nil then
        local index = GetEquippedWeaponTraitIndex(weapon)
        local aspect = WeaponUpgradeData[weapon] and WeaponUpgradeData[weapon][index]
        local line = string.format(UIStrings.WeaponFmt, GameTextName(weapon) or weapon)
        if aspect and aspect.TraitName then
            line = line .. ", " .. (GameTraitName(aspect.TraitName) or aspect.TraitName)
        end
        addLine(line .. ", " .. string.format(UIStrings.LevelFmt, GetWeaponUpgradeLevel(weapon, index)))
    end
    for _, resource in ipairs({ "MetaPoints", "Gems", "LockKeys", "GiftPoints", "SuperGems", "SuperGiftPoints", "SuperLockKeys" }) do
        addLine(GameResourceName(resource) .. ": " .. (GameState.Resources[resource] or 0))
    end

end

function CloseAssesResourceShowerScreen( screen, button )
	_Log("[MENU-CLOSE] ResourceMenu (BlindAccesibilityResourceMenu)")
	PlaySound({ Name = "/SFX/Menu Sounds/ContractorMenuClose" })
	CloseScreen( GetAllIds( screen.Components ) )

	UnfreezePlayerUnit()
	screen.KeepOpen = false
	_resourceMenuOpen = false
	OnScreenClosed({ Flag = screen.Name })
end

-- Global: silence speech when ANY screen closes (covers all custom + native menus)
ModUtil.WrapBaseFunction("OnScreenClosed", function(baseFunc, args)
    if PrismSilence then PrismSilence() end
    return baseFunc(args)
end)