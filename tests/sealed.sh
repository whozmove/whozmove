#!/bin/bash
# The seal on the files that let a session do more by itself (app/shared/Sealed.m, through app/core/Allowed.m): a file
# Whozmove wrote counts after a restart, and one another program changed, copied over another session's, stripped of
# its seal, sealed under another key or put back from an older copy counts for nothing, at once and after a restart,
# and its row and mode menu say another app changed it; and the key's own states, as the Keychain's stand-in file in
# the throwaway home sets them. A key Whozmove can't use (one macOS would ask about first, as for a build of another
# team; one other apps can read; one changed since this build kept it; none kept yet beside files from before seals)
# is replaced quietly, once a launch, and what each file held is offered back (Turn Back On), never on by itself; an
# entry that can't be cleared quietly is left, and the new key kept beside it; and while the Keychain is locked, or
# won't take a save, nothing is replaced, nothing counts, and an untick still holds.
# Whozmove --print-sealed runs each copy in a throwaway home; the output is compared with tests/sealed.expected.txt.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   tests/sealed.sh            run and compare
#   tests/sealed.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/.." || exit 1
. tests/sandboxed.sh "$@"
# Stops here if there's no temporary folder: an empty T would make the clean-up below delete this checkout.
T=$(mktemp -d "${TMPDIR:-/tmp}/whozmove-sealed.XXXXXX") || exit 1
T=$(cd "$T" && pwd -P) || exit 1
PIDS=
trap '[ -n "$PIDS" ] && kill $PIDS 2>/dev/null; rm -rf "$T"' EXIT
. tests/lib.sh
. tests/compare.sh
APP=$(built_app "$T") || exit 1
H="$T/home"
D="$H/Library/Application Support/Whozmove/allowed"
KEYS="$H/keychain-stand-in.json"

# The sessions' processes, running throughout.
sleep 600 & P=$!; disown
PIDS="$P"

fresh() { rm -rf "$H"; mkdir -p "$H"; }
# One copy of the panel, each argument a step it takes; its pid is the sessions' own, said as P.
run() { HOME="$H" "$APP" --print-sealed "$@" 2>&1 | sed "s/$P/P/g"; }
rows() { for s in "$@"; do printf 'row %s %s\n' "$s" "$P"; done; }
# Each step on its own line, as run takes them.
steps() { local IFS=$'\n'; run $(cat); }
# The key's entry in the stand-in, changed as the Python given says (d is the file's JSON, s the service).
keys() {
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
s = "Whozmove: what you" + chr(39) + "ve allowed"
exec(sys.argv[2])
json.dump(d, open(sys.argv[1], "w"))
' "$KEYS" "$1"
}
# What panel.log said of seals, without its times.
said() { grep -h 'seal' "$H/Library/Application Support/Whozmove/panel.log" 2>/dev/null | sed 's/^.*  //' | sort -u; }

{
  echo "== 1. Switches turned on, sealed; then another program edits each session's file by hand"
  fresh
  { rows s-good s-edited s-stripped s-copied s-other-key s-tampered
    for s in s-good s-edited s-stripped s-other-key s-tampered; do echo "on $s convA"; echo "on $s procB"; done
    echo "ask s-tampered convA"
    echo "tamper s-tampered"
    echo "ask s-tampered convA"
    echo "menu s-tampered convA"
  } | steps
  echo "   (a file Whozmove wrote: $(ls "$D" | grep -c 'json$') sessions, each sealed: $(for f in "$D"/*.json; do
    xattr -p com.whozmove.seal "$f" >/dev/null 2>&1 && echo y; done | grep -c y))"
  # A command changed in the file, its seal left as it was.
  python3 -I -c '
import sys
p = sys.argv[1]
t = open(p).read().replace("\"at\"", "\"at\": 9, \"was\"")
open(p, "r+").write(t)
' "$D/s-edited.json"
  # Its seal taken off.
  xattr -d com.whozmove.seal "$D/s-stripped.json"
  # Another session's file, seal and all, put in this one's place.
  cp -p "$D/s-good.json" "$D/s-copied.json"
  # A file sealed by a key other than Whozmove's.
  python3 -I -c '
import hmac, hashlib, os, sys
p = sys.argv[1]
body = open(p, "rb").read()
seal = hmac.new(os.urandom(32), b"Whozmove seal 1\0allowed/s-other-key.json\0" + body, hashlib.sha256).hexdigest()
open(sys.argv[2], "w").write(seal)
' "$D/s-other-key.json" "$T/other-seal"
  xattr -w com.whozmove.seal "$(cat "$T/other-seal")" "$D/s-other-key.json"

  echo "== 2. A restart: only the file Whozmove wrote, untouched, counts"
  { rows s-good s-edited s-stripped s-copied s-other-key s-tampered
    echo key
    for s in s-good s-edited s-stripped s-copied s-other-key s-tampered; do
      echo "ask $s convA"; echo "ask $s procB"; echo "menu $s convA"; echo "has $s convA"
    done
    echo "on s-edited convA"
    echo "ask s-edited convA"
    echo "ask s-edited procB"
    echo "leave s-stripped"
    echo "menu s-stripped convA"
    echo "leave s-good"
  } | steps
  said

  echo "== 3. A build macOS asks about first (another team's, or one without a Developer ID): the key is replaced at"
  echo "   once, quietly; what each file held is offered back in its mode menu, never on by itself, and Turn Back On"
  echo "   brings it back"
  run "keychain refuse" >/dev/null
  { rows s-good s-edited
    echo key
    echo entries
    echo "ask s-good convA"; echo "menu s-good convA"; echo "has s-good convA"
    echo "back s-good"
    echo "ask s-good convA"; echo "ask s-good procB"; echo "menu s-good convA"
    echo "menu s-edited convA"
  } | steps
  echo "   (a restart: what was brought back counts)"
  { rows s-good; echo key; echo "ask s-good convA"; echo "ask s-good procB"; } | steps

  echo "== 4. The key kept where other apps can read it: replaced quietly too; one switch ticked by hand is taken off"
  echo "   what's offered, and the other stays offered after a restart"
  run "keychain others" >/dev/null
  { rows s-good
    echo key
    echo "menu s-good convA"
    echo "on s-good convA"
    echo "menu s-good procB"
  } | steps
  { rows s-good; echo "menu s-good procB"; echo "ask s-good procB"; } | steps

  echo "== 5. The key changed since this build kept it: replaced quietly, as above"
  keys 'd.setdefault("asks", []).append(s); d.setdefault("builds", {})[s] = "this build"'
  { rows s-good; echo key; echo "ask s-good convA"; echo "menu s-good procB"; } | steps

  echo "== 6. An entry that can't be cleared without asking: the new key is kept beside it, under the next name, and"
  echo "   the next start takes that one"
  run "keychain refuse" "keychain stuck" >/dev/null
  { rows s-good; echo key; echo entries; echo "menu s-good procB"; echo "on s-good procB"; } | steps
  { rows s-good; echo key; echo entries; echo "ask s-good procB"; } | steps

  echo "== 7. No key kept yet, beside files from before seals: what they held is offered back, but one written after the"
  echo "   key was made counts as changed by another app. The next start: a file without a seal then counts as changed,"
  echo "   and one offered before is still offered"
  fresh
  mkdir -p "$D"
  printf '{"convA": {"at": 1}}' > "$D/s-old.json"
  printf '{"convA": {"at": 1}}' > "$D/s-old-too.json"
  { rows s-old s-old-too s-after
    echo key
    echo "ask s-old convA"; echo "menu s-old convA"
    echo "on s-old convA"
    echo "ask s-old convA"
    echo "tamper s-after"
    echo "ask s-after convA"; echo "menu s-after convA"
  } | steps
  printf '{"convA": {"at": 1}}' > "$D/s-later.json"
  { rows s-later s-old-too
    echo key
    echo "menu s-old-too convA"
    echo "ask s-later convA"; echo "menu s-later convA"
  } | steps

  echo "== 8. An older copy put back, its seal Whozmove's own: a copy of each file kept while its switch was on, then"
  echo "   the switch turned off (s-gone's file taken away, s-less's saved again with Switch B alone) and the copy put"
  echo "   back; s-now's copy is the one Whozmove saved last. A restart: only s-now's counts"
  fresh
  { rows s-gone s-less s-now
    for s in s-gone s-less s-now; do echo "on $s convA"; done
    echo "on s-less procB"
  } | steps
  for s in s-gone s-less s-now; do cp -p "$D/$s.json" "$T/$s.json"; done
  { rows s-gone s-less; echo "off s-gone convA"; echo "off s-less convA"; } | steps
  echo "   (s-gone's file: $([ -f "$D/s-gone.json" ] && echo there || echo gone))"
  for s in s-gone s-less s-now; do cp -p "$T/$s.json" "$D/$s.json"; done
  echo "   (each put back with its seal: $(for s in s-gone s-less s-now; do
    xattr -p com.whozmove.seal "$D/$s.json" >/dev/null 2>&1 && echo y; done | grep -c y) of 3)"
  { rows s-gone s-less s-now
    for s in s-gone s-less s-now; do echo "ask $s convA"; echo "menu $s convA"; done
    echo "ask s-less procB"
    echo "on s-gone convA"
    echo "ask s-gone convA"
  } | steps
  said

  echo "== 9. The Keychain locked as Whozmove starts (at login, say): nothing is replaced, nothing counts, and a"
  echo "   switch is greyed; one turned off meanwhile has its file go at once. Whozmove quitting before the Keychain"
  echo "   unlocks is the limit its README names: the next run doesn't know, so the copy put back counts there"
  fresh
  mkdir -p "$H/kept"
  { rows s-wait; echo "on s-wait convA"; echo "on s-wait procB"; } | steps
  cp -p "$D/s-wait.json" "$H/kept/s-wait.json"
  run "keychain locked" >/dev/null
  { rows s-wait; echo key; echo "menu s-wait procB"; echo "ask s-wait procB"; echo "off s-wait convA"; echo entries; } \
    | steps
  echo "   (s-wait's file: $([ -f "$D/s-wait.json" ] && echo there || echo gone); the copy put back; unlocked; a restart)"
  cp -p "$H/kept/s-wait.json" "$D/s-wait.json"
  run "keychain unlocked" >/dev/null
  { rows s-wait; echo key; echo "ask s-wait convA"; } | steps
  echo "   (in one run: locked, taken away, the copy put back, then unlocked: it counts for nothing, then and after a"
  echo "   restart, and its row says another app changed it)"
  run "keychain locked" >/dev/null
  { rows s-wait
    echo key
    echo "off s-wait convA"
    echo "put s-wait"
    echo "ask s-wait convA"
    echo "keychain unlocked"
    echo look
    echo "ask s-wait convA"
  } | steps
  { rows s-wait; echo key; echo "ask s-wait convA"; echo "menu s-wait convA"; } | steps

  echo "== 10. The Keychain refusing as Whozmove saves: the key waits, and an untick still holds, the whole file going"
  echo "   with the session's other switch. Looked at again (a minute on), the entry can't be used, so the key in hand is"
  echo "   kept there again, the same key: the copy put back meanwhile counts as changed; and once more after the entry"
  echo "   is taken away"
  fresh
  mkdir -p "$H/kept"
  { rows s-lock; echo "on s-lock convA"; echo "on s-lock procB"; } | steps
  cp -p "$D/s-lock.json" "$H/kept/s-lock.json"
  { rows s-lock
    echo key
    echo "keychain refuse"
    echo "off s-lock convA"
    echo key
    echo "menu s-lock procB"
    echo "put s-lock"
    echo "ask s-lock procB"
    echo look
    echo "ask s-lock procB"
    echo "menu s-lock procB"
    echo "keychain gone"
    echo look
    echo "ask s-lock procB"
    echo entries
  } | steps
  echo "   (a restart)"
  { rows s-lock; echo key; echo "ask s-lock procB"; echo "menu s-lock procB"; } | steps
  said

} > "$T/out.txt"
compare "Sealed switches" tests/sealed.expected.txt "$(cat "$T/out.txt")" "${1:-}"
