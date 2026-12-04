# Where the runtime comes from

The miniJVM runtime is upstream **miniJVM 2.3.0**, commit `31833808907c52860dd9d6ce65e6e73f791940c4` of
https://github.com/digitalgust/miniJVM (master after the licensing cleanup of upstream issue #98, 2026-12-04).

- **Java classes** (`minijvm_rt.jar`: `java.*`, `javax.microedition.io`, `org.mini.*`): built from that commit's `minijvm/java` by
  `build/build-runtime-jar.sh` (JDK 21, `javac --release 8`), which also puts upstream's `MIT_LICENSE`, `LICENSE` and
  `CLASSPATH_EXCEPTION` into the jar's `META-INF` next to its `NOTICE`. Licence: MIT for code written for miniJVM,
  GPL-2.0-only WITH Classpath-exception-2.0 for the OpenJDK-derived files, per each file's header.
- **C sources** (`J2MEEmulator/minijvm/jvm`, `utils`): `minijvm/c/jvm` and `minijvm/c/utils` of the same commit (without `os_win.c`,
  `dirent_win.h`, `sljit`, `main.c`; mimalloc is compiled as one unit, `utils/mimalloc/src/static.c`), plus these local patches
  (spec 051):
  - `interpreter.c`: `check_gc_pause` also runs on a self jump and honours `is_stop` (a loop without a call can be ended);
  - `class.c`: no `<clinit>` on a thread being stopped;
  - `jvm.c`: `jvm_destroy_ex` (bounded wait, returns the zombie count, leaks the JVM when any), `print_exception` only while running;
  - `jvm_util.c`: `thread_stop_all` also sets `is_interrupt`; `thread_zombie_all`;
  - `garbage.c`: `g_native_extra_heap` counts in `gc_sum_heap`.
- The app's iOS interpreter runs without a JIT (`JIT_ENABLE` is 0).
