#include "game_text.h"
#include "subtitle_files.h"
#include <filesystem>
#include <fstream>
#include <iterator>
#include <map>
#include <set>

namespace {

struct Entry {
    std::string name, description, parent;
    bool hasName = false, hasDescription = false, overwrite = false;
};
using Entries = std::map<std::string, Entry>;

Entries s_entries;
std::string s_lang, s_lua;

// The files are a flat list of { Id = "..." DisplayName = "..." } blocks. Strings
// are "..." or """...""", and comments are // or /* */.
void ReadFile(const std::wstring& path, Entries& out)
{
    std::ifstream f(path, std::ios::binary);
    const std::string s((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());

    std::string id, key;
    Entry entry;
    auto isWord = [](char c) { return isalnum((unsigned char)c) || c == '_'; };
    for (size_t i = 0; i < s.size();) {
        const char c = s[i];
        if (c == '/' && s.compare(i, 2, "//") == 0) { i = s.find('\n', i); if (i == std::string::npos) return; }
        else if (c == '/' && s.compare(i, 2, "/*") == 0) { i = s.find("*/", i); if (i == std::string::npos) return; i += 2; }
        else if (c == '{') { id.clear(); key.clear(); entry = Entry(); i++; }
        else if (c == '}') {
            if (!id.empty()) out.emplace(id, entry);        // an id in two files: the first one wins
            id.clear(); key.clear(); i++;
        }
        else if (c == '"') {
            std::string value;
            if (s.compare(i, 3, "\"\"\"") == 0) {
                size_t end = s.find("\"\"\"", i + 3);
                if (end == std::string::npos) return;
                while (end + 3 < s.size() && s[end + 3] == '"') end++;   // the text itself ends in a quote
                value = s.substr(i + 3, end - i - 3);
                i = end + 3;
            } else {
                for (i++; i < s.size() && s[i] != '"'; i++) {
                    if (s[i] == '\\' && i + 1 < s.size() && s[i + 1] == '"') i++;
                    value += s[i];
                }
                i++;
            }
            if (key == "Id") id = value;
            else if (key == "InheritFrom") entry.parent = value;
            else if (key == "DisplayName") { entry.name = value; entry.hasName = true; }
            else if (key == "Description") { entry.description = value; entry.hasDescription = true; }
            key.clear();
        }
        else if (isWord(c)) {
            const size_t start = i;
            while (i < s.size() && isWord(s[i])) i++;
            const std::string word = s.substr(start, i - start);
            if (key == "OverwriteLocalization") { entry.overwrite = word == "true"; key.clear(); }
            else key = word;
        }
        else i++;
    }
}

Entries ReadLanguage(const std::wstring& dir, const std::string& lang)
{
    Entries out;
    std::error_code ec;
    std::set<std::wstring> read = { L"MacroText.sjson" };
    const std::wstring code(lang.begin(), lang.end());
    const std::wstring base = dir + L"\\" + code + L"\\";
    for (const wchar_t* file : { L"HelpText.", L"MiscText.", L"MacroText.", L"CodexText.", L"LaunchText." }) {
        read.insert(file + code + L".sjson");
        ReadFile(base + file + code + L".sjson", out);
    }
    if (lang == "en") ReadFile(base + L"MacroText.sjson", out);

    // Other mods can add text files of their own, which the game reads too. The files that
    // start with _ hold the voice lines, and are large.
    for (const auto& file : std::filesystem::directory_iterator(base, ec)) {
        const std::wstring name = file.path().filename().wstring();
        if (file.path().extension() != L".sjson" || name[0] == L'_' || name.starts_with(L"PatchNotes.")) continue;
        if (!read.contains(name)) ReadFile(file.path().wstring(), out);
    }
    return out;
}

// An entry takes whatever it does not set itself from its InheritFrom entry.
void Inherit(Entries& entries, Entry& e, int depth)
{
    if (e.parent.empty() || depth > 16) return;
    auto it = entries.find(e.parent);
    if (it == entries.end()) return;
    Inherit(entries, it->second, depth + 1);
    if (!e.hasName) { e.name = it->second.name; e.hasName = it->second.hasName; }
    if (!e.hasDescription) { e.description = it->second.description; e.hasDescription = it->second.hasDescription; }
    e.parent.clear();
}

void AppendTable(std::string& lua, const char* table, bool Entry::* has, std::string Entry::* text)
{
    lua += table;
    lua += " = {\n";
    for (const auto& e : s_entries) {
        if (!(e.second.*has)) continue;
        lua += '[';
        SubtitleFiles::AppendLuaString(lua, e.first);
        lua += "]=";
        SubtitleFiles::AppendLuaString(lua, e.second.*text);
        lua += ",\n";
    }
    lua += "}\n";
}

} // namespace

namespace GameText {

int Load(const std::wstring& textDir, const std::string& lang)
{
    if (!s_entries.empty() && s_lang == lang) return (int)s_entries.size();

    s_lang = lang;
    s_entries = ReadLanguage(textDir, lang);
    if (lang != "en") {
        for (auto& e : ReadLanguage(textDir, "en")) {
            if (e.second.overwrite) s_entries[e.first] = e.second;
            else s_entries.emplace(e.first, e.second);
        }
    }
    ReadFile(textDir + L"\\Aliases.sjson", s_entries);      // same ids in every language
    for (auto& e : s_entries) Inherit(s_entries, e.second, 0);

    s_lua.clear();
    AppendTable(s_lua, "GameTextNames", &Entry::hasName, &Entry::name);
    AppendTable(s_lua, "GameTextDescriptions", &Entry::hasDescription, &Entry::description);
    return (int)s_entries.size();
}

const std::string& Lua() { return s_lua; }

std::string Lookup(const std::string& id)
{
    auto it = s_entries.find(id);
    if (it == s_entries.end()) return "";
    const std::string& s = it->second.name;
    if (s.find("{$") != std::string::npos) return "";

    // Drop {#Format}, {!Icons.X} and @GUI\Path icons.
    std::string out;
    for (size_t i = 0; i < s.size(); i++) {
        if (s[i] == '{' && s.find('}', i) != std::string::npos) i = s.find('}', i);
        else if (s[i] == '@') { while (i + 1 < s.size() && s[i + 1] != ' ') i++; }
        else if (s[i] != ' ' || (!out.empty() && out.back() != ' ')) out += s[i];
    }
    while (!out.empty() && out.back() == ' ') out.pop_back();
    return out;
}

}
