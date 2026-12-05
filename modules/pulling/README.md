# Pulling

Starting tickets for you: which of your tickets Whozmove may start by itself: each one assigned to you and labelled
`whozmove`, from the Jira project you pick. It says what would start, and starts nothing: each project's Jira
project and status picked in Settings ▸ Tickets, the Now line saying why nothing would start, with its way forward,
or what would start next, Give to Whozmove on the new conversation card, and the label and assignee a new ticket made
in a conversation is given.

It isn't on: all of it works only while a module gives contracts' `ProjectLevels`, and none does. Without one, the
project's page has no group, the card offers nothing, a new ticket is given nothing, and nothing is kept.

## Its pieces

- `app/Pulling.m`: plain functions. What's kept, checked as it's read (`PullingChecked`); this Mac's mark (a random id,
  and the Mac's kind from macOS's model identifier, never its own name); what a new ticket is given and what its card
  says first (`PullingMarks`); what Give to Whozmove says for a ticket's state, with what its button does, and once it's
  given (`PullingGiveSays`, `PullingGiven`); the Now line, the first reason nothing would start with its way forward,
  else what would start next, and whether it has reached your tickets, which is when they're read (`PullingNow`); and a
  Jira project's before and after (`PullingFromBeforeAfter`).
- `app/PullingModule.m`: its face for the core (contracts/Module.h).
  - Settings ▸ Tickets, on a project's page (`ProjectSettings`): the group Starting Tickets for You, its tracker read
    only while that page is the one open (its AppGroup's `seen`). Tickets from: your Jira projects on each site you're
    signed in to (kept ten minutes, one that failed read again a minute on), those whose tickets conversations here
    work first, one another project here takes tickets from already not offered (saying which), picked after its
    before and after (AppChoice's `confirm`), with a row above them while they're read, couldn't be, you aren't signed
    in, or there were more than one read lists. Status: any that isn't done, or one of the project's. Now: an AppStatus
    row, from the sign-in, the level, the pick, the gear (contracts' `GearFacts`: Usage Gear off, or your usage not
    measured yet, told apart by `gearSwitchedOn`), the rows (parts/work's
    `AgentAsksYou`) and, only once all of those would let one start, your labelled tickets read page by page (at most
    ten) past those a conversation here has, running or closed, then where the first would start (`TicketRoutes`),
    whether a conversation at work holds that folder, or one that has ended there with its ticket not done, and whether
    Claude Code trusts it (`AgentStarts`'s `folderTrusted:`). Its ways forward: Sign In, where the level is set (it
    only shows it), Try Again, Turn On Usage Gear (Settings, where its switch is: AppStatus's `opens`), Show
    Usage (the usage card, `GearFacts`' `showUsageCard`, where your gear is picked), Show Them (the list), Open the
    ticket, New Conversation There (the starts module's `NewConversations`), and Show It (the conversation, or the
    list, for one that has ended). Each only shows you where: the gear and Usage Gear change only by your press there.
  - The card's asks: `pullingGiveAsk` ({asked, folder, tracker, site, key}), answered with `pullingGiveSaid` ({asked,
    offered, line, button, act, warn, busy}) as it's read and again once it is; and `pullingGive` ({…, act}), its
    button: Give to Whozmove reads the ticket again, labels it, assigns it to you only when no one has it, and answers
    `given`, which the line under the header says at once, with a tick; Try Again reads it again; Sign In Again signs
    in first. One of yours labelled already says when it starts, by the project that takes tickets from its Jira
    project (the card's own first), or what it waits for.
  - What a new ticket is given (`TicketMarks`): labelled `whozmove` and assigned to you, its card saying it starts by
    itself only when it's drafted in the Jira project its project takes tickets from.
  - The levels, through contracts' `ProjectLevels`: whether a project may start tickets (`trustedAt:`) and where its
    level is set (`openLevelsFor:`), asked only of a project the app chose.
- `app/PullingPrints.m`: `--print-pulling`, for the tests, with stand-ins for the levels, a tracker, the routes and the
  usage module's gear.
- `page/pulling.js`: its part of the new conversation card (`core.startCardParts`'s `foot`), reading the card's
  ticket through `core.cardTicket` (the tickets module's); `page/pulling-words.js`, what it draws, as a plain
  function; `page/pulling.css`, its style.
- `tests/test.sh`: the plain functions, the module driven step by step in a made-up repo (`pulling.expected.txt`), and
  the page's part (`page-cases.js`, `page.expected.txt`). tests/all.sh runs it.

## What it keeps

`AppDir/pulling/pulling.json`, only you can read it: this Mac's mark's id, made the first time a project's page names
it, and for each project (by its main folder) the tracker, site and Jira project its tickets come from and the status
picked, if any. Read once as Whozmove starts, and written only then, by your pick, or as the mark is first named. Never
a ticket's title or words. panel.log says only which project's pick changed, which ticket was given to Whozmove, and
which way forward a Now line's press took.

## Rules

- **The label is the rule.** Only a ticket assigned to you and labelled `whozmove` counts: never one assigned to no one
  or to someone else, as a ticket's words can come from anyone.
- **Nothing without a level.** No group, no Give to Whozmove, nothing given to new tickets and nothing kept while no
  module keeps each project's level.
- **Read only while its page is open.** Your projects, statuses and labelled tickets are read only while the project's
  page in Settings is the one showing.
- **Only your press picks.** A project's Jira project and status change only by your pick in Settings, the Jira project
  after its before and after. Give to Whozmove labels only the ticket on the card, by your press, and never takes one
  someone else has.
- **One project to a Jira project.** A Jira project another project here takes tickets from already can't be picked.
- **Whozmove never trusts a folder.** A folder Claude Code would ask about is said on Now, with New Conversation There,
  where your Trust and Start trusts it.
- **This Mac's mark names its kind, never its name,** which is often its owner's: "Mac mini (7f3a)".
- What comes from a tracker (a project's name, a status, why a read failed) goes onto the page escaped.
