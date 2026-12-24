--[[
Mod: CastFinder
Version: 1

Repeats a short ping while your cast ammo (Bloodstone) lies on the ground, so you can
walk to it and pick it up. It leads to the nearest one, and stops when none are left.

  Left/right is where the ammo is. The pitch is higher when it is up the screen from
  you and lower when it is down the screen. The pings come faster and louder as you
  get closer. The game pulls the ammo to you over the last steps.

Toggle: Ctrl+Backslash on keyboard. On by default.
State set by C++ via _CastTones global (persisted to disk).

Ammo stuck in an enemy makes no sound until it drops. Everything that drops ammo goes
through CheckAmmoDrop.
--]]

-- Nil-safety: bridge may not be registered yet
if not AccessibilityEnabled or not AccessibilityEnabled() then return end

local LANDING_TIME = 0.5     -- the ammo is thrown up as it drops
local PAN_DISTANCE = 800     -- this far to the side is fully left or right
local PITCH_DISTANCE = 800   -- this far up or down is an octave higher or lower
local NEAR = 250             -- from here the ammo flies to you by itself
local FAR = 1500             -- no slower or quieter than at this distance
local INTERVAL_NEAR = 0.25
local INTERVAL_FAR = 0.9
local INTERVAL_PAUSED = 0.5  -- how often to look again during dialogue and menus

local _search = 0 -- counts drops; only the newest search keeps running

local function _Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- Where the nearest ammo is from the player: dx, dy, distance. Nil when there is none.
local function _Nearest(ids)
    local hero = GetLocation({ Id = CurrentRun.Hero.ObjectId })
    if not hero or not hero.X then return nil end
    local bestX, bestY, best
    for _, id in pairs(ids) do
        local ammo = GetLocation({ Id = id })
        if ammo and ammo.X then
            local dx, dy = ammo.X - hero.X, ammo.Y - hero.Y
            local distance = math.sqrt(dx * dx + dy * dy)
            if not best or distance < best then bestX, bestY, best = dx, dy, distance end
        end
    end
    return bestX, bestY, best
end

-- Sounds one ping and returns the time until the next, or nil when the search is over.
local function _Ping()
    if not CurrentRun or not CurrentRun.Hero or CurrentRun.Hero.IsDead then return nil end
    local ids = GetIdsByType({ Name = "AmmoPack" })
    if not ids or IsEmpty(ids) then return nil end
    if _CastTones == false or not IsEmpty(ActiveScreens) or not IsInputAllowed({}) then
        return INTERVAL_PAUSED
    end
    local dx, dy, distance = _Nearest(ids)
    if not distance then return nil end

    local far = _Clamp((distance - NEAR) / (FAR - NEAR), 0, 1)
    -- Y grows down the screen
    CastTone(_Clamp(dx / PAN_DISTANCE, -1, 1), _Clamp(-dy / PITCH_DISTANCE, -1, 1), 1 - 0.6 * far)
    return INTERVAL_NEAR + (INTERVAL_FAR - INTERVAL_NEAR) * far
end

local function _Search()
    _search = _search + 1
    local mine = _search
    thread(function()
        local delay = LANDING_TIME
        while delay do
            wait(delay)
            if mine ~= _search then return end
            local ok, result = pcall(_Ping)
            if not ok then
                if LogEvent then LogEvent("[CAST-TONE] " .. tostring(result)) end
                return
            end
            delay = result
        end
    end)
end

ModUtil.WrapBaseFunction("CheckAmmoDrop", function(baseFunc, ...)
    baseFunc(...)
    _Search()
end)
