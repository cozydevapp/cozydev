# Claude-like output: coloured lines with a diff block, ~60 lines/s, for N seconds.
import sys, time, random
n = float(sys.argv[1]); end = time.time() + n; r = random.Random(1); i = 0
while time.time() < end:
    i += 1
    k = i % 12
    if k < 3: line = f"\x1b[48;2;20;60;30m\x1b[32m+ {i:5d}   const sky = gradient(p, s, k) // added line\x1b[0m"
    elif k < 5: line = f"\x1b[48;2;70;20;25m\x1b[31m- {i:5d}   float dark = night();\x1b[0m"
    elif k == 5: line = f"\x1b[1m\x1b[38;2;215;119;87m●\x1b[0m Update(hooks/pace.ts) · Brewed for {i//24}s"
    else: line = "  " + " ".join(r.choice(["the","sky","keeper","walks","to","lantern","while","Claude","waits","for","you"]) for _ in range(r.randint(6,16)))
    print(line, flush=True); time.sleep(1/60)
time.sleep(30)
