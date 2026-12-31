"""Score the replay and produce a self-contained, silent text preview."""
from pathlib import Path
from statistics import median
import json
import re


def tokens(s):
    return re.findall('[a-z0-9]+', s.lower().replace("’", "").replace("'", ""))


def distance(a, b):
    row = list(range(len(b)+1))
    for x in a:
        nxt = [row[0]+1]
        for i, y in enumerate(b):
            nxt.append(min(row[i+1]+1, nxt[i]+1, row[i]+(x != y)))
        row = nxt
    return row[-1]


def render(words):
    text = ''
    for w in words:
        if text and not w.get('join') and not w['text'].startswith('\n'):
            text += ' '
        text += w['text']
    return text


refs = json.loads(Path('.build/bench/refs.json').read_text())
clips = {k: dict(id=k, duration=v['seconds'], frames=[]) for k, v in refs.items()}
for mode in ['live', 'file']:
    stats = {}
    fixed, draft = [], []
    for line in Path(f'.build/{mode}.events').read_text().splitlines():
        key, samples, data = line.split('\t')
        events = json.loads(data)
        clip = clips[key]
        if samples == '-1':
            stats[key] = events
            clip[mode] = render(fixed)
            fixed, draft = [], []
            continue
        if mode == 'file':
            fixed.extend(events)
            continue
        for e in events:
            if e['type'] == 'commit':
                fixed.extend(e['words'])
                draft = []
            elif e['type'] == 'replace':
                fixed = e['words']
                draft = []
            elif e['type'] == 'partial':
                draft = e['open'] + e['tail']
        if int(samples) > 0:
            state = [render(fixed + draft), render(fixed)]
            frames = clip['frames']
            if (frames and frames[-1][1:] != state) or (not frames and state[0]):
                frames.append([int(samples)/16000, *state])
    assert list(stats) == list(refs)
    total = sum(len(tokens(v['text'])) for v in refs.values())
    errors = sum(distance(tokens(v['text']), tokens(clips[k][mode])) for k,v in refs.items())
    times, finish, peaks = zip(*stats.values())
    print(mode, errors, '/', total, 'WER %.2f%%' % (100*errors/total),
          'median total / finish ms', round(median(times),1), round(median(finish),1),
          'peak MB', round(max(peaks)/1e6,1))

rows = list(clips.values())
for index in [1, 2]:
    starts = [next(t for t,*strings in c['frames'] if strings[index-1])
              for c in rows if any(f[index] for f in c['frames'])]
    print('draft' if index == 1 else 'commit', len(starts), 'before finish, median s', median(starts))
print('draft words revised vs stream final', sum(any(tokens(f[1]) != tokens(c['live'])[:len(tokens(f[1]))]
      for f in c['frames']) for c in rows))
print('final exact matches', sum(c['live']==c['file'] for c in rows))
print('same final words', sum(tokens(c['live'])==tokens(c['file']) for c in rows))
print('draft punctuation changed after same words', sum(any(
    re.search(r'[.,?!]$', f[1]) and c['live'].startswith(f[1][:-1]) and not c['live'].startswith(f[1])
    for f in c['frames']) for c in rows))
html = Path('Benchmark/stream-template.html').read_text()
Path('Benchmark/streaming.html').write_text(html.replace('/*DATA*/', json.dumps(rows).replace('<', r'\u003c')))
