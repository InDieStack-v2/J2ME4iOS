#ifndef J2ME_AUDIO_H
#define J2ME_AUDIO_H

#include "jvm.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Register audio-related native methods with the JVM.
void j2me_audio_reg_natives(MiniJVM *jvm);

/// Stop and release all active audio players. Call between game sessions.
void j2me_audio_stop_all(void);

/// Process-wide mute (spec 051 R11). AVAudioPlayers get volume 0; AVMIDIPlayer has no volume, so a muted MIDI player is
/// stopped and replayed on unmute. Also applied to players that start while muted.
void j2me_audio_set_muted(int muted);

/// Pause every player that is playing (app in the background, call, lock) and resume exactly those.
void j2me_audio_pause_all(void);
void j2me_audio_resume_all(void);

#ifdef __cplusplus
}
#endif

#endif /* J2ME_AUDIO_H */
