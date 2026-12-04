#!/bin/sh
# Rebuilds minijvm_rt.jar (the miniJVM runtime classes) from the upstream source at the pinned commit (RUNTIME_SOURCE.md).
# Output: build/out/Runtime/minijvm_rt.jar. Needs git and a JDK 8+ (javac --release 8).
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMIT=31833808907c52860dd9d6ce65e6e73f791940c4 # digitalgust/miniJVM master (2.3.0) after the licensing cleanup, issue #98; the C sources in J2MEEmulator/minijvm are the same commit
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
# The notices the upstream licence requires next to the jar (MIT, GPL-2.0, Classpath exception): what its Maven build adds.
mkdir -p "$WORK/classes/META-INF"
for f in MIT_LICENSE LICENSE CLASSPATH_EXCEPTION; do cp "$CACHE/minijvm/java/$f" "$WORK/classes/META-INF/$f"; done
jar cf "$OUT/minijvm_rt.jar" -C "$WORK/classes" .
echo "miniJVM $(git -C "$CACHE" rev-parse --short HEAD) -> $OUT/minijvm_rt.jar"
