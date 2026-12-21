# Starts

New conversations started from the panel's card, in Claude Desktop or a terminal: the folder's trust checked (and
recorded once you've said yes on the card), in the project's own folder or a worktree (one that's there, or made first),
the session opened with your words, and watched for until it's listed, when the page's pending row becomes its row; New
Conversation in the pawn menu, and ⌃⌥N's switch in Settings on the panel's back; and a session's ask for a new tab
running a new session with its words (`ask-panel.sh open-tab`), shown on its row for your Open, opened the same way at
your press, and which session asked for it kept for the new session's row.

## Its pieces

- `app/StartsModule.m`: its face for the core (contracts/Module.h): the card's messages, the starts still waiting
  matched to the sessions they became, New Conversation and its shortcut, and the print modes the tests check. It adds
  Open new conversations here to each terminal's page on the panel's back, and turns the panel back to its list before
  the card opens (`appEntries`), and New Conversation with ⌃⌥N, the shortcut's switch, to Settings there
  (`settingEntries`). And the `open-tab` ask (`sessionAsks`, `askShowing:`, as it only shows you something, at every
  level of session; it logs itself), `tabAnswer`, your press on its card, and each read's `tabAsk` and `openedBy`
  (`RowPhaseListed`), all handed to `app/TabOpener.m`.
- `app/Starts.m`: a start, from the card to its row: in a terminal that says which tab it shows (Ghostty, iTerm2 or Terminal,
  the one you picked on the card's menu, kept from then on by the core, where an ended terminal session opens again
  when the one it ran in can't open it: Core's `startTerminal`), with the session id the page chose and the command its
  agent gives (AgentStarts), or in the app that keeps conversations of its own (Claude Desktop's ConversationHost). A
  terminal says once its tab has opened, which can wait on macOS asking whether Whozmove may control it: only then is
  the start the session you're on, and its wait for the session begins; a tab that can't open says why at once. A
  tab a session asked for opens the same way (`openTab:…`), in the terminal and with the agent TabOpener gives, the
  page told nothing of it, and TabOpener told once whether its tab opened.
- `app/TabOpener.m`: a session's ask for a new tab, `open-tab` (`{words64, folder}`): its words checked, its folder (its
  own, or one it names inside its repo or one of its worktrees, as its row's `git` and the repo's own records of its
  worktrees say) and the terminal it opens in (the one the session runs in when Whozmove opens tabs there, else the one
  picked for new conversations); then shown on its row (`tabAsk`, docs/reference/rows.md) in place of any of its own
  waiting there, once its agent's trust in that folder is known, and answered at once, "shown on your row for the user's
  Open: …", so the session carries on; or refused, saying why. Your Open (or Trust Folder and Open, which records the
  trust first) opens it once through `Starts`, after checking the folder again (`TabFolderChanged`: it must still pass
  the session's checks and be, as a real path, the one the card showed; else nothing is trusted or opened, and the card
  says the folder has changed, with Not Now alone), and "Opening… macOS may be asking whether Whozmove may control the
  terminal" meanwhile, with Not Now, which gives that start up (`giveUpTab:`) so nothing is kept or forwarded if the tab
  opens after all; or it says why it couldn't, with Try Again. Not Now, or the session ending, takes the card away. Once
  the tab has opened, `opened/<new session's id>.json` in Whozmove's folder, `{sessionId, openedBy, folder, at}`, read
  back at launch and set on the new session's row as `openedBy` while it runs and while its ended row is listed, and
  forgotten 3 days after it was last listed (its file marked as seen now and then, so a restart knows). `app/Opened.m`
  is its plain functions: the words, the folders a session may name, a folder checked, the terminal, the row's card, and
  the record kept and read back.
- `app/TabOpenerPrints.m`: `--print-open-tab`, TabOpener driven step by step with made-up projects, stand-in terminals
  and a stand-in agent, in a throwaway home.
- `app/Worktrees.m`: a start's folder in a repo: what the repo has (its own folder, its worktrees, its branches with no
  folder; `git worktree list`, `git for-each-ref`), whether a worktree can be made (no branch or folder there already;
  the branch it starts from there), where a repo's worktrees go (a folder you chose, kept in worktrees.json in
  Whozmove's folder, else one beside the repo, named after it, never inside it), and making one, through your
  shell as you (RunInCheckout): `git worktree add --track -b <name> <folder>/<name> <base>` for a new branch, from the
  repo's local base branch (app/shared/Git.h's LocalBaseBranch) unless another is named, or `git worktree add
  <folder>/<branch> <branch>` for a branch that's there.
- `app/Shortcut.m`: ⌃⌥N from any app, a hot key macOS hands straight to the panel, which needs no permission.
- `page/starts.js`: the card for a new conversation, which opens under the header, the pending row a start shows as
  until it's listed, and the card turning into that row and moving down to its place; `page/starts.css`, their style,
  and the pawn's hop as a conversation starts; `page/start-words.js`, what the card reads in your words (@ for the
  project, # for where in it) and a new worktree's name (plain functions). `module.json` lists them for tools/page.sh.
  Other modules add to the card through `core.startCardParts` (parts/bridge/page/modules.js says its shape): a chip
  after where it starts, a list under the box, whose own field the card keeps in place, with what's typed in it and the
  caret, as the list comes in afresh around it, the box's words, a line added to your words, and what the start
  carries for that module (`with`), which `app/Starts.m` hands to it once the start is a session (Module's
  `started:with:`, to the module named, never another). A part can also say where the card starts (`where`: a
  worktree by its branch's name, one that's there, its branch with no folder, or a new one; one of the repo's
  folders; or its own), followed only while you haven't picked where yourself and let go of, back to where it was,
  once the part has none; the line under the box in the card's own line's place (`under`); a warning in the busy
  notice's place, its Use a new worktree giving the worktree it names (`warn`); Start held while it finds out where
  (`waits`); keys in the box (`boxKeys`); what Start would also do, a line of text under the card's line, drawn
  escaped (`note`); and a line and a button of its own at the start of the card's foot, before Start, whose press is
  the part's (`foot`), with `close()` on the api to put the card away, as Esc does. The
  card never names one: tickets' is the Ticket chip, ticket routing's says where a ticket starts, and pulling's is Give
  to Whozmove. And for a press elsewhere whose way forward is a conversation in a folder (a line on the panel's back),
  the card opened there as New Conversation opens it, the panel turned back with the keyboard (contracts/Module.h's
  `NewConversations`, `openStartIn:`).
- `page/tab-words.js`: the Open a Tab card's words and drawing, in plain functions; `page/open-tab.js`, the card on the
  asking row (`core.rowCards`, after the process note's), its press, and its keys once pressed (`core.keyCards`);
  `page/open-tab.css`, what is its own of the card (the row part's card quote, busy line and warning are used for the
  rest).
- `plugin/skills/opening-a-tab/SKILL.md`: how a session asks for a tab, only with `ask-panel.sh open-tab`, and what each
  answer means, collected into Whozmove's plugin as `whozmove:opening-a-tab`.
- `tests/test.sh`: what sample starts would run, a terminal tab's command and Claude Desktop's link (`--print-starts`,
  `starts.expected.txt`), what a sample repo has and worktrees checked and made in it, or refused without Apple's
  developer tools (`--print-worktrees`, `worktrees.expected.txt`), a session's ask for a tab shown, refused, opened
  and kept (`--print-open-tab`, `opens.expected.txt`), `ask-panel.sh open-tab` against a stand-in panel
  (`asks.expected.txt`), and the page's part (`page-cases.js`, `page.expected.txt`). tests/all.sh runs it.

Folder trust is the Claude Code module's: tests/rows.sh checks how it's read and recorded (`--print-trust`).

## Between the page and the app

- The page sends `start` (`{startId, folder, app, words, sessionId, trust, target, with}`, `target` being `{kind: open,
  path}`, `{kind: branch, name}` or `{kind: new, name, base}`, and `with` what the card's other parts gave it, by module
  name), `checkFolder` (`{folder}`), `listBranches`
  (`{folder}`), `checkWorktreeName` (`{folder, name, base}`), `startMenu` (`{kind: app, app, worktree}`, `{kind:
  places, repo}` or `{kind: choose}`) and `startWay` (`{kind: track}` or `{kind: getDesktop}`, the card's way past
  having nowhere to start it).
- The app calls `openStart(folder, app)`, `folderChecked(folder, {trusted} or {gone})`, `branchesListed(folder, {here,
  worktrees, branches, base, folder, folderPath} or {none, where})`, `worktreeNameChecked(folder, name, {path, where,
  name, base} or {why})`, `worktreesMoved(repo)`, `startAppChosen(app)`, `startUpdate(startId, {sessionId}, {note} or
  {why})`, `startProject(folder)` and `setStartOptions({terminal, desktop, installed, choice})`: the terminal a start
  opens in, or null; whether Claude Desktop's sessions are tracked, told again as that changes (while they aren't, the
  card offers only the terminal, and with no terminal either, says so, with Track Them, or, without Claude Desktop on
  the Mac, Get Claude Desktop); whether it's on this Mac; and whether Start's menu has another app to pick, which its ⌄
  shows only then.
- The page sends `tabAnswer` (`{sessionId, at, act}`): Open, `open`, Trust Folder and Open, `trust`, or Not Now,
  `notNow`, on a session's ask for a tab, for the ask its card showed, by when it was asked; Try Again sends its
  button's own act. A row's `tabAsk` (docs/reference/rows.md) is all the page is told of it.

## Rules

- Folder trust is recorded only for a folder you trusted on the card, by the agent, where Claude Code and Claude
  Desktop both look.
- A terminal start's words go in a file only you can read, never on the command line, and the file goes once the
  session has started.
- The panel takes the keyboard while the card is open from ⌃⌥N or New Conversation, until it starts or closes.
- A worktree is made only when you start a conversation in one from the card, with git run as you run it (your PATH,
  without agents' marks), so the repo's own hooks run as they would for you; a name that's taken, or git refusing,
  starts nothing, and none is made before Apple's developer tools are installed, as git would offer to install them
  instead. A start in a worktree that's there goes only to one of the repo's own folders, as git lists them.
- Nothing switches the branch of a folder in use: a branch is only ever checked out in a new worktree.
- Where a repo's worktrees go is kept in Whozmove's folder, never in the repo.
- A new worktree's branch starts from the repo's base branch as this Mac has it, and follows it (`--track`), never
  from GitHub's copy: so it starts with everything there, commits not pushed yet included.
- A session's ask for a tab only shows it to you: only your press on its card opens one, once, for the ask that card
  showed (by when it was asked, and the button it showed). Nothing a session sends or writes opens one, at any level of
  session.
- A tab a session asks for opens only where it works: its own folder, or one inside its repo or one of its worktrees,
  as the repo's own records list them; a folder elsewhere, or a link leading out, is refused, and checked again at
  your press, on the queue, right before anything is trusted or opened: a folder that has become another (swapped for
  a link after the session asked) is neither trusted nor opened, and the path checked is the one handed on to open,
  never resolved anew.
- Trust Folder and Open shows only for a folder the agent hasn't been trusted with, naming the folder in full (the home
  folder as ~), and records that trust as it opens, as the new conversation card's Trust and start does: your press is
  your yes.
- Which session asked for a tab is kept only to place the new session's row: written only by this module once the tab
  has opened, read back only when its ids are plain and its file is named for its session; nothing that decides what a
  session may do reads it.
- A start's words always reach the agent as its first message, never as an option (the agent's command ends its options
  before them), and a tab a session asks for is refused when its first message starts with `-`, `/` or `!`, so a
  session's words never run as a command under a plain Open.
- panel.log says which session asked for a tab, the folder's short name and how it went, never a word of what it asked.
