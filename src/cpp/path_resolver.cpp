#include "path_resolver.h"
#include "logger.h"
#include <Windows.h>

// Forward declaration from dllmain.cpp
HMODULE GetInjectedModule();

static std::wstring s_exeDir;
static std::wstring s_dllDir;
static std::wstring s_gameRoot;
static std::wstring s_modsDir;

static std::wstring GetDirectoryFromPath(const wchar_t* fullPath)
{
    std::wstring path(fullPath);
    size_t pos = path.find_last_of(L'\\');
    if (pos != std::wstring::npos)
        return path.substr(0, pos);
    return path;
}

static std::wstring GetParentDirectory(const std::wstring& dir)
{
    size_t pos = dir.find_last_of(L'\\');
    if (pos != std::wstring::npos)
        return dir.substr(0, pos);
    return dir;
}

static bool DirectoryExists(const std::wstring& path)
{
    DWORD attr = GetFileAttributesW(path.c_str());
    return (attr != INVALID_FILE_ATTRIBUTES) && (attr & FILE_ATTRIBUTE_DIRECTORY);
}

namespace PathResolver {

bool Init()
{
    // Get executable directory
    wchar_t exePath[MAX_PATH];
    GetModuleFileNameW(nullptr, exePath, MAX_PATH);
    s_exeDir = GetDirectoryFromPath(exePath);
    Log::Info("Executable dir: %ls", s_exeDir.c_str());

    // Get injected DLL directory
    wchar_t dllPath[MAX_PATH];
    GetModuleFileNameW(GetInjectedModule(), dllPath, MAX_PATH);
    s_dllDir = GetDirectoryFromPath(dllPath);
    Log::Info("Injected DLL dir: %ls", s_dllDir.c_str());

    // Game root is parent of exe dir (x64/ -> Hades/), unless Content is next to the exe
    s_gameRoot = DirectoryExists(s_exeDir + L"\\Content") ? s_exeDir : GetParentDirectory(s_exeDir);
    Log::Info("Game root dir: %ls", s_gameRoot.c_str());

    // Look for Mods folder
    s_modsDir = s_gameRoot + L"\\Content\\Mods";
    if (DirectoryExists(s_modsDir)) {
        Log::Info("Mods dir found: %ls", s_modsDir.c_str());
    } else {
        // Try alternate locations
        std::wstring alt = s_gameRoot + L"\\Mods";
        if (DirectoryExists(alt)) {
            s_modsDir = alt;
            Log::Info("Mods dir found (alternate): %ls", s_modsDir.c_str());
        } else {
            Log::Warn("Mods directory not found");
            s_modsDir.clear();
        }
    }

    return true;
}

const std::wstring& GetExecutableDir()   { return s_exeDir; }
const std::wstring& GetGameRootDir()     { return s_gameRoot; }
const std::wstring& GetModsDir()         { return s_modsDir; }
const std::wstring& GetInjectedDllDir()  { return s_dllDir; }

bool ReadSetting(const wchar_t* file, bool missing)
{
    HANDLE h = CreateFileW((s_dllDir + L"\\" + file).c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return missing;
    char value = '1';
    DWORD bytesRead = 0;
    ReadFile(h, &value, 1, &bytesRead, nullptr);
    CloseHandle(h);
    return value != '0';
}

}
