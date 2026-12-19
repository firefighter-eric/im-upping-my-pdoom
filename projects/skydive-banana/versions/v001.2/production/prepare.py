from pathlib import Path
import json,hashlib,subprocess,datetime
def read(p):return json.loads(Path(p).read_text())
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def write(p,obj):Path(p).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
parent=read('../v001.1/manifest.json')['variants'][0]['output']
cache=Path('../../../../.cache/banana/qwen-v12')
shots=[]
for i,seed in enumerate([1216,1216,1228],1):
    src=cache/f'{i}-{seed}.wav'
    take=read(src.with_suffix('.json'))
    assert sha(src)==take['sha256']
    out=f'sources/serena-caption-{i}-v001.wav'
    path=Path('../..')/out
    subprocess.run(['ffmpeg','-n','-v','error','-i',src,'-af','atempo=1.1','-c:a','pcm_s24le',path],check=True)
    take.update(path=out,processed_sha256=sha(path))
    shots.append(take)
base=read('../v001.1/provenance/voice.json')
write('provenance/voice.json',dict(parent=parent,cues=shots,processing='FFmpeg 8.1.2 atempo=1.1 PCM24',date=datetime.datetime.now(datetime.timezone.utc).isoformat(),**{k:base[k] for k in ['model','revision','runtime']}))
