"""Offline score. Master on a 120 bpm grid, with upbeats for counting and a caesura for the eighth cheer."""
import numpy as np, soundfile as sf, subprocess as sp, hashlib, json, sys
from pathlib import Path
from scipy.ndimage import gaussian_filter1d
v=Path(__file__).resolve().parents[1]
cache=v.parents[3]/'.cache/rattle3'
dest=v.parents[1]/'sources/audio'
seal='--seal' in sys.argv
cfg=json.loads((v/'data/voice.json').read_text())
hz=48000
start=[.12,3.5,5.25,9.5,11.9,15.75,19.5,22.25,24,25.75,29.25,31.5,34,38.5,39.5,41.5,45.25,48.75,52,55.25,57,61,64,66]
tempo=[1.16,1.16,1.2,1.16,1.16,1.17,1.13,1.12,1.,1.14,1.06,1.08,1.15,1.,1.09,1.11,1.06,1.08,1.03,1.12,1.08,1.09,1.0,.95]
length=69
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
for bar in range(34):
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
music*=np.interp(t,[0,.12,5,9.4,12,15.7,16.6,17.5,21.9,22.25,25.7,29.25,34,37.2,37.9,41.4,41.55,48,52.0,55,57,61,64.9,65.72,69],[.4,.83,.75,.94,.8,.94,.1,.8,.71,1,.74,.85,.44,.4,0,0,.95,.77,1,.6,.77,.95,.8,0,0])[:,None]
for at in [3.45,5.2,7.46,9.48,11.88,15.69,17.44,22.17,24,25.74,29.22,31.43,33.98,41.49,45.2,48.72,52.98,55.2,57,60.95,65.96]:
    noise(sfx,at-.36,.039,.06,-.23,True,7)
    key(sfx,at,50,.047,.11,.12,1)
for at,k in [(2.88,81),(3.54,78),(4.10,85),(8.86,76),(9.01,81),(14.2,78),(14.44,86),(16.68,57),(20.5,71),(22.35,81),(26.77,74),(31.53,78),(34.08,74),(34.66,78),(36.04,83),(38.6,49),(38.69,43),(39.74,58),(42.65,76),(46.38,81),(48.44,86),(51.30,78),(52.99,81),(54.57,86),(56.85,83),(59.6,81),(60.27,86),(60.42,90),(64.07,78),(66.21,74),(67.12,81),(67.67,74),(67.81,78),(67.95,81),(68.09,86)]:
    key(sfx,at,k,.049,.145 if at<66 else .24,.2,1)
for st,d,ct in [(24.27,.15,7),(28.07,.19,6),(36.03,.09,2),(38.52,.04,4),(47.91,.15,3),(53.02,.14,7),(59.54,.15,6)]:
    for i in range(ct):
        a=st+i*d
        key(sfx,a,[74,76,78,81,83,85,86][i],.035,.083,i*.16-.5,1)
        noise(sfx,a,.042,.009)
noise(sfx,38.61,.12,.095,.3,False,5)
noise(sfx,41.46-.66,.09,.11,-.32,True,4)
sf.write(cache/'dry.wav',dry,hz,subtype='PCM_24')
bed=music+sfx
mix=dry[:,None]+bed
mix=np.where(abs(mix)>.59,np.sign(mix)*(.59+.2*np.tanh((abs(mix)-.59)/.2)),mix)
sf.write(cache/'mix.wav',mix,hz,subtype='PCM_24')
if seal:
    for name,y in [('score',bed),('narration',dry)]:
        path=dest/('RATTLE_001_'+name+'_v003.wav')
        assert not path.exists()
        sf.write(path,y,hz,subtype='PCM_24')
    ff('-n','-i',str(cache/'mix.wav'),'-c:a','aac','-b:a','256k',str(dest/'RATTLE_001_mix_v003.m4a'))
    save(v/'provenance/takes.json',cue)
    save(v/'data/score.json',dict(seconds=length,tempoBPM=120,seed=319,voiceTempo=tempo,cue=start))
print([(x['start'],round(x['end'],2)) for x in cue])
