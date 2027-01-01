"""Independent inspection of the encoded MP4. Reports timing, not artistic approval."""
import math, json, subprocess as sp, hashlib, sys, statistics
from pathlib import Path
import numpy as np

v = Path(__file__).resolve().parents[1]
m = json.loads((v/'manifest.json').read_text())
score = json.loads((v/m['data']['score']).read_text())
a = v.parents[1]/m['inputs']['audio']['path']
out = m['variants'][0]['output']
f = v/out['path']
with f.open('rb') as video:
    assert hashlib.file_digest(video, 'sha256').hexdigest()==out['sha256']
def probe(file,stream,fields,extra=()):
    args=['ffprobe','-v','error','-select_streams',stream,*extra,'-show_entries',fields,'-of','json',str(file)]
    return json.loads(sp.check_output(args))
def packets(file):
    return probe(file,'a:0','packet=pts,dts,duration,size,data_hash',['-show_packets','-show_data_hash','sha256'])['packets']
video=probe(f,'v:0','stream=codec_name,profile,codec_tag_string,pix_fmt,color_space,color_primaries,color_transfer,color_range,avg_frame_rate,width,height,duration')['streams'][0]
assert (video['codec_name'],video['profile'],video['codec_tag_string'],video['pix_fmt'])==('hevc','Main 10','hvc1','yuv420p10le')
assert (video['width'],video['height'],video['avg_frame_rate'])==(3840,2160,'60/1')
assert (video['color_space'],video['color_transfer'],video['color_primaries'],video['color_range'])==('bt709','bt709','bt709','tv')
pa,pv=packets(a),packets(f)
keys=('pts','dts','size','duration','data_hash')
assert len(pa)==len(pv)==4189
assert all(all(x.get(k)==y.get(k) for k in keys) for x,y in zip(pa,pv))
assert all(p['pts']==i*1024 and p['duration']==(1014 if i==4188 else 1024) for i,p in enumerate(pv))
vf=probe(f,'v:0','frame=best_effort_timestamp_time,key_frame',['-show_frames'])['frames']
assert len(vf)==5837
times=np.array([float(t['best_effort_timestamp_time']) for t in vf])
assert np.max(np.abs(times-np.arange(len(vf))/60))<.000001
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
assert proc.wait()==0 and len(sad)==5837
# Re-measure local onsets from *decoded output*, at the original sample rate,
# using stereo channel magnitude and a different window and hop from score.py.
music=np.frombuffer(sp.check_output(['ffmpeg','-v','error','-xerror','-i',str(f),'-map','0:a:0',
    '-f','f32le','-']),dtype='<f4').reshape(-1,2)
assert 4289526<=len(music)<=4289536
def onset(t):
    n0=round(t*44100)
    indices=np.arange(-35,36)*44
    def energy(n):
        windows=music[n0+n+indices[:,None]+np.arange(-768,768)[None,:]]
        mag=np.abs(np.fft.rfft(windows*np.hanning(1536)[None,:,None],axis=1)).mean(axis=2)
        return np.log1p(3*mag[:,6:560])
    rise=np.maximum(energy(77)-energy(-77),0).sum(axis=1)
    q=int(np.argmax(rise))
    return dict(offset_to_marker_ms=round(float(1000*indices[q]/44100),3),
           local_ratio=round(float(rise[q]/max(.001,np.median(rise))),3))
hits=[]
for event in score['events'][1:]:
    j=event['frame']
    beat=score['beats'][event['beat']]
    assert beat['time']==event['seconds'] and beat['frame']==j
    err=(times[j]-beat['time'])*1000
    window=sad[j-2:j+3]
    hits.append(dict(scene=event['scene'],label=event['event'],frame=j,target_s=beat['time'],pts_s=times[j],
        error_ms=round(err,3),source=beat['anchor'],decoded_onset=onset(beat['time']),luma_difference=round(sad[j],3),
        local_peak_delta=int(np.argmax(window))-2,previous_next=[round(x,2) for x in window]))
assert len(hits)==57 and all(x['source'] in ('percussion','soft-onset','bass') and abs(x['error_ms'])<8.335 for x in hits)
tempo=json.loads((v/m['data']['tempo']).read_text())
assert tempo['source_sha256']==score['source_sha256']
assert len(tempo['windows'])==9
marks=tempo['accent_marks']+[dict(frame=r['closing_frame'],seconds=r['closing_cue_s'],
    name='exit-'+r['subject'],beat=r['closing_beat'],quarter=r['closing_quarter']) for r in tempo['windows']]
for mark in marks:
    off=(times[mark['frame']]-mark['seconds'])*1000
    mark['error_ms']=round(off,3)
    mark['decoded_onset']=onset(mark['seconds'])
    assert abs(off)<8.335
stats={'video_sha256':out['sha256'],'generation_id':m['variants'][0]['generation_id'],'frames':len(times),
 'resolution':'3840x2160','frame_rate':60,'stream':video,'monotonic_cfr':True,'first_pts':times[0],'last_pts':times[-1],
 'aac_payload_and_timestamps_identical':len(pv),'audio_samples_per_channel':sum(p['duration'] for p in pv),
 'frames_low_mean_and_contrast':[i for i in range(1,len(times)) if mean[i]<5 and contrast[i]<5],
 'identical_adjacent_reduced_frames':[i for i in range(1,len(sad)) if sad[i]==0],
 'other_cues':marks,'changes':len(hits),'local_peak_matches':sum(not x['local_peak_delta'] for x in hits),
 'mean_absolute_offset_ms':round(statistics.mean(abs(x['error_ms']) for x in hits),3),
 'max_absolute_offset_ms':max(abs(x['error_ms']) for x in hits),
 'decoded_onset_within_20ms':sum(abs(x['decoded_onset']['offset_to_marker_ms'])<=20 for x in hits),
 'min_difference_at_cut':min(x['luma_difference'] for x in hits),
 'note':'Adjacent mean absolute luma differences after FFmpeg area resize to 288x162. Peak within +/-2 frames is diagnostic. Beat anchors estimated by score.py at 2.5 ms hops. Timing against these estimates does not measure perceptual sync.',
 'cuts':hits}
(v/'runs/beat-audit.json').write_text(json.dumps(stats,ensure_ascii=False,indent=2)+'\n')
print({k:val for k,val in stats.items() if k not in ['cuts','note','other_cues']})
print('Inspect',[(x['scene'],x['previous_next']) for x in hits if x['local_peak_delta']])

# Independently compare native MP4 chapters with the painted progress rail.
# Measure the UHD rail in 1280-wide logical coordinates for cross-version comparison.
# The highlighted chapter occupies the bar below the film, even during cuts.
manifest_track = json.loads((v/'data/chapters.json').read_text())['chapters']
encoded = json.loads(sp.check_output(['ffprobe','-v','error','-show_chapters','-show_entries',
    'format_tags=title:chapter:chapter_tags=title','-of','json',str(f)]))
assert encoded['format']['tags']['title']==m['variants'][0]['label']=='SpaceX 飞行器图鉴'
assert len(encoded['chapters'])==len(manifest_track)==11
ends=[];entries=[]
for spec,row in zip(manifest_track,encoded['chapters']):
    i,j=spec['frame'],spec['end_frame']
    assert row['tags']['title']==spec['title']
    assert vf[i]['key_frame']==1
    err=max(abs(i/60-float(row['start_time'])),abs(j/60-float(row['end_time'])))
    assert err<.001
    entries.append(dict(title=spec['title'],frame=i,keyframe=True,container_start_s=float(row['start_time']),error_ms=round(1000*err,4)))
    ends.append(j)
pipe=sp.Popen(['ffmpeg','-v','error','-xerror','-i',str(f),'-an','-vf','crop=3840:150:0:2010,scale=1280:50:flags=area','-pix_fmt','rgb24','-f','rawvideo','-'],stdout=sp.PIPE)
centers=[(int(11+1258*e['frame']/5837)+5,int(11+1258*e['end_frame']/5837)-5) for e in manifest_track]
wrong=[];cursor_delta=[];count=0
for i in range(len(vf)):
    data=pipe.stdout.read(1280*50*3)
    assert len(data)==1280*50*3
    roi=np.frombuffer(data,np.uint8).reshape(50,1280,3).astype(np.int16)
    # Exclude only the final fade for the colour and cursor test.
    if i>=math.ceil(95.35*60):continue
    colour=(roi[12:46,:,0]-np.maximum(roi[12:46,:,1],roi[12:46,:,2])).mean(axis=0)
    score=[np.mean(colour[left:right]) for left,right in centers]
    k=int(np.searchsorted(ends,i,side='right'))
    if np.argmax(score)!=k or score[k]<10:wrong.append(i)
    expected=11+1258*(i+.5)/5837
    # Find the white centre of the moving dot along the rail.
    cursor=float(np.argmax(roi[5:7,:,1].mean(axis=0)))
    cursor_delta.append(abs(expected-cursor))
    count+=1
assert pipe.wait()==0
res=dict(video_sha256=out['sha256'],title=encoded['format']['tags']['title'],chapters=entries,
    logical_width=1280,native_width=3840,checked_highlight_frames=count,excluded='Closing fade starting at 95.35 seconds.',
    wrong_highlight_frames=wrong,cursor_error_px_median=round(float(np.median(cursor_delta)),3),
    cursor_error_px_max=round(float(max(cursor_delta)),3))
(v/'runs/chapter-audit.json').write_text(json.dumps(res,ensure_ascii=False,indent=2)+'\n')
print('Chapters',len(entries),'highlight frames',count,'mismatches',len(wrong),'cursor max px',res['cursor_error_px_max'])
assert not wrong and max(cursor_delta)<4.5
