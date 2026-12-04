# Where the runtime jar comes from

`J2MEEmulator/Resources/jars/minijvm_rt.jar` (the miniJVM runtime classes: `java.*`, `javax.microedition.io`, `org.mini.*`)
has no source in this repository. It was checked against upstream (2026-12-04):

- Upstream: https://github.com/digitalgust/miniJVM (C code MIT; its `minijvm/java` directory, which this jar is built from, is GPL-2.0 per its `LICENSE`, and no classpath exception file exists at this tag).
- Commit: `47c00ad743e01417b05e09d1a7b0294c5dfb31f3` (tag `2.0.0`).
- Rebuilt with `build/build-runtime-jar.sh` (JDK 21, `javac --release 8`): the same 876 files, and the same bytecode (only the
  JAR manifest and the file layout of eight `java/util/HashMap$*` classes differ, with no difference in their bytecode).
- The C interpreter in `J2MEEmulator/minijvm/` is the same upstream tag with local patches (`jvm.c` and `garbage.c` only,
  about 40 changed lines); every other C file in `minijvm/jvm/` that was compared is identical to the tag.

The build for the app (`build/build-xcframework.sh`, `scripts/build-j2me-runtime-ios.sh` in `taho-game`) uses the jar this
script builds into `build/out/Runtime/`. The jars in `Resources/jars/` remain only for JarBox's own Xcode project.
