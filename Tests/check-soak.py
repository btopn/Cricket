"""Check the public speech replay and report memory without retaining any text in the summary."""
from pathlib import Path

root = Path(".build")
ids = (root / "fixture/ids").read_text().splitlines()
rows = [line.split("\t") for line in (root / "stress-soak/results.tsv").read_text().splitlines()]
assert rows[-1][0] == "end", "The replay is incomplete"
cutoff = next(i for i, row in enumerate(rows) if row[0] == "long")
short = [r for r in rows[:cutoff] if r[0] in ids]
reference = {r[0]: r[-1] for r in short[:len(ids)]}
assert len(short) >= 2 * len(ids)
assert [r[0] for r in short] == ids * (len(short) // len(ids))
assert all(r[-1] and r[-1] == reference[r[0]] for r in short)
long = [r for r in rows if r[0] == "long"]
assert len(long) == 2 and long[0][-1] == long[1][-1]
print(f"{len(short)} dictations across {len(ids)} clips. All repeats matched.")
print("Dictations,Footprint MB,Peak MB")
for n in range(len(ids), len(short)+1, len(ids)):
    print(f"{n},{int(short[n-1][2])/1e6:.3f},{int(short[n-1][3])/1e6:.3f}")
print("Full run peak including panels and long recordings (MB)", int(rows[-1][3])/1e6)
