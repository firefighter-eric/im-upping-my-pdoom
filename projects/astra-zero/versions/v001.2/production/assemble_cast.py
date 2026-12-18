"""Archive untouched originals and make a loudness-matched audition without pitch or speed changes."""
from pathlib import Path
import hashlib,json,subprocess,re,shutil
import numpy as np,soundfile as sf
from datetime import datetime,timezone
v=Path(__file__).resolve().parents[1]
src=v.parents[3]/'.cache/astra-zero/cast'
dest=v.parents[1]/'sources/audio/cast_v001'
dest.mkdir(exist_ok=False)
rate=24000
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def loudness(p):
    s=subprocess.run(['ffmpeg','-hide_banner','-nostats','-i',str(p),'-filter:a','ebur128=peak=true','-f','null','-'],capture_output=True,check=True,text=True).stderr
    return float(re.findall(r'I:\s+([-\d.]+) LUFS',s)[-1])
def silence(sec):return np.zeros(round(sec*rate))
allclips=[silence(.18)]
rows=[]
for i,p in enumerate(sorted(src.glob('*.wav')),1):
    rec=json.loads(p.with_suffix('.json').read_text())
    assert rec['sha256']==digest(p) and rec['rate']==rate
    raw=dest/('raw-'+p.name)
    shutil.copyfile(p,raw)
    assert digest(raw)==rec['sha256']
    x,sr=sf.read(raw)
    gain=min(-18-loudness(raw),-1.3-20*np.log10(np.max(abs(x))))
    x=x*10**(gain/20)
    name=dest/p.name
    sf.write(name,x,rate,subtype='PCM_16')
    x,sr=sf.read(name)
    start=sum(map(len,allclips))/rate
    rows.append(dict(rec,id=f'ASTRA_ZERO_001_CAST_{i:03}_001',raw=raw.name,file=name.name,gain_db=gain,loudness=loudness(name),matchedSHA256=digest(name),start=start,end=start+len(x)/rate))
    allclips.extend([x,silence(.78 if i<4 else .27)])
assert len(rows)==4
full=dest/'Qwen3-TTS-4-voices.wav'
sf.write(full,np.concatenate(allclips),rate,subtype='PCM_16')
doc=dict(project='ASTRA_ZERO_001',version='v001.2',variant='opening',role='female preset comparison, separate from video',status='review',generated=datetime.now(timezone.utc).isoformat(),path='sources/audio/cast_v001',voices=rows,compilation=dict(id='ASTRA_ZERO_001_CAST_DEMO_001',file=full.name,length=sf.info(full).duration,sha256=digest(full)),scripts={f:digest(v/f) for f in ['production/cast.py','production/assemble_cast.py']})
with (v/'provenance/cast.json').open('x') as fp:json.dump(doc,fp,ensure_ascii=False,indent=2);fp.write('\n')
for r in rows:print(r['speaker'],round(r['start'],2),round(r['end'],2),r['loudness'])
print(sf.info(full))
