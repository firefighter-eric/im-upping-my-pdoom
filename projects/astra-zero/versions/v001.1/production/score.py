"""Prepare a temporary intro cue, preserving the original track."""
import hashlib, json, subprocess as sp
from pathlib import Path

base=Path(__file__).resolve().parents[1]
audio=base.parents[1]/'sources/audio'
s=json.loads((base/'data/scores.json').read_text())
src=audio/'voxel_v001.mp3'
out=audio/'ASTRA_ZERO_001_opening_v001.m4a'
assert hashlib.sha256(src.read_bytes()).hexdigest()==s['sha256']
fx=f"atrim=start=0:duration={s['clipSeconds']},aresample=48000,volume={s['gainDb']}dB,afade=t=out:st={s['clipSeconds']-s['fadeSeconds']:.3f}:d={s['fadeSeconds']}"
sp.run(['ffmpeg','-n','-v','error','-i',str(src),'-af',fx,'-map_metadata','-1','-metadata','artist=Kevin MacLeod','-metadata','title=Voxel Revolution / Opening excerpt','-metadata','comment=CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ | https://incompetech.com/ | excerpt with gain and fade','-c:a','aac','-b:a','256k',str(out)],check=True)
duration=float(sp.check_output(['ffprobe','-v','error','-select_streams','a','-show_entries','stream=duration','-of','csv=p=0',out]))
(base/'provenance/music.json').write_text(json.dumps(dict(**s,source_id='ASTRA_ZERO_001_MUSIC_001',filters=fx,excerpt_duration=duration,temporary=True,aacSHA256=hashlib.sha256(out.read_bytes()).hexdigest(),ffmpeg=sp.check_output(['ffmpeg','-version'],text=True).splitlines()[0]),indent=2)+'\n')
