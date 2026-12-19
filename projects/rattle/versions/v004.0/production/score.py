"""Offline score. Master on a 120 bpm grid, with upbeats for counting and a caesura for the eighth cheer."""
import numpy as np, soundfile as sf, subprocess as sp, hashlib, json, sys
from pathlib import Path
from scipy.ndimage import gaussian_filter1d
v=Path(__file__).resolve().parents[1]
cache=v.parents[3]/'.cache/rattle4'
dest=v.parents[1]/'sources/audio'
seal='--seal' in sys.argv
cfg=json.loads((v/'data/voice.json').read_text())
hz=48000
start=[0.12,3.5,6,8.5,11.75,14,16.25,18.5,21.25,23.75,27.25,29.5,32.75,34.5,39,40,43.25,46.5,49,51.5,54,55.75,59.25,62.25,64.5,66.25,69.25,72.75,78,83.25,86.5,87.5]
tempo=[1.16,1.18,1.15,1.14,1.15,1.07,1.14,1.12,1.14,1.15,1.16,1.05,1,1.15,1,1.14,1.19,1.14,1.11,1.14,1.12,1.12,1.12,1.16,1.12,1.13,1.17,1.16,1.14,1.13,1,1.04]
cuts={4:[(0.81,1.),(2.83,3.15)],5:[(1.73,2.02)],7:[(1.13,1.52)],10:[(1.61,1.98)],11:[(1.85,2.72),(2.75,2.86)],16:[(1.85,2.1)],26:[(1.94,2.21)],27:[(1.86,2.04)],29:[(.94,1.32)]}
length=91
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
    if i+1 in cuts:
        data,sr=sf.read(f)
        for l,r in reversed(cuts[i+1]):
            a,b=round(l*sr),round(r*sr)
            data[a-120:a]*=np.linspace(1,0,120)
            data[b:b+120]*=np.linspace(0,1,120)
            data=np.concatenate((data[:a],data[b:]))
        work=cache/(f.stem+'-timed.wav')
        sf.write(work,data,sr,subtype='PCM_24')
    else:work=f
    x=np.frombuffer(ff('-i',str(work),'-af',fx,'-f','f32le','-'),'<f4').astype(float)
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
for bar in range(45):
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
music*=np.interp(t,[0,.12,6,11.75,13.55,14,16,16.5,23.41,24,30,32.5,32.85,34.4,35.25,37.8,38.36,41,42.95,43.33,48.6,49,53.66,54,55.6,56,64.4,66.1,68.8,69.25,73,77.88,78.36,83,85.92,86.3,91],[.38,.8,.72,.9,.8,.13,.2,.92,.87,.72,.8,.96,.23,.25,.6,.35,0,0,.1,.84,.78,.66,.81,.13,.17,.8,1,.43,.34,.78,.86,.18,.78,.82,.7,0,0])[:,None]
for at in [3.45,5.93,8.47,11.41,14,16.23,18.44,21.25,23.7,27.18,29.46,32.7,34.47,43.19,46.44,48.94,53.97,55.72,59.21,62.18,64.44,66.24,69.19,72.72,77.96,79.81,83.22,86.45,87.48]:
    noise(sfx,at-.36,.036,.06,-.23,True,7)
    key(sfx,at,50,.047,.11,.12,1)
for at,k in [(2.84,81),(4.16,74),(5.47,81),(8.04,83),(11.2,74),(13.74,81),(14.73,57),(17.93,78),(20.91,74),(22.74,78),(24.72,78),(25.69,81),(26.42,83),(28.89,86),(31.73,88),(33.54,55),(34.58,74),(35.17,78),(36.54,83),(39.1,49),(39.19,43),(42.35,58),(47.63,74),(48.65,58),(52.56,81),(53.74,86),(58.45,81),(61.4,86),(63.8,88),(65.22,90),(71.49,78),(74.64,76),(76.04,78),(77.57,81),(82.06,85),(84.1,74),(85.1,78),(86.04,81),(86.69,50),(89.14,74),(90.04,74),(90.21,78),(90.39,81),(90.53,86)]:
    key(sfx,at,k,.044,.14 if at<89 else .23,.2,1)
for st,d,ct in [(11.95,.15,7),(17.46,.11,7),(30.16,.16,7),(36.53,.09,2),(39.02,.04,4),(43.42,.5,6),(53.41,.15,3),(56.28,.39,4),(62.36,.12,7),(75.93,.18,6)]:
    for i in range(ct):
        a=st+i*d
        key(sfx,a,[74,76,78,81,83,85,86][i],.035,.083,i*.16-.5,1)
        noise(sfx,a,.042,.009)
noise(sfx,39.11,.12,.095,.3,False,5)
noise(sfx,48.96-.66,.09,.11,-.32,True,4)
sf.write(cache/'dry.wav',dry,hz,subtype='PCM_24')
bed=music+sfx
mix=dry[:,None]+bed
mix=np.where(abs(mix)>.59,np.sign(mix)*(.59+.2*np.tanh((abs(mix)-.59)/.2)),mix)
sf.write(cache/'mix.wav',mix,hz,subtype='PCM_24')
if seal:
    for name,y in [('score',bed),('narration',dry)]:
        path=dest/('RATTLE_001_'+name+'_v004.wav')
        assert not path.exists()
        sf.write(path,y,hz,subtype='PCM_24')
    ff('-n','-i',str(cache/'mix.wav'),'-c:a','aac','-b:a','256k',str(dest/'RATTLE_001_mix_v004.m4a'))
    save(v/'provenance/takes.json',cue)
    save(v/'data/score.json',dict(cuts=cuts,seconds=length,tempoBPM=120,seed=319,voiceTempo=tempo,cue=start))
print([(x['start'],round(x['end'],2)) for x in cue])
