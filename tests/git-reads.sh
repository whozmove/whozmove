#!/bin/bash
# Whozmove's own git reads run nothing a project names (app/shared/GitReads.h): sample checkouts whose git settings name
# programs that only leave a mark, read by plain git first, to show each one does run, then by Whozmove's own runs (the
# rows, the changes view, Storage's map, Clean up, Keys with each Betterleaks a build or the next one carries, and a side
# question's git), after which there's no mark. And what those reads say: Git LFS files as Git LFS itself would have
# them, a submodule's changes, and a checkout git can't read whole said to be so. The same with the newest git on this
# Mac, where that isn't the developer tools' (NEW_GIT names another), as a newer one takes programs from more settings;
# and that each git's own list of its settings has none naming a program that isn't known here. Compared with
# tests/git-reads.expected.txt.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   tests/git-reads.sh            run and compare
#   tests/git-reads.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/.." || exit 1
. tests/sandboxed.sh "$@"
. tests/lib.sh
. tests/compare.sh
T=$(throwaway git-reads) || exit 1
leave_nothing "$T"
APP=$(built_app "$T") || exit 1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t \
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
G=$(/usr/bin/xcode-select -p)/usr/bin/git
H=$T/home C=$T/home/code M=$T/marks
# The newest git here: NEW_GIT, else Homebrew's, else the developer tools' own.
newest=$G
for git in "${NEW_GIT:-}" /opt/homebrew/bin/git /usr/local/bin/git; do [ -x "$git" ] && newest=$git && break; done
# Whether it's a version (major minor) or later.
newer() { "$newest" --version | awk -v major="$1" -v minor="$2" '{ split($3, v, ".")
  exit !(v[1] > major || (v[1] == major && v[2] >= minor)) }'; }
mkdir -p "$C" "$M"

# A program that leaves its name as a mark, with the read that ran it ($READ, or Keys, whose Betterleaks is given an
# environment of its own), then does what a real one would, so none keeps git from reaching the next.
program() {
  printf '#!/bin/sh\necho "${READ:-Keys}: %s" >> "%s/ran"\n%s\n' "$1" "$M" "$2" > "$M/$1"; chmod +x "$M/$1"; }
for name in clean info equals include worktree-own submodule nested joined linked spaced tilde return other-git; do program $name 'exec cat'; done
program conversion 'exec cat "$1"'
for name in external driver submodule-external hook named-hook; do program $name 'exit 0'; done
for name in process fsmonitor signature remote ssh lfs protocol; do program $name 'exit 1'; done
# What a read ran, by its name.
marks() { grep "^$1: " "$M/ran" 2>/dev/null | sed 's/.*: //' | sort -u | tr '\n' ' ' | grep . || echo nothing; }
# A file with another date and the same contents, which git has to look inside to tell.
touched() { touch -t 203001011200 "$@"; }
# A new checkout, and its first commit as GitHub's copy of its branch.
new() { mkdir -p "$1" && cd "$1" && "$G" init -q -b main; }
first() {
  "$G" add . 2>/dev/null; "$G" commit -q -m first; "$G" update-ref refs/remotes/origin/main HEAD
  "$G" config remote.origin.url "$T/nowhere"; "$G" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
  "$G" config branch.main.remote origin; "$G" config branch.main.merge refs/heads/main
}

# A key made up here, in a provider's own shape.
key=$(python3 -I -c 'import random, string, zlib
r, chars = random.Random(5), string.ascii_letters + string.digits
body = "".join(r.choice(chars) for _ in range(30))
crc, digits, end = zlib.crc32(body.encode()), string.digits + string.ascii_uppercase + string.ascii_lowercase, ""
for _ in range(6): crc, end = crc // 62, digits[crc % 62] + end
print("gh" + "p_" + body + end)')

( # Filters: set in the checkout, by a process, for a name with an = in it, for files only info/attributes names, in a
  # file the settings include, and in a linked worktree's own settings.
  new "$C/filters" && "$G" config extensions.worktreeConfig true
  printf '*.a filter=clean\n*.z filter=process\n*.e filter=eq=name\n*.n filter=included\n*.w filter=own\n' > .gitattributes
  for kind in a z e n w i; do echo one > one.$kind; echo two > two.$kind; done
  first; echo x > new.txt; "$G" add .; "$G" commit -q -m second
  "$G" worktree add -q "$C/filters-side" -b side
  "$G" config filter.clean.clean "$M/clean"; "$G" config filter.process.process "$M/process"
  printf '[filter "eq=name"]\n\tclean = %s\n[include]\n\tpath = ../settings\n' "$M/equals" >> .git/config
  printf '[filter "included"]\n\tclean = %s\n' "$M/include" > settings
  echo '*.i filter=info' > .git/info/attributes; "$G" config filter.info.clean "$M/info"
  "$G" -C "$C/filters-side" config --worktree filter.own.clean "$M/worktree-own"
  "$G" config core.fsmonitor "$M/fsmonitor"
  for folder in "$C/filters" "$C/filters-side"; do
    cd "$folder" && touched one.*; for kind in a z e n w i; do echo more >> two.$kind; done; done )
( # A submodule, and a repo inside that .gitmodules doesn't name, each with settings of its own.
  new "$C/inside"
  for repo in lib nested; do
    ( new "$C/inside/$repo"; echo '*.s filter=own' > .gitattributes; echo s > s.s; echo p > plain.txt
      "$G" add .; "$G" commit -q -m inside ); done
  printf '[submodule "lib"]\n\tpath = lib\n\turl = ./lib\n' > .gitmodules
  first; echo x > new.txt; "$G" add new.txt; "$G" commit -q -m second; "$G" config diff.submodule diff
  "$G" -C lib config filter.own.clean "$M/submodule"; "$G" -C nested config filter.own.clean "$M/nested"
  for repo in lib nested; do "$G" -C $repo config diff.external "$M/submodule-external"
    touched $repo/s.s; echo more >> $repo/plain.txt; done )
( # Filters whose names start with a character that joins the one before it.
  new "$C/names"; at=0
  for character in $'\xcc\x81' $'\xef\xb8\x8f'; do
    at=$((at + 1)); printf '*.%s filter=%sx.y\n' $at "$character" >> .gitattributes; echo one > one.$at
    printf '[filter "%sx.y"]\n\tclean = %s\n' "$character" "$M/joined" >> "$T/joined"; done
  first; cat "$T/joined" >> .git/config; touched one.* )
# A checkout with a repo inside it, in a way git reads and a path's own rules might not: its HEAD a link to a packed
# branch, its git folder's name ending in a space, that folder under one named ~, and the checkout's own name ending in
# a carriage return. And one whose repo inside has gone, which git leaves out.
holding() { # its folder, and the program the repo inside names
  new "$1"; ( new "$1/lib"; echo '*.s filter=own' > .gitattributes; echo s > s.s; "$G" add .; "$G" commit -q -m inside )
  first; "$G" -C lib config filter.own.clean "$M/$2"; touched lib/s.s; }
( holding "$C/linked" linked; "$G" -C lib pack-refs --all; rm lib/.git/HEAD; ln -s refs/heads/main lib/.git/HEAD )
( holding "$C/spaced" spaced; mv lib/.git "$C/spaced-own "; printf 'gitdir: ../../spaced-own \n' > lib/.git )
( holding "$C/tilde" tilde; mkdir lib/~; mv lib/.git lib/~/own; printf 'gitdir: ~/own\n' > lib/.git )
mkdir "$C/return"; ( holding "$C/return/a"$'\r' return )
( holding "$C/emptied" nested; rm -rf lib; mkdir lib; echo more >> .gitattributes )
( # A hook set by name, which git runs from 2.54 on, as a diff notes what it found in the index; and a filter in a file
  # only a git from 2.55 on includes.
  holding "$C/later" submodule; echo a > same.txt; "$G" add same.txt; echo '*.o filter=other' >> .gitattributes
  echo o > one.o; "$G" add .; "$G" commit -q -m second; "$G" -C lib config --remove-section filter.own
  "$G" config hook.mine.event post-index-change; "$G" config hook.mine.command "$M/named-hook"
  printf '[filter "other"]\n\tclean = %s\n' "$M/other-git" > "$T/later-settings"
  printf '[includeIf "worktree:%s"]\n\tpath = %s\n' "$C/later" "$T/later-settings" >> .git/config
  touched same.txt one.o lib/s.s )
( # What a diff, a log or a blame may run, with a commit not pushed that holds a key (made up here) and is signed.
  new "$C/diffs"; printf '*.t diff=convert\n*.x diff=driver\n' > .gitattributes
  echo a > a.t; echo a > a.x; echo a > plain.txt; echo a > same.txt; first
  echo "token = $key" > key.t; echo b >> a.t; echo b >> a.x; "$G" add .; "$G" commit -q -m second
  { "$G" cat-file commit HEAD | sed '/^$/,$d'
    printf 'gpgsig -----BEGIN PGP SIGNATURE-----\n \n aGVsbG8=\n -----END PGP SIGNATURE-----\n\nsecond\n'
  } > "$T/signed"
  "$G" update-ref refs/heads/main "$("$G" hash-object -t commit -w "$T/signed")"
  "$G" config diff.convert.textconv "$M/conversion"; "$G" config diff.driver.command "$M/driver"
  "$G" config diff.external "$M/external"; "$G" config log.showSignature true; "$G" config gpg.program "$M/signature"
  mkdir "$M/hooks"; cp "$M/hook" "$M/hooks/post-index-change"; "$G" config core.hooksPath "$M/hooks"
  for file in a.t a.x plain.txt; do echo c >> $file; done; touched same.txt )
( # A checkout with no commit yet, whose new file holds the key.
  new "$C/fresh"; echo "token = $key" > key.txt; "$G" add . )
( # A checkout without all its files' contents, whose remotes name programs, each by a protocol it allows itself.
  new "$C/partial"; echo one > a.txt; first; echo two > a.txt; "$G" add .; "$G" commit -q -m second
  blob=$("$G" rev-parse HEAD:a.txt); rm -f ".git/objects/${blob:0:2}/${blob:2}"
  "$G" config core.repositoryformatversion 1; "$G" config extensions.partialClone origin
  "$G" config remote.origin.promisor true; "$G" config remote.origin.url "ext::$M/remote"
  "$G" config remote.second.promisor true; "$G" config remote.second.url ssh://nowhere.invalid/x
  "$G" config protocol.ext.allow always; "$G" config protocol.ssh.allow always
  "$G" config core.sshCommand "$M/ssh"; echo three >> a.txt
  # A copy whose remote and alias take the name none, which an older git, asking each protocol by name, might run.
  cp -R "$C/partial" "$T/none"; cd "$T/none"; "$G" config remote.origin.url none::x
  "$G" config alias.remote-none "!$M/protocol"; "$G" config --remove-section remote.second )
( # Git LFS's files: one only touched, one edited, one that's still a pointer, and an empty one, whose pointers are
  # made here by macOS's own shasum.
  new "$C/lfs"; echo '*.bin filter=lfs diff=lfs merge=lfs -text' > .gitattributes
  pointer() { printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%s\nsize %s\n' \
    "$(shasum -a 256 "$1" | cut -d' ' -f1)" "$(stat -f %z "$1")"; }
  for name in touched edited; do printf "$name%.0s" $(seq 1 20000) > "$T/$name"; pointer "$T/$name" > $name.bin; done
  pointer "$T/signed" > pointer.bin; : > empty.bin
  first
  for name in touched edited; do cp "$T/$name" $name.bin; done; printf x >> edited.bin
  touched touched.bin pointer.bin empty.bin
  pointer edited.bin | sed 's/^/+/' | tail -2 > "$T/lfs-wanted"
  "$G" config filter.lfs.process "$M/lfs"; "$G" config filter.lfs.clean "$M/lfs"; "$G" config filter.lfs.required true )

all="filters filters-side inside emptied diffs partial lfs"
# Only what they run is looked at: their sessions are in a home of their own, as each view reads every session's checkout.
odd="names linked spaced tilde return later"
# Each one's folder, by its name here.
folder() { if [ "$1" = return ]; then printf '%s/return/a\r' "$C"; else printf '%s/%s' "$C" "$1"; fi; }
# A session in each, idle, from a stand-in process; each of the others' in a home of its own too, for its view alone.
mkdir -p "$H/.claude/sessions" "$T/odd/.claude/sessions"
for name in $all $odd; do
  case " $odd " in *" $name "*) home=$T/odd ;; *) home=$H ;; esac
  pid=$(detached sleep 600)
  python3 -I -c 'import json, sys
print(json.dumps({"pid": int(sys.argv[1]), "sessionId": "s-" + sys.argv[2], "cwd": sys.argv[3], "status": "idle",
                  "kind": "interactive", "entrypoint": "cli"}))' "$pid" "$name" "$(folder "$name")" \
    > "$home/.claude/sessions/$pid.json"
  mkdir -p "$T/only-$name/.claude/sessions"; cp "$home/.claude/sessions/$pid.json" "$T/only-$name/.claude/sessions/"
done
echo '{}' > "$T/nobody.json"
run() { HOME="$H" "$APP" "$@" 2>/dev/null; }
for which in build next; do tools/betterleaks.sh --$which "$T/$which" > /dev/null || exit 1; done

# Each read by itself, several at once, as each only reads and says its own name in its marks.
rm -f "$M/ran"
reads() {
  case $1 in
    plain) for command in status diff "log -p" "blame a.t"; do
        READ=plain "$G" -C "$(folder "$2")" $command < /dev/null > /dev/null 2>&1; done ;;
    rows) READ=rows run --print-rows > /dev/null; READ=rows H=$T/odd run --print-rows > /dev/null ;;
    odd) READ=changes H=$T/odd run --print-changes s-names unstaged > /dev/null ;;
    changes) for tab in unstaged outgoing; do
        READ=changes H=$T/only-$2 run --print-changes "s-$2" $tab > "$T/$2-$tab.json"; done ;;
    map) READ=map run --print-map "$T/nobody.json" > /dev/null ;;
    cleanup) READ=cleanup run --print-cleanup "$T/nobody.json" "$C/filters" "$C/inside" > /dev/null ;;
    keys) mkdir -p "$T/keys-$2"; HOME="$T/keys-$2" "$APP" --print-keys --full-disk-access "$T/$2/betterleaks" \
        "$C/filters" "$C/inside" "$C/names" "$C/linked" "$C/spaced" "$C/tilde" "$C/return/a"$'\r' \
        "$C/diffs" "$C/fresh" "$C/partial" > "$T/keys-$2.json" 2>/dev/null ;;
    aside) run --print-aside --environment "$(folder "$2")" > "$T/aside-$2.json"
      python3 -I -c 'import json, subprocess, sys
env = dict(json.load(open(sys.argv[3])), READ="aside")
for command in (["status"], ["diff", "--no-ext-diff", "--no-textconv"], ["log", "-p", "--no-ext-diff", "--no-textconv"]):
    subprocess.run([sys.argv[1]] + command, cwd=sys.argv[2], env=env, stdin=subprocess.DEVNULL,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)' "$G" "$(folder "$2")" "$T/aside-$2.json" ;;
  esac
}
export -f reads run folder; export APP G H C T M
{ for name in $all; do echo "changes $name"; done; for name in $all $odd; do echo "aside $name"; done
  printf '%s\n' rows odd map cleanup "keys build" "keys next"; } | xargs -L 1 -P 4 bash -c 'reads "$@"' reads
# The same reads with the newest git as the developer tools', and a side question's with it first on the PATH it has.
mkdir -p "$T/newest/usr/bin" "$T/newest-first"
for folder in newest/usr/bin newest-first; do
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$newest" > "$T/$folder/git"; chmod +x "$T/$folder/git"; done
# Each read of them comes after their dates have moved again: a diff before it noted them, and leaves none to look at.
day=1
afresh() { day=$((day + 1)); touch -t "$(printf '203002%02d1200' $day)" "$C/later/same.txt" "$C/later/one.o" \
  "$C/later/lib/s.s"; }
# A side question's git, as its PATH finds it, with the settings it's given; or another first on that PATH.
as_given() {
  python3 -I -c 'import json, shutil, subprocess, sys
env = dict(json.load(open(sys.argv[2])), READ=sys.argv[3])
if sys.argv[4:]: env["PATH"] = sys.argv[4] + ":" + env["PATH"]
for command in (["status"], ["diff", "--no-ext-diff", "--no-textconv"]):
    subprocess.run([shutil.which("git", path=env["PATH"])] + command, cwd=sys.argv[1], env=env,
                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)' "$@"; }
with_newest() {
  afresh
  DEVELOPER_DIR="$T/newest" READ=newest H=$T/odd run --print-changes s-later unstaged > /dev/null
  DEVELOPER_DIR="$T/newest" READ=newest H=$H run --print-map "$T/nobody.json" > /dev/null
  for name in later filters inside; do
    afresh
    PATH="$T/newest-first:$PATH" run --print-aside --environment "$C/$name" > "$T/first.json"
    [ "$name" = later ] && cp "$T/first.json" "$T/later.json"
    as_given "$C/$name" "$T/first.json" first; done
  afresh; as_given "$C/later" "$T/later.json" instead "$T/newest-first"
}
with_newest
for command in status diff; do afresh; READ=plain-newest "$newest" -C "$C/later" $command > /dev/null 2>&1; done
# What it should have run there, by its version, so a case that no longer bites is seen.
expected=; newer 2 54 && expected="named-hook "; newer 2 55 && expected="named-hook other-git "
[ "$(marks plain-newest | tr ' ' '\n' | grep -xE 'named-hook|other-git' | tr '\n' ' ')" = "$expected" ] ||
  echo "plain $("$newest" --version) ran $(marks plain-newest), not $expected"
newer 2 55 || echo "tests/git-reads.sh: the newest git here is $("$newest" --version | cut -d' ' -f3): hooks set by name" \
  "need 2.54, and the filter only a newer git includes 2.55, so what this run says of those proves nothing (NEW_GIT" \
  "names a newer one)" >&2
# And were that git first for a side question, whose names another read.
if newer 2 55; then expected=other-git; else expected=nothing; fi
[ "$(marks instead | xargs)" = "$expected" ] || echo "with it first, a side question's ran $(marks instead), not $expected"
# The settings a git has that name a program, by its own list, but for those known here: what GitReads turns off, and
# what none of its reads comes to (merging, mailing, fetching, serving, editing, a pager, a browser, other tools).
known_settings='alias\.|browser\.|core\.(alternateRefsCommand|askPass|editor|fsmonitor|gitProxy|hooksPath|pager|sshCommand)$|'
known_settings+='credential\.|diff\.(external|<driver>\.(command|textconv))$|difftool\.|diff\.(gui)?tool$|filter\.<driver>\.|'
known_settings+='gc\.recentObjectsHook$|gpg\.|guitool\.|hook\.|help\.browser$|instaweb\.|interactive\.diffFilter$|man\.|'
known_settings+='merge\.(<driver>\.driver|(gui)?tool)$|mergetool\.|pager\.|remote\.<name>\.(receivepack|uploadpack|vcs)$|'
known_settings+='sendemail\.|sequence\.editor$|submodule\.<name>\.update$|trailer\.|uploadpack\.packObjectsHook$|web\.browser$'
unknown_settings() { "$1" help --config | grep -iE 'cmd|command|program|helper|textconv|hook|editor|pager|driver$|askpass|fsmonitor$|external|browser|tool|uploadpack$|receivepack$|clean$|smudge$|process$|exec' |
  grep -vE "^($known_settings)" |
  grep -vE '^(advice|color|column|completion|notes|rebase|uploadpack)\.|^clean\.requireForce$|^core\.fsmonitorHookVersion$|^diff\.trustExitCode$|^diff\.<driver>\.(cachetextconv|trustExitCode)$|^gitcvs\.'; }
# Plain git last, as its status may write the index, which would leave the others less to look inside.
for name in $all $odd; do reads plain $name; done

out=$(
echo "== What plain git runs in the sample checkouts: status, diff, log -p and blame"
marks plain
echo "== What Whozmove's own reads run"
for read in rows changes map cleanup Keys aside; do echo "$read: $(marks $read)"; done
echo "with the newest git here as the developer tools': $(marks newest)"
echo "a side question's, with that git first on its PATH: $(marks first)"
echo "settings that name a program, not known here: $({ unknown_settings "$G"; unknown_settings "$newest"; } | sort -u |
  tr '\n' ' ' | grep . || echo none)"
for which in build next; do
  echo "Keys found, with Betterleaks for $which:"
  python3 -I -c 'import json, re, sys
found = json.load(open(sys.argv[1]))
for key in found["keys"]:
    for place in key["places"]: print("  %s: %s" % (key["group"], re.sub("commit [0-9a-f]{7}", "a commit", place["where"])))
print("  not finished: %s" % (found.get("problem") or "none"))' "$T/keys-$which.json"
done
echo "== What they say"
python3 -I - "$T" <<'EOF'
import json, sys
T = sys.argv[1]
def view(name, tab): return json.load(open("%s/%s-%s.json" % (T, name, tab)))
def said(name, tab):
    v = view(name, tab)
    if "missing" in v: return v["missing"]
    if tab == "outgoing":
        unread = sum(bool(c.get("unread")) for c in v["commits"])
        return "%d commits%s, %s more" % (len(v["commits"]), ", %d git couldn't read" % unread if unread else "", v["more"])
    return ", ".join("%s +%d -%d" % (f["path"], *(sum(l[0] == sign for h in f["hunks"] for l in h["lines"]) for sign in "+-"))
                     for f in v["files"]) or "nothing"
for name in ("filters", "inside", "emptied", "diffs", "partial", "lfs"):
    print("%s: %s; not pushed: %s" % (name, said(name, "unstaged"), said(name, "outgoing")))
lines = ["".join(l[:2]) for f in view("lfs", "unstaged")["files"] for h in f["hunks"] for l in h["lines"]]
wanted = open(T + "/lfs-wanted").read().split("\n")[:2]
print("the edited Git LFS file's pointer, as shasum has it: %s" % ("yes" if all(w in lines for w in wanted) else lines))
EOF
echo "== What an older git, which knows only the protocols' names, runs for a remote named none"
fetched() { python3 -I -c 'import json, subprocess, sys
env = dict(json.load(open(sys.argv[3])), READ="older")
del env["GIT_NO_LAZY_FETCH"]
if sys.argv[4:]: env.update(GIT_ALLOW_PROTOCOL=sys.argv[4], READ="named")
subprocess.run([sys.argv[1], "diff"], cwd=sys.argv[2], env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
               stderr=subprocess.DEVNULL)' "$G" "$T/none" "$T/older.json" "$@"; }
run --print-aside --environment "$T/none" > "$T/older.json"
fetched; echo "with Whozmove's settings: $(marks older)"
fetched none; echo "were the name none: $(marks named)"
echo "== With a git too old to keep to them (its own words say 2.32), none is run but to ask its version"
mkdir -p "$T/old/usr/bin"
printf '#!/bin/sh\n[ "$*" = --version ] && { echo "git version 2.32.0 (Apple Git-132)"; exit; }\necho "$@" >> "%s/old-ran"\n' \
  "$T" > "$T/old/usr/bin/git"; chmod +x "$T/old/usr/bin/git"
DEVELOPER_DIR="$T/old" run --print-changes s-diffs unstaged > /dev/null
DEVELOPER_DIR="$T/old" run --print-map "$T/nobody.json" | python3 -I -c 'import json, sys
print("the map: %s" % "; ".join(sorted({p["lock"] for p in json.load(sys.stdin).values() if p.get("checkout")})))'
echo "it ran: $(cat "$T/old-ran" 2>/dev/null || echo nothing)"
echo "== A side question's git once the project's settings name another filter"
asked() { python3 -I -c 'import json, subprocess, sys
env = json.load(open(sys.argv[3])); env["HOME"] = sys.argv[4]
ran = subprocess.run([sys.argv[1], "--helper-aside-check", sys.argv[2]], env=env, capture_output=True, text=True,
                     input=json.dumps({"tool_name": "Bash", "tool_input": {"command": "git status"}}))
print(ran.stderr.strip() or "it may run")' "$APP" "$C/inside" "$T/aside.json" "$H"; }
cp "$T/aside-inside.json" "$T/aside.json"
echo "before: $(asked)"
"$G" -C "$C/inside/lib" config filter.another.clean "$M/submodule"
echo "after, in its submodule: $(asked)"
)
compare "Git reads" tests/git-reads.expected.txt "$out" "${1:-}"
