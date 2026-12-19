"""Mandarin pronunciation takes. 基 and 积 explicitly cue the jī reading of 奇."""
from pathlib import Path
import os, numpy as np, soundfile as sf, mlx.core as mx
from mlx_audio.tts.utils import load_model
v=Path(__file__).resolve().parents[1]
model=load_model(str(Path(os.environ.get('METRO_TTS','.cache/models/metro-qwen-tts')).resolve()))
for k,(name,words) in enumerate([('07-0','全部用完，平均一次，四块三毛三。'),('48-1','九，是基数。'),('49-1','却忘记了小学二年级学过的积偶数。'),('16-0','这一进一出，卡上扣了一次，我坐了三趟。')]):
    dest=v/'audio/lines'/(name+'.diction.wav')
    assert not dest.exists()
    mx.random.seed(542+k)
    result=next(model.generate_custom_voice(words,speaker='Ryan',language='chinese',instruct='年轻男生，标准普通话，语速轻快自然，吐字清楚，一本正经地讲冷笑话。',temperature=.56,top_p=.9,top_k=40,max_tokens=96))
    sf.write(dest,np.asarray(result.audio).squeeze(),result.sample_rate)
    print(name,result.audio.size/result.sample_rate,flush=True)
