---
name: opening-a-tab
description: How to start another session in a new terminal tab, with your words as its first message, by asking Whozmove with ask-panel.sh open-tab, never through the terminal app, AppleScript or osascript, and what each answer means. Use it whenever you want another session working beside you in a tab of its own (a helper on part of the work, a session in one of the project's worktrees), whenever the user asks you to open a tab or start a session in one, even if they don't say "Whozmove".
---

# Opening a tab

When you want another session in a new tab, with your words as its first message, ask Whozmove for it:

```
${CLAUDE_PLUGIN_ROOT}/scripts/ask-panel.sh open-tab <<'WORDS'
Write the release notes for PAY-148 from its pull request, then stop and say where they are.
WORDS
```

To start it in another folder of the same project, name it: a folder inside this session's repo, or one of its
worktrees.

```
${CLAUDE_PLUGIN_ROOT}/scripts/ask-panel.sh open-tab --folder ../acme-web-worktrees/pay-148 <<'WORDS'
Fix the failing checkout test on PAY-148. Run npm test before you say it's done.
WORDS
```

Open tabs only this way. Never open one through the terminal app itself, AppleScript, `osascript` or a terminal's own
command: Whozmove keeps that a tab it opens is yours and shows its row with your family, and only the user's press opens it. One opened any other
way is a loose session the user didn't approve.

## What goes in the words

The new session knows nothing of this conversation. Write its first message whole, as you would to a colleague: what to
do, where, what done looks like, and anything it must not do. Keep it to the work; never a key, a token or a password.
It is plain words to the new session: it can't start with `-`, `/` or `!`, and an ask whose words do is refused.

## What it answers

It answers at once:

- `shown on your row for the user's Open: …`: a card on your row shows the words, where the tab opens, and Open and Not
  Now. Carry on with your own work meanwhile: nothing opens until the user presses Open. If they say Not Now, nothing
  opens and you aren't told; ask again only if they ask you to. Asking again replaces the card waiting on your row. A
  folder that has changed since you asked (swapped for a link elsewhere, say) is never opened: the card says so, and
  you ask again if the user wants it.
- `refused: …`: it says why, and what to do:
  - no words: give the first message on stdin;
  - words that start with `-`, `/` or `!`: begin with a plain word instead, as it's a message and never a command;
  - a folder that isn't there, or outside this session's repo and its worktrees: name one inside them, or leave
    `--folder` out to open it in your own folder;
  - no terminal on this Mac that Whozmove opens tabs in: tell the user, and ask them to open the tab themselves;
  - the user's Open is opening your last tab: wait a moment before asking for another.

Say in your reply, in a sentence, what the new session is for, so the user knows what the card on your row is before
they press Open.
