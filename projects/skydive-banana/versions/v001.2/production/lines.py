"""Run from repository root using the existing MLX Audio environment. Offline previews only."""
import os, time, json, hashlib
from pathlib import Path
os.environ.update(HF_HUB_OFFLINE='1',TRANSFORMERS_OFFLINE='1',HF_HUB_DISABLE_TELEMETRY='1')
import numpy as np, soundfile as sf, mlx.core as mx
from mlx_audio.tts.utils import load_model
root=Path(os.getenv('BANANA_TTS','.cache/models/metro-qwen-tts')).resolve(strict=True)
assert root.name=='41d3337e8b7f2843a75841595fc14e4b9a7a4b96'
folder=Path('.cache/banana/qwen-v12')
folder.mkdir(exist_ok=False)
start=time.monotonic()
model=load_model(str(root))
print('loaded',time.monotonic()-start,flush=True)
lines=[('再点一下。',400,525),('最后一下。',700,825),('问问 Gemini，香蕉怎么关？',1400,1645)]
speaker='Serena'
for idx,(text,begin,end) in enumerate(lines,1):
  for seed in (1216,1228):
    settings=dict(text=text,language='chinese',instruct='用标准普通话，像跟身边的朋友随口说话，轻松自然，语气克制，带一点笑意。正常语速，英文产品名自然清楚。'+('最后是个轻声的疑问。' if idx==3 else '短句轻快干脆。'),temperature=.58,top_p=.92,top_k=40,max_tokens=96)
    mx.random.seed(seed)
    t=time.monotonic()
    take=next(model.generate_custom_voice(speaker=speaker,**settings))
    audio=np.asarray(take.audio).squeeze()
    elapsed=time.monotonic()-t
    assert np.isfinite(audio).all()
    dest=folder/(f'{idx}-{seed}.wav')
    sf.write(dest,audio/max(1.0,float(np.max(np.abs(audio)))/.94),take.sample_rate,subtype='PCM_24')
    info=dict(start_frame=begin,stop_frame=end,settings=settings,speaker=speaker,seed=seed,seconds=len(audio)/take.sample_rate,rate=take.sample_rate,elapsed=elapsed,mlx_peak_bytes=mx.get_peak_memory(),sha256=hashlib.sha256(dest.read_bytes()).hexdigest())
    dest.with_suffix('.json').write_text(json.dumps(info,ensure_ascii=False,indent=2))
    print(speaker,info['seconds'],elapsed,info['mlx_peak_bytes'],flush=True)
