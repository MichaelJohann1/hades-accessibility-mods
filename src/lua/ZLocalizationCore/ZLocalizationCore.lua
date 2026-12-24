-- ZLocalizationCore.lua
-- The mods' own words: menu names, button hints and sentences the game has no text
-- for. Everything the game does show on screen comes from GameText instead.
-- Loaded last (the Z puts it after all other mods).
--
-- {Id} stands for the game's own text with that id, in the game's language. A string
-- made only of {Id} and %s needs no translation.
-- {Id!} leaves out the exclamation mark, for use inside a longer sentence.
-- {Id:Value} is a game text with a blank in it, "Equipped: ...". Value is what the game
-- calls the blank, without "TempTextData.". The mod fills it in like a %s.
-- %s is filled in by the mod that uses the string.

local English = {
    -- Our own menus
    RewardMenu = "Reward Menu",
    DoorMenu = "Door Menu",
    StoreMenu = "Store Menu",
    ResourceInfo = "Resource Info",
    Relationships = "Relationships",

    -- The game's screens
    HouseContractor = "{GhostAdminScreen_Title}",
    FatedList = "{QuestLog}",
    KeepsakeDisplayCase = "{AwardMenu_Title}",
    WellOfCharon = "{Store_Title}",
    WretchedBroker = "{MarketScreen_Title}",
    PoolOfPurging = "{SellTrait_Title}",
    BoonInfo = "{AdvancedTooltip}",
    BoonTrayFmt = "{GodBoonPlural}: %s",
    WeaponAspectsOpenFmt = "Weapon Aspects, %s. {SuperLockKey}: %s. Up and Down to browse aspects, press to equip or upgrade.",
    MusicPlayerOpenFmt = "{MusicPlayerScreen_Title}. %s of %s tracks unlocked. Up and Down to browse, press to play or pause.",
    RunHistoryOpenFmt = "{RunHistoryScreen_Title}. %s past runs. Left and Right to browse.",
    UpDownBrowse = "Up and Down to browse",
    Close = "{Shell_Back}",
    PageFmt = "Page %s of %s",
    CategoryFmt = "%s category",
    EntryOfFmt = "Entry %s of %s",

    -- State of an item
    Locked = "{UseExitDoorWhileLocked}",
    Equipped = "{Equipped_Subtitle!}",
    CannotAfford = "{NotEnoughResources!}",
    Purchased = "Purchased",
    Blocked = "Blocked",
    SoldOut = "Sold Out",
    Free = "Free",
    MaxLevel = "{MaxUpgrade}",
    NotUnlocked = "{UseExitDoorWhileLocked}",
    ActiveRemovable = "Active, can be removed",
    CanReAdd = "Removed, can be added again",
    InProgress = "In Progress",
    ReadyToCollect = "{Objective_TimeChallengeReward}",
    Completed = "{QuestLog_QuestComplete!}",
    PreviouslyAcquired = "Previously acquired",
    NotYetAcquired = "Not yet acquired",
    LevelFmt = "Level %s",
    UpToFmt = "up to %s",
    To = "to",

    -- Keys in game text, "Press {A2} to attack". Used by ControlKeyName in the DLL.
    MouseLeft = "Left mouse button",
    MouseRight = "Right mouse button",
    MouseMiddle = "Middle mouse button",
    SpaceKey = "Space",
    NoKey = "no key set",

    -- Buying and changing things. Amounts come with their name, "5 Darkness".
    CostFmt = "Cost: %s",
    CostHealthFmt = "Cost: %s {Health}",
    RefundFmt = "Refund: %s",
    UnlockCostFmt = "Costs %s to unlock",
    RewardFmt = "{QuestLogReward:Amount}",
    RerollCostFmt = "Cost: %s, charges left: %s",
    UsesLeftFmt = "uses left: %s",
    ObolsAvailableFmt = "{Currency}: %s",
    GemsAvailableFmt = "{Gem}: %s",
    BoonsToSellFmt = "{GodBoonPlural}: %s",
    SellForFmt = "{UseTraitShop_Unlocked}: %s {Currency}",
    SoldFmt = "Sold %s for %s {Currency}",
    SwitchToFmt = "{MetaUpgradeSwap}: %s",
    SwitchedToFmt = "Switched to %s",
    AspectFmt = "Aspect %s",
    TitanBloodUpgradeFmt = "{UseWeaponUpgrade}: %s {SuperLockKey}",
    TitanBloodUnlockFmt = "Unlock: %s {SuperLockKey}",
    UpgradeAspectFmt = "Upgrade %s: %s {SuperLockKey}",
    UnlockAspectFmt = "Unlock %s: %s {SuperLockKey}",
    UpgradeCompanion = "Upgrade %s to Level %s: %s {SuperGiftPoint}",
    NotEnoughAmbrosia = "{NotEnoughResources!}",
    CompanionMaxed = "%s, {MaxUpgrade}",
    EquipFirstToUpgrade = "equip this Companion first to upgrade",
    NextGiftFmt = "next: %s",
    HeartsFmt = "%s hearts",
    HeartsOfFmt = "%s of %s hearts",

    -- Pact of Punishment
    HeatOfFmt = "%s of %s {RoomRewardShrinePointDrop}",
    HeatLabelFmt = "{RoomRewardShrinePointDrop}: %s",
    AddHeatFmt = "Adds %s {RoomRewardShrinePointDrop}",
    RemoveHeatFmt = "Removes %s {RoomRewardShrinePointDrop}",
    HeatTooHigh = "{AboveShrineRewardThreshold}",

    -- Rooms and what is in them
    ChamberFmt = "{RoomAlt} %s",
    Stairway = "Stairway",
    MiniBoss = "Mini-Boss",
    CharonShop = "{Charon}, {UseStore}",
    CharacterRoom = "Character Room",
    Food = "Food",
    FoodDropped = "Food, dropped",
    BreakableUrn = "Breakable Urn",
    CuringPool = "{UsePoisonCure}",
    SackOfObols = "Sack of {Currency}, {HealthBarElite}",
    EscapeWindow = "Escape Window",
    HeadChef = "Head Chef",
    Bed = "Bed",
    SeedController = "Seed Controller",
    WaterCooler = "Water Cooler",
    OfficePoster = "Office Poster",
    EldestSigil = "{NyxQuestItem}",
    DoorToOffice = "Door to Admin Office",
    PathToGarden = "Path to Garden",
    ExaminePointFmt = "{UseExamineMisc} %s",

    -- Life, shown as numbers or bars
    Health = "{Health}",
    HealthFmt = "%s {Health}",
    HealthOfFmt = "%s of %s {Health}",
    HealedFmt = "+%s {HealthRestore}, %s {Health}",
    LostHealthFmt = "{ChaosAnvilRemove_CombatText!:Name}, %s {Health}",
    MaxHealthGainFmt = "+%s {HealthUp_Small}",
    DeathDefianceFmt = "{ExtraChance}! Uses left: %s",
    LuckyToothFmt = "{ReincarnationTrait}! Uses left: %s",
    Killed = "Killed",
    Armor = "{Armor}",
    ArmorBroken = "Armor broken",
    DamageFeedbackOff = "Damage feedback off",
    DamageFeedbackAudible = "Damage feedback audible healthbars",
    DamageFeedbackDealt = "Damage feedback damage dealt",
    DamageFeedbackCombined = "Damage feedback combined",
    AttackWarningsOn = "Attack warning tones on",
    AttackWarningsOff = "Attack warning tones off",
    CastTonesOn = "Cast tones on",
    CastTonesOff = "Cast tones off",

    -- Notices during a run
    AcquiredFmt = "{ChaosAnvilAdd_CombatText!:Name}",
    EquippedFmt = "{WeaponAcquired:AcquiredWeaponData.Name}",
    ChooseFmt = "Choose: %s",
    InfernalTroveChallenge = "{ChallengeSwitch}. {Objective_TimeChallenge}",
    ErebusChallenge = "{Challenge}. {Objective_PerfectClear}",
    ThanatosChallenge = "{NPC_Thanatos_01}: compete for kills",
    SurviveForFmt = "{Objective_SurvivalTimer:RemainingSeconds}",
    MovingPlatforms = "Moving platforms",
    TightDeadline = "{BiomeSpeed}",
    TimeExpired = "{BiomeTimerExpired}",
    TimeRemainingFmt = "%s remaining",
    SecondsFmt = "%s seconds",
    MinutesFmt = "%s minutes",
    OneMinute = "1 minute",

    -- Speakers of subtitles
    Narrator = "Narrator",
    UnknownSpeaker = "Unknown",

    -- Run results, history and records
    CurrentRun = "Current Run",
    Died = "Died",
    RunOfFmt = "{RunHistoryScreen_Num} %s of %s",
    NoEarlierRuns = "No earlier runs",
    NoLaterRuns = "No later runs",
    GodModeFmt = "{GodMode} %s%%",
    TimeFmt = "{RunHistoryScreen_Time}: %s",
    WeaponFmt = "{RunHistoryScreen_Weapon}: %s",
    KeepsakeFmt = "{RunHistoryScreen_Keepsake}: %s",
    CompanionFmt = "{RunHistoryScreen_Assist}: %s",
    BoonCountFmt = "{RunHistoryScreen_Traits}: %s",
    DarknessLabelFmt = "{MetaPoint}: %s",
    ClearTimeFmt = "{RunClearScreen_ClearTime} %s",
    RecordTimeFmt = "{RunClearScreen_ClearTimeRecord} %s",
    RecordHeatFmt = "{RunClearScreen_ShrinePointsRecord} %s",
    WeaponClearsFmt = "{RunHistoryScreen_Weapon}: %s, {RunClearScreen_Header_Clears}: %s",
    TotalClearsFmt = "{RunClearScreen_TotalClears} %s",
    ClearStreakFmt = "{RunClearScreen_ClearStreak} %s",
    UsedTimesFmt = "{GameStatsScreen_Usage}: %s",
    NumClearsFmt = "{RunClearScreen_Header_Clears}: %s",
    BestTimeFmt = "{RunClearScreen_Header_RecordClearTime}: %s",

    -- Music stand
    NowPlayingStatus = "Now Playing",
    PausedStatus = "{PauseScreen_Title}",
    NowPlayingFmt = "Now Playing: %s",
    PausedFmt = "{PauseScreen_Title}: %s",
    ResumedFmt = "Resumed: %s",
}

local translation = {}

-- Look-ups have to wait until a string is spoken: the game's text and the language
-- are loaded after this file.
UIStrings = setmetatable({}, { __index = function(_, key)
    local text = translation[key] or English[key]
    if not text then return nil end
    local isFormat = text:find("%%s") ~= nil or text:find("{[%w_!]+:") ~= nil
    return (text:gsub("{([%w_]+)(!?):?([%w_%.]*)}", function(id, plain, blank)
        local data = blank ~= "" and { [blank] = "\3" } or nil
        local ok, name = pcall(GameTextName, id, data)
        -- A prompt, "{I} Examine", without the key
        local prompt = GameTextNames[id] and GameTextNames[id]:match("^{I}%s*(.+)$")
        if prompt then name = GameTextResolve(prompt, data) end
        name = ok and name or id
        if plain ~= "" then
            name = name:gsub("^\194\161", ""):gsub("[%s!%.]+$", ""):gsub("\239\188\129$", "")
        end
        if isFormat then name = name:gsub("%%", "%%%%"):gsub("\3", "%%s") end
        return name
    end))
end })

-- The DLL calls these when it loads a language: back to English, then the
-- language's file, which calls _ApplyLanguageData({ UIStrings = { ... } }).
function _BackupEnglishTables() end

function _RestoreEnglish() translation = {} end

function _ApplyLanguageData(langData)
    translation = type(langData) == "table" and langData.UIStrings or {}
end

-- Default language
if not _CurrentLanguage then
    _CurrentLanguage = "en"
end

local function _Log(msg)
    if LogEvent then LogEvent("[LOCALIZATION] " .. msg) end
end

_Log("LocalizationCore loaded. Language: " .. tostring(_CurrentLanguage))
