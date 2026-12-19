"""Offline score. Master on a 120 bpm grid, with upbeats for counting and a caesura for the empty list."""
import numpy as np, soundfile as sf, subprocess as sp, hashlib, json, sys
from pathlib import Path
from scipy.ndimage import gaussian_filter1d
v=Path(__file__).resolve().parents[1]
cache=v.parents[3]/'.cache/rattle'
dest=v.parents[1]/'sources/audio'
seal='--seal' in sys.argv
cfg=json.loads((v/'data/voice.json').read_text())
hz=48000
start=[.18,4.5,6.25,10.5,13.25,18.25,20.75,25.25,28.5,33,36.75,41.5,44,46.25,48.75,51.75]
tempo=[1.16,1.12,1.16,1.17,1.15,1.11,1.13,.98,1.16,1.18,1.18,1.02,1.02,1.10,1.08,1.06]
length=55
n=hz*length
dry=np.zeros(n)
cue=[]
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def save(f,data):
    with f.open('x') as w:w.write(json.dumps(data,ensure_ascii=False,indent=2)+'\n')
def ff(*args):return sp.check_output(['ffmpeg','-v','error','-nostdin',*args])
for i,line in enumerate(cfg['lines']):
    f=cache/'takes'/(line['take']+'.wav')
    row=json.loads(f.with_suffix('.json').read_text())
    assert sha(f)==row['sha256'] and all(row[k]==line[k] for k in line) and row['revision']==cfg['revision']
    fx=f'aresample=48000,atempo={tempo[i]},highpass=f=82,equalizer=f=3400:t=q:w=1.2:g=-1.25'
    x=np.frombuffer(ff('-i',str(f),'-af',fx,'-f','f32le','-'),'<f4').astype(float)
    x[:120]*=np.linspace(0,1,120);x[-300:]*=np.linspace(1,0,300)
    rms=np.sqrt(np.mean(x[:len(x)//960*960].reshape(-1,960)**2,1))
    gain=0.116/np.sqrt(np.mean(rms[rms>.085*rms.max()]**2))
    a=round(hz*start[i]);b=a+len(x)
    assert b<=round(hz*(start+[length])[i+1]),(i,b/hz)
    dry[a:b]=gain*x
    cue.append(dict(row,start=start[i],end=b/hz,fx=fx,gain=gain))
    if seal:
        with (dest/f.name).open('xb') as h:h.write(f.read_bytes())
music=np.zeros((n,2));sfx=np.zeros_like(music)
rng=np.random.default_rng(319)
def add(track,t,x,p=0):
    a=round(t*hz);b=min(n,a+len(x))
    track[a:b]+=x[:b-a,None]*np.sqrt([1-p,1+p])
def key(track,t,note,vol,dec=.15,p=0,kind=0):
    x=np.arange(int(hz*dec*6))/hz;f=440*2**((note-69)/12)
    a=2*np.pi*f*x
    tone=np.sin(a+.48*np.exp(-68*x)*np.sin(2*a))+.31*np.sin(2.005*a)*np.exp(-x*8)+.095*np.sin(3.97*a)*np.exp(-x*14)
    if kind: tone=np.sin(a)+.23*np.sin(3.9*a)*np.exp(-32*x)+.12*np.sin(7.22*a)*np.exp(-45*x)
    add(track,t,vol*tone*np.exp(-x/dec)*(1-np.exp(-x*420)),p)
def noise(track,t,vol,dec,p=0,rise=False,smooth=2):
    x=np.arange(int(dec*6*hz))/hz;y=gaussian_filter1d(rng.normal(size=len(x)),smooth)
    z=y*np.exp(-x/dec)*vol
    add(track,t,z[::-1] if rise else z,p)
# Warm plucked electric piano, wood percussion, soft mono kick, a five-note answer.
chords=[(38,[57,61,64,66,69]),(42,[57,61,64,68,73]),(35,[54,57,61,62,66]),(31,[54,57,59,62,66]),(40,[55,59,62,66,69]),(33,[55,59,61,64,69])]
for bar in range(27):
    r,c=chords[[0,1,2,3,4,5,3,5][bar%8]]
    at=bar*2
    for j in [0,1.5,2.5,3.25]:
        key(music,at+.50*j,r+(12 if j==1.5 else 0),.05 if j==0 else .027,.19)
    for j,k in enumerate(c[:4]):
        key(music,at+.011*j,k,.014,.54,(-1)**j*.44)
    for j in range(8):
        t=at+j*.25+.014*(j%2)
        if j in (0,4,7):
            x=np.arange(12000)/hz
            add(music,t,.076*np.sin(2*np.pi*(51*x+2*(1-np.exp(-32*x))))*np.exp(-18*x))
        if j in (2,6):noise(music,t,.048,.033,.19,smooth=1.3);key(music,t,64,.018,.035,.2,1)
        if j%2:noise(music,t,.017,.021,-.25,smooth=.55)
        if j in ([1,3,4,6] if bar%2 else [0,3,5]):
            k=c[([4,1,3,2,4,2,1,0][j]+bar%3)%5]+12
            key(music,t,k,.018,.126,.38*np.sin(t),1);key(music,t+.375,k,.006,.1,-.32,1)
t=np.arange(n)/hz
music*=np.interp(t,[0,.16,10,10.55,12,13,23.1,23.8,25,32,33,41.5,42.55,45.5,46,52.9,53.6,55],[.4,.8,.87,.21,.25,1,.9,.22,.95,.85,.36,.45,0,0,.76,.78,.16,0])[:,None]
for at in [4.45,10.48,13.16,18.15,23.45,25.17,28.46,32.9,46.23,51.65]:
    noise(sfx,at-.36,.033,.06,-.23,True,7)
    key(sfx,at,50,.046,.11,.12,1)
for at,k in [(3.66,81),(4.64,78),(8.62,78),(9.01,85),(16.54,76),(17.02,81),(24.13,57),(36.12,83),(36.22,88),(40.72,83),(40.82,88),(43.48,90),(46.95,71),(48.26,76),(51,81),(52.95,57),(53.12,50),(53.82,74),(53.96,78),(54.1,81),(54.24,86)]:
    key(sfx,at,k,.045,.14 if at<53 else .24,.2,1)
for at,k in [(26.02,78),(26.4,74),(26.7,78),(27.07,76),(33.07,74),(33.72,76),(34.36,78),(35.14,78),(38.3,74),(39.1,76),(39.82,78),(49.1,78),(49.35,74),(49.6,78),(49.85,76)]:
    key(sfx,at,k,.043,.075,np.sin(at)*.5,1);noise(sfx,at,.036,.008)
for at in [37.28,42.23,42.42,42.61]:noise(sfx,at,.075,.058,.3,False,4)
bed=music+sfx
mix=dry[:,None]+bed
mix=np.where(abs(mix)>.59,np.sign(mix)*(.59+.2*np.tanh((abs(mix)-.59)/.2)),mix)
sf.write(cache/'mix.wav',mix,hz,subtype='PCM_24')
if seal:
    for name,y in [('score',bed),('narration',dry)]:
        path=dest/('RATTLE_001_'+name+'_v001.wav')
        assert not path.exists()
        sf.write(path,y,hz,subtype='PCM_24')
    ff('-n','-i',str(cache/'mix.wav'),'-c:a','aac','-b:a','256k',str(dest/'RATTLE_001_mix_v001.m4a'))
    save(v/'provenance/takes.json',cue)
    save(v/'data/timeline.json',dict(seconds=length,tempoBPM=120,seed=319,voiceTempo=tempo,cue=start))
print([(x['start'],round(x['end'],2)) for x in cue])
