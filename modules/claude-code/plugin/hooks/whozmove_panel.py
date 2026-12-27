# The panel's end of the hooks' line, as the hooks that talk to the panel reach it: the permission, words and guard
# hooks.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
"""A hook uses the line only when the process at its other end is the Whozmove that put the hooks in, or, for a build
signed with a Developer ID, any Whozmove signed by the same team, and runs as the panel: started with no arguments and
with no socket as its standard input, output or error, as the panel is always opened. So a run of Whozmove that isn't
the panel (a print run) isn't taken. Anything that can't be checked counts as no panel.

panel-rule.json, beside this file, says which that is: {"cdhash": "<40 hex>", "requirement": "<text>"}, written by the
app from its own signature as it puts the hooks in (PluginInstall.m). The cdhash names that one build. The requirement,
only for a build signed with a Developer ID, is met by any build of the same app signed by the same team. It may also
hold "arguments", a list of strings the app never writes: the process's arguments then have to begin with those, rather
than be none (the tests' print runs and stand-ins have some).

What the hooks send and act on goes only through here: open_line before anything is sent, and still_panel for each
answer before it's acted on. Nothing is kept of what was found: each line is checked afresh.
"""
import json
import os
import re
import select
import socket
import subprocess
import sys
import time

# Whozmove's folder: must match AppDir in app/shared/Files.m (modules/claude-code/tests/test.sh fails if it doesn't).
ROOT = os.path.expanduser("~/Library/Application Support/Whozmove")
HOOK_LINE = os.path.join(ROOT, "hook.sock")  # the panel's end of the line (HookLine.m)
RULE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "panel-rule.json")
SOL_LOCAL, LOCAL_PEERTOKEN = 0, 6  # macOS's <sys/un.h>: the audit token of who's at the other end of a Unix socket
TOKEN_BYTES = 32  # an audit token: eight 32-bit numbers, the sixth the pid; it changes with the program a process runs
CS_OPS_STATUS, CS_OPS_CDHASH, CS_VALID = 0, 5, 0x1  # macOS's <sys/codesign.h>: what the kernel says of a signature
CODESIGN = "/usr/bin/codesign"
# Seconds. open_line takes OPEN_WAIT at most, its waits and codesign's included, so with a hook's wait for its answer
# it's inside the hook's timeout in hooks/hooks.json. A Whozmove the rule doesn't name is looked at again every
# NEW_BUILD_LOOK for NEW_BUILD_WAIT, as a build that has just started listens before its rule is in.
OPEN_WAIT, CODESIGN_WAIT, NEW_BUILD_WAIT, NEW_BUILD_LOOK = 4, 3, 1.5, 0.5
CTL_KERN, KERN_ARGMAX, KERN_PROCARGS2 = 1, 8, 49  # macOS's <sys/sysctl.h>: what a process was started with
PROC_PIDLISTFDS, PROX_FDTYPE_SOCKET = 1, 2  # macOS's <sys/proc_info.h>: a process's open files, and a socket among them
MOST_FILES = 1 << 20  # the most open files looked through
# Why there's no line when a panel seems to run but isn't one the rule names.
NOT_THE_PANEL = "a program named Whozmove runs, but it isn't one these hooks take"


def program_of(pid):
    """The program a process runs, by its path, or None: asked of macOS directly (libproc's proc_pidpath, as the app's
    ProcessPath does), so it takes no time however busy the Mac is; /bin/ps only where that can't be loaded."""
    try:
        import ctypes
        libproc = ctypes.CDLL("/usr/lib/libproc.dylib")
        path = ctypes.create_string_buffer(4096)
        length = libproc.proc_pidpath(ctypes.c_int(pid), path, ctypes.c_uint32(4096))
        return path.value.decode(errors="replace") if length > 0 else None
    except (ImportError, OSError, AttributeError):
        pass
    try:
        return subprocess.run(["/bin/ps", "-p", str(pid), "-o", "comm="], capture_output=True, text=True,
                              timeout=5).stdout.strip() or None
    except (OSError, subprocess.SubprocessError):
        return None


def panel_pid():
    """The running panel's pid, or None. A pid left behind by a panel that crashed can belong to some other process by
    now, so it has to run a program with the panel's name. Whether these hooks take it is try_line's to say."""
    try:
        with open(os.path.join(ROOT, "panel.pid")) as f:
            pid = int(f.read().strip())
    except (OSError, ValueError):
        return None
    command = program_of(pid)
    # The app's executable, CFBundleExecutable in Info.plist (modules/claude-code/tests/test.sh names its stand-in
    # from there).
    return pid if command and os.path.basename(command) == "Whozmove" else None


def panel_rule():
    """What panel-rule.json says the panel is, as (cdhash, requirement or None, arguments or None), or None when it's
    missing, can't be read or isn't of that shape, and then no process is the panel."""
    try:
        with open(RULE, "rb") as f:
            rule = json.load(f)
        if not isinstance(rule, dict) or set(rule) - {"cdhash", "requirement", "arguments"}:
            return None
        cdhash, requirement = rule.get("cdhash"), rule.get("requirement")
        if not isinstance(cdhash, str) or not re.fullmatch(r"[0-9a-fA-F]{40}", cdhash):
            return None
        if "requirement" in rule and not (isinstance(requirement, str) and requirement.strip()):
            return None
        arguments = rule.get("arguments")
        if "arguments" in rule and not (isinstance(arguments, list) and arguments
                                        and all(isinstance(each, str) for each in arguments)):
            return None
        return bytes.fromhex(cdhash), requirement, arguments
    except Exception:
        return None


def running_as(pid, cdhash):
    """Whether the kernel holds the process's code as validly signed, with this cdhash (csops). It asks nothing of the
    program's files, so it takes no time, and holds while an update has replaced them under the running app."""
    try:
        import ctypes
        libc = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
        libc.csops.argtypes = [ctypes.c_int, ctypes.c_uint, ctypes.c_void_p, ctypes.c_size_t]
        status, running = ctypes.c_uint32(0), ctypes.create_string_buffer(20)
        return (libc.csops(pid, CS_OPS_STATUS, ctypes.byref(status), ctypes.sizeof(status)) == 0
                and bool(status.value & CS_VALID)
                and libc.csops(pid, CS_OPS_CDHASH, running, 20) == 0
                and running.raw == cdhash)
    except Exception:
        return False


def meets(pid, requirement, wait):
    """Whether macOS's codesign finds that the running process meets the requirement, within `wait` seconds (and
    CODESIGN_WAIT at most). It's given nothing of this session's environment, and runs in /, so the pid it's given is
    never taken for a file of that name."""
    if wait <= 0:
        return False
    try:
        return subprocess.run([CODESIGN, "-v", "-R=" + requirement, "%d" % pid], capture_output=True,
                              timeout=min(wait, CODESIGN_WAIT), env={}, cwd="/").returncode == 0
    except Exception:
        return False


def arguments_of(pid):
    """The arguments the process was started with, after the first (its own name), as bytes, or None when they can't be
    read: asked of the kernel, as app/swap-in.sh asks what a process was started as. The kernel gives the number of
    arguments, the path it ran, the padding after it, then the arguments."""
    try:
        import ctypes
        libc = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
        longest, length = ctypes.c_int(0), ctypes.c_size_t(ctypes.sizeof(ctypes.c_int))
        if libc.sysctl((ctypes.c_int * 2)(CTL_KERN, KERN_ARGMAX), 2, ctypes.byref(longest), ctypes.byref(length),
                       None, ctypes.c_size_t(0)):
            return None
        said, length = ctypes.create_string_buffer(longest.value), ctypes.c_size_t(longest.value)
        if libc.sysctl((ctypes.c_int * 3)(CTL_KERN, KERN_PROCARGS2, pid), 3, said, ctypes.byref(length), None,
                       ctypes.c_size_t(0)):
            return None
        raw = ctypes.string_at(said, length.value)
        count = int.from_bytes(raw[:4], "little")
        given = raw[4:].partition(b"\0")[2].lstrip(b"\0").split(b"\0")
        return given[1:count] if 0 < count < len(given) else None
    except Exception:
        return None


def no_standard_socket(pid):
    """Whether none of the process's standard input, output and error is a socket, by its open files as libproc lists
    them; False when they can't be read."""
    try:
        import ctypes

        class OpenFile(ctypes.Structure):  # struct proc_fdinfo
            _fields_ = [("fd", ctypes.c_int32), ("type", ctypes.c_uint32)]

        libproc = ctypes.CDLL("/usr/lib/libproc.dylib")
        libproc.proc_pidinfo.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_uint64, ctypes.c_void_p, ctypes.c_int]
        room = 64
        while room <= MOST_FILES:
            files = (OpenFile * room)()
            got = libproc.proc_pidinfo(pid, PROC_PIDLISTFDS, 0, files, ctypes.sizeof(files))
            if got <= 0:
                return False
            if got < ctypes.sizeof(files):  # a full buffer may have left some out
                return not any(each.fd in (0, 1, 2) and each.type == PROX_FDTYPE_SOCKET
                               for each in files[:got // ctypes.sizeof(OpenFile)])
            room *= 4
        return False
    except Exception:
        return False


def started_as_panel(pid, arguments):
    """Whether the process was started as the panel is: with no arguments (or, where the rule names some, arguments that
    begin with those), and with no socket as its standard input, output or error. The panel is always opened this way,
    by its login item and by `open`."""
    given = arguments_of(pid)
    if given is None:
        return False
    if arguments is None:
        if given:
            return False
    elif given[:len(arguments)] != [os.fsencode(each) for each in arguments]:
        return False
    return no_standard_socket(pid)


def signed_as(pid, cdhash, requirement, deadline):
    """Whether the process's code is what the rule names: that cdhash, or else, where it has one, the requirement."""
    return running_as(pid, cdhash) or (requirement is not None
                                       and meets(pid, requirement, deadline - time.monotonic()))


def peer_token(line):
    """The audit token of the process at the line's other end, or None for one of another length."""
    token = line.getsockopt(SOL_LOCAL, LOCAL_PEERTOKEN, TOKEN_BYTES)
    return token if len(token) == TOKEN_BYTES else None


def pid_of(token):
    """The pid in an audit token."""
    return int.from_bytes(token[20:24], sys.byteorder)


def try_line(wait, deadline):
    """One look for open_line, on a connection of its own: (line, the panel's audit token, None, False), or
    (None, None, why, whether it's only that the program isn't one the rule names). A panel these hooks take is signed
    as panel-rule.json says, and then is started as the panel is, asked after the signature so that it's said of the
    program that passed."""
    panel = panel_pid()
    if not panel:
        return None, None, "no panel running", False
    line, unnamed = None, False
    try:
        line = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        line.settimeout(max(0.1, min(wait, deadline - time.monotonic())))
        line.connect(HOOK_LINE)
        token = peer_token(line)
        rule = panel_rule()
        if token is None or pid_of(token) != panel:
            why = "the line's other end isn't the panel"
        elif rule is None:
            why = NOT_THE_PANEL
        elif not signed_as(panel, rule[0], rule[1], deadline):
            why, unnamed = NOT_THE_PANEL, True
        elif not started_as_panel(panel, rule[2]):
            why = NOT_THE_PANEL
        elif peer_token(line) != token or select.select([line], [], [], 0)[0]:
            why = "the line changed while its other end was checked"
        else:
            line.settimeout(wait)
            return line, token, None, False
    except Exception as e:
        why = "no line to the panel: %s" % e
    if line:
        line.close()
    return None, None, why, unnamed


def open_line(wait):
    """A line to the panel, as (line, the panel's audit token, None) with `wait` seconds as its timeout, or
    (None, None, why). The process at the other end has to be the one the panel noted, and a panel these hooks take;
    and after that check it still has to be that process, running that program, with nothing sent to the hook yet, as
    the panel never speaks first. Only then does a caller send anything. A program the rule doesn't name is looked at
    again for a moment, on a new connection, with the rule read again."""
    started = time.monotonic()
    while True:
        line, token, why, unnamed = try_line(wait, started + OPEN_WAIT)
        if not unnamed or time.monotonic() - started >= NEW_BUILD_WAIT:
            return line, token, why
        time.sleep(NEW_BUILD_LOOK)


def still_panel(line, token):
    """Whether the other end of the line is still the process that was checked, running the program it ran then, as its
    audit token says: asked once bytes of an answer are in and before they're acted on. macOS names the process that
    last used that end, and none once it has closed, which counts as no."""
    try:
        return peer_token(line) == token
    except OSError:
        return False
