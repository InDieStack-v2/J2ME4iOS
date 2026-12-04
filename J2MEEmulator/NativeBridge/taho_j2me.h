// The Swift-facing surface of J2meRuntime.xcframework (module J2meRuntime). Hand-written on purpose: the engine headers
// pull in jvm.h and its hundreds of types, which Swift does not need. Keep in step with jvm_bridge.h and
// specs/051-ios-native-j2me-player/contracts/engine-bridge.md.
#ifndef TAHO_J2ME_H
#define TAHO_J2ME_H

#ifdef __cplusplus
extern "C" {
#endif

// ---- Lifecycle (jvm_bridge.h) ----
// Callbacks from the engine's threads to the host. They must return at once (the host hops to its own queues). `session` is
// the session number current when the call happens; the host drops calls whose number is not its own. A frame's cgImage is
// a retained CGImageRef: the host releases it, also when it drops the frame.
typedef struct {
  void (*frame)(int session, void *cgImage, int width, int height);
  void (*heartbeat)(int session);
  void (*text_request)(int session, const char *utf8, int max_length);
  void (*ui)(int session, int action, const char *data);
  void (*log)(const char *line); // states and timings only (spec 051, FR-019)
} j2me_host_callbacks;
void jvm_bridge_set_callbacks(const j2me_host_callbacks *callbacks);

// Starts a session (one JVM for one game). save_root holds the game's record stores; descriptor is the merged JAD text file;
// bluetooth is "off" or "nobody". Returns 0, -1 already running, -2 out of memory, -3 the runtime classes failed to load.
int  jvm_bridge_init(const char *res_root, const char *save_root, const char *midlet_jar, const char *descriptor,
                     int screen_width, int screen_height, int render_3d_scale, int fps_limit,
                     const char *bluetooth, int muted);
// Blocks until the MIDlet has ended.
int  jvm_bridge_run_midlet(const char *midlet_jar_path);
// Destroys the JVM, waiting up to wait_ms for its threads. Returns how many threads could not be stopped (0 = clean). With
// zombies the JVM is deliberately not freed: a thread stuck in native code may still touch it later.
int  jvm_bridge_destroy(int wait_ms);
// Asks the game to end the way a player leaving does (non-blocking, any thread).
void jvm_bridge_request_stop(void);
int  jvm_bridge_session(void); // the current session number, 0 when none is running

// While running (any thread)
void jvm_bridge_set_muted(int muted); // every player, at once
void jvm_bridge_set_screen(int width, int height); // a running game: sizes outside 96..1024 are ignored
// The host's answer to a text_request callback (a game's TextBox/TextField): accepted 0 cancels. Any thread.
void jvm_bridge_submit_text(int accepted, const char *utf8);
void jvm_bridge_post_heartbeat(void); // queues an event; the game's event thread answers it through the heartbeat callback
// Pause: hideNotify + pauseApp (waits up to 500 ms), then audio pause and every Java thread suspended; the reverse on 0.
// Idempotent. Blocks while it waits: call it off the main thread.
void jvm_bridge_set_paused(int paused);
// Ends a game that ignores the stop request: every thread is told to stop. jvm_bridge_run_midlet then returns.
void jvm_bridge_force_stop(void);

// ---- Preparing a game (jvm_bridge.c; no JVM needed, any thread) ----
// Reads META-INF/MANIFEST.MF of the JAR into out (NUL-terminated, truncated to len). Returns its length, or -1 when the file
// is not a readable zip or has no manifest.
int j2me_jar_read_manifest(const char *jar_path, char *out, int len);
// 1 when the JAR holds the entry (e.g. "com/game/Main.class"), 0 when not, -1 when the JAR cannot be read.
int j2me_jar_has_entry(const char *jar_path, const char *entry_name);

// ---- Frames (j2me_render.h) ----
void j2me_render_stop(void);
void j2me_render_cleanup(void);

// ---- Input (j2me_input.h) ----
#define J2ME_INPUT_POINTER_PRESSED  0
#define J2ME_INPUT_POINTER_DRAGGED  1
#define J2ME_INPUT_POINTER_RELEASED 2
#define J2ME_INPUT_KEY_PRESSED      3
#define J2ME_INPUT_KEY_RELEASED     4
#define J2ME_INPUT_KEY_REPEATED     5
void j2me_input_post_touch(int type, int x, int y);
void j2me_input_post_key(int type, int keyCode);
void j2me_input_set_canvas_size(int width, int height);
void j2me_input_reset(void);

// ---- Forms, lists and alerts (j2me_ui.h, j2me_ui.m) ----
#define J2ME_UI_COMMAND_ACTION   10
#define J2ME_UI_LIST_SELECT      11
#define J2ME_UI_ALERT_DISMISSED  12
#define J2ME_UI_FIELD_ACTIVATED  13 // a text field of the shown form was tapped; keyCode = item index
#define J2ME_UI_ACTION_SHOW_CANVAS    1
#define J2ME_UI_ACTION_SHOW_FORM      2
#define J2ME_UI_ACTION_SHOW_LIST      3
#define J2ME_UI_ACTION_SHOW_ALERT     4
#define J2ME_UI_ACTION_SHOW_TEXTBOX   5
const char *j2me_ui_get_form_title(void);
int j2me_ui_get_form_item_count(void);
int j2me_ui_get_form_item_type(int index);
const char *j2me_ui_get_form_item_label(int index);
const char *j2me_ui_get_form_item_text(int index);
int j2me_ui_get_form_item_param1(int index);
int j2me_ui_get_command_count(void);
const char *j2me_ui_get_command_label(int index);
int j2me_ui_get_command_type(int index);
int j2me_ui_get_command_id(int index);
int j2me_ui_get_list_item_count(void);
const char *j2me_ui_get_list_item(int index);
int j2me_ui_get_list_type(void);
const char *j2me_ui_get_alert_text(void);
int j2me_ui_get_alert_timeout(void);

// ---- Audio (j2me_audio.h) ----
void j2me_audio_stop_all(void);

#ifdef __cplusplus
}
#endif

#endif
