"""Make a disposable audition by default. --seal archives takes, dry VO, the mix and receipts."""
from pathlib import Path
import argparse, hashlib, json, subprocess as sp
import numpy as np, soundfile as sf
from scipy.ndimage import gaussian_filter1d
p=argparse.ArgumentParser()
p.add_argument('--seal',action='store_true')
seal=p.parse_args().seal
base=Path(__file__).resolve().parents[1]
cache=base.parents[3]/'.cache/astra-zero'
audio=base.parents[1]/'sources/audio'
src=audio/'voxel_v001.mp3'
s=json.loads((base/'data/scores.json').read_text())
plan=json.loads((base/'data/voice.json').read_text())
hz=48000
length=round(s['clipSeconds']*hz)
vo=np.zeros(length)
hold=np.zeros(round(len(vo)/480))
events=[]
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def write(path,payload):
    with path.open('x') as f:f.write(json.dumps(payload,ensure_ascii=False,indent=2)+'\n')
def run(args,b=None):
    return sp.run(['ffmpeg','-nostdin','-hide_banner','-v','error',*args],input=b,stdout=sp.PIPE,check=True).stdout
assert s['sha256']==sha(src)
def timestamp(n):
    ms=round(n/hz*1000)
    return f'00:{ms//60000:02}:{ms//1000%60:02},{ms%1000:03}'
def db(n):return 10**(n/20)
clips=[]
srt=[]
opening=json.loads((base/'../v001.2/provenance/takes.json').read_text())
for i,cue in enumerate(plan['lines']):
    if i<11:
        row=opening[i]
        path=base.parents[1]/row['path']
    else:
        path=cache/'takes'/(cue['take']+'.wav')
        row=json.loads(path.with_suffix('.json').read_text())
    assert row['sha256']==sha(path) and row['revision']==plan['revision']
    for k in ['params','text','seed','take']:assert row[k]==cue[k]
    clipid=f"ASTRA_ZERO_001_VOICE_{i+1:03}_001"
    dest=audio/'voiced_v001'/(clipid+'.wav')
    if seal and i>=11:
        dest.parent.mkdir(exist_ok=True)
        with dest.open('xb') as f:f.write(path.read_bytes())
    clips.append(dict(row,id=clipid,path='sources/audio/voiced_v001/'+dest.name))
    x,sr=sf.read(path)
    assert sr==24000 and x.ndim==1
    assert cue['params']['speaker']==plan['speaker']
    start=round((i*480/s['bpm']+cue['delay'])*hz)
    end=round(((i+1)*480/s['bpm']-.07)*hz)
    speed=plan['tempo']
    assert speed==1.2 and row['params']['speaker']=='Serena'
    fx=f"aresample={hz},atempo={speed:.3f},highpass=f=75,equalizer=f=3200:t=q:w=1.3:g=-1.2"
    y=np.frombuffer(run(['-f','f32le','-ar',str(sr),'-ac','1','-i','pipe:0','-af',fx,'-f','f32le','-'],x.astype('<f4').tobytes()),dtype='<f4').astype(float)
    y[:96]*=np.linspace(0,1,96)
    y[-288:]*=np.linspace(1,0,288)
    rms=np.sqrt(np.mean(y[:len(y)//960*960].reshape(-1,960)**2,axis=1))
    gain=db(-17.8)/np.sqrt(np.mean(rms[rms>np.max(rms)*.085]**2))
    y*=gain
    stop=start+len(y)
    print(i+1,cue['take'],round(start/hz,2),round(stop/hz,2),round(speed,3),round(20*np.log10(gain),2),flush=True)
    assert not seal or stop<end+.055*hz
    if stop>length or stop>end+.055*hz:
        print('LONG',i,round((stop-end)/hz,3))
        continue
    vo[start:stop]=y
    hold[max(0,round(start/480)-7):round(stop/480)+3]=1
    events.append(dict(id=clipid,sourceSHA256=row['sha256'],start48k=start,stop48k=stop,filter=fx,gain=gain))
    srt.append(f"{i+1}\n{timestamp(start)} --> {timestamp(stop)}\n{cue['caption']}\n")
music=np.frombuffer(run(['-i',str(src),'-af','aresample=48000','-ac','2','-f','f32le','-']),dtype='<f4').reshape(-1,2).astype(float)
sourceSamples=len(music)
assert 0<=length-sourceSamples<.12*hz
music=np.pad(music,((0,length-sourceSamples),(0,0)))
envelope=gaussian_filter1d(hold,sigma=10)
duck=np.interp(np.arange(length),np.arange(len(hold))*480,envelope)
music*=db(s['gainDb']+s['duckDb']*duck)[:,None]

def limit(x):
    return np.where(abs(x)>.63,np.sign(x)*(.63+.20*np.tanh((abs(x)-.63)/.20)),x)
mix=limit(music+vo[:,None])
if seal:
    dry=audio/'ASTRA_ZERO_001_narration_v002.wav'
    dest=audio/'ASTRA_ZERO_001_voiced_v002.m4a'
    assert not dest.exists() and not dry.exists()
    sf.write(dry,limit(vo),hz,subtype='PCM_24')
    run(['-n','-f','f32le','-ar','48000','-ac','2','-i','pipe:0','-metadata','title=Astra · 售货机测评 · 中文完整版','-metadata','comment=Qwen3-TTS Serena, 1.20x | Voxel Revolution by Kevin MacLeod (incompetech.com), CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ | full track, gain, ducking','-c:a','aac','-b:a','256k',str(dest)],mix.astype('<f4').tobytes())
    duration=float(sp.check_output(['ffprobe','-v','error','-select_streams','a','-show_entries','stream=duration','-of','csv=p=0',dest]))
    assert duration==s['clipSeconds']
    write(base/'provenance/music.json',dict(s,source_id='ASTRA_ZERO_001_MUSIC_001',master_duration=duration,decoded_music_samples=sourceSamples,tail_padding_samples=length-sourceSamples,temporary=False,aacSHA256=sha(dest),narrationSHA256=sha(dry),ffmpeg=sp.check_output(['ffmpeg','-version'],text=True).splitlines()[0],edits=events))
    write(base/'provenance/takes.json',clips)
    with (base/'data/zh-CN.srt').open('w') as file:file.write('\n'.join(srt))
else:
    sf.write(cache/'full/serena-dry-test.wav',limit(vo),hz)
    sf.write(cache/'full/serena-test.wav',mix,hz)
