#include "lua_wrappers.h"
#include "speech.h"
#include "logger.h"
#include "xinput_proxy.h"
#include "debug.h"
#include "audio_feedback.h"
#include "engine_menu.h"
#include <string>
#include <Windows.h>

// ============================================================
// Lua Bridge functions (registered as Lua globals)
// ============================================================

// LogEvent: write to log file without speaking (for verbose mod diagnostics)
static int Bridge_LogEvent(lua_State* L)
{
    const char* text = lua.tolstring(L, 1, nullptr);
    if (text) {
        Log::Info("[EVENT] %s", text);
    }
    return 0;
}

static int Bridge_PrismSpeak(lua_State* L)
{
    const char* text = lua.tolstring(L, 1, nullptr);
    if (text) {
        Log::Info("[SPEECH] %s", text);
        int wideLen = MultiByteToWideChar(CP_UTF8, 0, text, -1, nullptr, 0);
        if (wideLen > 0) {
            std::wstring wide(wideLen - 1, L'\0');
            MultiByteToWideChar(CP_UTF8, 0, text, -1, wide.data(), wideLen);
            Speech::Output(wide.c_str(), true);
        }
    }
    return 0;
}

// PrismSpeakQueue: same as PrismSpeak but queues instead of interrupting.
// Use for notifications (resource pickups, boon acquisition) that shouldn't
// cut off other speech. Menu navigation still uses PrismSpeak (interrupt).
static int Bridge_PrismSpeakQueue(lua_State* L)
{
    const char* text = lua.tolstring(L, 1, nullptr);
    if (text) {
        Log::Info("[SPEECH-Q] %s", text);
        int wideLen = MultiByteToWideChar(CP_UTF8, 0, text, -1, nullptr, 0);
        if (wideLen > 0) {
            std::wstring wide(wideLen - 1, L'\0');
            MultiByteToWideChar(CP_UTF8, 0, text, -1, wide.data(), wideLen);
            Speech::Output(wide.c_str(), false);
        }
    }
    return 0;
}

static int Bridge_PrismSilence(lua_State* L)
{
    (void)L;
    Log::Info("[SILENCE]");
    Speech::Silence();
    return 0;
}

static int Bridge_AccessibilityEnabled(lua_State* L)
{
    lua.pushboolean(L, Speech::IsAvailable() ? 1 : 0);
    return 1;
}

// IsTraitNavInput: returns true if the most recent directional input was from
// the left stick (controller) or arrow keys (keyboard). Returns false for D-pad
// or WASD, which are reserved for opening mod menus on the TraitTrayScreen.
static int Bridge_IsTraitNavInput(lua_State* L)
{
    // Actively poll controller — the engine may use XINPUT9_1_0.dll instead of
    // our xinput1_4.dll proxy, so the exported XInputGetState may never be called.
    XInputProxy::UpdateInputTracking();

    bool wasStick = XInputProxy::WasLastInputStick();
    bool wasDpad  = XInputProxy::WasLastInputDpad();
    bool arrowKey = Debug::IsArrowKeyDown();
    bool wasdKey  = Debug::IsWasdKeyDown();

    bool stickOrArrow = wasStick || arrowKey;
    bool dpadOrWasd   = wasDpad  || wasdKey;
    bool result = stickOrArrow && !dpadOrWasd;

    // Diagnostic logging (throttled to avoid flooding)
    static ULONGLONG s_lastDiagLog = 0;
    ULONGLONG now = GetTickCount64();
    if (now - s_lastDiagLog >= 500) {  // Log at most every 500ms
        WORD buttons = XInputProxy::GetButtons();
        Log::Debug("[TRAIT-NAV] stick=%d dpad=%d arrow=%d wasd=%d buttons=0x%04X result=%d",
            wasStick ? 1 : 0, wasDpad ? 1 : 0, arrowKey ? 1 : 0, wasdKey ? 1 : 0,
            buttons, result ? 1 : 0);
        s_lastDiagLog = now;
    }

    lua.pushboolean(L, result ? 1 : 0);
    return 1;
}

// ControlKeyName("A2"): the key the game draws for {A2}, or nil. See engine_menu.h.
static int Bridge_ControlKeyName(lua_State* L)
{
    const char* symbol = lua.tolstring(L, 1, nullptr);
    std::string name = EngineMenu::ControlKeyName(symbol);
    if (name.empty()) return 0;
    lua.pushstring(L, name.c_str());
    return 1;
}

// DamageBeep: play a synthesized tone at given frequency and duration
static int Bridge_DamageBeep(lua_State* L)
{
    int freq = static_cast<int>(lua.tonumberx(L, 1, nullptr));
    int dur = static_cast<int>(lua.tonumberx(L, 2, nullptr));
    if (freq > 0 && dur > 0) {
        AudioFeedback::PlayTone(freq, dur);
    }
    return 0;
}

// DamageBeepArmor: play a noise-mixed tone for armor damage feedback
static int Bridge_DamageBeepArmor(lua_State* L)
{
    int freq = static_cast<int>(lua.tonumberx(L, 1, nullptr));
    int dur = static_cast<int>(lua.tonumberx(L, 2, nullptr));
    if (freq > 0 && dur > 0) {
        AudioFeedback::PlayNoiseTone(freq, dur);
    }
    return 0;
}

// AttackWarningTone(pan, volume, isBoss): the tone before an enemy attack. isBoss: 1 or 0.
static int Bridge_AttackWarningTone(lua_State* L)
{
    AudioFeedback::PlayAttackWarning(lua.tonumberx(L, 1, nullptr), lua.tonumberx(L, 2, nullptr),
                                     lua.tonumberx(L, 3, nullptr) != 0);
    return 0;
}

// CastTone(pan, height, volume): the ping that leads to cast ammo on the ground.
static int Bridge_CastTone(lua_State* L)
{
    AudioFeedback::PlayCastTone(lua.tonumberx(L, 1, nullptr), lua.tonumberx(L, 2, nullptr),
                                lua.tonumberx(L, 3, nullptr));
    return 0;
}

// ============================================================
// Public API
// ============================================================

namespace LuaWrappers {

void RegisterBridge(lua_State* L)
{
    Log::Debug("RegisterBridge: pushcclosure=%p setglobal=%p L=%p top=%d",
               (void*)lua.pushcclosure, (void*)lua.setglobal, L, lua.gettop(L));

    Log::Debug("RegisterBridge: step 1 - pushcclosure(PrismSpeak)");
    lua.pushcclosure(L, Bridge_PrismSpeak, 0);
    Log::Debug("RegisterBridge: step 2 - setglobal(PrismSpeak)");
    lua.setglobal(L, "PrismSpeak");

    Log::Debug("RegisterBridge: step 2b - pushcclosure(PrismSpeakQueue)");
    lua.pushcclosure(L, Bridge_PrismSpeakQueue, 0);
    Log::Debug("RegisterBridge: step 2c - setglobal(PrismSpeakQueue)");
    lua.setglobal(L, "PrismSpeakQueue");

    Log::Debug("RegisterBridge: step 3 - pushcclosure(PrismSilence)");
    lua.pushcclosure(L, Bridge_PrismSilence, 0);
    Log::Debug("RegisterBridge: step 4 - setglobal(PrismSilence)");
    lua.setglobal(L, "PrismSilence");

    Log::Debug("RegisterBridge: step 5 - pushcclosure(AccessibilityEnabled)");
    lua.pushcclosure(L, Bridge_AccessibilityEnabled, 0);
    Log::Debug("RegisterBridge: step 6 - setglobal(AccessibilityEnabled)");
    lua.setglobal(L, "AccessibilityEnabled");

    Log::Debug("RegisterBridge: step 7 - pushcclosure(LogEvent)");
    lua.pushcclosure(L, Bridge_LogEvent, 0);
    Log::Debug("RegisterBridge: step 8 - setglobal(LogEvent)");
    lua.setglobal(L, "LogEvent");

    Log::Debug("RegisterBridge: step 9 - pushcclosure(IsTraitNavInput)");
    lua.pushcclosure(L, Bridge_IsTraitNavInput, 0);
    Log::Debug("RegisterBridge: step 10 - setglobal(IsTraitNavInput)");
    lua.setglobal(L, "IsTraitNavInput");

    lua.pushcclosure(L, Bridge_ControlKeyName, 0);
    lua.setglobal(L, "ControlKeyName");

    Log::Debug("RegisterBridge: step 11 - pushcclosure(DamageBeep)");
    lua.pushcclosure(L, Bridge_DamageBeep, 0);
    lua.setglobal(L, "DamageBeep");

    Log::Debug("RegisterBridge: step 12 - pushcclosure(DamageBeepArmor)");
    lua.pushcclosure(L, Bridge_DamageBeepArmor, 0);
    lua.setglobal(L, "DamageBeepArmor");

    lua.pushcclosure(L, Bridge_AttackWarningTone, 0);
    lua.setglobal(L, "AttackWarningTone");

    lua.pushcclosure(L, Bridge_CastTone, 0);
    lua.setglobal(L, "CastTone");

    Log::Info("Lua bridge registered (PrismSpeak, PrismSpeakQueue, PrismSilence, AccessibilityEnabled, LogEvent, IsTraitNavInput, DamageBeep, DamageBeepArmor, AttackWarningTone, CastTone)");
}

void ResetRefs()
{
    // No refs to reset - bridge functions are just globals, not registry refs.
    Log::Debug("ResetRefs called (no-op in simplified bridge)");
}

}
