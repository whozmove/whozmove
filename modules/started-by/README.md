# Started by

Puts every session another session started right under the session that started it in the list. A session you start
is a **main session**; one it starts by itself is its **helper**: a teammate in a pane, a session it runs in the
background (`claude --bg`), one run from its shell, a tab it opened through Whozmove, and, for a session leading a team,
its members. Each helper sits under its main session by its own name, a little in, and travels with it:

- the family is placed by the newest message among it, as one row would be, so a helper's request lifts its family as
  a request lifts any row; while a row of it is held (one you pressed, which keeps the place you saw it in), the family
  goes where that row is;
- a helper's helper goes under the same main session, one level only; a helper whose starter isn't listed is a row of
  its own; a row that names itself as its starter, or a chain of starters that comes back on itself, ties nothing;
- a chevron ends the main session's title line, down while its helpers show and turned while they're folded; a press
  folds them, or opens them again, kept across launches. Folded, a helper that needs a press (a request or question, a
  job's step on you, or a card on its row for you to press, whichever module's) stays in view and is counted as asking,
  and the chevron turns amber while one does; one you're on or have just pressed stays too. A helper with only a reply
  to read folds away with the rest;
- a helper that ends shrinks to one grey line in its place, its name and last reply muted and its dot a stopped
  session's (but while its reply waits on you), until your next message to its main session. An ended teammate is its own kept row, greyed, and a press carries it on as on any stopped row; one
  in the background or run from a shell has no row of its own once it ends, so the page makes one from what it last
  saw of it, until then or until Whozmove starts again, and a press on it takes you to its main session;
- the chevron draws no words, but VoiceOver hears "Show 3 helpers" or "Hide 3 helpers" on it, then "1 at work" and "1
  asks you" while some are, or "done" once every one has ended; "started by" its main
  session's name on a helper; and "ended" on a grey one.

A member in one of its team's areas stays in its area's row, as the team's areas place it. The session you talk to,
which a team puts on top above the projects, keeps no helpers under it there: one it started is a row of its own.

## Its pieces

- `page/started-by.js`: the rules, in plain functions.
  - Which session started a row (`starterOf`): the tie Claude Code or Claude Desktop records, `startedBy`; else the
    session that asked Whozmove to open its tab, `openedBy`; else, on a row this module made, the starter it had; else,
    for a team member, the lead whose `team.leads` names it (`leadsOf`). Never itself.
  - Each row's main session (`mainsOf`, `topOf`): the top of its chain of starters among the rows listed, one level;
    a chain that loops makes each row in the loop a main session of its own. A row a module places itself
    (`placesItself`: one that stands for several sessions, which says the rows it takes the place of in `was`, as an
    area's row does, or a member in one of its team's areas, `team.area`) is neither under another nor has rows under
    it.
  - The list's families (`helperGroups`, in `core.topGroups` after the team's groups and areas): every row as placed,
    each family together where its first-placed row is (where its held row is, while one is), the main session first and
    its helpers after it in the order placed, each under its main session's project; folded (`shut`), only the helpers
    kept while folded (`keptWhenFolded`: one that needs a press, which asks the row part whether a card wants the
    helper's row, `cardWantsRow`, naming no card, or one you're on or just pressed); an ended helper gone once your next
    message to its main session came after it ended (`goneAfter`, `endedAt`), unless `keptInView` holds it, which also
    keeps one whose reply you haven't read. Each row
    it moves or marks is a copy with `family` on its session: `{helpers}` on a main session (its count and whether
    they're open), `{under, ended, made}` on a helper.
  - The count (`helperCount`: how many, at work, asking, done) and its words (`helperWords`), which the chevron's
    VoiceOver label says.
  - What the page remembers of each helper it has seen (`rememberHelpers`), in its memory only: its starter, what its
    row last showed while it ran, and when it ended, as the page saw it stop or leave the list; kept until your next
    message to its main session after that, or while it has no main session listed. And the rows made from it for
    helpers that ended with no row of their own (`madeHelpers`): closed, no process, no app, its own id, and
    `madeHelper`, its starter and when it ended.
- `page/started-by-view.js`: drawing them, and what they plug into.
  - `core.updating` remembers the helpers, `core.moreRows` adds the made rows, and `core.notYoursToRead` says a made row
    has nothing in it for you to read.
  - `core.topGroups` places the families; `core.rowLooks` keeps each main session's name as its row is drawn (a lead's
    as the team names it), which its helpers say they were started by, and which main session a made row presses
    through to.
  - `core.slots.rowClass`: `sb-helper` on a helper, `sb-ended` once it has ended (with the row part's `dot-stopped`, its
    hollow dot), `sb-made` on a made row.
  - `core.slots.titleEnd`: the chevron (`.sb-count`, with `asks` while folded with a helper asking), a press on which
    (`core.presses`) folds or opens the helpers, kept in the page's store (`helpersShut`), drawn on the next frame, the
    main session's row kept still on the screen (`core.keepStill`); `core.pointerTargets` lights it as it's pointed at.
  - `core.slots.brief`: an ended helper's last reply after its name (`.sb-said`), but where Claude's line says it, or
    while Show Conversation Text is off; and, said aloud only, who started it and that it ended.
  - `core.rowNotesLast`: an empty note of its own on an ended helper, so nothing more is said under its one line (the
    stopped row's "press to carry on", which its tip says), but any other module's note there first.
  - `core.swaps`: the count and the grey reply cross-fade as they change.
  - A press on a made row (`.row.sb-made`, added once every module's own is in) opens its main session, as a press on
    that session's row does.
- `page/started-by.css`: the indent (`--helper-indent`, the token a team's area's sessions share) and the line from the
  main session's dot to the helper's, the chevron and its amber, and the grey line, in the panel's tokens (its stopped
  dot is the row part's).
- `module.json` lists them for tools/page.sh, after the team's (order 26), so its families take the rows the team's
  groups and areas leave.

`tests/test.sh` runs its cases (`page-cases.js`, with the page's scripts, in macOS's jsc), compared with
`page.expected.txt`. tests/panel-cases.js has the list as drawn with families in it.

## Rules

- **A tie is shown only when the app proves it.** Which session started which is the rows' (`startedBy`, `openedBy`,
  `team.leads`): nothing here guesses one from timing, folders or names, and a tie only places a row. Nothing reads it
  to decide what a session may do.
- **Anything asking you is never hidden.** Folding keeps a helper that needs a press in view, and the chevron turns
  amber while one does; an ended helper whose reply you haven't read keeps its line past your next message. A reply to
  read alone doesn't keep a helper in view while folded: it shows again when you open them.
- **Every helper is a whole session.** Its dot, its cards, its notes and Take Me There are its own, as on any row; this
  module adds only its place, its indent and, once it has ended, its grey line. A made row stands for a session that's
  over: it has no process and nothing to read, and a press on it goes to its main session.
- **What it remembers stays on the page.** What the page last saw of each helper is in its memory only, never written
  anywhere, and goes once its grey line goes, or as Whozmove starts again; only which families you folded is kept
  across launches.
- **Names and replies are text.** A helper's name, its reply and its main session's name go into the page escaped.
- **No motion of its own.** Rows moving under their main session, folding and greying move as the list's rows do
  (parts/morph), and under reduced motion are simply drawn as they end up.
