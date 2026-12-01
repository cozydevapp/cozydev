// Lighthouse's sea: the engine's, with solar-clawd's values (fyr's sea.ts:35-95, Sea.metal): halftone ripples on
// rows that crowd toward the horizon, fading out toward the window's middle and down into the sky, the low sun
// or the moon glittering in it, and the lit lantern's light on the water under the lens. The swell rises from
// 4 m/s. It is drawn every tick, so its ripples and glitter flow [the owner, Checkpoint B; ruling R38]. The storm's
// breakers, whitecaps, streaks and spray are Task 24's.

function seaLayer(t) {
  t.layer({name: "sea", kind: "sea", cadence: 1, params: {lights: ["lens"]}});
}
