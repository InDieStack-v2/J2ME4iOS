#ifndef JVM_BRIDGE_H
#define JVM_BRIDGE_H

// The public API is declared in taho_j2me.h (it is what Swift imports). This header adds what only the engine's own files use.
#include "taho_j2me.h"

#ifdef __cplusplus
extern "C" {
#endif

/// 3D supersampling scale factor (shared by M3G and MascotCapsule). Set by jvm_bridge_init, read by j2me_m3g_jni.c and
/// MC3D via a system property.
extern int g_render_3d_scale;

/// Check if stop has been requested. Called from native methods on JVM threads.
int jvm_bridge_is_stop_requested(void);

/// The resource folder given to jvm_bridge_init (jars and the SoundFont), or NULL when no session is running.
const char *jvm_bridge_res_root(void);

/// Writes one line to the host's log callback (stdout when none is set). Any thread.
void jvm_bridge_log(const char *fmt, ...) __attribute__((format(printf, 1, 2)));

#ifdef __cplusplus
}
#endif

#endif /* JVM_BRIDGE_H */
