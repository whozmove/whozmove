#!/bin/bash
# The Terminal module's tests: how Terminal's answers are read to find the window holding a session's tab, whether keys
# may go in for each way Terminal's keyboard can stand (its Settings, a question, Find, the Dock, no Accessibility),
# each key and a text as they'd be posted, and the scripts that bring a window forward, only by a plain number (Whozmove
# --print-terminal-typing, compared with typing.expected.txt); and how a session's process is found in its tab, walked
# once and then kept, and walked again once the tab's first process has ended (Whozmove --print-terminal-walk, compared
# with walk.expected.txt). Nothing is sent to Terminal, so it needn't be running.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   modules/terminal-app/tests/test.sh            run and compare
#   modules/terminal-app/tests/test.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/../../.." || exit 1
. tests/sandboxed.sh "$@"
HERE=modules/terminal-app/tests
. tests/lib.sh
T=$(throwaway terminal-app) || exit 1
leave_nothing "$T"
. tests/compare.sh
APP=$(built_app "$T") || exit 1

# A /compact with its focus: quotes, a backslash, a tab, an Escape with "[Z" after it (a Shift+Tab, if it were
# pressed), a line break, an accented letter, a character beyond the first 65,536 (two UTF-16 units, never parted), and
# long enough to take several pieces.
text=$'/compact keep the "draft" plan,\tnot C:\\old\e[Z\nthe café 🧪 and the rest of what it says'
out=$(HOME="$T" "$APP" --print-terminal-typing /dev/ttys012 "$text" 2>&1)
compare "Terminal's typing" "$HERE/typing.expected.txt" "$out" "${1:-}" || status=1

# How a session's process is found in its tab, kept rather than walked again each time Terminal's tab is looked at,
# with this script standing for Terminal: its child for the tab's first process (Terminal's `login`), which ends once
# the print run has looked twice (it makes a file then; 20 seconds at most), and that one's own child for the session's
# `claude`, which then carries on outside it, so it's found in none (walk.expected.txt). Both are stopped as the test
# ends.
sh -c 'sleep 30 & echo $! > "$1"; i=0; while [ ! -e "$2" ] && [ $i -lt 200 ]; do sleep 0.1; i=$((i+1)); done' \
  _ "$T/claude.pid" "$T/looked" &
first=$!
echo "$first" >> "$T/pids"
for _ in $(seq 50); do [ -s "$T/claude.pid" ] && break; sleep 0.1; done
claude=$(cat "$T/claude.pid")
[ -n "$claude" ] && echo "$claude" >> "$T/pids"
out=$(HOME="$T" "$APP" --print-terminal-walk $$ "$first" "$claude" "$T/looked" 2>&1)
compare "Terminal's sessions found" "$HERE/walk.expected.txt" "$out" "${1:-}" || status=1
exit ${status:-0}
