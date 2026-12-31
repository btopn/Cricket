"""Fetch only the runtime and selected models, verifying upstream Git blob IDs."""
import concurrent.futures, hashlib, json, pathlib, subprocess
root = pathlib.Path(".build/engine")
rev = "c2e03f26442ab2e4b9e14c3919a85eede2f86d84"
def fetch(entry):
    name = entry["path"]
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    def valid():
        if not path.exists() or path.stat().st_size != entry["size"]: return False
        return hashlib.sha1(f"blob {entry['size']}\0".encode() + path.read_bytes()).hexdigest() == entry['sha']
    if valid(): return
    subprocess.run(["curl","-fsSL","--retry","3",f"https://raw.githubusercontent.com/dkaraush/tinyasr/{rev}/{name}","-o",path],check=True)
    if not valid(): raise ValueError(name)
with concurrent.futures.ThreadPoolExecutor(6) as pool:
    list(pool.map(fetch,json.load(open("runtime.json"))))
