"""Prepare lossless replay WAVs and a second, verified language pack."""
import array
import gzip
import hashlib
import json
from pathlib import Path
import subprocess
import wave

dest = Path(".build/fixture")
dest.mkdir(exist_ok=True)
ids = Path(".build/bench/ids").read_text().splitlines()


def save(name, data):
    with wave.open(str(dest / (name + ".wav")), "wb") as f:
        f.setparams((1, 2, 16000, 0, "NONE", "none"))
        f.writeframes(data)


whole = bytearray()
for name in ids:
    pcm = array.array("f", Path(".build/bench/pcm", name).read_bytes())
    buf = array.array("h", (round(v * 32768) for v in pcm)).tobytes()
    save(name, buf)
    whole.extend(buf)
save("long", whole)
save("silence", bytes(32000 * 10))
(dest / "ids").write_text("\n".join(ids))

archive = Path(".build/fr-de.tzf.gz")
if not archive.exists():
    revision = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"
    url = f"https://huggingface.co/TelegramMessenger/TinyASR/resolve/{revision}/models/{archive.name}"
    subprocess.run(["curl", "-fsSL", "--retry", "2", url, "-o", str(archive)], check=True)
packs = json.loads(Path("Catalog.json").read_text())
expected = next(p["digest"] for p in packs if p["id"] == "fr-de.tzf")
data = archive.read_bytes()
if hashlib.sha256(data).hexdigest() != expected:
    raise ValueError("French/German pack checksum mismatch")
(dest / "fr-de.tzf").write_bytes(gzip.decompress(data))
