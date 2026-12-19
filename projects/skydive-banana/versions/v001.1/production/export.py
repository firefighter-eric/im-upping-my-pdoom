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
out='outputs/'+variant['generation_id']+'_bili_v001.1.mp4'
assert not Path(out).exists()
parent=json.loads(Path('provenance/voice.json').read_text())['parent']
source=Path('../v001.0')/parent['path']
assert hashfile(source)==parent['sha256']
args=['ffmpeg','-v','error','-n','-i',str(source),'-i','../../sources/serena-mix-v002.m4a',
      '-map','0:v:0','-map','1:a:0','-c','copy','-map_metadata','0','-metadata',
      'comment=Monkeys Spinning Monkeys by Kevin MacLeod (incompetech.com), https://creativecommons.org/licenses/by/4.0/ excerpt, gain, ducking and fades. Qwen3-TTS Serena 1.1x.','-movflags','+faststart',out]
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
