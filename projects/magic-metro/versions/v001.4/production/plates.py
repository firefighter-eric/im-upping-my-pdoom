"""Single, immutable pass per set. Isolated test frames go only to scratch."""
import os,sys,json,hashlib,subprocess,datetime,uuid,shutil
from pathlib import Path
v=Path(__file__).resolve().parents[1]
m=json.loads((v/'manifest.json').read_text())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
software=os.getenv('BLENDER','/Applications/Blender.app/Contents/MacOS/Blender')
tmp=Path(sys.argv[1]).resolve();test=sys.argv[2]=='test'
jobs=dict(q.split('=') for q in sys.argv[3:])
files=['production/'+p+'.py' for p in ('draw','summer','map','plates',*sorted({key.split('_')[0] for key in jobs}))]+['assets/pudong.png','assets/summer-map.png','TREATMENT.md','data/board.json','SCRIPT.md']
assert m['status']=='draft'
for k,ref in m['inputs'].items():assert sha(v.parents[1]/ref['path'])==ref['sha256']
for p in files:
    if p in m['data'].values():assert sha(v/p)==m['data_hashes'][next(k for k in m['data'] if m['data'][k]==p)]
assert all((':' in n)==test for n in jobs.values())
rec=dict(id='PLATES_'+uuid.uuid4().hex,project_id=m['project_id'],version=m['version'],variant='film',started_at=now(),status='running',purpose='development-stills' if test else 'cycles-exposures',inputs={p:sha(v/p) for p in files},tools={'blender':subprocess.check_output([software,'--version'],text=True).splitlines()[0]},jobs=jobs,frames={},width=672 if test else 1920,samples=3 if test else 8,shutter=.68)
tmp.mkdir(parents=True,exist_ok=True)
record=(tmp if test else v/'runs')/(rec['id']+'.json')
def write():record.write_text(json.dumps(rec,indent=2,ensure_ascii=False)+'\n')
lock=(tmp if test else v)/'.render.lock'
with lock.open('x') as f:f.write(rec['id'])
try:
    write()
    for name,n in jobs.items():
        out=tmp/name;out.mkdir()
        assert shutil.disk_usage(tmp).free>1_000_000_000
        with (out/'log').open('x') as log:
            subprocess.run([software,'-b','--factory-startup','--python-exit-code','1','-P',str(v/'production/draw.py'),'--',name,str(out),'--width',str(rec['width']),'--samples',str(rec['samples']),'--frames',n],check=True,stdout=log,stderr=subprocess.STDOUT)
        for f in (range(int(n)) if not test else map(int,n.split(':')[1].split(','))):
            a=out/f'{f:04d}.jpg'
            rec['frames'][name+'/'+a.name]=sha(a)
        print(name,n,now(),flush=True);write()
    rec['status']='completed'
except BaseException as e:
    rec['status']='failed';rec['error']=str(e);raise
finally:
    rec['ended_at']=now();write()
    if lock.read_text()==rec['id']:lock.unlink()
