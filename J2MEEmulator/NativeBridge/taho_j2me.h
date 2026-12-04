// The Swift-facing surface of J2meRuntime.xcframework (module J2meRuntime). Hand-written on purpose: the engine headers
// pull in jvm.h and its hundreds of types, which Swift does not need. Keep in step with jvm_bridge.h and
// specs/051-ios-native-j2me-player/contracts/engine-bridge.md.
#ifndef TAHO_J2ME_H
#define TAHO_J2ME_H

#ifdef __cplusplus
extern "C" {
#endif

// ---- Lifecycle (jvm_bridge.h) ----
int  jvm_bridge_init(const char *res_root, const char *save_root, const char *midlet_jar,
                     int screen_width, int screen_height, int render_3d_scale, int fps_limit);
int  jvm_bridge_run_midlet(const char *midlet_jar_path);
void jvm_bridge_destroy(void);
void jvm_bridge_request_stop(void);
int  jvm_bridge_is_stop_requested(void);

// ---- Frames (j2me_render.h) ----
typedef void (*j2me_flush_callback)(void *cgImage, int width, int height);
void j2me_render_set_flush_callback(j2me_flush_callback callback);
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
#define J2ME_UI_ACTION_SHOW_CANVAS    1
#define J2ME_UI_ACTION_SHOW_FORM      2
#define J2ME_UI_ACTION_SHOW_LIST      3
#define J2ME_UI_ACTION_SHOW_ALERT     4
#define J2ME_UI_ACTION_SHOW_TEXTBOX   5
typedef void (*j2me_ui_callback)(int action, const char *data);
void j2me_ui_set_callback(j2me_ui_callback callback);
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
