#include "debug.h"
#include "embedded_languages.h"
#include "subtitle_files.h"
#include "game_text.h"
#include "logger.h"
#include "lua_bindings.h"
#include "path_resolver.h"
#include "tolk_loader.h"
#include "xinput_proxy.h"
#include <shlobj.h>
#include <fstream>
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "ole32.lib")
#include <vector>
#include <string>

#ifdef ENABLE_DEBUG_KEYS

// DEBUG: F1-F12 spawn god boons, hammer, pom, and well during a run.
//        Number keys 1-6 open debug screens, spawn encounters, and set test state.
// Sets Lua global flags; the DebugKeys Lua mod polls them on game thread for safe execution.
//
// GATING: Debug keys turn on simply when a file named chaos.dat sits next to the
//         DLL (created by build-debug.ps1). There is no hash or size check — the
//         real gate is the ENABLE_DEBUG_KEYS compile flag, which public release
//         builds omit, so none of this debug-key code ships in a normal build.

// Tri-state: 0 = not checked yet, 1 = chaos.dat present, -1 = absent
static int s_chaosValidated = 0;

static bool ValidateChaosFile()
{
    std::wstring path = PathResolver::GetInjectedDllDir() + L"\\chaos.dat";
    DWORD attrs = GetFileAttributesW(path.c_str());
    bool present = (attrs != INVALID_FILE_ATTRIBUTES) && !(attrs & FILE_ATTRIBUTE_DIRECTORY);
    if (present) {
        Log::Info("DEBUG: chaos.dat present — debug keys enabled");
    }
    return present;
}

struct DebugKeyEntry {
    int vk;
    const char* luaFlag;
    const char* label;
};

static const DebugKeyEntry s_debugKeys[] = {
    { VK_F1,  "_DebugSpawnZeus",      "Zeus"      },
    { VK_F2,  "_DebugSpawnPoseidon",  "Poseidon"  },
    { VK_F3,  "_DebugSpawnAthena",    "Athena"    },
    { VK_F4,  "_DebugSpawnAres",      "Ares"      },
    { VK_F5,  "_DebugSpawnAphrodite", "Aphrodite" },
    { VK_F6,  "_DebugSpawnArtemis",   "Artemis"   },
    { VK_F7,  "_DebugSpawnDionysus",  "Dionysus"  },
    { VK_F8,  "_DebugSpawnHermes",    "Hermes"    },
    { VK_F9,  "_DebugSpawnDemeter",   "Demeter"   },
    { VK_F10, "_DebugSpawnHammer",    "Hammer"    },
    { VK_F11, "_DebugSpawnPom",       "Pom"       },
    { VK_F12, "_DebugSpawnStore",     "Well"      },
    { 0x31,   "_DebugSpawnChaos",     "Chaos"     },  // Number key 1
    { 0x32,   "_DebugSpawnNPC",       "NPC"       },  // Number key 2
    { 0x33,   "_DebugOpenWeaponUpgrade", "WeaponUpgrade" },  // Number key 3
    { 0x34,   "_DebugOpenSellTrait",  "SellTrait" },  // Number key 4
    { 0x35,   "_DebugOpenRunClear",   "RunClear"  },  // Number key 5
    { 0x36,   "_DebugMaxGun",         "MaxGun"    },  // Number key 6
    { 0x37,   "_DebugFlashback",      "Flashback" },  // Number key 7
    { 0x38,   "_DebugFlashback2",     "Flashback2"},  // Number key 8
    { 0x39,   "_DebugSpawnFish",     "Fish"      },  // Number key 9
    { 0x30,   "_DebugSpawnFountain", "Fountain"  },  // Number key 0
    { VK_OEM_6, "_DebugGrantCompanions", "Companions" },  // ] key: grant + level all companions (test keepsake level text)
    { VK_OEM_4, "_DebugGrantKeepsakes", "Keepsakes" },    // [ key: grant + level all keepsakes (test keepsake level text)
};
static const int s_debugKeyCount = sizeof(s_debugKeys) / sizeof(s_debugKeys[0]);
static bool s_wasDown[32] = {};

#endif // ENABLE_DEBUG_KEYS

namespace Debug {

#ifdef ENABLE_DEBUG_KEYS

bool ValidateGateFile()
{
    if (s_chaosValidated == 0) {
        s_chaosValidated = ValidateChaosFile() ? 1 : -1;
    }
    return s_chaosValidated == 1;
}

bool AreDebugKeysEnabled()
{
    return s_chaosValidated == 1;
}

void CheckDebugKeys(lua_State* L)
{
    // One-time validation of chaos.dat gate file (usually already done by ValidateGateFile at startup)
    if (s_chaosValidated == 0) {
        s_chaosValidated = ValidateChaosFile() ? 1 : -1;
    }
    if (s_chaosValidated != 1) return;

    int savedTop = lua.gettop(L);

    for (int i = 0; i < s_debugKeyCount; i++) {
        bool down = (GetAsyncKeyState(s_debugKeys[i].vk) & 0x8000) != 0;
        if (down && !s_wasDown[i]) {
            __try {
                lua.pushboolean(L, 1);
                lua.setglobal(L, s_debugKeys[i].luaFlag);
                Log::Info("DEBUG: F%d — set %s flag (%s)", i + 1, s_debugKeys[i].luaFlag, s_debugKeys[i].label);
            } __except(EXCEPTION_EXECUTE_HANDLER) {
                Log::Warn("DEBUG: F%d flag set crashed: 0x%08X", i + 1, GetExceptionCode());
                lua.settop(L, savedTop);
            }
        }
        s_wasDown[i] = down;
    }
}

#endif // ENABLE_DEBUG_KEYS

// ==================== Localized UI string helper ====================
// Reads a key from the UIStrings Lua global table and returns it as a wide string
// for Tolk speech. Falls back to the provided default if the key is missing.
// Uses a static buffer (not thread-safe, but all callers are on the game thread).
static wchar_t s_uiStringBuf[512];

static const wchar_t* GetUIString(lua_State* L, const char* key, const wchar_t* fallback)
{
    lua.getglobal(L, "UIStrings");
    if (lua.type(L, -1) != LUA_TTABLE) {
        lua_pop(L, 1);
        return fallback;
    }
    lua.getfield(L, -1, key);
    if (lua.type(L, -1) != LUA_TSTRING) {
        lua_pop(L, 2);
        return fallback;
    }
    const char* utf8 = lua.tolstring(L, -1, nullptr);
    lua_pop(L, 2);
    if (!utf8 || utf8[0] == '\0') return fallback;

    int len = MultiByteToWideChar(CP_UTF8, 0, utf8, -1, s_uiStringBuf, 512);
    if (len <= 0) return fallback;
    return s_uiStringBuf;
}

// Damage feedback toggle: Shift+\ (pipe |) on keyboard, L3 on controller.
// Cycles mode: 0=Off -> 1=Progress Bar -> 2=Hitmarker -> 0=Off.
// State persisted to damage_feedback_mode.flag file next to the DLL.
static bool s_damageFeedbackKeyWasDown = false;
static bool s_damageFeedbackL3WasDown = false;

static std::wstring GetDamageFeedbackFlagPath()
{
    return PathResolver::GetInjectedDllDir() + L"\\damage_feedback_mode.flag";
}

static int ReadDamageFeedbackMode()
{
    std::wstring path = GetDamageFeedbackFlagPath();
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return 0;

    char buf[4] = {};
    DWORD bytesRead = 0;
    ReadFile(h, buf, 3, &bytesRead, nullptr);
    CloseHandle(h);

    if (bytesRead > 0) {
        int mode = buf[0] - '0';
        if (mode >= 0 && mode <= 3) return mode;
    }
    return 0;
}

static void SaveDamageFeedbackMode(int mode)
{
    std::wstring path = GetDamageFeedbackFlagPath();
    HANDLE h = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr,
                           CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return;

    char buf[2] = { static_cast<char>('0' + mode), '\0' };
    DWORD written = 0;
    WriteFile(h, buf, 1, &written, nullptr);
    CloseHandle(h);
}

static void CycleDamageFeedbackMode(lua_State* L)
{
    int savedTop = lua.gettop(L);
    __try {
        // Read current mode from Lua global
        lua.getglobal(L, "_DamageFeedbackMode");
        int currentType = lua.type(L, -1);
        int currentMode = 0;
        if (currentType == LUA_TNUMBER) {
            currentMode = static_cast<int>(lua.tonumberx(L, -1, nullptr));
        }
        lua_pop(L, 1);

        // Cycle: 0 -> 1 -> 2 -> 3 -> 0
        int newMode = (currentMode + 1) % 4;

        // Set Lua global
        lua.pushnumber(L, static_cast<double>(newMode));
        lua.setglobal(L, "_DamageFeedbackMode");

        // Persist to disk
        SaveDamageFeedbackMode(newMode);

        // Speak confirmation via Tolk (localized from UIStrings)
        const wchar_t* msg = nullptr;
        switch (newMode) {
            case 0: msg = GetUIString(L, "DamageFeedbackOff", L"Damage feedback off"); break;
            case 1: msg = GetUIString(L, "DamageFeedbackAudible", L"Damage feedback audible healthbars"); break;
            case 2: msg = GetUIString(L, "DamageFeedbackDealt", L"Damage feedback damage dealt"); break;
            case 3: msg = GetUIString(L, "DamageFeedbackCombined", L"Damage feedback combined"); break;
        }
        if (msg) TolkLoader::Output(msg, true);
        Log::Info("[DAMAGE-FB] Toggle: mode %d", newMode);
    } __except(EXCEPTION_EXECUTE_HANDLER) {
        Log::Warn("[DAMAGE-FB] Toggle crashed: 0x%08X", GetExceptionCode());
        lua.settop(L, savedTop);
    }
}

void CheckDamageFeedbackToggle(lua_State* L)
{
    // Keyboard: Shift + backslash (VK_OEM_5)
    bool shiftDown = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
    bool bsDown = (GetAsyncKeyState(VK_OEM_5) & 0x8000) != 0;
    bool keyDown = shiftDown && bsDown;

    if (keyDown && !s_damageFeedbackKeyWasDown) {
        CycleDamageFeedbackMode(L);
    }
    s_damageFeedbackKeyWasDown = keyDown;

    // Controller: L3 (left stick click) = XINPUT_GAMEPAD_LEFT_THUMB = 0x0040
    bool l3Down = (XInputProxy::GetButtons() & 0x0040) != 0;
    if (l3Down && !s_damageFeedbackL3WasDown) {
        CycleDamageFeedbackMode(L);
    }
    s_damageFeedbackL3WasDown = l3Down;
}

void LoadDamageFeedbackState(lua_State* L)
{
    int mode = ReadDamageFeedbackMode();
    int savedTop = lua.gettop(L);
    __try {
        lua.pushnumber(L, static_cast<double>(mode));
        lua.setglobal(L, "_DamageFeedbackMode");
        if (mode != 0) {
            Log::Info("[DAMAGE-FB] Restored saved state: mode %d", mode);
        }
    } __except(EXCEPTION_EXECUTE_HANDLER) {
        Log::Warn("[DAMAGE-FB] LoadDamageFeedbackState crashed: 0x%08X", GetExceptionCode());
        lua.settop(L, savedTop);
    }
}

// Tones that can be turned off or on. On unless turned off. Each state is kept in a
// one-character file next to the DLL and in a Lua global.
struct ToneSetting {
    const wchar_t* file;
    const char* global;
    bool on;
};

static ToneSetting s_attackWarnings = { L"\\attack_warnings.flag", "_AttackWarnings", true };
static ToneSetting s_castTones = { L"\\cast_tones.flag", "_CastTones", true };

static bool ReadToneSetting(const ToneSetting& setting)
{
    HANDLE h = CreateFileW((PathResolver::GetInjectedDllDir() + setting.file).c_str(), GENERIC_READ,
                           FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return true;
    char value = '1';
    DWORD bytesRead = 0;
    ReadFile(h, &value, 1, &bytesRead, nullptr);
    CloseHandle(h);
    return value != '0';
}

static void SaveToneSetting(const ToneSetting& setting)
{
    HANDLE h = CreateFileW((PathResolver::GetInjectedDllDir() + setting.file).c_str(), GENERIC_WRITE,
                           0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return;
    char value = setting.on ? '1' : '0';
    DWORD written = 0;
    WriteFile(h, &value, 1, &written, nullptr);
    CloseHandle(h);
}

static void SetToneGlobal(lua_State* L, const ToneSetting& setting)
{
    int savedTop = lua.gettop(L);
    __try {
        lua.pushboolean(L, setting.on ? 1 : 0);
        lua.setglobal(L, setting.global);
    } __except(EXCEPTION_EXECUTE_HANDLER) {
        Log::Warn("[TONES] Setting %s crashed: 0x%08X", setting.global, GetExceptionCode());
        lua.settop(L, savedTop);
    }
}

static void ToggleTone(lua_State* L, ToneSetting& setting)
{
    setting.on = !setting.on;
    SetToneGlobal(L, setting);
    SaveToneSetting(setting);
    Log::Info("[TONES] %s: %s", setting.global, setting.on ? "on" : "off");
}

// Backslash: attack warnings (R3 on controller). Ctrl+backslash: cast tones.
void CheckToneToggles(lua_State* L)
{
    static bool keyWasDown = false;
    static bool r3WasDown = false;

    // With Shift held, backslash is the damage feedback key
    bool keyDown = (GetAsyncKeyState(VK_OEM_5) & 0x8000) != 0;
    bool pressed = keyDown && !keyWasDown && !(GetAsyncKeyState(VK_SHIFT) & 0x8000);
    keyWasDown = keyDown;
    bool ctrl = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;

    bool r3Down = (XInputProxy::GetButtons() & 0x0080) != 0; // XINPUT_GAMEPAD_RIGHT_THUMB
    bool r3Pressed = r3Down && !r3WasDown;
    r3WasDown = r3Down;

    const wchar_t* msg = nullptr;
    if (pressed && ctrl) {
        ToggleTone(L, s_castTones);
        msg = s_castTones.on
            ? GetUIString(L, "CastTonesOn", L"Cast tones on")
            : GetUIString(L, "CastTonesOff", L"Cast tones off");
    } else if (pressed || r3Pressed) {
        ToggleTone(L, s_attackWarnings);
        msg = s_attackWarnings.on
            ? GetUIString(L, "AttackWarningsOn", L"Attack warning tones on")
            : GetUIString(L, "AttackWarningsOff", L"Attack warning tones off");
    }
    if (msg) TolkLoader::Output(msg, true);
}

void LoadToneSettings(lua_State* L)
{
    for (ToneSetting* setting : { &s_attackWarnings, &s_castTones }) {
        setting->on = ReadToneSetting(*setting);
        SetToneGlobal(L, *setting);
    }
}

// ==================== Language auto-detection ====================
// Auto-detects language from game's Profile.sjson on first load.
// Loads external language .lua files from <dll_dir>/languages/<code>.lua.

struct LangEntry {
    const char* code;
    const wchar_t* displayName;  // Name in that language (for TTS announcement)
};

static const LangEntry s_supportedLanguages[] = {
    { "en",    L"English"                 },
    { "de",    L"Deutsch"                 },
    { "es",    L"Espa\x00f1ol"            },  // Español
    { "fr",    L"Fran\x00e7""ais"         },  // Français
    { "it",    L"Italiano"                },
    { "ja",    L"\x65e5\x672c\x8a9e"      },  // 日本語
    { "ko",    L"\xd55c\xad6d\xc5b4"      },  // 한국어
    { "pl",    L"Polski"                  },
    { "pt-BR", L"Portugu\x00eas"          },  // Português
    { "ru",    L"\x0420\x0443\x0441\x0441\x043a\x0438\x0439" },  // Русский
    { "zh-CN", L"\x7b80\x4f53\x4e2d\x6587" },  // 简体中文
};
static const int s_langCount = sizeof(s_supportedLanguages) / sizeof(s_supportedLanguages[0]);

static int s_currentLangIndex = 0;  // Default to English

static std::wstring GetLanguageFlagPath()
{
    return PathResolver::GetInjectedDllDir() + L"\\language.flag";
}

static std::string ReadLanguageFlag()
{
    std::wstring path = GetLanguageFlagPath();
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return "";

    char buf[16] = {};
    DWORD bytesRead = 0;
    ReadFile(h, buf, 15, &bytesRead, nullptr);
    CloseHandle(h);

    if (bytesRead > 0) {
        // Trim trailing whitespace/newlines
        std::string code(buf, bytesRead);
        while (!code.empty() && (code.back() == '\n' || code.back() == '\r' || code.back() == ' '))
            code.pop_back();
        return code;
    }
    return "";
}

static int FindLangIndex(const char* code)
{
    for (int i = 0; i < s_langCount; i++) {
        if (_stricmp(s_supportedLanguages[i].code, code) == 0) return i;
    }
    return 0;  // Default to English
}

// Try to detect game language from Profile.sjson in the user's save folder.
// Returns language code (e.g. "fr") or empty string if detection fails.
static std::string DetectGameLanguage()
{
    // Ask Windows for the folder, as the game does: Documents may have been moved, e.g. to OneDrive
    PWSTR documents = nullptr;
    const HRESULT found = SHGetKnownFolderPath(FOLDERID_Documents, 0, nullptr, &documents);
    const std::wstring saveDir = SUCCEEDED(found) ? std::wstring(documents) + L"\\Saved Games\\Hades\\" : L"";
    CoTaskMemFree(documents);
    if (saveDir.empty()) return "";

    // Read activeProfile to determine which profile number
    std::wstring activeProfilePath = saveDir + L"activeProfile";
    std::ifstream apf(activeProfilePath);
    if (!apf.is_open()) return "";

    std::string apLine;
    std::getline(apf, apLine);
    apf.close();

    // Parse profile name (e.g. "SGB1   Profile1" -> "Profile1")
    std::string profileName;
    auto spacePos = apLine.find("Profile");
    if (spacePos != std::string::npos) {
        profileName = apLine.substr(spacePos);
        // Trim trailing whitespace
        while (!profileName.empty() && (profileName.back() == ' ' || profileName.back() == '\r' || profileName.back() == '\n'))
            profileName.pop_back();
    }
    if (profileName.empty()) profileName = "Profile1";

    // Read ProfileX.sjson
    std::wstring profilePath = saveDir;
    for (char c : profileName) profilePath += static_cast<wchar_t>(c);
    profilePath += L".sjson";

    std::ifstream pf(profilePath);
    if (!pf.is_open()) return "";

    // Simple line-by-line parsing for Language = "XX"
    std::string line;
    while (std::getline(pf, line)) {
        // Look for: Language = "XX" (but NOT UiLanguage)
        auto eqPos = line.find('=');
        if (eqPos == std::string::npos) continue;

        std::string key = line.substr(0, eqPos);
        // Trim whitespace from key
        while (!key.empty() && key.back() == ' ') key.pop_back();
        while (!key.empty() && key.front() == ' ') key.erase(key.begin());

        if (key != "Language") continue;

        // Extract value between quotes
        auto q1 = line.find('"', eqPos);
        auto q2 = line.find('"', q1 + 1);
        if (q1 != std::string::npos && q2 != std::string::npos && q2 > q1 + 1) {
            std::string lang = line.substr(q1 + 1, q2 - q1 - 1);
            // Verify it's a known language
            if (FindLangIndex(lang.c_str()) >= 0) {
                return lang;
            }
        }
    }

    return "";
}

// Inner SEH-protected function for loading a language chunk (no C++ objects — avoids C2712)
static bool TryLoadLanguageChunk(lua_State* L, const char* buf, size_t size, const char* chunkName, const char* langCode)
{
    int savedTop = lua.gettop(L);
    __try {
        // Restore English baseline first
        lua.getglobal(L, "_RestoreEnglish");
        int fnType = lua.type(L, -1);
        if (fnType == LUA_TFUNCTION || fnType == LUA_TTABLE) {
            lua.pcallk(L, 0, 0, 0, 0, nullptr);
        } else {
            lua_pop(L, 1);
        }

        // Load the language chunk
        int loadResult = lua.loadbufferx(L, buf, size, chunkName, nullptr);
        if (loadResult != 0) {
            const char* err = lua.tolstring(L, -1, nullptr);
            Log::Warn("[LANGUAGE] Failed to load %s.lua: %s", langCode, err ? err : "unknown error");
            lua_pop(L, 1);
            return false;
        }

        // Execute it
        int callResult = lua.pcallk(L, 0, 0, 0, 0, nullptr);
        if (callResult != 0) {
            const char* err = lua.tolstring(L, -1, nullptr);
            Log::Warn("[LANGUAGE] Failed to execute %s.lua: %s", langCode, err ? err : "unknown error");
            lua_pop(L, 1);
            return false;
        }

        Log::Info("[LANGUAGE] Loaded translation: %s", langCode);
        return true;
    } __except(EXCEPTION_EXECUTE_HANDLER) {
        Log::Warn("[LANGUAGE] LoadLanguageFile crashed: 0x%08X", GetExceptionCode());
        lua.settop(L, savedTop);
        return false;
    }
}

bool LoadLanguageFile(lua_State* L, const char* langCode)
{
    if (!langCode || strcmp(langCode, "en") == 0) return true;  // the mods' own strings are English

    std::string source;
    if (!EmbeddedLanguages::Get(langCode, source)) {
        Log::Warn("[LANGUAGE] No translation built in for %s", langCode);
        return false;
    }

    // Build chunk name (C++ string, outside __try)
    char chunkName[64];
    snprintf(chunkName, sizeof(chunkName), "@lang/%s.lua", langCode);

    // Call SEH-protected inner function (no C++ objects)
    return TryLoadLanguageChunk(L, source.data(), source.size(), chunkName, langCode);
}

void BackupEnglishTables(lua_State* L)
{
    int savedTop = lua.gettop(L);
    __try {
        lua.getglobal(L, "_BackupEnglishTables");
        int fnType = lua.type(L, -1);
        if (fnType == LUA_TFUNCTION || fnType == LUA_TTABLE) {
            lua.pcallk(L, 0, 0, 0, 0, nullptr);
            Log::Info("[LANGUAGE] English tables backed up");
        } else {
            lua_pop(L, 1);
            Log::Warn("[LANGUAGE] _BackupEnglishTables function not found");
        }
    } __except(EXCEPTION_EXECUTE_HANDLER) {
        Log::Warn("[LANGUAGE] BackupEnglishTables crashed: 0x%08X", GetExceptionCode());
        lua.settop(L, savedTop);
    }
}

// Inner SEH-protected function for loading language state (no C++ objects — avoids C2712)
static void TryLoadLanguageStateInner(lua_State* L, const char* code)
{
    int savedTop = lua.gettop(L);
    __try {
        // Set Lua global
        lua.pushstring(L, code);
        lua.setglobal(L, "_CurrentLanguage");

        // Backup English tables BEFORE loading any language overlay
        BackupEnglishTables(L);

        // Load language file if not English
        if (strcmp(code, "en") != 0) {
            if (LoadLanguageFile(L, code)) {
                Log::Info("[LANGUAGE] Restored saved language: %s", code);
            } else {
                // Fall back to English
                s_currentLangIndex = 0;
                lua.pushstring(L, "en");
                lua.setglobal(L, "_CurrentLanguage");
                Log::Info("[LANGUAGE] No translation, defaulting to English");
            }
        }
    } __except(EXCEPTION_EXECUTE_HANDLER) {
        Log::Warn("[LANGUAGE] LoadLanguageState crashed: 0x%08X", GetExceptionCode());
        lua.settop(L, savedTop);
    }
}

void LoadLanguageState(lua_State* L)
{
    // Determine language code (C++ objects outside __try — avoids C2712)
    std::string savedLang = ReadLanguageFlag();

    // If no flag file, try auto-detection from game profile
    if (savedLang.empty()) {
        savedLang = DetectGameLanguage();
        if (!savedLang.empty() && savedLang != "en") {
            Log::Info("[LANGUAGE] Auto-detected game language: %s", savedLang.c_str());
        }
    }

    // Default to English if nothing found
    if (savedLang.empty()) savedLang = "en";

    s_currentLangIndex = FindLangIndex(savedLang.c_str());
    const char* code = s_supportedLanguages[s_currentLangIndex].code;

    // Call SEH-protected inner function (no C++ objects)
    TryLoadLanguageStateInner(L, code);
}

const char* GetCurrentLanguage()
{
    return s_supportedLanguages[s_currentLangIndex].code;
}

// Inner SEH-protected loader for game text and subtitles (no C++ objects — avoids C2712)
static bool TryLoadTextChunk(lua_State* L, const std::string& chunk, const char* chunkName, const char* langCode)
{
    int savedTop = lua.gettop(L);
    __try {
        int loadResult = lua.loadbufferx(L, chunk.data(), chunk.size(), chunkName, nullptr);
        if (loadResult != 0) {
            const char* err = lua.tolstring(L, -1, nullptr);
            Log::Warn("[TEXT] Failed to load %s: %s", chunkName, err ? err : "unknown");
            lua_pop(L, 1);
            return false;
        }

        int callResult = lua.pcallk(L, 0, 0, 0, 0, nullptr);
        if (callResult != 0) {
            const char* err = lua.tolstring(L, -1, nullptr);
            Log::Warn("[TEXT] Failed to execute %s: %s", chunkName, err ? err : "unknown");
            lua_pop(L, 1);
            return false;
        }

        Log::Info("[TEXT] Loaded %s for language: %s (%zu bytes)", chunkName, langCode, chunk.size());
        return true;
    } __except(EXCEPTION_EXECUTE_HANDLER) {
        Log::Warn("[TEXT] Loading %s crashed: 0x%08X", chunkName, GetExceptionCode());
        lua.settop(L, savedTop);
        return false;
    }
}

void LoadSubtitleData(lua_State* L)
{
    const char* code = s_supportedLanguages[s_currentLangIndex].code;

    // Kept between calls: the game resets Lua often, and the files never change.
    static std::string s_lua, s_loadedCode;
    if (s_lua.empty() || s_loadedCode != code) {
        const std::wstring root = PathResolver::GetGameRootDir() + L"\\Content\\Subtitles\\";
        int count = 0;
        s_loadedCode = code;
        s_lua = SubtitleFiles::BuildLua(root + std::wstring(code, code + strlen(code)), &count);
        if (s_lua.empty()) s_lua = SubtitleFiles::BuildLua(root + L"en", &count);
        if (s_lua.empty()) {
            Log::Warn("[SUBTITLE] No subtitle files in %ls", root.c_str());
            return;
        }
        Log::Info("[SUBTITLE] Read %d lines from the game's subtitle files", count);
    }
    TryLoadTextChunk(L, s_lua, "@subtitles", code);
}

void LoadGameText(lua_State* L)
{
    const char* code = s_supportedLanguages[s_currentLangIndex].code;
    const std::wstring dir = PathResolver::GetGameRootDir() + L"\\Content\\Game\\Text";
    const int count = GameText::Load(dir, code);
    if (count == 0) {
        Log::Warn("[TEXT] No text files in %ls", dir.c_str());
        return;
    }
    Log::Info("[TEXT] %d entries of game text", count);
    TryLoadTextChunk(L, GameText::Lua(), "@gametext", code);
}

// Keyboard input source detection for TraitTray accessibility.
// Arrow keys = trait navigation (like left stick), WASD = mod menus (like D-pad).
bool IsArrowKeyDown()
{
    return (GetAsyncKeyState(VK_UP) & 0x8000) != 0 ||
           (GetAsyncKeyState(VK_DOWN) & 0x8000) != 0 ||
           (GetAsyncKeyState(VK_LEFT) & 0x8000) != 0 ||
           (GetAsyncKeyState(VK_RIGHT) & 0x8000) != 0;
}

bool IsWasdKeyDown()
{
    return (GetAsyncKeyState(0x57) & 0x8000) != 0 ||  // W
           (GetAsyncKeyState(0x41) & 0x8000) != 0 ||  // A
           (GetAsyncKeyState(0x53) & 0x8000) != 0 ||  // S
           (GetAsyncKeyState(0x44) & 0x8000) != 0;    // D
}

} // namespace Debug
