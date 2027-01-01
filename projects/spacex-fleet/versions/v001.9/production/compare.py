"""Motion contrast within matching assemblies in the previous and current editions.
Measures luma changes. This is not a physical velocity or an aesthetic score.
"""
import json,hashlib,subprocess as sp
from pathlib import Path
import numpy as np
here=Path(__file__).resolve().parents[1]
read=lambda f:json.loads(f.read_text())
manifest=read(here/'manifest.json')
def hold_trace(x,windows,cuts,fps):
    slow=[];fast=[];per_shot=[]
    for w in windows:
        # Pair each settled interval with the burst ending that same shot.
        a,b,c=w['first_frame'],w['end_exclusive'],w['closing_frame']
        left=[i for i in range(a+1,b+1) if i not in cuts]
        right=[i for i in range(b+1,c+1) if i not in cuts]
        assert left and right
        slow.extend(left)
        fast.extend(right)
        core,rush=[np.median(x[ids,:3],axis=0) for ids in (left,right)]
        per_shot.append(dict(subject=w['subject'],start=a/fps,hold_frames=b-a,rush_frames=c-b,
             hold_motion=round(float(100*core[0]),2),rush_motion=round(float(100*rush[0]),2),
             hold_edges=round(float(100*core[1]),2),hold_delta=round(float(core[2]),3),
             rush_delta=round(float(rush[2]),3),rush_over_hold=round(float(rush[2]/max(core[2],.0001)),3)))
    h,r=[np.median(x[ids,:3],axis=0) for ids in (slow,fast)]
    return dict(hold_pairs=len(slow),rush_pairs=len(fast),hold_edge_pct=round(float(h[1]*100),2),
         hold_delta=round(float(h[2]),3),rush_delta=round(float(r[2]),3),delta_ratio=round(float(r[2]/max(.0001,h[2])),2),
         hold_motion_pct=round(float(100*h[0]),2),rush_motion_pct=round(float(100*r[0]),2),
         shots_with_larger_rush_delta=sum(row['rush_delta']>row['hold_delta'] for row in per_shot),by_shot=per_shot)

def tiles(q):
    return q.reshape(10,18,16,22).mean(axis=(1,3))

def analyse(path,frames,tempo,cuts,settings):
    scale=settings["width"]//1280
    assert settings["height"]==scale*720
    args=['ffmpeg','-v','error','-nostdin','-xerror','-i',str(path),'-map','0:v:0','-an',
          '-vf',f'crop={1280*scale}:{668*scale}:0:0,scale=352:198:flags=area','-fps_mode','passthrough','-f','rawvideo','-pix_fmt','rgb24','-']
    proc=sp.Popen(args, stdout=sp.PIPE)
    arr=[]
    prev=None
    while True:
        buf=proc.stdout.read(352*198*3)
        if not buf: break
        a=np.frombuffer(buf,np.uint8).reshape(198,352,3).astype(np.int16)
        y=((a[:,:,0]+2*a[:,:,1]+a[:,:,2])//4)[9:-9]
        if prev is None: prev=y
        diff=np.abs(y-prev)
        edge=np.maximum(np.abs(y-np.roll(y,1,1)),np.abs(y-np.roll(y,1,0)))
        edge[:,0]=0
        edge[0,:]=0
        arr.append([np.mean(tiles(diff)>6),np.mean(tiles(edge)>5),diff.mean(),float(y.std())])
        prev=y
    assert proc.wait()==0 and len(arr)==frames
    x=np.asarray(arr)
    return hold_trace(x,tempo['windows'],cuts,settings['fps'])

report={'method':'Crop to the upper 668 of 720 logical rows, scale to 352 by 198, exclude top and bottom 9 rows. Compare median adjacent luma changes inside each slow interval to the return burst, without cuts. Each version uses its own timeline.', 'versions':{}}
# Compare ratios within one timeline. The versions differ in frame rate.
for version in ['v001.8',manifest['version']]:
    root=here.parent/version
    m=read(root/'manifest.json')
    output=m['variants'][0]['output'];path=root/output['path']
    tempo=read(root/m['data']['tempo'])
    score=read(root/m['data']['score'])
    assert tempo['source_sha256']==score['source_sha256']==m['inputs']['audio']['sha256']
    with path.open('rb') as video: assert hashlib.file_digest(video, 'sha256').hexdigest()==output['sha256']
    result=analyse(path,output['frame_count'],tempo,{e['frame'] for e in score['events']},m['settings'])
    report['versions'][version]={'sha256':output['sha256'],'tempo':result}
    print(version,{k:v for k,v in result.items() if k!='by_shot'})
with (here/'runs'/'motion.json').open('x') as out:
    json.dump(report,out,ensure_ascii=False,indent=2)
    out.write('\n')
