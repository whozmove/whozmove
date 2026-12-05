#!/bin/bash
# The app's one compile line, for build.sh, the tests (tests/lib.sh) and CI: every .m under app/, parts/ and modules/.
# Only the core's, the contracts', the shared helpers' and each part's app/ folders are on the include path (a module's
# own headers are found beside its code), so a module can't import another module's header. Prints nothing unless
# clang has something to say. Through app/ itself, the app includes one file of app/helper, Sandbox.h: the helper's
# terms for every program started, which app/shared/Processes.m keeps too while the helper can't be used. Keep it the
# only one, so app/helper never becomes a second way past these walls.
#   tools/compile.sh <output> [clang options…]     e.g. -Werror (CI) or -O0 (the tests)
# With --helper first, it compiles Whozmove Helper instead (app/helper/main.c), the small program the app starts the
# others through, with the same options and for the same macOS.
#   tools/compile.sh --helper <output> [clang options…]
# Each is signed ad hoc under its bundle id (app/Info.plist's, app/helper/Info.plist's), the id alone its requirement,
# as tools/bundle.sh signs a bundle without a Developer ID: Whozmove Helper runs a program only for a Whozmove signed
# as it is (app/helper/main.c), so a test's bare build, or CI's, works as a bundle does. One compiled into a bundle
# (Contents/MacOS) isn't: tools/bundle.sh signs the whole bundle once it's made.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
here=$PWD
cd "$(dirname "$0")/.."
helper=
if [ "${1:-}" = --helper ]; then
  helper=yes
  shift
fi
# The output path is taken from where this was run, not from the repo it compiles.
out=$1
case $out in /*) ;; *) out=$here/$out ;; esac
shift
# The oldest macOS the app says it runs on (Info.plist's LSMinimumSystemVersion), so a call newer than that, made
# without checking for it, is a warning here (an error in CI) rather than a crash on that Mac. Left out, the compiler
# would take this Mac's own version, and the app wouldn't open on anything older.
oldest=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" app/Info.plist)
sign() {
  local id
  case $out in */Contents/MacOS/*) return 0 ;; esac
  id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$1")
  codesign --force --sign - -r="designated => identifier \"$id\"" -i "$id" "$out" 2>/dev/null ||
    { echo "$out couldn't be signed"; exit 1; }
}
if [ -n "$helper" ]; then
  clang -O2 -Wall -framework Security -framework CoreFoundation -lbsm -mmacosx-version-min="$oldest" "$@" \
    app/helper/main.c -o "$out"
  sign app/helper/Info.plist
  exit
fi
roots=()
for root in app parts modules; do [ -d "$root" ] && roots+=("$root"); done
sources=()
while IFS= read -r file; do sources+=("$file"); done < <(find "${roots[@]}" -name '*.m' | LC_ALL=C sort)
includes=()
for folder in app app/core app/contracts app/shared parts/*/app; do [ -d "$folder" ] && includes+=("-I$folder"); done
clang -O2 -Wall -fobjc-arc -framework Cocoa -framework WebKit -framework JavaScriptCore -framework QuartzCore \
  -framework Carbon -framework ServiceManagement -framework CoreAudio -framework Security \
  -mmacosx-version-min="$oldest" "${includes[@]}" "$@" "${sources[@]}" -o "$out"
sign app/Info.plist
