"""Score and speed ramps for BV1T54y1F7YQ, independent of the earlier music.

The integer 'beat' on the rig is a stable action identifier. A pulse is an
actual quarter note of this recording. Moving from one to the other is an
explicit music edit. Drum anchors and camera easing have separate clocks.
"""
from pathlib import Path
import hashlib, json, math, subprocess
import numpy as np
import scipy, scipy.signal as ss

V=Path(__file__).resolve().parents[1]
read=lambda p:json.loads(p.read_text())
m=read(V/'manifest.json')
a=V.parents[1]/m['inputs']['audio']['path']
sha=hashlib.sha256(a.read_bytes()).hexdigest()
assert sha==m['inputs']['audio']['sha256']=='907c858fe988ef9ad33a4a0172f4db9d38fa2ecb138dbcf4f2ffd098373704c3'
fps=60; rate=24000; hop=60; hz=rate//hop
frames=m['settings']['target_frames']
assert frames==math.ceil(4289526*fps/44100)==5837
x=np.frombuffer(subprocess.check_output(['ffmpeg','-v','error','-i',str(a),'-ac','1','-ar',str(rate),'-f','f32le','-']),'<f4')
assert abs(len(x)/rate-4289526/44100)<.001
s=np.abs(np.fft.rfft(np.lib.stride_tricks.sliding_window_view(np.pad(x,512),1024)[::hop]*np.hanning(1024),axis=1)).astype('f')
bass=s[:,1:6].sum(axis=1)
kick=np.pad(np.maximum(0,bass[8:]-bass[:-8]),(4,4))
flux=np.r_[0,np.maximum(0,np.diff(np.log1p(s[:,10:]*3),axis=0)).sum(axis=1)]
# Bass hits are syncopated here. Snare transients recur every 1.6 seconds.
# Check that periodicity, the beat and its subdivision across separate phrases.
corr=ss.correlate(flux-flux.mean(),flux-flux.mean())[len(flux)-1:]
corr/=corr[0]
lag=int(565+np.argmax(corr[565:714]))
bpm=round(4*60*hz/lag)
assert bpm==150 and corr[lag]>.50 and corr[lag//4]>.45 and corr[lag//8]>.50
period=60/bpm
lag64=int(lag*16-36+np.argmax(corr[lag*16-36:lag*16+37]))
assert abs(lag64-64*period*hz)<=2
phase=int(np.argmax(np.bincount(np.arange(len(flux))%(lag//4),weights=flux)))
# Pulse 0 lands on the first guitar strike, after the intact reverse swell.
first=round(2.49*hz)
down=first-6+int(np.argmax(flux[first-6:first+7]))
zero=(round((down-phase)/(lag//4))*(lag//4)+phase)/hz
assert abs(zero-2.4875)<.009
def at(p):
    grid=zero+period*p
    i=round(grid*hz)
    assert 18<i<len(flux)-25,(p,i)
    j=i-8+int(np.argmax(flux[i-8:i+9]))
    peak=float(kick[i-5:i+22].max())
    high=float(flux[j]); local=max(.1,float(np.median(flux[i-18:i+19])))
    if high>=32 and high/local>1.25:kind='percussion'
    elif peak>=92:kind='bass'
    elif high>8 and high/local>1.20:kind='soft-onset'
    else:kind='meter'
    if kind=='meter' or (kind=='bass' and high/local<1.2):j=i
    t=j/hz
    return dict(pulse=float(p),time=t,frame=math.floor(t*fps+.5),grid=round(grid,6),
                bass=round(peak,2),flux=round(high,2),anchor=kind,relative_flux=round(high/local,2))
# Guitar pickup, kit entrance, booms. The 27-engine preheat follows two
# whistle calls. The bank stays visible across the air gap before pulse 164.
P={
 0:0,7:11,8:12,9:12.5,10:13,11:13.5,12:14,13:14.5,14:16,15:17,
 20:20,27:27.5,28:32,29:33.5,
 30:35,31:36,34:37,35:38,38:40,39:41,44:44,45:45,50:46,52:47.25,
 54:48,56:49.5,58:50.5,59:51,60:52,61:52.5,
 62:53,63:54,64:55,65:56,66:56.5,72:62.5,73:63.5,74:63.75,75:64.75,
 76:65.5,77:66.25,78:67,79:68.5,80:70,81:71,82:72,84:73.5,85:74,
 86:74.5,87:75,88:75.5,89:77,90:78,
 92:80,93:81,94:82,96:83.5,98:84,99:84.25,100:85,102:87,103:88,104:88.75,
 110:95,111:96,112:98,113:99,114:101,120:107,121:108.5,122:109,
 124:110,126:112,128:114,129:115,130:116,131:116.25,132:117,134:118.5,136:119.5,
 137:120,140:123,141:125,142:126,149:134,150:136,152:138,153:139,154:140,
 155:141,157:143,159:146,161:148.5,162:150,163:151,164:152,165:153,166:154,
 167:155,169:157,171:159,173:162,174:164,175:165.5,176:167,177:168,178:169,
 179:170.5,180:171,182:172,184:174,185:175.5,186:176,187:176.75,193:184,
 194:185,195:186,196:187,197:188,198:189,200:190.5,202:192,204:194,206:196,
 207:197,210:198,211:199,218:202,221:205,222:206,224:209,227:211,228:212,
 229:214,230:221,232:223,233:224,235:225.5,238:228,240:230,241:232,242:234}
Q={(7,2):11.5,(13,2):15,(72,2):63,(74,2):64,(75,2):65,(76,2):66,(77,2):66.5,
   (99,2):84.5,(110,1):95.5,(113,2):100,(120,2):108,(131,1):116.5,(140,2):124,
   (149,1):135,(153,1):139.5,(161,1):149,(173,1):162.5,(173,2):163,(180,3):171.25,
   (184,3):175,(193,2):184.5}
keys=sorted(P)
def pos(i):
    return round(float(np.interp(i,keys,[P[j] for j in keys])),6)
# Unused rig indices subdivide the motion between named events. Do not
# mistake interpolated movement for another detected drum attack.
def keyframe(i):
    if i in P:return dict(id=i,**at(P[i]))
    t=float(np.interp(i,keys,[anchors[j]['time'] for j in keys]))
    return dict(id=i,pulse=pos(i),time=round(t,7),frame=math.floor(t*fps+.5),anchor='interpolation')
anchors={j:at(P[j]) for j in keys}
beats=[keyframe(i) for i in range(243)]
for b,c in zip(beats,beats[1:]):assert b['frame']<c['frame'],(b,c)
transients=[dict(beat=i,quarter=q,**at(p)) for (i,q),p in Q.items()]
for row in transients:
    j=row['beat']
    assert beats[j]['frame']<row['frame']<beats[j+1]['frame'],(j,row)
def anchor(i,q=0):return at(Q[(i,q)]) if q else beats[i]
pulses=[at(i) for i in range(-6,237)]
accents=[at(k/4) for k in range(-24,948)]
accents=[r for r in accents if r['anchor']!='meter' and r['flux']>26]
events=[]
for row in (V/'production/cuts.txt').read_text().splitlines():
    if not row:continue
    key,scene,note=row.split(' ',2);key=int(key)
    b=beats[key] if key>=0 else dict(time=0,frame=0,pulse=None,anchor='start')
    t=b['time'];f=b['frame']
    events.append(dict(beat=key,scene=scene,event=note,pulse=b['pulse'],source=b['anchor'],seconds=t,frame=f,
                       quantization_ms=round((f/fps-t)*1000,3)))
for i,e in enumerate(events):
    e['end_frame']=events[i+1]['frame'] if i+1<len(events) else frames
    assert e['end_frame']-e['frame']>=22,e
assert len(events)==58 and max(abs(e['quantization_ms']) for e in events)<=8.334
env=[]
for i in range(frames):
    j=min(len(flux)-1,round(i*hz/fps))
    env.append([round(float(min(1,np.mean(bass[j:j+13])/465)),4),round(float(min(1,flux[j:j+13].max()/154)),4)])
data=dict(fps=fps,source_sha256=sha,analysis_rate=rate,hop=hop,window=1024,analysis_to_audio_offset_seconds=0,
 audio_to_video_offset_seconds=0,tool=dict(numpy=np.__version__,scipy=scipy.__version__),bpm=bpm,
 four_beat_lag=lag,lag64=lag64,phase_seconds=round(zero,7),estimated_bpm=round(64*60*hz/lag64,5),
 meter_checks={str(n):round(float(corr[n]),4) for n in [lag//8,lag//4,lag//2,lag]},
 key_definition="beat/id indexes rig cues, pulse is a musical quarter, quarter selects a separate action accent within a cue",
 beats=beats,pulses=pulses,attacks=accents,transients=transients,events=events,envelope=env)
def core(key,opening,extra,closing,q,rush):
    sc=next(e for e in events if e['beat']==key)
    # Choreographic durations are in 1/30 s. Quantize cue endpoints from audio.
    extra*=2; rush*=2
    start=anchor(opening)['frame']+extra
    cue=anchor(closing,q);stop=cue['frame']-rush
    assert sc['frame']<=start<stop<cue['frame']<sc['end_frame'] and stop-start>=128,(key,stop-start)
    return dict(beat=key,subject=sc['scene'],first_frame=start,end_exclusive=stop,hold_frames=stop-start,
                hold_seconds=round((stop-start)/fps,4),acceleration_frames=rush,
                closing_frame=cue['frame'],closing_cue_s=cue['time'],closing_beat=closing,closing_quarter=q)
table=[
 core(-1,0,6,7,2,10),core(20,20,8,27,0,6),core(65,66,0,72,2,6),
 core(103,104,0,110,1,8),core(114,114,7,120,2,6),core(142,142,8,149,1,8),
 core(154,154,14,161,1,8),core(166,166,10,173,0,7),core(186,187,0,193,2,9)]
# Each shot's travel is a positive linear term plus integrated, compact
# acceleration pulses. Their sum advances exactly once. The animation driver
# evaluates the continuous function at every shutter sample. Chapter progress,
# sound, text, HUD and rig contacts never pass through this curve.
focus={8:12,14:15,28:29,30:31,34:35,38:39,44:45,50:52,54:56,59:60,
       62:64,73:76,78:79,80:81,82:84,88:89,92:93,94:96,100:102,
       112:113,121:122,126:128,129:130,132:134,137:140,150:152,174:175,
       176:177,178:179,182:184,194:195,196:197,198:200,206:207,210:211,
       218:221,222:223,224:228,229:230,230:232,238:240}
held={r['beat']:r for r in table}
def shape(e):
    i=e['beat']; begin=e['frame']; end=e['end_frame']; n=end-begin
    if i in held:
        w=held[i]; a=w['first_frame']; b=w['end_exclusive']; z=w['closing_frame']
        # Resolved details have very low residual motion. Fast return has
        # one unbroken deceleration and the whip cuts on the next drum.
        onset=begin if i!=-1 else beats[0]['frame']-40
        return 'assembly',[[onset,a,.25],[b,z,.24],[max(z,end-16),end,.18]]
    if 162<=i<=165:
        return 'match',[[begin,begin+6,.30],[end-12,end,.34]]
    f=beats[focus[i]]['frame'] if i in focus else begin+n//2
    f=min(end-8,max(begin+8,f))
    if i in [28,78,174]:
        return 'ignition',[[begin,begin+10,.22],[f-14,f+2,.34],[end-12,end,.29]]
    if i in [8,14,38,62,94,100,150,229,230,238]:
        return 'reveal',[[begin,min(f,begin+26),.27],[end-16,end,.19]]
    if i in [59,88,137,198,222,224]:
        return 'impact',[[max(begin,f-22),f,.44],[end-12,end,.27]]
    return 'sweep',[[begin,min(begin+14,f),.24],[max(begin,f-10),min(end,f+6),.19],[end-12,end,.31]]
for e in events:
    e['curve'],e['ramps']=shape(e)
    assert all(e['frame']<=lo<hi<=e['end_frame'] and gain>0 for lo,hi,gain in e['ramps'])
    assert sum(o[2] for o in e['ramps'])<1
cues=[('open',0,0),('merlin',28,0),('port',74,2),('core',75,2),('starboard',76,2),('tighten',77,2),('ignite',78,0),
 ('touchdown',89,0),('flip',140,2),('raptor1',155,0),('raptor2',157,0),('raptor3',159,0),
 ('centre',167,0),('middle',169,0),('outer',171,0),('lock-centre',173,0),('lock-middle',173,1),
 ('lock-outer',173,2),('lift',174,0),('launch',178,0),('stage',186,0),('booster-catch',202,0),('pin',228,0),('outro',238,0)]
marks=[dict(name=n,beat=b,quarter=q,frame=anchor(b,q)['frame'],seconds=anchor(b,q)['time'],pulse=anchor(b,q)['pulse']) for n,b,q in cues]
for j,p in enumerate([215,216,217,218]):
    b=at(p);marks.append(dict(name='lineup-'+str(j+1),pulse=p,seconds=b['time'],frame=b['frame']))
tempo=dict(source_sha256=sha,fps=fps,windows=table,accent_marks=marks)
titles=[(e['beat'],e['title']) for e in read(V.parent/m['parent_version']/'data/chapters.json')['chapters']]
chapters=[dict(title=name,beat=k,frame=next(e['frame'] for e in events if e['beat']==k)) for k,name in titles]
for i,e in enumerate(chapters):e['end_frame']=chapters[i+1]['frame'] if i+1<len(chapters) else frames
for name,d in [('score',data),('tempo',tempo),('chapters',dict(fps=fps,frames=frames,chapters=chapters))]:
    (V/'data'/(name+'.json')).write_text(json.dumps(d,ensure_ascii=False,indent=None if name=='score' else 2,separators=(',',':') if name=='score' else None)+'\n')
print('BPM',bpm,lag,lag64,zero,'slow spans',[w['hold_frames'] for w in table])
for e in events:print(e['beat'],e['scene'],e['seconds'],e['frame'],e['source'],e['pulse'])
