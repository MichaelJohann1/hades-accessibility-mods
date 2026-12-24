--[[
Mod: AttackWarning
Version: 1

Plays a short tone just before an enemy's attack lands, so you know when to dash.
The time between the tone and the attack is always the same (LEAD), whatever the
enemy's wind-up is, unless the wind-up itself is shorter.

  Bosses have their own lower, longer tone. Other enemies share a short high one.
  Left/right is where the enemy is, and enemies further away are quieter.

Toggle: Backslash on keyboard, R3 on controller. On by default.
State set by C++ via _AttackWarnings global (persisted to disk).

How it works: nearly every attack goes through AttackOnce, which waits out the
wind-up and then calls AttackerFireWeapon. Each of those waits gets its length from
CalcEnemyWait, so wrapping that tells us how long is left until the attack.
--]]

-- Nil-safety: bridge may not be registered yet
if not AccessibilityEnabled or not AccessibilityEnabled() then return end

local LEAD = 0.35            -- seconds from the tone to the attack
local LEAD_MIN = 0.1         -- with less time than this the tone would only sound with the hit
local REPEAT_MIN = 0.4       -- repeated shots closer together than this get one tone
local GAP = 0.12             -- shortest time between two tones of ordinary enemies
local PAN_DISTANCE = 900     -- this far to the side is fully left or right
local QUIET_DISTANCE = 1500  -- this far away is half volume

-- Attacks that cannot hurt you: dashes, summons, heals and shields.
local HARMLESS = {}
for _, name in ipairs({
    "BloodlessReposition", "ShadeSideDash", "ShadeSpearForwardDash", "ShadeBowSideDash",
    "ShadeMagicSideDash", "TimeCrystalDash", "SatyrDash", "FlurrySpawnerDash",
    "HarpySpawns", "HydraSummon", "HydraSummon2", "HydraSummonSpread",
    "HydraSummonSpread2", "HydraSummonSpread3", "HydraSpawns", "HydraSpawns2", "HydraHeal",
    "HydraSnap",
    "TheseusChariotWait", "HadesConsumeHeal", "HadesCerberusAssistMovement",
    "HadesMobilityCombo1", "HadesMobilityCombo2", "HadesMobilityCombo3", "HadesDash",
    "HadesSideDash", "HadesDashSlowPools", "HadesBidentRecoveryDash", "HadesBidentRangedChain",
    "HadesSpawns", "HadesSpawns2", "CrawlerSpawns", "CrawlerReburrow",
    "EliteDeathAllyHitShields", "EliteClones", "EliteSmoke", "IllusionistSplit",
    "IllusionistSplitElite", "ThanatosDeathCurse", "RangedBurrowerBurrow", "RatSummon",
    "CharonSpawns",
}) do
    HARMLESS[name] = true
end

-- Attacks that hit this many seconds after they are made: leaps, spins, and attacks
-- that mark the ground first. Measured in the game; anything not listed hits at once
-- or flies toward you.
local HIT_DELAY = {
    HarpyLightning = 0.75, HarpyLightningChase = 0.75, HarpyLightningChaseRage = 0.75,
    HarpyLightningCone = 0.75, HarpyLightningConeRage = 0.75, HarpyLightningLine = 0.45,
    HarpyLightningCardinal = 0.45, SummonAlectoLightningChase = 0.75,
    SummonAlectoWhipShot = 1.5, SummonMegaeraWhipWhirl = 0.75, SummonMegaeraHarpyBeam = 0.75,
    SummonTisiphoneBombingRun = 0.75,
    HydraBite = 0.8, -- the lunge back; HydraSnap is the bite itself
    HydraSlam = 0.68, HydraSlamFrenzy = 0.68, HydraSlamUntethered = 0.68,
    HydraSlamScattered = 0.68, HydraSlamScattered2 = 0.68, HydraSlamScatteredFrenzy = 0.68,
    MinotaurAxeOverhead = 0.27, MinotaurArmoredAxeOverhead = 0.27,
    Minotaur5AxeCombo3 = 0.27, MinotaurArmored5AxeCombo3 = 0.27,
    MinotaurLeapCombo3 = 0.27, MinotaurArmoredLeapCombo3 = 0.27,
    MinotaurLeapCombo4 = 0.27, MinotaurArmoredLeapCombo4 = 0.27,
    MinotaurLeapCombo5 = 0.27, MinotaurArmoredLeapCombo5 = 0.27,
    CharonGhostChargeLeft = 1.4, CharonGhostChargeRight = 1.4, -- until the ghosts set off
    CharonGhostChargeTopAndBot = 1.4, CharonGhostChargeLeftAndRight = 1.4, CharonGhostCharge360 = 1.4,
    TheseusSpearSpin = 0.2, HadesBidentSpin = 0.13, HadesWrath = 0.9,
}

for _, god in ipairs({ "Zeus", "Poseidon", "Aphrodite", "Athena", "Artemis", "Ares", "Dionysus", "Demeter" }) do
    HIT_DELAY["TheseusSpearSpin" .. god] = HIT_DELAY.TheseusSpearSpin
end

-- Side attacks (DumbFireAttack) that repeat by themselves and are worth a tone each time
local REPEATING = { HarpyBuildRageBlast = true }

local _attacks = setmetatable({}, { __mode = "k" }) -- the attack each thread is running
local _countingTicks = nil                          -- the attack about to pick its number of shots
local _lastTone = -1

local function _Safe(func, ...)
    local ok, err = pcall(func, ...)
    if not ok and LogEvent then LogEvent("[ATTACK-WARN] " .. tostring(err)) end
end

local function _Sound(enemy)
    local hero = GetLocation({ Id = CurrentRun.Hero.ObjectId })
    local from = GetLocation({ Id = enemy.ObjectId })
    if not hero or not from or not hero.X or not from.X then return end
    local now = _worldTime or 0
    if not enemy.IsBoss then
        if now >= _lastTone and now - _lastTone < GAP then return end
        _lastTone = now
    end
    local dx, dy = from.X - hero.X, from.Y - hero.Y
    local pan = math.max(-1, math.min(1, dx / PAN_DISTANCE))
    local distance = math.sqrt(dx * dx + dy * dy)
    local volume = 1 - 0.5 * math.min(1, distance / QUIET_DISTANCE)
    AttackWarningTone(pan, volume, enemy.IsBoss and 1 or 0)
end

local function _CanWarn(enemy)
    return CurrentRun and CurrentRun.Hero and not CurrentRun.Hero.IsDead
        and not enemy.IsDead and ActiveEnemies[enemy.ObjectId] == enemy
        and not IsCharmed({ Id = enemy.ObjectId })
end

-- Sounds the tone after delay seconds, unless the attack was called off by then.
-- landed: the attack has been made and is on its way, so it can no longer be called off.
local function _Schedule(attack, delay, landed)
    local enemy = attack.enemy
    thread(function()
        wait(delay)
        _Safe(function()
            if _AttackWarnings == false or not _CanWarn(enemy) then return end
            if not landed and (attack.over or not CanAttack({ Id = enemy.ObjectId })) then return end
            _Sound(enemy)
        end)
    end)
end

-- Whether an attack is worth a tone: aimed at the player by something that can hurt them.
local function _IsThreat(enemy, targetId, data)
    if _AttackWarnings == false or not enemy or not enemy.ObjectId or not data then return false end
    if enemy.NonHeroKillCombatText == "TrapKill" then return false end -- traps
    local weaponName = data.WeaponName or data.Name or enemy.WeaponName
    if HARMLESS[weaponName] or data.TargetFriends then return false end
    -- Does nothing itself. A pose before a combo counts: the first swing has no wind-up of its own
    if data.SkipFireWeapon and not data.DumbFireWeapons and not data.FireFunctionName
        and not (WeaponData[weaponName] and WeaponData[weaponName].WeaponCombo) then
        return false
    end
    -- Aimed at another enemy: charmed, or fighting for you
    if targetId and targetId ~= enemy.ObjectId and ActiveEnemies[targetId]
        and not data.TargetComboPartner then
        return false
    end
    return _CanWarn(enemy)
end

local function _NewAttack(enemy, targetId, data)
    local ok, threat = pcall(_IsThreat, enemy, targetId, data)
    if not ok or not threat then return nil end
    return { enemy = enemy, data = data, step = "start",
        hitDelay = HIT_DELAY[data.WeaponName or enemy.WeaponName] or 0 }
end

ModUtil.WrapBaseFunction("AttackOnce", function(baseFunc, enemy, currentRun, targetId, weaponAIData, ...)
    local co = coroutine.running()
    local attack = co and _NewAttack(enemy, targetId, weaponAIData)
    if not attack then return baseFunc(enemy, currentRun, targetId, weaponAIData, ...) end

    if weaponAIData.PreAttackWaitForAnimation and weaponAIData.PreAttackAnimation ~= nil then
        attack.step = "end" -- the first half waits for the animation instead
    end
    _attacks[co] = attack
    local result = baseFunc(enemy, currentRun, targetId, weaponAIData, ...)
    attack.over = true
    if _attacks[co] == attack then _attacks[co] = nil end
    return result
end)

-- Enemies that charge at you
ModUtil.WrapBaseFunction("RamAILoop", function(baseFunc, enemy, currentRun, aiData, ...)
    local co = coroutine.running()
    local attack = co and _NewAttack(enemy, nil, aiData)
    if not attack then return baseFunc(enemy, currentRun, aiData, ...) end

    attack.step = "ram"
    _attacks[co] = attack
    local result = baseFunc(enemy, currentRun, aiData, ...)
    attack.over = true
    if _attacks[co] == attack then _attacks[co] = nil end
    return result
end)

ModUtil.WrapBaseFunction("AttackerFireWeapon", function(baseFunc, enemy, weaponAIData, ...)
    local co = coroutine.running()
    local attack = co and _attacks[co]
    if attack and attack.enemy == enemy then
        attack.step = "fire"
        attack.shot = 1
        attack.shots = weaponAIData.FireTicks or 1
        _countingTicks = nil
        if weaponAIData.AIFireTicksMin ~= nil and weaponAIData.AIFireTicksMax ~= nil then
            _countingTicks = attack
        end
        if attack.hitDelay > LEAD then
            _Safe(_Schedule, attack, (weaponAIData.PreFireDuration or 0) + attack.hitDelay - LEAD, true)
        end
    end
    return baseFunc(enemy, weaponAIData, ...)
end)

ModUtil.WrapBaseFunction("DumbFireAttack", function(baseFunc, enemy, currentRun, weaponData, ...)
    local co = coroutine.running()
    local attack = co and weaponData and REPEATING[weaponData.Name]
        and _NewAttack(enemy, nil, weaponData.AIData or weaponData)
    if not attack then return baseFunc(enemy, currentRun, weaponData, ...) end

    attack.step = "fire"
    attack.shot = 1
    attack.shots = attack.data.FireTicks or 1
    _attacks[co] = attack
    baseFunc(enemy, currentRun, weaponData, ...)
    attack.over = true
    if _attacks[co] == attack then _attacks[co] = nil end
end)

-- The number of shots is picked at random as AttackerFireWeapon starts
ModUtil.WrapBaseFunction("RandomInt", function(baseFunc, low, high, ...)
    local result = baseFunc(low, high, ...)
    if _countingTicks then
        local data = _countingTicks.data
        if low == data.AIFireTicksMin and high == data.AIFireTicksMax then
            _countingTicks.shots = result
            _countingTicks = nil
        end
    end
    return result
end)

ModUtil.WrapBaseFunction("CalcEnemyWait", function(baseFunc, enemy, duration, args)
    local result = baseFunc(enemy, duration, args)
    local co = coroutine.running()
    local attack = co and _attacks[co]
    if not attack or attack.enemy ~= enemy then return result end

    _Safe(function()
        local data = attack.data
        local step = attack.step
        local beforeShot = baseFunc(enemy, data.PreFireDuration, { MinWaitTime = data.PreFireMinWaitTime })

        if step == "ram" then
            if duration ~= nil and duration == data.PreAttackDuration then
                attack.step = "done"
                _Schedule(attack, math.max(0, result - LEAD))
            end
        elseif step == "start" and args then
            attack.step = "end"
            if attack.hitDelay > LEAD then return end
            local pre = data.PreAttackDuration or data.PreAttackDurationMin or 0.5
            local last = baseFunc(enemy, data.PreAttackEndDuration or math.min(0.5, pre),
                { MinWaitTime = data.PreAttackEndMinWaitTime }) + beforeShot + attack.hitDelay
            -- The second half is too short to fit the warning in, so start it now
            if last < LEAD then
                attack.warned = true
                if result + last >= LEAD_MIN then
                    _Schedule(attack, math.max(0, result + last - LEAD))
                end
            end
        elseif step == "end" and args then
            attack.step = "aimed"
            if attack.warned or attack.hitDelay > LEAD then return end
            local untilHit = result + beforeShot + attack.hitDelay
            if untilHit >= LEAD_MIN then _Schedule(attack, math.max(0, untilHit - LEAD)) end
        elseif step == "fire" and not args and attack.shot < attack.shots then
            local cooldown = data.FireCooldown or data.AIFireTicksCooldown
            if data.FireCooldownMin ~= nil and data.FireCooldownMax ~= nil then
                if data.AttackSlots then return end
                cooldown = duration
            end
            if duration == nil or duration ~= cooldown then return end
            attack.shot = attack.shot + 1
            local untilShot = result + beforeShot
            if untilShot >= REPEAT_MIN then
                _Schedule(attack, untilShot + attack.hitDelay - LEAD, attack.hitDelay > LEAD)
            end
        end
    end)
    return result
end)
