#pragma once

// Speech and braille through Prism, which is linked into this DLL.
// Every Prism call is made on one thread of our own, so these functions return at once
// and can be called from any thread.
namespace Speech {

// allowWindowsVoice: use a Windows voice when no screen reader is running.
bool Init(bool allowWindowsVoice);
void Shutdown();
bool IsAvailable();

// interrupt: stop what is being spoken and drop what is still waiting.
void Output(const wchar_t* text, bool interrupt);
void Silence();

}
