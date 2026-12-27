#!/bin/bash
# Whozmove loads its pages only while its own files are as they were signed (app/shared/OwnFiles.m), as Whozmove
# --print-own-files says of sample apps, each made here around the test's build and signed as a build without a
# Developer ID is: whole, it loads them at once, and so it does with what a Mac or you put on an app (a tag, an icon,
# a download's mark), and with another build put in its place while it runs; with a file changed, added, taken away or
# put behind a link, in it or in a program it carries, it loads none and says so once; and one an update is still
# putting in place loads once it's whole. One moved while it runs says that instead. A load that ends without
# its page is made again, a few times at most.
# An app is started only whole and with no mark on it, as macOS may show a box of its own over any other: the changed
# and the marked ones are only read, and the ones that load pages are changed once they run.
# Compared with tests/own-files.expected.txt.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   tests/own-files.sh            run and compare
#   tests/own-files.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/.." || exit 1
. tests/sandboxed.sh "$@"
. tests/lib.sh
T=$(throwaway own-files) || exit 1
leave_nothing "$T"
. tests/compare.sh
APP=$(built_app "$T") || exit 1
mkdir -p "$T/home/Library/Application Support/Whozmove"

# A sample app at $1, its page saying $2. Its id is its own, so it never reads what you set in Whozmove.
make() {
  local app=$1
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/panel"
  cp "$APP" "$app/Contents/MacOS/Whozmove"
  cp app/Info.plist "$app/Contents/"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.whozmove.sample" "$app/Contents/Info.plist"
  printf '<!doctype html><title>%s</title>\n' "$2" > "$app/Contents/Resources/panel/panel.html"
  printf 'let sample = 1;\n' > "$app/Contents/Resources/panel/page.js"
  # What it carries, each signed on its own first, as a build's are: a program, and a small app with a file of its own.
  # Neither is ever started.
  local helper="$app/Contents/Helpers/Sample Helper.app"
  mkdir -p "$helper/Contents/MacOS" "$helper/Contents/Resources"
  cp "$T/helper" "$app/Contents/Helpers/tool"
  cp "$T/helper" "$helper/Contents/MacOS/Sample Helper"
  printf 'words\n' > "$helper/Contents/Resources/words.txt"
  cat > "$helper/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Sample Helper</string>
<key>CFBundleIdentifier</key><string>com.whozmove.sample.helper</string>
<key>CFBundlePackageType</key><string>APPL</string></dict></plist>
PLIST
  codesign --force --sign - --options runtime "$app/Contents/Helpers/tool" 2>/dev/null &&
    codesign --force --sign - --options runtime "$helper" 2>/dev/null || return 1
  codesign --force --sign - --options runtime -r='designated => identifier "com.whozmove.sample"' "$app" 2>/dev/null
}
ask() { local app=$1; shift; HOME="$T/home" "$app/Contents/MacOS/Whozmove" --print-own-files "$@" 2>&1; }
FINDER=0000000000000000000C00000000000000000000000000000000000000000000

printf 'const char *says = "as it was made";\nint main(void) { return !says; }\n' > "$T/helper.c"
clang -O0 "$T/helper.c" -o "$T/helper" || exit 1
make "$T/made.app" "One build" || { echo "The sample app couldn't be signed"; exit 1; }
make "$T/newer.app" "Another build"
# A program's words changed for others as long, so its signature no longer matches it.
other() { LC_ALL=C sed -i '' 's/as it was made/as it is now!!/' "$1"; }
# Each case in a copy of its own, changed by the commands given, and only read, by the test's own build.
case_of() {
  local app="$T/$1.app"
  cp -Rp "$T/made.app" "$app"
  (cd "$app/Contents/Resources/panel" && eval "$2")
  HOME="$T/home" "$APP" --print-own-files at "$app" 2>&1
}
{
  echo "== As it was signed"
  case_of "whole" :
  case_of "a tag on the app" 'xattr -wx com.apple.FinderInfo $FINDER "$app"'
  case_of "a tag on a file in it" 'xattr -wx com.apple.FinderInfo $FINDER panel.html'
  case_of "a download's mark" 'xattr -w com.apple.quarantine "0081;00000000;Safari;" "$app"'
  case_of "a tag on a program it carries" 'xattr -wx com.apple.FinderInfo $FINDER ../../Helpers/tool ../../Helpers/*.app'
  case_of "an icon of your own" 'touch "$app/Icon"$(printf "\r")'
  case_of "Finder's notes on its folders" 'touch "$app/Contents/.DS_Store" .DS_Store'
  case_of "its files' dates changed" 'touch -t 202001010000 panel.html page.js'
  echo "== Changed after it was signed"
  case_of "the page changed" 'echo "<p>More</p>" >> panel.html'
  case_of "a script it loads changed" 'echo "sample = 2;" >> page.js'
  case_of "a file added" 'touch more.js'
  case_of "a page added for a language" 'mkdir en.lproj; cp panel.html en.lproj/'
  case_of "the page taken away" 'rm panel.html'
  case_of "the page behind a link" 'mv panel.html "$T/kept.html"; ln -s "$T/kept.html" panel.html'
  case_of "a program it carries changed" 'other ../../Helpers/tool'
  case_of "the program of an app it carries changed" 'other "../../Helpers/Sample Helper.app/Contents/MacOS/Sample Helper"'
  case_of "a file of that app changed" 'echo more >> ../../Helpers/*.app/Contents/Resources/words.txt'
  case_of "a file added to that app" 'touch "../../Helpers/Sample Helper.app/Contents/Resources/more.txt"'
  case_of "that app taken away" 'rm -r ../../Helpers/*.app'
  case_of "its Info.plist changed" '/usr/libexec/PlistBuddy -c "Set :CFBundleName Other" "$app/Contents/Info.plist"'
  case_of "its list of files taken away" 'rm -r "$app/Contents/_CodeSignature"'
  echo "== Loading its pages, from the app itself"
  echo "whole, it says: $(ask "$T/made.app")"
  # Each started whole, and changed only once it's running.
  for app in still changed updating moved; do
    cp -Rp "$T/made.app" "$T/$app.app"
    mkfifo "$T/$app.go"
    ask "$T/$app.app" load < "$T/$app.go" > "$T/$app.txt" &
  done
  ask "$T/made.app" drops > "$T/drops.txt" &
  exec 4> "$T/still.go" 5> "$T/changed.go" 6> "$T/updating.go" 7> "$T/moved.go"
  for _ in $(seq 600); do
    [ "$(cat "$T/still.txt" "$T/changed.txt" "$T/updating.txt" "$T/moved.txt" | grep -c ready)" = 4 ] && break
    sleep 0.1
  done
  # One moved elsewhere; a page of two changed, and then one of those taken away as it looks, with another build put in
  # its place, as an update does.
  mv "$T/moved.app" "$T/moved elsewhere.app"
  echo "<p>More</p>" >> "$T/changed.app/Contents/Resources/panel/panel.html"
  echo "<p>More</p>" >> "$T/updating.app/Contents/Resources/panel/panel.html"
  echo >&4; echo >&5; echo >&6; echo >&7
  sleep 2
  mv "$T/updating.app/Contents" "$T/was"
  sleep 1
  cp -Rp "$T/newer.app/Contents" "$T/updating.app/"
  exec 4>&- 5>&- 6>&- 7>&-
  wait
  echo "whole: $(grep -v ready "$T/still.txt")"
  echo "the page changed: $(grep -v ready "$T/changed.txt")"
  echo "another build put in its place as it looks: $(grep -v ready "$T/updating.txt")"
  echo "moved: $(grep -v ready "$T/moved.txt")"
  echo "== A load that ends without its page"
  cat "$T/drops.txt"
  echo "== Where a page goes as a load is asked for"
  ask "$T/made.app" moves
  echo "== What it says then"
  ask "$T/made.app" words
} > "$T/out.txt"
compare "Its own files" tests/own-files.expected.txt "$(cat "$T/out.txt")" "${1:-}"
