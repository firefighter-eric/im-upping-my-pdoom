"""Follow the outer edge separately from the adjacent bright metal trim.
Inspect the full-resolution decoded images around the registration outlier."""
from pathlib import Path
from datetime import datetime, timezone
import hashlib
import json
import subprocess
import numpy as np

r = Path(__file__).resolve().parent
v = r.parent
d = v.parent / 'v001.12'
pair = json.loads((r/'compare.json').read_text())
run = json.loads((r/(pair['run']+'.json')).read_text())
old = json.loads((d/'manifest.json').read_text())['variants'][0]['output']
results = {}
for name, directory, identity in [('current',d,old),('native',v,run['outputs'][0]),('speed',v,run['outputs'][1])]:
    src = directory / identity['path']
    assert hashlib.sha256(src.read_bytes()).hexdigest()==identity['sha256']
    start = 2736 if name=='current' else pair['left']['source_frames'].index(2736)
    data = subprocess.check_output(['ffmpeg','-nostdin','-v','error','-xerror','-i',src,'-an','-vf',
        "select='between(n,"+str(start)+","+str(start+6)+")',extractplanes=y",'-frames:v','7',
        '-fps_mode','passthrough','-pix_fmt','gray','-f','rawvideo','-'])
    y = np.frombuffer(data,'u1').reshape(7,1280,720).astype(float)
    profile = (y[:,591:765]+y[:,592:766]+y[:,593:767])/3
    sky = np.median(profile[:,:,544:552],axis=2)
    scores=[]
    for margin in (12,16,20,24):
        # Locate first dark crossing when approaching the bright metallic lip from the sky.
        below = profile[:,:,509:544] < (sky-margin)[:,:,None]
        valid = below.any(axis=-1)
        index = 543 - np.argmax(below[:,:,::-1],axis=-1)
        i,j = np.indices(index.shape)
        lo,hi = profile[i,j,index],profile[i,j,index+1]
        valid &= (index<542)&(hi-lo>3)
        loc = index + (sky-margin-lo)/np.maximum(hi-lo,1)
        drift = loc[1:-1]-(loc[:-2]+loc[2:])*.5
        common = np.all(valid,axis=0)
        assert common.sum()>120
        step = np.diff(loc,axis=0)[:,common]
        row = dict(sky_minus=margin,lines=int(common.sum()),
                   median_step_px=np.median(step,axis=1).round(4).tolist(),
                   middle_2739_median_px=round(float(np.median(drift[2,common])),4),
                   middle_abs_p95=round(float(np.percentile(np.abs(drift[2,common]),95)),4),
                   largest_coherent_residual_px=round(float(np.max(np.abs(np.median(drift[:,common],axis=1)))),4))
        scores.append(row)
    print(name,[s['middle_2739_median_px'] for s in scores],scores[1])
    results[name]={'sha256':identity['sha256'],'threshold_sweep':scores}

payload = dict(time=datetime.now(timezone.utc).isoformat(),run_id=run['id'],results=results,
    code=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),source_frames=[2736,2742],
    method='Compare fixed scanline positions near the right edge. Start from sky, measure four luma crossings. Only rows with usable edges in all 7 frames. The median position residual tests for a common horizontal jump, not texture shimmer or vertical motion.')
with (r/'edge-review.json').open('x') as f:
    json.dump(payload,f,indent=2)
    f.write('\n')
