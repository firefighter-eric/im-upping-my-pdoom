"""Independent inspection of the encoded MP4. Reports timing, not artistic approval."""
import json, subprocess as sp, hashlib, sys, statistics
from pathlib import Path
import numpy as np

v = Path(__file__).resolve().parents[1]
m = json.loads((v/'manifest.json').read_text())
score = json.loads((v/m['data']['score']).read_text())
a = v.parents[1]/m['inputs']['audio']['path']
out = m['variants'][0]['output']
f = v/out['path']
assert hashlib.sha256(f.read_bytes()).hexdigest() == out['sha256']
def probe(file,stream,fields,extra=()):
    args=['ffprobe','-v','error','-select_streams',stream,*extra,'-show_entries',fields,'-of','json',str(file)]
    return json.loads(sp.check_output(args))
def packets(file):
    return probe(file,'a:0','packet=pts,dts,duration,size,data_hash',['-show_packets','-show_data_hash','sha256'])['packets']
pa,pv=packets(a),packets(f)
keys=('pts','dts','size','duration','data_hash')
assert len(pa)==len(pv)==6000
assert all(all(x.get(k)==y.get(k) for k in keys) for x,y in zip(pa,pv))
assert all(p['pts']==i*1024 and p['duration']==1024 for i,p in enumerate(pv))
vf=probe(f,'v:0','frame=best_effort_timestamp_time,key_frame',['-show_frames'])['frames']
assert len(vf)==3840
times=np.array([float(t['best_effort_timestamp_time']) for t in vf])
assert np.max(np.abs(times-np.arange(len(vf))/30))<.000001
# Read every decoded frame. Keep only reduced luma and scalar diagnostics.
size=288*162
proc=sp.Popen(['ffmpeg','-v','error','-xerror','-i',str(f),'-map','0:v:0','-vf','scale=288:162:flags=area,format=gray','-f','rawvideo','-'],stdout=sp.PIPE)
sad=[];mean=[];contrast=[];prev=None
while True:
    b=proc.stdout.read(size)
    if not b:break
    assert len(b)==size
    p=np.frombuffer(b,np.uint8).astype(np.int16)
    mean.append(float(p.mean()))
    contrast.append(float(p.std()))
    sad.append(0 if prev is None else float(np.abs(p-prev).mean()))
    prev=p
assert proc.wait()==0 and len(sad)==3840
hits=[]
for event in score['events'][1:]:
    j=event['frame']
    beat=score['beats'][event['beat']]
    err=(times[j]-beat['time'])*1000
    window=sad[j-2:j+3]
    hits.append(dict(scene=event['scene'],label=event['event'],frame=j,target_s=beat['time'],pts_s=times[j],
        error_ms=round(err,3),source=beat['anchor'],luma_difference=round(sad[j],3),
        local_peak_delta=int(np.argmax(window))-2,previous_next=[round(x,2) for x in window]))
assert len(hits)==60 and all(x['source']=='attack' and abs(x['error_ms'])<16.67 for x in hits)
tempo=json.loads((v/m['data']['tempo']).read_text())
assert tempo['source_sha256']==score['source_sha256']
assert len(tempo['windows'])==9
marks=tempo['accent_marks']+[dict(frame=r['closing_frame'],seconds=r['closing_cue_s'],
    name='exit-'+r['subject'],beat=r['closing_beat'],quarter=r['closing_quarter']) for r in tempo['windows']]
for mark in marks:
    off=(times[mark['frame']]-mark['seconds'])*1000
    mark['error_ms']=round(off,3)
    assert abs(off)<16.67
stats={'video_sha256':out['sha256'],'generation_id':m['variants'][0]['generation_id'],'frames':len(times),
 'resolution':'1280x720','frame_rate':30,'monotonic_cfr':True,'first_pts':times[0],'last_pts':times[-1],
 'aac_payload_and_timestamps_identical':len(pv),'audio_samples_per_channel':len(pv)*1024,
 'frames_low_mean_and_contrast':[i for i in range(1,len(times)) if mean[i]<5 and contrast[i]<5],
 'identical_adjacent_reduced_frames':[i for i in range(1,len(sad)) if sad[i]==0],
 'other_cues':marks,'changes':len(hits),'local_peak_matches':sum(not x['local_peak_delta'] for x in hits),
 'mean_absolute_offset_ms':round(statistics.mean(abs(x['error_ms']) for x in hits),3),
 'max_absolute_offset_ms':max(abs(x['error_ms']) for x in hits),
 'min_difference_at_cut':min(x['luma_difference'] for x in hits),
 'note':'Adjacent mean absolute luma differences after FFmpeg area resize to 288x162. Peak within +/-2 frames is diagnostic. Beat anchors estimated by score.py at 5ms hops. Timing against these estimates does not measure perceptual sync.',
 'cuts':hits}
(v/'runs/beat-audit.json').write_text(json.dumps(stats,ensure_ascii=False,indent=2)+'\n')
print({k:val for k,val in stats.items() if k not in ['cuts','note','other_cues']})
print('Inspect',[(x['scene'],x['previous_next']) for x in hits if x['local_peak_delta']])
