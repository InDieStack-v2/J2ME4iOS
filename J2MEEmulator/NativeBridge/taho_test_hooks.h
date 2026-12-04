#ifndef TAHO_TEST_HOOKS_H
#define TAHO_TEST_HOOKS_H

#include "jvm.h"

#ifndef TAHO_TEST_HOOKS
#define TAHO_TEST_HOOKS 0
#endif

#if TAHO_TEST_HOOKS
void taho_test_hooks_reg_natives(MiniJVM *jvm);
#endif

#endif
