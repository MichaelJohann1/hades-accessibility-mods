--[[
Mod: AccessiblePact
Author: Accessibility Layer
Version: 5

Provides screen reader accessibility for the Pact of Punishment (ShrineUpgrade) screen.
- Speaks screen name + flavor text + heat + first item as one combined string
- Upgrade navigation is handled by AccessibleMirror's global OnMouseOver handler
  (both screens share CreateMetaUpgradeEntry, so component IDs are registered in the map)
- Suppresses AccessibleMirror's first OnMouseOver via suppressMirrorHoverCount
  to prevent the first item from being spoken twice
--]]

local function _Log(msg) if LogEvent then LogEvent(msg) end end

-- Speak when the Pact of Punishment (ShrineUpgrade) screen opens
ModUtil.WrapBaseFunction("OpenShrineUpgradeMenu", function(baseFunc, args)
    _Log("[SCREEN-OPEN] Pact of Punishment (OpenShrineUpgradeMenu)")
    if AccessibilityEnabled and AccessibilityEnabled() then
        local totalHeat = 0
        local maxHeat = 0

        if GetTotalSpentShrinePoints then
            local ok, val = pcall(GetTotalSpentShrinePoints)
            if ok and val then totalHeat = val end
        end

        if GetMaximumPossibleShrinePoints then
            local ok, val = pcall(GetMaximumPossibleShrinePoints)
            if ok and val then maxHeat = val end
        end

        local openSpeech = GameTextName("ShrineMenu")

        openSpeech = openSpeech .. ". " .. GameTextName("ShrineMenu_Flavor")

        openSpeech = openSpeech .. ". " .. string.format(UIStrings.HeatOfFmt, totalHeat, maxHeat)

        -- Append confirm button text (cursor lands on confirm button when Pact opens)
        openSpeech = openSpeech .. ". " .. GameTextName("ShrineMenu_Confirm")

        -- Suppress the confirm button auto-hover (we already announced it above)
        if suppressConfirmHoverCount ~= nil then
            suppressConfirmHoverCount = 1
        end
        -- Do NOT suppress upgrade item hovers — the cursor lands on the confirm
        -- button, not an upgrade, so suppressMirrorHoverCount would eat the first
        -- navigation scroll instead of the intended auto-hover

        PrismSilence()
        PrismSpeak(openSpeech)
    end
    baseFunc(args)
end)
