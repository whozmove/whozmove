#!/bin/bash
# The starts module's tests: what sample starts would run, a terminal tab's command and Claude Desktop's link
# (Whozmove --print-starts, compared with starts.expected.txt), worktrees checked and made in a sample repo, or refused
# without Apple's developer tools (Whozmove --print-worktrees, compared with worktrees.expected.txt), a session's ask
# for a new tab shown on its row, opened at a press through stand-in terminals and a stand-in agent, refused, and who
# asked for each tab kept, read back and forgotten (Whozmove --print-open-tab, compared with opens.expected.txt),
# `ask-panel.sh open-tab` against a stand-in panel, and what it turns away before it asks (asks.expected.txt), and the
# page's part (page-cases.js, run with macOS's jsc in UTC, compared with page.expected.txt).
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   modules/starts/tests/test.sh            run and compare
#   modules/starts/tests/test.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/../../.." || exit 1
. tests/sandboxed.sh "$@"
HERE=modules/starts/tests
. tests/lib.sh
T=$(throwaway starts) || exit 1
S=$(throwaway --short st) || { rm -rf "$T"; exit 1; }
leave_nothing "$T" "$S"
. tests/compare.sh
APP=$(built_app "$T") || exit 1

status=0
# The words of a terminal start go in a file in the home folder's Whozmove folder, which the command names. The sample
# home is under /private/var; macOS also gives paths there as /var, so both spellings become T.
out=$({
echo "== New conversations: the command a terminal start runs in its tab, and Claude Desktop's link"
HOME="$T" "$APP" --print-starts | in_minutes
} 2>&1 | sed -e "s|$T|T|g" -e "s|${T#/private}|T|g")
compare Starts "$HERE/starts.expected.txt" "$out" "${1:-}" || status=1

# A sample repo for worktrees: a branch checked out nowhere (release), one taken by name only (taken), a folder in the
# way where Claude Code puts its own, a folder outside any repo, and an empty developer folder, which makes Apple's
# developer tools look missing (DEVELOPER_DIR, which xcode-select names). git here ignores your personal git settings
# (signing, hooks, …).
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
git -C "$T" init -q -b main shop
echo one > "$T/shop/a.txt"
git -C "$T/shop" add a.txt
git -C "$T/shop" -c user.email=t@t -c user.name=t commit -q -m init
git -C "$T/shop" branch taken
git -C "$T/shop" branch release
mkdir -p "$T/shop-worktrees/in-the-way" "$T/plain" "$T/no-tools"
out=$({
echo "== Worktrees: what a repo has (its own folder, its worktrees, its branches with no folder), and whether each target"
echo "   can have one (a new branch's name, name:base for another base, +branch for a branch that's there), or why not"
HOME="$T" "$APP" --print-worktrees "$T/shop" fix-login taken in-the-way -dash-first feat/slash two..dots fix-2:release \
  fix-3:nope +release +nope +main | in_minutes
HOME="$T" "$APP" --print-worktrees "$T/plain" fix-login | in_minutes
echo "== Without Apple's developer tools, no worktree is made: git would offer to install them instead"
DEVELOPER_DIR="$T/no-tools" HOME="$T" "$APP" --print-worktrees "$T/shop" fix-login | in_minutes
echo "== Making them: a new branch following the base branch, one following release, and a worktree for release itself;"
echo "   then the repo lists them, and the names are taken"
HOME="$T" "$APP" --print-worktrees --make "$T/shop" fix-login fix-2:release +release | in_minutes
echo "fix-login follows: $(git -C "$T/shop-worktrees/fix-login" rev-parse --abbrev-ref '@{u}')"
echo "fix-2 follows: $(git -C "$T/shop-worktrees/fix-2" rev-parse --abbrev-ref '@{u}')"
echo "release is on: $(git -C "$T/shop-worktrees/release" branch --show-current)"
echo "the repo's own folder is still on: $(git -C "$T/shop" branch --show-current)"
echo "and has nothing new in it: [$(git -C "$T/shop" status --short)]"
HOME="$T" "$APP" --print-worktrees --make "$T/shop" fix-login +release | in_minutes
} 2>&1 | sed -e "s|$T|T|g" -e "s|${T#/private}|T|g")
compare Worktrees "$HERE/worktrees.expected.txt" "$out" "${1:-}" || status=1

# A session's ask for a new tab, each run in a home of its own, with made-up projects, stand-in terminals that open no
# tab and a stand-in agent that runs nothing.
home() {
  mkdir -p "$T/opens/$1"
  echo "$T/opens/$1"
}
NEW=00000000-0000-4000-8000-000000000001
out=$({
  echo "## an ask shown on its row, opened with Open in the asking session's own terminal, its words kept for the tab"
  echo "## until its session is listed, and which session asked for it kept"
  HOME=$(home first) "$APP" --print-open-tab "row s1 repo" "trusted main" "ask s1 fix -" "rows" "open s1" "rows" "tabs" \
    "words" "kept" "listed 1" "rows" "words" "logged"
  echo "## a folder its agent isn't trusted in yet: Trust Folder and Open trusts it as it opens; Open on that card counts"
  echo "## for nothing"
  HOME=$(home trust) "$APP" --print-open-tab "row s2 tree" "ask s2 docs main" "rows" "wrong s2" "rows" "trust s2" "rows" \
    "tabs" "kept" "logged"
  echo "## asked again: the new ask takes the waiting one's place, and a press for the one before counts for nothing;"
  echo "## then Not Now"
  HOME=$(home again) "$APP" --print-open-tab "row s1 repo" "trusted main" "ask s1 fix -" "later 5" "ask s1 docs src" \
    "rows" "stale s1" "rows" "notnow s1" "rows" "tabs" "kept" "logged"
  echo "## the tab can't open: the card says why, with Try Again, which opens it"
  HOME=$(home fails) "$APP" --print-open-tab "row s1 repo" "trusted main" "tab-fails" "ask s1 fix -" "open s1" "rows" \
    "words" "tab-works" "open s1" "rows" "tabs" "kept" "logged"
  echo "## the agent can't record the trust: the card says why, and Try Again trusts the folder and opens it"
  HOME=$(home locked) "$APP" --print-open-tab "row s1 repo" "lock-trust" "ask s1 fix -" "trust s1" "rows" \
    "unlock-trust" "trust s1" "rows" "tabs" "logged"
  echo "## while it opens: the card says so, a second press does nothing, and an ask again is refused"
  HOME=$(home opening) "$APP" --print-open-tab "row s1 repo" "trusted main" "tab-holds" "ask s1 fix -" "open s1" "rows" \
    "open s1" "ask s1 docs -" "tab-answers" "rows" "tabs" "logged"
  echo "## Not Now while it opens gives that tab up: the card goes, and if the tab opens after all nothing is kept"
  HOME=$(home giveup) "$APP" --print-open-tab "row s1 repo" "trusted main" "tab-holds" "ask s1 fix -" "open s1" "rows" \
    "notnow s1" "rows" "tab-answers" "listed 1" "rows" "tabs" "words" "kept" "logged"
  echo "## the folder is checked again at the press: one swapped for a link out of the repo after it was asked is never"
  echo "## opened, and the card says so with Not Now alone"
  HOME=$(home swapped) "$APP" --print-open-tab "row s1 repo" "trusted main" "ask s1 fix src" "swap src" "rows" "open s1" \
    "rows" "open s1" "tabs" "words" "kept" "notnow s1" "rows" "logged"
  echo "## …and nothing is trusted either, on a card that trusts the folder (its full path shown, the home folder as ~)"
  HOME=$(home swaptrust) "$APP" --print-open-tab "row s2 tree" "ask s2 docs treesrc" "rows" "swap treesrc" "trust s2" \
    "rows" "tabs" "words" "kept" "logged"
  echo "## …and for a session's own folder"
  HOME=$(home swapown) "$APP" --print-open-tab "row s2 tree" "trusted tree" "ask s2 docs -" "swap treesrc" "open s2" \
    "rows" "tabs" "words" "kept" "logged"
  echo "## where it opens: the asking session's terminal when Whozmove opens tabs there, else the one picked for new"
  echo "## conversations; with neither, none, and the card says so at a press"
  HOME=$(home where) "$APP" --print-open-tab "row s1 repo" "row s3 repo" "runs-in s3 app" "row s4 repo" "runs-in s4 none" \
    "row s5 repo" "trusted main" "ask s1 fix -" "ask s3 fix -" "ask s4 fix -" "terminals picked" "ask s5 fix -" \
    "terminals none" "ask s1 docs -" "rows" "open s3" "rows" "terminals both" "open s3" "rows" "tabs" "logged"
  echo "## the folders a session may name: inside its repo or its worktrees, from either; words longer than a start"
  echo "## carries, clipped as its are"
  HOME=$(home folders) "$APP" --print-open-tab "row s1 repo" "row s2 tree" "row s3 plain" "ask s1 fix tree" \
    "ask s2 fix main" "ask s3 fix scratch" "rows" "ask s1 fix treesrc" "ask s2 fix src" "ask s1 huge -" "rows" "logged"
  echo "## refused: no words, words that start with -, / or !, a folder outside its repo, not there, or a link out of it,"
  echo "## a session with no folder, and one that has ended"
  HOME=$(home refused) "$APP" --print-open-tab "row s1 repo" "row s3 plain" "row s4 none" "ask s1 blank -" \
    "ask s1 bad64 -" "ask s1 dash -" "ask s1 slash -" "ask s1 bang -" "ask s1 fix api" "ask s1 fix missing" \
    "ask s1 fix link" "ask s1 fix scratch" "ask s3 fix main" \
    "ask s4 fix -" "ask s4 fix main" "ended s1" "ask s1 fix -" "rows" "logged"
  echo "## its session ends, or its row goes: its card goes with it"
  HOME=$(home ended) "$APP" --print-open-tab "row s1 repo" "row s2 repo" "trusted main" "ask s1 fix -" "ask s2 docs -" \
    "ended s1" "gone s2" "rows" "logged"
  echo "## who asked for it: on its row while it runs and while it's listed once ended, read back after a restart, and"
  echo "## forgotten 3 days after it was last seen"
  HOME=$(home record) "$APP" --print-open-tab "row s1 repo" "trusted main" "ask s1 fix -" "open s1" "listed 1" "rows" \
    "ended $NEW" "later 86400" "rows" "relaunch" "rows" "gone $NEW" "later 259000" "rows" "kept" "later 1000" "rows" \
    "kept" "logged"
  echo "## a record that isn't one is left out as it's read, and names no row"
  HOME=$(home bad) "$APP" --print-open-tab "row s1 repo" "trusted main" "ask s1 fix -" "open s1" "bad named" "bad id" \
    "bad self" "bad folder" "bad json" "relaunch" "listed 1" "listed 99" "rows" "logged"
  echo "## the plain functions"
  HOME=$(home cases) "$APP" --print-open-tab "cases"
  echo "## and every run's panel.log"
  for each in first trust again fails locked opening giveup swapped swaptrust swapown where folders refused ended record bad; do
    printf '%s: ' "$each"
    HOME="$T/opens/$each" "$APP" --print-open-tab "log" 2>&1 | tail -1
  done
} 2>&1 | sed -e "s|$T|T|g" -e "s|${T#/private}|T|g")
compare "Opening a tab" "$HERE/opens.expected.txt" "$out" "${1:-}" || status=1

# `ask-panel.sh open-tab` against a stand-in panel that answers each ask with the next of its lines: what it sends, and
# what it turns away before it asks.
cat > "$T/panel.py" <<'PY'
import base64, json, socket, sys
path, lines = sys.argv[1], sys.argv[2:]
server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
server.bind(path)
server.listen(1)
server.settimeout(10)
for line in lines:
    client, _ = server.accept()
    asked = json.loads(client.recv(65536).decode().strip())
    words = base64.b64decode(asked.pop("words64", "")).decode()
    print("   asked: " + json.dumps(asked) + ", its words: " + json.dumps(words), flush=True)
    client.sendall((line + "\n").encode())
    client.close()
server.close()
PY
SOCKETS=$(sockets_refused "$S")
if [ -n "$SOCKETS" ]; then
  echo "open's asks: couldn't run here, as $SOCKETS"
  status=1
else
  mkdir -p "$T/asks/acme-web/src" "$T/asks/with\"quote"
  asks() {
    local words=$1
    shift
    python3 "$T/panel.py" "$S/p.sock" "$1" &
    for _ in $(seq 1 50); do [ -S "$S/p.sock" ] && break; sleep 0.1; done
    shift
    printf '%s' "$words" | WHOZMOVE_ASK_SOCKET="$S/p.sock" app/ask-panel.sh open-tab "$@"
    echo "exit=$?"
    wait
    rm -f "$S/p.sock"
  }
  refused() {
    local words=$1
    shift
    printf '%s' "$words" | WHOZMOVE_ASK_SOCKET="$S/gone.sock" app/ask-panel.sh open-tab "$@"
    echo "exit=$?"
  }
  long=$(python3 -c 'print("Check it. " * 1300)')
  out=$({
    echo "== Shown, in its own folder"
    asks "$(printf 'Fix the login loop on PAY-142,\nthen run npm test.')" \
      "shown on your row for the user's Open: a new tab in Ghostty, in acme-web, with your words as its first message."
    echo "== Shown, in a folder it names, as its real path"
    asks "Write the release notes." "shown on your row for the user's Open: a new tab in Ghostty, in src." \
      --folder "$T/asks/acme-web/../acme-web/src"
    echo "== Refused by the panel"
    asks "Write the release notes." "refused: there's no terminal on this Mac that Whozmove opens tabs in"
    echo "== Turned away before it asks: no words, a folder that isn't there, or with a quote, a flag it doesn't take,"
    echo "   --folder with nothing after it, and words longer than one ask carries"
    refused "  "
    refused "Write the release notes." --folder "$T/asks/not-here"
    refused "Write the release notes." --folder "$T/asks/with\"quote"
    refused "Write the release notes." --here
    refused "Write the release notes." --folder
    refused "Write the release notes." --folder "$T/asks/acme-web" more
    refused "$long"
  } 2>&1 | sed -e "s|$S|S|g" -e "s|$T|T|g" -e "s|${T#/private}|T|g")
  compare "open's asks" "$HERE/asks.expected.txt" "$out" "${1:-}" || status=1
fi

page=$(page_cases "$HERE/page-cases.js") || { echo "$page"; exit 1; }
compare "Starts' page" "$HERE/page.expected.txt" "$page" "${1:-}" || status=1
exit $status
