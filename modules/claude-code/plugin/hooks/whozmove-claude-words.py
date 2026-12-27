#!/usr/bin/env python3
# The words hook: your words from a session's side chat, handed in between its steps, for the Whozmove panel.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
"""Whozmove's words hook, started by whozmove-claude-words.sh on PostToolBatch and Stop while words wait.

Your words from a session's side chat go in between its steps: as its current tool calls finish (PostToolBatch), or as
its turn ends (Stop, which then carries the turn on), the hook asks the panel over a connection of its own to the
panel's socket (HookLine.m, in the Claude Code module) for any words waiting for its session, and hands them to Claude
as the event's additional context, which Claude reads before its next move. Nothing is typed.

Only a panel these hooks take is asked (whozmove_panel.py), and the panel hands words only to a process the session
itself started. A sub-agent's tool calls are skipped: your words are for the session itself. With no panel, nothing to
hand, or no answer within a few seconds, the hook says nothing and the session goes on as it was.
"""
import json
import os
import select
import sys

sys.dont_write_bytecode = True  # nothing is left in the plugin's folder
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import whozmove_panel  # noqa: E402

ANSWER_WAIT = 3  # seconds the panel's answer is waited for; well under the hook's timeout in hooks/hooks.json
EVENTS = ("PostToolBatch", "Stop")


def ask_panel(session_id, event):
    """The words the panel hands this session's hook now, or None."""
    sock, token, _ = whozmove_panel.open_line(ANSWER_WAIT)
    if not sock:
        return None
    try:
        sock.sendall((json.dumps({"words": {"sessionId": session_id, "event": event}}) + "\n").encode())
        buffer = b""
        while b"\n" not in buffer:
            ready, _, _ = select.select([sock], [], [], ANSWER_WAIT)
            if not ready:
                break
            chunk = sock.recv(65536)
            if not chunk:
                break
            if not whozmove_panel.still_panel(sock, token):
                return None
            buffer += chunk
    except OSError:
        return None
    finally:
        sock.close()
    try:
        answer = json.loads(buffer.split(b"\n", 1)[0])
    except ValueError:
        return None
    words = answer.get("words") if isinstance(answer, dict) else None
    return words if isinstance(words, str) and words.strip() else None


def main():
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return
    if not isinstance(event, dict):
        return
    name, session_id = event.get("hook_event_name"), event.get("session_id")
    # A sub-agent's tool calls carry its agent_id: your words are for the session itself, never a sub-agent.
    if name not in EVENTS or event.get("agent_id") or not isinstance(session_id, str) or not session_id:
        return
    words = ask_panel(session_id, name)
    if words:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": name, "additionalContext": words}}))


main()
