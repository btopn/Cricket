"""Compare full-process replay runs. Memory uses decimal MB."""
from pathlib import Path
from statistics import median
import math
import json
import base64
import re


def tokens(text):
    return re.findall("[a-z0-9]+", text.lower().replace("’", "").replace("'", ""))


def edits(a, b):
    costs = list(range(len(b) + 1))
    for word in a:
        row = [costs[0] + 1]
        for j, other in enumerate(b):
            row.append(min(costs[j + 1] + 1, row[j] + 1, costs[j] + (word != other)))
        costs = row
    return costs[-1]


refs = json.loads(Path(".build/bench/refs.json").read_text())

ids = Path(".build/fixture/ids").read_text().splitlines()
def read(variant):
    lines = Path(f".build/stress-{variant}/results.tsv").read_text().splitlines()
    rows = [line.split("\t") for line in lines]
    assert rows[-1][0] == "end", "Incomplete run"
    clips = [row for row in rows[:next(i for i,r in enumerate(rows) if r[0]=="long")] if row[0] in ids]
    assert [r[0] for r in clips] == ids * (len(clips)//len(ids)) and len(clips) >= len(ids)
    times = sorted(float(r[1]) for r in clips[1:])
    print(variant, len(clips), "clips")
    print("Cold / warm median / p95 ms", *(round(t,2) for t in (
        float(clips[0][1]), median(times), times[math.ceil(len(times)*0.95)-1])))
    words = errors = 0
    for clip in clips[:len(ids)]:
        target = tokens(refs[clip[0]]["text"])
        predicted = tokens(base64.b64decode(clip[-1]).decode())
        words += len(target)
        errors += edits(target, predicted)
    print(f"First pass WER {errors}/{words} ({100*errors/words:.2f}%)")
    print("Stage    ms    footprint / peak    RSS / peak (MB)")
    for r in rows:
        if r[0] not in ids:
            print(f"{r[0]:10} {float(r[1]):7.1f}", *(f"{int(x)/1e6:7.2f}" for x in r[2:6]))
    return [(r[0], r[-1]) for r in rows]

stock = read("stock")
final = read("final")
assert len(stock) == len(final)
diff = [i for i,(s,f) in enumerate(zip(stock,final)) if s != f]
assert not diff, f"Different results at rows {diff}"
print("All logged stages and transcript strings match.")
