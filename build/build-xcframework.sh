#!/bin/sh
# Builds the engine (miniJVM, the native bridge, mbedTLS, miniz, M3G, MascotCapsule GL) as a static xcframework, plus the
# runtime resources the app ships next to it. Interpreter only: JIT_ENABLE is 0 on iOS (jit.h). No JarBox app code is built.
# Usage: build/build-xcframework.sh [--test-hooks]
# Output: build/out/{J2meRuntime.xcframework,Runtime/}  (with --test-hooks: build/out-test/, built with TAHO_TEST_HOOKS=1)
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
SRC="$ROOT/J2MEEmulator"
MIN_IOS=16.4
OUTNAME=out
HOOKS=0
if [ "${1:-}" = "--test-hooks" ]; then OUTNAME=out-test; HOOKS=1; fi
OUT="$HERE/$OUTNAME"
WORK="$HERE/work/$OUTNAME"

# The runtime jars: miniJVM runtime from source, then the API layer compiled against it.
if [ "$HOOKS" = 1 ]; then sh "$HERE/build-runtime-jar.sh" >/dev/null; sh "$ROOT/j2me_api/build.sh" --test-hooks >/dev/null
else sh "$HERE/build-runtime-jar.sh" >/dev/null; sh "$ROOT/j2me_api/build.sh" >/dev/null; fi

rm -rf "$WORK" "$OUT/J2meRuntime.xcframework" && mkdir -p "$WORK" "$OUT/Runtime"

# Everything under minijvm/ and NativeBridge/ except the M3G parts that m3g_core.c #includes (they carry an #error guard
# against separate compilation, so they are told apart by it).
find "$SRC/minijvm" "$SRC/NativeBridge" \( -name '*.c' -o -name '*.m' \) | sort | while read -r f; do
  case "$f" in */m3g/src/m3g_loader.c) continue ;; esac  # included by m3g_core.c, without a guard
  case "$f" in */utils/mimalloc/src/*) [ "$(basename "$f")" = static.c ] || continue ;; esac  # mimalloc is one translation unit: static.c includes the rest
  grep -q "do not compile separately" "$f" || echo "$f"
done > "$WORK/sources.txt"

INCLUDES="-I$SRC/minijvm/jvm -I$SRC/minijvm/utils -I$SRC/minijvm/utils/https -I$SRC/minijvm/utils/https/mbedtls/include -I$SRC/minijvm/utils/mimalloc/include -I$SRC -I$SRC/NativeBridge -I$SRC/NativeBridge/m3g/inc -I$SRC/NativeBridge/m3g"
# -fmodules as in the Xcode project (CLANG_ENABLE_MODULES): m3g's own `Rect` would otherwise clash with MacTypes.h
COMMON="-fmodules -fmodules-cache-path=$WORK/modcache -O3 -DNDEBUG -g -w -fno-common -DM3G_TARGET_GENERIC -DGLES_SILENCE_DEPRECATION -DTAHO_TEST_HOOKS=$HOOKS \
 -Wno-implicit-function-declaration -Wno-pointer-to-int-cast -Wno-int-to-void-pointer-cast -Wno-incompatible-pointer-types -Wno-int-conversion"

# One static library per sdk, each a lipo of its architectures.
build_slice() { # name sdk min-flag arch...
  NAME=$1; SDK=$2; MINFLAG=$3; shift 3
  LIBS=""
  for ARCH in "$@"; do
    D="$WORK/$NAME-$ARCH"; mkdir -p "$D"
    SDKPATH="$(xcrun --sdk "$SDK" --show-sdk-path)"
    CC="$(xcrun --sdk "$SDK" -f clang)"
    # xargs runs one compile per file, in parallel; flags go through the environment (xargs -I limits the command length)
    export B_DIR="$D" B_CC="$CC" B_ARCH="$ARCH" B_SDK="$SDKPATH" B_MIN="$MINFLAG" B_INC="$INCLUDES" B_FLAGS="$COMMON"
    xargs -P "$(sysctl -n hw.ncpu)" -n 1 sh -c '
      f="$1"; o="$B_DIR/$(echo "$f" | sed "s|/|_|g").o"
      case "$f" in *.m) std="-std=gnu11 -fobjc-arc" ;; *) std="-std=gnu11" ;; esac
      "$B_CC" -arch "$B_ARCH" -isysroot "$B_SDK" "$B_MIN" $std $B_INC $B_FLAGS -c "$f" -o "$o"' _ < "$WORK/sources.txt"
    libtool -static -o "$D/libJ2meRuntime.a" "$D"/*.o 2>&1 | grep -v "has no symbols" || true
    LIBS="$LIBS $D/libJ2meRuntime.a"
  done
  # both slices must carry the same library file name (CocoaPods refuses an xcframework whose static libraries differ)
  mkdir -p "$WORK/lib-$NAME"; lipo -create $LIBS -output "$WORK/lib-$NAME/libJ2meRuntime.a"
}
build_slice device iphoneos "-miphoneos-version-min=$MIN_IOS" arm64
build_slice simulator iphonesimulator "-mios-simulator-version-min=$MIN_IOS" arm64 x86_64

# Public headers: the hand-written Swift-facing one, with a module map.
mkdir -p "$WORK/Headers"
cp "$SRC/NativeBridge/taho_j2me.h" "$WORK/Headers/taho_j2me.h"
cat > "$WORK/Headers/module.modulemap" <<'MAP'
module J2meRuntime {
  header "taho_j2me.h"
  export *
}
MAP
xcodebuild -create-xcframework -library "$WORK/lib-device/libJ2meRuntime.a" -headers "$WORK/Headers" -library "$WORK/lib-simulator/libJ2meRuntime.a" -headers "$WORK/Headers" -output "$OUT/J2meRuntime.xcframework" >/dev/null

# Runtime resources next to the framework: both jars (already in out*/Runtime from the jar scripts) and the SoundFont.
[ "$OUT" = "$HERE/out" ] || cp "$HERE/out/Runtime/minijvm_rt.jar" "$OUT/Runtime/minijvm_rt.jar"
cp "$SRC/Resources/sound_fonts/gs_instruments.sf2" "$OUT/Runtime/gs_instruments.sf2"
echo "J2meRuntime.xcframework $(git -C "$ROOT" rev-parse --short HEAD)$( [ "$HOOKS" = 1 ] && echo ' TEST HOOKS') -> $OUT"
