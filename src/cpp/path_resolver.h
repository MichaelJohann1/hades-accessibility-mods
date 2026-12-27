#pragma once
#include <string>

namespace PathResolver {

bool Init();

const std::wstring& GetExecutableDir();
const std::wstring& GetGameRootDir();
const std::wstring& GetModsDir();
const std::wstring& GetInjectedDllDir();

// Reads a one-character on/off file next to the DLL: 0 is off, anything else is on.
bool ReadSetting(const wchar_t* file, bool missing);

}
