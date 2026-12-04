#include "jvm_bridge.h"
#include "jvm.h"
#include "jvm_util.h"
#include "garbage.h"
#include "j2me_render.h"
#include "j2me_input.h"
#include "j2me_ui.h"
#include "j2me_audio.h"
#include "j2me_micro3d_gl.h"
#include "m3g/j2me_m3g.h"
#include "taho_test_hooks.h"
#include "miniz.h"
#include <stdio.h>
#include <string.h>
#include <stdatomic.h>
#include <stdarg.h>
#include <CoreFoundation/CoreFoundation.h>

static MiniJVM *g_jvm = NULL;
static atomic_int g_jvm_stop_requested = 0;
static atomic_int g_session = 0;      // 0 = no session; each started session gets the next number
static atomic_int g_session_counter = 0;
static char g_res_root[1024] = "";
static j2me_host_callbacks g_cb;      // set once by the host, before the first session
static int g_cb_set = 0;

void jvm_bridge_log(const char *fmt, ...) {
    char line[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(line, sizeof(line), fmt, ap);
    va_end(ap);
    if (g_cb_set && g_cb.log) g_cb.log(line);
    else printf("%s\n", line);
}

const char *jvm_bridge_res_root(void) { return atomic_load(&g_session) ? g_res_root : NULL; }
int jvm_bridge_session(void) { return atomic_load(&g_session); }
void jvm_bridge_set_muted(int muted) { j2me_audio_set_muted(muted); }

// Trampolines: the engine's setters take plain function pointers, the host's callbacks carry the session number.
static void frame_trampoline(void *cgImage, int width, int height) {
    if (g_cb_set && g_cb.frame) { g_cb.frame(atomic_load(&g_session), cgImage, width, height); return; }
    CFRelease((CFTypeRef)cgImage); // nobody to take it
}
static void ui_trampoline(int action, const char *data) {
    if (g_cb_set && g_cb.ui) g_cb.ui(atomic_load(&g_session), action, data);
}

void jvm_bridge_set_callbacks(const j2me_host_callbacks *callbacks) {
    if (!callbacks) return;
    g_cb = *callbacks;
    g_cb_set = 1;
    j2me_render_set_flush_callback(frame_trampoline);
    j2me_ui_set_callback(ui_trampoline);
}

/* 3D supersampling scale — shared by M3G (reads directly) and MC3D (via system property) */
int g_render_3d_scale = 1;

int jvm_bridge_init(const char *res_root, const char *save_root, const char *midlet_jar, const char *descriptor,
                    int screen_width, int screen_height, int render_3d_scale, int fps_limit,
                    const char *bluetooth, int muted) {
    if (g_jvm) {
        jvm_bridge_log("bridge: already running");
        return -1;
    }
    snprintf(g_res_root, sizeof(g_res_root), "%s", res_root);
    // Note: g_jvm_stop_requested is NOT reset here — it is reset in
    // jvm_bridge_destroy() after the previous session.  Resetting it here
    // would race with backTapped() which may have already set the flag
    // before this function runs on the background thread.

    // Build bootclasspath: minijvm_rt.jar
    char bootclasspath[1024];
    snprintf(bootclasspath, sizeof(bootclasspath), "%s/minijvm_rt.jar", res_root);

    // Build classpath: j2me_api.jar + midlet JAR
    char classpath[4096];
    snprintf(classpath, sizeof(classpath), "%s/j2me_api.jar:%s",
             res_root, midlet_jar);

    // Create JVM instance
    g_jvm = jvm_create();
    if (!g_jvm) {
        jvm_bridge_log("bridge: jvm_create failed");
        return -2;
    }

    g_jvm->jdwp_enable = 0;
    g_jvm->jdwp_suspend_on_start = 0;
    g_jvm->max_heap_size = 128 * 1024 * 1024;       // 128MB (java + native via g_native_extra_heap)
    g_jvm->garbage_collect_period_ms = 500;          // GC every 0.5 sec
    g_jvm->heap_overload_percent = 70;               // GC at 70% heap

    s32 ret = jvm_init(g_jvm, (c8 *)bootclasspath, (c8 *)classpath);
    if (ret) {
        jvm_bridge_log("bridge: jvm_init failed (%d)", ret);
        jvm_destroy_ex(g_jvm, 0);
        g_jvm = NULL;
        return -3;
    }

    // Register native methods
    j2me_render_reg_natives(g_jvm);
    j2me_input_reg_natives(g_jvm);
    j2me_ui_reg_natives(g_jvm);
    j2me_audio_reg_natives(g_jvm);
    j2me_micro3d_gl_reg_natives(g_jvm);
    j2me_m3g_reg_natives(g_jvm);
#if TAHO_TEST_HOOKS
    taho_test_hooks_reg_natives(g_jvm); // test builds only: quickstart scenario 8
#endif

    // Set system properties
    sys_properties_set_c(g_jvm, "os.name", "iOS");
    sys_properties_set_c(g_jvm, "app.save.root", save_root);
    sys_properties_set_c(g_jvm, "taho.res.root", res_root);
    sys_properties_set_c(g_jvm, "taho.descriptor", descriptor ? descriptor : "");
    sys_properties_set_c(g_jvm, "taho.bluetooth", (bluetooth && !strcmp(bluetooth, "off")) ? "off" : "nobody");
    sys_properties_set_c(g_jvm, "taho.muted", muted ? "1" : "0");
    sys_properties_set_c(g_jvm, "microedition.platform", "Apple/iPhone");
    sys_properties_set_c(g_jvm, "microedition.encoding", "UTF-8");
    sys_properties_set_c(g_jvm, "microedition.locale", "en");
    sys_properties_set_c(g_jvm, "microedition.profiles", "MIDP-2.0");
    sys_properties_set_c(g_jvm, "microedition.configuration", "CLDC-1.1");

    // Screen dimensions — used by Display.java to set canvas size
    char sw[16], sh[16];
    snprintf(sw, sizeof(sw), "%d", screen_width);
    snprintf(sh, sizeof(sh), "%d", screen_height);
    sys_properties_set_c(g_jvm, "j2me.screen.width", sw);
    sys_properties_set_c(g_jvm, "j2me.screen.height", sh);

    // 3D supersampling scale for M3G and MascotCapsule (1=native, 2=2x AA, 3=3x AA)
    g_render_3d_scale = render_3d_scale > 0 ? render_3d_scale : 1;
    char ss[8];
    snprintf(ss, sizeof(ss), "%d", g_render_3d_scale);
    sys_properties_set_c(g_jvm, "micro3d.v3.fbo.scale", ss);  // MC3D reads this in Render.java

    // FPS limit (0 = unlimited)
    if (fps_limit > 0) {
        char fl[8];
        snprintf(fl, sizeof(fl), "%d", fps_limit);
        sys_properties_set_c(g_jvm, "j2me.fps.limit", fl);
    }
    j2me_audio_set_muted(muted);
    atomic_store(&g_session, atomic_fetch_add(&g_session_counter, 1) + 1);
    jvm_bridge_log("bridge: session %d initialised, %dx%d", atomic_load(&g_session), screen_width, screen_height);
    return 0;
}

int jvm_bridge_run_midlet(const char *midlet_jar_path) {
    if (!g_jvm) {
        jvm_bridge_log("bridge: run without a JVM");
        return -1;
    }

    ArrayList *java_para = arraylist_create(0);
    arraylist_push_back(java_para, (void *)midlet_jar_path);

    s32 ret = call_main(g_jvm, (c8 *)"javax/microedition/shell/MIDletRunner", java_para);

    arraylist_destroy(java_para);

    jvm_bridge_log("bridge: MIDlet finished (%d)", ret);
    return ret;
}

int jvm_bridge_destroy(int wait_ms) {
    int zombies = 0;
    if (!g_jvm) return 0;

    // Stop render first: threads still calling native render methods get NULL from acquire and return harmlessly.
    j2me_render_stop();

    // exit_flag makes jvm_destroy_ex's non-daemon wait loop exit at once; thread_stop_all interrupts every thread.
    g_jvm->collector->exit_flag = 1;
    thread_stop_all(g_jvm);

    zombies = jvm_destroy_ex(g_jvm, wait_ms);
    g_jvm = NULL;
    atomic_store(&g_session, 0);

    // Native subsystems are safe to clean now: render is stopped, and the threads either ended or are zombies.
    j2me_input_reset();
    j2me_audio_stop_all();
    j2me_micro3d_gl_cleanup();
    j2me_m3g_cleanup();
    j2me_render_cleanup(); // also resets the render_stopped flag
    atomic_store(&g_jvm_stop_requested, 0);

    jvm_bridge_log("bridge: destroyed (%d zombies)", zombies);
    return zombies;
}

void jvm_bridge_request_stop(void) {
    atomic_store(&g_jvm_stop_requested, 1);
}

int jvm_bridge_is_stop_requested(void) {
    return atomic_load(&g_jvm_stop_requested);
}

// ---- Preparing a game: read the JAR with the engine's miniz (Foundation has no zip reader) ----

int j2me_jar_read_manifest(const char *jar_path, char *out, int len) {
    if (!jar_path || !out || len <= 0) return -1;
    mz_zip_archive zip;
    memset(&zip, 0, sizeof(zip));
    if (!mz_zip_reader_init_file(&zip, jar_path, 0)) return -1;
    size_t size = 0;
    void *data = mz_zip_reader_extract_file_to_heap(&zip, "META-INF/MANIFEST.MF", &size, 0);
    mz_zip_reader_end(&zip);
    if (!data) return -1;
    size_t n = size < (size_t)(len - 1) ? size : (size_t)(len - 1);
    memcpy(out, data, n);
    out[n] = 0;
    mz_free(data);
    return (int)size;
}

int j2me_jar_has_entry(const char *jar_path, const char *entry_name) {
    if (!jar_path || !entry_name) return -1;
    mz_zip_archive zip;
    memset(&zip, 0, sizeof(zip));
    if (!mz_zip_reader_init_file(&zip, jar_path, 0)) return -1;
    int found = mz_zip_reader_locate_file(&zip, entry_name, NULL, 0) >= 0;
    mz_zip_reader_end(&zip);
    return found;
}
