#!/usr/bin/env python3
"""Summarize GPU/wall measurements, verifying discontinuities before grouping."""
import argparse,csv,hashlib,json,math,statistics
from pathlib import Path

def summarize(rows, target):
    def stats(field):
        data=sorted(row[field] for row in rows)
        return dict(mean_ms=round(statistics.fmean(data),3),p95_ms=round(data[math.ceil(.95*len(data))-1],3),
                    max_ms=round(data[-1],3),over_budget=sum(t>1000/target for t in data))
    result=dict(frames=len(rows),gpu=stats("gpu_ms"),wall=stats("wall_ms"),
                measured_fps=round(1000*len(rows)/sum(r["wall_ms"] for r in rows),2))

    if 'submissions' in rows[0]:
        result['submissions']=sum(r['submissions'] for r in rows)
        result['longest_pass_ms']=round(max(r['peak_pass_ms'] for r in rows),3)
    return result

def measure(path, rate, skip, count=None):
    if not 0<rate<math.inf or skip<0:
        raise ValueError('Invalid rate or warmup')
    ranges=[]
    with path.open(newline='') as source:
        for i,raw in enumerate(csv.DictReader(source)):
            item={k:int(raw[k]) for k in ('frame','cut','reset')}
            for key in ('gpu_ms','wall_ms'):
                value=float(raw[key])
                if not math.isfinite(value) or value<=0:
                    raise ValueError(f"Invalid {key} on sample {i}")
                item[key]=value
            if 'submissions' in raw or 'peak_pass_ms' in raw:
                batches=int(raw.get('submissions') or '0')
                peak=float(raw.get('peak_pass_ms') or 'nan')
                if batches<1 or not 0<peak<=item['gpu_ms']+1e-5 or peak*batches+.001<item['gpu_ms']:
                    raise ValueError(f"Invalid GPU submission count or peak on sample {i}")
                item.update(submissions=batches,peak_pass_ms=peak)
            if item['frame']<0 or item['reset'] not in (0,1):
                raise ValueError(f"Invalid frame or reset flag on sample {i}")
            gap=not ranges or item['frame']!=prior['frame']+1 or item['cut']!=prior['cut']
            if gap and not item['reset']:
                raise ValueError(f"Missing history reset on sample {i}")
            if item['reset']:ranges.append([])
            ranges[-1].append(item)
            prior=item
    if not ranges:raise ValueError('No measurements')
    flat=[r for batch in ranges for r in batch]
    if count is not None and len(flat)!=count:raise ValueError('Wrong frame count')
    clean=[r for batch in ranges for r in batch[skip:]]
    if not clean:raise ValueError('Warmup exclusion removed all samples')
    def region(batch):
        return dict(cut=batch[0]['cut'],start=batch[0]['frame'],last=batch[-1]['frame'],
                    first_ms=round(batch[0]['wall_ms'],3),steady=summarize(batch[skip:],rate) if len(batch)>skip else None)
    return dict(source_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),target_fps=rate,
                skip_after_reset=skip,history_resets=len(ranges),all_samples=summarize(flat,rate),
                steady=summarize(clean,rate),segments=[region(b) for b in ranges])
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('path',type=Path)
    parser.add_argument('--target',type=float,required=True)
    parser.add_argument('--skip',type=int,default=0)
    parser.add_argument('--count',type=int)
    a=parser.parse_args()
    if not 0<a.target<math.inf or a.skip<0:parser.error('Expected positive target fps and nonnegative warmup')
    print(json.dumps(measure(a.path,a.target,a.skip,a.count),indent=2,allow_nan=False))
