from pathlib import Path
import csv,statistics
base=Path('runs/asr-stock-4-4.tsv')
def rows(file):
    return [line.split('\t',6) for line in file.read_text().splitlines()]
target=rows(base)
assert len(target)==85
with open('../../Benchmark/repeats.csv','w') as out:
    writer=csv.writer(out)
    writer.writerow(['build','run','peak_MiB','idle_MiB','freed_MiB','median_ms','same_output'])
    for build in ('stock','pages'):
        results=[]
        for n in range(1,4):
            path=Path(f'repeat/{build}{n}.tsv') if n>1 else Path(f'runs/asr-{build}-4-4.tsv')
            run=rows(path)
            assert [(x[0],x[6]) for x in run]==[(x[0],x[6]) for x in target]
            times=[float(row[1]) for row in run[3:-3]]
            row=[round(int(v)/1048576,2) for v in [run[-3][3],run[-3][2],run[-2][2]]]
            row.append(round(statistics.median(times),2))
            results.append(row)
            writer.writerow([build,n,*row,True])
        print(build, 'peak, idle, freed, warm', [statistics.median(x) for x in zip(*results)])
