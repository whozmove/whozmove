# Install

Whozmove setting itself up each time it opens. An install from Homebrew only copies the app, so everything the
install script did happens here, as the app starts: it notes where it runs from, looks for the agent, waits for
Apple's command line developer tools, which only the agent's sessions need, and puts its hooks into the agent (Claude
Code's plugin) or brings them up to date there. When it needs something from you, a line under the header says so,
with the button that does it where there is one, and the panel's back keeps the same buttons: on Git's page for the
developer tools, and on the page the agent's settings go on for its hooks (Claude's, for Claude Code).

## Its pieces

- `app/InstallModule.m`: its face for the core (contracts/Module.h). At launch it finds the agent that takes the hooks
  (`AgentInstall`, contracts/Agent.h) and starts the check; each tick, while the check waits for the agent or for the
  developer tools, it looks again every 10 seconds, and once the agent has said how the hooks stand, whenever the
  agent's stamp changes (`hooksStamp`) and every hour (every 5 minutes for an agent without one), so hooks turned off or
  taken out there while Whozmove runs show on the line, and the next session waiting to reload goes
  in (`Reloads`), whose rows it marks once the rows are whole; it tells the line how things stand (`setInstall`), takes
  its presses (`install`), and adds its cards to the panel's back (`appEntries`): Apple's command line developer tools
  to Git's page, and Whozmove's plugin to the page the agent's settings go on (the agent's `appId`: Claude's, for Claude
  Code), under the agent's name. Its print modes are `--print-install`, `--print-updates`, `--print-install-cards` and
  `--print-helper-notice`.
  At launch it also has Whozmove Helper's copy put in place in Whozmove's folder (`PutHelperInPlaceNow`,
  app/shared/Helper.h), off the main thread, rather than as the first program starts, and while the copy can't be
  used (`HelperProblem`) it lists one notice (contracts/Notice.h), below.
- `app/Install.h/.m`: the check, in this order, on a queue of its own, one at a time, your presses included:
  1. How Apple's developer tools stand, wherever it runs from, for Git's page: in, missing, installing while
     macOS's installer for them is open, or checking while macOS couldn't be asked yet (`DeveloperToolsState`).
     Install has macOS open it (unless it's open, or they're in) and waits a moment for it to show. While it's open,
     and at the look after it closes, macOS is asked again at each look (`DeveloperToolsLookNow`), rather than at
     most every 5 minutes. A look that couldn't ask macOS at all (it didn't answer in time) asks again within
     seconds, then less often, rather than holding its silence as "none installed" for 5 minutes; until one answers,
     the line shows nothing and both cards say Checking…, offering no Install, as the tools may well be there.
  2. Only from an Applications folder (`InApplications`: /Applications or ~/Applications, at any depth). A copy
     opened where it was downloaded, from a disk image, from a build's folder, or from the copy macOS runs one of
     those from (App Translocation) sets nothing up.
  3. Where it runs from goes in Whozmove's folder (`app`), written whole, and only when it changed: the hooks record
     only while that app is there. Then Open at Login: on at the very first open, then as you set it, its login item
     put right for this app (`LoginItem`, below).
  4. Nothing more until the agent is on this Mac (`onThisMac`, found without running anything): Whozmove works
     without it, and the developer tools are only needed for its sessions.
  5. Nothing more until Apple's developer tools are in: the agent may run git, which until then offers to install
     them each time it runs. While macOS couldn't be asked yet, it waits as `checking`, which asks you for nothing.
  6. A build an agent made (build.json's `agent`, `BuiltByAgent` in parts/builds) leaves the hooks as they are, and
     says so where the hooks in place don't take it (the agent's `hooksTakePanel`): `agentNotTaken`.
  7. The agent puts the hooks in, or brings them up to date (`connect:before:from:`), from the copy this app carries
     (`Contents/Resources/plugin`), with your press on the line when it's the agent's (Add Back, Turn On, Try Again).
     Where the agent says they're in and they still don't take this Whozmove, it's `notTaken`.
  It also has the words for its cards on the panel's back (`ToolsCard`, `PluginCard`).
- `app/LoginItem.h/.m`: Open at Login, as a login item of its own, `~/Library/LaunchAgents/<bundle id>.plist`: what
  it holds (this app's program, run at load, restarted only after a crash, in your login session only, named for the
  app in Login Items), written only when that differs (a moved app gets a new one), and taken out. Install puts it
  right at each check, from an Applications folder only, with the choice in its record (`openAtLogin`): none recorded
  is the very first open, which turns it on. It's never loaded into launchd from here; taken out, its job is unloaded
  (`launchctl bootout`) only when this copy isn't the one launchd runs for it, as `launchctl print` says. launchctl is
  asked only through Install's stand-in, so the print mode never reaches your real login item. The pawn menu's Open at
  Login (`InstallModule`, `MenuSectionApp`, just above Quit) shows and sets it; one you turned off in System Settings'
  Login Items (`SMAppService`) shows unticked, and a press opens Login Items.
- `app/Updates.h/.m`: a newer Whozmove out, for a copy Homebrew installed (its receipt in the Caskroom names the tap),
read from that tap's cask, Homebrew's copy on this Mac and GitHub's raw file, the newer counting, against Info.plist's
version, part by part; never for a build from a checkout (its build.json). Looked at as the app opens, every 6 hours,
and at once when the receipt's date has changed (read once a minute), on a queue of its own; a missing file, no network
or a slow answer finds nothing, said once in the log. The line shows it once setting up needs nothing of you; Copy
Command puts the command on the clipboard (it never runs brew), and its × keeps that version away in `updates.json`.
Once Homebrew has put a newer version in place of this copy (its Caskroom links to it), the app restarts into it by
itself (`InstallModule`) when nothing waits for it (`RestartWaits`, a plain function), once per version: the version it
restarted for is kept in `updates.json` (`restartedFor`), so a copy that comes up still old says so rather than
restarting again, and it doesn't restart by itself when that can't be kept. A copy Homebrew didn't replace is told where
Homebrew's is. `--print-updates <case>…` checks it with sample receipts, casks and Caskroom links, and what a restart
waits for with sample rows.
- `app/HomebrewFacts.h/.m`: what it relies on about Homebrew: its folder, a cask's receipt (written last as a version
  goes in), a tap's cask on this Mac and on GitHub, the cask's version line, its Caskroom's link to the app, and the
  commands that update it and install it again.
- Getting this copy again (`WhozmoveAgain`, contracts/Module.h, in `InstallModule`): what the module offers the others
  for a part of the app that's missing or won't run (Keys' Betterleaks). For a copy Homebrew installed (its receipt),
  the button copies `brew reinstall --cask <tap>/whozmove`, as Copy Command copies the update's; else it opens the
  page releases are downloaded from (`kWhozmoveReleases`, in Updates). It never runs brew.
- `app/LaunchdFacts.h/.m`: what it relies on about launchd for the login item: the folder it goes in, launchctl, a
  job's name in your login session, and the line `launchctl print` names its process on.
- `app/ToolsFacts.h/.m`: what it relies on about how macOS puts the developer tools in: the command that asks for
  them, `xcode-select --install`, and the installer it opens, by its bundle id.
- `app/Reloads.h/.m`: the sessions that were running before the hooks went in (the record's `addedAt`, when they last
  went in from here; hooks found already in, with no `addedAt`, went in before any session now open), which run without
  them until they reload them, as the agent tells (`runsWithoutHooks:`: started before then, and nothing recorded since
  it started), once their first message is sent. Each such row is marked (`reload`); a press on one, or Reload Them for
  all, puts them in a queue, and each goes in once it's idle, one at a time, as the agent's own command
  (`reloadCommand`, `/reload-plugins` for Claude Code), typed through parts/send with the panel's typing checks;
  its result says whether it took (`reloaded:`). One that started working meanwhile is let go, and its row offers Reload
  again once it's done; one the panel can't type into (its tab isn't certain, a terminal it can't type into), or one
  whose reload Claude Code held back, is left for you: its row says what to type in it, and why, and Reload Them doesn't
  try it again. What's been reloaded is kept in Whozmove's folder (`reloads.json`), by session, as when: one reloaded
  since its process started has the hooks until it ends, even if they're taken out and put back meanwhile, so the panel
  opening again, or the hooks going in again, doesn't ask again.
- Its own record, in Whozmove's folder (`install.json`), not the app's preferences, which a print run's home folder
  doesn't reach: when the hooks were first found in the agent, so ones you take out aren't put back; and what the
  last check found and since when, so that time holds across launches while it stays so. Each outcome goes in the
  panel's log, once, until it changes.
- `page/install.js`: what the line under the header says for each state, its button and what a press asks, and whether
  it has a ×, and how a × holds (plain functions); `page/reload-row.js`: a session's mark at its work line's start, that
  it started before Whozmove's update with Reload to see its steps, and its note once it waits or reloads;
  `page/install-line.js`: drawing the line in its place under the header (`#install`, panel.html), where it takes the
  header's room from the list as a card there does, growing in, changing its words and folding away with the strips'
  helpers, its button, which waits from a press until the app says how it went (Copy Command doesn't wait: it says
  Copied a moment, its words cross-fading), and its ×; `page/install.css`, for what isn't the core's: the line is the
  panel's one-line message with the kit's × (controls.css). `module.json` lists them for tools/page.sh.

`tests/test.sh` runs `--print-install`'s cases, each with stand-ins for where the app runs from, whether an agent
made it, whether the hooks in place take it, the agent, the developer tools and macOS's installer for them, and
compares what each check found (and how
the tools stood, and whether since when it had been so was kept), what the agent was asked, how macOS was asked about
the tools and what was noted with `tests/install.expected.txt`, with every card `--print-install-cards` prints and
the way forward Whozmove Helper's line offers in each case (`--print-helper-notice`); and
what the line says for each state (`page-cases.js`, with the page's scripts) with `tests/page.expected.txt`; and
`--print-updates`' cases, sample Homebrew receipts and casks (Homebrew's copy and GitHub's, from the case), with
what each finds, and look by look through `Updates` itself: a build from a checkout never looking, a version put
away staying away until a newer one, a look GitHub doesn't answer keeping what it said last, a version installed from
your terminal found within a minute and not hidden by a ×, a restart that came up old saying so, a restart that
can't be noted not counted as done, and a copy Homebrew didn't replace told where Homebrew's is, or, when Homebrew's
link isn't Whozmove or can't be read, the command that puts it in again; and what a restart waits for
(`restart-waits`).

## What the line says

| State | The line | Its button | × |
|---|---|---|---|
| `added` | ✓ Connected to Claude Code: sessions you start from now on show here in full. | — | yes |
| `notInApplications` | Move Whozmove into your Applications folder, then open it again, to finish setting it up. | — | no |
| `noTools` | Install Apple's developer tools to see what each session is doing, and answer its requests here. | Install | no |
| `installing` | Waiting for Apple's developer tools to finish installing. | — | no |
| `agentNotTaken` | This Whozmove was built by an agent, so your sessions ask in their own tabs. Run ./build.sh in your own terminal to answer them here. | — | no |
| `notTaken` | You can't answer your sessions here yet, so they ask in their own tabs. (Once Try Again was pressed and you still can't: From a checkout, run ./build.sh in your own terminal.) | Try Again | no |
| `noCommand` | Install Claude Code, or open Claude Desktop's Code tab once, to see your sessions here. | Get Claude Code | yes |
| `removed` | Add Whozmove's plugin back to see what each session is doing, and answer its requests here. | Add Back | yes |
| `turnedOff` | Turn Whozmove's plugin back on to see what each session is doing, and answer its requests here. | Turn On | yes |
| `failed` | Couldn't connect to Claude Code («what it said»), so sessions show only part of what they do. | Try Again | yes |

While the hooks are in and sessions open from before still need reloading, the line says so in place of `added`'s, with
**Reload Them** (**Reload It** for one) and a ×: "Connected to Claude Code. New sessions show here in full, and the 3
already open will once they're reloaded." just after connecting, else "2 open sessions show here only in part until
they're reloaded, which keeps their conversation as it is."; while they reload, "Reloading your open sessions: 1 of 3
done." (or, for one, "Reloading “Release notes”."); with only ones the panel can't type into left, "“Pricing cards”
shows here only in part, and Whozmove can't type into it: type /reload-plugins in it to reload it.", with **Take me
there**, which brings that session forward as a press on its row does; and once a press has reloaded the last, "All set:
every open session shows here in full.", with a tick, putting itself away as `added` does. Its × keeps the reload's line
away for the hooks' time, and `added`'s with it; the rows keep their Reload.

Once setting up needs nothing of you (no line above shows, or you've put it away), a copy Homebrew installed says when
a newer Whozmove is out: "Whozmove 0.2.1 is out. Run brew upgrade --cask whozmove/tap/whozmove to update.", with
**Copy Command**, which puts that command on the clipboard (it says Copied a moment), and a × that hides that version
until a newer one ("Hide until a newer version"). When Homebrew has put the newer one in place of this copy, but this
copy still runs (`brew upgrade` in your terminal quits and reopens it, unless that quit doesn't go through), it says
"Whozmove 0.2.1 is installed: it restarts once you step off the panel.", with no button and no ×, and restarts by itself
once you've been off the panel 5 seconds, the panel isn't hidden, nothing waits for your answer, nothing is going into a
session, and no session has a switch on. While a request or a "Switch model?" question waits for you, it says "…: it
restarts once you've answered what's waiting for you.", with **Restart Now**; while a pick, words or a reload are going
into a session, or the hooks are being checked, "…: it restarts once what's going into a session is in."; and while any
session has a switch on, which a restart turns off, "Whozmove 0.2.1 is installed: Restart Now when you're ready. May
Answer Questions goes off for “Atlas” until you turn it on again.", with **Restart Now**, as only your press restarts
it then; with more than one on, "…May Answer Questions and 1 more go off until you turn them on again.". Every button
that restarts (Restart Now, Restart, Open It) names the switches it turns off that way, and while a request waits with
a switch on, "…: Restart Now once you've answered what's waiting for you.", as it won't restart by itself then. A
restart also empties every side chat, which Side Chat keeps in memory only and this module can't see, so it doesn't wait
for them. The restart waits for this copy to end, then opens the new one in the background, so the app you're typing in
keeps the keyboard; should this copy still run after 10 seconds, nothing is opened. A copy that restarted and came up
still old says "Whozmove 0.2.1 is installed, but this copy is still 0.2.0.", with **Restart** and a ×, and never
restarts by itself again for that version. A copy Homebrew didn't replace says "Whozmove 0.2.1 is installed in
/Applications: Open It to use it in place of this copy.", with **Open It**, which quits this copy and opens that one,
and a ×, only when what Homebrew's link leads to is Whozmove (named as this app, and with its bundle id). When it
isn't, or Homebrew's copy can't be found, it says "Whozmove 0.2.1 is installed, but isn't where this copy runs. Run
brew reinstall --cask whozmove/tap/whozmove to put it in Applications.", with **Copy Command** and a ×. A × on "is out"
never hides an installed line.

`agentNotTaken` and `notTaken` stay until they're no longer so: the hooks answer only to the Whozmove that put them
in, or one signed by the same team, and until then your sessions ask in their own tabs. Try Again puts this
Whozmove's hooks in again; an agent's build has no button, as it leaves the hooks as they are. The card on the
panel's back says Not answering, with the same words and button.

`added` has a green tick before its words, and puts itself away 4 seconds after it shows, folding as it does for its
×. `ready`, `updated`, `checking` and `agentBuild` show no line of their own (but a new version's). A × keeps that
state away, as the time it began, so the line comes back only once things have changed (its record keeps that time
across launches); a new version's, as its version, kept in `updates.json`.

Whozmove Helper's notice, apart from the line above, through the notifications module: while its copy can't be used,
every program Whozmove starts runs as its own with no permissions at all, so git and your Deploy command are refused
in Documents, Desktop and Downloads without a word from macOS. It still runs where it can't control another app
(through sandbox-exec, Processes.m); where sandbox-exec won't run either, macOS asks you, in that program's name,
whenever one controls another app, so the notice adds "Meanwhile, if macOS asks whether a program may control another
app, choose Don't Allow: an Allow there holds for every project's programs." (`StartedProgramsMayAskForApps`). The
box names the program that sends the request, most often the shell or `osascript`, which every project's programs share.

| When | The notice | Its button |
|---|---|---|
| The copy can't be put in place, refused to run a program, or macOS refused its sandbox | Whozmove Helper isn't working («why»), so git and your Deploy command can't open projects in Documents, Desktop or Downloads. | Try Again |
| This copy of Whozmove carries none, or a broken one | The same | Copy Command, or Download Whozmove (`wayToGetWhozmoveAgain`) |

## Between the page and the app

- The app calls `setInstall({state, detail, triedAgain, since, busy, reload, update})` (`update`: `{version, command}`, a newer
  Whozmove out; `{version, installed}` once Homebrew has put it in, with `waits` (`request`, `session` or `switches`)
  for what holds the restart, `switches` (`[{name, session}]`) for each switch on that a restart turns off, `stillOld` and `own` once a
  restart came up old, or `elsewhere`, where Homebrew's copy is, for a copy it didn't replace, "" with `reinstall`
  when that isn't Whozmove or can't be found) whenever what the check found changes, or how the
  sessions open from before stand (`reload`: `{open, idle, byHand, first, waiting, going, done, total, since}` while
  some need reloading (`idle`, how many the panel can reload now; `byHand`, the ones left for you, the first of them
  `{sessionId, name, command, held}`; `going`, the name of the one going in), `{allSet, since}` once a press has
  reloaded the last of them, and nothing while the hooks aren't in), as a press sets one
  going, and when the page loads: `since` is when it has been so (ms since 1970), `busy` whether a check is under way.
- The page sends `install` with `{action}`: `copyUpgrade` (Copy Command), `putAwayUpdate` with `version` (its ×),
  `restart` (Restart Now, Restart, Open It: once Homebrew has put a newer version in), `copyReinstall` (Copy Command,
  for a copy Homebrew didn't replace when Homebrew's isn't Whozmove),
  `reloadAll` (Reload Them), `reload` with `sessionId` (a row's Reload),
  `tools`, `addBack`, `turnOn`, `retry` or `getAgent` (the agent's install
  page in your browser). The app holds the commands and the address; the page only names the action, and a press that
  no longer fits how things stand (or comes while a check is under way) does nothing.
- On the panel's back, its cards' buttons do what the line's do (the apps module's `appsAction`).

## Rules

- Whozmove sets itself up only from an Applications folder (`InApplications`). A copy opened anywhere else (where it was
  downloaded, a disk image, a build's folder, or the copy macOS runs one of those from) changes nothing: it may be gone
  tomorrow, and the hooks record only while the app noted in Whozmove's folder (`app`) is there. Install on Git's page
  works wherever it runs from: it only has macOS open its installer. Whozmove Helper's copy is put in place wherever
  it runs from, as every program it starts goes through it: it's always the copy the running app carries.
- Hooks you took out of the agent are never put back unless you ask (Add Back; `before`, from its record).
- An agent's build never puts its hooks in place: every session you start would run them.
- Whozmove runs no git of its own before Apple's developer tools are there. Without them, `/usr/bin/git` (like
  `python3` and the other tools macOS keeps there) offers to install them each time it's run. So the app's git goes
  through `GitRead`, and everything else it runs that runs git waits for `DeveloperToolsReady()` too: `gh` (`GhPath`),
  making a worktree, and Claude Code's usage check, as `claude` may. What you start yourself, a conversation or a
  Deploy, runs as it would from your terminal.
- Apple's developer tools are asked for only once the agent is on this Mac, as only its sessions need them, and
  nothing of it runs the agent before they're in. Their line has no ×, as your sessions can't be followed without
  them; it stays until they're in. Its Install (and Git's page's on the panel's back) has macOS show its own installer
  (`xcode-select --install`), and while that's open, xcode-select is asked again at every look, every 10 seconds
  (`DeveloperToolsLookNow`), rather than every 5 minutes. A look that couldn't ask xcode-select at all, as when
  Whozmove Helper hadn't answered in time on a new Mac, asks again within seconds, then at doubling waits up to 5
  minutes (`DeveloperToolsAskAgainAfter`), so installed tools aren't hidden for 5 minutes by one failed run.
- Presses go one at a time, on the check's queue, and only one that still fits how things stand, and its button waits
  until it's done (Copy Command and a new version's × act at once: they change nothing of setting up).
- `--print-install` writes in Whozmove's folder and the login item's in `$HOME`, so it never runs in your own home
  folder; its launchctl is a stand-in.
- The app never loads its own login item into launchd. It writes the file (`LoginItem`, from an Applications folder
  only), which the next login loads; loading it now would start a second copy, which bows out. Taken out, its job is
  unloaded only by a copy launchd doesn't run for it, as unloading it would stop that copy. The login item restarts
  the app only after a crash (`KeepAlive` `Crashed`), so one left behind with the app gone fails once at login, rather
  than every few seconds.
- A session reloads only after your press, its row's or Reload Them's, right then: Reload Them takes the ones idle at
  the press, and one at work is never queued to go in by itself later. Only while it's idle, with the typing checks
  the panel's commands have, and nothing else from the panel types into it meanwhile (Send's `typingInto:`). Never
  with `--force`: a reload Claude Code holds back, because its next message would read the whole conversation again,
  is left for you, its row naming `/reload-plugins --force`, and pointed at, saying what Claude Code said.
- Nothing here runs `brew` or installs anything: a new version is said, and a build from a checkout never looks.
- A version Homebrew put in place of this copy restarts Whozmove by itself only once per version, and never while you
  use the panel, it's hidden, something waits for your answer, something is going into a session, or a session has a
  switch on: a restart then would send the question back to the session's own prompt, cut a change off half-way, bring a
  hidden panel back, or turn off what you've let a session do by itself.
- At its first open there's nothing to answer: Open at Login goes on by itself, the hooks go in once Claude Code is
  found, saying so in a line that puts itself away, and a line with a button shows only when something needs you. No
  macOS permission is asked for while it sets itself up: each is asked for the first time Whozmove does what needs it.
- Claude Code is never required. Without it, the rest of the panel works (Storage, Spotify, the apps on the panel's
  back), the line saying how to get it has a ×, and Apple's developer tools aren't asked for.

## Facts

Checked with Homebrew 7.0.9, and its trust with 7.0.10:
- Installed by its full name (`whozmove/tap/whozmove`), the cask's tap is added and that one cask trusted in the same
  command, with no trust step of its own. A tap added but not trusted refuses the short name until then.
- A cask's own steps run sandboxed: they can't register a login item, open an app or send Apple events. So everything
  the install script did is the app's own work as it opens.
- Homebrew installs a cask without Apple's command line developer tools, so the app looks for them itself: its git
  and the hooks' Python come from them.
- An upgrade runs a cask's uninstall steps too, all but its login item's and its signals, and quits and reopens only the
  apps named to quit. So Whozmove's cask only quits it, and its login item goes only with `--zap`.
