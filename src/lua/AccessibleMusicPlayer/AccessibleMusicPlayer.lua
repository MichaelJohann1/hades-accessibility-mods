--[[
Mod: AccessibleMusicPlayer
Author: Accessibility Layer
Version: 1

Provides screen reader accessibility for the Music Player (Jukebox) Screen.
- Adds OnMouseOverFunctionName to music track data for cursor navigation speech
- Speaks track name + play/pause status on cursor hover
- Wraps OpenMusicPlayerScreen to announce screen name + unlocked track count
- Wraps HandleTrackButtonInput to announce play/pause/track change
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

local function TrackName(trackPath)
    return GameTextName(GetMusicTrackTitle(trackPath)) or GameTextName("MusicPlayerHiddenTrack")
end

-- ============================================================
-- Set OnMouseOverFunctionName on all music track data entries
-- These tables get AttachLua'd to PlayButton components by the game
-- ============================================================
if MusicPlayerTrackOrderData and MusicPlayerTrackData then
    for _, trackName in ipairs(MusicPlayerTrackOrderData) do
        local trackData = MusicPlayerTrackData[trackName]
        if trackData then
            trackData.OnMouseOverFunctionName = "AccessibleMusicTrackMouseOver"
        end
    end
end

-- ============================================================
-- Global handler for music track mouse-over
-- Called by UIScripts global handler when cursor moves to a PlayButton
-- Receives the trackData table (linked via AttachLua) as argument
-- ============================================================
function AccessibleMusicTrackMouseOver(button)
    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not IsScreenOpen("MusicPlayer") then return end
    if not button then return end

    local trackName = button.Name
    if not trackName then return end

    local parts = {}

    -- Track name
    local displayName = TrackName(trackName)
    parts[#parts + 1] = displayName

    -- Currently playing status
    if MusicName == trackName then
        if MusicPlayerTrackPaused then
            parts[#parts + 1] = UIStrings.PausedStatus
        else
            parts[#parts + 1] = UIStrings.NowPlayingStatus
        end
    end

    -- Build speech
    local speech = ""
    for i, part in ipairs(parts) do
        if i == 1 then
            speech = part
        else
            speech = speech .. ". " .. part
        end
    end

    if speech ~= "" then
        PrismSilence()
        PrismSpeak(speech)
    end
end

-- ============================================================
-- Wrap OpenMusicPlayerScreen to announce screen name + track count
-- ============================================================
ModUtil.WrapBaseFunction("OpenMusicPlayerScreen", function(baseFunc, args)
    _Log("[SCREEN-OPEN] Music Player (OpenMusicPlayerScreen)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        local unlockedCount = 0
        local totalCount = 0
        if MusicPlayerTrackOrderData and MusicPlayerTrackData then
            totalCount = #MusicPlayerTrackOrderData
            for _, trackName in ipairs(MusicPlayerTrackOrderData) do
                local trackData = MusicPlayerTrackData[trackName]
                if trackData and GameState and GameState.Cosmetics and GameState.Cosmetics[trackData.Name] then
                    unlockedCount = unlockedCount + 1
                end
            end
        end
        PrismSilence()
        PrismSpeak(string.format(UIStrings.MusicPlayerOpenFmt, unlockedCount, totalCount))
    end

    baseFunc(args)
end)

-- ============================================================
-- Wrap HandleTrackButtonInput to announce play/pause/track change
-- ============================================================
ModUtil.WrapBaseFunction("HandleTrackButtonInput", function(baseFunc, screen, button)
    -- Capture state before action
    local prevMusic = MusicName
    local prevPaused = MusicPlayerTrackPaused

    baseFunc(screen, button)

    if not AccessibilityEnabled or not AccessibilityEnabled() then return end
    if not button or not button.Data then return end

    local trackName = button.Data.Name
    if not trackName then return end
    local displayName = TrackName(trackName)

    PrismSilence()
    if MusicPlayerTrackPaused then
        PrismSpeak(string.format(UIStrings.PausedFmt, displayName))
    elseif prevMusic == trackName and prevPaused then
        PrismSpeak(string.format(UIStrings.ResumedFmt, displayName))
    else
        PrismSpeak(string.format(UIStrings.NowPlayingFmt, displayName))
    end
end)
