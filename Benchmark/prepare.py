from pathlib import Path
from collections import defaultdict
from hashlib import sha256
from io import BytesIO
import json, random, soundfile, pyarrow.parquet as pq

data=Path('test.parquet')
assert sha256(data.read_bytes()).hexdigest()=='7113aa4c3cf963fb54697145719a7725f984c8836d1c494a554cbb9f1a017df0'
Path('pcm').mkdir(exist_ok=True)
rng=random.Random(437)
bySpeaker=defaultdict(list)
for batch in pq.ParquetFile(data).iter_batches(batch_size=48):
    for row in batch.to_pylist():
        audio=row['audio']['bytes']
        seconds=soundfile.info(BytesIO(audio)).duration
        if 3 <= seconds <= 10:
            bySpeaker[row['speaker_id']].append((row['id'],row['text'],audio))
clips=[]
for speaker in sorted(bySpeaker):
    clips.extend(rng.sample(bySpeaker[speaker],2))
rng.shuffle(clips)
refs={}
with open('ids','w') as ids:
    for name,text,audio in clips:
        pcm,rate=soundfile.read(BytesIO(audio),dtype='float32')
        assert rate==16000 and pcm.ndim==1
        pcm.tofile('pcm/'+name)
        refs[name]=dict(text=text,seconds=len(pcm)/rate)
        print(name,file=ids)
Path('refs.json').write_text(json.dumps(refs))
print(len(bySpeaker),len(refs),sum(x['seconds'] for x in refs.values()))
