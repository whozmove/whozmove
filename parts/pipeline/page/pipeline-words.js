// A task's pipeline in words, decided apart from its drawing (pipeline.js): which stage shows under the line, which
// stages are named on it, where each stands, and what VoiceOver hears. Plain functions, tested without the screen.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// Up to six stages are each named under their circle; past that the names don't fit, so only the stage shown under the
// line is named, and that stage says which of how many it is ("7 of 12").
const PIPELINE_NAMED = 6;
const pipelineNamed = (pl) => pl.stages.length <= PIPELINE_NAMED;
// Past six, the one name under the line is wider than its circle's place: it starts under a circle in the line's first
// third and ends under one in its last, so it stays over the line, and is centred under one between.
function pipelineNameSide(pl, i) {
  const n = pl.stages.length;
  return i < n / 3 ? 'start' : i >= n * 2 / 3 ? 'end' : 'middle';
}

// The stage shown under the line: the one you pressed, else the one it's at, else the first.
function pipelineShown(pl, pressed) {
  if (Number.isInteger(pressed) && pressed >= 0 && pressed < pl.stages.length) return pressed;
  const at = pl.stages.findIndex((st) => st.state === 'now');
  return at < 0 ? 0 : at;
}

// A stage to come by its place after the one it's at: "Next", "2nd from now", "3rd from now". An order, never a clock
// time: how long a stage takes isn't known well enough to say.
function pipelineOrdinal(k) {
  if (k <= 0) return 'Next';
  const n = k + 1, teen = n % 100 >= 11 && n % 100 <= 13;
  return `${n}${teen ? 'th' : { 1: 'st', 2: 'nd', 3: 'rd' }[n % 10] || 'th'} from now`;
}

// Whose move it is at the stage it's at, as the module says it (`whose`): yours, at work, or waiting its turn. Its
// colour is its track's look, which can differ: a job at work whose session isn't working this moment is drawn faint,
// and still at work.
const PIPELINE_WHOSE = { you: 'your move', work: 'at work', turn: 'waiting its turn' };

// Where a stage stands: done, and when when that's known; at it, and whose move it is (how long is the card head's to
// say, once); or its place among those to come.
function pipelineWhen(pl, i, now) {
  const st = pl.stages[i];
  if (st.state === 'done') return st.at ? `Done ${ago(now - st.at)} ago` : 'Done';
  if (st.state === 'now') return `Now · ${PIPELINE_WHOSE[st.whose] || PIPELINE_WHOSE.work}`;
  const at = pl.stages.findIndex((x) => x.state === 'now');
  return pipelineOrdinal(i - at - 1);
}

// The words before each of a stage's lines, by where it stands: who worked on one done, works on the one it's at, or
// picks one to come up; who reviewed it or will; what moved it on or will.
function pipelineLabels(state) {
  const done = state === 'done', toCome = state === 'next' || state === 'later';
  return { who: done ? 'Worked on' : toCome ? 'Picks it up' : 'Works on it',
           reviews: toCome ? 'Reviews' : 'Reviewed by', moves: done ? 'Moved on' : 'Moves on', waits: 'Waits for' };
}

// What VoiceOver hears of a circle: its name, which of how many, where it stands and who's on it ("Code Review, 3 of
// 5, Now · at work, Priya"); and of the line, its flow and how many stages it has.
function pipelineSaid(pl, i, now) {
  const st = pl.stages[i];
  return [`${st.name}, ${i + 1} of ${pl.stages.length}`, pipelineWhen(pl, i, now), ...(st.who || []).map((w) => w.name)]
    .join(', ');
}
const pipelineLineSaid = (pl) => `${pl.flow ? `${pl.flow}: ` : ''}${pl.stages.length} `
  + `${pl.stages.length === 1 ? 'stage' : 'stages'}`;
