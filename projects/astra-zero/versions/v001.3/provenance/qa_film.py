"""Validate the movie timeline, speech edits and sample at each cut, using a bounded frame buffer."""
from pathlib import Path
import hashlib,json,re,subprocess as sp
import numpy as np
import soundfile as sf
from PIL import Image
v=Path(__file__).resolve().parents[1]
cache=v.parents[3]/'.cache/astra-zero/full'
def read(name): return json.loads((v/name).read_text())
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
m=read('manifest.json')
film=m['variants'][0]
id=film['generation_id']
mp4=v/'outputs'/f"{id}_{film['id']}_{m['version']}.mp4"
def save(name,data):
    (v/'runs'/name).write_text(json.dumps(dict(generation_id=id,**data),ensure_ascii=False,indent=2)+'\n')
def timecode(code):
    h,m,s,ms=map(int,re.split('[:,]',code))
    return 3600*h+60*m+s+ms*.001
def source(key):
    q=v.parents[1]/m['inputs'][key]['path']
    assert digest(q)==m['inputs'][key]['sha256']
    return q
def level(file):
    st=sp.run(['ffmpeg','-hide_banner','-nostats','-i',str(file),'-map','0:a','-af','ebur128=peak=true','-f','null','-'],text=True,capture_output=True,check=True).stderr.split('Summary:')[-1]
    return dict(integrated_lufs=float(re.search(r'I:\s+([-0-9.]+) LUFS',st)[1]),peak_dbtp=float(re.search(r'Peak:\s+([-0-9.]+) dBFS',st)[1]))
plan=read('data/timing.json')['timing']
def sound():
    takes=read('provenance/takes.json')
    cue=read('provenance/music.json')
    captions=(v/'data/zh-CN.srt').read_text().strip().split('\n\n')
    old=read('../v001.2/provenance/takes.json')
    assert takes[:11]==old and len(plan)==len(takes)==len(cue['edits'])==len(captions)==33
    dry,fs=sf.read(source('dry'),dtype='int32')
    original,fs0=sf.read(v.parents[1]/'sources/audio/ASTRA_ZERO_001_narration_v001.wav',dtype='int32')
    assert fs==fs0==48000 and len(dry)==130*48000
    assert np.array_equal(dry[:len(original)],original)
    errors=[];segments=[];last=0
    for i,(a,c,t,e) in enumerate(zip(plan,captions,takes,cue['edits']),1):
        lines=c.splitlines();x,y=map(timecode,lines[1].split(' --> '))
        assert int(lines[0])==i and a['caption']==lines[2]
        assert a['start']<=x<y<=a['end'] and x>last
        assert abs(a['speechStart']-x)<=.000501 and abs(a['speechEnd']-y)<=.000501
        assert t['params']['speaker']=='Serena' and 'atempo=1.200,' in e['filter']
        assert t['sha256']==e['sourceSHA256']==digest(source('line'+str(i)))
        dur=(e['stop48k']-e['start48k'])/48000
        errors.append(round(1000*(dur-t['seconds']/1.2),2))
        vpeak=max(abs(dry[e['start48k']:e['stop48k']]/2147483648))
        assert .1<vpeak<1
        segments.append([round(x,3),round(y,3),round(x-last,3)])
        last=y
    assert max(map(abs,errors))<50
    result=dict(voice='Serena',tempo=1.2,original_opening_pcm_identical=True,original_samples=len(original),speech_cues=len(captions),captions_within_shot=True,intervals_and_leading_gaps_seconds=segments,atempo_error_ms=errors,mix=level(source('audio')),music_decoded_samples=cue['decoded_music_samples'],tail_silence_samples=cue['tail_padding_samples'])
    assert result['mix']['peak_dbtp']<0
    print(result['mix'],len(captions),max(map(abs,errors)))
    save('QA-audio.json',result)
def picture():
    packet=sp.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','packet=pts_time','-of','csv=p=0',mp4],text=True)
    stamps=sorted(float(row.split(',')[0]) for row in packet.splitlines() if row.strip())
    assert len(stamps)==7800
    diff=max(abs(t-i/60) for i,t in enumerate(stamps));assert diff<.000001
    width,height=320,180
    cuts=[t['firstFrame'] for t in plan]
    pictures={};around={f for t in cuts for f in [max(t-1,0),t,t+1,t+56,t+175]}
    brightness=[]
    cmd=['ffmpeg','-hide_banner','-v','error','-xerror','-threads','5','-i',str(mp4),'-an','-vf',f'scale={width}:{height}:flags=fast_bilinear','-pix_fmt','rgb24','-f','rawvideo','-']
    with sp.Popen(cmd,stdout=sp.PIPE) as job:
        for f in range(7800):
            b=job.stdout.read(width*height*3)
            frame=np.frombuffer(b,np.uint8).reshape(height,width,3)
            brightness.append(np.mean(frame[2:13,96:123]))
            if f in around:pictures[f]=Image.fromarray(frame)
        assert not job.stdout.read(1) and job.wait()==0
    flip=np.flatnonzero(np.diff((np.array(brightness)>117).astype(int)))+1
    expected=[1,2,4,5,8,9,12,14,17,20,21,22,24,25,27,28,31,32]
    late=[round(1000*(f/60-plan[j]['start']),3) for f,j in zip(flip,expected)]
    r=dict(file_sha256=digest(mp4),checked_pts=len(stamps),max_pts_error_seconds=diff,expected_transitions=expected,light_transition_frames=flip.tolist(),light_transition_errors_ms=late,inspected_frames=sorted(around))
    for group in range(3):
        sheet=Image.new('RGB',(width*4,height*3))
        for i,t in enumerate(cuts[11*group:11*group+11]):
            sheet.paste(pictures[t+175],(width*(i%4),height*(i//4)))
        sheet.save(cache/f'film-{group}.jpg',quality=94)
        cutsheet=Image.new('RGB',(width*4,height*11))
        for i,t in enumerate(cuts[11*group:11*group+11]):
            for j,frame in enumerate([max(t-1,0),t,t+1,t+56]):
                cutsheet.paste(pictures[frame],(width*j,height*i))
        cutsheet.save(cache/f'cuts-{group}.jpg',quality=92)
    save('QA-timing.json',r)
    print(len(stamps),diff,flip.tolist(),late)
    assert len(flip)==len(expected) and all(abs(ms)<1000/60 for ms in late)
if __name__=='__main__':
    import sys
    if '--audio' in sys.argv:sound()
    if '--picture' in sys.argv:picture()
