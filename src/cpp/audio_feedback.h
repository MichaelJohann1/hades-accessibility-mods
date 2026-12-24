#pragma once

namespace AudioFeedback {

// Initialize waveOut device for tone playback.
// Call once during startup (after PathResolver::Init).
bool Init();

// Shut down waveOut device and free resources.
void Shutdown();

// Play a sine wave tone at the given frequency and duration.
// Non-blocking: waveOut plays asynchronously.
// If a previous tone is still playing, it is cut off.
void PlayTone(int frequencyHz, int durationMs);

// Play a tone with white noise mixed in (for armor damage feedback).
// 60% triangle wave + 40% white noise. Same envelope and amplitude as PlayTone.
void PlayNoiseTone(int frequencyHz, int durationMs);

// Play the tone that warns of an enemy attack. Mixes with the tones above.
// pan: -1 (left) to 1 (right). volume: 0 to 1.
// boss: a lower, longer and fuller tone than the one for other enemies.
void PlayAttackWarning(double pan, double volume, bool boss);

// Play the ping that leads to cast ammo on the ground. Mixes with the tones above.
// pan: -1 (left) to 1 (right). height: -1 (an octave lower) to 1 (an octave higher).
// volume: 0 to 1.
void PlayCastTone(double pan, double height, double volume);

}
