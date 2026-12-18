"""Make identical Mandarin test lines for all four female speakers."""
from pathlib import Path
import hashlib, json,os,importlib.metadata as packages
from datetime import datetime, timezone
base=Path(__file__).resolve().parents[1]
root=base.parents[3]
config=json.loads((base/'data/voice.json').read_text())
os.environ['HF_HOME']=str((root/'.cache/audio-models/hf').resolve())
os.environ.update(HF_HUB_OFFLINE='1',TRANSFORMERS_OFFLINE='1',TOKENIZERS_PARALLELISM='false')
from mlx_audio.tts.utils import load_model
import mlx.core as mx
import soundfile as sf, numpy as np
modeldir=Path(os.getenv(config['modelPathEnv'],root/'.cache/models/metro-qwen-tts')).resolve()
assert modeldir.name==config['revision'] and modeldir.parent.name==config['repo'].split('/')[1]
model=load_model(str(modeldir))
data=dict(model=config['repo'],revision=config['revision'],versions={k:packages.version(k) for k in ['mlx','mlx-audio','soundfile','numpy']},role='Mandarin audition only',seed=7851,text='一颗钻石，标价八十七万五千美元，还真有人买。',params=dict(language='chinese',instruct='语速稍快，平静自然地播报一条科技新闻，数字吐字清楚。',temperature=.55,top_p=.92,top_k=40,max_tokens=148))
out=root/'.cache/astra-zero/cast'
out.mkdir(exist_ok=True,parents=True)
for i,speaker in enumerate(['Vivian','Serena','Ono_Anna','Sohee'],1):
    dest=out/f'{i:02}-{speaker}.wav'
    assert not dest.exists()
    mx.random.seed(data['seed'])
    result=next(model.generate_custom_voice(data['text'],speaker=speaker,**data['params']))
    sf.write(dest,np.asarray(result.audio).squeeze(),result.sample_rate,subtype='PCM_16')
    meta=dict(data,speaker=speaker,rate=result.sample_rate,seconds=result.audio.size/result.sample_rate,sha256=hashlib.sha256(dest.read_bytes()).hexdigest(),created=datetime.now(timezone.utc).isoformat())
    dest.with_suffix('.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2)+'\n')
    print(dest.name,meta['seconds'],flush=True)
