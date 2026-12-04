#!/bin/sh
# Rebuilds minijvm_rt.jar (the miniJVM runtime classes) from the upstream source at the pinned commit (RUNTIME_SOURCE.md).
# Output: build/out/Runtime/minijvm_rt.jar. Needs git and a JDK 8+ (javac --release 8).
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMIT=47c00ad743e01417b05e09d1a7b0294c5dfb31f3 # digitalgust/miniJVM tag 2.0.0
CACHE="$HERE/.cache/miniJVM"
WORK="$HERE/work/rt"
OUT="$HERE/out/Runtime"
if [ ! -d "$CACHE/.git" ]; then
  mkdir -p "$HERE/.cache"
  git clone --quiet https://github.com/digitalgust/miniJVM.git "$CACHE"
fi
git -C "$CACHE" cat-file -e "$COMMIT" 2>/dev/null || git -C "$CACHE" fetch --quiet --tags origin
git -C "$CACHE" checkout --quiet "$COMMIT"
SRC="$CACHE/minijvm/java/src/main"
rm -rf "$WORK" && mkdir -p "$WORK/classes" "$OUT"
find "$SRC/java" -name '*.java' > "$WORK/sources.txt"
javac --release 8 -encoding utf-8 -nowarn -d "$WORK/classes" @"$WORK/sources.txt" 2>&1 | grep -v '^Note:' || true
[ -d "$SRC/resource" ] && cp -R "$SRC/resource/." "$WORK/classes/"
jar cf "$OUT/minijvm_rt.jar" -C "$WORK/classes" .
echo "miniJVM $(git -C "$CACHE" rev-parse --short HEAD) -> $OUT/minijvm_rt.jar"
