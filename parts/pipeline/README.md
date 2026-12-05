# Pipeline

A task's pipeline, drawn: its stages as circles on a line, the one it's at marked, and under the line the stage you
pressed, with who works on it, who reviews it, what moves it on, and for one to come, what it waits for. A card with
a task draws it, from a pipeline the module that knows the task gives: a team's job on its row's details and on Team
Board's card.

## What it shows

- The stages in order, as circles joined by a line: one done filled grey with a check, the one it's at larger, in the
  colour of whose move it is (as the track's step: your move's amber, red when it's to do now, at work, or faint while
  it waits its turn), the next ringed firmer than those after it. The line is grey as far as it has come.
- Each stage's name under its circle, cut to fit, while there are six or fewer; past six, only the name of the stage
  shown under the line, as wide as six circles' places, and that stage says which of how many it is ("7 of 12").
- Under the line, the stage you pressed, ringed on the line (the one it's at until you press another): its name and
  where it stands ("Done 5h ago", "Done", "Now · your move", "Now · at work", "Now · waiting its turn", "Next", "2nd
  from now": an order, never a clock time); then, each only when the pipeline says it, who works on it (or worked on
  it, or picks it up, "likely" for one to come), who reviews it (each with what they review as and why, "likely" for
  one to come), what moves it on (to the next stage's name), and what one to come waits for.
- With no stages, the module's words for why ("No stages: Jira didn't say which board PAY-142 is on"), or nothing.
  One stage is a circle alone.
- VoiceOver hears each circle as "Code Review, 3 of 5, Now · at work, Priya", and the line as its flow and how many
  stages it has.

## What it owns

- `page/pipeline-words.js`: its words, plain functions: which stage shows (`pipelineShown`), whether the stages are
  named (`pipelineNamed`), where the one name sits past six (`pipelineNameSide`), a stage's order among those to come
  (`pipelineOrdinal`), where a stage stands (`pipelineWhen`), the words before its lines (`pipelineLabels`), and what
  VoiceOver hears (`pipelineSaid`, `pipelineLineSaid`).
- `page/pipeline.js`: `pipelineHTML(pipeline, now)`, which draws it, and `pipelinePress(key, i)`, which shows a
  stage; each pipeline drawn, by its key (`pipelinesDrawn`): when it came into view, when it was last drawn, and the
  stage pressed on it with the stage it was at then. One not drawn for 3 seconds has been closed: drawn again, it has
  only just come, and shows the stage it's at; a pick made at another stage is forgotten.
- `page/pipeline.css`: its look, its classes starting `pl-` (`pl-` and a word; `.pl-path` is the row part's).

## Who it talks to

It draws only what it's given, a pipeline in this shape, from the module that knows the task (the team module for a
team's job, `core.teamJob.pipeline`): `{key, flow, stages, none}`, `key` naming it among every pipeline (which stage it
shows is kept by it), `flow` its flow's name if it has one, `none` why it has no stages; each stage
`{name, state, look, whose, at, who, likely, reviews, moves, waits}`: `state` `done`, `now`, `next` or `later`; for the
one it's at, `look` its track's look, its colour (`urgent`, `normal`, `low`, `busy`, `idle`), and `whose` whose move it
is, its words (`you`, `work`, `turn`: a job at work whose session isn't working this moment is drawn faint, and still at
work); `at` when it was done, when that's known;
`who` `[{name, kind, kindWord}]` (`kind` `you` for you; `kindWord` what to show after the name), `likely` for who picks
one to come up when that's a guess; `reviews` `[{name, kindWord, role, why, likely}]`, `role` the words for what they
review as; `moves` what moves it on; `waits` what one to come waits for. Every word in it comes from that module, never
from here: it maps no flow, kind or role to words.

A row's card draws it inside the row's details, where a press on a circle (`data-act="pl:<i>"`) goes to the card's
maker's `press(key, act)`, which calls `pipelinePress` and has the details drawn again; the stage then cross-fades as
the row is drawn (core.swaps). Beside the list, a press (`data-pl-at`, core.readerPresses) draws it again where it is,
the stage cross-fading in (morph's `swapIn`). It takes `ago` from the list and `justShown` from the row.
## Rules

- **It decides nothing about the task.** What a stage is, who's on it and whose move it is are the module's; this only
  draws, so every card shows a pipeline the same way.
- **Words in it come from outside,** and are escaped.
- **When, as an order:** a stage to come says its place ("Next", "2nd from now"), never a time.
- **A press on what's only just come doesn't count** (`justShown`), as anywhere on the panel.
