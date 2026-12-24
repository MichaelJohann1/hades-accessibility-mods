#pragma once
#include <string>

// Reads the names and descriptions the game itself shows on screen, from
// Content/Game/Text, so the mods never need their own copy of game text.
namespace GameText {

// Read the text files for a language (English fills anything it lacks). Returns
// the number of entries, 0 if the files are missing. Reading the same language
// again is free.
int Load(const std::wstring& textDir, const std::string& lang);

// Lua chunk that sets GameTextNames[id] and GameTextDescriptions[id] to the raw
// text, markup included. The GameText mod turns that into words.
const std::string& Lua();

// Plain name of an entry for the engine menus: "MiscSettingsScreen_EasyModeLabel"
// is "God Mode". Empty if there is none or it needs run-time values.
std::string Lookup(const std::string& id);

}
