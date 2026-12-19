"""Summer miniature. All times relative to frame 1, all instruments procedural."""
from pathlib import Path
import sys, subprocess
import numpy as np
from scipy.signal import butter,sosfilt
import soundfile as sf
S=48000
rng=np.random.default_rng(286)
master=np.zeros((int(S*13.5),2))
clock=lambda d:np.arange(round(S*d))/S
sin=lambda phase:np.sin(2*np.pi*phase)
def place(start,x,pan=0):
    offset=round(start*S)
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
# Six bars of bouncing sixths with a full musical rest before the reply.
for bar,(root,chord) in enumerate([(41,[57,60,65,67]),(38,[53,57,60,64]),(34,[53,57,62,65]),(36,[55,58,62,65]),(41,[57,60,62,67]),(36,[55,60,64,70]),(41,[57,60,65,69])]):
    base=bar*2+.04
    for beat in range(4):
        b=base+beat*.5
        if b>10.26 and b<12:continue
        if b>13.1:continue
        pluck(b,root+[0,12,7,12][beat],.059 if beat%2==0 else .024,.43,-.06)
        if beat%2==0:tick(b,63,.065,d=.21)
        else:air(b,.105,1250,6200,.011,.1)
        air(b+.25,.072,5600,10300,.007,-.36)
        if b<10 or b>=12:
            for j,key in enumerate(chord if beat%2==0 else chord[::-1]):
                pluck(b+.241+j*.011,key,.019,.34 if beat%2 else .22,(-1)**beat*.42)
for at,k in [(0,77),(.24,81),(.75,79),(1,72),(2.5,69),(2.75,72),(3.7,76),(3.95,77),(4.75,69),(5,72),(5.25,74),(6.46,72),(6.57,77),(6.68,81),(6.79,84),(7.78,86),(8,84),(12.54,72),(12.7,77),(12.86,81),(13.02,84)]:
    pluck(at+.02,k,.039 if at<12 else .065,.57,.29,1)
# Air rush, rails, two distant swifts.
t=clock(2.87)
air(0,2.87,50,440,.032,np.linspace(-.85,.85,len(t)))
air(0,2.64,850,4800,.012,np.linspace(-.85,.85,round(2.64*S)))
place(0,.019*(sin(t*176-6*t*t)+.45*sin(t*538-18*t*t))*np.sin(np.pi*t/2.87),np.linspace(-.6,.6,len(t)))
for i in range(7):
    tick(.16+.322*i,105,.035,d=.15);tick(.235+.322*i,111,.025,d=.14)
for at in (2.72,2.92,3.68):
    t=clock(.133);place(at,.011*sin(2250*t+6700*t*t-33800*t**3)*np.sin(np.pi*t/.133)**2,-.63)
air(2,2.3,340,2900,.003)
# Folds, fingertip, zoom, sign, three places.
for i in range(5):
    a=4.023+i*.134
    air(a,.208,610,6100,.021,(-1)**i*.36,.59);tick(a+.109,320-i*35,.06)
for a in (5.13,5.48):
    air(a,.15,900,4700,.017);tick(a+.115,149,.068)
air(5.81,.98,130,1300,.026,.09,2);air(6,.85,1750,8200,.012,-.3)
for i in range(5):tick(6.64+i*.061,280+i*32,.051,pan=-.5+i*.25)
for i,a in enumerate([8.73,9.37,10]):
    pluck(a,[72,76,79][i],.065,.32,i*.56-.56,1)
    tick(a,380+i*50,.06,i*.56-.56)
air(9.8,2.32,200,3200,.0018)
air(11.52,.52,500,3300,.011,.27)
for i,a in enumerate([12.08,12.25,12.42]):
    tick(a,290-i*55,.105,.53-i*.53,.18)
    air(a,.093,1210,3800,.014)
air(12.51,.31,460,3800,.025,.22)
tick(12.81,132,.131,.2,.21);tick(12.84,730,.065,.23)
for a in (12.9,12.96):pluck(a,89 if a<12.95 else 93,.027,.49,.25,1)
master[:1300]*=np.linspace(0,1,1300)[:,None]
master[-8500:]*=np.linspace(1,0,8500)[:,None]
# Control local voice dynamics before mixing over score.
folder=Path(sys.argv[1])
for i,(at,tempo) in enumerate([(0.012,1),(4,1.18),(6.09,.91),(8.5,1),(11.03,1)]):
    raw=subprocess.check_output(['ffmpeg','-v','error','-i',str(folder/f'line{i}.wav'),'-af',f'highpass=f=85,atempo={tempo}','-ar',str(S),'-ac','1','-f','f32le','-'])
    x=np.frombuffer(raw,dtype='<f4').astype(float)
    x=.63*np.tanh(.15*x/np.std(x)/.63)
    x[:960]*=np.linspace(0,1,960);x[-1640:]*=np.linspace(1,0,1640)
    place(at,x);place(at+.028,x*.043,-.63);place(at+.045,x*.032,.66)
    print('line',i,at,at+len(x)/S,round(x.std(),3))
master=.9*np.tanh(master*1.21)
sf.write(sys.argv[2],master,S,'PCM_24')
