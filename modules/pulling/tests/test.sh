#!/bin/bash
# The pulling module's tests: its plain functions case by case (Now's every reason and its way, Give to Whozmove's
# every state, a Mac's kind, what's kept checked), then the module in a made-up repo with a checkout worktree, with a
# made-up tracker, level, gear and routes (Whozmove --print-pulling, in throwaway homes; pulling.expected.txt): no
# group or marks without a levels module; Tickets from read, failing, signed out, picked after its before and after, a
# project another takes from already; Status; Now through each check to what it would start next, your labelled
# tickets read page by page past those with a conversation here, a folder in use, one with no Workspace, a folder not
# trusted, and its buttons (Show Usage, Turn On Usage Gear opening Settings); Give to Whozmove on yours, an unassigned
# one, Ana's, one labelled already (when it starts, or what it waits for), one not read, a press, a failed label and
# Try Again, and the line it leaves; what a new ticket is given, by the Jira project it's drafted in; what's kept
# (only you can read it, read back after a restart, a hand-made entry let go); and panel.log, which names no ticket's
# words. Then the page's part (page-cases.js, with macOS's jsc; page.expected.txt).
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   modules/pulling/tests/test.sh            run and compare
#   modules/pulling/tests/test.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/../../.." || exit 1
. tests/sandboxed.sh "$@"
HERE=modules/pulling/tests
. tests/lib.sh
T=$(throwaway pulling) || exit 1
leave_nothing "$T"
. tests/compare.sh
APP=$(built_app "$T") || exit 1
status=0

# A made-up repo, acme-shop, with a worktree for its checkout beside it. git here ignores your personal git settings.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$T/code"
git -C "$T/code" init -q -b main acme-shop
echo one > "$T/code/acme-shop/a.txt"
git -C "$T/code/acme-shop" add a.txt
git -C "$T/code/acme-shop" -c user.email=t@t -c user.name=t commit -q -m init
git -C "$T/code/acme-shop" worktree add -q -b checkout "$T/code/acme-shop-checkout" main
R="$T/code/acme-shop" C="$T/code/acme-shop-checkout"
home() {
  mkdir -p "$T/homes/$1"
  echo "$T/homes/$1"
}
# Claude Code's record of folders you trusted, made up: acme-shop trusted, so its worktrees are too.
trusting() {
  local h
  h=$(home "$1")
  printf '{"projects": {"%s": {"hasTrustDialogAccepted": true}}}\n' "$(cd "$R" && pwd -P)" > "$h/.claude.json"
  echo "$h"
}

out=$({
echo "== Plain functions"
HOME=$(home plain) "$APP" --print-pulling plain 2>&1
echo "== No levels module: no group, nothing given to new tickets, nothing offered on the card"
HOME=$(home none) "$APP" --print-pulling "$R" "$C" "levels none" "settings" "marks" "give-ask PAY-170" 2>&1
echo "== Tickets from: read only while its page is open; failing, then Try Again; signed out, with Sign In; picked"
echo "   after its before and after; Status; Now through each of its checks"
HOME=$(trusting settings) "$APP" --print-pulling "$R" "$C" "levels ask" "unseen" "fail" "settings" "now" \
  "press-now" "settings" "signout" "settings" "now" "press-now" "signin" "now" "press-now" \
  "confirm Sample|acme.example|PAY" "pick Sample|acme.example|PAY" "settings" "kept" "levels trusted" "gear off" \
  "settings" "gear unmeasured" "now" "gear none" "now" "press-now" "gear limit" "now" "gear full" "now" "gear room" \
  "now" "asked" "status 1" "settings" "kept" "marks" "marks WEB" "logged" 2>&1
echo "== Now's next ticket: past those with a conversation here; a folder in use, by one at work (Show It) or one that"
echo "   has ended with its ticket not done, never one whose ticket is done; one with no Workspace; a read that failed,"
echo "   then Try Again"
HOME=$(trusting next) "$APP" --print-pulling "$R" "$C" "levels trusted" "pick Sample|acme.example|PAY" "now" \
  "row s1 PAY-160" "relaunch" "now" "ended s2 PAY-150 checkout done" "relaunch" "now" "ended s3 PAY-151 checkout" \
  "relaunch" "now" "row s4 PAY-152 checkout" "relaunch" "now" "row s5 PAY-161" "relaunch" "now" "noread" "relaunch" \
  "now" "press-now" "now" "asked" "logged" 2>&1
echo "== A folder Claude Code hasn't trusted: said, with New Conversation There"
HOME=$(home untrusted) "$APP" --print-pulling "$R" "$C" "levels trusted" "pick Sample|acme.example|PAY" "now" 2>&1
echo "== Another project takes tickets from PAY already: it can't be picked here, and says which"
HOME=$(home taken) "$APP" --print-pulling "$C" "$R" "levels trusted" "pick Sample|acme.example|PAY" 2>&1 >/dev/null
HOME=$(home taken) "$APP" --print-pulling "$R" "$C" "levels trusted" "settings" "pick Sample|acme.example|PAY" \
  "kept" 2>&1
echo "== Give to Whozmove: each ticket's state, a press, a failed label and Try Again, and the line it leaves"
HOME=$(home give) "$APP" --print-pulling "$R" "$C" "levels trusted" "pick Sample|acme.example|PAY" \
  "give-ask PAY-170" "give-ask PAY-171" "give-ask PAY-172" "give-ask PAY-173" "give-ask PAY-999" \
  "give-press PAY-999 ask" "give-ask WEB-5" "readonly" "give PAY-170" "give-press PAY-170 signIn" "give PAY-170" \
  "notices" "fail" "give PAY-171" "give PAY-171" "give PAY-172" "asked" "give-ask WEB-6" "levels ask" \
  "give-ask PAY-173" "kim" "give-ask PAY-170" "logged" 2>&1
echo "== What's kept, read back after a restart, and an entry made by hand let go"
HOME=$(home kept) "$APP" --print-pulling "$R" "$C" "levels trusted" "pick Sample|acme.example|PAY" "status 1" "kept" \
  "hand" "relaunch" "kept" "settings" "pick none" "kept" 2>&1
} | sed -E -e "s|$T|T|g" -e "s|${T#/private}|T|g" -e 's/Mac mini \([0-9a-f]{4}\)/Mac mini (its id)/g')
compare "Pulling" "$HERE/pulling.expected.txt" "$out" "${1:-}" || status=1

page=$(page_cases "$HERE/page-cases.js") || { echo "$page"; exit 1; }
compare "Pulling's page" "$HERE/page.expected.txt" "$page" "${1:-}" || status=1
exit $status
