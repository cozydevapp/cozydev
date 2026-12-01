# The site

This folder holds the cozydev.io site: the page's source (`src/`), the clip recipe and the studio moments it is made
from (`clips.json`, `moments/`), and the scripts in `tools/` that make, check, show and lay it out. Everything the
scripts write goes under `build/site/`, which git ignores. Standard library only, run with `python3 -I`.

The five commands, in the order they are run, from the repository's root:

1. `python3 -I site/tools/clips.py` renders the clips and stills into `build/site/media/`.
2. `python3 -I site/tools/build.py [--media-base <url>]` makes `build/site/out/` (the site), `build/site/placeholder/`
   (the blank page that can hold the address first) and `build/site/measure/` (pages for measuring in headless Chrome).
3. `python3 -I site/tools/check.py built build/site/out` (or `blank build/site/placeholder`) says what is wrong with
   a tree before it goes anywhere. Its four `weight: first screen` lines are what a computer and a phone fetch first,
   without the opening (the first highlight and its still) and with it (the welcome clip, the man's film and the
   terminal's font, no still); the goals are about 2 MB and 1 MB, said, not gated.
4. `python3 -I site/tools/serve.py` serves `build/site/out` on this Mac and the local network, ranged requests
   included, so a phone can look at it.
5. `python3 -I site/tools/publish.py placeholder|site` lays a tree into the site's repository.

ffmpeg is needed to make clips (step 1) and is not needed to build the app. Tests: `python3 -I site/tools/test_<name>.py`.

Nothing goes out without the word. `publish.py` needs `COZYDEV_SITE_REPO`, the absolute path of a clean clone of the
site's repository, refuses unless the tree passes its check (and, for the site, its download answers), commits with
this checkout's own git identity, and pushes only after `publish` has been typed at a terminal. It reads the word
from the terminal and from nowhere else, so a session that has no terminal cannot publish.

The third sheet's two pictures (`src/img/studio-map.png`, `studio-sheet.png`) are the studio's own and are made by hand
once, both from Mountain Hut's roof round, from the repository's root: `scripts/theme look Themes/mountain-hut --moment
roof-round --time 37 --map --out <folder>` (its `map.png`, cropped to the cabin and the slope with `sips -c 575 920
--cropOffset 500 1000`) and `scripts/theme clip Themes/mountain-hut --moment roof-round --from 25 --to 48 --every 48
--region 640,270,320,330 --sheets 1 --out <folder>` (its `sheet-1.png`, as it is).

The opening's film of the man (`src/img/opening-man.mp4`) is made in the private notes' `promo/opening/` (`film.py`) and
laid here finished; `src/js/opening-data.js` is written with it by `film.py pack` and never by hand.
