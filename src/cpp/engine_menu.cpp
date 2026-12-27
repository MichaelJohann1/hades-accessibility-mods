#include "engine_menu.h"
#include "game_text.h"
#include "logger.h"
#include "speech.h"
#include "vendor/MinHook/MinHook.h"
#include <Windows.h>
#include <cstdint>
#include <cstring>
#include <cstdio>
#include <string>
#include <vector>

// ============================================================
// Engine-menu accessibility.
//
// The engine's menus are pure C++ sgg screens that derive from sgg::MenuScreen
// (Title, Pause, Settings, Controls/KeyMapping, Save select, dialogs, ...). Lua
// never creates their components, so OnMouseOver/AttachLua can't reach them.
//
// We locate every MenuScreen-derived class via the MSVC RTTI walk (anchored on
// the stable class-name string, not prologue bytes), hook each one's per-frame
// Update (vtable slot 3, signature Update(this,float) — dedup'd since several
// classes share the base implementation), and read whichever menu is on top of
// the engine's screen stack: its title and message when it opens, the highlighted
// component (screen+0x128) with its value, then that item's help text. Wording
// comes from the game's own text boxes, so it follows the game's language. All
// reads are SEH-guarded and pointer-probed.
//
// Offsets come from the engine's debug symbols (re-tools/engine_pdb.py).
// ============================================================

namespace {

uint8_t* g_base = nullptr;

struct Section { uint8_t* start = nullptr; uint32_t vsize = 0; uint32_t rawsize = 0; };
Section g_text, g_rdata, g_data;

bool GetSection(HMODULE h, const char* name, Section& out)
{
    auto* dos = reinterpret_cast<IMAGE_DOS_HEADER*>(h);
    if (dos->e_magic != IMAGE_DOS_SIGNATURE) return false;
    auto* nt = reinterpret_cast<IMAGE_NT_HEADERS*>(reinterpret_cast<uint8_t*>(h) + dos->e_lfanew);
    if (nt->Signature != IMAGE_NT_SIGNATURE) return false;
    size_t nlen = strlen(name);
    auto* sec = IMAGE_FIRST_SECTION(nt);
    for (WORD i = 0; i < nt->FileHeader.NumberOfSections; i++) {
        if (nlen <= 8 && memcmp(sec[i].Name, name, nlen) == 0 && (nlen == 8 || sec[i].Name[nlen] == 0)) {
            out.start   = reinterpret_cast<uint8_t*>(h) + sec[i].VirtualAddress;
            out.vsize   = sec[i].Misc.VirtualSize;
            out.rawsize = sec[i].SizeOfRawData;
            return true;
        }
    }
    return false;
}

inline uint32_t ToRVA(const void* p) { return static_cast<uint32_t>(reinterpret_cast<const uint8_t*>(p) - g_base); }
bool InText(uint32_t rva) { uint32_t s = ToRVA(g_text.start); return rva >= s && rva < s + g_text.vsize; }
bool InSection(const void* p, const Section& s)
{
    return reinterpret_cast<const uint8_t*>(p) >= s.start &&
           reinterpret_cast<const uint8_t*>(p) <  s.start + s.vsize;
}

// ---- RTTI: resolve a class vtable from its sgg class name ----
uint32_t FindTD(const char* cls)
{
    char pat[160];
    int n = snprintf(pat, sizeof(pat), ".?AV%s@sgg@@", cls);
    if (n <= 0) return 0;
    size_t patlen = (size_t)n;
    uint8_t* d = g_data.start;
    for (size_t i = 0; i + patlen + 1 <= g_data.rawsize; i++)
        if (d[i] == '.' && memcmp(d + i, pat, patlen + 1) == 0)
            return ToRVA(d + i - 0x10);
    return 0;
}

uint32_t FindCOL(uint32_t tdRVA)
{
    uint8_t* r = g_rdata.start;
    uint32_t rdataRVA = ToRVA(r);
    uint32_t firstAny = 0;
    for (size_t off = 0; off + 0x18 <= g_rdata.vsize; off += 4) {
        if (*reinterpret_cast<uint32_t*>(r + off) != 1) continue;
        if (*reinterpret_cast<uint32_t*>(r + off + 0x0C) != tdRVA) continue;
        uint32_t colRVA = rdataRVA + (uint32_t)off;
        if (*reinterpret_cast<uint32_t*>(r + off + 0x14) != colRVA) continue;
        if (*reinterpret_cast<uint32_t*>(r + off + 0x04) == 0) return colRVA;
        if (!firstAny) firstAny = colRVA;
    }
    return firstAny;
}

void* FindVtable(uint32_t colRVA)
{
    uint64_t colVA = reinterpret_cast<uint64_t>(g_base + colRVA);
    uint8_t* r = g_rdata.start;
    for (size_t off = 0; off + 8 <= g_rdata.vsize; off += 8)
        if (*reinterpret_cast<uint64_t*>(r + off) == colVA) return r + off + 8;
    return nullptr;
}

void* ResolveVtable(const char* cls)
{
    uint32_t td = FindTD(cls);   if (!td)  return nullptr;
    uint32_t col = FindCOL(td);  if (!col) return nullptr;
    return FindVtable(col);
}

// ---- SEH-guarded reads ----
bool SafeReadPtr(const void* p, void** out)
{
    __try { *out = *reinterpret_cast<void* const*>(p); return true; }
    __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
}
bool SafeReadBytes(void* dst, const void* src, size_t n)
{
    __try { memcpy(dst, src, n); return true; }
    __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
}

// Reverse-RTTI: object vtable -> class name (for verbose dumps).
bool ClassNameOfVtable(void* vtbl, char* out, size_t outsz)
{
    if (!vtbl || !InSection(vtbl, g_rdata)) return false;
    void* col;
    if (!SafeReadPtr(reinterpret_cast<uint8_t*>(vtbl) - 8, &col) || !InSection(col, g_rdata)) return false;
    uint32_t tdRVA;
    if (!SafeReadBytes(&tdRVA, reinterpret_cast<uint8_t*>(col) + 0x0C, 4)) return false;
    uint8_t* td = g_base + tdRVA;
    if (!InSection(td, g_data)) return false;
    char name[256];
    if (!SafeReadBytes(name, td + 0x10, sizeof(name))) return false;
    name[sizeof(name) - 1] = 0;
    if (strncmp(name, ".?AV", 4) != 0) return false;
    const char* start = name + 4;
    size_t i = 0;
    for (; start[i] && start[i] != '@' && i < outsz - 1; i++) out[i] = start[i];
    out[i] = 0;
    return i > 0;
}

// Interpret memory as an MSVC std::string (SSO when cap<=15).
int TryReadStdString(const void* addr, char* out, size_t outsz)
{
    uint8_t hdr[0x20];
    if (!SafeReadBytes(hdr, addr, sizeof(hdr))) return -1;
    uint64_t len = *reinterpret_cast<uint64_t*>(hdr + 0x10);
    uint64_t cap = *reinterpret_cast<uint64_t*>(hdr + 0x18);
    if (len == 0 || len > 200 || cap < len || cap > 0x100000) return -1;
    const char* data; char heap[256];
    if (cap <= 15) data = reinterpret_cast<const char*>(hdr);
    else {
        void* p = *reinterpret_cast<void**>(hdr); if (!p) return -1;
        size_t rd = (len < 255) ? (size_t)len + 1 : 255;
        if (!SafeReadBytes(heap, p, rd)) return -1;
        data = heap;
    }
    if (data[len] != 0) return -1;
    size_t L = (len < outsz - 1) ? (size_t)len : outsz - 1;
    for (size_t i = 0; i < L; i++) { unsigned char c = (unsigned char)data[i]; if (c < 0x20 || c > 0x7E) return -1; out[i] = (char)c; }
    out[L] = 0;
    return (int)L;
}

bool g_verboseDump = false;   // set true to log selected-component structure

// Verbose: dump an object's ASCII runs, std::strings, and named pointer members.
void DumpObject(void* obj, int depth, const char* tag)
{
    if (!obj) return;
    uint8_t* o = reinterpret_cast<uint8_t*>(obj);
    void* vt = nullptr; char cn[128] = {};
    if (SafeReadPtr(o, &vt)) ClassNameOfVtable(vt, cn, sizeof(cn));
    Log::Info("[MENU-DBG] %*sOBJ %s obj=%p class=%s", depth * 2, "", tag, obj, cn[0] ? cn : "?");
    uint32_t win = 0xC00; uint8_t buf[0xC00];
    if (!SafeReadBytes(buf, o, win)) { win = 0x80; if (!SafeReadBytes(buf, o, win)) return; }
    for (uint32_t i = 0; i < win;) {
        if (buf[i] >= 0x20 && buf[i] < 0x7F) {
            uint32_t j = i; while (j < win && buf[j] >= 0x20 && buf[j] < 0x7F) j++;
            if (j - i >= 4) { char s[80]; uint32_t L = (j - i < 79) ? (j - i) : 79; memcpy(s, buf + i, L); s[L] = 0;
                Log::Info("[MENU-DBG] %*s  ascii@0x%X: \"%s\"", depth * 2, "", i, s); }
            i = j;
        } else i++;
    }
    char str[256], ccn[128];
    for (uint32_t off = 0; off + 0x20 <= win; off += 8) {
        int sl = TryReadStdString(o + off, str, sizeof(str));
        if (sl > 0) { Log::Info("[MENU-DBG] %*s  str@0x%X: \"%s\"", depth * 2, "", off, str); continue; }
        void* p;
        if (SafeReadPtr(o + off, &p) && p) {
            void* pvt;
            if (SafeReadPtr(p, &pvt) && ClassNameOfVtable(pvt, ccn, sizeof(ccn))) {
                Log::Info("[MENU-DBG] %*s  ptr@0x%X -> %s (%p)", depth * 2, "", off, ccn, p);
                if (depth == 0 && (strstr(ccn, "Text") || strstr(ccn, "Button"))) DumpObject(p, depth + 1, "sub");
            }
        }
    }
    // Numeric fields: slider fill (float in 0..1), toggle/binding state (small
    // int). These reveal values that aren't stored as text.
    for (uint32_t off = 0; off + 4 <= win; off += 4) {
        uint32_t u; memcpy(&u, buf + off, 4);
        float f;   memcpy(&f, buf + off, 4);
        if (f > 0.0005f && f < 1.0001f) Log::Info("[MENU-DBG] %*s  f32@0x%X: %.3f", depth * 2, "", off, f);
        else if (u >= 1 && u <= 400)    Log::Info("[MENU-DBG] %*s  i32@0x%X: %u", depth * 2, "", off, u);
    }
}

// ---- Label extraction / speech ----

// A button's HelpTextId is an inline char buffer (e.g. "MainMenuScreen_PlayGame").
bool ValidHelpId(const char* s)
{
    if (s[0] < 'A' || s[0] > 'Z') return false;
    for (int i = 0; i < 120; i++) { char c = s[i]; if (c == 0) return i >= 3; if (c < 0x20 || c > 0x7E) return false; }
    return false;
}
bool ValidName(const char* s)   // a component name, e.g. "MusicVolumeSlider"
{
    if (s[0] < 'A' || s[0] > 'Z') return false;
    for (int i = 0; i < 80; i++) { char c = s[i]; if (c == 0) return i >= 2; if (c < 0x20 || c > 0x7E) return false; }
    return false;
}

// "MainMenuScreen_PlayGame" -> "Play Game". Drops "<Screen>_" prefix, splits
// camelCase, trims a trailing " Label".
void FriendlyLabel(const char* helpId, char* out, size_t outsz)
{
    const char* p = strrchr(helpId, '_'); p = p ? p + 1 : helpId;
    size_t o = 0;
    for (size_t i = 0; p[i] && o < outsz - 2; i++) {
        char c = p[i];
        if (i > 0 && c >= 'A' && c <= 'Z' && !(p[i-1] >= 'A' && p[i-1] <= 'Z') && p[i-1] != ' ') out[o++] = ' ';
        out[o++] = c;
    }
    out[o] = 0;
    if (o > 6 && strcmp(out + o - 6, " Label") == 0) out[o - 6] = 0;
}

// "MusicVolumeSlider" -> "Music Volume". Strips a known trailing component-type
// suffix, then splits camelCase. Fallback when there is no HelpTextId.
void NameToLabel(const char* name, char* out, size_t outsz)
{
    char tmp[96]; size_t L = 0;
    for (; name[L] && L < sizeof(tmp) - 1; L++) tmp[L] = name[L];
    tmp[L] = 0;
    static const char* kSfx[] = { "Button", "Slider", "Toggle", "Selector", "CheckBox",
                                  "TextBox", "Screen", "Dialog", "Entry", "Item", "Label", "Icon", "Box" };
    for (const char* sfx : kSfx) { size_t sl = strlen(sfx); if (L > sl && strcmp(tmp + L - sl, sfx) == 0) { tmp[L - sl] = 0; L -= sl; break; } }
    size_t o = 0;
    for (size_t i = 0; tmp[i] && o < outsz - 2; i++) {
        char c = tmp[i];
        if (i > 0 && c >= 'A' && c <= 'Z' && !(tmp[i-1] >= 'A' && tmp[i-1] <= 'Z') && tmp[i-1] != ' ') out[o++] = ' ';
        out[o++] = c;
    }
    out[o] = 0;
}

// ---- Text ----

// Longest text we read. Patch notes and the credits run to several thousand
// characters; anything past this is a misread.
const size_t kMaxText = 60000;

// Read an eastl::string (0x18 bytes): the top bit of the last byte marks a heap
// string {ptr, size, cap}; otherwise it is inline and that byte is 0x17 - size.
bool ReadEastlString(const void* addr, std::string& out)
{
    out.clear();
    uint8_t h[0x19] = {};
    if (!SafeReadBytes(h, addr, 0x18)) return false;
    if (!(h[0x17] & 0x80)) {
        if (h[0x17] > 0x17) return false;
        h[0x17 - h[0x17]] = 0;
        out = reinterpret_cast<const char*>(h);
        return !out.empty();
    }
    void* p; uint64_t len;
    memcpy(&p, h, 8); memcpy(&len, h + 8, 8);
    if (!p || len == 0 || len > kMaxText) return false;
    std::string buf((size_t)len, '\0');
    if (!SafeReadBytes(&buf[0], p, (size_t)len)) return false;
    out = buf.c_str();                       // stop at an embedded NUL
    return !out.empty();
}

// Turn the game's raw text into speech: drop {#Format} / {!Icons.X} tokens and
// @GUI\path icon references, and turn line breaks (real or literal "\n") and
// "\Column 400" into a pause.
std::string CleanText(const std::string& raw)
{
    enum { kNone, kSpace, kBreak } gap = kNone;
    std::string out;
    const size_t n = raw.size();
    for (size_t i = 0; i < n;) {
        const char c = raw[i];
        if (c == '{') { while (i < n && raw[i] != '}') i++; if (i < n) i++; continue; }
        // An '@' inside a word is an e-mail address, not an icon.
        if (c == '@' && (out.empty() || gap != kNone || raw[i - 1] == '}')) {
            while (i < n && (unsigned char)raw[i] > ' ') i++;
            continue;
        }
        if (c == '\n' || (c == '\\' && i + 1 < n && raw[i + 1] == 'n')) { gap = kBreak; i += c == '\n' ? 1 : 2; continue; }
        if (raw.compare(i, 7, "\\Column") == 0) {
            i += 7;
            while (i < n && (raw[i] == ' ' || (raw[i] >= '0' && raw[i] <= '9'))) i++;
            gap = kBreak;
            continue;
        }
        if ((unsigned char)c <= ' ') { if (gap == kNone) gap = kSpace; i++; continue; }
        if (!out.empty() && gap != kNone) {
            // A break that follows punctuation or falls inside a sentence is only
            // a space; one between two separate lines needs a comma.
            const bool pause = gap == kBreak && !strchr(".,:;!?", out.back()) && !(c >= 'a' && c <= 'z');
            out += pause ? ", " : " ";
        }
        gap = kNone;
        out += c;
        i++;
    }
    return out;
}

bool EqualNoCase(const std::string& a, const std::string& b) { return _stricmp(a.c_str(), b.c_str()) == 0; }

// "a" + "b" -> "a. b"
void AppendSentence(std::string& out, const std::string& add)
{
    if (add.empty()) return;
    if (!out.empty()) out += strchr(".,:;!?", out.back()) ? " " : ". ";
    out += add;
}

void Speak(const std::string& text, bool interrupt, const char* what)
{
    if (text.empty()) return;
    Log::Info("[ENGINE-MENU] %s: \"%.300s\"", what, text.c_str());
    if (!Speech::IsAvailable()) return;
    int n = MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, nullptr, 0);
    if (n <= 0) return;
    std::wstring w((size_t)n, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, &w[0], n);
    Speech::Output(w.c_str(), interrupt);
}

// ---- Components ----

bool ClassIs(void* obj, const char* want)
{
    void* vt; char cn[64];
    if (!obj || !SafeReadPtr(obj, &vt) || !ClassNameOfVtable(vt, cn, sizeof(cn))) return false;
    return strcmp(cn, want) == 0;
}

void* Member(void* obj, uint32_t off)
{
    void* p;
    return obj && SafeReadPtr(reinterpret_cast<uint8_t*>(obj) + off, &p) ? p : nullptr;
}

int32_t MemberInt(void* obj, uint32_t off, int32_t fallback)
{
    int32_t v;
    return obj && SafeReadBytes(&v, reinterpret_cast<uint8_t*>(obj) + off, 4) ? v : fallback;
}

uint8_t MemberByte(void* obj, uint32_t off)
{
    uint8_t v;
    return obj && SafeReadBytes(&v, reinterpret_cast<uint8_t*>(obj) + off, 1) ? v : 0;
}

// Elements of the eastl::vector<T*> at obj+off.
std::vector<void*> MemberList(void* obj, uint32_t off)
{
    uint8_t* begin = reinterpret_cast<uint8_t*>(Member(obj, off));
    uint8_t* end   = reinterpret_cast<uint8_t*>(Member(obj, off + 8));
    std::vector<void*> v;
    if (!begin || end <= begin || (end - begin) / 8 > 512) return v;
    v.resize((end - begin) / 8);
    if (!SafeReadBytes(v.data(), begin, v.size() * 8)) v.clear();
    return v;
}

int IndexInList(void* obj, uint32_t off, void* item)
{
    std::vector<void*> v = MemberList(obj, off);
    for (size_t i = 0; i < v.size(); i++) if (v[i] == item) return (int)i;
    return -1;
}

std::string ComponentName(void* comp)
{
    char name[80] = {};
    if (!SafeReadBytes(name, reinterpret_cast<uint8_t*>(comp) + 0x90, sizeof(name) - 1) || !ValidName(name)) return "";
    return name;
}

// GUIComponent: mHidden +0x0C, mFadeOpacity +0x38, mFadeTarget +0x40.
bool IsShown(void* comp)
{
    float now = 0, target = 0;
    if (!comp || MemberByte(comp, 0x0C)) return false;
    SafeReadBytes(&now,    reinterpret_cast<uint8_t*>(comp) + 0x38, 4);
    SafeReadBytes(&target, reinterpret_cast<uint8_t*>(comp) + 0x40, 4);
    return now > 0.0f || target > 0.0f;
}

// A label needs at least two characters with a letter in them, which skips the
// value and decoration boxes. Any byte of a non-English character counts.
bool AcceptLabel(const std::string& t)
{
    if (t.size() < 2) return false;
    for (char c : t) if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c & 0x80)) return true;
    return false;
}

// The whole text of a GUIComponentTextBox (mStringBuilder, +0xA98).
std::string TextBoxText(void* box)
{
    std::string raw;
    if (!ClassIs(box, "GUIComponentTextBox") || !ReadEastlString(reinterpret_cast<uint8_t*>(box) + 0xA98, raw)) return "";
    return CleanText(raw);
}

std::string ShownText(void* box) { return IsShown(box) ? TextBoxText(box) : ""; }

// A component's on-screen text: its own if it is a text box, else its label box
// (Button::mTextBox and Slider::mLabel are both +0xA40), else the first text box
// it points to that holds a label.
std::string DisplayedText(void* comp)
{
    std::string t = TextBoxText(comp);
    if (AcceptLabel(t)) return t;
    if (ClassIs(comp, "GUIComponentTextBox")) return "";
    t = TextBoxText(Member(comp, 0xA40));
    if (AcceptLabel(t)) return t;
    for (uint32_t off = 0; off <= 0xC00; off += 8) {
        t = TextBoxText(Member(comp, off));
        if (AcceptLabel(t)) return t;
    }
    return "";
}

// The help text the screen shows for the selected item. Each screen's Update
// fills its description box from the item's help id (component +0x410), so the
// box holds the game's own wording in the game's language.
struct DescBox { const char* cls; uint32_t box; };
static const DescBox kDescBoxes[] = {
    { "MiscSettingsScreen",  0x5B8 },   // mDescriptionBox
    { "ResolutionScreen",    0x520 },
    { "KeyMappingScreen",    0x568 },
    { "RemoteProfileScreen", 0x5C8 },
    { "CloudSettingsScreen", 0x4D8 },
    { "PauseScreen",         0x4E8 },   // mLastSaveTimeHint, used for every item
};
std::string ReadTooltip(void* screen, const char* cls, void* sel)
{
    uint32_t off = 0;
    for (const DescBox& d : kDescBoxes) if (strcmp(cls, d.cls) == 0) off = d.box;
    if (!off) return "";

    bool checkId = true;
    if (strcmp(cls, "KeyMappingScreen") == 0) {
        // The Dead Zone slider has its own fixed description box.
        if (Member(screen, 0x588) == sel) { off = 0x578; checkId = false; }
    } else if (strcmp(cls, "PauseScreen") == 0) {
        // Give Up and Quit show the save status, whose id is not the button's.
        if (Member(screen, 0x4D8) == sel || Member(screen, 0x4E0) == sel) checkId = false;
    }

    void* box = Member(screen, off);
    if (!box) return "";
    if (checkId) {   // box->mLastHelpTextId must be this item's, else its text is stale
        std::string want, have;
        if (!ReadEastlString(reinterpret_cast<uint8_t*>(sel) + 0x410, want) ||
            !ReadEastlString(reinterpret_cast<uint8_t*>(box) + 0xAB0, have) || want != have) return "";
    }
    return TextBoxText(box);
}

// Icon-only labels: rebuild the text id from the component name and owning
// screen class (comp+0x840). EasyModeButton on MiscSettingsScreen is
// "MiscSettingsScreen_EasyModeLabel", "God Mode".
std::string LabelFromScreenAndName(void* comp)
{
    std::string core = ComponentName(comp);
    static const char* kSfx[] = { "Button", "Toggle", "CheckBox", "Selector", "Slider" };
    for (const char* s : kSfx) {
        size_t sl = strlen(s);
        if (core.size() > sl && core.compare(core.size() - sl, sl, s) == 0) { core.resize(core.size() - sl); break; }
    }
    void* svt; char scn[64];
    if (core.size() < 2 || !SafeReadPtr(Member(comp, 0x840), &svt) || !ClassNameOfVtable(svt, scn, sizeof(scn))) return "";
    std::string id = std::string(scn) + "_" + core;
    const std::string label = GameText::Lookup(id + "Label");
    return label.empty() ? GameText::Lookup(id) : label;
}

// ---- Controls screen ----

struct CodeName { int code; const char* name; };
const char* FindCode(const CodeName* t, size_t n, int code)
{
    for (size_t i = 0; i < n; i++) if (t[i].code == code) return t[i].name;
    return nullptr;
}
template <size_t N> const char* FindCode(const CodeName (&t)[N], int code) { return FindCode(t, N, code); }

// Keys the game draws as a picture, by sgg::KeyboardButtonId. Every other key is
// text in the button's box.
static const CodeName kPictureKeys[] = {
    { 0x20, "Space" }, { 0x61, "Left Arrow" }, { 0x62, "Right Arrow" }, { 0x63, "Up Arrow" }, { 0x64, "Down Arrow" },
    { 0x66, "Home" }, { 0x67, "Delete" }, { 0x68, "End" }, { 0x69, "Page Up" }, { 0x6A, "Page Down" },
    { 0x7D, "Backspace" }, { 0x7E, "Tab" }, { 0x7F, "Enter" }, { 0x81, "Shift" }, { 0x82, "Control" },
    { 0x84, "Alt" }, { 0x85, "Alt" }, { 0x88, "Control" }, { 0x89, "Shift" },
};
static const CodeName kMouseButtons[] = {
    { 0, "Left Mouse Button" }, { 1, "Right Mouse Button" }, { 2, "Middle Mouse Button" }, { 3, "Mouse Button 4" },
    { 4, "Mouse Button 5" }, { 5, "Mouse Wheel Up" }, { 6, "Mouse Wheel Down" },
};
static const CodeName kPadButtons[] = {
    { 0x2C, "Start" }, { 0x2D, "Back" }, { 0x2E, "D-pad Left" }, { 0x2F, "D-pad Right" }, { 0x30, "D-pad Up" },
    { 0x31, "D-pad Down" }, { 0x32, "A" }, { 0x33, "B" }, { 0x34, "X" }, { 0x35, "Y" }, { 0x36, "Left Bumper" },
    { 0x37, "Right Bumper" }, { 0x38, "Left Trigger" }, { 0x39, "Right Trigger" }, { 0x3A, "Left Stick Press" },
    { 0x3B, "Right Stick Press" }, { 0x3D, "Touchpad" },
};
// Screen readers often skip a lone punctuation mark.
static const CodeName kPunctuation[] = {
    { ',', "Comma" }, { '.', "Period" }, { ';', "Semicolon" }, { '\'', "Apostrophe" }, { '/', "Slash" },
    { '\\', "Backslash" }, { '[', "Left Bracket" }, { ']', "Right Bracket" }, { '`', "Grave" }, { '=', "Equals" },
};

// True while the game draws controller buttons in its prompts. The game changes this by
// itself when the player switches between the controller and the keyboard or mouse.
bool UsingGamepadGlyphs();

// What a control row is bound to on the device in use, like the picture in the row. The box shows "?" while the game waits for a
// new key, "-" when nothing is bound, and is empty when the key is a picture.
std::string BindingName(void* screen, void* button)
{
    // Not CleanText: a bound key can be any character.
    std::string text;
    ReadEastlString(reinterpret_cast<uint8_t*>(Member(button, 0xA40)) + 0xA98, text);
    while (!text.empty() && text.back() == ' ') text.pop_back();
    if (text == "?") {
        std::string prompt = TextBoxText(Member(screen, 0x580));    // mRemapInstructions
        return prompt.empty() ? "press a key" : prompt;
    }
    void* control = Member(button, 0xA98);
    if (!control) return text;

    if (UsingGamepadGlyphs()) {                                     // the box can still hold the key here
        const char* pad = FindCode(kPadButtons, MemberInt(control, 0xA0, -1));
        return pad ? pad : "unmapped";
    }

    std::vector<std::string> names;
    auto add = [&](const std::string& s) {
        for (const std::string& n : names) if (n == s) return;
        names.push_back(s);
    };
    int32_t keys[4];                                                // OrKeys, vector<int>
    uint8_t* begin = reinterpret_cast<uint8_t*>(Member(control, 0x70));
    uint8_t* end   = reinterpret_cast<uint8_t*>(Member(control, 0x78));
    for (int i = 0; i < 4 && begin && begin + i * 4 + 4 <= end; i++) {
        if (!SafeReadBytes(&keys[i], begin + i * 4, 4)) break;
        const char* key = FindCode(kPictureKeys, keys[i]);
        if (key) add(key);
    }
    const char* mouse = FindCode(kMouseButtons, MemberInt(control, 0xA8, -1));
    if (mouse) add(mouse);
    if (text != "-" && text != "--") {
        const char* mark = text.size() == 1 ? FindCode(kPunctuation, (unsigned char)text[0]) : nullptr;
        std::string shown = mark ? mark : CleanText(text);
        if (!shown.empty()) names.insert(names.begin(), shown);
    }
    std::string out;
    for (size_t i = 0; i < names.size(); i++) {
        if (i && EqualNoCase(names[i], names[0])) continue;
        if (!out.empty()) out += " or ";
        out += names[i];
    }
    return out.empty() ? "unmapped" : out;
}

// ---- Keys in the game's texts ----

// The names of the keys that BindingName reads from the screen instead.
std::string PlainKeyName(int key)
{
    static const CodeName kOther[] = {
        { 0, "Escape" }, { 39, "Backslash" }, { 44, "Comma" }, { 45, "Minus" }, { 46, "Period" }, { 101, "Insert" },
        { 110, "Numpad Multiply" }, { 111, "Minus" }, { 112, "Numpad Plus" }, { 124, "Period" }, { 128, "Caps Lock" },
        { 131, "Windows" }, { 134, "Windows" }, { 158, "Equals" }, { 171, "Left Bracket" }, { 172, "Right Bracket" },
        { 173, "Slash" }, { 174, "Apostrophe" }, { 175, "Grave" }, { 176, "Semicolon" },
    };
    if ((key >= '0' && key <= '9') || (key >= 'A' && key <= 'Z')) return std::string(1, (char)key);
    if (key >= 1 && key <= 12) return "F" + std::to_string(key);
    if (key >= 114 && key <= 123) return "Numpad " + std::to_string(key - 114);
    if (key == 0x20) return "SpaceKey";
    const char* name = FindCode(kPictureKeys, key);
    if (!name) name = FindCode(kOther, key);
    return name ? name : "";
}

// Every action is a static sgg::RemappableControl in the engine's data, which holds the
// symbol the texts use for it (+0x10, an eastl string such as "{A2}"). Rebinding
// changes the object in place, so its address is looked up only once.
struct TextControl { std::string symbol; uint8_t* control; };
std::vector<TextControl> g_textControls;

void FindTextControls()
{
    for (uint32_t i = 0; i + 0xB0 <= g_data.vsize; i += 8) {
        uint8_t* c = g_data.start + i;
        const uint8_t* s = c + 0x10;
        const int length = 23 - s[23];                              // short strings are stored inline
        if (length < 3 || length > 5 || s[0] != '{' || s[length - 1] != '}' || s[length] != 0) continue;
        bool ok = c[0x0A] <= 1;
        for (int k = 1; k < length - 1; k++) ok = ok && (isupper(s[k]) || isdigit(s[k]));
        const int mouse = MemberInt(c, 0xA8, -2);
        uint8_t* begin = reinterpret_cast<uint8_t*>(Member(c, 0x70));
        uint8_t* end   = reinterpret_cast<uint8_t*>(Member(c, 0x78));
        std::string name;
        if (!ok || mouse < -1 || mouse > 7 || end < begin || end - begin > 64 || (end - begin) % 4) continue;
        if (!ReadEastlString(c + 0x28, name) || name.empty()) continue;   // ControlName
        g_textControls.push_back({ std::string(reinterpret_cast<const char*>(s) + 1, length - 2), c });
        Log::Debug("[ENGINE-MENU] symbol %s is %s, pad=%d button=%x mouse=%d", g_textControls.back().symbol.c_str(), name.c_str(), c[0x0A], MemberInt(c, 0xA0, -1), mouse);
    }
    Log::Info("[ENGINE-MENU] found %d controls with a text symbol", (int)g_textControls.size());
}

// A control row's action ("Attack") is the "ControlLabel" text box just before
// its key button in the screen's component list (+0x148).
std::string ControlAction(void* screen, void* button)
{
    void* label = nullptr;
    for (void* e : MemberList(screen, 0x148)) {
        if (e == button) return TextBoxText(label);
        if (e && ComponentName(e) == "ControlLabel") label = e;
    }
    return "";
}

// Diagnostic: dump every component in a screen's component vector (screen+0x148,
// an std::vector of component pointers) in order — class, name and text,
// so sibling structure (control action labels paired with
// key buttons, profile-slot sub-elements) and any richer text can be mapped.
void DumpScreenComponents(void* screen)
{
    uint8_t* s = reinterpret_cast<uint8_t*>(screen);
    void* begin = nullptr; void* end = nullptr;
    if (!SafeReadPtr(s + 0x148, &begin) || !SafeReadPtr(s + 0x150, &end)) return;
    if (!begin || !end || reinterpret_cast<uint8_t*>(end) < reinterpret_cast<uint8_t*>(begin)) return;
    size_t count = (reinterpret_cast<uint8_t*>(end) - reinterpret_cast<uint8_t*>(begin)) / 8;
    Log::Info("[SCR-DUMP] screen=%p components=%zu", screen, count);
    if (count > 256) count = 256;
    for (size_t i = 0; i < count; i++) {
        void* comp = nullptr;
        if (!SafeReadPtr(reinterpret_cast<uint8_t*>(begin) + i * 8, &comp) || !comp) continue;
        void* vt = nullptr; char cn[64] = "?";
        if (SafeReadPtr(comp, &vt)) ClassNameOfVtable(vt, cn, sizeof(cn));
        char name[80] = ""; if (SafeReadBytes(name, reinterpret_cast<uint8_t*>(comp) + 0x90, 79)) { name[79] = 0; if (!ValidName(name)) name[0] = 0; }
        std::string scr = DisplayedText(comp);
        Log::Info("[SCR-DUMP]  [%zu] cls=%s name=\"%s\" text=\"%.200s\"", i, cn, name, scr.c_str());
    }
}

// GUIComponentSlider::mFraction (+0xA50) is the slider position, 0..1. (+0x38 is
// GUIComponent::mFadeOpacity, not the value.)
bool ReadSliderPercent(void* comp, int* out)
{
    float v;
    if (!SafeReadBytes(&v, reinterpret_cast<uint8_t*>(comp) + 0xA50, 4)) return false;
    if (!(v >= 0.0f && v <= 1.0f)) return false;
    *out = (int)(v * 100.0f + 0.5f);
    return true;
}

// The Settings/Display screens host real on/off TOGGLES alongside sliders,
// multi-value selectors (Resolution, Language), navigation buttons (Controls,
// Display) and one-shot actions (Reset, OK, Cancel) — all GUIComponentButton
// except the sliders. They can't be told apart by class, so match the component
// name (comp+0x90) against the engine's stable toggle ids (internal, not
// localized). Each toggle draws its on/off graphic from one sgg::ConfigOptions
// static every frame, so that static is the state; ResolveToggleOptions finds its
// address by option name.
struct ToggleDef { const char* button; const char* option; bool isInt; bool inverted; const void* addr; };
static ToggleDef g_toggles[] = {
    { "EasyModeButton",         "EasyMode",                false, false, nullptr }, // God Mode
    { "HardModeButton",         "HardMode",                false, false, nullptr }, // Hell Mode
    { "SubtitlesButton",        "Subtitles",               false, false, nullptr },
    { "VibrationButton",        "Rumble",                  false, false, nullptr },
    { "GameplayTimerButton",    "ShowGameplayTimer",       false, false, nullptr }, // Timer Display
    { "DamageNumbersButton",    "ShowDamageNumbers",       false, false, nullptr },
    { "CameraShakeButton",      "CameraShake",             false, false, nullptr }, // Screen Shake
    { "AltCursorButton",        "UseAltCursor",            false, false, nullptr }, // Bright Cursor
    { "InputLockButton",        "LockInputToWindow",       false, false, nullptr }, // Mouse Lock
    { "AnalyticsButton",        "UseAnalytics",            false, false, nullptr }, // Transmit Data
    { "EpicServiceButton",      "PlayerOptInToCloudSaves", false, false, nullptr },
    { "AllowStrafeButton",      "AllowStrafe",             false, false, nullptr }, // Attack at Cursor
    { "BlinkKeyboardAimButton", "BlinkKeyboardAim",        false, true,  nullptr }, // Dash at Cursor: on when the option is false
    { "AllowAutoLockButton",    "AllowAutoLock",           false, false, nullptr }, // Aim Assist
    { "VSyncButton",            "SwapInterval",            true,  false, nullptr }, // on when > 0
    { "FullScreenButton",       "FullScreen",              false, false, nullptr },
    { "NoBorderButton",         "NoBorder",                false, false, nullptr }, // Borderless
    { "(glyphs)",               "UseGamepadGlyphs",        false, false, nullptr }, // no button: see ControlKeyName
};

// Every option is registered at startup by a static initializer of the form
//   lea rax,[&sgg::ConfigOptions::X] ; mov [rsp+48h],rax ; ... ; lea r8,["X"]
// Find the reference to each name, then step back to the variable's address.
void ResolveToggleOptions()
{
    const uint8_t* t = g_text.start;
    const size_t   n = g_text.vsize;
    for (size_t i = 0x60; i + 7 <= n; i++) {
        if (t[i] != 0x4C || t[i + 1] != 0x8D || t[i + 2] != 0x05) continue;    // lea r8,[rip+x]
        int32_t rel; memcpy(&rel, t + i + 3, 4);
        const char* str = reinterpret_cast<const char*>(t + i + 7 + rel);
        if (!InSection(str, g_rdata) || !InSection(str + 32, g_rdata)) continue;
        for (ToggleDef& d : g_toggles) {
            if (d.addr || strcmp(str, d.option) != 0) continue;
            for (size_t b = i - 3; b > i - 0x60; b--) {
                static const uint8_t kStore[] = { 0x48, 0x89, 0x44, 0x24, 0x48 };   // mov [rsp+48h],rax
                if (t[b] != 0x48 || t[b + 1] != 0x8D || t[b + 2] != 0x05 || memcmp(t + b + 7, kStore, 5) != 0) continue;
                memcpy(&rel, t + b + 3, 4);
                const uint8_t* var = t + b + 7 + rel;
                if (InSection(var, g_data)) d.addr = var;
                break;
            }
        }
    }
    int found = 0;
    for (const ToggleDef& d : g_toggles) {
        if (d.addr) found++;
        else Log::Warn("[ENGINE-MENU] option %s not found; %s will not report its state", d.option, d.button);
    }
    Log::Info("[ENGINE-MENU] resolved %d/%d toggle options", found, (int)(sizeof(g_toggles) / sizeof(g_toggles[0])));
}

const ToggleDef* FindToggle(void* comp)
{
    char name[80];
    if (!SafeReadBytes(name, reinterpret_cast<uint8_t*>(comp) + 0x90, sizeof(name) - 1)) return nullptr;
    name[sizeof(name) - 1] = 0;
    for (const ToggleDef& d : g_toggles) if (strcmp(name, d.button) == 0) return &d;
    return nullptr;
}

bool UsingGamepadGlyphs()
{
    for (const ToggleDef& d : g_toggles) {
        if (d.addr && strcmp(d.option, "UseGamepadGlyphs") == 0) return *reinterpret_cast<const uint8_t*>(d.addr) != 0;
    }
    return false;
}

// Save select has one Hell Mode button per slot, but the option only describes
// the active profile: mHardModeButtons (+0x508) [ mActiveProfileIndex (+0x4B4) ].
bool IsActiveProfileHardMode(void* screen, void* comp)
{
    uint8_t* s = reinterpret_cast<uint8_t*>(screen);
    int32_t idx; void* buttons; void* active;
    return SafeReadBytes(&idx, s + 0x4B4, 4) && idx >= 0 && idx < 16 &&
           SafeReadPtr(s + 0x508, &buttons) && buttons &&
           SafeReadPtr(reinterpret_cast<uint8_t*>(buttons) + idx * 8, &active) && active == comp;
}

const int kNoValue = -1;

// Current value of a slider (0..100) or toggle (0/1), or kNoValue.
int ReadControlValue(void* screen, void* comp, const ToggleDef* toggle)
{
    if (toggle) {
        if (!toggle->addr) return kNoValue;
        if (ClassIs(screen, "RemoteProfileScreen") && !IsActiveProfileHardMode(screen, comp)) return kNoValue;
        int32_t v = 0;
        if (!SafeReadBytes(&v, toggle->addr, toggle->isInt ? 4 : 1)) return kNoValue;
        return ((v > 0) != toggle->inverted) ? 1 : 0;
    }
    int pct;
    return ReadSliderPercent(comp, &pct) ? pct : kNoValue;
}

void FormatControlValue(int value, bool isToggle, char* out, size_t outsz)
{
    if (isToggle) strncpy_s(out, outsz, value ? "on" : "off", _TRUNCATE);
    else          snprintf(out, outsz, "%d%%", value);
}

// The highlighted item as spoken: "name, type, value".
struct Item {
    std::string name;
    std::string type;       // "toggle", "slider" or empty
    std::string value;
    float raw = 0.0f;       // slider position
    ULONGLONG settle = 120; // how long a change must hold before it is spoken
    bool operator==(const Item& o) const { return name == o.name && type == o.type && value == o.value && raw == o.raw; }
    std::string Text() const
    {
        std::string s = name;
        if (!type.empty())  s += (s.empty() ? "" : ", ") + type;
        if (!value.empty()) s += (s.empty() ? "" : ", ") + value;
        return s;
    }
};

// The game marks the current resolution or language by moving a marker onto its
// button: marker mLocation (+0x10) = button mLocation + marker mOffset (+0xF0).
bool IsMarked(void* marker, void* button)
{
    float m[2], off[2], b[2];
    if (!IsShown(marker) || !SafeReadBytes(m, reinterpret_cast<uint8_t*>(marker) + 0x10, 8) ||
        !SafeReadBytes(off, reinterpret_cast<uint8_t*>(marker) + 0xF0, 8) ||
        !SafeReadBytes(b, reinterpret_cast<uint8_t*>(button) + 0x10, 8)) return false;
    const float dx = m[0] - off[0] - b[0], dy = m[1] - off[1] - b[1];
    return dx > -3 && dx < 3 && dy > -3 && dy < 3;
}

std::string ItemName(void* sel)
{
    std::string label = DisplayedText(sel);         // exact on-screen text, any language
    if (!label.empty()) return label;

    std::string helpId;
    if (ReadEastlString(reinterpret_cast<uint8_t*>(sel) + 0x410, helpId) && ValidHelpId(helpId.c_str())) {
        label = GameText::Lookup(helpId);
        if (!label.empty()) return label;
    } else helpId.clear();

    label = LabelFromScreenAndName(sel);
    if (!label.empty()) return label;

    char buf[200] = "";
    std::string name = ComponentName(sel);
    if (!helpId.empty())    FriendlyLabel(helpId.c_str(), buf, sizeof(buf));
    else if (!name.empty()) NameToLabel(name.c_str(), buf, sizeof(buf));
    return buf;
}

Item BuildItem(void* screen, const char* cls, void* sel)
{
    Item it;
    if (ClassIs(sel, "RemappableButtonComponent")) {
        it.name  = ControlAction(screen, sel);
        it.value = BindingName(screen, sel);
        return it;
    }

    if (strcmp(cls, "RemoteProfileScreen") == 0) {
        // One button of each kind per slot. The slot's own text box holds its
        // location, escape attempts, darkness and last played time.
        int slot = IndexInList(screen, 0x4D8, sel);
        if (slot >= 0) {
            it.name = "Slot " + std::to_string(slot + 1);
            std::string details = TextBoxText(Member(sel, 0xA40));
            if (!details.empty()) it.name += ", " + details;
            if (MemberInt(screen, 0x4B4, -1) == slot) it.value = "selected";
            return it;
        }
        slot = IndexInList(screen, 0x4F0, sel);
        if (slot >= 0) { it.name = "Clear Save Slot, slot " + std::to_string(slot + 1); return it; }
        slot = IndexInList(screen, 0x508, sel);
        if (slot >= 0) it.name = "Hell Mode, slot " + std::to_string(slot + 1);
    }
    if (it.name.empty()) it.name = ItemName(sel);

    const ToggleDef* toggle = ClassIs(sel, "GUIComponentButton") ? FindToggle(sel) : nullptr;
    const bool slider = ClassIs(sel, "GUIComponentSlider");
    if (toggle || slider) {
        it.type = toggle ? "toggle" : "slider";
        it.settle = toggle ? 0 : 300;       // a slider speaks once it has rested
        if (slider) SafeReadBytes(&it.raw, reinterpret_cast<uint8_t*>(sel) + 0xA50, 4);
        int v = ReadControlValue(screen, sel, toggle);
        if (v != kNoValue) {
            char b[16]; FormatControlValue(v, toggle != nullptr, b, sizeof(b));
            it.value = b;
        }
    } else if ((strcmp(cls, "ResolutionScreen") == 0 && IndexInList(screen, 0x4D0, sel) >= 0 && IsMarked(Member(screen, 0x500), sel)) ||
               (strcmp(cls, "LanguageScreen")   == 0 && IndexInList(screen, 0x4C8, sel) >= 0 && IsMarked(Member(screen, 0x4E0), sel)) ||
               (strcmp(cls, "KeyMappingScreen") == 0 && Member(screen, 0x598) == sel)) {
        it.value = "selected";
    }
    return it;
}

// ============================================================
// The set of engine menus to narrate (every MenuScreen-derived class except the
// in-game HUD). Re-derive after a game patch with re-tools/engine_menu_classes.py.
// ============================================================
struct MenuDef { const char* cls; const char* friendly; };
static const MenuDef kMenus[] = {
    { "MainMenuScreen",          "Hades" },
    { "PauseScreen",             "Pause menu" },
    { "MiscSettingsScreen",      "Settings" },
    { "SettingsMenuScreen",      "Settings" },
    { "SettingsScreen",          "Settings" },
    { "ResolutionScreen",        "Display" },
    { "CloudSettingsScreen",     "Cloud settings" },
    { "LanguageScreen",          "Language" },
    { "KeyMappingScreen",        "Controls" },
    { "LoadSaveScreen",          "Save select" },
    { "LoadScreen",              "Load" },
    { "RemoteProfileScreen",     "Save select" },
    { "ExitConfirmDialog",       "Exit" },
    { "MessageDialog",           "Message" },
    { "ThreeWayDialog",          "Dialog" },
    { "AnnouncementScreen",      "Announcement" },
    { "AboutScreen",             "Credits" },
    { "PatchNotesScreen",        "Patch notes" },
    { "CloudSaveDownloadDialog", "Cloud save" },
    { "CloudSaveUploadDialog",   "Cloud save" },
    { "LaunchScreen",            "Launch" },
    { "ShellScreen",             "Menu" },
    // NOTE: InGameUI also derives from MenuScreen but is the HUD — excluded.
};
static const int kMenuTotal = (int)(sizeof(kMenus) / sizeof(kMenus[0]));

// Resolved menus (vtable -> friendly name) for identifying `this` in the hook.
struct Resolved { const char* cls; const char* friendly; void* vtable; bool dialog; };
static Resolved g_menu[48];
static int g_menuCount = 0;

const char* FriendlyForVtable(void* vtbl)
{
    for (int i = 0; i < g_menuCount; i++) if (g_menu[i].vtable == vtbl) return g_menu[i].friendly;
    return nullptr;
}
bool IsDialogVtable(void* vtbl)
{
    for (int i = 0; i < g_menuCount; i++) if (g_menu[i].vtable == vtbl) return g_menu[i].dialog;
    return false;
}

const char* ClassForVtable(void* vtbl)
{
    for (int i = 0; i < g_menuCount; i++) if (g_menu[i].vtable == vtbl) return g_menu[i].cls;
    return nullptr;
}

// Text a screen shows without anything being highlighted: popup messages,
// announcements, patch notes, warnings.
struct OpenText { const char* cls; uint32_t box[2]; };
static const OpenText kOpenText[] = {
    { "MessageDialog",           { 0x4B8, 0 } },        // mMessageText
    { "CloudSaveDownloadDialog", { 0x4B8, 0 } },
    { "CloudSaveUploadDialog",   { 0x4B8, 0 } },
    { "ExitConfirmDialog",       { 0x4B8, 0 } },        // mPromptText
    { "ThreeWayDialog",          { 0x4C0, 0 } },
    { "AnnouncementScreen",      { 0x4E0, 0x4E8 } },    // mSubHeader, mAnnouncementText
    { "PatchNotesScreen",        { 0x4C8, 0x4D0 } },
    { "MainMenuScreen",          { 0x510, 0x518 } },    // controller and graphics driver warnings
    { "LaunchScreen",            { 0x500, 0 } },        // mPressAnyKey
    { "RemoteProfileScreen",     { 0x5C0, 0 } },        // mInstructionHint
};

// The credits are one text box laid out in up to two columns:
//   {#CreditTitle}Design \Column 400 {#CreditTitle}Engineering
//   {#CreditName}Amir Rao \Column 400 {#CreditName}Andrew Wang
// Read down each column: "Design: Amir Rao. Engineering: Andrew Wang."
std::string CreditsText(const std::string& raw)
{
    std::string out, col[2];
    auto flush = [&] { for (std::string& c : col) { AppendSentence(out, c); c.clear(); } };
    std::string text = raw;
    for (size_t p; (p = text.find("\\n")) != std::string::npos;) text.replace(p, 2, "\n");
    for (size_t pos = 0; pos <= text.size();) {
        size_t end = text.find('\n', pos);
        if (end == std::string::npos) end = text.size();
        const std::string line = text.substr(pos, end - pos);
        pos = end + 1;
        const size_t split = line.find("\\Column");
        const std::string cell[2] = { line.substr(0, split), split == std::string::npos ? "" : line.substr(split) };
        if (line.find("{#CreditTitle") != std::string::npos || line.find("{#CreditH") != std::string::npos) {
            // "Studio" headings under a title belong to that title.
            const bool under = line.find("{#CreditH3") != std::string::npos && !col[0].empty() && col[0].back() == ':';
            if (!under) {
                flush();
                for (int i = 0; i < 2; i++) { std::string t = CleanText(cell[i]); if (!t.empty()) col[i] = t + ":"; }
                continue;
            }
        }
        for (int i = 0; i < 2; i++) {
            const std::string t = CleanText(cell[i]);
            if (t.empty()) continue;
            if (!col[i].empty()) col[i] += col[i].back() == ':' ? " " : ", ";
            col[i] += t;
        }
    }
    flush();
    return out;
}

std::string ReadOpenText(void* screen, const char* cls)
{
    std::string out;
    if (strcmp(cls, "AboutScreen") == 0) {
        void* box = Member(screen, 0x510);              // mCreditText
        std::string raw;
        if (box && ReadEastlString(reinterpret_cast<uint8_t*>(box) + 0xA98, raw)) out = CreditsText(raw);
        return out;
    }
    for (const OpenText& t : kOpenText) {
        if (strcmp(t.cls, cls) != 0) continue;
        for (uint32_t off : t.box) if (off) AppendSentence(out, ShownText(Member(screen, off)));
    }
    return out;
}

// The menu's own title, else our name for it. A popup with a message needs none.
std::string ReadTitle(void* screen, void* vtbl, bool hasText)
{
    std::string t = ShownText(Member(screen, 0x268));   // mTitleText
    if (!t.empty()) return t;
    return hasText && IsDialogVtable(vtbl) ? "" : FriendlyForVtable(vtbl);
}

// The menu the player is in: the topmost one in ScreenManager::mScreens that is
// visible and not closing. mScreenState 2 = closing, 3 = hidden. The loading
// screen and the HUD sit in the same list and are skipped.
void* TopMenu(void* self)
{
    void* manager = Member(self, 0x58);
    if (!manager) return self;
    std::vector<void*> screens = MemberList(manager, 0x48);
    for (size_t i = screens.size(); i-- > 0;) {
        void* s = screens[i];
        const char* cls = s ? ClassForVtable(Member(s, 0)) : nullptr;
        if (!cls || strcmp(cls, "LoadScreen") == 0) continue;
        const int state = MemberInt(s, 0x50, 3);
        if (!MemberByte(s, 0x22) || state == 2 || state == 3 || MemberByte(s, 0x54)) continue;
        return s;
    }
    return nullptr;
}

const ULONGLONG kOpenDelay  = 150;   // let a new menu fill in its text
const ULONGLONG kItemDelay  = 40;    // skip items the cursor only passes over
const ULONGLONG kPollDelay  = 50;    // how often the current item is read again
const ULONGLONG kTipDelay   = 350;
const ULONGLONG kTipTimeout = 1500;
const ULONGLONG kGone       = 1000;  // no menu for this long: the next one is new
const ULONGLONG kUnhovered  = 200;

// What has been said about the menu on top. Reset when another menu takes over,
// so coming back from a popup reads the menu and its item again.
struct Focus {
    void* screen = nullptr;
    uint64_t openTime = 0;          // mOpenTime bits: tells apart two menus at one address
    ULONGLONG openedAt = 0, seenAt = 0, polledAt = 0;
    bool announced = false;

    std::string openSaid, openNext;
    ULONGLONG openNextAt = 0, openPolledAt = 0;

    void* sel = nullptr;
    ULONGLONG selAt = 0, selSeenAt = 0;
    bool itemSaid = false, anyItemSaid = false, tipDone = false;
    Item said, next;
    ULONGLONG nextAt = 0;
};
static Focus g_focus;

void UpdateMenu(void* self)
{
    void* vtbl = Member(self, 0);
    const char* cls = ClassForVtable(vtbl);
    if (!cls || TopMenu(self) != self || strcmp(cls, "LoadScreen") == 0) return;

    const ULONGLONG now = GetTickCount64();
    uint64_t openTime = 0;
    SafeReadBytes(&openTime, reinterpret_cast<uint8_t*>(self) + 0x208, 8);

    Focus& f = g_focus;
    if (f.screen != self || f.openTime != openTime || now - f.seenAt > kGone) {
        f = Focus();
        f.screen = self;
        f.openTime = openTime;
        f.openedAt = now;
        Log::Info("[ENGINE-MENU] menu active: %s", cls);
    }
    f.seenAt = now;

    // 1. The menu itself: its title, then any text it shows.
    if (!f.announced) {
        if (now - f.openedAt < kOpenDelay) return;
        f.announced = true;
        f.openSaid = f.openNext = ReadOpenText(self, cls);
        std::string say = ReadTitle(self, vtbl, !f.openSaid.empty());
        if (!EqualNoCase(say, f.openSaid)) AppendSentence(say, f.openSaid);
        Speak(say, true, "menu");
        if (g_verboseDump) DumpScreenComponents(self);
    } else if (now - f.openPolledAt >= 250) {
        // Popups such as cloud sync change their message while open. Text that
        // only blinks away and back is not new.
        f.openPolledAt = now;
        std::string text = ReadOpenText(self, cls);
        if (text != f.openNext) { f.openNext = text; f.openNextAt = now; }
        else if (!text.empty() && text != f.openSaid && now - f.openNextAt >= 250) {
            f.openSaid = text;
            Speak(text, true, "menu text");
        }
    }

    // 2. The highlighted item.
    void* sel = Member(self, 0x128);
    if (!sel) {
        if (f.sel && now - f.selSeenAt > kUnhovered) f.sel = nullptr;
        return;
    }
    f.selSeenAt = now;
    if (sel != f.sel) {
        f.sel = sel;
        f.selAt = now;
        f.itemSaid = f.tipDone = false;
    }
    if (!f.itemSaid) {
        if (now - f.selAt < kItemDelay) return;
        f.itemSaid = true;
        f.said = f.next = BuildItem(self, cls, sel);
        f.nextAt = f.polledAt = now;
        const std::string text = f.said.Text();
        if (text.empty()) Log::Info("[ENGINE-MENU] %s: unreadable sel=%p", cls, sel);
        Speak(text, f.anyItemSaid, "item");         // the first one waits for the title
        f.anyItemSaid = true;
        if (g_verboseDump) DumpObject(sel, 0, cls);
        return;
    }

    // 3. Changes to it: a toggle, a slider, a new key, a newly chosen language.
    if (now - f.polledAt >= kPollDelay) {
        f.polledAt = now;
        Item it = BuildItem(self, cls, sel);
        if (!(it == f.next)) { f.next = it; f.nextAt = now; }
        if (now - f.nextAt >= f.next.settle) {
            if (f.next.name != f.said.name)        Speak(f.next.Text(), true, "item");
            else if (f.next.value != f.said.value) Speak(f.next.value, true, "value");
            f.said = f.next;
        }
    }

    // 4. Its help text, queued behind it.
    if (!f.tipDone && now - f.selAt >= kTipDelay) {
        std::string tip = ReadTooltip(self, cls, sel);
        if (!tip.empty() && !EqualNoCase(tip, f.said.name)) Speak(tip, false, "tooltip");
        f.tipDone = !tip.empty() || now - f.selAt >= kTipTimeout;
    }
}

void OnAnyMenuUpdate(void* self)
{
    __try { UpdateMenu(self); }
    __except (EXCEPTION_EXECUTE_HANDLER) {}
}

// ---- Hook plumbing: dedup'd Update targets, shared detour via a thunk pool ----
typedef void (*UpdateFn)(void*, float);
static void*    g_updTarget[48] = {};
static UpdateFn g_updOrig[48]   = {};
static int      g_updCount      = 0;

static void SharedUpd(int idx, void* self, float dt)
{
    OnAnyMenuUpdate(self);
    if (g_updOrig[idx]) g_updOrig[idx](self, dt);
}
#define UPDN(n) static void Upd##n(void* s, float dt) { SharedUpd(n, s, dt); }
UPDN(0)  UPDN(1)  UPDN(2)  UPDN(3)  UPDN(4)  UPDN(5)  UPDN(6)  UPDN(7)
UPDN(8)  UPDN(9)  UPDN(10) UPDN(11) UPDN(12) UPDN(13) UPDN(14) UPDN(15)
UPDN(16) UPDN(17) UPDN(18) UPDN(19) UPDN(20) UPDN(21) UPDN(22) UPDN(23)
UPDN(24) UPDN(25) UPDN(26) UPDN(27) UPDN(28) UPDN(29) UPDN(30) UPDN(31)
static UpdateFn g_updDetour[32] = {
    Upd0, Upd1, Upd2, Upd3, Upd4, Upd5, Upd6, Upd7,
    Upd8, Upd9, Upd10, Upd11, Upd12, Upd13, Upd14, Upd15,
    Upd16, Upd17, Upd18, Upd19, Upd20, Upd21, Upd22, Upd23,
    Upd24, Upd25, Upd26, Upd27, Upd28, Upd29, Upd30, Upd31,
};

} // namespace

namespace EngineMenu {

int Init()
{
    HMODULE h = GetModuleHandleW(L"EngineWin64s.dll");
    if (!h) { Log::Error("[ENGINE-MENU] EngineWin64s.dll not loaded"); return 0; }
    g_base = reinterpret_cast<uint8_t*>(h);
    if (!GetSection(h, ".text", g_text) || !GetSection(h, ".rdata", g_rdata) || !GetSection(h, ".data", g_data)) {
        Log::Error("[ENGINE-MENU] failed to read engine PE sections"); return 0;
    }

    ResolveToggleOptions();

    // Resolve each menu class vtable and collect the unique Update (slot 3)
    // addresses to hook (several classes share the base implementation).
    for (int i = 0; i < kMenuTotal; i++) {
        void* vt = ResolveVtable(kMenus[i].cls);
        if (!vt) { Log::Warn("[ENGINE-MENU] %s NOT resolved", kMenus[i].cls); continue; }
        if (g_menuCount < 48) g_menu[g_menuCount++] = { kMenus[i].cls, kMenus[i].friendly, vt, strstr(kMenus[i].cls, "Dialog") != nullptr };

        void* upd = reinterpret_cast<void**>(vt)[3];   // slot 3 = Update(this, float)
        if (!upd) continue;
        bool dup = false;
        for (int j = 0; j < g_updCount; j++) if (g_updTarget[j] == upd) { dup = true; break; }
        if (!dup && g_updCount < 32) g_updTarget[g_updCount++] = upd;
    }
    Log::Info("[ENGINE-MENU] resolved %d/%d menu classes, %d unique Update targets",
              g_menuCount, kMenuTotal, g_updCount);

    // Install the hooks (MinHook already initialized by LuaStateCapture).
    int hooked = 0;
    for (int i = 0; i < g_updCount; i++) {
        if (MH_CreateHook(g_updTarget[i], reinterpret_cast<void*>(g_updDetour[i]),
                          reinterpret_cast<void**>(&g_updOrig[i])) == MH_OK &&
            MH_EnableHook(g_updTarget[i]) == MH_OK) {
            hooked++;
        } else {
            Log::Warn("[ENGINE-MENU] hook %d @ %p failed", i, g_updTarget[i]);
        }
    }
    Log::Info("[ENGINE-MENU] installed %d/%d menu Update hooks", hooked, g_updCount);
    return g_menuCount;
}

std::string ControlKeyName(const char* symbol)
{
    if (!symbol || !g_data.start) return "";
    static int s_tries = 0;                                         // the controls may not be set up yet
    if (g_textControls.empty() && s_tries++ < 5) FindTextControls();
    const bool pad = UsingGamepadGlyphs();
    bool known = false;
    for (const TextControl& t : g_textControls) {
        if (t.symbol != symbol) continue;
        known = true;
        std::string name;
        if (pad) {
            const char* button = FindCode(kPadButtons, MemberInt(t.control, 0xA0, -1));
            if (button) name = button;
        } else {
            static const char* const kNames[] = { "MouseLeft", "MouseRight", "MouseMiddle" };
            const int mouse = MemberInt(t.control, 0xA8, -1);
            const char* other = FindCode(kMouseButtons, mouse);
            void* first = Member(t.control, 0x70);
            int32_t key;
            if (mouse >= 0 && mouse < 3) name = kNames[mouse];
            else if (other) name = other;
            else if (first && first != Member(t.control, 0x78) && SafeReadBytes(&key, first, 4)) name = PlainKeyName(key);
        }
        if (!name.empty()) return name;
    }
    return known ? "NoKey" : "";
}

void* GetVtable(const char* className)
{
    for (int i = 0; i < g_menuCount; i++) if (strcmp(g_menu[i].cls, className) == 0) return g_menu[i].vtable;
    return nullptr;
}

}
