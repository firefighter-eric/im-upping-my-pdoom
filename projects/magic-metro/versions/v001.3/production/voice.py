import os,sys
from pathlib import Path
from mlx_audio.tts.utils import load_model
import mlx.core as mx
import soundfile as sf
import numpy as np
model=load_model(str(Path(os.environ.get('METRO_TTS','.cache/models/metro-qwen-tts')).resolve()))
lines=['在上海，花三百九十块钱坐地铁，能坐多远？','我拿地图算了一下。','差不多一万六千公里！','但你得先克服一个困难。','你不能有想去的地方。']
tones=['好奇地向朋友提问，充满期待','认真又带着一点得意','很惊喜，重读一万六千','语气忽然认真，故作神秘','一本正经地讲冷笑话，重读不能，句末干脆']
for i,(text,mood) in enumerate(zip(lines,tones)):
    mx.random.seed(48+i)
    result=next(model.generate_custom_voice(text,speaker='Ryan',language='chinese',instruct='年轻男生，标准普通话，清亮自然，语速稍快，像在分享一件趣事。'+mood,temperature=.65,top_p=.92,top_k=40,max_tokens=108))
    sf.write(Path(sys.argv[1])/f'line{i}.wav',np.asarray(result.audio).squeeze(),result.sample_rate)
    print(i,text,result.audio.size/result.sample_rate,flush=True)

