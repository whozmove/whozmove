# Morph

The list's motion. The list is drawn again from scratch whenever what it shows changes; morph makes that look
continuous, animating from what was there to what is now, and groups slide open and shut.

## What it shows

- A new line growing in from nothing, fading and lifting into place, and one that's gone folding away: a row's
  details (`.details`, parts/details) among them, after its bottom line.
- Your message and Claude's line written: new text writing in from the left, old text erasing from the right; and any
  other line of text, a module's own, taking new words the same way.
- Other changed text cross-fading, a row whose height changed resizing smoothly, and rows sliding past each other to
  their new places, a row moving glides over the others, frosting what's beneath it.
- One thing moving from one row to another (`data-carry`: the ask on a module's row that stands for several sessions,
  going to its own session's row as they show, and back): the rows make room, it goes, then the words it passed write
  in.
- With reduced motion, the same story told as a cross-fade, or just its end.

## What it owns

- `page/morph.js`: the rebuild's motion (`morph`, with `MORPH_MS` and its curve, `morphOvershoot` and `overshootAhead`):
  every row and line measured before (`snapshot`, `place`, `rowParts`, with how a module's part of a line moves from
  `core.lines`), a row that takes the place of others (`data-was`, `rowTakesPlace`: a module's row that stands for
  several sessions, and the one session's row it stood for) moving from where the first of them was, an element carried
  from one row to another (`data-carry`, `carriedKeys`, `carryCrosses`: the ask on such a row) going as a copy that's
  only a picture (`pictureOf`) once the rows have made room, landing where the layout ends up, the lines in its way
  clearing first and writing in after, a press on it answering nothing, as it rides in an empty box that takes the
  pointer (`carryAcross`, `carriesIn`, `carryClears`, `carryCopy`, `carryMarks`, `listOrder`); not carried, but folding
  and growing, with another row between (`rowsBetween`, `carryWay`), while it holds the keyboard, out of sight, or under
  reduced motion; and carried or not, counting as only just shown where it lands (`carryLandsAtOnce`, `carriedAtOnce`,
  `core.carried`); a row coming in fading in only once the rows, headers and foot lines moving on past its place have
  moved off it (`arrivalWait`, `clearsBy`, `morphTimeAt`), and, as something carried changes row while rows leave, what
  leaves going first (`LEAVE_MS`) before the rest moves, so no words are drawn over others; the room a list scrolled
  near its end was scrolled into held, shrinking away as the gap closes (`carryRoom`), so a row kept under the pointer
  below the gap stays where it was, and one above it moves down only by what the list can no longer scroll back, easing
  (partway, as far as the list can scroll back; a list too short to scroll can't keep it); a group's foot's lines
  (`data-foot`) growing in, fading and sliding as rows do, the HTML swapped, and the difference animated (`tween`,
  `rollLine`, `rewriteLine`, `settleLine`, `writeIn`, `eraseOut`, `fadeAway`), the old words erasing and the new writing
  in on one way for every line (`eraseThenWrite`, where it has got to at each moment: `rewriteAt`), a row's chat line's
  or any other's (`rewriteText`); the panel's height following it (`followHeight`, `atMorphEnd`, `atListEnd`,
  `keepInStep`); a group sliding open or shut (`slideGroup`); and a scroll's last bit, pulled on and ending on a click
  (`pullScroll`, `clickSpring`). A row out of the list's sight, where it was and where it goes, takes its chat lines'
  new words at once, their room still easing (`outOfSight`), and the panel's height is followed frame by frame only
  while something changes size or place.
- `page/motion.css`: the rows' animations, the rebuild's, and reduced motion.
- `part.json`: its files for tools/page.sh, who it talks to, and what it provides.

## Who it talks to

It talks to the core, the bridge and the list (`talksTo` in part.json), and provides `morph` and the motion helpers the
others use, as part.json lists, with the panel's curve (`MORPH_EASE`) and whether motion is reduced (`calm`), which the
folded panel, peek, the header, the pane, the list, the held row and its hand-off, and modules' strips go by (the held
row's lines also fold and write on `tween`, `rewriteLine`, `settleLine`, `partText`, `keepInStep` and
`pictureOf`, which makes its copy only a picture of the row, as morph's own carried copy is):

- **The list** draws the list again and has morph animate it (`morph`, parts/list), and the strips under it move on its
  helpers (strips.js); a group slides open or shut on morph's `slideGroup`, which runs what the list gives it once the
  slide is done (the list drawing itself again), and has the panel's height reported as it changes (`reportHeight`).
- **The bridge's hooks** say how a module's part of a line moves, what a module swaps after a rebuild, and what runs
  once the list is drawn (`core.lines`, `core.swaps`, `core.drawn`, parts/bridge), and morph tells the module that
  marked something carried when it has landed (`core.carried`), for it to count what's there as only just shown.
- **The pane** fades what the reader showed before on morph's `tween` (parts/pane).
- **A module's own view** has a line of its own take new words as a chat line does (`rewriteText`).
- **The held row** has the list go the last bit onto the edge as your scroll ends (`pullScroll`, parts/held).

## Rules

How each part of the panel moves is in [Motion](../../docs/how-it-works/motion.md): read it before changing any motion.

- **Quiet and continuous:** a row never vanishes and reappears; no lifted cards, shadows or dimming of other rows.
- **It lands exactly where the layout ends up,** measured rather than guessed.
- **Reduced motion tells the same story** as a cross-fade, or just the end of it.
