"""Synthesize separate original lines with a stock speaker. No reference audio."""
from pathlib import Path
import argparse, hashlib, os, json, importlib.metadata as packages
from datetime import datetime, timezone
base=Path(__file__).resolve().parents[1]
root=base.parents[3]
config=json.loads((base/'data/voice.json').read_text())
p=argparse.ArgumentParser()
p.add_argument('--lines',type=int,nargs='+',default=list(range(12,len(config['lines'])+1)))
args=p.parse_args()
os.environ['HF_HOME']=str((root/'.cache/audio-models/hf').resolve())
os.environ.update(HF_HUB_OFFLINE='1',TRANSFORMERS_OFFLINE='1',TOKENIZERS_PARALLELISM='false')
import mlx.core as mx
import numpy as np, soundfile as sf
from mlx_audio.tts.utils import load_model
modeldir=Path(os.getenv(config['modelPathEnv'],root/'.cache/models/metro-qwen-tts')).resolve()
assert modeldir.name==config['revision'] and modeldir.parent.name==config['repo'].split('/')[1]
meta={'repo':config['repo'],'revision':config['revision'],'packages':{k:packages.version(k) for k in ['mlx','mlx-audio','numpy','soundfile']}}
model=load_model(str(modeldir))
out=root/'.cache/astra-zero/takes'
out.mkdir(parents=True,exist_ok=True)
for i in args.lines:
    cue=config['lines'][i-1]
    stem=cue['take']
    path=out/(stem+'.wav')
    if path.exists() or path.with_suffix('.json').exists():
        raise FileExistsError(stem)
    line,seed,params=cue['text'],cue['seed'],cue['params']
    mx.random.seed(seed)
    result=next(model.generate_custom_voice(line,**params))
    sf.write(path,np.asarray(result.audio).squeeze(),result.sample_rate,subtype='PCM_16')
    duration=result.audio.size/result.sample_rate
    row=dict(meta,take=stem,seed=seed,params=params,text=line,seconds=duration,rate=result.sample_rate,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),generated=datetime.now(timezone.utc).isoformat())
    path.with_suffix('.json').write_text(json.dumps(row,ensure_ascii=False,indent=2)+'\n')
    print(stem,line,round(duration,3),flush=True)
