"""Perform each line independently. The five existing opening takes are read only."""
from pathlib import Path
import os,json,sys,re
from mlx_audio.tts.utils import load_model
import mlx.core as mx
import soundfile as sf
import numpy as np
v=Path(__file__).resolve().parents[1]
model=load_model(str(Path(os.environ.get('METRO_TTS','.cache/models/metro-qwen-tts')).resolve()))
numbers={'15919.74':'一万五千九百一十九点七四','1.88':'一点八八','390':'三百九十','345':'三百四十五','230':'二百三十','270':'二百七十','474':'四百七十四','177':'一百七十七','16':'十六','59':'五十九','90':'九十','30':'三十','4号':'四号','SU7':'苏七'}
selection=set(sys.argv[1:])
for shot in json.loads((v/'data/board.json').read_text())['shots'][5:]:
    i=shot['shot']
    for j,line in enumerate(shot['dialogue'].split('　')):
        name=f'{i:02d}-{j}';text=line.split('： ')[-1]
        if selection and name not in selection:continue
        for a,b in numbers.items():text=text.replace(a,b)
        text=text.replace('——','，').replace('……','。')
        if i==36:text='小米，苏七看了沉默。'
        if i==69:text='龙阳路站，到了。'
        assert not re.search(r'[0-9]',text)
        speaker='Ryan';mood='年轻男生，标准普通话，清亮自然，语速稍快，像在分享一件趣事。'
        if i in (42,44,46,53):speaker='Serena';mood='四十多岁的妈妈，温柔自然的普通话，语气亲切，像在给儿子打电话，有一点疑惑。'
        elif i in (47,69):speaker='Vivian';mood='上海地铁的普通话女播音员，发音清晰标准，平稳报站，音调柔和。'
        elif i>=55:mood+='假装在为一部伟大的纪录片解说，庄严、自豪、有力，吐字准确。'
        elif i in (18,29,30,36,37,39,45,48,54):mood+='一本正经地讲冷笑话，句末干脆。'
        elif i in (23,24) and j:mood+=('有点不耐烦地抱怨，重读还要。' if i==23 else '非常惊讶，难以置信，重读才。')
        elif i in (33,21):mood+='惊喜地说出数字。'
        dest=v/'audio/lines'/(name+('.alt' if selection else '')+'.wav')
        assert not dest.exists()
        seed=1700+i*5+j+(433 if selection else 0)
        mx.random.seed(seed)
        result=next(model.generate_custom_voice(text,speaker=speaker,language='chinese',instruct=mood,temperature=.61,top_p=.92,top_k=40,max_tokens=max(72,6*len(text))))
        sf.write(dest,np.asarray(result.audio).squeeze(),result.sample_rate)
        print(name,speaker,text,seed,result.audio.size/result.sample_rate,flush=True)
