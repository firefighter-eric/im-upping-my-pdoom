"""Audit the registered MP4 time base, chapters, surfaces and audio identity."""
import datetime,json,subprocess,sys,hashlib,itertools
from pathlib import Path
from PIL import Image,ImageDraw
import numpy as np
v=Path(__file__).resolve().parents[1]
m=json.loads((v/'manifest.json').read_text());var=m['variants'][0]
target=Path(sys.argv[1]);target.mkdir(parents=True,exist_ok=True)
movie=v/var['output']['path']
def digest(p):
    with p.open('rb') as src:return hashlib.file_digest(src,'sha256').hexdigest()
assert digest(movie)==var['output']['sha256']
def probe(*args):
    return json.loads(subprocess.check_output(['ffprobe','-v','error','-of','json',*args,str(movie)]))
pts=probe('-select_streams','v:0','-show_packets','-show_entries','packet=pts_time')
times=np.array(sorted(float(e['pts_time']) for e in pts['packets']))
assert len(times)==4800 and abs(times-np.arange(4800)/30).max()<.000001
cuts=json.loads((v/'data/cuts.json').read_text())
chapters=probe('-show_chapters')['chapters']
assert len(chapters)==7
for c,i in zip(chapters,[1,6,19,25,31,40,55]):assert abs(float(c['start_time'])-cuts[i-1]['start']/30)<.001
assert float(chapters[-1]['end_time'])==160
frames=[int(.36*q['start']+.64*q['end']) for q in cuts]
startend=[i for q in cuts for i in [q['start'],q['end']-1]]
sheets=[Image.new('RGB',(4*336,6*211),'#101c27') for _ in range(3)]
with subprocess.Popen(['ffmpeg','-v','error','-xerror','-i',str(movie),'-map','0:v:0','-vf','scale=336:190','-pix_fmt','rgb24','-f','rawvideo','pipe:1'],stdout=subprocess.PIPE) as proc:
    lumas=[];changes=[];prev=None
    for n in range(len(times)):
        raw=proc.stdout.read(336*190*3)
        img=np.frombuffer(raw,dtype=np.uint8).reshape(190,336,3)
        pix=img[::4,::4,:].astype('int16')
        lumas.append(round(float(pix.mean()),3))
        if prev is not None:changes.append(float(abs(pix-prev).mean()))
        prev=pix
        if n in frames:
            j=frames.index(n);sheet=sheets[j//24];x=(j%4)*336;y=(j%24//4)*211
            sheet.paste(Image.fromarray(img),(x,y))
            ImageDraw.Draw(sheet).text((x+8,y+191),f'{j+1:02d}   {n/30:6.2f} s   {cuts[j]["set"]}',fill='#f7f8e2')
    assert proc.stdout.read(1)==b'' and proc.wait()==0
for i,sheet in enumerate(sheets):sheet.save(target/f'qa-{i+1}.jpg',quality=94)
black=[i for i,x in enumerate(lumas) if x<4]
held=max([0]+[len(list(g)) for k,g in itertools.groupby(x<.018 for x in changes[:4715]) if k])
report=dict(project_id=m['project_id'],version=m['version'],variant=var['id'],generation_id=var['generation_id'],output_sha256=var['output']['sha256'],checked_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),decoded_rgb_frames=len(times),all_pts_match_30fps=True,chapter_starts=[c['start_time'] for c in chapters],sheet_frames=frames,black_frames=len(black),first_black_frame=min(black) if black else None,black_only_during_announcement=black==list(range(4716,4800)),longest_near_hold_frames=held+1,minimum_cut_mean_rgb=min(lumas[i] for i in startend[:-2]),human_review='pending')
print(json.dumps(report))
with (v/'runs'/(var['generation_id']+'-timeline.json')).open('x') as fp:json.dump(report,fp,indent=2);fp.write('\n')
