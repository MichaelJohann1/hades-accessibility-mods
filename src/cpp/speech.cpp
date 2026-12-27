#include "speech.h"
#include "logger.h"
#include <Windows.h>
#include <MinHook.h>
#include <prism.h>
#include <atomic>
#include <deque>
#include <string>

namespace {

struct Message {
    std::string text;   // UTF-8. Empty: only stop speaking.
    bool interrupt;
};

// Never freed: Windows ends the speech thread before the DLL is told to shut down, so
// nothing here may be cleaned up at that point.
struct Queue {
    SRWLOCK lock = SRWLOCK_INIT;
    CONDITION_VARIABLE filled = CONDITION_VARIABLE_INIT;
    std::deque<Message> messages;
    bool closing = false;
};

constexpr DWORD kRescanMs = 3000;

Queue* s_queue = nullptr;
std::atomic<bool> s_available = false;
bool s_allowWindowsVoice = true;

HANDLE s_closed = nullptr;
using RtlExitUserProcessFn = void(NTAPI*)(LONG);
RtlExitUserProcessFn s_originalExit = nullptr;

// The rest is used by the speech thread only
PrismContext* s_prism = nullptr;
PrismBackend* s_output = nullptr;
PrismBackendId s_outputId = PRISM_BACKEND_INVALID;
bool s_outputIsReader = false;
PrismBackendId s_lastReader = PRISM_BACKEND_INVALID;

void Close()
{
    if (s_output) prism_backend_free(s_output);
    s_output = nullptr;
    s_outputId = PRISM_BACKEND_INVALID;
}

// Runs when the game quits, while all threads still work. An open Windows voice would hold
// the process for 5 more seconds, so it is closed first.
void NTAPI OnExit(LONG code)
{
    AcquireSRWLockExclusive(&s_queue->lock);
    s_queue->closing = true;
    ReleaseSRWLockExclusive(&s_queue->lock);
    WakeConditionVariable(&s_queue->filled);
    WaitForSingleObject(s_closed, 1000);
    s_originalExit(code);
}

void HookExit()
{
    if (s_closed) return;
    s_closed = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    void* target = reinterpret_cast<void*>(GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "RtlExitUserProcess"));
    MH_Initialize();  // does nothing if another part of the mod did it already
    if (!s_closed || !target
        || MH_CreateHook(target, reinterpret_cast<void*>(&OnExit), reinterpret_cast<void**>(&s_originalExit)) != MH_OK
        || MH_EnableHook(target) != MH_OK)
        Log::Warn("[PRISM] Cannot hook the exit of the game");
}

// Switches to this backend if it is running. Otherwise the current one stays.
bool Open(PrismBackendId id, bool wantReader)
{
    if (!prism_registry_exists(s_prism, id)) return false;
    PrismBackend* backend = prism_registry_create(s_prism, id);
    if (!backend) return false;

    const uint64_t features = prism_backend_get_features(backend);
    const bool isReader = (features & PRISM_BACKEND_IS_SCREEN_READER) != 0;
    if (!(features & PRISM_BACKEND_IS_SUPPORTED_AT_RUNTIME) || isReader != wantReader
        || (features & PRISM_BACKEND_REQUIRES_EXPLICIT_SELECTION)) {
        prism_backend_free(backend);
        return false;
    }
    const PrismError error = prism_backend_initialize(backend);
    if (error != PRISM_OK && error != PRISM_ERROR_ALREADY_INITIALIZED) {
        prism_backend_free(backend);
        return false;
    }

    if (s_output && !s_outputIsReader) (void)prism_backend_stop(s_output);
    Close();
    s_output = backend;
    s_outputId = id;
    s_outputIsReader = isReader;
    if (isReader) s_lastReader = id;
    else HookExit();
    Log::Info("[PRISM] Speaking through %s", prism_backend_name(backend));
    return true;
}

// Looks for a running screen reader. The registry is sorted, best first.
bool FindReader()
{
    const size_t count = prism_registry_count(s_prism);
    for (size_t i = 0; i < count; i++) {
        if (Open(prism_registry_id_at(s_prism, i), true)) return true;
    }
    return false;
}

void FindOutput()
{
    if (FindReader() || s_output) return;
    // After a screen reader was used, stay quiet until one is back: a second voice
    // starting by itself during a restart of the reader would only be confusing.
    if (!s_allowWindowsVoice || s_lastReader != PRISM_BACKEND_INVALID) return;
    if (!Open(PRISM_BACKEND_ONE_CORE, false)) Open(PRISM_BACKEND_SAPI, false);
}

PrismError Send(const Message& message)
{
    if (message.text.empty()) {
        const PrismError error = prism_backend_stop(s_output);
        return error == PRISM_ERROR_NOT_SPEAKING ? PRISM_OK : error;
    }
    const PrismError error = prism_backend_speak(s_output, message.text.c_str(), message.interrupt);
    // Braille is sent separately: when only braille fails, the text must not be spoken twice
    if (error == PRISM_OK && (prism_backend_get_features(s_output) & PRISM_BACKEND_SUPPORTS_BRAILLE))
        (void)prism_backend_braille(s_output, message.text.c_str());
    return error;
}

void Handle(const Message& message)
{
    // The reader went away earlier: see if it is back
    if (!s_output && s_lastReader != PRISM_BACKEND_INVALID) Open(s_lastReader, true);
    if (!s_output) return;

    PrismError error = Send(message);
    if (error == PRISM_OK) return;
    Log::Warn("[PRISM] %s: %s", prism_backend_name(s_output), prism_error_string(error));
    if (error == PRISM_ERROR_INVALID_UTF8) return;

    // The reader may have been restarted. Connect again once, then look for another one.
    const PrismBackendId id = s_outputId;
    const bool wasReader = s_outputIsReader;
    Close();
    if (!Open(id, wasReader)) FindOutput();
    if (!s_output) {
        Log::Warn("[PRISM] No screen reader");
        return;
    }
    error = Send(message);
    if (error != PRISM_OK) {
        Log::Warn("[PRISM] %s: %s", prism_backend_name(s_output), prism_error_string(error));
        Close();
    }
}

DWORD WINAPI SpeechThread(LPVOID)
{
    PrismConfig config = prism_config_init();
    s_prism = prism_init(&config);
    if (!s_prism) {
        Log::Error("[PRISM] Failed to start - speech output disabled");
        return 0;
    }
    FindOutput();
    if (!s_output) Log::Warn("[PRISM] No screen reader detected");
    ULONGLONG lastScan = GetTickCount64();

    for (;;) {
        Message message;
        bool received = false;
        bool closing = false;

        AcquireSRWLockExclusive(&s_queue->lock);
        if (s_queue->messages.empty() && !s_queue->closing) {
            const bool haveReader = s_output && s_outputIsReader;
            SleepConditionVariableSRW(&s_queue->filled, &s_queue->lock,
                                      haveReader ? INFINITE : kRescanMs, 0);
        }
        if (!s_queue->messages.empty()) {
            message = std::move(s_queue->messages.front());
            s_queue->messages.pop_front();
            received = true;
        }
        closing = s_queue->closing;
        ReleaseSRWLockExclusive(&s_queue->lock);

        if (closing) {
            Close();
            if (s_closed) SetEvent(s_closed);
            return 0;
        }

        // Without a screen reader, keep looking for one that is started later
        if (!(s_output && s_outputIsReader) && GetTickCount64() - lastScan >= kRescanMs) {
            FindOutput();
            lastScan = GetTickCount64();
        }
        if (received) Handle(message);
    }
}

void Add(Message message)
{
    AcquireSRWLockExclusive(&s_queue->lock);
    if (message.interrupt) s_queue->messages.clear();
    s_queue->messages.push_back(std::move(message));
    ReleaseSRWLockExclusive(&s_queue->lock);
    WakeConditionVariable(&s_queue->filled);
}

}

namespace Speech {

bool Init(bool allowWindowsVoice)
{
    if (s_available) return true;
    s_allowWindowsVoice = allowWindowsVoice;
    s_queue = new Queue;
    HANDLE thread = CreateThread(nullptr, 0, SpeechThread, nullptr, 0, nullptr);
    if (!thread) {
        Log::Error("[PRISM] Cannot start the speech thread (error %lu)", GetLastError());
        return false;
    }
    CloseHandle(thread);
    s_available = true;
    return true;
}

void Shutdown() { s_available = false; }

bool IsAvailable() { return s_available; }

void Output(const wchar_t* text, bool interrupt)
{
    if (!s_available || !text || !text[0]) return;
    Log::Info("[PRISM] interrupt=%d text=\"%ls\"", interrupt ? 1 : 0, text);
    const int size = WideCharToMultiByte(CP_UTF8, 0, text, -1, nullptr, 0, nullptr, nullptr);
    if (size <= 1) return;
    std::string utf8(size, '\0');
    WideCharToMultiByte(CP_UTF8, 0, text, -1, utf8.data(), size, nullptr, nullptr);
    utf8.pop_back();
    Add({ std::move(utf8), interrupt });
}

void Silence()
{
    if (s_available) Add({ {}, true });
}

}
