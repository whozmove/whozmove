// A task's pipeline, drawn: its stages as circles on a line, the one it's at marked in the colour of whose move it is,
// each named under its circle while they fit, past that only the one shown (pipeline-words.js), and under the line the
// stage you pressed (the one it's at, until you do): who works on it, who reviews it, what moves it on, and for one to
// come, what it waits for. A card with a task draws it, from a pipeline the module that knows the task gives (its shape
// is in this part's README); this draws only, and knows no module, flow or role.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// Each pipeline drawn, by key: when it came into view, when it was last drawn, and the stage you pressed on it, with
// the stage it was at then. A card open is drawn again with the list or the reader, at least each second; one not drawn
// for PIPELINE_GONE_MS has been closed, so drawn again it's just come (a press on it doesn't count yet) and shows the
// stage it's at, whatever was pressed on it before; and a pick made while it was at another stage is forgotten, as the
// stage it's at now is what's new.
const pipelinesDrawn = new Map();
const PIPELINE_GONE_MS = 3000;
// The pipeline a press has just shown another stage of, to cross-fade once it's drawn again.
let pipelineSwapNext = null;

const PIPELINE_CHECK = '<svg class="pl-check" width="8" height="8" viewBox="0 0 8 8" aria-hidden="true" fill="none" '
  + 'stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">'
  + '<path d="M1.5 4.2l1.7 1.7L6.5 2.4"/></svg>';

// One of a stage's lines, its words before it: left out when there's nothing to say.
const pipelineLine = (label, html) => (html
  ? `<div class="pl-row"><span class="pl-lab">${label}</span><span class="pl-val">${html}</span></div>` : '');
const pipelineWho = (w) => `<span class="pl-who${w.kind === 'you' ? ' pl-you' : ''}">${esc(w.name)}</span>`
  + (w.kindWord ? `<span class="pl-aside"> · ${esc(w.kindWord)}</span>` : '');
const PIPELINE_LIKELY = '<span class="tag pl-likely">likely</span>';
function pipelineReviewHTML(r) {
  return `<span class="pl-rev">${pipelineWho(r)}${r.role ? `<span class="pl-aside"> · ${esc(r.role)}</span>` : ''}`
    + (r.likely ? PIPELINE_LIKELY : '') + (r.why ? `<span class="pl-why">${esc(r.why)}</span>` : '') + '</span>';
}

// The stage shown under the line, whole: its name and where it stands ("7 of 12" past six stages), then who, who
// reviews, what moves it on (to the next stage's name), and what one to come waits for.
function pipelineStageHTML(pl, i, now) {
  const st = pl.stages[i], next = pl.stages[i + 1], words = pipelineLabels(st.state);
  const toCome = st.state === 'next' || st.state === 'later';
  const who = (st.who || []).map(pipelineWho).join(', ');
  const moves = st.moves ? esc(st.moves) + (next ? `<span class="pl-aside"> → ${esc(next.name)}</span>` : '') : '';
  return `<div class="pl-stage pl-${st.state}"><div class="pl-head"><span class="pl-sname">${esc(st.name)}</span>`
    + `<span class="pl-at">${esc(pipelineWhen(pl, i, now))}`
    + `${pipelineNamed(pl) ? '' : ` · ${i + 1} of ${pl.stages.length}`}</span></div>`
    + pipelineLine(words.who, who && toCome && st.likely ? who + PIPELINE_LIKELY : who)
    + pipelineLine(words.reviews, (st.reviews || []).map(pipelineReviewHTML).join(''))
    + pipelineLine(words.moves, moves)
    + (toCome ? pipelineLine(words.waits, st.waits ? esc(st.waits) : '') : '')
    + '</div>';
}

// The whole pipeline. A press on a circle is the card's: in a row's details its maker's press(key, act) (data-act,
// "pl:<i>", the details part's route), beside the list the reader's (data-pl-at); either calls pipelinePress. With no
// stages, the line's place says why, when the module says; one stage is a circle alone.
function pipelineHTML(pl, now = Date.now()) {
  if (!pl) return '';
  if (!pl.stages?.length) return pl.none ? `<div class="pl pl-none">${esc(pl.none)}</div>` : '';
  const t = Date.now(), at = pl.stages.findIndex((st) => st.state === 'now');
  let drawn = pipelinesDrawn.get(pl.key);
  if (!drawn || t - drawn.drawnAt > PIPELINE_GONE_MS) drawn = { cameAt: t, pressed: null };
  if (drawn.pressed && drawn.pressed.at !== at) drawn.pressed = null;
  pipelinesDrawn.set(pl.key, { ...drawn, pl, drawnAt: t, at });
  const n = pl.stages.length, shown = pipelineShown(pl, drawn.pressed?.i), named = pipelineNamed(pl);
  const dots = pl.stages.map((st, i) => `<li class="pl-st pl-${st.state}`
    + `${st.state === 'now' ? ` pl-${st.look || 'busy'}` : ''}${i === shown ? ' pl-shown' : ''}">`
    + `<button type="button" class="pl-dot" data-act="pl:${i}" data-pl-at="${i}"`
    + ` aria-pressed="${i === shown}" aria-label="${esc(pipelineSaid(pl, i, now))}">`
    + `${st.state === 'done' ? PIPELINE_CHECK : ''}</button>`
    + (named ? `<span class="pl-name">${esc(st.name)}</span>`
      : i === shown ? `<span class="pl-name pl-lone pl-${pipelineNameSide(pl, i)}">${esc(st.name)}</span>` : '')
    + '</li>').join('');
  return `<div class="pl${n === 1 ? ' pl-single' : ''}" data-pl-key="${esc(pl.key)}">`
    + (pl.flow ? `<div class="pl-flow caps">${esc(pl.flow)}</div>` : '')
    + `<ol class="pl-line" style="--n:${n}" aria-label="${esc(pipelineLineSaid(pl))}">${dots}</ol>`
    + `<div class="pl-stages">${pipelineStageHTML(pl, shown, now)}</div></div>`;
}

// Whether a pipeline came into view too recently for a press on it to count: it may have taken the place of what was
// being pressed, and it hasn't been seen yet (FRESH_MS, as anywhere on the panel).
const pipelineJustShown = (key) => Date.now() - (pipelinesDrawn.get(key)?.cameAt || 0) < FRESH_MS;

// A circle pressed: that stage is the one shown under the line, until another is pressed, the card closes or the task
// moves to another stage. The card drawing it draws it again, and the new stage then cross-fades in (morph's swapIn; at
// once with reduced motion): only on a press, never as a card opens, which grows in as a whole.
function pipelinePress(key, i) {
  const drawn = pipelinesDrawn.get(key);
  if (!drawn) return;
  drawn.pressed = { i: Number(i), at: drawn.at };
  pipelineSwapNext = key;
}
function pipelineSwap(root) {
  const key = pipelineSwapNext;
  pipelineSwapNext = null;
  if (key && !calm.matches) swapIn(root.querySelector(`[data-pl-key="${CSS.escape(key)}"] .pl-stages`));
}
core.afterDraw.push(() => pipelineSwap(document.getElementById('list')));

// Beside the list (Team Board's card): the reader draws it again as it draws everything it shows, so what it keeps of
// what it drew holds, and the new stage then cross-fades in.
core.readerPresses.push(['[data-pl-at]', (dot) => {
  const key = dot.closest('[data-pl-key]')?.dataset.plKey;
  if (!key || !pipelinesDrawn.has(key) || pipelineJustShown(key)) return;
  pipelinePress(key, dot.dataset.plAt);
  drawReader();
  pipelineSwap(document.getElementById('reader'));
}]);
core.pointerTargets.push('.pl-dot');
