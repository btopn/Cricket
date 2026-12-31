"""Apply Cricket's local changes to a copy of the verified TinyASR sources."""
from pathlib import Path
import shutil
import subprocess

src = Path(".build/engine")
out = Path(".build/cricket-engine")
out.mkdir(exist_ok=True)
shutil.copyfile(src / "Cargo.toml", out / "Cargo.toml")
shutil.copytree(src / "src", out / "src", dirs_exist_ok=True)
shutil.copyfile("Runtime/weights.rs", out / "src/weights.rs")
subprocess.run(["patch", "-p1", "-F", "0", "-i", str(Path("Runtime/tinyasr.patch").resolve())],
               cwd=out, check=True)
