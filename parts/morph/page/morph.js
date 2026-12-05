// The list's motion: each rebuild animates from what was there (morph), and groups slide open and shut.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// The list is rebuilt from scratch whenever what it shows changes; morph makes the rebuild look continuous. It notes
// each row's place, height and lines, rebuilds, and animates the difference (but the first time, or `still`: drawn as it
// is, as when the panel is seen again after it couldn't be):
// - a new line (Claude's live line, its reply, a PR) grows in from nothing, fading and lifting into place;
// - a line that's gone stays a moment as a copy that folds away;
// - your message and Claude's line are written: new text writes in from the left, old text erases from the right
//   (rewriteLine, and rewriteText for any other line), a new one writes in as it grows, and one that's gone erases
//   before it folds;
// - other changed text cross-fades, and a row whose height changed otherwise resizes smoothly;
// - a row or project header that moved slides from where it was, and a new one eases in;
// - one that left view (its session ended, or it went into a folded group) fades out where it was, while the
//   rest close the gap;
// - something marked as carried (data-carry) that's in another row now travels there as one (carryAcross).
const MORPH_MS = 1000, MORPH_EASE = 'cubic-bezier(.2, .8, .2, 1)';
// A line's box beyond its height (margin, padding, border), which has to fold with it, or a padded card stops at
// a sliver of padding until the animation ends.
const BOX_KEYS = ['marginTop', 'paddingTop', 'paddingBottom', 'borderTopWidth', 'borderBottomWidth'];
const FLAT = Object.fromEntries(BOX_KEYS.map((k) => [k, '0px']));
const HEADER_MS = 280;  // project headers move quicker than the rows

// Of the rows that were there before, the most that keep their old order among themselves (the longest run with
// old positions rising): they slide in step, never passing one another, and the others glide over them
// (.row.glide). Of runs as long, the one that leaves the rows that moved up (the ones with news) to glide.
function keptInOrder(moves) {
  const n = moves.length, len = Array(n).fill(1), up = moves.map((m) => Math.max(0, m.dy)), prev = Array(n).fill(-1);
  for (let i = 0; i < n; i++)
    for (let j = 0; j < i; j++)
      if (moves[j].old.top < moves[i].old.top
          && (len[j] + 1 > len[i] || (len[j] + 1 === len[i] && up[j] + Math.max(0, moves[i].dy) < up[i]))) {
        len[i] = len[j] + 1;
        up[i] = up[j] + Math.max(0, moves[i].dy);
        prev[i] = j;
      }
  let end = -1;
  for (let i = 0; i < n; i++) if (end < 0 || len[i] > len[end] || (len[i] === len[end] && up[i] < up[end])) end = i;
  const kept = new Set();
  for (let i = end; i >= 0; i = prev[i]) kept.add(moves[i].row);
  return kept;
}
// A row's lines, top to bottom (rowHTML): the title, the chat, a card, what it runs in the background, the work line, a
// step's note, the bottom line and the row's details (parts/details). (Claude's line is `.claude.work` while it works,
// which isn't the work line.)
const ROW_LINES = ['.line1', '.you', '.claude', '.perm', '.background-work', '.work:not(.claude)', '.step-note',
                   '.where', '.details'];
function rowParts() { return ROW_LINES; }
// The text that counts as a change for each line (the live line's timer ticks every second; that doesn't, and nor do
// the bits that cross-fade by themselves: the numbers on the work line, and the agent's setup and Deploy's button on
// the bottom line). The work line changes with its pull requests, with which steps it shows, and with the row's note
// said in its place; the bottom line with where the session runs. A card is another one when its data attributes are
// (which request, session or step it's for, and its state: data-stage). The modules say what counts in their lines
// (core.lines' `text`).
// (`:scope > .what`: a line's own text.)
const PART_TEXT = { '.you': (el) => el.querySelector(':scope > .what')?.textContent,
                    '.claude': (el) => el.dataset.mode + ' ' + wordsOf(el.querySelector(':scope > .what'))?.textContent,
                    '.perm': (el) => cardKey(el),
                    '.work:not(.claude)': (el) => (el.querySelector(':scope > .work-note')?.textContent ?? '') + '|'
                                     + (el.querySelector('.prs, .nopr')?.textContent ?? '') + '|'
                                     + [...el.querySelectorAll('[data-step]')].map((s) => s.dataset.step).join(' '),
                    '.background-work': (el) => el.textContent,
                    '.where': (el) => el.querySelector('.place')?.textContent ?? '',
                    '.step-note': (el) => el.textContent };
const partText = (sel) => PART_TEXT[sel] ?? core.lines[sel]?.text;

// What a bit that cross-fades says (core.swaps): its text, and what it says to VoiceOver, so a bit drawn with no text
// at all (a track, which says where it stands only in words for VoiceOver) cross-fades as that changes too.
const swapText = (bit) => (bit ? `${bit.textContent}|${bit.getAttribute('aria-label') ?? ''}` : undefined);

// What holds a line's words: the words themselves when a band of light crosses them (shineHTML), without the copy of
// them it shows, which is neither read nor measured; else the line's text.
const wordsOf = (what) => what?.querySelector('.shine') ?? what;
const calm = matchMedia('(prefers-reduced-motion: reduce)');

function rowKey(row) { return row.dataset.id; }

// Which row each new one takes the place of: [[its id, the old one's]], for a row that wasn't there before, from the
// rows it names (`was`): the first of them that was there before (`before`, their ids), is gone now, and that no
// other new row took first. `rows` are the rebuilt list's, in order, each { id, was }.
function rowTakesPlace(rows, before) {
  const now = new Set(rows.map((r) => r.id)), taken = new Set(), pairs = [];
  for (const { id, was } of rows) {
    if (before.has(id)) continue;
    const old = was.find((w) => before.has(w) && !now.has(w) && !taken.has(w));
    if (!old) continue;
    taken.add(old);
    pairs.push([id, old]);
  }
  return pairs;
}

// Of the elements marked to be carried from one row to another (`data-carry`: the ask on a module's row that stands for
// several sessions, moving to its own session's row as they show, and back), the keys of those that are in another row
// now: `now` and `before` are each [{ key, row }], every element marked, by its key and its row's id. A key marked
// twice on either side is nobody's, so nothing is carried that might be the wrong one.
function carriedKeys(now, before) {
  const once = (list) => {
    const seen = new Map();
    for (const { key, row } of list) seen.set(key, seen.has(key) ? null : row);
    return seen;
  };
  const was = once(before), is = once(now);
  return [...is].filter(([key, row]) => row && was.get(key) && was.get(key) !== row).map(([key]) => key);
}

// Which of a row's lines (`lines`, each { top, height }) the way a carried element goes, from `from` to `to` (each
// { top, height }), passes over: their indexes. Those lines are out of its way while it travels, a lane cleared
// before it enters it (a point at each end of a line, where a line meets its neighbour, doesn't count).
function carryCrosses(from, to, lines) {
  const top = Math.min(from.top, to.top), bottom = Math.max(from.top + from.height, to.top + to.height);
  return lines.flatMap((l, i) => (l.top < bottom - 1 && l.top + l.height > top + 1 ? [i] : []));
}

// How many of the list's rows, headers and foot lines lie between two of them in its order (`order`, as listOrder
// gives it; `a` and `b`, either missing counting as none between): a carried element goes only between neighbours,
// never over another row's words.
function rowsBetween(order, a, b) {
  const i = order.indexOf(a), j = order.indexOf(b);
  return i < 0 || j < 0 ? 0 : Math.max(0, Math.abs(i - j) - 1);
}
// The way a carried element goes, from `from` to `to` (each { top, height }), as the list ends up: the lines in its way
// that are held out of it till it has landed, as indexes, of the row it lands in (`dest`) and of the row it left if
// that row stays (`source`), each [{ top, height }]; or null, when anything else lies between the two rows (`between`,
// rowsBetween's, before the rebuild and after), when it isn't carried at all, and simply folds and grows.
function carryWay(from, to, { source = [], dest = [], between = 0 } = {}) {
  if (between) return null;
  return { source: carryCrosses(from, to, source), dest: carryCrosses(from, to, dest) };
}
// When a row coming into the list can show without its words lying on another's (`a`: { start, end }, each its
// { top, height } as the rebuild starts and as it ends up), given the rows moving on past it (`moving`, each
// { old, end } tops: where it was and where it ends up): the share of the list's motion (0 to 1, its ease's) by when
// every one of them that ends up below it has moved off it. A row coming into room the rows below are still making
// waits for it to be made, as nothing is drawn over words.
function clearsBy(a, moving) {
  const startBottom = a.start.top + a.start.height, endBottom = a.end.top + a.end.height;
  let share = 0;
  for (const m of moving) {
    if (m.end < endBottom - 1 || m.old >= startBottom - 1) continue;  // ends above it, or was never on it
    const gain = (m.end - m.old) - (endBottom - startBottom);  // how much more it moves down than the row's foot does
    share = Math.max(share, gain > 0 ? Math.min(1, (startBottom - 1 - m.old) / gain) : 1);
  }
  return share;
}
// How long a row coming in (`a`, as for clearsBy) waits, in ms, before it fades in: till the last of the things moving
// on past its place (`movers`, each { old, end, ms }: a row, a project's header, a group's foot line) has moved off it,
// each on its own clock (`ms`, a header's quicker; else `span`), after `lead`, when what leaves goes first.
function arrivalWait(a, movers, lead = 0, span = MORPH_MS) {
  return Math.round(Math.max(0, ...movers.map((m) => {
    const share = clearsBy(a, [m]);
    return share > 0 ? lead + morphTimeAt(share) * (m.ms || span) : 0;
  })));
}
// When the list's motion is `share` done (0 to 1), as a share of its time: the inverse of its ease (morphCurve).
function morphTimeAt(share) {
  if (share <= 0) return 0;
  if (share >= 1) return 1;
  let lo = 0, hi = 1;
  for (let i = 0; i < 24; i++) {
    const mid = (lo + hi) / 2;
    if (morphCurve(mid) < share) lo = mid; else hi = mid;
  }
  return hi;
}

// Of the elements carried to another row (carriedKeys: `now` and `before`, each [{ key, row }]), those that land at
// once, not travelling (any not in `animated`: with reduced motion, a list drawn still, one out of sight, one that
// holds the keyboard, or one with anything in its way), each of which still counts as only just shown where it is.
function carryLandsAtOnce(now, before, animated = []) {
  return carriedKeys(now, before).filter((key) => !animated.includes(key));
}

// Where an element sits in the list's scrolled content, and how wide it is.
function place(list, el) {
  const box = list.getBoundingClientRect(), r = el.getBoundingClientRect();
  return { top: r.top - box.top + list.scrollTop, left: r.left - box.left, width: r.width, height: r.height };
}

// The rows out of the list's visible part (inside its edges; one under the header counts as in it) both where they were
// and where the rebuilt list puts them, measured before anything is given its starting size: their lines' text takes
// its new words as they are, as nobody would see them write in and writing them draws the page again every frame.
// Their room still grows and folds as ever, so what can be seen moves as it always does. The row you're on always
// writes in, as its copy may be held at the list's edge.
function outOfSight(list, before) {
  const top = list.scrollTop, bottom = top + list.clientHeight;
  const off = (r) => r.top + r.height <= top || r.top >= bottom;
  return new Set([...list.querySelectorAll('.row[data-id]')].filter((row) => {
    const old = before.get(rowKey(row));
    return old && !row.classList.contains('focused') && off(old) && off(place(list, row));
  }));
}

function snapshot(list) {
  const rows = new Map(), heads = new Map();
  for (const head of list.querySelectorAll('.project[data-key]'))
    heads.set(head.dataset.key, { ...place(list, head), el: head });
  rows.heads = heads;
  // A group's foot's lines (core.slots.groupFoot, each with its own key, data-foot), as a header is.
  rows.feet = new Map([...list.querySelectorAll('[data-foot]')].filter((foot) => !foot.closest('.prows.closed'))
    .map((foot) => [foot.dataset.foot, { ...place(list, foot), el: foot }]));
  // What's marked to be carried to another row (data-carry), by its key, with its row's id; a key marked twice is in
  // `marks` all the same, for carriedKeys to leave alone.
  rows.marks = carryMarks(list).map((m) => ({ ...m, ...place(list, m.el) }));
  rows.order = listOrder(list);
  for (const row of list.querySelectorAll('.row[data-id]')) {
    const parts = {};
    for (const sel of rowParts()) {
      const el = row.querySelector(':scope > .main > ' + sel);
      // `shape`: where a line that a module animates by itself had its parts, to animate from.
      const line = core.lines[sel];
      // `exact`: its height unrounded, which a line carried to another row folds from, so nothing steps as it goes.
      if (el) parts[sel] = { el, text: partText(sel)?.(el), height: el.offsetHeight, shape: line?.shape?.(el),
                             exact: el.getBoundingClientRect().height };
    }
    rows.set(rowKey(row), { ...place(list, row), height: row.offsetHeight, parts, el: row,
                            swaps: core.swaps.map((sel) => swapText(row.querySelector(sel))),
                            // in a folded group
                            hidden: !!row.closest('.prows.closed') || (row.closest('.prows')?.offsetHeight ?? 2) < 2 });
  }
  return rows;
}

// Animates an element's inline styles from `from` to `to` over `ms`, after `delay`, then clears them.
function tween(el, from, to, done, ms = MORPH_MS, ease = MORPH_EASE, delay = 0) {
  el.style.transition = 'none';
  Object.assign(el.style, from);
  el.offsetHeight;  // apply the start before animating from it
  el.style.transition = Object.keys(to)
    .map((k) => `${k.replace(/[A-Z]/g, (c) => '-' + c.toLowerCase())} ${ms}ms ${ease} ${delay}ms`).join(', ');
  Object.assign(el.style, to);
  setTimeout(() => {
    el.style.transition = '';
    for (const k of new Set([...Object.keys(from), ...Object.keys(to)])) el.style[k] = '';
    done?.();
  }, ms + delay + 30);
}

// A line taking new text that rolls like a ticker (the header's build name, Spotify's song): the old text rolls out as
// the new rolls in, clipped to the line, and the line eases between their heights. It rolls up, or down with `down`.
// Only the text rolls; a label in the line (`.who`) stays put and just changes. The rolling copies ride inside the line
// (its own text hidden underneath), so they move with it when the line above changes height too.
function rollLine(row, el, was, down) {
  const oldH = was.height, newH = el.offsetHeight;
  const leaving = was.el.cloneNode(true), arriving = el.cloneNode(true);
  for (const copy of [leaving, arriving]) {
    copy.querySelectorAll('.roll-copy').forEach((c) => c.remove());  // the old line may itself have been rolling
    copy.querySelectorAll('.swap').forEach((c) => c.classList.remove('swap'));  // nor replay a cross-fade it had
    copy.classList.add('roll-copy');
    Object.assign(copy.style, { position: 'absolute', left: '0', right: '0', top: '0', margin: '0',
                                visibility: 'visible', pointerEvents: 'none' });
    // A copy's label is there but hidden, so its text sits where the line's own does.
    copy.querySelectorAll(':scope > .who').forEach((label) => { label.style.visibility = 'hidden'; });
  }
  Object.assign(el.style, { position: 'relative', visibility: 'hidden', overflow: 'hidden' });
  const label = el.querySelector(':scope > .who');
  if (label) label.style.visibility = 'visible';  // the line's own label shows throughout, in place
  el.append(leaving, arriving);
  tween(el, { height: oldH + 'px' }, { height: newH + 'px' }, () => {
    leaving.remove();
    arriving.remove();
    Object.assign(el.style, { position: '', visibility: '', overflow: '' });
    if (label) label.style.visibility = '';
  });
  const way = down ? -1 : 1;  // which side the new text comes in from: below (1) or above (-1)
  tween(leaving, { transform: 'translateY(0)', opacity: '1' },
        { transform: `translateY(${-way * oldH}px)`, opacity: '0' });
  tween(arriving, { transform: `translateY(${way * newH}px)`, opacity: '0' },
        { transform: 'translateY(0)', opacity: '1' });
}

// ---- Your message and Claude's line, written in and erased ----
// A chat line's text changes as if written: the old text erases from its end back to its start, then the new text
// writes in from there, each by a soft edge (CHAT_EDGE points wide), so the two never meet. What they share at their
// start, by whole words, stays, and only the rest is rewritten (the next step's "Reading "). A reply on two lines
// writes its first line, then its second, and erases the other way round. Claude's time beside its working text rides
// just past what shows; it's written and erased with the line only when the line turns into or out of working. The
// label changes as the new text starts. Writing keeps a steady pace and lands softly, erasing is its mirror, a little
// quicker, and the whole of it, with both lines', fits in the time the rest of the rebuild's motion takes (MORPH_MS),
// so the next rebuild never cuts it short. A new line writes in as its room opens; one that's gone erases, then folds.
// When both lines change at once, yours goes first and Claude's follows (CHAT_STAGGER); going, Claude's goes first.
// Any other line of text, a module's own, takes new words the same way (rewriteText).
const CHAT_EDGE = 26, CHAT_GAP = 40, CHAT_LEAD = 100, CHAT_STAGGER = 240, CHAT_STAGGER_GONE = 140;
const MASK_KEYS = ['webkitMaskImage', 'maskImage', 'webkitMaskSize', 'maskSize', 'webkitMaskPosition', 'maskPosition',
                   'webkitMaskRepeat', 'maskRepeat'];

// The easing a CSS cubic-bezier() draws, as a function of how far through it is (0 to 1), for motion run frame by
// frame (the chat lines' edge) and for the list's height while some of it starts late (listFrames).
function cubicBezier(x1, y1, x2, y2) {
  const cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx;
  const cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
  const x = (t) => ((ax * t + bx) * t + cx) * t;
  return (p) => {
    if (!(p > 0)) return 0;
    if (p >= 1) return 1;
    let lo = 0, hi = 1;
    for (let i = 0; i < 24; i++) {
      const mid = (lo + hi) / 2;
      if (x(mid) < p) lo = mid; else hi = mid;
    }
    const t = (lo + hi) / 2;
    return ((ay * t + by) * t + cy) * t;
  };
}
const morphCurve = cubicBezier(0.2, 0.8, 0.2, 1);  // MORPH_EASE's
const writeCurve = cubicBezier(0, 0, 0.58, 1), eraseCurve = cubicBezier(0.42, 0, 1, 1);

// What two texts share at their start, by whole words, which stays as the rest is rewritten: the next step's verb.
// All of it when they're the same; none when they part within their first word.
function sharedStart(a, b) {
  let i = 0;
  while (i < a.length && i < b.length && a[i] === b[i]) i++;
  if ((i === a.length || a[i] === ' ') && (i === b.length || b[i] === ' ')) return i;
  return a.slice(0, i).lastIndexOf(' ') + 1;
}

// How long writing and erasing a stretch of text take, by its length along the way (points): a steady pace, erasing a
// little quicker.
const writeMs = (d) => Math.min(560, Math.max(200, 140 + d * 0.9));
const eraseMs = (d) => Math.min(340, Math.max(140, 100 + d * 0.6));

// When each part of a chat line's change runs, from the start of the rebuild's motion: after `delay`, its old text
// erases (`erase` ms; none for a new line), a moment's pause unless part of it stays (`keeps`), then the new text
// writes (`write` ms; none for a line that's gone). Erasing and writing are made quicker, if they must be, to end
// within MORPH_MS.
function chatTimes(delay, eraseLength, writeLength, keeps) {
  const erase = eraseLength > 0 ? eraseMs(eraseLength) : 0, write = writeLength > 0 ? writeMs(writeLength) : 0;
  const gap = erase && write && !keeps ? CHAT_GAP : 0, total = delay + erase + gap + write, room = MORPH_MS - 40;
  const k = total > room ? Math.max(0, room - delay) / (total - delay) : 1;
  return { delay, erase: erase * k, gap: gap * k, write: write * k };
}

// The list's own height, as keyframes for its easing from `from` to `to` over the rebuild's whole second: on the
// motion's curve once the rest of the list moves (after `lead`, when what leaves goes first), but for the chat lines
// that give up their room only once their old text has gone (`late`: how much each gives, from when, for how long, on
// the same curve, on the rebuild's own clock), so the panel's bottom edge stays with them.
function listFrames(from, to, late, count = 30, lead = 0) {
  const rest = to - from - late.reduce((sum, l) => sum + l.delta, 0), frames = [];
  for (let i = 0; i <= count; i++) {
    const t = (i / count) * MORPH_MS;
    let h = from + rest * morphCurve((t - lead) / (MORPH_MS - lead));
    for (const l of late) h += l.delta * morphCurve((t - l.start) / l.ms);
    frames.push({ height: `${h.toFixed(2)}px`, offset: i / count });
  }
  return frames;
}

// Where a chat line's text runs (textOn, for its `.what`); with `withTime`, the time beside Claude's working text as the
// last part of the way.
function textPath(line, keep, withTime) {
  return textOn(line.querySelector(':scope > .what'), keep, withTime && line.querySelector(':scope > .elapsed'));
}

// Where an element's text runs, as rows in reading order, in its own points: each row from the text's start to its end,
// cut at the box's edge (a row cut short ends at the edge, where its "…" is), a row's length and the edge's width along
// the way for each. With `keep`, how far along the way its first `keep` letters end; with `time`, an element beside the
// text as the last part of the way.
function textOn(what, keep, time = null) {
  const box = what.getBoundingClientRect();
  const lh = parseFloat(getComputedStyle(what).lineHeight) || 15, range = document.createRange();
  const bandOf = (r) => Math.floor((r.top - box.top + r.height / 2) / lh);
  range.selectNodeContents(wordsOf(what));
  const ends = new Map();
  for (const r of range.getClientRects()) {
    const band = bandOf(r);
    if (r.width < 0.5 || band < 0 || (band + 1) * lh > box.height + 1) continue;  // past the lines it shows
    ends.set(band, Math.max(ends.get(band) ?? 0, Math.min(r.right, box.right) - box.left));
  }
  const rows = [...ends].sort((a, b) => a[0] - b[0]).map(([band, len]) => ({ band, top: band * lh, len }));
  // Cut short with a "…": the words wider than the box that shows them (its scroll width would count the band's
  // moving copy too), else the line's text wider or taller than its box.
  const shining = what.querySelector(':scope > .shining');
  const cut = shining ? wordsOf(what).getBoundingClientRect().width > shining.clientWidth + 1
    : what.scrollWidth > what.clientWidth + 1 || what.scrollHeight > what.clientHeight + 1;
  if (rows.length && cut)
    rows[rows.length - 1].len = box.width;
  let off = 0;
  for (const row of rows) { row.off = off; off += row.len + CHAT_EDGE; }
  let keepPos = 0;
  const text = what.querySelector('.shine')?.firstChild ?? what.firstChild;
  if (keep && text?.nodeType === Node.TEXT_NODE) {
    range.setStart(text, 0);
    range.setEnd(text, Math.min(keep, text.length));
    const last = [...range.getClientRects()].filter((r) => r.width >= 0.5).pop();
    const band = last && bandOf(last), row = last && rows.find((r) => r.band === band), end = rows[rows.length - 1];
    if (row) keepPos = row.off + Math.min(last.right, box.right) - box.left;
    else if (last && end && band > end.band) keepPos = end.off + end.len;  // past the lines it shows: all of them stay
  }
  const beside = time ? { el: time, off, w: time.getBoundingClientRect().width } : null;
  return { what, rows, lh, width: box.width, keepPos, time: beside, length: off + (beside ? beside.w + CHAT_EDGE : 0) };
}

function setMask(el, images, sizes, places) {
  const s = el.style;
  s.webkitMaskImage = s.maskImage = images.join(', ') || 'linear-gradient(transparent, transparent)';
  s.webkitMaskSize = s.maskSize = sizes.join(', ');
  s.webkitMaskPosition = s.maskPosition = places.join(', ');
  s.webkitMaskRepeat = s.maskRepeat = 'no-repeat';
}

// Shows a line's text (textPath) up to `pos` along the way, and all of it before `keep`, through a soft edge on each
// row; returns where what shows of its first row ends.
function showPath(path, pos, keep) {
  const images = [], sizes = [], places = [];
  let shown = 0;
  path.rows.forEach((row, i) => {
    const e = Math.min(Math.max(pos - row.off, 0), row.len + CHAT_EDGE);
    const a = Math.max(Math.min(Math.max(keep - row.off, 0), row.len), e - CHAT_EDGE), b = Math.max(a + 0.01, e);
    images.push(`linear-gradient(to right, #000 ${a.toFixed(1)}px, transparent ${b.toFixed(1)}px)`);
    sizes.push(`${path.width}px ${path.lh}px`);
    places.push(`0 ${row.top}px`);
    if (i === 0) shown = Math.min(b, row.len);
  });
  setMask(path.what, images, sizes, places);
  if (path.time) {
    const e = Math.min(Math.max(pos - path.time.off, 0), path.time.w + CHAT_EDGE);
    setMask(path.time.el, [`linear-gradient(to right, #000 ${Math.max(0, e - CHAT_EDGE).toFixed(1)}px, `
                           + `transparent ${Math.max(0.01, e).toFixed(1)}px)`], ['100% 100%'], ['0 0']);
  }
  return shown;
}

// A chat line as it is at rest: no mask, its time and label where they belong. With `whole`, the line's own styles go
// too (a copy of a line that was moving).
function settleLine(line, whole = false) {
  for (const part of line.querySelectorAll(':scope > .what, :scope > .elapsed, :scope > .chat-end'))
    for (const k of [...MASK_KEYS, 'transform']) part.style[k] = '';
  const label = line.querySelector(':scope > .who');
  if (label) label.style.visibility = '';
  if (whole) line.removeAttribute('style');
}

// A copy of a line, just put on the page, keeps its breathing label and its shimmer in step with the line it copies:
// a copy starts its animations over, with the delays worked out when that line was drawn (phase), a second or more
// ago.
function keepInStep(copy) {
  for (const el of [copy, ...copy.querySelectorAll('*')]) {
    // The band's copy takes its window's start (controls.css), so the two never drift apart.
    if (el.parentElement?.classList.contains('glint')) continue;
    // A waiting dot's ring is its ::after, and a working dot's fill its ::before, which take the dot's delay (rows.css).
    const ms = Math.max(parseFloat(getComputedStyle(el).animationDuration) || 0,
                        parseFloat(getComputedStyle(el, '::before').animationDuration) || 0,
                        parseFloat(getComputedStyle(el, '::after').animationDuration) || 0) * 1000;
    if (ms > 0) el.style.animationDelay = `-${Math.round(performance.now() % ms)}ms`;
  }
}

// Runs `draw(t)` each frame, `t` being the time since it started, until `ms` have gone, then `done`; or until `el` has
// left the page (a rebuild replaced it), with nothing more to do but `gone`.
function everyFrame(el, ms, draw, done, gone) {
  const start = performance.now();
  (function step(now) {
    if (!el.isConnected) return gone?.();
    const t = Math.min(ms, Math.max(0, now - start));
    draw(t);
    if (t < ms) requestAnimationFrame(step); else done?.();
  })(start);
}

// A chat line taking new text (your next message, Claude's next step, its reply): `was` is the line as it was
// ({el, height}), `delay` when it starts, `late` where to note a fold that starts late for the list's height. A copy of
// the old line lies over the new one and erases (its label hidden, or, when the label changes, the new one hidden
// until the new text starts); then the copy goes and the line's own text writes in. The copy is the row's, not the
// line's, so the new line's look (Claude's working line on one line) never reaches the old text, and it follows the
// line's place each frame. A line that grows has its room at once, with the rest of the rebuild; one that shrinks keeps
// its room until its old text has gone. What a module put after Claude's words (.chat-end) is the line's own, never the
// copy's: it rides the end of the words that show, old then new, so it never crosses them, and lands where it belongs.
function rewriteLine(el, was, delay = 0, late = null, lead = 0) {
  const what = el.querySelector(':scope > .what'), label = el.querySelector(':scope > .who');
  const row = el.closest('.row');
  if (!what || !label || !row || !was.el.querySelector(':scope > .what')) return;
  const working = (line) => line.dataset.mode === 'work';
  // The label's look changes with Claude's working line, and its words with who sent your line's message.
  const sameLabel = working(was.el) === working(el)
    && was.el.querySelector(':scope > .who')?.textContent === label.textContent;
  const ride = working(was.el) && working(el);
  const old = was.el.cloneNode(true);
  settleLine(old, true);
  old.classList.add('rewrite-old');
  old.inert = true;
  const place = () => Object.assign(old.style, { top: `${el.offsetTop}px`, left: `${el.offsetLeft}px`,
                                                 width: `${el.offsetWidth}px` });
  Object.assign(old.style, { position: 'absolute', margin: '0', pointerEvents: 'none' });
  place();
  row.append(old);
  keepInStep(old);
  old.querySelector(':scope > .chat-end')?.style.setProperty('visibility', 'hidden');
  const oldLabel = old.querySelector(':scope > .who');
  if (sameLabel) oldLabel.style.visibility = 'hidden';
  else label.style.visibility = 'hidden';
  const oldWhat = old.querySelector(':scope > .what');
  const keep = was.el.dataset.mode === el.dataset.mode
    ? sharedStart(wordsOf(oldWhat).textContent, wordsOf(what).textContent) : 0;
  const from = textPath(old, keep, !ride), to = textPath(el, keep, !ride);
  const time = ride && el.querySelector(':scope > .elapsed'), end = el.querySelector(':scope > .chat-end');
  if (ride) old.querySelector(':scope > .elapsed')?.style.setProperty('visibility', 'hidden');
  // Riding, the time keeps the gap it has at rest from the end of what shows (`shown`, in the text's points): it ends
  // where it belongs as the new text's first row ends.
  const timeAt = to.rows[0]?.len ?? 0;
  const tm = chatTimes(delay, from.length - from.keepPos, to.length - to.keepPos, keep > 0);
  const oldH = was.height, newH = el.offsetHeight;
  if (newH > oldH + 0.5) {
    el.style.overflow = 'hidden';
    tween(el, { height: oldH + 'px' }, { height: newH + 'px' }, () => { el.style.overflow = ''; }, MORPH_MS - lead,
          MORPH_EASE, lead);  // after what leaves has gone (`lead`, morph's)
  } else if (newH < oldH - 0.5) {
    const start = tm.delay + tm.erase, ms = MORPH_MS - start;
    el.style.height = oldH + 'px';
    late?.push({ delta: newH - oldH, start, ms });
    setTimeout(() => tween(el, { height: oldH + 'px' }, { height: newH + 'px' }, null, ms), start);
  }
  eraseThenWrite(el, old, from, to, tm, {
    frame(shown, erasing) {
      if (erasing) place();
      if (time) time.style.transform = `translateX(${(shown - timeAt).toFixed(1)}px)`;
      if (end) end.style.transform = `translateX(${(shown - timeAt).toFixed(1)}px)`;
    },
    swap() { label.style.visibility = ''; },
  }).then((written) => { if (written) settleLine(el); });
}

// Where a rewrite has got to `t` ms in (eraseThenWrite), for old text erasing down to what it shares with the new, then
// the new writing in from there (`from` and `to`, each { length, keepPos } along its way: textOn), on times `tm`
// (chatTimes): { erasing: true, pos } as the old erases, then { erasing: false, pos } as the new writes.
function rewriteAt(t, from, to, tm) {
  const swapAt = tm.delay + tm.erase + tm.gap;
  if (t < swapAt) {
    const p = tm.erase ? eraseCurve((t - tm.delay) / tm.erase) : 1;
    return { erasing: true, pos: from.length - (from.length - from.keepPos) * p };
  }
  return { erasing: false, pos: to.keepPos + (to.length - to.keepPos) * writeCurve((t - swapAt) / tm.write) };
}

// The old text erasing on `old`, a copy of it laid over `el`, then the copy going and `el`'s own text writing in, along
// their ways (`from`, `to`: textOn) on times `tm` (chatTimes): all of the new text is hidden under the old till then,
// what they share too. Each frame, `frame(shown, erasing)`, with where what shows of the first row ends; `swap()` as
// the copy goes and the new text starts. Resolves true once all of it is written, or false if `el` left the page first.
function eraseThenWrite(el, old, from, to, tm, { frame, swap } = {}) {
  showPath(to, 0, 0);
  let swapped = false;
  return new Promise((resolve) => everyFrame(el, tm.delay + tm.erase + tm.gap + tm.write, (t) => {
    const at = rewriteAt(t, from, to, tm);
    if (!at.erasing && !swapped) {
      swapped = true;
      old.remove();
      swap?.();
    }
    const shown = showPath(at.erasing ? from : to, at.pos, at.erasing ? from.keepPos : to.keepPos);
    frame?.(shown, at.erasing);
  }, () => {
    old.remove();
    resolve(true);
  }, () => {
    old.remove();
    resolve(false);
  }));
}

// A bit that has just taken new content cross-fades into it, as a row's swapped bits do (.swap, core.swaps), started
// afresh even if it was already fading in: for a page that changes a bit by itself, outside the list's rebuild (One
// Task's track as its next step comes).
function swapIn(el) {
  if (!el) return;
  el.classList.remove('swap');
  void el.offsetWidth;  // so the animation starts over
  el.classList.add('swap');
}

// Any line of text taking new words as a chat line does (rewriteLine), such as a step's word in a module's own view:
// `el` already says what it says now, `was` what it said. What they share at their start, by whole words, stays; the
// rest of the old erases from its end, on a copy laid over the line, then the new writes in from there, at the chat
// line's pace and on its curves. `writing` is told as the new words start (with nothing to erase, at once). Under
// reduced motion, or with the same words, they're simply there. Resolves once all of them are, or the line has gone.
function rewriteText(el, was, { writing } = {}) {
  const now = el.textContent;
  if (calm.matches || was === now || !el.isConnected) {
    writing?.();
    return Promise.resolve();
  }
  const old = el.cloneNode(false);
  old.textContent = was;
  old.classList.add('rewrite-old');
  old.inert = true;
  for (const k of MASK_KEYS) old.style[k] = '';
  Object.assign(old.style, { position: 'absolute', margin: '0', pointerEvents: 'none', top: `${el.offsetTop}px`,
                             left: `${el.offsetLeft}px`, width: `${el.offsetWidth}px` });
  el.after(old);
  const keep = sharedStart(was, now), from = textOn(old, keep), to = textOn(el, keep);
  const tm = chatTimes(0, from.length - from.keepPos, to.length - to.keepPos, keep > 0);
  return eraseThenWrite(el, old, from, to, tm, { swap: writing }).then(() => {
    for (const k of MASK_KEYS) el.style[k] = '';
  });
}

// When each of a row's chat lines that changes in a rebuild starts ({'.you': ms, '.claude': ms}, only those that
// change): at once, but when both do, yours first and Claude's after it, or, both going, Claude's first.
function chatDelays(main, old) {
  const changes = {};
  for (const sel of ['.you', '.claude']) {
    const el = main.querySelector(':scope > ' + sel), was = old.parts[sel];
    if (el ? !was || partText(sel)(el) !== was.text : was) changes[sel] = el ? (was ? 'changed' : 'new') : 'gone';
  }
  const sels = Object.keys(changes), both = sels.length === 2;
  const going = both && changes['.you'] === 'gone' && changes['.claude'] === 'gone';
  return Object.fromEntries(sels.map((sel) => [sel, !both ? 0
    : going ? (sel === '.you' ? CHAT_STAGGER_GONE : 0) : (sel === '.claude' ? CHAT_STAGGER : 0)]));
}

// A chat line that's new (a turn starting): its text writes in after `delay`, as its room opens (morph).
function writeIn(el, delay) {
  if (!el.querySelector(':scope > .what')) return;
  const path = textPath(el, 0, true), tm = chatTimes(delay, 0, path.length, false);
  showPath(path, 0, 0);
  everyFrame(el, tm.delay + tm.write,
             (t) => showPath(path, path.length * writeCurve((t - tm.delay) / tm.write), 0), () => settleLine(el));
}

// A chat line that's gone (the session gone quiet), as its copy where it was (`ghost`, .folding): its text erases
// after `delay`, then it folds away, `late` noting the fold for the list's height. Says when the fold starts and how
// long it takes ({ start, ms }), so a line coming in under it can take its room as it goes.
function eraseOut(ghost, delay, late) {
  settleLine(ghost);
  keepInStep(ghost);
  const path = textPath(ghost, 0, true), tm = chatTimes(delay, path.length, 0, false);
  const h = ghost.offsetHeight, start = tm.delay + tm.erase, ms = MORPH_MS - start;
  late?.push({ delta: -(h + (parseFloat(getComputedStyle(ghost).marginTop) || 0)), start, ms });
  showPath(path, path.length, 0);
  everyFrame(ghost, start, (t) => showPath(path, path.length * (1 - eraseCurve((t - tm.delay) / tm.erase)), 0));
  // Its label ("Claude") goes with its words, as they erase, so the line is empty before it folds and nothing coming
  // in under it (a bubble taking its place) ever shows under what it said.
  ghost.querySelector(':scope > .who')?.animate([{ opacity: 1 }, { opacity: 0 }],
    { delay: tm.delay, duration: Math.max(1, tm.erase), easing: 'ease-in', fill: 'forwards' });
  setTimeout(() => tween(ghost, { height: h + 'px', opacity: '1' }, { height: '0px', ...FLAT, opacity: '0' },
                         () => ghost.remove(), ms), start);
  return { start, ms };
}

// A copy of what was there, laid over the list where it was, fading out (.fading, so nothing takes it for the row).
function fadeAway(list, old, ms = MORPH_MS) {
  const ghost = old.el.cloneNode(true);
  ghost.classList.remove('is-hover', 'arrive', 'glide');
  ghost.classList.add('fading');
  Object.assign(ghost.style, { position: 'absolute', top: old.top - list.clientTop + 'px', left: old.left + 'px',
                               width: old.width + 'px', margin: '0', pointerEvents: 'none', zIndex: '1' });
  list.appendChild(ghost);
  tween(ghost, { opacity: '1', transform: 'translateY(0) scale(1)' },
        { opacity: '0', transform: 'translateY(-4px) scale(0.98)' }, () => ghost.remove(), ms);
  return ghost;
}

// ---- What's carried from one row to another ----
// An element marked `data-carry` that's in another row after a rebuild (carriedKeys: the ask on a module's row that
// stands for several sessions, going to its own session's row as they show, and back as they fold) travels there as
// one, in an order that never has it cross words: the rows make room for it first (CARRY_AFTER, by when the list's
// moves are 83% done, MORPH_EASE; or, when rows leave as it goes, by when they have gone, LEAVE_MS, as the rest only
// starts to close the gap, which it goes up ahead of), then it goes (CARRY_MS, the list's ease, by when they're 99%
// done), its copy over the list, from where it was to where the layout ends up, measured as rebuilt, before anything
// has its starting size; then the lines it passed over write in (CARRY_WRITE_MS, lifting 3px), having stayed out of its
// way: its new row's, and, when the row it left stays, that row's (carryWay), whose element's room there folds. When
// the row it left is going, that row's lines in its way fade first, by the time it sets off (carryClears). Its copy is
// only a picture (pictureOf, as the held row's is), a press on it answering nothing (carryAcross), and the element
// itself shows where it landed once the list's motion is done, when it's where its copy is. It isn't carried, but folds
// and grows as any line does, when another row lies between the two (rowsBetween), when it holds the keyboard (a box
// typed in, which stays in sight), when it's out of sight both where it was and where it goes, and under reduced motion
// or a list drawn still. Carried or not, what it holds counts as only just shown where it lands (core.carried,
// carriedAtOnce).
const CARRY_AFTER = 300, CARRY_MS = 420, CARRY_WRITE_MS = 260;
// What leaves the list as something carried changes row goes first, faded by when it sets off; the rest then moves.
const LEAVE_MS = CARRY_AFTER;

// What makes a copy of something on the list only a picture of it (the held row's, sticky.js, and what's carried): none
// of the data the page's parts find things by, so none of them ever takes the copy for what it copies, no id or tip,
// none of the inline motion it was copied in the middle of, and nothing that takes the keyboard or a press (inert).
// Given the copy, once its caller has settled what's its own to settle; returns it.
function pictureOf(copy) {
  for (const el of [copy, ...copy.querySelectorAll('*')])
    for (const name of el.getAttributeNames())
      if (name.startsWith('data-') || name === 'id' || name === 'title') el.removeAttribute(name);
  copy.removeAttribute('style');
  copy.querySelectorAll('[style]').forEach((el) => { el.style.transform = ''; el.style.transition = ''; });
  copy.inert = true;
  return copy;
}

// A picture of a carried element, to travel over the list (pictureOf), without what its line was doing as it went
// (a chat line's writing, a cross-fade, a fold).
function carryCopy(el) {
  const copy = el.cloneNode(true);
  if (copy.matches('.you, .claude')) settleLine(copy);
  for (const part of [copy, ...copy.querySelectorAll('*')])
    part.classList.remove('swap', 'folding', 'arrive', 'is-hover');
  pictureOf(copy).setAttribute('aria-hidden', 'true');
  return copy;
}

// Carries one element (`c`: { key, el, from, to, hold }) from where it was (`from`, its old place and element) to
// where it lands (`to`), holding back the lines of its new row it passes over (`hold`) till it has. Its copy rides in
// an empty box of its own (`shield`), which takes the pointer in its place: a press on what's carried, its buttons
// among them, lands on nothing any part handles, so it never answers anything, and only waits for the element itself,
// shown where it landed, whose own guard for what's only just shown then holds. Under the header and the strips at
// the list's edges (z-index 1, as what fades away is), never over them.
function carryAcross(list, c) {
  const copy = carryCopy(c.from.el), at = (p) => ({ top: p.top - list.clientTop + 'px', left: p.left + 'px',
                                                    width: p.width + 'px' });
  const shield = document.createElement('div');
  shield.setAttribute('aria-hidden', 'true');
  Object.assign(shield.style, { position: 'absolute', zIndex: '1', ...at(c.from) });
  Object.assign(copy.style, { margin: '0', width: '100%', boxSizing: 'border-box' });
  shield.appendChild(copy);
  list.appendChild(shield);
  shield.animate([at(c.from), at(c.to)], { delay: CARRY_AFTER, duration: CARRY_MS, easing: MORPH_EASE, fill: 'both' });
  c.el.style.visibility = 'hidden';
  for (const line of c.hold)
    line.animate([{ opacity: 0, transform: 'translateY(3px)' }, { opacity: 1, transform: 'none' }],
                 { delay: CARRY_AFTER + CARRY_MS, duration: CARRY_WRITE_MS, easing: MORPH_EASE, fill: 'backwards' });
  setTimeout(() => {
    shield.remove();
    // Drawn again meanwhile: what's there now is as it ends up, and what holds the key now counts as only just shown.
    if (!c.el.isConnected) return carriedAtOnce(list, [c.key]);
    c.el.style.visibility = '';
    for (const landed of core.carried) landed(c.el, c.key);
  }, MORPH_MS + 40);  // once the list's motion is done (as state.settleUntil says), its last points eased too
}

// What's marked to be carried on the list (data-carry), outside folded groups: each { key, row: its row's id, el }.
function carryMarks(list) {
  return [...list.querySelectorAll('.row[data-id] [data-carry]')].filter((el) => !el.closest('.prows.closed'))
    .map((el) => ({ key: el.dataset.carry, row: rowKey(el.closest('.row[data-id]')), el }));
}
// The list's rows, headers and foot lines, in order, for rowsBetween.
function listOrder(list) {
  return [...list.querySelectorAll('.row[data-id], .project[data-key], [data-foot]')]
    .filter((el) => !el.matches('.fading'))
    .map((el) => (el.matches('.row') ? `row:${el.dataset.id}` : el.matches('.project') ? `head:${el.dataset.key}`
      : `foot:${el.dataset.foot}`));
}
// Tells the modules that each of `keys`, carried to another row without travelling there, is where it lands: what it
// holds counts as only just shown there all the same (core.carried), so a press meant for where it was never answers
// it.
function carriedAtOnce(list, keys) {
  for (const key of keys) {
    const el = carryMarks(list).find((m) => m.key === key && !m.el.closest('.fading'))?.el;
    if (el) for (const landed of core.carried) landed(el, key);
  }
}

// The carries in a rebuilt list (`before`, its snapshot): each with where it lands and the lines in its way, of the row
// it lands in and of the row it left if that stays, measured now, as the list ends up (carryWay). Not for one whose old
// place and new are both out of the list's visible part, which nobody would see go; nor for one holding the keyboard (a
// box typed in on a request), which stays in sight to take what's typed; nor for one with another row between the two
// it goes between: those fold and grow as any line does.
function carriesIn(list, before) {
  const marks = carryMarks(list), order = listOrder(list), active = document.activeElement;
  const top = list.scrollTop, bottom = top + list.clientHeight, off = (p) => p.top + p.height <= top || p.top >= bottom;
  const linesOf = (row, skip) => (row ? [...row.querySelector(':scope > .main').children].filter((l) => l !== skip)
    : []);
  return carriedKeys(marks, before.marks).map((key) => {
    const { el, row } = marks.find((m) => m.key === key), from = before.marks.find((m) => m.key === key);
    const to = place(list, el);
    if ((off(from) && off(to)) || el.contains(active)) return null;
    const left = [...list.querySelectorAll('.row[data-id]')]
      .find((r) => r.dataset.id === from.row && !r.matches('.fading') && !r.closest('.prows.closed'));
    const dest = linesOf(el.closest('.row[data-id]'), el), source = linesOf(left, null);
    const between = rowsBetween(order, `row:${from.row}`, `row:${row}`)
      + rowsBetween(before.order, `row:${from.row}`, `row:${row}`);
    const way = carryWay(from, to, { source: source.map((l) => place(list, l)), dest: dest.map((l) => place(list, l)),
                                     between });
    if (!way) return null;
    return { key, el, row, from, to, hold: [...way.dest.map((i) => dest[i]), ...way.source.map((i) => source[i])] };
  }).filter(Boolean);
}

// The room a list scrolled near its end needs as something carried changes row: the rows that leave stop taking room
// at once (they fade over the list) and the room it lands in starts from nothing, so for a moment the list is shorter
// than where it was scrolled to, and would be pulled back, everything in it jumping down, with no way for the row kept
// under the pointer (core.keepStill) to stay. So the shortfall is held as room at the list's foot, and it stays
// scrolled where it was; and the room shrinks away with the motion, on the same clock as the gap closing (after `lead`,
// over `span`), so the list ends up exactly as long as it is. A row kept below the gap then stays put all the way (the
// list scrolls back as fast as the rows move up), and one kept above it (the area's own row, after a press on its
// count) moves down only by what the list can no longer scroll back, easing as the gap closes, never in one go.
// Scrolled partway, the row is kept as far as the list can scroll back (waitingKeep), as when a row's details fold; a
// list too short to scroll has nothing to keep it by.
function carryRoom(list, scrollWas, lead = 0, span = MORPH_MS) {
  const short = scrollWas + list.clientHeight - list.scrollHeight;
  if (short < 0.5) return;
  const room = document.createElement('div');
  room.setAttribute('aria-hidden', 'true');
  list.appendChild(room);
  tween(room, { height: `${short}px` }, { height: '0px' }, () => room.remove(), span, MORPH_EASE, lead);
  list.scrollTop = scrollWas;
}

// The lines of the row a carried element left, gone from the list (`ghost`, its copy fading where it was), that are in
// the element's way: they go first, by the time it sets off; and the element there, which its own copy stands in for.
function carryClears(list, ghost, c) {
  for (const el of ghost.querySelectorAll('[data-carry]')) {
    if (el.dataset.carry === c.key) el.style.visibility = 'hidden';
  }
  const lines = [...(ghost.querySelector(':scope > .main')?.children || [])].filter((l) => l.dataset.carry !== c.key);
  for (const i of carryCrosses(c.from, c.to, lines.map((l) => place(list, l))))
    lines[i].animate([{ opacity: 1 }, { opacity: 0 }], { duration: CARRY_AFTER, easing: 'ease-out', fill: 'forwards' });
}

// Which card on the list a box is in, by the card's data attributes (which request, session or step it's for), so the
// rebuild finds it again: to leave a box being read where it was scrolled to (a request, which has to be read to its
// end), and to keep the box being typed in with its caret. Null outside a card.
function cardOf(box) {
  const card = box.closest('.perm');
  return card ? cardKey(card) : null;
}
// A card's data attributes, which say which card it is; but for morph's own mark that it's carried to another row
// (data-carry), which comes and goes with where the card is, not with what it's for.
function cardKey(card) {
  return Object.entries(card.dataset).filter(([key]) => key !== 'carry').map(([key, value]) => `${key}:${value}`)
    .join(' ');
}

// Each box morph draws in (the list, and a chat beside the folded cat, chats.js) easing from its old height to its new
// one, kept so that a rebuild or a group's slide during it can stop it where it is; and the boxes drawn once already,
// whose next rebuild animates. Each box's own, so a chat's rebuild never cuts the list's short.
const resizes = new WeakMap(), drawnBefore = new WeakSet();

// Runs `measure` with a box morph draws in at the height it's easing to, since a box partway through easing measures
// short (and a list scrolled to its end scrolls back as it grows), and puts the easing back where it was before
// anything is drawn: for what has to land where the list ends up (a new conversation's row, starts.js), or the room a
// chat beside the folded cat needs once its row has grown (chats.js). The easing is held at its end rather than run
// past it, where it would no longer set the box's height, and the box would measure as its lines are now, each only
// starting to grow or fold.
function atMorphEnd(box, measure) {
  const resize = resizes.get(box);
  const ease = resize?.playState === 'running' ? resize : null, at = ease?.currentTime ?? 0;
  if (ease) {
    ease.effect.updateTiming({ fill: 'forwards' });
    ease.currentTime = MORPH_MS;
  }
  try { return measure(); } finally {
    if (ease) {
      ease.effect.updateTiming({ fill: 'auto' });
      ease.currentTime = at;
    }
  }
}

// How much taller than where it ends a box morph draws in gets on the rest of its way there, from where it is now, 0
// once it has got there: one that shrinks is taller only till it has shrunk, and one whose lines grow at once while
// others fold late (listFrames) goes past both its ends (overshootAhead).
function morphOvershoot(box) {
  const ease = resizes.get(box);
  if (ease?.playState !== 'running') return 0;
  const frames = ease.effect.getKeyframes().map((k) => ({ offset: k.computedOffset, height: parseFloat(k.height) }));
  return overshootAhead(frames, ease.effect.getComputedTiming().progress ?? 0, box.offsetHeight);
}

// How much taller than its last keyframe's height a box gets from `done` (0 to 1) of its way on, given its keyframes,
// each { offset, height }, and its height `now`: what it has passed no longer counts.
function overshootAhead(frames, done, now) {
  const end = frames[frames.length - 1].height;
  return Math.max(0, now - end, ...frames.filter((k) => k.offset >= done).map((k) => k.height - end));
}

const atListEnd = (measure) => atMorphEnd(document.getElementById('list'), measure);

function morph(list, html, { still = false } = {}) {
  const before = drawnBefore.has(list) && !calm.matches && !still ? snapshot(list) : null;
  // What's marked to be carried, noted even when nothing animates, so what lands in another row at once still counts
  // as only just shown there (carriedAtOnce).
  const marksWas = before ? before.marks : drawnBefore.has(list) ? carryMarks(list) : [];
  const wasHeight = before ? list.offsetHeight : 0;  // as it shows now, even partway through easing
  const scrolled = new Map([...list.querySelectorAll('.perm .perm-detail')].map((d) => [cardOf(d), d.scrollTop]));
  // Keep focus and caret in an answer box on the list being typed in (not one beside it, as the reader's).
  const scrollWas = list.scrollTop;  // where the list was scrolled to, which the rebuild may pull back (carryRoom)
  const typing = document.activeElement?.closest?.('.perm .q-type'), typedIn = typing && list.contains(typing);
  const caret = typedIn && { card: cardOf(typing), q: typing.dataset.q,
                             start: typing.type === 'number' ? null : typing.selectionStart,
                             end: typing.type === 'number' ? null : typing.selectionEnd };
  list.innerHTML = html;
  resizes.get(list)?.cancel();
  for (const drawn of core.drawn) drawn(list);  // what the modules size from the new HTML
  for (const d of list.querySelectorAll('.perm .perm-detail')) d.scrollTop = scrolled.get(cardOf(d)) || 0;
  if (caret) {
    const box = [...list.querySelectorAll(`.perm .q-type${caret.q != null ? `[data-q="${caret.q}"]` : ''}`)]
      .find((b) => cardOf(b) === caret.card && !b.closest('.prows.closed'));
    // Not scrolled to: the box is where it was, and one partly out of view would have WebKit centre it, the list
    // jumping under you as you type.
    if (box) {
      box.focus({ preventScroll: true });
      if (caret.start != null) box.setSelectionRange(caret.start, caret.end);
    }
  }
  drawnBefore.add(list);
  const marksNow = carryMarks(list);
  if (!before) return carriedAtOnce(list, carryLandsAtOnce(marksNow, marksWas));
  // A row taking the place of others (data-was: a module's row that stands for several
  // sessions, from the one session's row it stood for, and back) moves from
  // where the first of them was, as one row, rather than that one leaving as this one comes.
  const rowsNow = [...list.querySelectorAll('.row[data-id]')]
    .map((row) => ({ id: rowKey(row),
                     was: (row.dataset.was || '').split(' ').filter(Boolean).map(decodeURIComponent) }));
  for (const [id, was] of rowTakesPlace(rowsNow, new Set(before.keys()))) {
    before.set(id, before.get(was));
    before.delete(was);
  }
  const height = list.offsetHeight;  // as rebuilt, before the lines below are given their starting sizes
  const carries = carriesIn(list, before), carried = new Set(carries.map((c) => c.key));
  carriedAtOnce(list, carryLandsAtOnce(marksNow, marksWas, [...carried]));
  // Where each row, header and foot line ends up, measured now, as rebuilt: for a row coming in, to wait for what's
  // moving off its place.
  const endAt = new Map([...list.querySelectorAll('.row[data-id], .project[data-key], [data-foot]')]
    .map((r) => [r, place(list, r)]));
  // The rows leaving view, and, when something carried changes row as they go (a module's row that stands for several
  // sessions folding them away), what leaves goes first: they fade by when it sets off (LEAVE_MS), and only then does
  // the rest of the rebuild move (`lead`) and close the gap they leave, so nothing moves into their lane while their
  // words are still there.
  const shown = new Set([...list.querySelectorAll('.row[data-id]')].filter((r) => !r.closest('.prows.closed'))
    .map(rowKey));
  const leaving = [...before].filter(([key, old]) => !old.hidden && !shown.has(key));
  const carrying = carriedKeys(marksNow, marksWas).length > 0;  // something marked to be carried changes row
  const lead = leaving.length && carrying ? LEAVE_MS : 0, span = MORPH_MS - lead;
  const unseenRows = outOfSight(list, before);
  // changed: anything animates; moved: something changes size or place, which the panel's height and the copy of the
  // row you're on held at the list's edge follow.
  let changed = false, moved = false;
  const rows = [], late = [];  // late: the chat lines' folds that wait for their text to erase (listFrames)
  const arriving = [];  // the rows coming in, which wait for the rows moving off their place (clearsBy)
  for (const row of list.querySelectorAll('.row[data-id]')) {
    const old = before.get(rowKey(row));
    if (!old) {
      // A started one's arrives as its copy lands; any other arrives once its place is clear (below).
      if (!row.classList.contains('landing')) arriving.push(row);
      changed = moved = true;
      continue;
    }
    if (old.hidden || row.closest('.prows.closed')) continue;  // in a collapsed group: its own slide handles it
    const main = row.querySelector(':scope > .main');
    let grewOrShrank = false;
    const lines = rowParts(), chatAfter = chatDelays(main, old), unseen = unseenRows.has(row);
    if (lead) for (const sel in chatAfter) chatAfter[sel] += lead;  // after what leaves has gone
    // When a chat line that's gone folds in this row ({ start, ms }, eraseOut): a line coming in under it (the bubble
    // or the card that says what Claude's line said) waits, then grows as that one folds, in the same time, so the row
    // changes height once, never growing and then shrinking.
    let folds = null;
    lines.forEach((sel, i) => {
      const el = main.querySelector(':scope > ' + sel), was = old.parts[sel], line = core.lines[sel];
      const chat = sel in chatAfter && !unseen;
      if (el && !was) {  // a new line: grow it in
        // One carried here is hidden till it lands (carryAcross), so only its room grows: from nothing to its height
        // unrounded, its padding and border left out all the way (a border under 1px is drawn as 1px, and would
        // step), so the rows below land exactly where they end up.
        const mine = carried.has(el.dataset.carry);
        const h = mine ? el.getBoundingClientRect().height : el.offsetHeight, cs = getComputedStyle(el), box = {};
        for (const k of BOX_KEYS) box[k] = cs[k];
        // Its text writes in as its room opens; but for one carried here, which shows only as it lands.
        if (chat && !mine) writeIn(el, chatAfter[sel] + CHAT_LEAD);
        el.style.overflow = 'hidden';
        const from = mine ? { height: '0px', ...FLAT }
          : { height: '0px', ...FLAT, opacity: '0', transform: 'translateY(-4px)' };
        const to = mine ? { height: h + 'px', ...FLAT, marginTop: box.marginTop }
          : { height: h + 'px', ...box, opacity: '1', transform: 'translateY(0)' };
        if (folds && !chat && !mine) {
          Object.assign(el.style, from);
          late.push({ delta: h + (parseFloat(box.marginTop) || 0), start: folds.start, ms: folds.ms });
          setTimeout(() => tween(el, from, to, () => { el.style.overflow = ''; }, folds.ms), folds.start);
        } else tween(el, from, to, () => { el.style.overflow = ''; }, span, MORPH_EASE, lead);
        line?.grow?.(el);  // how a module's line comes in, beside growing
        grewOrShrank = changed = moved = true;
      } else if (!el && was) {  // a line that's gone: a copy folds away where it was (.folding)
        const ghost = was.el.cloneNode(true);
        ghost.classList.add('folding');
        const next = lines.slice(i + 1).map((s) => main.querySelector(':scope > ' + s)).find(Boolean);
        main.insertBefore(ghost, next || null);
        ghost.style.overflow = 'hidden';
        ghost.style.pointerEvents = 'none';
        // One carried to another row goes there as its own copy (carryAcross): only its room folds here, from its
        // height unrounded, its padding and border dropped at once as nobody sees them (a border under 1px is drawn as
        // 1px, and would hold the rows below up a step till it went).
        const mine = carried.has(was.el.dataset.carry);
        if (mine) ghost.style.visibility = 'hidden';
        // A chat line's text erases first; one that was already going (a rebuild came as it erased) folds on from
        // where it is, so its text doesn't come back to erase again.
        // One carried away goes as its own copy, so here only its room folds, with no text to erase (a reply too).
        if (mine) {
          tween(ghost, { height: was.exact + 'px', opacity: '1', paddingTop: '0px', paddingBottom: '0px',
                         borderTopWidth: '0px', borderBottomWidth: '0px' },
                { height: '0px', ...FLAT, opacity: '0' }, () => ghost.remove(), span, MORPH_EASE, lead);
        } else if (chat && !was.el.classList.contains('folding')) folds = eraseOut(ghost, chatAfter[sel], late);
        else tween(ghost, { height: was.height + 'px', opacity: '1' },
                            { height: '0px', ...FLAT, opacity: '0' }, () => ghost.remove(), span, MORPH_EASE, lead);
        line?.fold?.(ghost);  // and how it goes
        grewOrShrank = changed = moved = true;
      } else if (el && was && partText(sel) && partText(sel)(el) !== was.text) {  // new text in the same line
        // Your message and Claude's line are rewritten (rewriteLine); a module's line cross-fades. Out of sight, a
        // chat line just has its new words, its own room easing to its new height. Measured before rewriteLine puts it
        // back at its old height to ease from.
        const resized = Math.abs(el.offsetHeight - was.height) > 1;
        if (chat) {
          rewriteLine(el, was, chatAfter[sel], late, lead);
          grewOrShrank = true;
          if (resized) moved = true;
        } else if (sel in chatAfter) {
          if (resized) {
            const h = el.offsetHeight;
            el.style.overflow = 'hidden';
            tween(el, { height: was.height + 'px' }, { height: h + 'px' }, () => { el.style.overflow = ''; }, span,
                  MORPH_EASE, lead);
            grewOrShrank = moved = true;
          }
        } else (line?.swap ? line.swap(el) : el)?.classList.add('swap');
        changed = true;
      } else if (el && was && line?.morph?.(el, was.shape)) {  // a line a module animates by itself
        changed = true;
      }
    });
    // The modules' bits that cross-fade when their text changes (core.swaps).
    core.swaps.forEach((sel, i) => {
      const bit = row.querySelector(sel);
      if (bit && swapText(bit) !== old.swaps[i]) { bit.classList.add('swap'); changed = true; }
    });
    // A row whose height changed for another reason (a reply that now wraps to two lines) resizes.
    const height = row.offsetHeight, from = {}, to = {};
    if (!grewOrShrank && Math.abs(height - old.height) > 1) {
      from.height = old.height + 'px';
      to.height = height + 'px';
      row.style.height = from.height;  // its starting size, before the moves below are measured
    }
    rows.push({ row, old, from, to });
  }
  // A row or header that left view fades out where it was, over the list, while the rest close the gap; or, going as
  // something carried changes row, by when the rest start to move (`lead`).
  const gone = new Map();
  for (const [key, old] of leaving) { gone.set(key, fadeAway(list, old, lead || MORPH_MS)); changed = moved = true; }
  // What's carried to another row: out of the way of what it passes in the row it left, if that's gone, then on its
  // way.
  for (const c of carries) {
    const ghost = gone.get(c.from.row);
    if (ghost) carryClears(list, ghost, c);
    carryAcross(list, c);
    changed = moved = true;
  }
  const heads = new Map([...list.querySelectorAll('.project[data-key]')]
    .map((h) => [h.dataset.key, h]));
  for (const [key, old] of before.heads)
    if (!heads.has(key)) { fadeAway(list, old, HEADER_MS); changed = moved = true; }
  for (const [key, head] of heads) {
    const old = before.heads.get(key);
    if (!old) { head.classList.add('arrive'); changed = moved = true; continue; }
    rows.push({ row: head, old, from: {}, to: {}, ms: HEADER_MS });  // a header that moved slides, quickly
  }
  // A group's foot's lines: one that's gone fades where it was, a new one eases in, one that moved slides, as a row.
  const feet = new Map([...list.querySelectorAll('[data-foot]')].filter((foot) => !foot.closest('.prows.closed'))
    .map((foot) => [foot.dataset.foot, foot]));
  for (const [key, old] of before.feet || []) {
    if (!feet.has(key)) { fadeAway(list, old, lead || MORPH_MS); changed = moved = true; }
  }
  for (const [key, foot] of feet) {
    const old = before.feet?.get(key);
    if (!old) { foot.classList.add('arrive'); changed = moved = true; continue; }
    rows.push({ row: foot, old, from: {}, to: {} });
  }
  // Rows and headers that moved (to another group, or past one another) slide from where they were; a row
  // passing others glides over them (keptInOrder). Measured with every line and row at its starting size,
  // so only real moves count.
  const moves = rows.map((r) => ({ ...r, dy: r.old.top - place(list, r.row).top }));
  const kept = keptInOrder(moves.filter((m) => m.row.matches('.row')));
  for (const { row, from, to, ms, dy } of moves) {
    if (Math.abs(dy) > 2) { from.transform = `translateY(${dy}px)`; to.transform = 'translateY(0)'; }
    if (!Object.keys(to).length) continue;
    if (to.transform && row.matches('.row') && !kept.has(row)) row.classList.add('glide');
    if (to.height) row.style.overflow = 'hidden';
    // One tween per row, so a resize and a move don't cancel each other.
    // As something carried changes row, a header moves on the rows' clock, not its own quicker one, so it never passes
    // over the words of the rows and lines it moves with.
    tween(row, from, to, () => { row.style.overflow = ''; row.classList.remove('glide'); },
          carrying ? span : ms || span, MORPH_EASE, lead);
    changed = moved = true;
  }
  // As something carried changes row (a module's row that stands for several sessions showing them), a row coming in
  // fades in once the rows, headers and foot lines moving on past its place have moved off it (arrivalWait, by the
  // list's ease: the room they make has been made), ending with the rest; measured as the rebuild starts, before it
  // lifts in. Any other rebuild's rows come in as they always have.
  const moving = moves.filter((m) => endAt.has(m.row))
    .map((m) => ({ old: m.old.top, end: endAt.get(m.row).top, ms: carrying ? span : m.ms }));  // headers too, then
  for (const row of arriving) {
    const wait = carrying && endAt.has(row)
      ? arrivalWait({ start: place(list, row), end: endAt.get(row) }, moving, lead, span) : 0;
    if (wait > 0) {
      Object.assign(row.style, { animationDelay: `${wait}ms`, animationDuration: `${Math.max(200, MORPH_MS - wait)}ms`,
                                 animationFillMode: 'backwards' });
    }
    row.classList.add('arrive');
  }
  // As something carried changes row, the list keeps the room it was scrolled into, shrinking it as the gap closes
  // (carryRoom): a row kept still under the pointer (core.keepStill) below the gap stays put, and one above it moves
  // down only as far as the list can no longer scroll back, easing as the gap closes.
  if (carrying) {
    carryRoom(list, scrollWas, lead, span);
    // A group's body cuts off what's outside it (it slides open and shut that way), and as rows leave, the rows below
    // wait at their old places, past its new foot, till what leaves has gone (`lead`): so until the motion is done it
    // cuts nothing off, and they stay drawn all the way.
    for (const body of list.querySelectorAll('.prows:not(.closed)')) {
      body.style.overflow = 'visible';
      setTimeout(() => { body.style.overflow = ''; }, MORPH_MS + 40);
    }
  }
  // The list's own box eases between its heights with the rows, so what's below it (the now-playing strip) and the
  // panel's bottom edge move with them, rather than jumping to where they end up while the rows are still on their way.
  if (late.length) {
    resizes.set(list, list.animate(listFrames(wasHeight, height, late, 30, lead),
                                   { duration: MORPH_MS, easing: 'linear' }));
    changed = moved = true;
  } else if (Math.abs(height - wasHeight) > 1) {
    resizes.set(list, list.animate([{ height: `${wasHeight}px` }, { height: `${height}px` }],
                                   { duration: span, delay: lead, easing: MORPH_EASE, fill: 'backwards' }));
    changed = moved = true;
  }
  if (changed) {  // the panel follows the list's height while it animates; rebuilds wait till it's done
    const started = performance.now();
    state.settleUntil = started + MORPH_MS + 40;
    // Frame by frame only while something changes size or place: when only words change, the panel's height and the
    // copy of the row you're on stay as they are, and following them would draw the page again every frame for
    // nothing.
    if (moved) {
      (function follow() {
        reportHeight();
        if (performance.now() - started < MORPH_MS + 60) requestAnimationFrame(follow);
      })();
    } else reportHeight();
  }
}

// Keeps the panel's window the height of its page, frame by frame, for `ms`: for motion outside the list (a strip's
// under it), which changes the page's height as it goes.
function followHeight(ms) {
  const until = performance.now() + ms;
  (function follow() {
    reportHeight();
    if (performance.now() < until) requestAnimationFrame(follow);
  })();
}

// Opens or closes a group in place: the chevron turns and the body slides between zero and its full
// height, with the panel following frame by frame. The list isn't rebuilt meanwhile (what draws it again waits
// for `sliding`: renderWhenSettled), or the slide would be cut short; once it's done, `done` runs (the list's own
// drawing again, which settles the final state), or at once when there's no group to slide.
const SLIDE_MS = 200;
function slideGroup(header, collapse, done) {
  const body = header?.nextElementSibling;
  if (!body?.classList.contains('prows')) return done();
  resizes.get(document.getElementById('list'))?.cancel();  // the list's height follows the slide instead
  header.classList.toggle('collapsed', collapse);
  const full = body.scrollHeight;
  body.classList.remove('closed');
  body.style.transition = 'none';
  body.style.height = (collapse ? full : 0) + 'px';
  body.style.opacity = collapse ? 1 : 0;
  body.offsetHeight;  // apply the starting size before animating from it
  body.style.transition = '';
  body.style.height = (collapse ? 0 : full) + 'px';
  body.style.opacity = collapse ? 0 : 1;
  state.sliding++;
  const started = performance.now();
  (function follow() {
    reportHeight();
    if (performance.now() - started < SLIDE_MS + 40) requestAnimationFrame(follow);
  })();
  setTimeout(() => { state.sliding--; done(); }, SLIDE_MS + 20);
}

// ---- A scroll's last bit: pulled on, then the click ----

// How long a pull over its whole reach takes (ms), about a tenth of a second; a shorter one takes less, by the square
// root of its share of the reach, so it's still seen to snap rather than slide.
const PULL_MS = 110;
// The click it ends on: a spring of one swing in CLICK_RESPONSE ms, CLICK_DAMPING of each swing taken out, carrying past
// its place by CLICK_GIVE points at most. It's at rest once it's within CLICK_REST of its place, moving less than a
// point a frame.
const CLICK_RESPONSE = 220, CLICK_DAMPING = 0.88, CLICK_GIVE = 1, CLICK_REST = 0.25;

// The click as a function of time: from its place, moving `speed` points a millisecond on past it, where it is `t` ms
// on (points past its place), and when it's at rest (`ms`). How far past it carries is held to CLICK_GIVE.
function clickSpring(speed) {
  const w0 = (2 * Math.PI) / CLICK_RESPONSE, z = CLICK_DAMPING, wd = w0 * Math.sqrt(1 - z * z), b = speed / wd;
  const raw = (t) => Math.exp(-z * w0 * t) * b * Math.sin(wd * t);
  let peak = 0, ms = 0;
  for (let t = 4; t <= 1000; t += 4) {
    const x = raw(t);
    peak = Math.max(peak, x);
    ms = t;
    if (Math.abs(x) < CLICK_REST && Math.abs(raw(t + 16) - x) < 1) break;
  }
  const k = peak > CLICK_GIVE ? CLICK_GIVE / peak : 1;
  return { at: (t) => (t >= ms ? 0 : raw(t) > 0 ? raw(t) * k : raw(t)), ms };
}

// Scrolls `el` the last bit to where `target()` says it ends up (its scrollTop, measured again each frame, so it gets
// there whatever moves meanwhile): from rest, speeding up all the way (as p squared, so it arrives at twice its
// average speed), in PULL_MS over the most it's pulled (`reach`, points) and less over less, then the click. `frame`
// runs after each step; `done` once it's there. Under reduced motion it's there at once. Returns what stops it, for a
// scroll of yours to take over.
function pullScroll(el, target, reach, frame, done) {
  if (calm.matches) {
    el.scrollTop = target();
    frame?.();
    done?.();
    return () => {};
  }
  const from = el.scrollTop, d = Math.abs(target() - from), took = Math.max(50, PULL_MS * Math.sqrt(d / reach));
  const dir = Math.sign(target() - from), spring = clickSpring((2 * d) / took), start = performance.now();
  let id = 0;
  const step = (now) => {
    const t = now - start, to = target();
    if (t < took) el.scrollTop = from + (to - from) * (t / took) ** 2;
    else el.scrollTop = to + dir * spring.at(t - took);
    frame?.();
    if (t < took + spring.ms) id = requestAnimationFrame(step);
    else done?.();
  };
  id = requestAnimationFrame(step);
  return () => cancelAnimationFrame(id);
}
