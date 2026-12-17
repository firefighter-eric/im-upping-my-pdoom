from pathlib import Path
import hashlib,json,datetime,uuid,subprocess as sp,glob,re,os
from PIL import Image,ImageDraw,ImageFont
os.chdir(Path(__file__).resolve().parents[1])
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
m=json.loads(Path('manifest.json').read_text())
assert m['status']=='draft'
for i in m['inputs'].values():assert sha('../../'+i['path'])==i['sha256']
for k,p in m['data'].items():assert sha(p)==m['data_hashes'][k]
assert sha(__file__)==m['renderer']['sha256']
r={k:m[k] for k in ('project_id','version','request','settings','data_hashes','inputs','method')}
r.update(id='RUN_'+uuid.uuid4().hex,purpose='full-render',started_at=now(),outputs=[],status='failed',renderer_sha256=sha(__file__),renderer_files={m['renderer']['path']:sha(__file__)},audio_sha256=m['inputs']['audio']['sha256'],treatment_sha256=sha('TREATMENT.md'))
def rows():
 font=ImageFont.truetype(os.getenv('PINGFANG') or glob.glob('/System/Library/AssetsV2/*Font*/*/AssetData/PingFang.ttc')[0],56,11)
 assert font.getname()==('PingFang SC','Semibold')
 blank=bytes(1920*108*4)
 t=0
 for line in Path('data/dialogue.txt').read_text().splitlines():
  a,b,s=line.split(' ',2)
  a,b=[round(float(i)*60) for i in (a,b)]
  assert t<=a<b<=2578
  for _ in range(t,a):yield blank
  im=Image.new('RGBA',(1920,108))
  d=ImageDraw.Draw(im)
  x=(1920-d.textlength(s,font=font))/2
  assert x>96
  d.rounded_rectangle((x-24,10,1920-x+24,98),15,(0,0,0,194))
  for part in re.split('(Sonnet|swarm it|swarm)',s):
   d.text((x,52),part,font=font,anchor='lm',fill={'Sonnet':'#ffdc60','swarm it':'#62f4df','swarm':'#62f4df'}.get(part,'white'),stroke_width=2,stroke_fill='black')
   x+=d.textlength(part,font=font)
  data=im.tobytes()
  for _ in range(a,b):yield data
  t=b
 for _ in range(t,2578):yield blank
try:
 for v in m['variants']:
  out=f"outputs/{v['generation_id']}_{v['id']}_{m['version']}.mp4"
  cmd='ffmpeg -nostdin -n -v error -i ../../sources/video-v001.mp4 -i ../../sources/clip-v002.m4a'.split()
  filt='[0:v]trim=start_frame=965:end_frame=4852,select=not(between(n\\,1902\\,3210)),setpts=N/(60*TB)'
  sub=v['id']=='bili'
  if sub:
   cmd+='-f rawvideo -pix_fmt rgba -s 1920x108 -r 60 -i pipe:0'.split()
   filt+='[v];[v][2:v]overlay=0:930:shortest=1'
  cmd+=['-filter_complex',filt+'[o]','-map','[o]','-map','1:a']+'-c:a copy -c:v libx264 -preset veryfast -crf 16 -pix_fmt yuv420p -r 60 -movflags +faststart'.split()+[out]
  with sp.Popen(cmd,stdin=sp.PIPE) as p:
   if sub:
    for row in rows():p.stdin.write(row)
   p.stdin.close()
   if p.wait():raise RuntimeError(out)
  r['outputs'].append(dict(path=out,variant=v['id'],sha256=sha(out),command=cmd))
 r['status']='completed'
finally:
 r['ended_at']=now()
 Path('runs/'+r['id']+'.json').write_text(json.dumps(r,ensure_ascii=False,indent=2))
