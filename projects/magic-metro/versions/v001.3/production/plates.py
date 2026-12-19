"""Single exposure pass; verify each generated plate before compositing."""
from pathlib import Path
import os,sys,json,hashlib,subprocess,datetime,uuid,struct
v=Path(__file__).resolve().parents[1]
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
m=json.loads((v/'manifest.json').read_text())
assert m['status']=='draft' and m['settings']['target_frames']==405
keys=['script','shots','direction','geometry','miniatures','drawing','plates','map','sky','sky_prompt']
sources={m['data'][k]:m['data_hashes'][k] for k in keys}
assert all(sha(v/f)==h for f,h in sources.items())
out=Path(sys.argv[1]).resolve()
out.mkdir(parents=True,exist_ok=False)
software=os.getenv('BLENDER','/Applications/Blender.app/Contents/MacOS/Blender')
rec={'id':'PLATES_'+uuid.uuid4().hex,'project_id':m['project_id'],'version':m['version'],'variant':m['variants'][0]['id'],'started_at':now(),'status':'running','purpose':'cycles-linear-sequence','settings':m['settings'],'inputs':sources,'tools':{'blender':subprocess.check_output([software,'--version'],text=True).splitlines()[0]},'frames':{}}
record=v/'runs'/(rec['id']+'.json')
def write():record.write_text(json.dumps(rec,indent=2,ensure_ascii=False)+'\n')
lock=v/'.render.lock'
with lock.open('x') as f:f.write(rec['id'])
try:
    write()
    for scene,lo,hi in [('station',1,120),('table',121,180),('sweep',181,255),('pin',256,405)]:
        with (out/(scene+'.log')).open('x') as log:
            subprocess.run([software,'-b','--factory-startup','--python-exit-code','1','-P',str(v/'production/draw.py'),'--',scene,str(out),'--width','1920','--samples',str(m['settings']['sampling']['samples'])],check=True,stdout=log,stderr=subprocess.STDOUT)
        for f in range(lo,hi+1):
            a=out/f'{f:04d}.png'
            with a.open('rb') as file:assert struct.unpack('>II',file.read(24)[16:24])==(1920,1080)
            rec['frames'][a.name]=sha(a)
        print(scene,hi,now(),flush=True);write()
    rec['status']='completed'
except BaseException as e:
    rec['status']='failed';rec['error']=str(e);raise
finally:
    rec['ended_at']=now();write()
    if lock.read_text()==rec['id']:lock.unlink()

