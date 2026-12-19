from pathlib import Path
import numpy as np, subprocess as sp,json,hashlib
from PIL import Image
v=Path('projects/rattle/versions/v003.0')
p=Path('projects/rattle/versions/v003.0/outputs/RATTLE_001_V003_R000_001_preview_v003.0.mp4')
def run(*args):return sp.check_output(args)
timing=np.fromstring(run('ffprobe','-v','error','-select_streams','v:0','-show_entries','packet=pts_time','-of','csv=p=0',str(p)).decode().strip(),sep='\n')
delta=float(np.max(abs(np.sort(timing)-np.arange(2070)/30)))
assert delta<1e-6
events=json.loads((v/'data/storyboard.json').read_text())['cues']
buf=sp.Popen(['ffmpeg','-v','error','-i',str(p),'-vf','scale=384:216','-pix_fmt','rgb24','-f','rawvideo','-'],stdout=sp.PIPE)
pages=[Image.new('RGB',(1152,3024),'white') for _ in range(3)]
evidence=[]
slots={}
for i,e in enumerate(events):
 f=e['frame']
 evidence.append({'caption':e['caption'],'frames':[f-2,f,f+2],'sampleOffsetMs':round(1000*(f/30-e['target']),3)})
 for j in range(3):slots[f-2+j*2]=(i,j)
for f in range(2070):
 pix=buf.stdout.read(384*216*3)
 assert len(pix)==384*216*3
 if f in slots:
  i,j=slots[f];pages[j].paste(Image.frombytes('RGB',(384,216),pix),(i%3*384,i//3*216))
assert buf.wait()==0
for i,page in enumerate(pages):page.save(f'.cache/rattle3/page{i}.jpg',quality=95)
for j in [0,2]:pages[j].resize((576,1512)).save(f'.cache/rattle3/check{j}.jpg',quality=93)
(v/'runs/QA-timing.json').write_text(json.dumps(dict(sha256=hashlib.sha256(p.read_bytes()).hexdigest(),videoPTSCount=len(timing),maxErrorSeconds=delta,evidence=evidence),ensure_ascii=False,indent=2)+'\n')
