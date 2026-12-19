"""Summer miniature. All times relative to frame 1, all instruments procedural."""
from pathlib import Path
import sys, json
import numpy as np
from scipy.signal import butter,sosfilt
import soundfile as sf
S=48000
rng=np.random.default_rng(286)
master=np.zeros((int(S*160),2))
clock=lambda d:np.arange(round(S*d))/S
sin=lambda phase:np.sin(2*np.pi*phase)
def place(start,x,pan=0):
    offset=round(start*S)
    if offset>=len(master):return
    gain=np.sqrt(np.stack([1-np.asarray(pan),1+np.asarray(pan)],axis=-1))
    n=min(len(x),len(master)-offset)
    master[offset:offset+n]+=(x[:,None]*gain)[:n]
def pluck(at,key,vol,d=.38,pan=0,tone=0):
    t=clock(d);f=440*2**((key-69)/12)
    h=t*f+.013*(1-np.exp(-t*140))
    x=sin(h)+.32*sin(2.001*h)*np.exp(-8*t)+.16*sin((3.007+tone*1.02)*h)*np.exp(-20*t)+.093*sin(5.02*h)*np.exp(-33*t)
    x*=vol*(1-np.exp(-t*640))*np.exp(-5*t/d)*np.minimum(1,(d-t)*60)
    place(at,x,pan);place(at+.083,x*.13,-pan)
def air(at,d,lo,hi,vol,pan=0,power=1):
    t=clock(d)
    y=sosfilt(butter(2,[lo,hi],fs=S,btype='bandpass',output='sos'),rng.normal(size=len(t)))
    place(at,y*(vol/np.std(y))*np.sin(np.pi*t/d)**power,pan)
def tick(at,f,v,pan=0,d=.11):
    t=clock(d);place(at,v*sin(f*t+f*.009*(1-np.exp(-80*t)))*np.exp(-7*t/d)*np.minimum(1,t*1000),pan)
    air(at,.024,1600,6800,v*.15,pan)

folder=Path(sys.argv[1])
board=json.loads((Path(__file__).resolve().parents[1]/'data/storyboard.json').read_text())['shots']
def at(n,t=0):
    a=board[n-1];return (a['start_frame']+(a['end_frame']-a['start_frame'])*t)/30
def cue(n,j=0):return board[n-1]['cues'][j]['start']/30
def chordpad(at,key,vol,d,pan,brass=False):
    t=clock(d);hz=440*2**((key-69)/12)
    env=np.minimum(t/.19,1)*np.minimum(1,(d-t)/.275)**2
    for j in [-1,1]:
        p=hz*t*(1+j*.0019)+.026*sin(t*4.7+j)
        x=sin(p)+.48*sin(2*p)+.21*sin(3*p)+.11*sin(4*p)+.061*sin(5*p)
        if brass:x+=.17*sin(6*p)+.093*sin(7*p)
        place(at,vol*x*env*.55,pan+j*.19)
def call(a,keys,gap,vol=.043):
    for j,k in enumerate(keys):pluck(a+j*gap,k,vol,.48,(-1)**j*.27,1)
def quiet(start,end):
    a=round(S*start);b=round(S*end)
    master[a-3360:a]*=np.linspace(1,0,3360)[:,None];master[a:b]*=0
    master[b:b+2000]*=np.linspace(0,1,2000)[:,None]
def train(start,d):
    t=clock(d)
    air(start,d,50,405,.024,np.linspace(-.77,.77,len(t)))
    air(start,d,680,4610,.008,np.linspace(-.56,.72,len(t)))
    place(start,.016*(sin(t*162-10*t*t/d)+.3*sin(t*458-22*t*t/d))*np.sin(np.pi*t/d),np.linspace(-.58,.58,len(t)))
    for j in range(int(d/.302)):
        tick(start+.3*j,131,.033,d=.147);tick(start+.3*j+.069,157,.02,d=.11)
def birds(a):
    for i in [0,.164,.51]:
        t=clock(.124)
        place(a+i,.009*sin(2160*t+6900*t*t-39700*t**3)*np.sin(np.pi*t/.124)**2,-.57)
# Original theme. Light four-beat pick-ups, walking bass, pizzicato and a brushed backbeat.
prog=[(41,[57,60,65,67]),(38,[53,57,60,64]),(34,[53,57,62,65]),(36,[55,58,62,65]),(33,[52,55,60,64]),(43,[53,58,62,65]),(36,[52,58,62,67]),(41,[53,57,62,67])]
for n,m,bpm,seq,mode in [(1,6,130,[0,1,2,3],0),(6,19,136,[0,1,2,3,0,4,5,6],1),(19,25,116,[1,4,5,3],2),(25,31,128,[0,2,4,3],3),(31,40,143,[0,4,2,6,1,4,5,3],4),(48,55,118,[1,5,3,0,2,4,5,6],5)]:
    dt=60/bpm
    for b in range(int((at(m)-at(n))/dt)):
        a=at(n)+b*dt
        bar=b//4;beat=b%4;root,ch=prog[seq[bar%len(seq)]]
        if mode==5 and b<4:continue
        pluck(a,root+[0,12,7,12][beat],.049 if beat%2==0 else .019,.45,-.09)
        if beat%2==0:tick(a,75,.056,d=.208)
        elif mode!=2:air(a,.109,1320,6080,.008,.26)
        if mode not in (2,5) or beat==1:air(a+dt*.52,.061,5800,9700,.006,-.4)
        if mode in [0,1,4] or beat%2:
            for k,q in enumerate(ch[::1 if beat%2==0 else -1]):
                pluck(a+.49*dt+k*.012,q,.015,.417 if mode==4 else .276,(-1)**beat*.47)
        if mode in (2,5):
            pluck(a+.01,ch[beat]+12,.018,.729,.34,1)
            if beat==0:chordpad(a,ch[1],.013,1.67,-.32)
        if mode==3:
            tick(a+.014,536 if beat%2 else 726,.039,d=.081)
        if mode==4 and beat==0:
            for j,q in enumerate(ch[:3]):chordpad(a,q,.012,1.8,(-1)**j*.45)
        if bar%2==0 and beat==0:
            for i,q in enumerate([ch[2],ch[3],ch[1],ch[0]]):pluck(a+[0,.49,1.48,2][i]*dt,q+12,.024,.47,.29,1)
for a,b in [(6.96,8.12),(at(18)-.05,at(19)),(at(23,.39),at(24,.03)),(at(24,.44),at(25)),(at(29,.22),at(30)),(at(30,.485),at(31)),(at(36),at(38)),(at(39),at(48,.58)),(at(53),at(55))]:quiet(a,b)
# A mock-heroic reprise in F with spreading inner voices, broad six-note figures and a hard stop.
for start,stop,dt,gain in [(at(55),at(62)-.03,.481,1),(at(64),at(69)-.065,.45,.87)]:
    for j in range(10):
        a=start+4*dt*j
        if a>=stop-.3:break
        root,ch=prog[[1,2,0,3,5,6,7,0,4,0][j]]
        if a+4*dt>=stop-.3:root,ch=prog[0]
        d=min(4*dt+.28,stop+.08-a)
        for k,q in enumerate([root-12,root,*ch[:3],ch[2]+12]):
            chordpad(a,q,gain*[.018,.041,.017,.021,.018,.011][k],d,(-1)**k*.54,k in [1,3])
        for i in range(8):
            if a+i*dt*.5<stop:
                pluck(a+i*.5*dt,ch[[0,1,2,3,2,1,0,2][i]]+12,.019,.71,(-1)**i*.39)
        tick(a,57,.103,d=.56)
        if j%2==0:air(a,.87,2800,8900,.006,0,.46)
    quiet(stop,min(159.9,stop+.85))
# Time-coded sound effects and acoustic negative space.
train(.025,1.77);birds(1.94)
for i in range(6):
    a=at(2)+.088*i;air(a,.145,670,7200,.024,(-1)**i*.38);tick(a+.08,330-26*i,.056)
for a in [at(2,.627),at(2,.86),at(5,.835),at(6,.26),at(7,.27),at(25,.117),at(26,.356),at(48,.37),at(54,.61)]:tick(a,163,.092,d=.164)
for n in (3,11,31,33,34,38,55,57,61,64):
    a=at(n);air(a-.114,.671,160,1630,.019,-.135);air(a,.41,1800,7090,.006,.23)
for n in [3,6,11,16,21,26,32,33,57,58,59,60,61]:
    call(at(n,.35),[72,77,81,84],.075,.038)
for i in range(3):
    pluck(at(4,.091+i*.359),[72,76,79][i],.069,.32,-.44+i*.44,1)
    tick(at(5,.41+i*.082),282-i*54,.088)
    air(at(8,.145+i*.068),.159,860,4800,.019,.18)
air(at(5,.54),.39,370,3800,.021)
call(at(5,.75),[72,77,81,84],.067,.049)
for i in range(9):
    tick(at(6,.17+.039*i),399+43*i,.052)
    pluck(at(10,.13+i*.068),[65,67,69,72,74,77,79,81,84][i],.051,.313,-.6+i*.14)
    for n in [48,50,51]:tick(at(n,.059+.087*i),302+38*i,.047,pan=i*.117-.468)
for n,d in [(11,2.1),(12,2.6),(14,1.42),(15,1.32),(27,1.861),(31,2.88),(33,2.31),(40,1.92),(47,2.32),(55,1.81),(57,2.3),(65,1.64),(67,1.48)]:train(at(n),d)
for n in [13,27,68]:
    for x in [.23,.49]:tick(at(n,x),136,.12,d=.152)
for n in [16,56]:
    pluck(at(n,.498),88,.056,.39);tick(at(n,.52),162,.131,d=.202)
for n in [19,20]:
    for k in range(12):tick(at(n,.018+.073*k),530 if k%2 else 970,.045,d=.046)
for n in [21,35]:
    for k in range(12):pluck(at(n,.02+.036*k),[81,86,88,91][k%4],.018,.229,(-1)**k*.46)
birds(at(22));birds(at(51,.685))
for k in range(3):tick(at(23,.54+.104*k),187,.09)
a=at(24,.445);t=clock(.261)
place(a,.043*sin(389*t+2700*t*t)*np.sin(t*np.pi/.261)**2,.352)
for n in [25,28,52]:
    for k in range(15):tick(at(n,.052+k*.043),410+k*13,.042,pan=(k%5-2)*.125,d=.051)
tick(cue(29,1),78,.238,d=.412);air(cue(29,1),.132,750,7560,.035)
pluck(cue(29,1)+.191,45,.084,.568)
tick(at(36,.43),202,.098);air(at(36,.443),.219,880,3730,.013)
t=clock(.177);place(at(37,.729),.061*sin(450*t+1917*t*t)*np.sin(t*np.pi/.177)**2,.1)
for i in [-1,1]:air(at(39)-.356,.917,63,1404,.025,i*.61)
a=at(41)-.117
for j in range(2):
    call(a+j*.396,[83,88,90],.079,.052);tick(a+j*.4,113,.072,d=.177)
for i in [0,1]:pluck(at(47)+i*.127,85,.062,.259)
for n in (42,44,46,47,51):
    pluck(at(n,.62),96,.023,.366,-.57);tick(at(n,.63),692,.034)
for n in (40,42,47,53,62):air(at(n),at(n+1)-at(n),230,2400,.00162,-.2)
tick(at(48,.13),129,.099,d=.226)
air(at(49,.56),1.038,1407,7811,.006)
call(at(54,.057),[86,81],.059,.043);air(at(54,.27),.485,167,1803,.022)
tick(at(63,.05),80,.106,d=.407);pluck(at(63,.09),65,.041,.648)
for i in range(2):
    air(at(68,.605)+i*.19,.124,970,7200,.033,(-1)**i*.39,.53)
    tick(at(68,.605)+i*.19,415,.068)
for j,key in enumerate([81,77]):
    pluck(at(69)+.105+j*.265,key,.089,1.16,.061,1)
# Leave the voice in the centre. Light cab reflections on the two announcements.
dry,sr=sf.read(folder/'dry.wav');assert sr==S and len(dry)==len(master)
for n in [47,69]:
    for t,p in [(.035,-.35),(.081,.39),(.141,-.46)]:
        place(at(n)+t,dry[round(at(n)*S):round(min(160,at(n)+4)*S)]*.072,p)
place(0,dry);place(.027,dry*.037,-.47);place(.046,dry*.029,.62)
master[:911]*=np.linspace(0,1,911)[:,None]
master[-10900:]*=np.linspace(1,0,10900)[:,None]
sf.write(folder/'score.wav',.903*np.tanh(master*1.212),S,'PCM_24')
