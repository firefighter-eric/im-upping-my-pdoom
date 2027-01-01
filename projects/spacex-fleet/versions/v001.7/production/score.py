"""Music anchors for BV12M411N7Pr. Cue IDs are rig keys, not quarter-note numbers.

The arrangement has syncopated kicks on 1 and 2-and. A four-beat lag is more
reliable than the highest kick peak between 80 and 150 BPM. Pin the first
complete kick at pulse 4, then follow measured attacks on a sixteenth grid.
"""
from pathlib import Path
import hashlib,json,numpy as np,scipy,scipy.signal as ss,subprocess,math
V=Path(__file__).resolve().parents[1]
read=lambda p:json.loads(p.read_text())
m=read(V/'manifest.json')
a=V.parents[1]/m['inputs']['audio']['path']
sha=hashlib.sha256(a.read_bytes()).hexdigest()
assert sha==m['inputs']['audio']['sha256']=='713b5f16f1c60536e3b8131ec737b7a4605a01fab75ed73b431c58e55cd4e602'
fps=30; rate=24000; hop=60; hz=rate//hop
frames=m['settings']['target_frames'];assert frames==4319
x=np.frombuffer(subprocess.check_output(['ffmpeg','-v','error','-i',str(a),'-ac','1','-ar',str(rate),'-f','f32le','-']),'<f4')
assert abs(len(x)/rate-6347766/44100)<.001
s=np.abs(np.fft.rfft(np.lib.stride_tricks.sliding_window_view(np.pad(x,512),1024)[::hop]*np.hanning(1024),axis=1)).astype('f')
bass=s[:,1:6].sum(axis=1)
kick=np.pad(np.maximum(0,bass[8:]-bass[:-8]),(4,4))
flux=np.r_[0,np.maximum(0,np.diff(np.log1p(s[:,10:]*3),axis=0)).sum(axis=1)]
ac=ss.correlate(kick-kick.mean(),kick-kick.mean())[len(kick)-1:]
lag=int(640+np.argmax(ac[640:1000]))
bpm=round(4*hz*60/lag)
assert bpm==119
period=60/bpm
# Sum across sixteen bars to refine tempo independently of a single drum.
lag64=int(lag*16-32+np.argmax(ac[lag*16-32:lag*16+33]))
assert abs(lag64-64*period*hz)<2
first=round(2.975*hz)
down=first-12+int(np.argmax(flux[first-12:first+13]))
assert max(kick[down:down+15])>300
# Estimate phase on the two drum sections, avoiding the ambient break.
phases=[]
for pulse in [*range(4,129,4),*range(180,241,4)]:
 j=round(down+(pulse-4)*period*hz)
 k=j-6+int(np.argmax(flux[j-6:j+7]))
 phases.append(k/hz-pulse*period)
zero=float(np.median(phases))
def at(p):
 i=round((zero+period*p)*hz)
 # Use the attack in the upper bands, not the later maximum of the kick.
 j=i-7+int(np.argmax(flux[i-7:i+8]))
 peak=float(kick[i-5:i+14].max())
 high=float(flux[j])
 local=max(.1,float(np.median(flux[i-17:i+18])))
 if high>=38 and high>local*1.14:kind='percussion'
 elif peak>=100:kind='bass'
 elif high>9 and high/local>1.19:kind='soft-onset'
 else:kind='meter'
 if kind=='meter':j=i
 if kind=='bass' and high/local<1.14:j=i
 t=j/hz; frame=math.floor(t*fps+.5)
 return dict(pulse=float(p),time=t,frame=frame,bass=round(peak,2),flux=round(high,2),anchor=kind,relative_flux=round(high/local,2))
# Explicit correspondence from the choreography keys in cuts.txt to heard
# beats. Half and quarter offsets keep the pickups and short rolls intact.
P={
 0:1.5,7:8,8:9.5,9:10,10:10.5,11:11,12:11.5,13:12.5,14:14,15:15,20:20,27:28,28:29.5,
 30:32,34:36,38:40,42:44,44:46,50:52,54:56,59:61.5,
 62:64,63:65.5,64:66.5,65:68,66:68.5,72:75,73:76,74:77,75:77.75,76:78.25,77:78.75,
 78:80,80:82.5,82:84,86:88,88:90.5,89:92,90:93.5,
 92:96,94:98,100:104,103:108,104:108.5,110:115,111:116,112:117.5,114:120,120:127,121:128,
 124:132,126:134.25,129:138,132:141.5,137:144.5,140:146.5,
 142:148,149:155,150:156,154:160,155:161,157:163,159:165,161:167,
 162:168.5,163:169.5,164:170,165:170.5,166:171,167:172,169:175,171:176.5,173:178.5,
 174:180,175:181.5,176:182.5,178:184,180:186,181:187.5,182:188,184:193,186:196,187:196.5,
 193:203,194:204,196:205.5,198:208,202:212,204:214,206:216,210:220,216:228,218:229.5,
 222:232,224:234.5,228:240,229:244,230:256,232:259,235:265,238:272,240:274,241:275,242:276}
Q={(7,2):8.5,(13,2):13.5,(72,2):75.5,(74,2):77.5,(75,2):78,(76,2):78.5,(77,2):79,
   (99,2):103.5,(110,1):115.5,(113,2):119,(120,2):127.5,(131,1):140.5,(140,2):147,
   (149,1):155.75,(153,1):159.25,(161,1):168,(173,1):179,(173,2):179.25,(180,3):187,
   (184,3):193.5,(193,2):203.5}
keys=sorted(P)
def pos(i):
 return round(float(np.interp(i,keys,[P[j] for j in keys]))*4)/4
beats=[dict(id=i,**at(pos(i))) for i in range(243)]
assert all(b['frame']>a['frame'] for a,b in zip(beats,beats[1:]))
transients=[dict(beat=i,quarter=q,**at(p)) for (i,q),p in Q.items()]
for row in transients:
 j=row['beat']
 assert beats[j]['frame']<row['frame']<beats[j+1]['frame'],(j,row)
def anchor(i,q=0):return at(Q[(i,q)]) if q else beats[i]
# The metronome, modulation of light and moving meter are real-time. They
# must not be interpolated from cue numbers or from camera speed ramps.
pulses=[at(i) for i in range(-1,284)]
accents=[at(k/4) for k in range(-6,1133)]
accents=[r for r in accents if r['anchor']!='meter' and r['flux']>35]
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
 assert e['end_frame']-e['frame']>=7,e
assert len(events)==62 and max(abs(e['quantization_ms']) for e in events)<=16.667
env=[]
for i in range(frames):
 j=round(i*hz/fps)
 env.append([round(float(min(1,np.mean(bass[j:j+13])/381)),4),round(float(min(1,flux[j:j+13].max()/172)),4)])
data=dict(source_sha256=sha,analysis_rate=rate,hop=hop,window=1024,analysis_to_audio_offset_seconds=0,
 audio_to_video_offset_seconds=0,tool=dict(numpy=np.__version__,scipy=scipy.__version__),bpm=bpm,
 four_beat_lag=lag,lag64=lag64,phase_seconds=round(zero,7),estimated_bpm=round(64*60*hz/lag64,5),
 key_definition="beat/id indexes rig cues, pulse is the music beat, quarter indexes an internal accent within that cue",
 beats=beats,pulses=pulses,attacks=accents,transients=transients,events=events,envelope=env)
def core(key,opening,extra,closing,q,rush):
 sc=next(e for e in events if e['beat']==key)
 start=anchor(opening)['frame']+extra
 cue=anchor(closing,q);stop=cue['frame']-rush
 assert sc['frame']<=start<stop<cue['frame']<sc['end_frame'] and stop-start>=90,(key,stop-start)
 return dict(beat=key,subject=sc['scene'],first_frame=start,end_exclusive=stop,hold_frames=stop-start,
             hold_seconds=round((stop-start)/fps,4),acceleration_frames=rush,
             closing_frame=cue['frame'],closing_cue_s=cue['time'],closing_beat=closing,closing_quarter=q)
table=[
 core(-1,0,0,7,2,10),core(20,20,11,27,0,7),core(65,66,0,72,2,10),
 core(103,104,0,110,1,11),core(114,114,7,120,2,6),core(142,142,10,149,1,11),
 core(154,154,14,161,1,10),core(166,166,11,173,0,9),core(186,187,0,193,2,12)]
cues=[('open',0,0),('port',74,2),('core',75,2),('starboard',76,2),('tighten',77,2),('ignite',78,0),
 ('touchdown',89,0),('flip',140,2),('raptor1',155,0),('raptor2',157,0),('raptor3',159,0),
 ('centre',167,0),('middle',169,0),('outer',171,0),('lock-centre',173,0),('lock-middle',173,1),
 ('lock-outer',173,2),('lift',174,0),('launch',178,0),('stage',186,0),('booster-catch',202,0),('pin',228,0)]
marks=[dict(name=n,beat=b,quarter=q,frame=anchor(b,q)['frame'],seconds=anchor(b,q)['time'],pulse=anchor(b,q)['pulse']) for n,b,q in cues]
for j,p in enumerate([245,246,247,248]):
 b=at(p);marks.append(dict(name='lineup-'+str(j+1),pulse=p,seconds=b['time'],frame=b['frame']))
tempo=dict(source_sha256=sha,fps=fps,windows=table,accent_marks=marks)
titles=[(e['beat'],e['title']) for e in read(V.parent/m['parent_version']/'data/chapters.json')['chapters']]
titles[-1]=(229,'总览')
chapters=[dict(title=name,beat=k,frame=next(e['frame'] for e in events if e['beat']==k)) for k,name in titles]
for i,e in enumerate(chapters):e['end_frame']=chapters[i+1]['frame'] if i+1<len(chapters) else frames
for name,d in [('score',data),('tempo',tempo),('chapters',dict(fps=fps,frames=frames,chapters=chapters))]:
 (V/'data'/(name+'.json')).write_text(json.dumps(d,ensure_ascii=False,indent=None if name=='score' else 2,separators=(',',':') if name=='score' else None)+'\n')
print('BPM',bpm,lag,lag64,zero,'slow spans', [w['hold_frames'] for w in table])
for e in events:print(e['beat'],e['scene'],e['seconds'],e['frame'],e['source'],e['pulse'])
