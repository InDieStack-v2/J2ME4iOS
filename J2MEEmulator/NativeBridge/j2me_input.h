#ifndef J2ME_INPUT_H
#define J2ME_INPUT_H

#include "jvm.h"

#ifdef __cplusplus
extern "C" {
#endif

// Input event types
#define J2ME_INPUT_POINTER_PRESSED  0
#define J2ME_INPUT_POINTER_DRAGGED  1
#define J2ME_INPUT_POINTER_RELEASED 2
#define J2ME_INPUT_KEY_PRESSED      3
#define J2ME_INPUT_KEY_RELEASED     4
#define J2ME_INPUT_KEY_REPEATED     5
// Control events (spec 051): answered by Display.runEventLoop on the thread that paints. Never reach the game.
#define J2ME_INPUT_HEARTBEAT        20
#define J2ME_INPUT_PAUSE            21
#define J2ME_INPUT_RESUME           22
#define J2ME_INPUT_SCREEN           23 // x = width, y = height: the virtual screen size changed
#define J2ME_INPUT_TEXT             24 // keyCode = 1 accepted, 0 cancelled: the app answered a text request

/// Register input-related native methods with the JVM.
void j2me_input_reg_natives(MiniJVM *jvm);

/// Post a touch event from iOS (called from main thread).
/// @param type  J2ME_INPUT_POINTER_PRESSED/DRAGGED/RELEASED
/// @param x     Virtual canvas X coordinate
/// @param y     Virtual canvas Y coordinate
void j2me_input_post_touch(int type, int x, int y);

/// Post a key event from iOS (called from main thread).
/// @param type    J2ME_INPUT_KEY_PRESSED/RELEASED/REPEATED
/// @param keyCode J2ME key code
void j2me_input_post_key(int type, int keyCode);

/// Post a control event (heartbeat, pause, resume) from any thread.
void j2me_input_post_control(int type);

/// Post a new virtual screen size (applied by Display.runEventLoop).
void j2me_input_post_screen(int width, int height);

/// Post the answer to a text request.
void j2me_input_post_text(int accepted);

/// Set virtual canvas size for coordinate conversion.
void j2me_input_set_canvas_size(int width, int height);

/// Reset input state (clear ring buffer). Call between game sessions.
void j2me_input_reset(void);

#ifdef __cplusplus
}
#endif

#endif /* J2ME_INPUT_H */
