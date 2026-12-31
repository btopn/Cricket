#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -target arm64-apple-macos14.0 Sources/Recents.swift Sources/HistoryLock.swift Tests/Retention.swift -o .build/retention
python3 - <<'PY'
import signal, subprocess, tempfile
from pathlib import Path
with tempfile.TemporaryDirectory() as tmp:
    for mode in ("quit", "restart", "kill", "restart", "policies", "restore"):
        result = subprocess.run([".build/retention", tmp, mode])
        assert result.returncode == (-signal.SIGKILL if mode == "kill" else 0), mode
        if mode == "restart": assert not list(Path(tmp).iterdir())
    for f in Path(tmp).iterdir():
        data = f.read_bytes()
        for marker in (b"erase me", b"session marker", b"relaunch", b"line 989"):
            assert marker not in data
    print("Quit, SIGKILL, restart and local file checks passed")
PY
