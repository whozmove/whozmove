# The list

Every Claude Code session on your Mac, in Claude Desktop and in the terminal, one row each, with whose move it is.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="../readme/hero-dark.webp"><img src="../readme/hero-light.webp" width="100%" alt="The Whozmove panel beside a terminal with Claude Code sessions in its tabs: a request allowed on its row, a reply coming in and its row moving to the top, and a press bringing that session's tab forward"></picture></p>

## How tall it gets

The panel grows with the list until the header and the list together are 640 points tall, then the list scrolls. A
line under the header, a new conversation's card and the strips at the list's foot come on top of that. The panel ends
high enough above the screen's bottom for the [usage card](usage.md) under it to open whole, so a panel dragged low on
the screen gets shorter, and its list scrolls sooner, unless it's dragged so low that only its header, the lines under
it and a row fit: those always show whole.

## Its order

- One list, the same for everyone: grouped by **project**, the projects A to Z so they never move, each with its
  conversations newest first, as a chat app's, and a ＋ that starts a new conversation there (⌥-click: in the
  terminal). A group's header says only its name. The sessions a session starts by itself sit right under it: [Main
  sessions and what they start](#main-sessions-and-what-they-start).
- Each group folds with a press on its header. A folded group hides all its rows, even one that
  needs you, and its header says how many wait on you: "shop › 2 wait on you", in your move's amber, or in a request's
  colour while one of them asks for your OK. Opening it shows them. A request in a folded group still comes out beside
  the folded panel and counts in the menu bar. A conversation you start in a folded project opens it, so you see it
  start.
- A conversation goes to the top of its group whenever a message comes: Claude's reply, a request or question, or
  yours, from the panel, Claude or a terminal. While Claude works, its row stays where your message put it; its steps
  never move it. Nothing is lifted for waiting on you: its bubble, its dot and the count beside the pawn say so.
- A row you press (to open it, answer it, or run a step or Deploy) stays where it is, showing what it does there,
  until you've moved on from the panel: your pointer off it (and moved, when the panel shrank under it or one of its
  menus closed there) and none of its boxes typed in. Then it goes to its place.
- Once a conversation is idle (read, with nothing new for a day), it goes below the rest, so a reply you haven't read
  never sits under one you were done with.

## Whose move it is

Its dot says whose move it is: a pulsing red-orange one for a request or question, amber for a reply you haven't read,
which stays so until you've read it, an empty amber ring once you have, and grey while Claude works or once it has
been quiet for a day. A working session's dot fades on and off.

What a session runs in the background goes round its dot: a small mark for each job, an agent or a command left running
(a dev server, a test watcher; Whozmove's own wait isn't one, as its row says what it waits on instead), up to three, on
a ring that turns slowly whatever the dot says, and keeps turning while the session waits on you. A line under Claude's
says what they are ("Running npm run dev · vitest --watch"), with how many first once there are more than three. When
Claude has replied but agents it started are still at work there, the session takes your messages straight away, but it
isn't your move yet: its reply shows as usual, and isn't counted as waiting for you until those agents are done, when
Claude picks up what they found and replies again. A command left running doesn't hold it: one may run all day. With
reduced motion, the marks stand still, and fade in and out as jobs start and end.

A session waiting on someone else (a review of its pull request, a merge) says so where its row says how things stand,
**Waits on #12**, and carries on by itself when that comes: [Waiting on someone else](waiting.md).

Opening a session here, being on it in Claude, Ghostty, iTerm2 or Terminal for a couple of seconds after it replied (watching the
reply come in counts), or writing to it counts as reading its reply; for a session in another terminal, only opening
it here or writing to it does. Another session writing to it doesn't. A reply to a message from another session went
back to that session, not to you, so its dot is never filled amber; a question the session asks you itself still is.

A label's colour says whose move it is:

| Colour | Meaning | Labels |
|---|---|---|
| red-orange | blocked or broken: fix it | a request or question waiting |
| amber | your move: a routine next step | a reply you haven't read |
| cream | work underway | "Claude", beside what it's doing |

## One thing under each name

A session's name is the one Claude Code gives it. A teammate Claude Code opens in a tmux pane or an iTerm2 split has the
name its lead gave it ("reviewer"), not its folder's.

Every row is short: its name, after it the ticket it works on or what it looks after, its job's track and its time,
and under them one thing, each said once:

- **What it wants of you**, in a bubble, when it has handed you a task or its job waits on you, with the one button that
  does it at its end. Claude's line isn't over it: the bubble says it.
- **A request's card**, which says what it would run, with no line over it.
- **Claude's line**, only where nothing else says it: what it asks when there's no card, or its finished line on a
  reply you haven't read, until you've read it.
- **Nothing** while it works (its time stays on its title line) or once its reply is read.

**The row you're on keeps its tools.** The session in front in its app (see [The session you're
on](#the-session-youre-on)) keeps, under its short lines, its pull requests, what isn't committed and its next steps,
then its model, effort and mode, its context ring, how compacting at a break last went ("Couldn't compact"), where it
runs and Deploy, so the session you're working in is the one you can steer from here. As you move to another session,
its row opens out and the one you left goes short.

What a short row has no room for but you may need says so under its name instead, when nothing else is there: a
session that has stopped, that pressing it carries it on, and one started before Whozmove's update, with Reload. A
conversation still starting from the panel shows whole, saying how that goes.

## The last exchange, as a chat

A chat beside the folded panel is a row whole: your message, and below it Claude's line. While Claude works, its
"Claude" label fades in and out in cream (a warm dark brown on a light panel) and the line says what it's doing, timed
from your message like Claude's own progress row: the command's description ("Run the tests"), "Reading app.ts",
"Editing styles.css", "Searching the web: …", "Calendar: list events", and so on. As in Claude, the latest step stays up
while Claude thinks, and the reply takes its place at the end.

Both lines stay from turn to turn, so your message, each step and the reply change the text in place, and Claude shows
thinking the moment you send. New text writes in from the left once the old has erased from the right, and the next
step keeps what it shares with the one before ("Reading …"), rewriting only the rest. A step shows once it starts
running: a hook can't see it while Claude is still writing it.

### Hiding the conversation

Turn off **Show Conversation Text** in Settings, and rows show no one's words: not your message, not one another session
sent, not Claude's replies or the step it's on. Each row keeps its name, its dot, its time (on the title line, while it
works too) and its buttons. What needs you stays: a request or a question keeps its card, so you read what you allow
(and beside the folded panel, its few words: "Wants to run a command"), and so do what you just answered, compacting, a
conversation still starting from the panel, what runs in the background, and a line saying what you're asked to do. It
holds in the list, and on the chats beside the folded panel; with it off, VoiceOver reads each dot's state in words.

## The rest of a row

The row you're on, and a chat beside the folded panel (a row whole), have two lines more:

- **Open PRs** the session created or worked on, at the start of its work line, up to three; past that, "+2 more
  open". Rest the pointer on one a moment and its details open (state, author, `+/−`, files); on "+2 more open", the
  rest of them, each opening on GitHub when pressed. The rest of that line, what isn't committed and the next steps, is
  in [Changes and next steps](changes-and-next-steps.md).
- On its bottom line, how the session's agent is set up at its start (see
  [Model, effort, mode and compacting](model-and-compact.md)), and where it runs at its end: the session's **branch**,
  in purple with a worktree icon when it runs in a worktree, or its folder outside git. Its details say the app it
  runs in, its project, that it's a worktree of it and on which branch, and its folder. Short of room, a long name
  shortens first, to about a dozen letters, then the effort and the model, each going whole, with its "·", once it
  has no room for a letter; the name keeps those dozen letters (a shorter one stays whole), so you can always tell the
  rows apart.
- **A task the session has handed you** in Your Move, under its name, in a bubble of your move's colour, with Your
  Move's raised hand or its ticket's priority: "Try: Passkey sign-in", and "+2" when more wait, with the one button
  that does what it asks at its end (Deploy, Copy, the plan, the prototype). Press its words to open Your Move at that
  task ([Your Move](your-move.md#on-the-sessions-row)). While it waits, the row shows no other Deploy or context ring.
- **A plan Claude waits on**, in the same bubble: **Plan** and the plan's title, ending in the plan button, which
  opens it beside the list to approve or send back ([Plans](requests.md#plans)).

## A row's details

Rest the pointer a moment on something on a row that has more to say (a pull request, "+2 more open", the numbers, where
it runs, "Open twice", Create PR, or a job's track) and its details open inside the row, under its
own lines; the rows below move down by their height, and nothing is laid over the list. Each starts with a line saying
what it is, then its title, what it says, and what you can do. Near the panel's foot, once they've opened, the list
scrolls just enough to show them whole. Move on and they fold away; move down onto the rows below and those stay where
they are, or, near the list's top, close up once, never leaving a gap. Pressing Create PR or "+2 more open" opens them
at once, rather than the session. The same goes for a chat beside the folded panel. [The details
part](../../parts/details/README.md#rules) has the rules.

## Jump to a session

Click a session to jump to it: Claude Desktop opens it (launching Claude if needed), Ghostty switches to its tab (and
its split, in a tab with several), and iTerm2 to its window, tab and pane, its hotkey window too (but not one that
floats over every Space, which iTerm2 doesn't let scripts reach), and Terminal to its window and tab, out of the Dock if
it's there. When iTerm2 has quit while its sessions live on, the click starts it, and the next one, once it has taken
them back, goes to the session. In Ghostty and iTerm2 it does even while another app's window is above the session's,
over it or beside it, without that app being in front (as Arc's single-page windows can be): the session's window comes
up. The keyboard goes with it, even right after you've typed in the panel, so you can type there straight away. The
first time a click goes to a session in Terminal or iTerm2, macOS asks whether Whozmove may control it: that terminal
comes forward meanwhile, and the session's tab once you allow it. If you don't, the row says where to allow it, with
**Open Automation Settings**, which opens that pane in System Settings, and says so again at a click from another app.

A session running in the background (`claude --bg`, or one you moved there) has no tab of its own. Clicking it brings
forward the tab showing it: one running `claude attach`, or a tab where you opened it with `/resume` (the newest, when
there are several). That tab counts as the session, so with it in front, the background session's row is the one marked,
not a row of its own. When nothing shows it, or no app holds the tab showing it (one in tmux or over ssh), or that tab
is paused with Ctrl+Z, the click opens a new tab in the terminal new conversations start in, in its folder, running
`claude attach` for it; a second click while it opens opens nothing more. If nothing shows it and Claude Code's record
of it has an id that can't go into a command, no tab opens, and the row says to find its id with `claude agents`, then
show it with `claude attach` and that id, with **Find Its Id in a New Tab**, which opens a tab in its folder running
`claude agents` and leaves your shell there, so the id stays on the screen and you type `claude attach` right there.
Nothing is typed into it from the panel (its model, effort and mode, Compact, words or next steps), as keys reach it
only through a tab that can stop showing it: do those in that tab. It can't be ended from Sessions on the panel's back
either: `claude stop` ends it.

## Bring a session forward with two keys

Pick a session in Settings ▸ **Bring Forward**, and holding **Fn + Option** (or the keys you pick there) for a moment,
from any app, brings it forward as a click on its row does, and that's all. The pick can be any session running in
Ghostty, iTerm2, Terminal or Claude Desktop, or **The Chief** while a session is leading a team for you, whichever one that is.

To speak to it, hold Fn + Option and the session comes forward; then speak with your dictation app's own keys, and your
words go into it, as into any app in front. Whozmove only looks at its keys, so they still reach every app.

The keys count only held with no other key pressed, so a shortcut typed with them, such as ⌥fn⌫, brings nothing
forward. Fn is sent by Apple's keyboards (the Globe key); many others keep it to themselves, and then the keys do
nothing. Whozmove sees only which of those keys are down, never what you type. When there's nothing to bring forward
(the session isn't running, or no session is leading a team), you hear a beep, and its row, or the line under the
header, says why.

## The pointer

Over anything in the panel a press does something with (a row, a button, a step, the ring), the pointer turns into a
hand, and over text you can select or type in, into a text cursor, while the app you're typing in stays in front. It
does so through a setting macOS doesn't document, checked on macOS 26.2: should a macOS update take it away, the
pointer stays an arrow and nothing else changes.

## The session you're on

The session **you're on** is marked, and scrolled into view as you switch: the conversation open in Claude, or the
session in the Ghostty, iTerm2 or Terminal tab you're looking at, whichever of those apps you were in last.

**Its row stays in view.** Scroll the list past the session you're on, or let the list move its row out of sight (to
the top as a message comes in, say), and the row holds on at the top of the list (or at its bottom, while it's further
down), folding a line at a time until its name, Claude's line and where it runs are left, and the rest of the list
goes under it. However quickly the list moves, the lines fold one after another, catching up within a moment. Back in
view it opens out and glides into its place again; press it to scroll back to it. Switch to another session and its
tint moves over to that one's row as it slides away. A row you're typing in, or one too tall to show whole, goes out of
sight as any row does.

**Stop near an edge, and it goes the rest of the way.** Stop scrolling with the row you're on close to the top or
bottom edge it's heading for, and once your scroll has come to rest the list goes on the last bit by itself, so the row
is right at the edge. Scroll it away from an edge and it stays where you leave it. It happens only where the list can
scroll that far, and scrolling again takes over at once.

## More room for the list

A thin line under the header shows only while the list is scrolled under it, and goes when you're back at its top.
With a line or a card under the header (setup, notifications, a new conversation), the line is under the lowest of
them instead. The panel's back and the page beside the list (Your Move under its strip) do the same.

The header stays as you scroll the list down until the row you're on reaches it and has folded down there; scrolling
on, that row pushes the header away, and it stays away, even part-way, until you've scrolled back to the top of the
list. While it's gone, Whozmove peeks out beside the panel's top corner, on the side facing the middle of the screen:
it looks up as your pointer comes near, blinks slowly when you rest on it, and flicks an ear when something new needs
you. Press it and the panel folds round it right where it is; drag it to move the panel. Opened again, the panel grows
round it, the header back.

## Flick the panel away

A quick sideways two-finger swipe on the panel pushes it off that side of the screen, and Whozmove peeks out from the
screen's edge; press it (or **Show / Hide Panel**, or ⌃⌥N) and the panel slides back where it was. Or swipe sideways
with two fingers on Whozmove there, toward the middle of the screen: the panel comes out with your fingers, and goes
back where it was once it's a third of the way out, or flicked. Swiped toward the edge, Whozmove gives a little and
springs back. Only Whozmove gets the swipe, never the app under it. Up and down still scroll the list, and while
you're typing in one of its boxes, a sideways swipe stays the box's.

## Sessions that have ended

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="../readme/restore-dark.webp"><img src="../readme/restore-light.webp" width="100%" alt="A grey row for a terminal session that ended a day ago is pressed, and the conversation carries on"></picture></p>

Claude Desktop conversations stay listed after Claude quits (those active in the last 3 days), and so do terminal
sessions once they've ended (their tab closed, the terminal quit, the Mac restarted): grey, with what they last said.
Click one and it carries on where it was, in a new tab of the terminal it ran in (else the one New Conversation starts
in), in its folder, under the same conversation; if Claude Code doesn't carry it on there, the row says so. One you
left with `/clear` stays gone. Each of these rows says **Stopped · press to carry on** under its name, when nothing
else is said there (a team member's row says where its job stands instead, and a chat beside the folded panel says it
after any pull requests).

## A conversation open twice

A conversation open in two places at once (resumed in a second tab while it still runs, or open in Claude Desktop and
a terminal) is one row, which follows the copy that needs you: one asking you something, then one at work, and
otherwise the one it followed already. Pressing it opens that copy (in Ghostty, a tab at work is told from one that
isn't, but two that aren't look alike, so then it may be either), and either of its tabs in front marks it as the one
you're on.

An orange icon of two windows, after the time at its top right, says so in words, "Open twice" (or "Open 3 times"), and
its details say where else it's open: each copy knows only what was said in it since the second opened, so close one
when you can. **Close the other copy** in them closes those in other terminal tabs, once Claude isn't working in
them.
While another copy runs in a terminal, the panel types nothing into it; while one is open in Claude Desktop, only its
mode can't be changed from the panel. Deploy and next steps wait while any copy is at work. A copy paused in its
terminal (Ctrl+Z) is named too, but holds nothing up.

Moving a session to the background leaves its old copy running in its tab, under the same name, until you close it,
and messages sent to that name may go to it. That old copy is shown inside the background session's row the same way,
with its own words, and **Close the other copy** closes it, once Claude isn't working there; it never closes the
background session, nor a tab showing it. Until it's closed, its tab can look like the one showing the background
session: if a click may have brought the old copy's forward, the row says so.

## A session paused in its terminal

A session paused in its terminal (Ctrl+Z) gets nothing typed into it: its menus and next steps say to bring it back
with `fg` first.

## Main sessions and what they start

A session you start is a main session. A session it starts by itself sits right under it, indented, by its own name: a
teammate Claude Code opens in a tmux pane or an iTerm2 split, a session it starts in the background (`claude --bg`), a
`claude` it runs from its shell, a conversation Claude Desktop starts from it (its Start session), a tab it asks
Whozmove to open, and a lead's team members. Each one is a whole session, with its own dot, cards and Take Me There.

- The main session's title line ends with a chevron. A press folds its helpers or shows them again, and it stays as
  you left it. Folded, a helper that asks you something still shows, and the chevron turns amber while one does; a
  helper with only a reply to read folds away with the rest.
- A family moves together: it's placed by the newest message among it, so a helper's request brings its main session
  and the rest of its helpers up with it.
- A helper that has ended shrinks to one grey line in its place, its name and its last reply, until your next message
  to its main session.
- A tab opened another way (by the terminal app directly, say) stays a main session of its own, as nothing shows who
  opened it.

### A tab a session asks for

A session can ask Whozmove to open a new tab with a new session in it. Its row shows a card, **Open a tab:**, with the
words the new session will start with, where it opens, and **Open** or **Not Now**. Nothing opens until you press
Open; the new tab then opens in the terminal the asking session runs in, else the one picked for new conversations,
and comes forward. Whozmove keeps which session asked for it, and shows its row with that session's helpers where the
list can: under the asking session, or under its main session when that one is a helper itself; a session the team's
areas place stays where they put it. In a folder Claude hasn't been trusted in yet, the card names the folder in full
and the button is **Trust Folder and Open**. While the tab opens, the card says what it waits for (macOS may be asking
whether Whozmove may control the terminal), and **Not Now** gives it up. If the folder has changed since the session
asked (it may have been swapped for a link elsewhere), nothing is trusted or opened: the card says so, with **Not Now**
alone, and the session should ask again. If the tab can't open, the card says why, with **Try Again**.

## With a team

A session can lead a team of other sessions for you: usually the one you talk to, handing out work to the others, each
in a worktree of its own. When it keeps a team file, its members sit under it in its project, as any session's helpers
do, in the same short rows as every other, saying who does what, what each needs from you, and where each job stands.
Without a team file, or while none of the team is listed, the list is its projects alone.

### Who's where

- On top, with no header, the session you talk to, marked **Chief**, when the team file names it apart from the one
  running the team. Otherwise the session running the team is marked **Chief** in its project.
- The session running the team, in its project, with its members under it. A member's row shows the name the file
  gives it to show, when it gives one, else its name in the team, and the tag the file gives it, in the look of the
  Chief mark ("Product"), else what it looks after; the one running the team can have a tag too. A member in one of its
  project's areas stays in its area.

Your own sessions stay under their projects, the ones the session running the team keeps an eye on among them. Another
session open where one of the team works says whose folder it's in ("In Wren's folder"); once it has ended, it isn't
shown, as the member's own row stands for that folder, unless it asks you something, you're on it, or it changed that
folder's files after the member did, and none of its replies waits on you.

A member is its workspace, the folder the team file records for it alone. A session running there is that member,
under its name, with its job: the one the file records while it runs; else the one that was the member, or the same
tab's conversation after you clear it (/clear); else the one opened first. So clearing a member's conversation, or
opening a new one in its workspace after the old one has closed, keeps the member's row. Close the member's tab, with
nothing else running there, and its row stays where it was, shown as ended: its last conversation there, the one that
was the member (else the one the file records, else the one that moved last). Pressing it, or Take Me There on the
Team Board, carries that conversation on. Each other session running there stays under its project, says it's a
duplicate ("Duplicate of Wren"), and, under its name, "Close the previous session" (on the one opened first, "Close
this one, the previous session"); pointed at, it says which session is on Wren's row. Close the earlier one, and one of
the others carries on as Wren. The folders of the session running the team and of the one you talk to, and a folder
two of the team share, have no seat: another session there is said to be in it.

The members fold under the session running the team as any helpers do. Inside each project, the newest message comes
first.

### The session running the team

With no separate session you talk to in the team file, the session running the team is marked **Chief**, in its
project. When the file names another session you talk to, which passes your words on to it, that one is on top,
marked **Chief**, and the session running the team stays in its project, unmarked. Either way, the session running the
team says how many jobs wait on you, in one number, and how many are at work:
"● 3 need you · ● 2 moving", the first dot in the colour of the most pressing of them (a request's for a Critical or P0
one, your move's for P1, an empty ring for P2); the bubbles on the rows below say which. A job waiting its turn at a
step nobody works on ("Ready to try") isn't counted as at work. Only the counts there are show: with nothing waiting
and nothing at work, it says nothing. When it names the next thing for you to look at, that's its line under its name,
in a few words, as a member's ask is (giving way, as that does, to something to put right), its button taking you to
the member's session it's for, and its counts are on [Team Board](team-board.md).

### A team member's row

- **Its title line**: its name, as the team names it (not its tab's), then, right after it, its ticket's key, or,
  with no ticket, its job's id ("j12"), in the same place and look, what it looks after, its job's steps as a short
  track, and its time. The track is one bar, the same length whatever the number of steps: what's done in grey, then
  the step it's on in the colour of whose move it is (yours, at work, or idle: idle too while the job waits its turn),
  never thinner than a dot, and what's to come faint. A job of one step has none. VoiceOver says where it stands in
  words: "Step 4 of 6, Your try".
- **The line under it**, the first of these that applies:
  - What its job wants of you, in a few words, when it's your move: "P1 Try the search box", in a bubble in the
    colour of how pressing it is (red for Critical and P0, amber for P1, grey for P2), its priority named first.
    Each session says its own: the bubble never says the lead passed it on. **+2** says it holds up two more jobs.
    At its end is its one button, for what the step asks of you: Deploy for a try, when there's a build to put in
    place; the plan's mark for a plan and the prototype's for looks to pick, which open them beside the list
    (below); otherwise a button that takes you to the member's session, where it waits: ? for a question, an eye for
    something to look at, and ↗ for anything else. The plan's mark takes you to the member's session only for a yes
    to a merge, or a plan's step with no plan to show. While it waits, the row shows no other Deploy or context
    ring: the ring and Deploy come back once it's answered. One in your move's colour gives way while the row has
    something to put right, such as Compact at Breaks' "Compacting stopped part-way", or a deploy's note, and comes
    back once that's gone. While the member works on one job and another of its jobs waits on your try or your yes,
    that one's ask is the line, the same way, with its button (Deploy for a try): the track stays on the job it's
    working on, and that job's details open from the track.
  - Any other note on the row, such as a plan sent back for you, or a task the session has handed you itself in Your
    Move, with its own button at its end ([Your Move](your-move.md#on-the-sessions-row)).
  - Quietly, where its job stands: "Up next: after the search box", "On hold: until the fonts land", "Build: pick the
    fonts", or the step a job waits its turn at ("Ready to try"), in the few words the team file gives, or the stage
    alone; or what the file says the member is busy with apart from its jobs, such as "Reviewing: Wren's search box". It
    has no context ring or Deploy. A member at work on one job speaks for that one, never another of its jobs waiting
    its turn.
- **What the session asks you itself**, a request or a question, shows with its card as on any row; meanwhile the line
  saying where its job stands steps aside. A plan it waits on is its job's bubble's to ask: the plan button at the
  bubble's end opens the plan beside the list, with **Approve** there (or only to read, once it has stopped asking in
  the panel: [Plans](requests.md#plans)), and the plan's card doesn't show. A look's prototype button opens the
  member's newest prototype there too. So does another of its jobs waiting on you for a plan or looks, the same button
  whatever the session is doing. Once the session has stopped (waiting on you, idle at its prompt or in its shell),
  that's the plan or looks it stopped on; while it works, it's the newest plan it showed you that wasn't approved,
  only to read there, with **Take me there**. A step that asks you to approve something that isn't a plan (a yes to a
  merge, say), or a plan's step with no plan to show, still takes you to the member's session.

### Whose move it is, with a team

Each row's dot says whose move it is, as on any row: a team member's reply to a message from the session leading the
team, or from any other session, went to that session, not to you, so it counts as read. A question the member asks
you itself still waits on you, and so does a reply to you that you hadn't read when the message came, until that
conversation ends: a conversation that has ended in a team member's folder, or in the folder of the session leading
the team or the one you talk to, is the member's history, and none of its replies waits on you. The project's own
folder is the exception: your own conversations are there too, so one that has ended there still waits on you as it
would without the team.

### A job's details

Resting on a job's track, or its line under its name, opens its details in the row: the step it's at and for how long
("Build for 30m · moving"), or, while it waits on you, how long it has ("Waiting on you for 30m"); the job's title (a
short one in bold) after its ticket's key, else its job's id ("PAY-219 · Saved carts"); what's wanted of you in
full; and its steps as
a line of circles: those done grey with a check, the one it's at larger, in the colour of whose move it is, those to
come after it, each named under its circle while there are six or fewer (past six, only the step shown is, and it says
"7 of 12"). Under the line, the step it's at: "Now · your move", "Now · at work" or "Now · waiting its turn", who works
on it (you, or its member while it's at work) and, on a step of yours, what moves it on ("You say it works → Your yes").
Press another circle to see that step instead: one done says "Done", one to come its order ("Next", "2nd from now"),
never a time, and "You" on a step that's yours. On the Chief's row, they say "Next for you", the job it's for, what's
next in a few words with the whole of it under them, and the counts in words. They come from the track and that line
only, so moving down the list doesn't open every row on the way. In an area, when another session there is changing a
file this one is changing too (not yet committed), a line under them says so: "Also changing cart/total.ts: coupon
rules".

### A team's areas

When the team file names a project's areas ([the team file](../reference/team.md)), each area is one row in the
project's own group, where its newest session would be, with your own conversations there beside it:

- **One session in it:** that session's row as ever, named for the area, its ticket's key (or its job's id) after it.
- **Several:** a row of the area's own: "Checkout · 3 sessions", one track filled to how far they are together, with no
  step marked, and the ask of the one that needs you most (a request for your OK, then a job's step, the most pressing
  first, then a reply to read). It has no model, effort, numbers, Deploy or other controls of its own: each session's
  row keeps them. "3 sessions" is in your move's colour while another of them waits on you too, and in a request's
  colour while that one is a request. With all of them at work it's quiet with the working dot; with all ended, the
  stopped dot. A press on it goes to the session whose ask it shows; Allow and Deny on a request there answer it.
- **Its sessions:** rest on its count or its track a moment, or press the count, and they come in right under it as the
  list's own rows, a little in, the one whose ask it showed first. Its ask moves down onto that session's row as they
  come in, and back up as they go. The area's row then lends nothing: each says its own. Move off the area and its
  sessions, or press the count again, and they fold away, the row under the pointer keeping its place. While you're on
  one of them, they stay open, so it keeps its controls.
- **Nobody in it now:** a quiet line at the project's foot ("Help pages · Nobody now"), folding with the project.
- On a row in an area, a ticket's tag shows its key alone, where it stands being on its card, a point away. A folded
  project's header counts each session waiting on you once.

### Beside the folded panel, with a team

What needs you still comes out beside the folded panel, with its whole row, so it says what's new: the reply, or what
it asks, under the member's name in the team. A reply to the session leading the team doesn't come out. There a
member's job waiting on you isn't said on its row; a task the session has handed you is, with its one button at its
end. See [The folded panel](folded-panel.md).

**Up next**, at the end of the chief's line, opens every session working now and what waits, in the team's order, by
goal, beside the list. While Working on Whozmove ▸ Show Team Board is ticked it says **Team Board**, and opens every job
of the team: [Team Board](team-board.md).

How the team file is laid out, for a session that keeps one: [The team file](../reference/team.md).

[All of Using Whozmove](README.md) · [Back to the README](../../README.md)
