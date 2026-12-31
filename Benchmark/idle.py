"""Summarize physical footprints from idle.c using decimal MB."""
from pathlib import Path
from statistics import median
import csv
import sys

for name in sys.argv[1:]:
    rows = list(csv.DictReader(Path(name).open()))
    if len(rows) != 120:
        raise ValueError(f"Expected 120 samples for {name}")
    print(name)
    for app in ("cricket", "superwhisper"):
        values = [int(row[app + "_bytes"]) / 1e6 for row in rows]
        print(f"{app}: median {median(values):.1f} MB, range {min(values):.1f}–{max(values):.1f} MB")
