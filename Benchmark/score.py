import csv,json,math,re,statistics
from pathlib import Path

def tokenize(s):
    return re.findall('[a-z0-9]+',s.lower().replace("’","").replace("'",""))

def edits(a,b):
    row=list(range(len(b)+1))
    for x in a:
        new=[row[0]+1]
        for j,y in enumerate(b):
            new.append(min(row[j+1]+1,new[j]+1,row[j]+(x!=y)))
        row=new
    return row[-1]

def decode(s):
    words=[]
    while s.strip():
        data,end=json.JSONDecoder().raw_decode(s.lstrip())
        words.extend(word['text'] for word in data)
        s=s.lstrip()[end:]
    return ' '.join(words)

refs=json.load(open('refs.json'))
summary=[]
perclip=[]
for file in sorted(Path('runs').glob('*.tsv')):
    rows={}
    for line in file.read_text().splitlines():
        key,t,mem,peak,rss,rsspeak,text=line.split('\t',6)
        rows[key]=(float(t),*[int(s)/1048576 for s in [mem,peak,rss,rsspeak]],text)
    if 'relief' not in rows: continue
    assert list(rows)[2:-3] == list(refs), file
    times=[]
    total=errors=0
    for name,ref in refs.items():
        rec=rows[name]
        hyp=decode(rec[-1]) if file.name.startswith("asr") else rec[-1]
        target=tokenize(ref['text'])
        err=edits(target,tokenize(hyp))
        errors+=err
        total+=len(target)
        times.append(rec[0])
        perclip.append([file.stem,name,ref['seconds'],len(target),err,rec[0],round(rec[1],2),round(rec[2],2)])
    warm=times[1:]
    audio=sum(ref['seconds'] for ref in list(refs.values())[1:])
    result=[file.stem,total,errors,round(errors*100/total,2)]
    result += [round(x,1) for x in [rows['loaded'][0],times[0],statistics.median(warm), sorted(warm)[math.ceil(len(warm)*.95)-1],audio*1000/sum(warm),rows['start'][1],rows['loaded'][1],rows[next(iter(refs))][2],rows['idle'][2],rows['idle'][1],rows['idle'][4],rows['freed'][1],rows['relief'][1]]]
    summary.append(result)
    print(*result)
out=Path('../../Benchmark')
for name,header,data in [('results','model words errors WER_pct init_ms first_ms warm_median_ms warm_p95_ms realtime_x baseline_MiB loaded_MiB first_peak_MiB peak_MiB idle_MiB peak_rss_MiB freed_MiB relief_MiB',summary),('clips','model clip duration_s words errors inference_ms footprint_MiB peak_MiB',perclip)]:
    with open(out/(name+'.csv'),'w') as f:
        writer=csv.writer(f)
        writer.writerow(header.split())
        writer.writerows(data)
