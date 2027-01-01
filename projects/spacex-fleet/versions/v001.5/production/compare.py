"""Decode three local masters at matched timestamps, measure spatial coverage and prepare a review sheet.

This tool never inserts frames of the reference in an output. It runs after registration.
The two coverage measures react to colour grading, bright text, VFX, cuts and camera motion.
They cannot identify a real component, score aesthetics or measure camera speed.
"""
from pathlib import Path
import hashlib
import json
import subprocess as sp
import numpy as np
from PIL import Image, ImageDraw, ImageFont

here = Path(__file__).resolve().parents[1]
read = lambda f: json.loads(f.read_text())
manifest = read(here/'manifest.json')
prior_dir = here.parent / manifest['parent_version']
prior = read(prior_dir/'manifest.json')
frames = manifest['settings']['target_frames']
current_out = manifest['variants'][0]['output']
prev_out = prior['variants'][0]['output']
ref = manifest['inputs']['reference_picture']
sources = {'v001.4': (prior_dir / prev_out['path'], prev_out['sha256']),
           'v001.5': (here / current_out['path'], current_out['sha256']),
           'reference': (here.parents[1]/ref['path'], ref['sha256'])}
directory = here/'runs'
spans = [(0,128),(0,10.35),(13,22.4),(33,41.4),(49,65),(76.1,85.6),(86.1,94),(95,121.4)]
cuts = {event['frame'] for event in read(here/'data/score.json')['events']}
sheets = [1.98,13.34,36.47,40.8,56.79,62.4,77.35,83.4,89.79,99.7,111.91,120.21]
windows=read(here/'data/tempo.json')['windows']
cuts.update(event['frame'] for event in read(prior_dir/'data/score.json')['events'])
def hold_trace(x):
    slow=[];fast=[];per_shot=[]
    for w in windows:
        # A sample at i is the difference from i-1. Exclude both versions'
        # hard cuts everywhere. Use the same frame pairs for each source.
        a,b,c=w['first_frame'],w['end_exclusive'],w['closing_frame']
        left=[i for i in range(a+1,b+1) if i not in cuts]
        right=[i for i in range(b+1,c+1) if i not in cuts]
        assert left and right
        slow.extend(left)
        fast.extend(right)
        core,rush=[np.median(x[ids,:3],axis=0) for ids in (left,right)]
        per_shot.append(dict(subject=w['subject'],start=a/30,hold_frames=b-a,rush_frames=c-b,
             hold_motion=round(float(100*core[0]),2),rush_motion=round(float(100*rush[0]),2),
             hold_edges=round(float(100*core[1]),2),hold_delta=round(float(core[2]),3),
             rush_delta=round(float(rush[2]),3),rush_over_hold=round(float(rush[2]/max(core[2],.0001)),3)))
    h,r=[np.median(x[ids,:3],axis=0) for ids in (slow,fast)]
    return dict(hold_pairs=len(slow),rush_pairs=len(fast),hold_edge_pct=round(float(h[1]*100),2),
         hold_delta=round(float(h[2]),3),rush_delta=round(float(r[2]),3),delta_ratio=round(float(r[2]/max(.0001,h[2])),2),
         hold_motion_pct=round(float(100*h[0]),2),rush_motion_pct=round(float(100*r[0]),2),
         shots_with_larger_rush_delta=sum(row['rush_delta']>row['hold_delta'] for row in per_shot),by_shot=per_shot)

sample_indices = {round(s*30) for s in sheets}
stills = {}

def tiles(q):
    return q.reshape(10,18,16,22).mean(axis=(1,3))

def analyse(path, label):
    args=['ffmpeg','-v','error','-nostdin','-xerror','-i',str(path),'-map','0:v:0','-an',
          '-vf','scale=352:198:flags=area','-fps_mode','passthrough','-f','rawvideo','-pix_fmt','rgb24','-']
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
    def summary(a):
        return dict(median_motion_pct=round(float(np.median(a[:,0])*100),2),
                    median_edge_pct=round(float(np.median(a[:,1])*100),2),
                    high_motion_frames_pct=round(float(np.mean(a[:,0]>=.5)*100),2),
                    slow_to_fast_change_percentiles=np.percentile(a[:,2],[10,50,90]).round(3).tolist())
    out={f'{a:g}-{b:g}':summary(x[round(a*30):round(b*30)]) for a,b in spans}
    # Remove exactly the same samples in all three, using the union of both SpaceX cut lists.
    out['excluding_cut_frames']=summary(x[[i for i in range(1,frames) if i not in cuts]])
    out['tempo']=hold_trace(x)
    print(label,'holds and exits',{k:v for k,v in out['tempo'].items() if k!='by_shot'},flush=True)
    out['one_second_medians']=np.median(x.reshape(128,30,4),1).round(4).tolist()
    print(label,out['0-128'],flush=True)
    return out

report=dict(generation_id=manifest['variants'][0]['generation_id'],
    description='352x198 RGB24 area scaling. R+2G+B integer average, omit 9 rows per edge. Across 16x10 blocks of 22x18 px compute the fraction with mean abs change >6, or mean max horizontal or vertical grey gradient >5. Median across frames. First frame is self-paired. Matched time windows omit the union of V3 and V4 edit frames. Each delta is a mean absolute luma change, the reported contrast is a ratio of medians, not footage speed. Reference edits are not annotated. One-second rows are motion fraction, edge fraction, mean luma delta, standard deviation.',
    caveat='Visual-change proxy. Fast cuts, exposure shifts and whole-frame pans contribute. No subjective score or physical camera speed implied.',
    fps=30,frame_count=frames,measurements={})
for label,(path,expected) in sources.items():
    with path.open('rb') as f:
        assert hashlib.file_digest(f,'sha256').hexdigest()==expected
    report['measurements'][label]=dict(sha256=expected,**analyse(path,label))

def font(name,size):
    return ImageFont.truetype(str(Path('/System/Library/Fonts')/name),size)
mono=font('Menlo.ttc',19)
cn=font('STHeiti Medium.ttc',25)
din=font('Supplemental/DIN Condensed Bold.ttf',44)
def frame(path,i):
    b=sp.check_output(['ffmpeg','-v','error','-nostdin','-ss',str(i/30),'-i',str(path),'-frames:v','1',
        '-vf','scale=640:360:flags=lanczos','-f','rawvideo','-pix_fmt','rgb24','-'])
    return Image.frombytes('RGB',(640,360),b)
for name in ('v001.4','v001.5'):
    for i in sorted(sample_indices):
        stills[name,i]=frame(sources[name][0],i)
def display(seconds,pair):
    h=428 if pair else 374
    board=Image.new('RGB',(1332,118+h*(len(seconds) if pair else len(seconds)//2)),(16,17,19))
    g=ImageDraw.Draw(board)
    red='#ff4a28'
    g.rectangle((20,26,25,86),fill=red)
    g.text((42,17),'SPACEX    /    FLIGHT SYSTEMS',font=din,fill='white')
    g.text((43,64),'SpaceX 飞行器图鉴   ·   同一时刻的两版画面' if pair else 'SpaceX 飞行器图鉴   ·   细节选帧',font=cn,fill='#ebebeb')
    g.text((1310,44),'1280 × 720   /   30 FPS    +    114 BPM',font=mono,anchor='rm',fill='#d5d5d5')
    for j,t in enumerate(seconds):
        i=round(t*30)
        y=105+h*(j if pair else j//2)
        if pair:
            for k,name in enumerate(['v001.4','v001.5']):
                x=20+k*652
                g.text((x,y+4),'04   /   v001.4' if not k else '05   /   v001.5',font=mono,fill='white' if not k else red)
                g.text((x+640,y+4),f'{i/30:06.2f} s',font=mono,fill='#b4b7bb',anchor='ra')
                board.paste(stills[name,i],(x,y+38))
        else:
            board.paste(stills['v001.5',i],(20+652*(j%2),y))
    return board
for label,pic in [('comparison',display([1.98,36.47,77.35,83.4,89.79],True)),('frames',display(sheets,False))]:
    dest=directory/(label+'.jpg')
    with dest.open('xb') as f:pic.save(f,quality=96,subsampling=0)
    report[label+'_sha256']=hashlib.sha256(dest.read_bytes()).hexdigest()
with (directory/'comparison.json').open('x') as f:
    json.dump(report,f,ensure_ascii=False,indent=2)
    f.write('\n')
