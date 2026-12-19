from pathlib import Path
from datetime import datetime,timezone
import json,hashlib,subprocess,uuid
def hashfile(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def now():
    return datetime.now(timezone.utc).isoformat()
def write(p,obj):
    Path(p).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
m=json.loads(Path('manifest.json').read_text())
assert m['status']=='draft'
for entry in m['inputs'].values():
    assert hashfile(Path('../..')/entry['path'])==entry['sha256']
for key,p in m['data'].items():
    assert hashfile(p)==m['data_hashes'][key]
assert hashfile(__file__)==m['renderer']['sha256']
variant=m['variants'][0]
out='outputs/'+variant['generation_id']+'_bili_v001.0.mp4'
assert not Path(out).exists()
# Start frame, width, left, top. Full frames are center cropped to 16:9.
shots=[(0,2880,16,54),(300,1600,0,724),(400,2880,16,54),
       (600,1792,604,70),(700,2880,16,54),(900,1440,0,812),
       (1000,1152,0,898),(1050,2880,16,54),(1200,1920,480,322),
       (1300,2880,16,54)]
N=len(shots)
graph=['[0:v]fps=60,tpad=stop_mode=clone:stop=2,split='+str(N)+''.join(f'[s{i}]' for i in range(N))]
for i,(start,w,x,y) in enumerate(shots):
    end=shots[i+1][0] if i+1<N else 1645
    graph.append(f'[s{i}]trim=start_frame={start}:end_frame={end},setpts=PTS-STARTPTS,crop={w}:{w*9//16}:{x}:{y},scale=2560:1440:flags=lanczos,setsar=1[v{i}]')
graph.append(''.join(f'[v{i}]' for i in range(N))+f'concat=n={N}:v=1:a=0,settb=1/60,setpts=N[c0]')
args=['ffmpeg','-n','-v','error','-i','../../sources/capture-v001.mp4','-i','../../sources/score-v001.m4a']
for i,(a,b) in enumerate([(0,199),(400,524),(700,824),(1400,1644)]):
    args+=['-i',f'production/card{i}.png']
    graph.append(f"[c{i}][{i+2}:v]overlay=380:990:enable='between(n,{a},{b})'[c{i+1}]")
args+=['-filter_complex',';'.join(graph),'-map','[c4]','-map','1:a','-map_metadata','-1','-metadata','title=当我用 Skydive 疯狂点击 Nano Banana','-metadata','comment=Monkeys Spinning Monkeys by Kevin MacLeod (incompetech.com), https://creativecommons.org/licenses/by/4.0/ excerpt, gain and fades','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-colorspace','bt709','-color_trc','bt709','-color_primaries','bt709','-r','60','-c:a','copy','-movflags','+faststart',out]
rid='RUN_'+uuid.uuid4().hex
r={k:m[k] for k in ['project_id','version','settings','request','inputs','data_hashes']}
r.update(id=rid,started_at=now(),purpose='full-render',renderer_sha256=hashfile(__file__),renderer_files={'production/export.py':hashfile(__file__)},treatment_sha256=hashfile('TREATMENT.md'),audio_sha256=m['inputs']['audio']['sha256'],command=args,outputs=[],status='running')
record='runs/'+rid+'.json'
write(record,r)
try:
    subprocess.run(args,check=True)
    r.update(status='completed',outputs=[dict(variant='bili',path=out,sha256=hashfile(out))])
except Exception:
    r['status']='failed'
    raise
finally:
    r['ended_at']=now()
    write(record,r)
