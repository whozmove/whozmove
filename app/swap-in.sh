#!/bin/bash
# Puts a finished build of Whozmove in place, and restarts the app on it, which brings the hooks it carries up to date
# as it starts (modules/install), unless an agent made the build, which this then says. build.sh copies this into every
# build (Contents/Resources) and runs it, the one and then the other:
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
#   swap-in.sh            puts the build this copy is in in place
#   swap-in.sh --restart  restarts the app in ~/Applications, if it's running from there
set -uo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd -P)  # the app bundle this copy is in
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$here/Contents/Info.plist" 2>/dev/null; }
name=$(plist CFBundleName); bundle_id=$(plist CFBundleIdentifier); exe=$(plist CFBundleExecutable)
[ -n "$name" ] && [ -n "$bundle_id" ] && [ -n "$exe" ] || { echo "Couldn't read the build's Info.plist" >&2; exit 1; }
app="$HOME/Applications/$name.app"
program="$app/Contents/MacOS/$exe"
# Whozmove's own folder (AppDir in app/shared/Files.m): its log, the panel's pid, and the copy of the hooks Claude Code
# reads (the Claude Code module's PluginFolder).
folder="$HOME/Library/Application Support/$name"

# Your own home folder, from the account's record: a test's throwaway HOME isn't it, so nothing below that only your
# own copy does (opening the app through macOS, registering it) happens there.
own_home=$(dscl . -read "/Users/$(id -un)" NFSHomeDirectory 2>/dev/null | sed 's/^NFSHomeDirectory: //')

# Said here, and written to the panel's log (in its format) when there is one.
say() {
  echo "$*"
  [ -d "$folder" ] && echo "$(date -u '+%Y-%m-%d %H:%M:%S +0000')  swap-in: $*" >> "$folder/panel.log"
  return 0
}

# What macOS says a process was started as (the first of its arguments, which ps shows as a program's command), asked
# of the kernel directly, so it answers in any sandbox: ps is set-user-id, which a sandbox starts only when it names it,
# as Whozmove Helper's does (app/helper/Sandbox.h) and a Claude Code session's, where an agent's build runs, doesn't.
# It stays the path the program was started from after a build has taken that program's place.
#   processes program PID   prints what PID was started as, or nothing when no process of yours has that pid
#   processes running PATH  prints the pid of each process of yours started as PATH, one a line
# When macOS couldn't be asked, it prints nothing, says why here and in the panel's log, and fails: a lookup that went
# wrong is never taken for an app that isn't running. build.sh asks it too (--program-of).
processes() {
  local why
  { why=$(/usr/bin/python3 -I -c '
import ctypes, os, sys
libc = ctypes.CDLL("/usr/lib/libSystem.B.dylib", use_errno=True)
CTL_KERN, KERN_ARGMAX, KERN_PROCARGS2 = 1, 8, 49
longest, length = ctypes.c_int(0), ctypes.c_size_t(ctypes.sizeof(ctypes.c_int))
if libc.sysctl((ctypes.c_int * 2)(CTL_KERN, KERN_ARGMAX), 2, ctypes.byref(longest), ctypes.byref(length), None, 0):
    sys.exit("macOS wouldn\x27t say how long arguments may be (%s)" % os.strerror(ctypes.get_errno()))

def started_as(pid):
    """What pid was started as, or None with the reason macOS gave. The kernel gives the number of arguments, the
    path it ran, the padding after it, then the arguments."""
    args, length = ctypes.create_string_buffer(longest.value), ctypes.c_size_t(longest.value)
    if libc.sysctl((ctypes.c_int * 3)(CTL_KERN, KERN_PROCARGS2, pid), 3, args, ctypes.byref(length), None, 0):
        return None, ctypes.get_errno()
    rest = args.raw[4:length.value].partition(b"\0")[2].lstrip(b"\0")
    return rest.partition(b"\0")[0].decode(errors="replace"), 0

if sys.argv[1] == "program":
    # A pid file holding anything but a pid names no process.
    if not sys.argv[2].isdigit() or int(sys.argv[2]) == 0:
        sys.exit(0)
    pid = int(sys.argv[2])
    program, error = started_as(pid)
    if program is None:
        # Not there, or another user\x27s, whose arguments macOS keeps from you: neither runs this app.
        try:
            os.kill(pid, 0)
        except (ProcessLookupError, PermissionError):
            sys.exit(0)
        sys.exit("macOS wouldn\x27t say what pid %d runs (%s)" % (pid, os.strerror(error)))
    print(program)
else:
    pids = (ctypes.c_int * 16384)()
    count = libc.proc_listallpids(pids, ctypes.sizeof(pids))
    if count <= 0:
        sys.exit("macOS wouldn\x27t list the processes running (%s)" % os.strerror(ctypes.get_errno()))
    for pid in pids[:count]:
        if pid > 0 and started_as(pid)[0] == sys.argv[2]:
            print(pid)
' "$@" 2>&1 1>&3 3>&-); } 3>&1 && return 0
  why=${why%$'\n'}
  say "Couldn't ask macOS which processes run $name: ${why##*$'\n'}" >&2
  return 1
}

# build.sh's question, before it leaves a build to Deploy: what the pid the panel keeps was started as.
if [ "${1:-}" = "--program-of" ]; then
  processes program "${2:-}"
  exit
fi

if [ "${1:-}" = "--restart" ]; then
  # Stops a running copy, and waits until it has gone: a new copy started while the old one is still there bows out
  # (main.m), and the old one would then leave no panel at all. One that doesn't end when asked is made to.
  stop() {
    kill "$1" 2>/dev/null
    for _ in $(seq 50); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done
    kill -9 "$1" 2>/dev/null
    for _ in $(seq 20); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done
    say "Couldn't stop $name (pid $1), so it wasn't restarted: quit it and open it again"
    return 1
  }
  # The pid of each process running this very app, one a line, by its program's whole path; fails, saying so, when
  # macOS couldn't be asked.
  running_this_app() {
    processes running "$program"
  }
  # Starts this build on its own, as the login item starts it: with this home folder (a test's throwaway one stays its
  # own) and what macOS gives an app, but nothing else of the shell that ran this. That may be an agent's, and the
  # panel would pass it on to every deploy. Fails if the copy has ended a second later. In your own home it's opened
  # through macOS (open), so launchd starts it, as it starts the login item: started from this shell, which a Deploy
  # runs through Whozmove Helper, macOS would judge it as the helper, and it would come up without its Accessibility.
  # A test's throwaway home starts it directly, so a test never opens an app. Opened, the new copy is the one running
  # this app that wasn't before: a copy still going away (the login item's, as it's loaded again) isn't it, and one
  # started while that copy runs bows out (main.m), so it's no longer there a second later.
  start_on_its_own() {
    local clean=(HOME="$HOME" USER="$(id -un)" LOGNAME="$(id -un)" PATH=/usr/bin:/bin:/usr/sbin:/sbin) var started
    if [ -n "$own_home" ] && [ "$HOME" = "$own_home" ]; then
      local before now
      before=$(running_this_app) || return 1
      /usr/bin/open -n -g "$app" || return 1
      for _ in $(seq 20); do
        now=$(running_this_app) || return 1
        for started in $now; do
          grep -Fxq "$started" <<< "$before" && continue
          sleep 1
          kill -0 "$started" 2>/dev/null
          return
        done
        sleep 0.1
      done
      return 1
    fi
    for var in SHELL TMPDIR LANG SSH_AUTH_SOCK __CF_USER_TEXT_ENCODING; do
      [ -n "${!var:-}" ] && clean+=("$var=${!var}")
    done
    env -i "${clean[@]}" nohup "$program" >/dev/null 2>&1 &
    started=$!
    sleep 1
    kill -0 "$started" 2>/dev/null
  }
  # Only what runs this very app is restarted. The login item and the panel's pid are the Mac's own and the home
  # folder's, so a build for another home (a test's throwaway one) would otherwise restart the panel you're using.
  # The copy running now is found by the pid the app keeps in its folder, checked to be this app's. A copy running from
  # anywhere else is named instead: this build, opened, would only bow out to it (main.m).
  # Not knowing which copy runs, it restarts none: the build is in place, and runs from the app's next start.
  pid=$(cat "$folder/panel.pid" 2>/dev/null || true)
  running=
  if [ -n "$pid" ] && ! running=$(processes program "$pid"); then
    say "So $name wasn't restarted: quit it and open it again to run this build"
    exit 1
  fi
  if [ "$running" != "$program" ]; then
    pid=
    if [ "${running##*/}" = "$exe" ]; then
      say "$name is running from ${running%/Contents/MacOS/*}, so nothing was restarted: quit it, then open $app" \
          "to run this build"
      exit 0
    fi
  fi
  job="gui/$(id -u)/$bundle_id"
  job_info=$(launchctl print "$job" 2>/dev/null || true)
  if [ "$(sed -n 's/^[[:space:]]*program = //p' <<< "$job_info" | head -1)" = "$program" ]; then
    # The login item runs this app. A copy running that isn't the login item's own (it was quit, then opened from
    # Finder) is stopped first, as the login item's new copy would bow out to it.
    job_pid=$(sed -n 's/^[[:space:]]*pid = //p' <<< "$job_info" | head -1)
    if [ -n "$pid" ] && [ "$pid" != "$job_pid" ]; then stop "$pid" || exit 1; fi
    # The login item is unloaded and loaded again rather than restarted in place: on macOS 27.2, launchd ties a loaded
    # login item to the exact build it found when it loaded it, and every build here is signed afresh. A restart in
    # place would start this build under the old build's tie, and macOS would refuse it at launch, leaving no panel.
    # Loading the item again ties it to the build that is in place now. The file to load is the one launchd says the
    # item came from, as it may not be in the usual place.
    tab=$'\t'
    agent_file=$(sed -n "s/^${tab}path = //p" <<< "$job_info" | head -1)
    [ -n "$agent_file" ] || agent_file="$HOME/Library/LaunchAgents/$bundle_id.plist"
    launchctl bootout "$job" 2>/dev/null
    # Loading it can fail for a moment while the old one is still going away, so it's tried again for a few seconds.
    for _ in $(seq 20); do
      if launchctl bootstrap "gui/$(id -u)" "$agent_file" 2>/dev/null; then
        say "Restarted $name (its login item)"
        exit 0
      fi
      sleep 0.25
    done
    # The panel has stopped by now (a Deploy from it stops it first), so this build is started on its own rather
    # than leaving none, as the line below would go only to a log nobody has open.
    if start_on_its_own; then
      say "Started $name on its own, as its login item wouldn't load again; the login item starts it again at your" \
          "next login"
      exit 0
    fi
    say "Couldn't restart $name: its login item wouldn't load again. Open $app to start this build; the login item" \
        "starts it again at your next login"
    exit 1
  fi
  # Started some other way.
  if [ -n "$pid" ]; then
    stop "$pid" || exit 1
    start_on_its_own
    say "Restarted $name (the copy running from $app)"
  elif [ "$(plutil -extract agent raw -o - "$here/Contents/Resources/build.json" 2>/dev/null)" = true ]; then
    say "$name isn't running, so nothing was restarted: open it to run this build"
  else
    say "$name isn't running, so nothing was restarted: open it to run this build, and it brings its hooks up to" \
        "date as it starts"
  fi
  exit 0
fi

# The folder the build is in: build.sh's work folder.
from=$(dirname "$here")

fail() {
  say "Couldn't put $name in place: $1"
  exit 1
}

codesign --verify --strict "$here" 2>/dev/null || fail "the build is incomplete, or its signature is broken"
mkdir -p "$HOME/Applications" || fail "couldn't make ~/Applications"
# The app in place goes aside first, and comes back if the build can't take its place, so there's always one there.
aside="$from/previous.app"
rm -rf "$aside"
if [ -e "$app" ]; then mv "$app" "$aside" || fail "couldn't move the app in ~/Applications aside"; fi
if ! mv "$here" "$app"; then
  [ -e "$aside" ] && mv "$aside" "$app"
  fail "couldn't move the build into ~/Applications"
fi
rm -rf "$aside"
# Re-registered so Finder, Spotlight and the Dock pick up the icon of the fresh bundle. Not for a test's throwaway
# home: macOS would then know two apps with this id.
if [ "$HOME" = "$own_home" ]; then
  lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  "$lsregister" -f "$app" || true
fi

# The hooks this build carries go into Claude Code as the app starts (modules/install), but not from a build an agent
# made (build.sh records Claude Code's CLAUDECODE mark in its build.json): every session you start would run them, and
# an agent's may be half-way through a change. So such a build says when they aren't the ones in Whozmove's folder,
# which Claude Code reads, and how to put them in place. Their version names their contents
# (modules/claude-code/plugin.sh), and in Whozmove's folder also the build they answer to (PluginInstall.m), which an
# agent's build isn't.
version() { plutil -extract version raw -o - "$1/.claude-plugin/plugin.json" 2>/dev/null; }
if [ "$(plutil -extract agent raw -o - "$app/Contents/Resources/build.json" 2>/dev/null)" = true ] \
    && [ -f "$folder/plugin/.claude-plugin/plugin.json" ] \
    && [ "$(version "$app/Contents/Resources/plugin")" != "$(version "$folder/plugin")" ]; then
  say "The app is in place, but its hooks aren't, as an agent built it: run ./build.sh in your terminal, or press" \
      "Deploy, to put them in place too"
fi

exit 0
