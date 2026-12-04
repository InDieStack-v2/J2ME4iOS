// Test-only natives, compiled into the engine only when it is built with TAHO_TEST_HOOKS=1
// (build/build-xcframework.sh --test-hooks). A release build has none of this (spec 051, FR-010).
#include "jvm.h"
#include "jvm_util.h"
#include "taho_test_hooks.h"

#if TAHO_TEST_HOOKS
#include <unistd.h>
#include <stdio.h>

// Marks the thread as blocking first, as the engine's own blocking natives do: the collector's stop-the-world then skips it
// instead of waiting on it for good and freezing the whole game. Then blocks without ever looking at is_stop or is_interrupt.
static s32 n_hangForever(Runtime *runtime, JClass *clazz) {
    printf("[Taho test] Hang.forever: blocking this thread for good\n");
    jthread_block_enter(runtime);
    for (;;) pause();
    return RUNTIME_STATUS_NORMAL;
}

static java_native_method taho_test_methods[] = {
    {"org/taho/test/Hang", "forever", "()V", n_hangForever},
};

void taho_test_hooks_reg_natives(MiniJVM *jvm) {
    native_reg_lib(jvm, taho_test_methods, sizeof(taho_test_methods) / sizeof(java_native_method));
}
#endif
