"""Detect the pulse and refine phase for this particular mix. Seconds from AAC PTS zero."""
from pathlib import Path
import hashlib,json,numpy as np,scipy,scipy.signal as ss,subprocess
V=Path(__file__).resolve().parents[1]
a=V.parents[1]/'sources/audio/SPACEX_FLEET_R6_v001.m4a'
sha=hashlib.sha256(a.read_bytes()).hexdigest()
assert sha=='e0db9b02f38690dfc6a75b7c944ae243f723e5b897dfb854700e693660712842'
x=np.frombuffer(subprocess.check_output(['ffmpeg','-v','error','-i',str(a),'-ac','1','-ar','24000','-f','f32le','-']),'<f4')
assert len(x)==128*24000
s=np.abs(np.fft.rfft(np.lib.stride_tricks.sliding_window_view(np.pad(x,512),1024)[::120]*np.hanning(1024),axis=1))
bass=s[:,:5].sum(axis=1)
kick=np.maximum(0,bass[4:]-bass[:-4])
flux=np.maximum(0,np.diff(np.log1p(s[:,10:]*2),axis=0)).sum(axis=1)
ac=ss.correlate(kick-kick.mean(),kick-kick.mean())[len(kick)-1:]
period=int(np.argmax(ac[85:128])+85)
lag=int(4*period-8+np.argmax(ac[4*period-8:4*period+9]))
bpm=round(48000/lag)
assert bpm==114
phase=int(np.argmax([kick[np.round(np.arange(239)*12000/bpm+i).astype(int)].mean() for i in range(period)]))
beats=[]
for i in range(243):
 k=round(i*12000/bpm+phase)
 j=k-6+int(kick[k-6:k+7].argmax())
 peak=k-6+int(flux[k-6:k+7].argmax())
 confident=kick[j]>105
 # Locate the leading edge, before the LF transient reaches its peak.
 t=(j if confident else k)*.005
 if confident and flux[peak]>95 and abs(peak-j)<=4:t=peak*.005
 beats.append(dict(id=i,time=round(t,4),frame=round(t*30),bass=round(float(kick[j]),2),flux=round(float(flux[peak]),2),anchor='attack' if confident else 'pulse-continuation'))
print(bpm,phase,beats[:4],beats[-1],sum(b['anchor']=='attack' for b in beats))
events=[]
for raw in (V/'production/cuts.txt').read_text().splitlines():
 if not raw:continue
 k,tag,note=raw.split(' ',2);k=int(k)
 t=beats[k]['time'] if k>=0 else 0
 f=round(t*30)
 events.append(dict(beat=k,scene=tag,event=note,seconds=t,frame=f,quantization_ms=round((f/30-t)*1000,2)))
assert all(beats[e['beat']]['anchor']=='attack' for e in events[1:])
assert len(events)==61 and max(abs(e['quantization_ms']) for e in events)<=16.67
for i,e in enumerate(events):e['end_frame']=events[i+1]['frame'] if i<len(events)-1 else 3840
# One local accent per subdivision. Only distinct high frequency onsets are kept.
transients=[]
for b,c in zip(beats,beats[1:]):
 for q in (1,2,3):
  at=round((b["time"]+(c["time"]-b["time"])*q/4)*200)
  j=at-10+int(np.argmax(flux[at-10:at+11]))
  if flux[j]>52 and flux[j]==np.max(flux[j-4:j+5]):
   transients.append(dict(beat=b["id"],quarter=q,time=round(j*.005,3),frame=round(j*.15),flux=round(float(flux[j]),2)))
env=[]
for i in range(3840):
 k=round(i*200/30)
 env.append([round(float(min(1,np.mean(bass[k:k+7])/350)),4), round(float(min(1,flux[k:k+7].max()/130)),4)])
data=dict(transients=transients,source_sha256=sha,analysis_rate=24000,hop=120,window=1024,analysis_to_audio_offset_seconds=0,audio_to_video_offset_seconds=0,tool=[np.__version__,scipy.__version__],bpm=bpm,period_lag=period,four_beat_lag=lag,attack_confidence_threshold=105,beats=beats,events=events,envelope=env)
(V/'data/score.json').write_text(json.dumps(data,ensure_ascii=False,separators=(',',':'))+'\n')
for e in events:print(e['beat'],e['seconds'],e['scene'])

# Exclusive end frames. These are the actual eased intervals in timing.h and
# its includes. Hold and exit share an endpoint. All intervals are in source
# time, with the first montage frame excluded from motion comparisons.
def anchor(b,q=0):
    return beats[b] if not q else next(z for z in transients if z['beat']==b and z['quarter']==q)
def core(id_,opening,extra,closing,q,rush):
    sc=next(e for e in events if e['beat']==id_)
    start=anchor(opening)['frame']+extra
    cue=anchor(closing,q)
    stop=cue['frame']-rush
    assert sc['frame']<=start<stop<cue['frame']<sc['end_frame'] and stop-start>=90
    return dict(beat=id_,subject=sc['scene'],first_frame=start,end_exclusive=stop,hold_frames=stop-start,
                hold_seconds=round((stop-start)/30,4),acceleration_frames=rush,
                closing_frame=cue['frame'],closing_cue_s=cue['time'],closing_beat=closing,closing_quarter=q)
table=[
    core(-1,0,0,7,2,10),core(20,20,11,27,0,7),core(65,66,0,72,2,10),
    core(103,104,0,110,2,11),core(114,114,7,120,2,6),core(142,142,12,149,1,13),
    core(154,154,14,161,1,10),core(166,166,11,173,0,9),core(186,187,0,193,2,12)]
cues=[('port',74,2),('core',75,2),('starboard',76,2),('tighten',77,2),('ignite',78,0),
      ('raptor1',155,0),('raptor2',157,0),('raptor3',159,0),('centre',167,0),
      ('middle',169,0),('outer',171,0),('lock-centre',173,0),('lock-middle',173,1),
      ('lock-outer',173,2),('lift',174,0),('pin',229,0)]
tempo=dict(source_sha256=sha,fps=30,windows=table,
  accent_marks=[dict(name=n,beat=b,quarter=q,frame=anchor(b,q)['frame'],seconds=anchor(b,q)['time']) for n,b,q in cues])
(V/'data/tempo.json').write_text(json.dumps(tempo,ensure_ascii=False,indent=2)+'\n')
print('Holds:',[(r['subject'],r['hold_frames']) for r in table])
