# Perspective: where a thing stands decides how it is drawn

Read this before drawing, or writing a brief for, anything that touches the ground or the water: a path, a jetty, a
bridge, a boat, a rock, a shadow, anything that joins two things already in the scene.

It exists because a jetty from Lighthouse's rock to its islet was drawn twice as a level deck seen from the side, and both
rounds passed `check` with 0 FAIL. The owner: "perspektivet är fortfarande fel … borde bryggan gå nästan nedåt för att
nå holmen på ett naturligt sätt i bilden" (2026-11-11). The islet lies lower in the picture than the rock, so it is
nearer, so what joins them runs toward the viewer. Nobody had measured that; everyone had looked at how the tower is
drawn and copied it.

The sources and the measurements behind every rule here are in the perspective research of 2026-11-11, summed up in
Swedish in its write-up of the same day.

## The projection of a scene like Lighthouse

Say this to yourself before anything else, and put it in every brief:

1. **The horizon is the eye's height.** Everything below it is seen from above, however slightly; everything on the
   ground or the water lies on a plane that runs from the horizon toward the viewer.
2. **Rows below the horizon are depth.** Lower in the picture is nearer. A thing's place in depth is the row where
   it touches the ground or the water, not the row of its top.
3. **What stands is drawn flat, facing us.** The tower, the rock, the islet, the man: each is a side elevation, a
   cut-out standing on the plane. That is legitimate (a face parallel to the picture keeps its shape) and it is why
   the scene looks like a side view. It is a statement about the cut-outs, not about the plane they stand on.
4. **What lies is drawn as a top.** A thing lying on the plane (a deck, a path, a raft, a shadow, the water itself)
   shows its upper side. It has no profile to show unless it lies exactly across the view.
5. **Nothing is scaled.** The man is one size at every depth, and so are the sea's sprites. So depth here is a
   parallel projection, as in a belt-scroll game: widths stay constant with depth, depth lines are parallel and run
   down the screen, and the band of depth is shallow. True perspective (wider when nearer, edges meeting at a
   vanishing point) contradicts the unscaled man; use it only for texture that nobody stands on, as the sea's
   ripples do.
6. **The nearer is drawn over the farther,** and one light serves everything (lighthouse: from the left, a key a pixel down
   and to the right).

## Measure before you draw

Do this in numbers, from the baked scene or a full-frame shot, never from a crop and never by eye. The probe used for
Lighthouse is that research's geometry probe, a Python script.

1. **The horizon row.** In lighthouse: 0.62 of the height from the top (row 372 of 600); it follows the height only.
2. **Every contact point the new thing touches,** as (x, rows below the horizon): where each end rests, and the
   outline of what it rests on (where is rock, where is water, where does the other thing begin).
3. **The line between the contact points:** Δx, Δrows, the angle below level. Print it.
4. **Read the line:**
   - Both ends on the same row: the thing lies across the view. It may be drawn in profile, level.
   - Ends on different rows: the thing recedes. It runs down the picture along that line, and what one sees of it is
     its top. A level profile here is the error, whatever the things around it look like.
5. **Is there room for it?** Measure the gap it crosses in both axes. If the two things overlap sideways and are
   apart only in depth, the new thing lies mostly over the farther one's face, and the honest finding may be that the
   layout has to change (a thing moved) before anything can be drawn. Say that before drawing, with the numbers.

If step 3 has not been printed, the drawing has not started.

**A contact point is where a thing meets the plane, not where the man walks on it.** A cut-out's contact row is its
lower edge (Lighthouse's rock: 11 rows below the horizon), though he walks along a line higher up its face (0 rows). A
thing lying on the plane starts and ends at contact rows. Laid from his walk line down over the rock's face, a deck
reads as a mat hung on the rock (the first use of this guide drew exactly that); from the rock's lower edge it reads
as a jetty.

**Name the depth axis.** In a parallel projection the depth lines may run plumb or slanted, and it is one choice
for the whole scene. Lighthouse's was drawn plumb for the jetty, which the owner took ("Ser bättre ut", 2026-11-11).

## Drawing what recedes

- **Its top is the picture:** boards as level rows across it, one width from end to end (rule 5), wide enough for
  both his boots and narrower than he is. The far rows may sit a little closer together, as the sea's rows do.
- **Its near end** may show a row or two of end face in shade. It has no side face, and no rail tall enough to cross
  him.
- **It agrees with what it lands on.** If the thing it reaches is a cut-out with no visible top, either that thing
  gets a few rows of top where they meet, or the last boards lie over its edge. Two rules side by side read as two
  pictures.
- **The nearer thing lies over its end.** Where a jetty lands on an islet nearer than its start, the islet's rim is
  drawn over the last boards, and nothing that belongs to the islet (Lighthouse's mushrooms) stands on a board. The owner:
  "holmen ligger lite ovanpå bryggan just där".
- **Supports stand in water,** only where the water actually shows between the two things.
- **It needs open water under it.** If the two things are apart by only a row or three, move one of them before
  drawing; a deck with no water to cross reads as a pallet.
- **Mind the sea's own sprites.** A surface in `land` lies under the whitecaps and breakers, which are then drawn
  across it in a storm. Find where it has to live before the drawing is called done.
- **Layers:** the walked surface behind him (`land`); in front of him only what is below the row his boots are on.
- **Inks** from palettes that follow the sky, as its neighbours do, lit from the scene's side; never a fixed wood
  that glows at night.
- **Far is pale, near is clear,** except where the sea is faded for the text's sake (in Lighthouse the water is gone from
  about 32 rows below the horizon; a waterline there reads weakly).

## The man on it

- A walk edge is a straight line between two places, one pixel a step on either axis; the format has no slope limit
  and no `check` rule looks at one. He does not lean, turn or scale.
- On a surface drawn as a top, every row is ground, so a steep line down it is a walk into depth and both boots are
  on it at every step. On a surface drawn in profile, a steep line is a fall.
- Whether a given angle still reads as walking is judged in motion, at 24 fps, at 2 px a point. Lighthouse's jetty is
  walked plumb, nine rows in 0.75 s, which the owner saw and took ("ja men det ser bra ut tycker jag", 2026-11-11);
  treat each new line as a question for him.

## Writing the brief

A brief for a drawing that touches the ground carries, in numbers: the horizon row, the contact points, the line
between them and its angle, which axis is depth, and the sentence "rows below the horizon are depth, so a thing
between depths runs down the picture and shows its top". It names where the far end stands and what is under the
line (rock, water). It does not say "like the gallery" or "a top two or three points deep" of a thing that recedes:
those describe a profile, and a profile is what comes back.

When someone says the perspective is wrong, the first question is where the thing stands against its neighbours, in
rows. How each object is projected is the second.

## Before it is shown to the person whose theme it is

1. The table of contact points and the line is in the report, with the shot it was measured from.
2. A full-frame shot is looked at, not only the crop: does the new thing run the way the layout says?
3. Every edge of every receding thing is parallel to every other depth line in the scene; widths are equal at both
   ends.
4. The man is stepped to each place he can stand on it: boots on the surface, nothing of it across his legs.
5. One light, one key; inks follow the sky by day, dusk, night and storm.
6. It is looked at small, mirrored, and in motion with him walking it.
7. What could not be seen or measured is said.

`cozydev-theme check` sees none of this: it judges motion, the alarm's light and readability, not where one thing
stands against another.

## Lighthouse's numbers, 2026-11-11

`dx` is points right of the tower's middle, rows are below the horizon (row 372 of 600). Measured on the baked Lighthouse
with its jetty, on the branch `step-3-follow-up`, from `lighthouse.scene.json` and full-frame shots at 960 × 600; measure
again before relying on them.

| Thing | dx | rows below |
|---|---|---|
| His walk line on the rock | −51.5 … 40.5 | 0 |
| The rock's lower edge | to about 60 | 11 |
| The jetty's boards | 46 … 61 (15 wide, plumb) | 9 … 18 showing, on to 20 under the islet's rim |
| The jetty's piles, a pair | 44 … 46 and 61 … 63 | 12 … 17 |
| The mooring post (a detail) | 43 … 45 | 4 … 10 |
| `plankTop`, the middle of his feet | 53.5 | 10 |
| `plankFoot`, the middle of his feet | 53.5 | 19 |
| The islet's rim over the jetty | 44 … 66, level | 19 |
| The islet's top, right of that | 67 … 110 | 20 … 23 |
| The islet's waterline | 39.5 … 112 | 36 |
| `gardenLeft`, `gardenRight` | 68, 108 | 20, 23 |
| The garden's mushrooms, 1 to 24 commits over 18 days | 65 … 111 | 12 … 23 |
| The sea's band ends | | 48 |

The line he walks down the jetty, `plankTop` to `plankFoot`: 0 across, 9 rows down, 90° below level, 0.75 s. To it
he comes down the rock's face from his grill, 38 across and 10 down, 14.7° below level, 3.17 s. Under the boards lie
two rows of rock (9 and 10), then eight rows of open water (11 to 18), then the islet. The first mushroom's box, by
day's layout: at 1 commit from dx 72 at the nearest, at 3 from 67, at 24 from 65; the jetty's right edge with its key
is at 62, so 3 points are clear at the least. Of the storm's sprites only the breakers at the rock's right end reach
the jetty's plate, and only its mooring post (rows 4 to 9); the whitecaps' second row ends left of it.

Before the jetty (Lighthouse at 0b45171) the islet stood 5 rows higher, its top at 14 … 19 and its waterline at 31, with one
to three rows of water between the rock's edge and its top: the two overlapped sideways and were apart only in depth,
and a straight line from his walk line to the islet's left end was 80 to 88° below level. That is why the islet was
moved before anything was drawn.

## Not established

- How deep a band the unscaled man tolerates before the scene stops reading as one space. No source gives a number;
  it is judged in a rendered picture.
- Whether the person whose theme it is prefers one width or a slight taper on a receding surface.
- Why a model that draws by code makes this error. What is documented concerns image generators; the working guess
  is that an elevation is the default for every object and nothing forces a contact point first, which is what the
  measuring step above is for.
