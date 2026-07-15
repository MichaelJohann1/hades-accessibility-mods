--[[
Mod: AccessibleFountainBeacon
Author: Accessibility Layer
Version: 1

Plays a repeating positional ping on Styx poison-cure fountains (PoisonCureFountainStyx)
so blind players can locate and walk to them by ear. Naturally scoped to Styx -- the
fountains only exist there, so GetIdsByType returns nothing elsewhere and the beacon is
silent. Speech-free; the ping is a world-positioned sound the engine pans by location.
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- Seconds between beacon pings.
local _beaconInterval = 2.0
-- The beacon sound. MUST be a 3D/world sound so the engine pans it by position --
-- UI sounds (e.g. AnnouncementPing) play dead-center. The fountain's own drink SFX
-- is authored 3D, so it beacons from the fountain's actual direction.
local _beaconSound = "/SFX/PoisonCureFountainDrink"

thread(function()
    while true do
        if AccessibilityEnabled and AccessibilityEnabled() and CurrentRun and CurrentRun.CurrentRoom then
            local ok, ids = pcall(GetIdsByType, { Name = "PoisonCureFountainStyx" })
            if ok and ids and #ids > 0 then
                for _, id in ipairs(ids) do
                    -- Positional: engine pans/attenuates the sound by the fountain's location.
                    pcall(PlaySound, { Name = _beaconSound, Id = id })
                end
            end
        end
        wait(_beaconInterval)
    end
end)
