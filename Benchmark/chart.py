from pathlib import Path
import csv,json
root=Path(__file__).parent
data=list(csv.DictReader((root/'results.csv').open()))
assert len(data)>=14
page="""<!doctype html><html lang="en"><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Cricket · Engine benchmark</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#101113;color:#eee;font:16px/1.45 -apple-system,BlinkMacSystemFont,sans-serif;font-variant-numeric:tabular-nums}
main{max-width:950px;margin:6vh auto;padding:0 5%}h1{font-size:clamp(25px,5vw,42px);letter-spacing:-.04em;line-height:1.12;margin:15px 0}
p,small{color:#b4b7bf}small{font-size:13px}header{letter-spacing:.13em;font-size:12px;color:#dfe4ee}
select{border:1px solid #444;background:#222;color:white;border-radius:9px;padding:9px;font:inherit;max-width:100%}
nav{display:flex;justify-content:space-between;flex-wrap:wrap;gap:12px;margin:36px 0 18px}
section{border-top:1px solid #393b3f;padding:17px 0}b{font-weight:550}article{display:flex;align-items:baseline;justify-content:space-between;gap:10px}
i{display:block;background:#949eae;height:13px;border-radius:3px;margin:11px 0}.a i{background:#f1f4f8}.x i{background:#8ad6bc}footer{margin:28px 0 48px}a{color:inherit}
</style><main><header>CRICKET &nbsp; / &nbsp; APPLE M4 PRO &nbsp; · &nbsp; 24 GiB</header>
<h1>How much memory does dictation need?</h1>
<p>80 clips · 40 speakers · 8 min 8 s of clean English speech</p>
<nav><select id="metric" aria-label="Metric">
<option value="peak_MiB">Peak footprint · MiB</option><option value="idle_MiB">Idle after 2 seconds · MiB</option>
<option value="loaded_MiB">Loaded before speech · MiB</option><option value="warm_median_ms">Median latency · ms</option>
<option value="warm_p95_ms">95th percentile · ms</option><option value="WER_pct">Word error rate · %</option></select>
<select id="device" aria-label="Whisper backend"><option value="plain">Whisper · CPU only</option><option value="metal">Whisper · Metal</option><option value="cpu">Whisper · CPU in Metal build</option></select></nav>
<div id="plot"></div>
<footer><small>Shorter bars are better. TinyASR uses standalone CPU builds throughout. Scales reset for each selection. Measurements cover native engine processes, excluding the app window and audio capture. Latency excludes the first clip. The experimental build returns large allocations directly to macOS. It is separate from Cricket.</small><p><a href="results.csv">All measurements</a> &nbsp; · &nbsp; <a href="clips.csv">Per-clip results</a></p></footer>
</main><script>
const data=DATA;
const metric=document.querySelector('#metric'),device=document.querySelector('#device');
function draw(){
let m=metric.value,d=device.value;
const names={'asr-stock-4-4':'TinyASR · Cricket settings','asr-pages-4-4':'TinyASR · experimental memory handling'};
for(const key of ['tiny','base','small']) names[key+'-'+d+'-4-1']='Whisper '+key+'.en Q5';
const rows=Object.keys(names).map(k=>data.find(x=>x.model===k)),max=Math.max(...rows.map(x=>+x[m]));
document.querySelector('#plot').innerHTML=rows.map((x,n)=>`<section class="${['a','x'][n]||''}"><article><b>${names[x.model]}</b><b>${x[m]}</b></article><i style="width:${100*x[m]/max}%"></i><small>${x.peak_MiB} MiB peak &nbsp; · &nbsp; ${x.idle_MiB} MiB idle &nbsp; · &nbsp; ${x.warm_median_ms} ms median &nbsp; · &nbsp; ${x.WER_pct}% WER</small></section>`).join('');
}
metric.onchange=device.onchange=draw;draw();
</script></html>"""
(root/'comparison.html').write_text(page.replace('DATA',json.dumps(data)))
