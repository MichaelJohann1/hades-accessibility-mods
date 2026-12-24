#include "subtitle_files.h"
#include <Windows.h>
#include <algorithm>
#include <fstream>
#include <iterator>
#include <map>
#include <vector>

namespace {

// Split CSV text into rows. Quoted fields may hold commas, line breaks and
// doubled quotes.
std::vector<std::vector<std::string>> ParseCsv(const std::string& s)
{
    std::vector<std::vector<std::string>> rows;
    std::vector<std::string> row;
    std::string field;
    bool quoted = false, any = false;
    size_t i = s.compare(0, 3, "\xEF\xBB\xBF") == 0 ? 3 : 0;
    auto endRow = [&] {
        if (any) { row.push_back(field); rows.push_back(row); }
        row.clear(); field.clear(); any = false;
    };
    for (; i < s.size(); i++) {
        const char c = s[i];
        if (c == '\r') continue;
        if (quoted) {
            if (c != '"') field += c;
            else if (i + 1 < s.size() && s[i + 1] == '"') { field += '"'; i++; }
            else quoted = false;
        }
        else if (c == '"' && field.empty()) { quoted = true; any = true; }
        else if (c == ',') { row.push_back(field); field.clear(); any = true; }
        else if (c == '\n') endRow();
        else { field += c; any = true; }
    }
    endRow();
    return rows;
}

std::string Trim(const std::string& s)
{
    const char* ws = " \t\n\r\f\v";
    size_t a = s.find_first_not_of(ws);
    return a == std::string::npos ? "" : s.substr(a, s.find_last_not_of(ws) - a + 1);
}

} // namespace

namespace SubtitleFiles {

void AppendLuaString(std::string& out, const std::string& s)
{
    out += '"';
    for (char c : s) {
        if (c == '\\' || c == '"') { out += '\\'; out += c; }
        else if (c == '\n') out += "\\n";
        else if (c != '\r') out += c;
    }
    out += '"';
}

std::string BuildLua(const std::wstring& dir, int* count)
{
    if (count) *count = 0;

    std::vector<std::wstring> files;
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW((dir + L"\\*.csv").c_str(), &fd);
    if (h == INVALID_HANDLE_VALUE) return "";
    do { files.push_back(dir + L"\\" + fd.cFileName); } while (FindNextFileW(h, &fd));
    FindClose(h);
    std::sort(files.begin(), files.end());      // a cue in two files: the last one wins

    std::map<std::string, std::string> lines;
    for (const std::wstring& path : files) {
        std::ifstream f(path, std::ios::binary);
        const std::string text((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
        // Columns: 0 status, 3 cue id, 7 text.
        for (const std::vector<std::string>& row : ParseCsv(text)) {
            if (row.size() < 8) continue;
            const std::string id = Trim(row[3]);
            std::string line = Trim(row[7]);
            if (id.empty() || line.empty() || id == "ID" || Trim(row[0]) == "Unused") continue;
            if (line.size() >= 2 && line.front() == '"' && line.back() == '"') line = line.substr(1, line.size() - 2);
            lines[id] = line;
        }
    }
    if (lines.empty()) return "";

    std::string lua = "SubtitleData = {\n";
    for (const auto& e : lines) {
        lua += "    [";
        AppendLuaString(lua, e.first);
        lua += "] = ";
        AppendLuaString(lua, e.second);
        lua += ",\n";
    }
    lua += "}\n";
    if (count) *count = (int)lines.size();
    return lua;
}

}
