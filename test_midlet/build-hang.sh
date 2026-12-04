#!/bin/sh
# Builds TextMIDlet.jar and FreezeMIDlet.jar (any build) and StuckMIDlet.jar (needs build/out-test, i.e. the test-hooks runtime) into build/out-test/Apps/.
set -eu
H="$(cd "$(dirname "$0")" && pwd)"; OUT="$H/../build/out-test/Apps"; WORK="$H/../build/work/hang"
J="$H/../build/out-test/Runtime"; CP="$J/minijvm_rt.jar:$J/j2me_api.jar"
[ -f "$J/j2me_api.jar" ] || { echo "run build/build-xcframework.sh --test-hooks first"; exit 1; }
rm -rf "$WORK" && mkdir -p "$WORK" "$OUT"
for N in FreezeMIDlet StuckMIDlet TextMIDlet NetMIDlet BtMIDlet; do
  mkdir -p "$WORK/$N"
  javac --release 8 -cp "$CP" -d "$WORK/$N" "$H/src/$N.java" 2>&1 | grep -v "^warning\|^Note\|^[0-9]* warning" || true
  printf 'MIDlet-Name: %s\nMIDlet-Version: 1.0\nMIDlet-Vendor: test\nMIDlet-1: %s, , %s\n' "$N" "$N" "$N" > "$WORK/$N.mf"
  jar cfm "$OUT/$N.jar" "$WORK/$N.mf" -C "$WORK/$N" .
done
echo "built: $OUT"
