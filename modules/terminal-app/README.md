# Terminal

Sessions running in macOS's Terminal, a terminal the panel types into: a row's press brings its session's tab
forward, the tab Terminal shows marks the session you're on, the model, effort, mode and Compact menus and side chat
type into the session's tab, and new conversations and the usage card's Sign in open in a new window.

## Its pieces

- `app/TerminalApp.m`: its face for the core (contracts/Module.h) and the host it is (contracts/Host.h): a TypingHost
  (a session's tab found, and keys typed into it) and a CommandHost (a command run in a new window).
  - A session's tab is found by its terminal device: the one Terminal gave the tab, which the first process it started
    there (`login`) holds, so a `claude` on a terminal of its own inside the tab (under `script`, say) is found by the
    tab's. Its `claude` must be in its terminal's foreground, so one suspended in its shell has no tab. The walk up to
    that first process is kept for the process (`KeptFirstProcessUnder`, app/shared/Processes.h), as neither changes
    while both run. Every tab in a window's tab bar is a window of its own to Terminal's scripting, so the tab is held
    by its window's id, a plain number, which is all a script names; devices are compared as numbers.
  - What it asks Terminal goes in Apple events of Whozmove's own (app/shared/AppleEvents.h), which never ask you
    anything and wait 2 seconds at most: its windows' ids, their selected tabs' devices and whether they're in the
    Dock, as flat lists, with the ids asked again so a window opened or closed meanwhile can't shift one against
    another. What it's told goes in AppleScript (app/shared/AppleScript.h), on the main thread, only while Terminal is
    running, within 2 seconds. macOS's question whether Whozmove may control Terminal is asked only for a press on a
    row, before its script, off the main thread, as it waits for your answer; Terminal comes forward meanwhile, and the
    session's tab once you've allowed it. Until then a menu says macOS will ask when you press the row. The tab is on
    the session's terminal whatever you answer, so the press is Terminal's (YES to Host's `open:`) and nothing else is
    opened for it, a new tab for a session in the background included; refused, the row says where to allow it, and
    says it again at each later press that reaches Terminal, as macOS then answers at once (`TerminalPressNote`), with
    Open Automation Settings (`TerminalPressWay`).
  - Keys: Terminal's scripting can only run a command with a Return after it, which would send a half-typed draft, so
    keys are posted to Terminal's process (Accessibility), which takes them in its front window. The session's tab is
    brought to the front of Terminal's own windows first, with Terminal left behind the app you're in, and before each
    key (each piece of text, at most 20 characters) its scripting must say the front window's tab is on the session's
    device and Accessibility that the window with Terminal's keyboard is that one, with its text area holding it, not
    its Settings, a question in a sheet or its Find bar. That window is told from the front one by its title, so keys go
    in only while no other window of Terminal's has the same title as the one with its keyboard: hidden, Terminal can
    keep its keyboard in a window that isn't its front one, a tab can set its own title, and a key in another
    session can't be taken back. Text that started going in with Terminal behind the app you're in stops at the next
    piece once you come to Terminal, as the panel stops words going in by themselves between keys (Send's stillAway:,
    Compact at Breaks' stillMay); the pieces before are left in the prompt, which the reason says, to clear them.
    Until you press the session's row or Take Me There, or its hooks report a prompt sent, every key for that session
    is refused with the same reason, a menu's or one going in by itself, as it would be sent after what was left; a
    look for its tab doesn't clear that (`TerminalLeftOvers`), and Whozmove never clears the prompt itself. A
    key pressed several times (Shift+Tab, for a mode) is checked once, then all its presses go in, 0.05s apart, as part
    of a count would land in another mode. Each key carries its own characters and only its own modifier, from an
    event source of its own, so neither the keyboard layout nor a key you hold changes what goes in. A key refused
    refuses the rest of what goes into that tab until it's looked for again, so nothing more of a command goes in
    after it.
  - Why keys can't go in is known before a press where it can be (`tabFor:` sets it, `whyNotTypeIn:` says it): no
    Accessibility (checked quietly, never asking macOS to offer it), the window in the Dock, or something else holding
    Terminal's keyboard. The way past (`TerminalWayPast`, for `wayPastIn:`) is Open Accessibility Settings, or, for
    every other reason of Terminal's own, Take Me There, the session's tab brought forward as a press on its row does,
    with a note on what to do there (`TerminalWayPastNote`): for a shared title, to make the change there or tick TTY
    name in the profile your tabs use (Terminal's Settings, Profiles, Window), as trying again from the panel is refused
    while it's shared. A title set with Shell ▸ Edit Title doesn't last: it's the title a program in the tab sets (OSC 0
    and 2), as Claude Code does while it works, while the TTY name stays in it and sets every tab apart (seen on macOS
    27). A refusal made right before the keys is kept for it until keys go in, as looking for the tab again knows only
    what's known before a press. Terminal not answering stops at the first question, and the next look asks macOS again
    whether Whozmove may control it, in case that leave has gone.
  - Which tab it shows is asked with one Apple event on each read while Terminal is in front, on a queue of its own:
    its front window's selected tab's device, compared with each session's.
  - A command runs as a file of commands (`.command`) that Terminal opens in a new window, named for what it runs, kept
    in Whozmove's own folder (`terminal`), which only you may read, each in a folder of its own, which it takes away as
    it starts. Once the command ends, the file hands the window to your login shell, so what it showed stays and you
    go on typing there, as a new tab in iTerm2 or Ghostty does (`TerminalCommandFile`, a plain function the tests
    print); Terminal ends the window when that shell ends. Ones left from windows that never ran them go as the app
    opens (`launch`).
  - It lists Terminal for the panel's back, with the Automation permission its tabs need and a card for Accessibility,
    which typing there needs too (`appEntries`).
- `app/TerminalTyping.m`: what's decided without the screen, in plain functions the tests check: the window holding a
  session's tab in Terminal's answers, whether keys may go in for how its keyboard stands, each key as it's posted, the
  pieces text goes in, the scripts that bring a window forward, and what a press's row says once macOS has answered
  whether Whozmove may control Terminal, with its button (`TerminalPressNote`, `TerminalPressWay`).
- `page/terminal.js`: the way past that note once you've refused, Open Automation Settings, which sends
  `terminalAutomationSettings` (its message): the Automation pane in System Settings, opened only by your press.
- `app/TerminalFacts.h`: what the module relies on about Terminal that Terminal could change: its app id, the codes in
  its scripting dictionary it's asked with, and what Accessibility says of the window and the view with its keyboard.
  When Terminal changes, the fix goes here. docs/using/install.md ("What it's tested with") names the version they
  were last checked with.

`tests/test.sh` checks what's decided (Whozmove `--print-terminal-typing`) and how a session's tab is found and kept
(`--print-terminal-walk`), sending nothing to Terminal.

## Rules

- Keys go into a session's tab only while the session is safe to type into (the agent's whyNotTypeInto:,
  WhyNotTypeInto in the Claude Code module), and only while Terminal's keyboard is in that tab, checked before each
  key: a stray Return would approve a permission prompt, and Shift+Tab would allow all edits.
- Terminal is never started by a question or a script: Apple events go to its running process, and its scripts run
  only while it's running.
- Accessibility is only checked, never asked for, but by your press on Open Accessibility Settings, and macOS's
  question whether Whozmove may control Terminal is asked only for a press on a row: Compact at Breaks looks for a
  session's tab with nobody's press, and a menu looks for it as it opens.
- What it runs in a new window is named in its file only as one line: a session's name can hold line breaks, and a
  line break in the file's comment would run the rest of the name as a command.

## Facts

Checked with Terminal 2.15 (macOS 27) and 2.14 (macOS 15):
- `do script` always puts a Return after its text, so it can't press a key alone.
- Each tab in a window's tab bar is a window to its scripting, with one tab; `windows` doesn't list its Settings window,
  which can hold its keyboard while Terminal is behind another app: Accessibility sees it, as a dialog with a button
  holding the keyboard.
- `set index of w to 1` with Terminal behind another app makes that window Terminal's key window, and leaves it behind
  the app in front.
- Keys posted to its process arrive as typed in its key window, with Terminal behind another app, and while it's hidden.
