"""Build a local snapshot after Tests/compare.py and Tests/preview.sh."""
from pathlib import Path
from statistics import median
from base64 import b64encode
import math
import json
import subprocess
import sys
import re

root = Path(".build")
names = (root / "fixture/ids").read_text().splitlines()


def metrics(variant):
    rows = [line.split("\t") for line in (root / f"stress-{variant}/results.tsv").read_text().splitlines()]
    assert rows[-1][0] == "end"
    by_name = {r[0]: r for r in rows}
    clips = [r for r in rows[:next(i for i,r in enumerate(rows) if r[0] == "long")] if r[0] in names]
    warm = sorted(float(r[1]) for r in clips[1:])
    return [
        [int(by_name[label][field])/1e6 for label, field in
         [("open",2), ("idle",2), ("idle",3), ("switched",3), ("end",3), ("end",2)]],
        [int(by_name[label][field])/1e6 for label, field in
         [("open",4), ("idle",4), ("idle",5), ("switched",5), ("end",5), ("end",4)]],
        [float(clips[0][1]), median(warm), warm[math.ceil(.95*len(warm))-1],
         *[float(r[1]) for r in rows if r[0] == "long"]]
    ]


def image(name):
    return "data:image/png;base64," + b64encode((root / (name+".png")).read_bytes()).decode()


comparison = subprocess.check_output([sys.executable, "Tests/compare.py"], text=True)
score = re.search(r"First pass WER (.*)", comparison)[1]
count = int(re.search(r"stock (\d+) clips", comparison)[1])
pictures = {name: image(name) for name in ("preview","General","Models","Commands","Rewrite","History","Recents")}
data = [metrics(v) for v in ("stock","final")]
html = """<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width, initial-scale=1">
<title>Cricket · Mac replay</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#101011;color:#f3f3f4;font:15px -apple-system,BlinkMacSystemFont,sans-serif}
main{width:min(1080px,94%);margin:42px auto}header,nav,.line,.legend{display:flex;align-items:center;gap:6px;flex-wrap:wrap}
header{justify-content:space-between;padding:0 0 21px;border-bottom:1px solid #333}
h1{font-size:24px;letter-spacing:-1px;margin:0}h2{margin:0 0 18px;letter-spacing:-.7px;font-size:21px}
p,small{color:#aaaab0;line-height:1.55}article{display:grid;grid-template-columns:1fr 1fr;gap:32px;margin-top:32px}
section{min-width:0}button{color:#c6c6c9;background:#262629;border:0;border-radius:22px;font:inherit;font-size:13px;padding:8px 12px;cursor:pointer}
button[aria-pressed=true]{background:#e3e3e6;color:#101012}button:hover{box-shadow:0 0 0 1px #888}
.line{margin:16px 0 4px;justify-content:space-between;font-variant-numeric:tabular-nums}
.track{background:#202023;position:relative;border-radius:5px;overflow:hidden;margin:4px 0}
.bar{height:7px;border-radius:5px;background:#68686f}.bar.new{background:#dddde0}
.legend{gap:15px;margin-top:16px;font-size:13px}.legend span:first-child,.old{color:#aaaab0}
.legend span:before{content:"";display:inline-block;background:#68686f;width:15px;height:7px;border-radius:6px;margin-right:5px}
.legend span+span:before{background:#dddde0}img{width:100%;border-radius:18px;display:block;box-shadow:0 10px 36px #0005;margin-top:16px}
footer{margin:24px 0;border-top:1px solid #333;padding-top:12px} @media(max-width:820px){article{grid-template-columns:1fr}}
</style>
<main><header><h1>Cricket &nbsp; / &nbsp; Mac replay</h1><small>Apple M4 Pro &nbsp; · &nbsp; 24 GB &nbsp; · &nbsp; macOS 27.2.1</small></header>
<article><section><h2>Dictation under load</h2><nav id="tabs"></nav>
<div class="legend"><span>Stock TinyASR</span><span>Optimized Cricket</span></div>
<div id="chart"></div><p id="caption"></p></section>
<section><h2>Inside Cricket</h2><nav id="gallery"></nav><img id="screen" alt="Cricket screen"></section></article>
<footer><p>TOTAL English replays from 40 speakers. Two 8 min 8 s recordings, silence, six model switches and every panel. The 80 unique clips produced the same word error rate in each build (SCORE). All replayed English transcripts matched.</p>
<small>Release-optimized AppKit test process with prerecorded WAV input and simulated level updates. No live audio capture, paste, downloads or external rewrite in the memory run. Results apply to this Mac and workload. Screens show sample data.</small></footer></main>
<script>
const data=DATA, pictures=PICTURES;
function select(id,items,action) {
 const nav=document.getElementById(id);
 items.forEach((name,i)=>{const b=document.createElement('button');b.innerText=name;b.onclick=()=>{for(const item of nav.children)item.setAttribute('aria-pressed',item===b); action(i)};nav.append(b)});
 nav.firstChild.click()
}
select("tabs",["Physical footprint","Resident memory","Latency"],i=>{
 const labels=i===2?["Cold first clip","Warm median","Warm p95","Long · menu bar","Long · after panels"]:["Window open","Warm idle","Peak through clip 80","Peak through model switches","Full run peak","Idle after panels"];
 const unit=i===2?" ms":" MB", max=Math.max(...data.flatMap(d=>d[i]));
 document.getElementById("chart").innerHTML=labels.map((label,j)=>{
  const [a,b]=data.map(d=>d[i][j]), scale=i===2?Math.max(a,b):max;
  return '<div class="line"><span>'+label+'</span><span><span class="old">'+a.toFixed(1)+'</span> → '+b.toFixed(1)+unit+'</span></div>'+[a,b].map((v,k)=>'<div class="track"><div class="bar '+(k?"new":"")+'" style="width:'+100*v/scale+'%"></div></div>').join("")
 }).join("");
 document.getElementById("caption").innerText=["Memory charged to Cricket by macOS. Peak includes temporary allocations. One MB is one million bytes.","Includes shared and file-backed pages in RAM. The OS can reclaim read-only weights and read them back when needed.","Each pair uses its own scale. The cold clip includes loading the model. Normal recording starts that work while you speak."][i]
});
select("gallery",["Home","General","Models","Commands","Rewrite","Recents","Empty"],i=>{const img=document.getElementById("screen");img.src=Object.values(pictures)[i];img.alt=Object.keys(pictures)[i]})
</script>"""
(root / "Cricket.html").write_text(html.replace("TOTAL", str(count)).replace("SCORE", score).replace("DATA", json.dumps(data)).replace("PICTURES", json.dumps(pictures)))
