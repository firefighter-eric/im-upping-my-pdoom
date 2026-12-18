import math,json,subprocess as sp
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np
p=Path('projects/astra-zero/versions/v001.0')
tt=json.loads((p/'data/timing.json').read_text())
f=str(next((p/'outputs').glob('*0.mp4')))
data=sp.check_output(['ffprobe','-v','error','-select_streams','v','-show_entries','frame=best_effort_timestamp_time','-of','json',f])
pts=[float(el['best_effort_timestamp_time']) for el in json.loads(data)['frames']]
assert len(pts)==1440 and max(abs(v-i/30) for i,v in enumerate(pts))<1e-6
out=sp.check_output(['ffmpeg','-v','error','-i',f,'-an','-vf','scale=320:180','-pix_fmt','rgb24','-f','rawvideo','-'])
img=np.frombuffer(out,np.uint8).reshape((-1,180,320,3))
fields=[]
for i in range(3):
    each=img[i*480:(i+1)*480]
    rev=each[:,3:14,92:117,:].mean((1,2,3))
    white=np.where(rev>115)[0]
    start=int(white[0]);end=int(white[-1])+1
    beat=tt['anchors'][6*i+3]
    frames=[i*480+j for j in [40,84,start-1,start,205,end-1,end,end+1,end+33,350,442,478]]
    fields.extend(frames)
    print(beat['song'],start,end,round((i*16+end/30-beat['video_seconds'])*1000,1))
    assert abs(i*16+end/30-beat["video_seconds"])<1/30
    beat.update(observed_frame_at_sold=480*i+end,err_ms=round((16*i+end/30-beat['video_seconds'])*1000,1))
sheet=Image.new('RGB',(4*320,9*180))
for k,n in enumerate(fields):
    im=Image.fromarray(img[n]);d=ImageDraw.Draw(im);d.rectangle((0,164,36,179),fill='black');d.text((3,165),str(n));sheet.paste(im,((k%4)*320,(k//4)*180))
sheet.save('.cache/astra-zero/final.jpg',quality=93)
(p/'runs'/'QA-timing.json').write_text(json.dumps({'timestamps':len(pts),'maxAbsolutePTSError':max(abs(v-i/30) for i,v in enumerate(pts)),'contactFrames':fields,'observations':[a for a in tt['anchors'] if a['event']=='SOLD']},indent=2)+'\n')
