-- GameText.lua
-- Gives the other mods the names and descriptions the game shows on screen, in
-- the game's language. The DLL reads them from Content/Game/Text into
-- GameTextNames and GameTextDescriptions after all mods have loaded, so nothing
-- here may look anything up while loading.
--
--   GameTextName(id, data)            a name, "Zeus" or "Lightning Strike"
--   GameTextDescription(id, data)     a description with its values filled in
--   GameTraitName / GameTraitDescription(trait or trait name)
--   GameTraitRarity(trait), GameTraitGods(trait name), GameAspectWeapon(trait name)
--   GameTextBoxDescription(id)        what a screen component's description box shows
--   GameTextSpeak(speech, tips)       speaks, then the tooltips the game shows beside it:
--                                     GameTextBoxTips(id) or GameTraitTips(trait)
--   GameResourceName("Gems"), GameResourceAmount("Gems", 5)
--   GameObjectName(name)              an object or room reward, "Centaur Heart"
--   GameCharacterName(id)             a character, "Zagreus"
--   GameMetaUpgradeDescription(name), GameMetaUpgradeTotal(name, ranks)
--   GameTextTakeFlavor()              the quote on the screen being opened
--   GameTextSentence(text)            text with a full stop if it ends without punctuation
--   GameTextTable{...}                a table that looks its values up when read
--
-- data is the table of values the game passes as LuaValue. All return nil if the
-- game has no such text.

-- The game saves every global that is not a function, and puts them all back when a
-- save is loaded. Without this a save made with an older version of the mods would
-- replace our tables with old ones. Every global the mods or the DLL set that is not
-- a function must be here, also those only older versions had.
for _, name in ipairs({
    "GameTextNames", "GameTextDescriptions", "UIStrings", "SubtitleData", "_CurrentLanguage",
    "_DamageFeedbackMode", "_AttackWarnings", "_CastTones",
    "suppressBoonHoverCount", "suppressCodexEntryHoverCount", "suppressConfirmHoverCount",
    "suppressContractorHoverCount", "suppressMirrorHoverCount", "suppressSellHoverCount",
    "suppressWellHoverCount", "_contractorOpenSpeech", "_keepsakeOpenSpeech",
    "_lastWeaponEquipSpeech", "_questLogOpenSpeech",
    "_sellTraitOpening", "_wellAwardingRandomItem", "_wellOpenSpeech", "_wellOpening",
    "godGaugePips",
    "_DebugFlashback", "_DebugFlashback2", "_DebugGodSpawns", "_DebugGrantCompanions",
    "_DebugGrantKeepsakes", "_DebugKeepsakeGrantLevel", "_DebugMaxGun", "_DebugOpenRunClear",
    "_DebugOpenSellTrait", "_DebugOpenWeaponUpgrade", "_DebugSpawnAphrodite", "_DebugSpawnAres",
    "_DebugSpawnArtemis", "_DebugSpawnAthena", "_DebugSpawnChaos", "_DebugSpawnDemeter",
    "_DebugSpawnDionysus", "_DebugSpawnFish", "_DebugSpawnFountain", "_DebugSpawnHammer",
    "_DebugSpawnHermes", "_DebugSpawnNPC", "_DebugSpawnPom", "_DebugSpawnPoseidon",
    "_DebugSpawnStore", "_DebugSpawnZeus",
    -- Only in older versions
    "AspectDisplayNames", "BoonDisplayNames", "ChaosBlessingDescriptions", "ChaosCurseDescriptions",
    "ChoiceDisplayNames", "ContractorItemDescriptions", "ContractorItemNames", "CuePrefixToSpeaker",
    "DuoBoonGods", "FishDisplayNames", "GodBoonDescriptions", "GodDisplayNames", "GodFlavorText",
    "HammerDescriptions", "KeepsakeDescriptions", "KeepsakeDisplayNames", "KeepsakeGiftNames",
    "LocationDisplayNames", "MetaUpgradeDescriptions", "MetaUpgradeDisplayNames",
    "MirrorFlavorText", "NPCDisplayNames", "ObjectiveDescriptions", "PactFlavorText",
    "QuestDescriptions", "ResourceDisplayNames", "SlotDescriptions", "StatusEffectDescriptions",
    "TrackDisplayNames", "WeaponDisplayNames", "WellItemDescriptions", "WellItemNames",
    "_EnglishBackup", "_LocalizableTables", "_SubtitleReadingEnabled", "_capturedFlavorText",
    "_rewardMenuOpen",
}) do
    if SaveIgnores then SaveIgnores[name] = true end
end

GameTextNames = GameTextNames or {}
GameTextDescriptions = GameTextDescriptions or {}

-- Icons stand for a word on screen. Most icon names are text ids themselves, or are
-- once "Small" is taken off. These are the exceptions. Any other icon is silent.
local IconTextIds = {
    Elite = "HealthBarElite",
    HammerSmall = "WeaponUpgrade",
    LootSmall = "GodBoonPlural",
    PoisonIcon = "Poison",
    PomSmall = "StackUpgrade",
    RandomHammerSmall = "WeaponUpgrade",
    RandomLootSmall = "GodBoon",
    ReRoll_Small = "ReRollAlt_Small",
    RewardBoon = "GodBoon",
    ShrinePoint = "RoomRewardShrinePointDrop",
}

-- {A2} is drawn as the key bound to an action, and the DLL's ControlKeyName knows which.
-- Without it say the action.
local ControlTextIds = {
    A1 = "Attack1",
    A2 = "Attack2",
    A3 = "Attack3",
    AS = "Assist",
    AT = "AdvancedTooltip",
    CX = "Codex",
    G = "Gift",
    I = "Use",
    RL = "Reload",
    RU = "Rush",
    SH = "Shout",
}

local MaxDepth = 6
local Resolve

-- "NewTotal[1]" and "OnExpire.TraitData.Name" are paths into data.
local function ReadPath(root, path)
    local value = root
    for key in path:gmatch("[^%.%[%]]+") do
        if type(value) ~= "table" then return nil end
        local item = value[key]
        if item == nil then item = value[tonumber(key)] end
        value = item
    end
    return value
end

local function ReadValue(path, data)
    local root, rest = path:match("^([%w_]+)%.(.+)$")
    if root == "TooltipData" or root == "TempTextData" then
        return ReadPath(data, rest)
    end
    if data ~= nil and data[path] ~= nil then return data[path] end
    return ReadPath(_G, path)
end

local function FormatNumber(value)
    if value == math.floor(value) then return string.format("%d", value) end
    return (string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", ""))
end

local function FormatValue(value, format, data, depth)
    if type(value) == "string" then
        if GameTextNames[value] then return Resolve(GameTextNames[value], data, depth + 1) end
        value = tonumber(value) or value
    end
    if type(value) == "number" then
        local text = FormatNumber(value)
        if format == "P" or format == "p" then
            text = (value >= 0 and "+" or "") .. text .. "%"
        end
        return text
    end
    if type(value) == "string" then return value end
    return nil
end

local function IconWord(icon, depth)
    local id = icon:match("^Icons%.(.+)$") or icon
    if id == "RightArrow" then return UIStrings and UIStrings.To or "to" end
    if id == "Slash" or id == "Div" then return "/" end
    local name = GameTextNames[id]
    if not name or name:find("^{!Icons%.[%w_]+}$") then
        id = id:gsub("_Grayscale$", ""):gsub("_Active$", "")
        local base = id:gsub("_?Small$", "")
        name = GameTextNames[IconTextIds[id] or IconTextIds[base] or base]
    end
    if not name then return "" end
    return Resolve(name:gsub("{!.-}", ""), nil, depth + 1) or ""
end

-- An icon or key next to its own name must not be said twice: "{RU} Dash",
-- "{!Icons.GoldLaurel} rewards" with an icon called Golden Rewards.
local function DropRepeat(word, after)
    after = after:gsub("{.-}", ""):gsub("^%s+", "")
    if after:sub(1, #word) == word then return "" end
    local last, following = word:match(" ([%w]+)$"), after:match("^%w+")
    if last and following and last:lower() == following:lower() then return (word:gsub(" %w+$", "")) end
    return word
end

-- Turn markup into words. Returns nil if a value is missing.
local function ResolveLine(text, data, depth)
    local missing = false
    text = text:gsub("\194\160", " ")
    -- A leading icon is only a picture of the name after it.
    text = text:gsub("^%s*{!Icons%.[%w_]+}%s*(%a)", "%1")
    -- [Angriffe]{$Keywords.Attack}: the bracket is the inflected word to show.
    -- German sometimes has the space before the keyword instead of after it:
    -- "[Scharmützeln] {$Keywords.Encounter}erleidest".
    text = text:gsub("(%b[])%s+({%$Keywords%.[%w_]+})(%w)", "%1%2 %3")
    text = text:gsub("(%b[])%s+({%$Keywords%.[%w_]+}{#%w+})(%w)", "%1%2 %3")
    text = text:gsub("(%b[])%s*{%$Keywords%.[%w_]+}", function(word) return word:sub(2, -2) end)
    text = text:gsub("{%$Keywords%.([%w_]+)}", function(id)
        return GameTextNames[id] and Resolve(GameTextNames[id], data, depth + 1) or ""
    end)
    text = text:gsub("{%$([^}:]+):?(%a?)}", function(path, format)
        local value = FormatValue(ReadValue(path, data), format, data, depth)
        if value == nil then missing = true end
        return value or ""
    end)
    text = text:gsub("{!TempTextData%.([%w_]+)}", function(key)
        local icon = type(data) == "table" and data[key]
        return type(icon) == "string" and "{!Icons." .. icon:gsub("^{!Icons%.", ""):gsub("}$", "") .. "}" or ""
    end)
    -- \1 is a space that disappears before punctuation.
    text = text:gsub("{!([%w_%.]+)}()", function(icon, after)
        local word = DropRepeat(IconWord(icon, depth), text:sub(after))
        if word == "" then return " " end
        return " " .. word .. "\1"
    end)
    text = text:gsub("{(%u[%u%d]*)}()", function(control, after)
        local key = ControlKeyName and ControlKeyName(control)
        if key then return UIStrings[key] or key end
        local name = GameTextNames[ControlTextIds[control]]
        return name and DropRepeat(Resolve(name, nil, depth + 1), text:sub(after)) or ""
    end)
    text = text:gsub("{+[^}]*}+", "")
    text = text:gsub("\\Column[^%d{\\]*%d+", " "):gsub("\\", ""):gsub("@%S+", "")
    text = text:gsub("\1%s*([%.,;:%)!%?%%])", "%1"):gsub("\1", " ")
    text = text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    return text, missing
end

Resolve = function(raw, data, depth)
    depth = depth or 0
    if type(raw) ~= "string" or depth > MaxDepth then return nil end

    -- {^TooltipData.Name} includes another entry's description.
    raw = raw:gsub("{%^([^}]+)}", function(path)
        local id = ReadValue(path, data)
        return GameTextDescriptions[id] or ""
    end)

    -- "- " starts a line of a list in the longer notices.
    raw = raw:gsub("\n%s*%- ", "\\n{!Icons.Bullet}")

    -- A blank line starts a new paragraph.
    local noSpaces = _CurrentLanguage == "ja" or _CurrentLanguage == "zh-CN"
    if noSpaces then
        raw = raw:gsub("\n%s*\n%s*(%S)", "。\\n%1")
        for _, mark in ipairs({ "。", "！", "？", "…", "」", "”" }) do raw = raw:gsub(mark .. "%s*。", mark) end
    else
        raw = raw:gsub("\n%s*\n%s*(%S)", "\\n%1")
    end
    local result = ""
    for line in (raw .. "\\n"):gmatch("(.-)\\n") do
        local isStat = line:find("{!Icons.Bullet}", 1, true) ~= nil
        local text, missing = ResolveLine(line, data, depth)
        if text ~= "" and not (isStat and missing) then
            if result == "" then
                result = text
            elseif isStat and not result:find("[%.!%?:;,]$") and not result:find("。$") then
                result = result .. ". " .. text
            elseif result:find("[%w%%%)]$") then
                result = result .. ". " .. text
            elseif noSpaces and not isStat then
                result = result .. text
            else
                result = result .. " " .. text
            end
        end
    end
    return result
end

local function Lookup(texts, id, data)
    if id == nil or texts[id] == nil then return nil end
    local ok, text = pcall(Resolve, texts[id], data, 0)
    if not ok then
        if LogEvent then LogEvent("[GAMETEXT] " .. tostring(id) .. ": " .. tostring(text)) end
        return nil
    end
    return text ~= "" and text or nil
end

function GameTextName(id, data) return Lookup(GameTextNames, id, data) end
function GameTextDescription(id, data) return Lookup(GameTextDescriptions, id, data) end

-- Resolve a string that holds markup but is not in the text files.
function GameTextResolve(raw, data)
    local ok, text = pcall(Resolve, raw, data, 0)
    return ok and text or nil
end

-- What an entry's tooltip box says. Many names only hold a keyword, and the game
-- shows that keyword's description beside it.
function GameTextTooltip(id, data)
    local keyword = GameTextNames[id] and GameTextNames[id]:match("{%$Keywords%.([%w_]+)}")
    return GameTextDescription(id, data) or GameTextDescription(keyword, data)
end

-- The tooltips the game shows beside a description, one for each keyword in it and
-- for each icon whose own text has a description:
-- { "Cast. Press Right mouse button for a powerful ranged attack...", ... }.
function GameTextTips(id, data)
    local tips, seen, raw = {}, {}, id and GameTextDescriptions[id]
    if not raw then return tips end
    raw = raw:gsub("{%^([^}]+)}", function(path) return GameTextDescriptions[ReadValue(path, data)] or "" end)
    for kind, keyword in raw:gmatch("{[%$!](%a+)%.([%w_]+)}") do
        -- Slash is the stroke in "50/100", and the name of a sword attack too.
        local isTip = kind == "Keywords" or kind == "Icons" and keyword ~= "Slash"
        local definition = isTip and not seen[keyword] and GameTextDescription(keyword, data)
        seen[keyword] = true
        -- "Attack" and "Attacks" are two keywords with one definition.
        if definition and not seen[definition] then
            seen[definition] = true
            local name = GameTextName(keyword)
            tips[#tips + 1] = name and GameTextSentence(name) .. " " .. definition or definition
        end
    end
    return tips
end

-- Speak now, then the tooltips after it. Whatever is spoken next cuts them off.
function GameTextSpeak(speech, tips)
    PrismSilence()
    PrismSpeak(speech)
    for _, tip in ipairs(tips or {}) do PrismSpeakQueue(tip) end
end

-- ---- Resources ----

local ResourceTextIds = {
    Gems = "Gem",
    GiftPoints = "GiftPoint",
    LockKeys = "LockKeyDrop",
    MetaPoints = "MetaPoint",
    Money = "Currency",
    SuperGems = "SuperGem",
    SuperGiftPoints = "SuperGiftPoint",
    SuperLockKeys = "SuperLockKey",
}
local SingularTextIds = { LockKeys = "LockKey", SuperGems = "SuperGemDrop" }

-- name is a key of GameState.Resources, or "Money".
function GameResourceName(name, amount)
    return GameTextName(amount == 1 and SingularTextIds[name] or ResourceTextIds[name] or name)
end

function GameResourceAmount(name, amount)
    return tostring(amount) .. " " .. (GameResourceName(name, amount) or "")
end

-- ---- Characters and things in a room ----

-- The game writes "? ? ?" for a character who has not said their name.
function GameCharacterName(id)
    local name = GameTextName(id)
    if name and not name:find("[^%?%s]") then return UIStrings.UnknownSpeaker end
    return name
end

local ObjectTextIds = {
    CerberusKey = "ClearedCerberus_I_Subtitle",
    HealthFountain = "Fountain",
    HealthFountainAsphodel = "Fountain",
    HealthFountainElysium = "Fountain",
    HealthFountainStyx = "Fountain",
    RandomStack = "StackUpgrade",
}

-- Things the game never names.
local ObjectStrings = {
    HealDropMinor = "Food",
    RoomRewardHealDrop = "Food",
    Story = "CharacterRoom",
    Shop = "CharonShop",
}

-- name is the type of an object, room reward or shop item. The same thing goes by
-- several: "MetaPoints", "RoomRewardMetaPointDrop", "StoreRewardMetaPointDrop".
function GameObjectName(name)
    if name == nil then return nil end
    if ObjectStrings[name] then return UIStrings[ObjectStrings[name]] end
    local base = name:gsub("^StoreReward", ""):gsub("^Store", ""):gsub("_Field", "")
    local bare = base:gsub("Drop%a*$", "")
    return GameTextName(ObjectTextIds[bare]) or GameTextName(ResourceTextIds[name])
        or GameCharacterName(name) or GameCharacterName(base) or GameCharacterName(bare) or name
end

-- ---- Mirror talents and Pact conditions ----

-- What one rank does. inRun: the text of the icons shown during an escape attempt,
-- which can also give the current value.
function GameMetaUpgradeDescription(name, inRun)
    local data = MetaUpgradeData[name]
    if not data then return nil end
    local id, current = name, nil
    if inRun then
        if data.InRunTooltip and CurrentRun.Hero and not CurrentRun.Hero.IsDead then id = data.InRunTooltip end
        local getCurrent = data.InRunValueFunctionName and _G[data.InRunValueFunctionName]
        current = getCurrent and getCurrent()
    end
    return GameTextTooltip(id, {
        BaseValue = GetMetaUpgradeStatDelta(data),
        StartingValue = data.BaseValue or 0,
        CurrentValue = current,
        DisplayValue = data.DisplayValue or 0,
    })
end

-- What that many ranks add up to, "+30%", or nil.
function GameMetaUpgradeTotal(name, ranks)
    local data = MetaUpgradeData[name]
    if not data or ranks <= 0 then return nil end
    local id = GetMetaUpgradeShortTotalText(data, nil, ranks)
    -- "+20% vs." and an icon with no name.
    if name == "VulnerabilityEffectBonusMetaUpgrade" then id = name .. "_ShortTotalNoIcon" end
    return GameTextName(id, { Amount = round(GetTotalStatChange(data, ranks), 2) })
end

-- ---- Traits: boons, hammer upgrades, keepsakes, aspects ----

-- The values a trait's text needs, worked out the way the game's screens do it.
-- args go to SetTraitTextData: OldOnly shows current values, as in the boon tray.
function GameTraitData(trait, args, rarity)
    if CurrentRun == nil or CurrentRun.Hero == nil then return trait end
    local ok, data = pcall(function()
        local data
        if type(trait) == "string" then
            data = GetProcessedTraitData({ Unit = CurrentRun.Hero, TraitName = trait, Rarity = rarity or "Common" })
        else
            data = DeepCopyTable(trait)
        end
        SetTraitTextData(data, args)
        return data
    end)
    if ok then return data end
    return type(trait) == "table" and trait or TraitData[trait]
end

local function TraitTextId(getId, trait, args)
    if type(trait) == "string" then trait = TraitData[trait] or { Name = trait } end
    local ok, id = pcall(getId, trait, args)
    return ok and id or trait.Name, trait.Name
end

function GameTraitName(trait)
    if trait == nil then return nil end
    local id, name = TraitTextId(GetTraitTooltipTitle, trait)
    -- For a Chaos boon the game's function returns the finished name.
    return GameTextName(id) or GameTextName(name) or (id ~= name and id or nil)
end

local function TraitText(trait, args)
    args = args and ShallowCopyTable(args) or {}
    local ok, owned = pcall(HeroHasTrait, type(trait) == "table" and trait.Name or trait)
    owned = ok and owned
    if not owned then args.Initial = true end
    local id, name = TraitTextId(GetTraitTooltip, trait, args)
    return id, name, args.Data or GameTraitData(trait, owned and { OldOnly = true } or nil, args.Rarity)
end

-- What a trait does: with its current values if Zagreus has it, otherwise with the
-- values it would give. args as for GetTraitTooltip, plus Data if the values are
-- already worked out.
function GameTraitDescription(trait, args)
    if trait == nil then return nil end
    local id, name, data = TraitText(trait, args)
    return GameTextDescription(id, data) or GameTextDescription(name, data)
end

-- The tooltips beside that description.
function GameTraitTips(trait, args)
    if trait == nil then return {} end
    local id, name, data = TraitText(trait, args)
    return GameTextTips(GameTextDescriptions[id] and id or name, data)
end

-- "Epic", or "Duo" for a duo boon. rarity replaces the trait's own.
function GameTraitRarity(trait, rarity)
    return GameTextName(trait.CustomRarityName) or GameTextName(rarity or trait.Rarity)
end

-- Who gives a boon: "Zeus", "Zeus, Poseidon" for a duo boon, or nil.
function GameTraitGods(traitName)
    if TraitData[traitName] and TraitData[traitName].IsDuoBoon then
        local gods, count = {}, 0
        for lootName, loot in pairs(LootData) do
            if loot.GodLoot and loot.LinkedUpgrades and loot.LinkedUpgrades[traitName] then
                count = count + 1
                gods[count] = GameTextName(lootName)
            end
        end
        table.sort(gods)
        if count == 2 then return gods[1] .. ", " .. gods[2] end
    end
    local ok, lootName = pcall(GetLootSourceName, traitName)
    return ok and lootName and GameTextName(lootName) or nil
end

-- The weapon an aspect belongs to, "SwordWeapon", or nil if the trait is no aspect.
function GameAspectWeapon(traitName)
    for weaponName, aspects in pairs(WeaponUpgradeData) do
        for _, aspect in pairs(aspects) do
            if type(aspect) == "table" and traitName ~= nil and aspect.TraitName == traitName then return weaponName end
        end
    end
end

-- ---- Description boxes on screen ----

local MaxBoxes = 400
local boxes, boxOrder, boxNext = {}, {}, 1

local function RememberBox(args)
    if type(args) ~= "table" or not args.UseDescription or args.Id == nil or args.Text == nil then return end
    if boxes[args.Id] == nil then
        if boxOrder[boxNext] then boxes[boxOrder[boxNext]] = nil end
        boxOrder[boxNext] = args.Id
        boxNext = boxNext % MaxBoxes + 1
    end
    boxes[args.Id] = { Text = args.Text, Data = args.LuaValue }
end

-- The quote at the top of a shop or boon screen, which the game picks at random.
-- For joining game text, which sometimes ends with punctuation of its own.
function GameTextSentence(text)
    for _, stop in ipairs({ ".", "!", "?", ":", "。", "！", "？", "：" }) do
        if text:sub(-#stop) == stop then return text end
    end
    return text .. "."
end

local flavorTextId = nil

-- The quote of the screen being opened, once.
function GameTextTakeFlavor()
    local id = flavorTextId
    flavorTextId = nil
    return GameTextName(id)
end

ModUtil.WrapBaseFunction("CreateTextBox", function(baseFunc, args)
    RememberBox(args)
    if args and type(args.Text) == "string" and args.Text:find("_FlavorText", 1, true) then
        flavorTextId = args.Text
    end
    return baseFunc(args)
end)

ModUtil.WrapBaseFunction("ModifyTextBox", function(baseFunc, args)
    RememberBox(args)
    return baseFunc(args)
end)

-- Text id and values of the description last put in a component, or nil.
function GameTextBox(id)
    local box = id and boxes[id]
    if box then return box.Text, box.Data end
end

function GameTextBoxDescription(id)
    return GameTextDescription(GameTextBox(id))
end

function GameTextBoxTips(id)
    return GameTextTips(GameTextBox(id))
end

-- ---- Tables that look their values up when read ----

-- Ids     key -> text id. Without it (or for a key it lacks) the key is the id.
-- Strict  only keys in Ids are in the table.
-- Field   "Description" for descriptions.
-- Own     key -> UIStrings key, for the few things the game has no text for.
function GameTextTable(args)
    local ids, own = args.Ids or {}, args.Own or {}
    local get = args.Field == "Description" and GameTextDescription or GameTextName
    return setmetatable({}, { __index = function(_, key)
        if own[key] then return UIStrings[own[key]] end
        local id = ids[key]
        if id == nil and not args.Strict then id = key end
        return id and get(id)
    end })
end
