import hashlib, json, subprocess as sp
from pathlib import Path

root=Path(__file__).resolve().parents[1]
audio=root.parents[1]/'sources/audio'
tracks=json.loads((root/'data/scores.json').read_text())
mix=audio/'ASTRA_ZERO_001_audition_v001.m4a'
assert not mix.exists()
args=[]
filters=[]
log=[]
for i,s in enumerate(tracks):
    original=audio/(s['key']+'_v001.mp3')
    assert hashlib.sha256(original.read_bytes()).hexdigest()==s['sha256']
    t=60/s['bpm']
    start=s['entryBeat']*t
    duration=32*t
    args+=['-i',str(original)]
    filters.append(f"[{i}:a]atrim=start={start}:duration={duration},asetpts=PTS-STARTPTS,aresample=48000,volume={s['gainDb']}dB,afade=t=in:d=0.006,afade=t=out:st={duration-.33}:d=0.32,apad=whole_len=768000,atrim=end_sample=768000[a{i}]")
    log.append(dict(id='ASTRA_ZERO_001_MUSIC_00'+str(i+1),path=str(original.relative_to(root.parents[1])),artist='Kevin MacLeod',license='https://creativecommons.org/licenses/by/4.0/',source='https://incompetech.com/music/royalty-free/mp3-royaltyfree/'+s['mp3']+'.mp3',info='https://incompetech.com/music/royalty-free/index.html?isrc='+s['isrc']+'&Search=Search',sourceStart=start,seconds=duration,videoStart=i*16,**s))
filters.append('[a0][a1][a2]concat=n=3:v=0:a=1[m]')
cmd=['ffmpeg','-n','-v','error',*args,'-filter_complex',';'.join(filters),'-map','[m]','-c:a','aac','-b:a','256k','-metadata','artist=Kevin MacLeod','-metadata','title=Voxel Revolution / Brain Dance / Galactic Rap','-metadata','comment=Excerpted for sync comparison. https://incompetech.com/ | CC BY 4.0 https://creativecommons.org/licenses/by/4.0/','-movflags','+faststart',str(mix)]
sp.run(cmd,check=True)
(root/'provenance/music.json').write_text(json.dumps(dict(checked='2026-12-19',tracks=log,filters=filters,aacSHA256=hashlib.sha256(mix.read_bytes()).hexdigest(),ffmpeg=sp.check_output(['ffmpeg','-version'],text=True).splitlines()[0]),indent=2)+'\n')
