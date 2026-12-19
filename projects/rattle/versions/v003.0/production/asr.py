from pathlib import Path
import os,json,importlib.metadata
v=Path(__file__).resolve().parents[1]
root=v.parents[3]
os.environ.update(HF_HUB_OFFLINE='1',TRANSFORMERS_OFFLINE='1',HF_HOME=str((root/'.cache/audio-models/hf').resolve()))
import mlx_whisper
model='mlx-community/whisper-large-v3-turbo-q4/660c343bbf4e52ac257f0b7d952e5388e6f93bef'
p=Path(os.getenv('RATTLE_ASR_DIR',Path.home()/'Models'/model))
if (p/'hf-hub').is_dir():p=p/'hf-hub'/'snapshots'/p.name
assert p.exists() and p.name==model.split('/')[-1]
args=dict(language='zh',word_timestamps=True,temperature=0.,condition_on_previous_text=False,verbose=None)
r=mlx_whisper.transcribe(str(root/'.cache/rattle3/dry.wav'),path_or_hf_repo=str(p),**args)
out=dict(model=model,package=importlib.metadata.version('mlx-whisper'),settings=args,transcript=r['text'],words=[[w['start'],w['end'],w['word'],round(w['probability'],3)] for a in r['segments'] for w in a['words']])
(v/'provenance/asr.json').write_text(json.dumps(out,ensure_ascii=False,indent=1)+'\n')
print(out['transcript'])
