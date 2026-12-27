--[[
Mod: AccessibleNotifications
Author: Accessibility Layer
Version: 9

Speaks on-screen notifications that aren't handled by other accessibility mods:
- Subtitle reading (follows the game's own Subtitles setting; speaks "Speaker: text")
- Dialog choices (NPC benefit selections: Sisyphus, Eurydice, Patroclus)
- Room/location names (biome transitions + special rooms only)
- Health: says current health number on every hit (e.g. "49 health")
- Health gained: says heal amount + current health
- Death Defiance proc announcements
- Boon/trait acquisition (skipped in house/courtyard to avoid spam)
- Keepsake equip announcements
- Weapon equip announcements
- Weapon tutorial objectives (how to use each weapon)
- Keepsake gift received (when NPC gives keepsake after Nectar)
- Fish catch notifications (speaks fish name when caught)
- Survival challenge duration (seconds to survive)
- Infernal Trove + Erebus challenge announcements
- Resource pickup announcements (Darkness, Gemstones, Chthonic Keys, Nectar,
  Ambrosia, Titan Blood, Diamonds, Obols)
- God Mode toggle announcements
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- Voiced lines are spoken only while the game's own Subtitles setting is on.
-- Read each time, so changing the setting takes effect on the next line.
local function SubtitlesOn()
    return GetConfigOptionValue ~= nil and GetConfigOptionValue({ Name = "Subtitles" }) and true or false
end

-- Strip Hades text formatting tags for clean screen reader output
local function StripFormatting(text)
    if not text then return "" end
    text = text:gsub("{#[^}]*}", "")
    text = text:gsub("{!Icons%.HealthRestore_Small_Tooltip}", " Healing")
    text = text:gsub("{!Icons%.HealthRestore_Small}", " Healing")
    text = text:gsub("{!Icons%.HealthRestoreHome}", " Healing")
    text = text:gsub("{!Icons%.HealthRestore}", " Healing")
    text = text:gsub("{!Icons%.Health_Small_Tooltip}", " Health")
    text = text:gsub("{!Icons%.Health_Small}", " Health")
    text = text:gsub("{!Icons%.HealthUp_Small}", " Max Health")
    text = text:gsub("{!Icons%.HealthUp}", " Max Health")
    text = text:gsub("{!Icons%.HealthDown_Small}", " Health")
    text = text:gsub("{!Icons%.HealthHome_Small}", " Health")
    text = text:gsub("{!Icons%.HealthHome}", " Health")
    text = text:gsub("{!Icons%.Health}", " Health")
    text = text:gsub("{![^}]*}", "")
    text = text:gsub("{$[^}]*}", "")
    text = text:gsub("{[^}]*}", "")
    text = text:gsub("@%S+", "")
    text = text:gsub("\\n", " ")
    text = text:gsub("\n", " ")
    text = text:gsub("  +", " ")
    text = text:gsub("^%s+", "")
    text = text:gsub("%s+$", "")
    return text
end

-- Biome titles are in capitals on the banner. These ids have the plain names.
local LocationNameIds = {
    Location_Tartarus = "Tartarus",
    Location_Asphodel = "Asphodel",
    Location_Elysium = "Elysium",
    Location_Styx = "Styx",
    Location_Surface = "Surface",
}

-- Who is speaking.
local function SpeakerName(id)
    return GameCharacterName(id) or ""
end

-- "Pom Porridge. An Underworld delicacy; ..." for a choice in a conversation. The
-- icon in the choice's text is the id of its tooltip.
local function ChoiceSpeech(id)
    local name = (GameTextName(id) or id):gsub("%s*[%[%]]%s*", "")
    local desc = GameTextDescription((GameTextNames[id] or ""):match("{!Icons%.(Buff[%w_]+)}"))
    return desc and name .. ". " .. desc or name
end

local function DamageResistance()
    return math.floor((1.0 - CalcEasyModeMultiplier(GameState.EasyModeLevel)) * 100 + 0.5)
end

--------------------------------------------------------------
-- 1) Dialog / Subtitle Reading + Dialog Choices
--------------------------------------------------------------
-- DisplayTextLine handles:
--   a) Subtitle reading (voiced lines only while the game's Subtitles setting is
--      on; a line with no recorded voice is always read, since nothing else says it)
--   b) Dialog choices (NPC benefit selections: Sisyphus, Eurydice, Patroclus)
-- C++ Wrap_DisplayTextLine is a pass-through; this Lua wrapper handles all speech.
-- IMPORTANT: baseFunc BLOCKS until the player advances or selects a choice.
-- We must speak BEFORE calling baseFunc.

function OnDialogChoiceMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not button or not button.choiceSpeech then return end
    PrismSilence()
    PrismSpeak(button.choiceSpeech)
end

ModUtil.WrapBaseFunction("DisplayTextLine", function(baseFunc, screen, source, line, parentLine)
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return baseFunc(screen, source, line, parentLine)
    end

    local voiced = line and line.Cue and line.Cue ~= ""
    if line and line.Text and not line.Choices and (not voiced or SubtitlesOn()) then
        local ok, err = pcall(function()
            local displayText = ""

            -- Try translated text via dialogue ID from Cue field.
            -- Dialogue text in Lua data is always English; non-English translations
            -- are in _*Data.{lang}.sjson files loaded by the engine, keyed by the
            -- Cue ID (e.g. "/VO/Hades_0088" -> "Hades_0088"). GetDisplayName
            -- resolves these IDs to translated text when the game runs non-English.
            if line.Cue and line.Cue ~= "" then
                local dialogueId = line.Cue:gsub("^/VO/", "")
                if dialogueId ~= "" then
                    local ok, text = pcall(GetDisplayName, { Text = dialogueId })
                    if ok and text and text ~= dialogueId then displayText = StripFormatting(text) end
                end
            end

            -- Fall back to raw line.Text (works for English, or if Cue is missing)
            if displayText == "" then
                displayText = GameTextName(line.Text) or ""
            end
            if displayText == "" then
                displayText = StripFormatting(line.Text or "")
            end

            if displayText ~= "" then
                -- Get speaker name (same as Narrative.lua line 470)
                local speakerKey = ""
                if line.Speaker then
                    speakerKey = line.Speaker
                elseif source then
                    speakerKey = source.Speaker or source.Name or ""
                end
                local speakerName = SpeakerName(speakerKey)

                -- Build speech: "Speaker: text"
                local speech = ""
                if speakerName ~= "" then
                    speech = speakerName .. ": " .. displayText
                else
                    speech = displayText
                end

                PrismSpeak(speech)
                _Log("[SUBTITLE] " .. speech)
            end
        end)
        if not ok then
            _Log("[SUBTITLE] Error: " .. tostring(err))
        end
    end

    -- Dialog choices (NPC benefit selections — always active regardless of the Subtitles setting)
    if line and line.Choices then
        local choiceTexts = {}
        local eligibleChoices = {}
        for k, choice in ipairs(line.Choices) do
            if IsTextLineEligible(CurrentRun, choice, line, line) then
                local choiceSpeech = ChoiceSpeech(choice.ChoiceText)
                local n = #choiceTexts + 1
                choiceTexts[n] = choiceSpeech
                eligibleChoices[n] = choiceSpeech
            end
        end

        -- Spawn thread to add OnMouseOver to choice buttons after baseFunc creates them.
        -- baseFunc creates buttons then yields at waitUntil, so our thread runs concurrently.
        -- IMPORTANT: GetIdsByType does NOT return buttons in visual order.
        -- Must sort by Y position (same approach as TraitTrayScripts.lua:544-554).
        thread(function()
            wait(0.3)
            local ids = GetIdsByType({Name = "ButtonDialogueChoice"})
            if ids and #ids > 0 then
                -- Sort by Y position so ids[1] = topmost button = first choice
                table.sort(ids, function(a, b)
                    local ok1, locA = pcall(GetLocation, { Id = a })
                    local ok2, locB = pcall(GetLocation, { Id = b })
                    local yA = (ok1 and locA and locA.Y) or 0
                    local yB = (ok2 and locB and locB.Y) or 0
                    return yA < yB
                end)
                for i, id in ipairs(ids) do
                    local choiceText = eligibleChoices[i]
                    local buttonTable = { Id = id, choiceSpeech = choiceText }
                    buttonTable.OnMouseOverFunctionName = "OnDialogChoiceMouseOver"
                    AttachLua({ Id = id, Table = buttonTable })
                end
            end
        end)

        -- Speak choices
        if #choiceTexts > 0 then
            local fullSpeech = ""
            for i, ct in ipairs(choiceTexts) do
                if i > 1 then
                    fullSpeech = fullSpeech .. ". "
                end
                fullSpeech = fullSpeech .. ct
            end
            PrismSpeak(string.format(UIStrings.ChooseFmt, fullSpeech))
        end
    end

    -- baseFunc blocks here until the player advances dialog or selects a choice
    return baseFunc(screen, source, line, parentLine)
end)

--------------------------------------------------------------
-- 1b) Voice Line Subtitles (PlayVoiceLine wrapper)
-- Catches voice lines NOT displayed via DisplayTextLine:
--   - End-of-conversation remarks (EndCue, EndVoiceLines, EndGlobalVoiceLines)
--   - Ambient barks, quips, and other standalone voice cues
-- Spoken only while the game's Subtitles setting is on, like DisplayTextLine.
-- Only speaks lines whose Cue resolves to actual display text via GetDisplayName.
--------------------------------------------------------------

-- Voice cues whose prefix is not the name in an "NPC_<name>_01" text id.
-- Cue format: "/VO/{SpeakerPrefix}_{Number}" e.g. "/VO/ZagreusField_2378"
local CueSpeakerIds = {
    Alecto = "NPC_FurySister_02",
    Asterius = "Minotaur",
    Megaera = "NPC_FurySister_01",
    Theseus = "Theseus",
    Tisiphone = "NPC_FurySister_03",
    Zagreus = "CharProtag",
    ZagreusField = "CharProtag",
    ZagreusHome = "CharProtag",
}

-- Extract speaker name from a voice cue path.
-- e.g. "/VO/ZagreusField_2378" -> "Zagreus"
local function GetSpeakerFromCue(cue)
    if not cue or cue == "" then return "" end
    -- Strip "/VO/" prefix
    local id = cue:gsub("^/VO/", "")
    local prefix = id:match("^([^_]+)")
    if prefix == "Storyteller" then return UIStrings.Narrator end
    if prefix then return SpeakerName(CueSpeakerIds[prefix] or "NPC_" .. prefix .. "_01") end
    return ""
end

-- Cooldown to avoid double-speaking lines that DisplayTextLine already caught
local _lastSubtitleCue = ""
local _lastSubtitleTime = 0

ModUtil.WrapBaseFunction("PlayVoiceLine", function(baseFunc, line, prevLine, parentLine, source, args)
    if line and line.Cue and line.Cue ~= "" and SubtitlesOn() then
        local ok, err = pcall(function()
            -- Extract dialogue ID from cue path
            local dialogueId = line.Cue:gsub("^/VO/", "")
            if dialogueId == "" then return end

            -- Deduplicate: skip if same cue was just spoken (within 1 second)
            local now = _worldTime or 0
            if dialogueId == _lastSubtitleCue and (now - _lastSubtitleTime) < 1 then
                return
            end

            -- Look up subtitle text from SubtitleData table (loaded from x64/subtitles/{lang}.lua)
            local displayText = ""
            if SubtitleData and SubtitleData[dialogueId] then
                displayText = StripFormatting(SubtitleData[dialogueId])
            end

            -- Skip if no subtitle text available for this cue
            if displayText == "" then return end

            -- Get speaker name: try source object first, then cue prefix
            local speakerName = ""
            if source then
                local sourceKey = source.Speaker or source.Name or ""
                if sourceKey ~= "" then
                    speakerName = SpeakerName(sourceKey)
                end
            end
            if speakerName == "" then
                speakerName = GetSpeakerFromCue(line.Cue)
            end

            -- Build speech
            local speech = ""
            if speakerName ~= "" then
                speech = speakerName .. ": " .. displayText
            else
                speech = displayText
            end

            PrismSpeak(speech)
            _Log("[VOICE-SUBTITLE] " .. speech)
            _lastSubtitleCue = dialogueId
            _lastSubtitleTime = now
        end)
        if not ok then
            _Log("[VOICE-SUBTITLE] Error: " .. tostring(err))
        end
    end

    return baseFunc(line, prevLine, parentLine, source, args)
end)

--------------------------------------------------------------
-- 2) Room/Location Names
-- Only announces biome transitions + special events (Trial of the Gods,
-- Thanatos, Biome Cleared, Death, House). Does NOT announce every chamber.
--------------------------------------------------------------
-- Texts that should be announced (biome transitions + special events)
local AnnouncedLocationTexts = {
    ["Location_Tartarus"] = true,
    ["Location_Asphodel"] = true,
    ["Location_Elysium"] = true,
    ["Location_Styx"] = true,
    ["Location_Home"] = true,
    ["DeathMessage"] = true,
    ["OutroDeathMessageAlt"] = true,
    ["DevotionMessage"] = true,
    ["BiomeClearedMessage"] = true,
    ["ThanatosMessage"] = true,
    ["Location_Surface"] = true,
}

ModUtil.WrapBaseFunction("DisplayLocationText", function(baseFunc, eventSource, args)
    _Log("[ROOM] DisplayLocationText: " .. tostring(args and args.Text or "nil"))
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return baseFunc(eventSource, args)
    end

    if args and args.Text and AnnouncedLocationTexts[args.Text] then
        local locationName = GameTextName(LocationNameIds[args.Text] or args.Text) or args.Text

        -- Add chamber number only for biome transitions (not house/death)
        local chamberInfo = ""
        local isHouseOrDeath = (args.Text == "Location_Home" or args.Text == "DeathMessage" or args.Text == "OutroDeathMessageAlt")
        if not isHouseOrDeath and CurrentRun and CurrentRun.RunDepthCache then
            chamberInfo = ", " .. string.format(UIStrings.ChamberFmt, CurrentRun.RunDepthCache)
        end

        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(locationName .. chamberInfo)
    end

    return baseFunc(eventSource, args)
end)

--------------------------------------------------------------
-- 3) Health Lost (simple current health on every hit)
--------------------------------------------------------------
ModUtil.WrapBaseFunction("DamageHero", function(baseFunc, victim, triggerArgs)
    _Log("[COMBAT] DamageHero fired")
    -- Call base first so damage is applied
    local result = baseFunc(victim, triggerArgs)

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    if not triggerArgs or not triggerArgs.DamageAmount or triggerArgs.DamageAmount <= 0 then
        return result
    end
    if triggerArgs.Silent then
        return result
    end

    if not CurrentRun or not CurrentRun.Hero then
        return result
    end

    local currentHealth = math.floor(CurrentRun.Hero.Health or 0)
    PrismSilence()
    PrismSpeak(string.format(UIStrings.HealthFmt, tostring(currentHealth)))

    return result
end)

--------------------------------------------------------------
-- 3b) Health Sacrificed (Chaos Gate entry, etc.)
-- SacrificeHealth applies damage with Silent=true, which skips
-- the DamageHero wrapper above. We wrap SacrificeHealth directly
-- to announce the health cost.
--------------------------------------------------------------
ModUtil.WrapBaseFunction("SacrificeHealth", function(baseFunc, args)
    local result = baseFunc(args)

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    if result and result > 0 then
        local currentHealth = 0
        if CurrentRun and CurrentRun.Hero then
            currentHealth = math.floor(CurrentRun.Hero.Health or 0)
        end
        PrismSilence()
        PrismSpeak(string.format(UIStrings.LostHealthFmt, tostring(math.floor(result)), tostring(currentHealth)))
    end

    return result
end)

--------------------------------------------------------------
-- 4) Health Gained
--------------------------------------------------------------
ModUtil.WrapBaseFunction("OnPlayerHealed", function(baseFunc, args)
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return baseFunc(args)
    end

    local result = baseFunc(args)

    if args and args.ActualHealAmount and args.ActualHealAmount > 0 then
        local amount = math.floor(args.ActualHealAmount)
        if CurrentRun and CurrentRun.Hero then
            local currentHealth = math.floor(CurrentRun.Hero.Health or 0)
            local maxHealth = math.floor(CurrentRun.Hero.MaxHealth or 1)
            -- Only announce significant heals (>= 10 HP or >= 10% max)
            if amount >= 10 or amount >= maxHealth * 0.10 then
                PrismSilence()
                PrismSpeak(string.format(UIStrings.HealedFmt, tostring(amount), tostring(currentHealth)))
            end
        end
    end

    return result
end)

--------------------------------------------------------------
-- 5) Death Defiance Proc
--------------------------------------------------------------
ModUtil.WrapBaseFunction("CheckLastStand", function(baseFunc, victim, triggerArgs)
    _Log("[COMBAT] CheckLastStand (Death Defiance check)")
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return baseFunc(victim, triggerArgs)
    end

    -- Check if we have last stands BEFORE calling base (which consumes one)
    local hadLastStand = HasLastStand(victim)

    -- Peek at which last stand will be consumed (table.remove pops from end)
    local nextStandName = nil
    if hadLastStand and victim and victim.LastStands then
        local lastIndex = #victim.LastStands
        if lastIndex > 0 and victim.LastStands[lastIndex] then
            nextStandName = victim.LastStands[lastIndex].Name
        end
    end

    local result = baseFunc(victim, triggerArgs)

    -- If result is true, a last stand was used
    if result and hadLastStand then
        local remaining = GetNumLastStands(victim) or 0
        local speech
        if nextStandName == "ReincarnationTrait" then
            speech = string.format(UIStrings.LuckyToothFmt, remaining)
        else
            speech = string.format(UIStrings.DeathDefianceFmt, tostring(remaining))
        end
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(speech)
    end

    return result
end)

--------------------------------------------------------------
-- 6) Boon/Trait Acquisition
--------------------------------------------------------------
-- Flag set by OnGiftPointsAdded wrapper to distinguish Premium Vintage
-- max health gains from actual Centaur Heart pickups
local _premiumVintageHealthGain = false

-- Note: AccessibleBoons already speaks during boon SELECTION.
-- This wrapper speaks when a boon is actually ADDED to the hero
-- (e.g., from NPC gifts, chaos blessings activating, etc.)
-- We skip if a boon selection screen is open (AccessibleBoons handles that).
ModUtil.WrapBaseFunction("AddTraitToHero", function(baseFunc, args)
    local result = baseFunc(args)
    _Log("[ITEM] AddTraitToHero: " .. tostring(args and args.TraitName or "nil"))

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    -- Don't speak if boon selection screen is open (AccessibleBoons handles it)
    -- Exception: _wellAwardingRandomItem flag means Fateful Twist is granting a random item
    if IsScreenOpen and (IsScreenOpen("BoonMenu") or (IsScreenOpen("Store") and not _wellAwardingRandomItem)) then
        return result
    end

    -- Don't speak in house/courtyard rooms (traits get re-equipped on entry)
    local mapName = ""
    local ok, mn = pcall(GetMapName, {})
    if ok and mn then mapName = mn end
    if mapName:find("DeathArea") or mapName == "RoomPreRun" then
        return result
    end

    -- Get trait name from args.TraitName or args.TraitData.Name
    -- (Centaur Hearts use AddTraitToHero({ TraitData = ... }) without TraitName)
    local traitName = nil
    if args then
        traitName = args.TraitName
        if not traitName and args.TraitData and args.TraitData.Name then
            traitName = args.TraitData.Name
        end
    end

    if traitName then
        -- Skip God Mode trait (added every run start for God Mode players)
        if traitName == "GodModeTrait" then
            return result
        end

        -- Special handling for Centaur Heart (max health increase)
        -- RoomRewardMaxHealthTrait is also used by Darkness run-progress drops (+5 HP)
        -- and Premium Vintage (Dionysus boon) nectar health restoration (+20-35 HP)
        -- Only announce as "Centaur Heart" for real hearts (not from Premium Vintage or small drops)
        if traitName == "RoomRewardMaxHealthTrait" or traitName == "RoomRewardEmptyMaxHealthTrait" then
            local changeVal = 0
            if args.TraitData and args.TraitData.PropertyChanges and args.TraitData.PropertyChanges[1] then
                changeVal = args.TraitData.PropertyChanges[1].ChangeValue or 0
            end
            local queueSpeak = PrismSpeakQueue or PrismSpeak
            if changeVal > 0 then
                local speech = string.format(UIStrings.MaxHealthGainFmt, math.floor(changeVal))
                if _premiumVintageHealthGain then
                    -- Premium Vintage (Dionysus boon) nectar health restoration
                    speech = GameTextName("GiftHealthTrait") .. ", " .. speech
                elseif changeVal >= 20 then
                    speech = string.format(UIStrings.AcquiredFmt, GameTextName("RoomRewardMaxHealthDrop")) .. ", " .. speech
                end
                queueSpeak(speech)
            end
            return result
        end

        -- Internal bookkeeping traits have no name (e.g. "PoseidonPickedUpMinorLootTrait")
        -- and announcing those is just noise.
        local displayName = GameTraitName(traitName)
        if displayName then
            local speech = string.format(UIStrings.AcquiredFmt, displayName)
            local rarity = args.Rarity and GameTraitRarity(TraitData[traitName] or {}, args.Rarity)
            if rarity then speech = speech .. ", " .. rarity end
            local queueSpeak = PrismSpeakQueue or PrismSpeak
            queueSpeak(speech)
        end
    end

    return result
end)

--------------------------------------------------------------
-- 7) Keepsake Equip
--------------------------------------------------------------
ModUtil.WrapBaseFunction("EquipKeepsake", function(baseFunc, heroUnit, traitName, args)
    local result = baseFunc(heroUnit, traitName, args)
    _Log("[ITEM] EquipKeepsake: " .. tostring(traitName))

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    -- Don't speak in house/courtyard (keepsakes re-equip on room entry)
    local mapName = ""
    local ok2, mn = pcall(GetMapName, {})
    if ok2 and mn then mapName = mn end
    if mapName:find("DeathArea") or mapName == "RoomPreRun" then
        return result
    end

    traitName = traitName or GameState.LastAwardTrait
    if traitName then
        local displayName = GameTraitName(traitName) or traitName
        local level = ""
        local ok, lvl = pcall(GetKeepsakeLevel, traitName)
        if ok and lvl then
            level = ", " .. string.format(UIStrings.LevelFmt, tostring(lvl))
        end
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(string.format(UIStrings.EquippedFmt, displayName) .. level)
    end

    return result
end)

--------------------------------------------------------------
-- 8) Weapon Equip (picking up at courtyard)
-- Combined with tutorial objectives into one speech string:
-- "Equipped weapon: [name], [how to use objectives]"
--------------------------------------------------------------
-- Store last equipped weapon speech so ShowObjectiveSet can append
_lastWeaponEquipSpeech = ""

ModUtil.WrapBaseFunction("EquipPlayerWeapon", function(baseFunc, weaponData, args)
    local result = baseFunc(weaponData, args)
    _Log("[ITEM] EquipPlayerWeapon: " .. tostring(weaponData and weaponData.Name or "nil"))

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    -- Don't speak in house (weapons re-equip on room entry)
    local mapName = ""
    local ok, mn = pcall(GetMapName, {})
    if ok and mn then mapName = mn end
    if mapName:find("DeathArea") then
        return result
    end

    if weaponData and weaponData.Name then
        _lastWeaponEquipSpeech = string.format(UIStrings.EquippedFmt, GameTextName(weaponData.Name) or weaponData.Name)
    end

    return result
end)

--------------------------------------------------------------
-- 9) Weapon Tutorial Objectives
--------------------------------------------------------------
-- When you pick up a weapon at the courtyard, ShowObjectiveSet fires with
-- the weapon's tutorial set (e.g. SwordTutorial). We combine objectives
-- with the weapon equip speech into a single announcement.
ModUtil.WrapBaseFunction("ShowObjectiveSet", function(baseFunc, objectiveSetName)
    local result = baseFunc(objectiveSetName)

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    local objectiveSetData = ObjectiveSetData and ObjectiveSetData[objectiveSetName]
    if not objectiveSetData or not objectiveSetData.Objectives then
        return result
    end

    -- Read the current objective index
    local objIndex = objectiveSetData.ObjectiveIndex or 1
    local objectives = objectiveSetData.Objectives[objIndex]
    if not objectives then
        return result
    end

    -- Build speech from all objectives in this set
    local parts = {}
    for _, objName in ipairs(objectives) do
        local objData = ObjectiveData[objName]
        -- "-" stands for a timer that has not started. The start of the challenge says how long it is.
        local desc = objData and objData.StartingLuaValue ~= "-" and GameTextName(objData.Description, objData.LuaKey and { [objData.LuaKey] = objData.StartingLuaValue })
        if desc and desc ~= "" then
            local n = #parts + 1
            parts[n] = desc
        end
    end

    if #parts > 0 then
        local objSpeech = ""
        for i, p in ipairs(parts) do
            if i > 1 then
                objSpeech = objSpeech .. ". "
            end
            objSpeech = objSpeech .. p
        end

        -- Combine with weapon equip speech if available
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        if _lastWeaponEquipSpeech ~= "" then
            queueSpeak(_lastWeaponEquipSpeech .. ", " .. objSpeech)
            _lastWeaponEquipSpeech = ""
        else
            queueSpeak(objSpeech)
        end
    elseif _lastWeaponEquipSpeech ~= "" then
        -- No objectives but weapon was equipped — speak weapon alone
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(_lastWeaponEquipSpeech)
        _lastWeaponEquipSpeech = ""
    end

    return result
end)

--------------------------------------------------------------
-- 11) Weapon/Item Unlock Presentation (general unlock text)
--------------------------------------------------------------
-- DisplayUnlockText shows keepsake gifts, weapon unlocks, a caught fish, God Mode
-- getting stronger and other banners with a title and a subtitle.
ModUtil.WrapBaseFunction("DisplayUnlockText", function(baseFunc, args)
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return baseFunc(args)
    end

    local speech = args and GameTextName(args.TitleText, args.TitleData and args.TitleData.LuaValue)
    if speech then
        local subtitle = GameTextName(args.SubtitleText, args.SubtitleData and args.SubtitleData.LuaValue)
        if subtitle then
            speech = (GameTextSentence(speech) == speech and speech .. " " or speech .. ": ") .. subtitle
        end
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(speech)
    end

    return baseFunc(args)
end)

--------------------------------------------------------------
-- 13) Survival Challenge Duration
--------------------------------------------------------------
-- SurvivalEncounterStartPresentation fires when a survival challenge begins.
-- The encounter's TimeLimit tells how many seconds to survive.
ModUtil.WrapBaseFunction("SurvivalEncounterStartPresentation", function(baseFunc, eventSource, tollTimes, colorGrade, colorFx, playerGlobalVoiceLines, opponentGlobalVoiceLines)
    _Log("[COMBAT] SurvivalEncounterStartPresentation")
    if AccessibilityEnabled and AccessibilityEnabled() then
        local timeLimit = nil
        if eventSource and eventSource.TimeLimit then
            timeLimit = eventSource.TimeLimit
        end
        if timeLimit then
            local queueSpeak = PrismSpeakQueue or PrismSpeak
            queueSpeak(string.format(UIStrings.SurviveForFmt, tostring(math.floor(timeLimit))))
        end
    end

    return baseFunc(eventSource, tollTimes, colorGrade, colorFx, playerGlobalVoiceLines, opponentGlobalVoiceLines)
end)

--------------------------------------------------------------
-- 14) Infernal Trove Challenge
--------------------------------------------------------------
-- ChallengeEncounterStartPresentation fires when an Infernal Trove is activated.
-- The challenge has a time limit and enemies to kill.
ModUtil.WrapBaseFunction("ChallengeEncounterStartPresentation", function(baseFunc, eventSource)
    if AccessibilityEnabled and AccessibilityEnabled() then
        local speech = UIStrings.InfernalTroveChallenge
        if eventSource and eventSource.TimeLimit then
            speech = GameTextSentence(speech) .. " " .. string.format(UIStrings.SecondsFmt, math.floor(eventSource.TimeLimit))
        end
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(speech)
    end

    return baseFunc(eventSource)
end)

--------------------------------------------------------------
-- 15) Erebus (Perfect Clear) Challenge
--------------------------------------------------------------
-- PerfectClearEncounterStartPresentation fires in Erebus rooms.
-- You must clear the room without taking any damage.
ModUtil.WrapBaseFunction("PerfectClearEncounterStartPresentation", function(baseFunc, eventSource)
    if AccessibilityEnabled and AccessibilityEnabled() then
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(UIStrings.ErebusChallenge)
    end

    return baseFunc(eventSource)
end)

--------------------------------------------------------------
-- 17) Thanatos Encounter (kill competition)
--------------------------------------------------------------
-- ThanatosEncounterStartPresentation fires when Thanatos appears.
-- You compete to get more kills than him. Winner gets a Centaur Heart.
ModUtil.WrapBaseFunction("ThanatosEncounterStartPresentation", function(baseFunc, eventSource)
    if AccessibilityEnabled and AccessibilityEnabled() then
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(UIStrings.ThanatosChallenge)
    end

    return baseFunc(eventSource)
end)

--------------------------------------------------------------
-- 18) Wrapping Encounter (Asphodel moving platforms)
--------------------------------------------------------------
-- WrappingEncounterStartPresentation fires in Asphodel rooms
-- with scrolling/moving boat platforms.
ModUtil.WrapBaseFunction("WrappingEncounterStartPresentation", function(baseFunc, eventSource)
    if AccessibilityEnabled and AccessibilityEnabled() then
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(UIStrings.MovingPlatforms)
    end

    return baseFunc(eventSource)
end)

--------------------------------------------------------------
-- 19) Pact Tight Deadline Timer
--------------------------------------------------------------
-- BiomeSpeedShrineUpgrade adds a per-biome time limit.
-- Level 1 = 9 minutes, Level 2 = 7 minutes, Level 3 = 5 minutes.
-- When time expires, player takes 5 damage every second (Silent=true bypasses DamageHero).
-- BiomeDamagePresentation fires each damage tick after timer expires.

local _biomeTimerExpiredAnnounced = false
local _biomeTimerActive = false
local _biomeDamageTickCount = 0

-- Format seconds into readable time string
local function FormatTimeRemaining(seconds)
    local mins, secs = math.floor(seconds / 60), math.floor(seconds % 60)
    local speech = mins == 1 and UIStrings.OneMinute or mins > 1 and string.format(UIStrings.MinutesFmt, mins) or ""
    if secs > 0 and mins < 2 then
        speech = speech .. (mins == 1 and " " or "") .. string.format(UIStrings.SecondsFmt, secs)
    end
    return speech
end

-- Timer monitoring thread: announces time milestones
local function BiomeTimerMonitorThread()
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not CurrentRun or not CurrentRun.BiomeTime then return end

    local queueSpeak = PrismSpeakQueue or PrismSpeak

    -- Fixed milestone thresholds in seconds (descending order)
    local allMilestones = { 300, 180, 120, 60, 30, 10 }

    -- Only keep milestones below current time (skip already-passed ones)
    local startTime = CurrentRun.BiomeTime
    local milestones = {}
    for _, threshold in ipairs(allMilestones) do
        if threshold < startTime then
            milestones[#milestones + 1] = threshold
        end
    end

    if #milestones == 0 then return end

    local nextMilestoneIdx = 1

    while _biomeTimerActive do
        wait(1.0)
        if not _biomeTimerActive then break end
        if not CurrentRun or not CurrentRun.BiomeTime then break end

        local timeLeft = CurrentRun.BiomeTime
        if timeLeft <= 0 then break end
        if nextMilestoneIdx > #milestones then break end

        local threshold = milestones[nextMilestoneIdx]
        if timeLeft <= threshold + 1 then
            nextMilestoneIdx = nextMilestoneIdx + 1
            queueSpeak(string.format(UIStrings.TimeRemainingFmt, FormatTimeRemaining(threshold)))
        end
    end
end

ModUtil.WrapBaseFunction("DisplayLocationText", function(baseFunc, eventSource, args)
    if args and args.Text then
        local isBiomeTransition = (args.Text == "Location_Tartarus" or args.Text == "Location_Asphodel"
            or args.Text == "Location_Elysium" or args.Text == "Location_Styx")
        if isBiomeTransition then
            _biomeTimerExpiredAnnounced = false
            _biomeTimerActive = false
            _biomeDamageTickCount = 0

            if AccessibilityEnabled and AccessibilityEnabled() and GetNumMetaUpgrades then
                local pactLevel = 0
                local ok, lvl = pcall(GetNumMetaUpgrades, "BiomeSpeedShrineUpgrade")
                if ok and lvl then pactLevel = lvl end
                if pactLevel > 0 then
                    -- Read the total time now (before countdown eats into it),
                    -- but delay speech so it doesn't overlap the biome announcement
                    local totalTime = nil
                    local totalTimeLimits = { 0, 540, 420, 300 } -- level 0/1/2/3 in seconds
                    if pactLevel >= 1 and pactLevel <= 3 then
                        totalTime = totalTimeLimits[pactLevel + 1]
                    end
                    thread(function()
                        wait(1.5)
                        local queueSpeak = PrismSpeakQueue or PrismSpeak
                        if totalTime and totalTime > 0 then
                            queueSpeak(UIStrings.TightDeadline .. ": " .. FormatTimeRemaining(totalTime))
                        elseif CurrentRun and CurrentRun.BiomeTime and CurrentRun.BiomeTime > 0 then
                            queueSpeak(UIStrings.TightDeadline .. ": " .. FormatTimeRemaining(CurrentRun.BiomeTime))
                        end
                    end)
                    -- Start timer monitoring thread
                    _biomeTimerActive = true
                    thread(BiomeTimerMonitorThread)
                end
            end
        end
    end

    return baseFunc(eventSource, args)
end)

-- Announce when timer expires + health on each damage tick
ModUtil.WrapBaseFunction("BiomeDamagePresentation", function(baseFunc, damageAmount)
    if AccessibilityEnabled and AccessibilityEnabled() then
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        _biomeTimerActive = false

        if not _biomeTimerExpiredAnnounced then
            _biomeTimerExpiredAnnounced = true
            _biomeDamageTickCount = 0
            queueSpeak(UIStrings.TimeExpired)
        end

        -- Announce health every 3 ticks (every 3 seconds) to avoid flooding
        _biomeDamageTickCount = _biomeDamageTickCount + 1
        if _biomeDamageTickCount % 3 == 0 then
            local currentHealth = 0
            local maxHealth = 0
            if CurrentRun and CurrentRun.Hero then
                currentHealth = CurrentRun.Hero.Health or 0
                maxHealth = CurrentRun.Hero.MaxHealth or 0
            end
            currentHealth = math.floor(currentHealth)
            maxHealth = math.floor(maxHealth)
            if currentHealth > 0 then
                queueSpeak(string.format(UIStrings.HealthOfFmt, currentHealth, maxHealth))
            end
        end
    end

    return baseFunc(damageAmount)
end)

--------------------------------------------------------------
-- Room transition (pass-through, resets per-room state)
--------------------------------------------------------------
ModUtil.WrapBaseFunction("StartRoomPresentation", function(baseFunc, currentRun, currentRoom, metaPointsAwarded)
    local roomName = currentRoom and currentRoom.Name or "unknown"
    local depth = currentRun and currentRun.RunDepthCache or 0
    _Log("[ROOM] StartRoomPresentation: " .. roomName .. " (depth=" .. tostring(depth) .. ")")
    return baseFunc(currentRun, currentRoom, metaPointsAwarded)
end)

--------------------------------------------------------------
-- 16) Resource Pickup Announcements
-- Wraps AddResource (Darkness, Gemstones, Chthonic Keys, Nectar,
-- Ambrosia, Titan Blood, Diamonds) and AddMoney (Obols) to
-- announce pickups via PrismSpeak.
-- Uses a batching system: accumulates all resource gains within
-- a 0.3s window, then speaks the totals as one string
-- (e.g. "+15 Darkness, +10 Gemstones" instead of separate calls).
--------------------------------------------------------------
-- Batching system: accumulate resource gains and speak after a short delay
local _resourceBatch = {}       -- { resourceKey = amount, ... }
local _resourceBatchActive = false  -- whether a flush thread is running
local _resourceBatchDelay = 0.3     -- seconds to wait before flushing

-- Ordered list for consistent speech output
local _resourceOrder = { "MetaPoints", "Gems", "LockKeys", "GiftPoints", "SuperGiftPoints", "SuperLockKeys", "SuperGems", "Money" }

local function FlushResourceBatch()
    wait(_resourceBatchDelay)
    -- Build combined speech string
    local parts = {}
    for _, key in ipairs(_resourceOrder) do
        local amount = _resourceBatch[key]
        if amount and amount > 0 then
            parts[#parts + 1] = "+" .. GameResourceAmount(key, amount)
        end
    end
    _resourceBatch = {}
    _resourceBatchActive = false
    if #parts > 0 and AccessibilityEnabled and AccessibilityEnabled() then
        local speech = ""
        for i, part in ipairs(parts) do
            if i > 1 then speech = speech .. ", " end
            speech = speech .. part
        end
        local queueSpeak = PrismSpeakQueue or PrismSpeak
        queueSpeak(speech)
    end
end

local function BatchResource(key, amount)
    _resourceBatch[key] = (_resourceBatch[key] or 0) + math.floor(amount + 0.5)
    if not _resourceBatchActive then
        _resourceBatchActive = true
        thread(FlushResourceBatch)
    end
end

ModUtil.WrapBaseFunction("AddResource", function(baseFunc, name, amount, source, args)
    local result = baseFunc(name, amount, source, args)
    _Log("[ITEM] AddResource: " .. tostring(name) .. " x" .. tostring(amount))

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    if not name or not amount or amount == 0 then
        return result
    end

    -- Skip silent resource additions (e.g. internal bookkeeping)
    if args and args.Silent then
        return result
    end

    BatchResource(name, amount)

    return result
end)

ModUtil.WrapBaseFunction("AddMoney", function(baseFunc, amount, source)
    -- Record money before base function (BlockMoney trait can zero the amount)
    local moneyBefore = 0
    if CurrentRun then
        moneyBefore = CurrentRun.Money or 0
    end

    local result = baseFunc(amount, source)

    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end

    -- Check actual delta (handles BlockMoney trait zeroing the amount)
    local moneyAfter = 0
    if CurrentRun then
        moneyAfter = CurrentRun.Money or 0
    end
    local actualGain = math.floor(moneyAfter - moneyBefore + 0.5)
    if actualGain > 0 then
        BatchResource("Money", actualGain)
    end

    return result
end)

-- God Mode toggle announcements
ModUtil.WrapBaseFunction("EasyModeEnabledPresentation", function(baseFunc)
    _Log("[WRAP] EasyModeEnabledPresentation (God Mode toggled ON)")
    local result = baseFunc()
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end
    local queueSpeak = PrismSpeakQueue or PrismSpeak
    queueSpeak(GameTextName("GodMode") .. ". " .. GameTextName("EasyModeEnabled", { Resistance = DamageResistance() }))
    return result
end)

ModUtil.WrapBaseFunction("EasyModeDisabledPresentation", function(baseFunc)
    local result = baseFunc()
    if not AccessibilityEnabled or not AccessibilityEnabled() then
        return result
    end
    local queueSpeak = PrismSpeakQueue or PrismSpeak
    queueSpeak(GameTextName("GodMode") .. ". " .. GameTextName("EasyModeDisabled", { Resistance = DamageResistance() }))
    return result
end)

--------------------------------------------------------------
-- Premium Vintage (Dionysus boon) nectar health restoration
--------------------------------------------------------------
-- When nectar is picked up with Premium Vintage (GiftHealthTrait) equipped,
-- OnGiftPointsAdded calls AddMaxHealth which adds RoomRewardMaxHealthTrait.
-- Without this flag, AddTraitToHero would announce it as "Centaur Heart"
-- since the health gain (20-35) exceeds the 20 threshold.
ModUtil.WrapBaseFunction("OnGiftPointsAdded", function(baseFunc, name, amount, source, args)
    _Log("[WRAP] OnGiftPointsAdded: " .. tostring(name) .. " amount=" .. tostring(amount))
    _premiumVintageHealthGain = true
    local result = baseFunc(name, amount, source, args)
    _premiumVintageHealthGain = false
    return result
end)

