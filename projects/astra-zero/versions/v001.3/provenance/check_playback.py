"""Confirm sustained real-time playback and recovery after each seek before recording a receipt."""
from pathlib import Path
import json,hashlib
v=Path(__file__).resolve().parents[1]
source=v.parents[3]/'.cache/astra-zero/full/play.json'
d=json.loads(source.read_text())
rec=json.loads((v/'manifest.json').read_text())
m=rec['variants'][0]
p=v/'outputs'/f"{m['generation_id']}_{m['id']}_{rec['version']}.mp4"
assert d['engine']=='macOS AVPlayer' and d['rate']==1 and d['errorCount']==0
assert 0<d['observed'][0]<1 and d['observed'][-1]>129.93
assert all(b>a for a,b in zip(d['observed'],d['observed'][1:]))
assert len(d['seeks'])==8 and all(abs(a-b)<.04 and c-b>=.415 for a,b,c in d['seeks'])
d.update(generation_id=m['generation_id'],file_sha256=hashlib.sha256(p.read_bytes()).hexdigest())
(v/'runs/QA-playback.json').write_text(json.dumps(d,indent=2)+'\n')
print('AVPlayer',d['observed'][-1],len(d['seeks']),d['errorCount'])
