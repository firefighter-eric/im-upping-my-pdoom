"""Run from repository root using the existing MLX Audio environment. Offline previews only."""
import os, time, json, hashlib
from pathlib import Path
os.environ.update(HF_HUB_OFFLINE='1',TRANSFORMERS_OFFLINE='1',HF_HUB_DISABLE_TELEMETRY='1')
import numpy as np, soundfile as sf, mlx.core as mx
from mlx_audio.tts.utils import load_model
root=Path(os.getenv('BANANA_TTS','.cache/models/metro-qwen-tts')).resolve(strict=True)
assert root.name=='41d3337e8b7f2843a75841595fc14e4b9a7a4b96'
folder=Path('.cache/banana/qwen-1216')
folder.mkdir(exist_ok=False)
start=time.monotonic()
model=load_model(str(root))
print('loaded',time.monotonic()-start,flush=True)
settings=dict(text='当我用 Skydive 疯狂点击 Nano Banana 会发生什么',language='chinese',
    instruct='用标准普通话，像跟身边的朋友随口提问，语气轻松，带一点好奇。正常语速，一口气连贯地说完，中英文切换自然，英文产品名清晰，结尾轻轻上扬。',
    temperature=.58,top_p=.92,top_k=40,max_tokens=144)
for speaker,seed in [('Serena',1216),('Vivian',1217)]:
    mx.random.seed(seed)
    t=time.monotonic()
    take=next(model.generate_custom_voice(speaker=speaker,**settings))
    audio=np.asarray(take.audio).squeeze()
    elapsed=time.monotonic()-t
    assert np.isfinite(audio).all()
    dest=folder/(speaker+'.wav')
    sf.write(dest,audio/max(1.0,float(np.max(np.abs(audio)))/.94),take.sample_rate,subtype='PCM_24')
    info=dict(settings=settings,speaker=speaker,seed=seed,seconds=len(audio)/take.sample_rate,rate=take.sample_rate,elapsed=elapsed,mlx_peak_bytes=mx.get_peak_memory(),sha256=hashlib.sha256(dest.read_bytes()).hexdigest())
    dest.with_suffix('.json').write_text(json.dumps(info,ensure_ascii=False,indent=2))
    print(speaker,info['seconds'],elapsed,info['mlx_peak_bytes'],flush=True)
