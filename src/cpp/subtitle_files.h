#pragma once
#include <string>

// Reads the game's own subtitle files, Content/Subtitles/{lang}/*.csv. Voice
// lines played outside the dialogue screen carry only a cue id, and these files
// are the only place their text exists.
namespace SubtitleFiles {

// Build a Lua chunk that sets SubtitleData = { ["Hades_0721"] = "text", ... }
// from every CSV in a folder. Returns an empty string if there are none.
std::string BuildLua(const std::wstring& dir, int* count);

// Append s as a quoted Lua string.
void AppendLuaString(std::string& out, const std::string& s);

}
