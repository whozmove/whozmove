# What needs you

Says, for each session, what's new in it that needs you, as a notice for beside the folded panel: a request, a wait,
a reply you haven't read, or what another module says is new in it (a reply in its side chat). Notifications brings
each out once for what's new, as that session's chat, and Whozmove beside the panel at its edge counts them.

## Its pieces

- `page/needs-you.js`: what's new in a session (`sessionNews`: a request by its id, a wait by when it began, a reply
  by when it came), how much it needs you (`sessionLevel`: a request or a wait urgent, a reply soon), what a module
  says beside it (`rowNews`, from `core.sessionNews`, the row's own first), whether you're in its tab
  (`sessionLookedAt`), and the notices it sends through `core.noticeSenders` (`needsYouNotices`): one for each session
  as the chats place has it (`chatsPlaced`, in its order), its key and `session` the session's id, its since what's new
  (empty for nothing), its words a module's line, `heldNow` while its tab is in front, `seenNow` while you're in it,
  `openedAt` for the one last opened from the panel, and `outFor`, how long its chat is out at most (45 seconds,
  `NEEDS_YOU_OUT_FOR`, its own).
- `core.sessionNews` is this module's: what a module knows is new in a session beyond its row's own state, each
  `(s) → { news, level, line, at } | null` (parts/bridge/page/modules.js has its contract). Side Chat adds its
  replies there, and Team reads it to put the rows that need you first.
- `tests/test.sh`: its cases (`page-cases.js`), compared with `page.expected.txt`.

## Rules

- **Only what the session's own state or a module says.** A module's word is its own (`side:…`), one word, never one
  of the row's own kinds (`ask:`, `wait:`, `reply:`), under 80 characters, with a level there is; its line one line
  of 160 characters at most. Anything else is passed over, so nothing a module says can pass for a request.
- **Nothing comes out for the session whose tab is in front, a request included:** from the moment it's in front, and
  whether or not you've used the keys lately, no chat comes out for it, and one already out goes back. Being in front
  only holds a chat back (`heldNow`); it's marked seen only as you're really there (`seenNow`), so what wasn't seen
  there (what came when you left within 2 seconds of getting there, or while you were away from the keys) comes out
  as you leave, while it's still new. One seen there, a request left unanswered included, doesn't.
- **One notice for every session listed,** with an empty since when nothing's new, so what's been seen of it is kept
  while it's listed, and a chat out for it goes back while its tab is in front.
- **It says how long its chat is out at most, and nothing else of when or where:** its own 45 seconds, which
  notifications keeps to; once only, quiet hours and what fits are notifications' and the chats place's.
