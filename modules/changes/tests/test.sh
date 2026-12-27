#!/bin/bash
# The changes module's tests: when a checkout's changes are due a count for sample states (Whozmove --print-count-due,
# compared with count-due.expected.txt), and what Outgoing is sent for a checkout whose one commit not pushed is too big
# to show. What else the changes view is sent is tests/rows.sh's.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   modules/changes/tests/test.sh            run and compare
#   modules/changes/tests/test.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/../../.." || exit 1
. tests/sandboxed.sh "$@"
HERE=modules/changes/tests
. tests/lib.sh
T=$(throwaway changes) || exit 1
leave_nothing "$T"
. tests/compare.sh
APP=$(built_app "$T") || exit 1

out=$(
echo "== When a checkout's changes are due a count"
HOME="$T" "$APP" --print-count-due 2>&1
echo "== Outgoing, with one commit not pushed, too big to show: listed, and nothing to ask again"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t \
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
mkdir -p "$T/shop" "$T/.claude/sessions" && cd "$T/shop" && git init -q -b main && echo a > a.txt && git add . \
  && git commit -q -m first && git update-ref refs/remotes/origin/main HEAD
git config remote.origin.url "$T/nowhere"; git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
git config branch.main.remote origin; git config branch.main.merge refs/heads/main
python3 -I -c 'import sys
with open(sys.argv[1], "w") as f: f.writelines("price %d, a made-up line to fill it\n" % n for n in range(900000))' prices.txt
git add prices.txt && git commit -q -m "Bring in the price list"
pid=$(detached sleep 60)
printf '{"pid": %s, "sessionId": "s-shop", "cwd": "%s", "status": "idle", "kind": "interactive", "entrypoint": "cli"}\n' \
  "$pid" "$T/shop" > "$T/.claude/sessions/$pid.json"
HOME="$T" "$APP" --print-changes s-shop outgoing 2>/dev/null | python3 -I -c 'import json, sys
view = json.load(sys.stdin)
print(json.dumps({"commits": [{k: c.get(k) for k in ("subject", "files", "tooMuch")} for c in view.get("commits", [])],
                  "more": view.get("more"), "missing": view.get("missing"), "again": view.get("again", False)}, indent=2))'
)
compare "Changes" "$HERE/count-due.expected.txt" "$out" "${1:-}"
