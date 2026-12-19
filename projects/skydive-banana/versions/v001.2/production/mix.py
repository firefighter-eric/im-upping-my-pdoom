from pathlib import Path
import numpy as np,subprocess as sp,hashlib
def read(path,expected):
    assert hashlib.sha256(Path(path).read_bytes()).hexdigest()==expected
    return np.frombuffer(sp.check_output(['ffmpeg','-v','error','-i',path,'-ar','48000','-acodec','pcm_f32le','-f','f32le','-']),dtype='<f4')
music=read('../../sources/score-v001.m4a','ac83685f286f49e655809336027812bdec5420168663d9badb17040bfaa35086').reshape(-1,2)[:1315920]
voice=read('../../sources/serena-110-v001.wav','65c6f7b3e00778e7d1c0d822e9c7c47c9c3cc86f2d5fdb5906a90ce625b2a7f5')
assert len(music)==1315920
import json
cues=json.loads(Path('provenance/voice.json').read_text())['cues']
index=np.arange(len(music))
gain=np.ones(len(music))
speech=np.zeros(len(music))
def overlay(start,samples,db):
    end=start+len(samples)
    phase=np.clip(np.maximum((start-index)/7200,(index-end)/34560),0,1)
    gain[:]=np.minimum(gain,10**((-6-6*np.cos(np.pi*phase))/20))
    speech[start:end]=samples*10**(db/20)
    print(start/48000,end/48000,db)
overlay(0,voice,5.5)
for cue,db in zip(cues,[6,4,4.3]):
    samples=read('../../'+cue['path'],cue['processed_sha256'])
    start=cue['start_frame']*800
    assert start+len(samples)<cue['stop_frame']*800
    overlay(start,samples,db)
mix=music*gain[:,None]+speech[:,None]
print(len(voice),np.abs(mix).max())
assert np.abs(mix).max()<.95
sp.run(['ffmpeg','-v','error','-n','-f','f32le','-ar','48000','-ac','2','-i','-','-c:a','aac','-b:a','256k','../../sources/serena-mix-v003.m4a'],input=mix.astype('<f4').tobytes(),check=True)
