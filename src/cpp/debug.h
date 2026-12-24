#pragma once
#include <Windows.h>

// Forward declare lua_State to avoid pulling in lua_bindings.h
typedef struct lua_State lua_State;

namespace Debug {

#ifdef ENABLE_DEBUG_KEYS
// Check for the chaos.dat gate file next to the DLL (presence only, no hash).
// Can be called early during startup (before Lua is available).
// Returns true if debug keys are enabled. Result is cached.
bool ValidateGateFile();

// Returns true if debug keys are enabled (chaos.dat validated).
// Must call ValidateGateFile() first during startup.
bool AreDebugKeysEnabled();

// Poll keyboard for debug key presses and set corresponding Lua global flags.
// Must be called on the game thread (from PostPcallCallback) with a valid lua_State.
void CheckDebugKeys(lua_State* L);
#else
inline bool ValidateGateFile() { return false; }
inline bool AreDebugKeysEnabled() { return false; }
inline void CheckDebugKeys(lua_State*) {}
#endif

// Poll Shift+backslash (pipe |) and L3 (left stick click) to cycle
// damage feedback mode: 0=Off, 1=Audible Healthbars, 2=Damage Dealt, 3=Combined.
// NOT gated by chaos.dat — always active after bridge registration.
// Toggles the Lua global _DamageFeedbackMode (default 0).
// State is persisted to damage_feedback_mode.flag file next to the DLL.
void CheckDamageFeedbackToggle(lua_State* L);

// Load saved damage feedback mode from disk and set the Lua global.
// Call after bridge registration + mod loading (and after Lua state resets).
void LoadDamageFeedbackState(lua_State* L);

// Poll the keys that turn tones on or off: backslash or R3 (right stick click) for the
// attack warnings, Ctrl+backslash for the cast tones. Sets the Lua globals _AttackWarnings
// and _CastTones (default true) and saves them to attack_warnings.flag and cast_tones.flag
// next to the DLL.
void CheckToneToggles(lua_State* L);

// Load the saved tone settings and set the Lua globals.
void LoadToneSettings(lua_State* L);

// Load saved language state from disk and set the Lua global.
// Also attempts auto-detection from the game's Profile.sjson if no flag file exists.
// Call after bridge registration + mod loading (and after Lua state resets).
void LoadLanguageState(lua_State* L);

// Load the translation built into the DLL for a language code.
// The chunk is expected to define a local table and call _ApplyLanguageData().
// Returns true if it was loaded and executed successfully.
bool LoadLanguageFile(lua_State* L, const char* langCode);

// Back up the current English tables (called once after all mods load).
// Executes the _BackupEnglishTables() Lua function defined by LocalizationCore.
void BackupEnglishTables(lua_State* L);

// Get the current language code (e.g. "en", "fr", "de").
const char* GetCurrentLanguage();

// Load voice line text from the game's Content/Subtitles/{lang}/*.csv.
// Sets the global SubtitleData table in Lua.
// Call after bridge registration + mod loading (and after Lua state resets).
void LoadSubtitleData(lua_State* L);

// Load the game's own names and descriptions from Content/Game/Text.
// Sets GameTextNames and GameTextDescriptions, which the GameText mod reads.
// Call right after LoadLanguageState.
void LoadGameText(lua_State* L);

// Keyboard input source detection for accessibility TraitTray navigation.
// NOT gated by chaos.dat — always available.
bool IsArrowKeyDown();
bool IsWasdKeyDown();

}
