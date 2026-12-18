"""Review every timestamp, all 10 cuts, and the bright versus dark cut positions."""
import json, re, subprocess
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
d=Path(__file__).resolve().parents[1]
m=json.loads((d/'manifest.json').read_text())
v=m['variants'][0]
p=d/'outputs'/f"{v['generation_id']}_{v['id']}_{m['version']}.mp4"
run=subprocess.run(['ffmpeg','-v','info','-i',str(p),'-an','-vf','scale=320:180,showinfo','-pix_fmt','rgb24','-f','rawvideo','-'],capture_output=True,check=True)
frames=np.frombuffer(run.stdout,np.uint8).reshape((-1,180,320,3))
pts=list(map(float,re.findall(rb'pts_time:\s*([0-9.]+)',run.stderr)))
assert len(pts)==len(frames)==1299
err=max(abs(t-i/30) for i,t in enumerate(pts))
assert err<.0001
plan=json.loads((d/'data/timing.json').read_text())['timing']
patch=frames[:,2:13,98:120].mean(axis=(1,2,3))
bright=np.flatnonzero(np.diff((patch>117).astype(int)))+1
key=[1,2,4,5,8,9]
delays=[round(1000*(i/30-plan[j]['start']),2) for j,i in zip(key,bright)]
assert len(bright)==len(key) and all(abs(ms)<1000/30 for ms in delays)
sheet=Image.new('RGB',(1280,180*len(plan)))
checked=[]
for i,shot in enumerate(plan):
    frame=shot['firstFrame']
    for k,f in enumerate([max(frame-1,0),frame,frame+1,frame+81]):
        x=Image.fromarray(frames[f])
        ImageDraw.Draw(x).text((1,162),str(f),fill='yellow',stroke_width=1,stroke_fill='black')
        sheet.paste(x,(k*320,i*180))
        checked.append(f)
sheet.save(d.parents[3]/'.cache/astra-zero/intro/encoded-vo.jpg',quality=93)
r={'generation_id':v['generation_id'],'pts_checked':len(pts),'max_timestamp_error_seconds':err,'light_transitions':bright.tolist(),'light_transition_offset_ms':delays,'contact_frames':checked}
print(r)
(d/'runs/QA-timing.json').write_text(json.dumps(r,indent=2)+'\n')
