// The opening's numbers: the private notes' promo/opening/timeline.json, and the man's film
// (img/opening-man.mp4: colour in the left half, his mask in the right, each w x h film pixels,
// px of them to one of his pixels, `frames` frames from the second `from`). `feet` is the point his
// feet stand on in a half, in film pixels from its lower left, x right and y up. Written by film.py
// pack with the film; never edited by hand.
window.OPENING_DATA = {
 "fps": 24,
 "beats": {
  "up": 0.0,
  "top": 0.291667,
  "down": 0.708333,
  "face": 5.0,
  "lift": 5.1,
  "held": 5.5,
  "go": 5.65,
  "out": 10.35
 },
 "up": [
  [
   0.0,
   -27.0
  ],
  [
   0.041667,
   -17.7692
  ],
  [
   0.083333,
   -9.6154
  ],
  [
   0.125,
   -2.5385
  ],
  [
   0.166667,
   3.4615
  ],
  [
   0.208333,
   8.3846
  ],
  [
   0.25,
   12.2308
  ],
  [
   0.291667,
   15.0
  ],
  [
   0.5,
   15.0
  ],
  [
   0.541667,
   14
  ],
  [
   0.583333,
   12
  ],
  [
   0.625,
   9
  ],
  [
   0.666667,
   5
  ],
  [
   0.708333,
   0
  ]
 ],
 "reach": [
  -12.1,
  6.8
 ],
 "hand": [
  4.3,
  6.8
 ],
 "way_from_rest": true,
 "way": [
  [
   5.5,
   0
  ],
  [
   5.65,
   0.0036
  ],
  [
   6.95,
   0.183
  ],
  [
   8.75,
   0.625
  ],
  [
   10.35,
   1.079
  ],
  [
   11.55,
   1.853
  ]
 ],
 "turn": {
  "radius": 5.9,
  "tilt": 9
 },
 "clip": {
  "start": 4.6,
  "text_after_door": 0.5
 },
 "film": {
  "src": "img/opening-man.mp4",
  "w": 1024,
  "h": 1024,
  "px": 17,
  "feet": [
   319,
   510
  ],
  "frames": 259,
  "from": 0.0
 }
};
