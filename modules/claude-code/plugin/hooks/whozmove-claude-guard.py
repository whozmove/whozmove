#!/usr/bin/env python3
# The guard hook: a message you send with a key in it, held back, for the Whozmove panel.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
"""Whozmove's guard hook, started by whozmove-claude-guard.sh on UserPromptSubmit while Keys holds messages back.

The message you're sending is asked about over a connection of the hook's own to the panel's socket (HookLine.m, in
the Claude Code module): the panel looks for keys in it on this Mac, as Keys does, and says what kind each is and how
it starts and ends, never more, with the words Claude Code shows of the hold, which are the panel's (how long the same
message sent again goes anyway is its to say). With a key in it, the message isn't sent.

Only the panel's own process is asked, and it answers only a process its own session started. With no panel, no
answer within a few seconds, or anything unexpected, the message goes as it would have: the hook always exits 0.
"""
import json
import os
import select
import socket
import subprocess
import sys

# Whozmove's folder: must match AppDir in app/shared/Files.m (modules/claude-code/tests/test.sh fails if it doesn't).
ROOT = os.path.expanduser("~/Library/Application Support/Whozmove")
HOOK_LINE = os.path.join(ROOT, "hook.sock")  # the panel's end of the line (HookLine.m)
SOL_LOCAL, LOCAL_PEERPID = 0, 2  # macOS's <sys/un.h>: who's at the other end of a Unix socket
# Seconds the panel's answer is waited for: past the panel's own 3, well under the hook's timeout in hooks/hooks.json.
ANSWER_WAIT = 4
LONGEST = 4 * 1024 * 1024  # a message longer than this goes unchecked, as the line takes 8 MB at most


def program_of(pid):
    """The program a process runs, by its path, or None (libproc's proc_pidpath, else /bin/ps)."""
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
    """The running panel's pid, or None: the pid it notes, only while that process runs the panel's executable."""
    try:
        with open(os.path.join(ROOT, "panel.pid")) as f:
            pid = int(f.read().strip())
    except (OSError, ValueError):
        return None
    command = program_of(pid)
    return pid if command and os.path.basename(command) == "Whozmove" else None


def held_why(session_id, text):
    """Why the panel holds the message back, in its own words, or None for none, no panel or no answer."""
    panel = panel_pid()
    if not panel:
        return None
    try:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(ANSWER_WAIT)
        sock.connect(HOOK_LINE)
        if sock.getsockopt(SOL_LOCAL, LOCAL_PEERPID) != panel:
            sock.close()
            return None
        sock.sendall((json.dumps({"keys": {"sessionId": session_id, "text": text}}) + "\n").encode())
        buffer = b""
        while b"\n" not in buffer:
            ready, _, _ = select.select([sock], [], [], ANSWER_WAIT)
            if not ready:
                break
            chunk = sock.recv(65536)
            if not chunk:
                break
            buffer += chunk
        sock.close()
    except OSError:
        return None
    try:
        answer = json.loads(buffer.split(b"\n", 1)[0])
    except ValueError:
        return None
    if not isinstance(answer, dict) or not isinstance(answer.get("keys"), list) or not answer["keys"]:
        return None
    reason = answer.get("reason")
    # Without the panel's words for it, nothing is held: the hook never stands in the way on its own.
    return reason.strip() if isinstance(reason, str) and reason.strip() else None


def main():
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return
    if not isinstance(event, dict) or event.get("hook_event_name") != "UserPromptSubmit":
        return
    session_id, text = event.get("session_id"), event.get("prompt")
    if not isinstance(session_id, str) or not session_id or not isinstance(text, str) or not text.strip():
        return
    if len(text.encode(errors="replace")) > LONGEST:
        return
    reason = held_why(session_id, text)
    if reason:
        print(json.dumps({"decision": "block", "reason": reason}))


try:
    main()
except Exception:  # never stand in the way of a message: anything unexpected lets it go
    pass
sys.exit(0)
