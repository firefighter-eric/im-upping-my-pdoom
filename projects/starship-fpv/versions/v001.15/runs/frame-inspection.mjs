// Inspect decoded pictures only. Capture positions use exact video PTS, never keyframe approximation.
import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
import {existsSync,readFileSync,writeFileSync,mkdirSync,statSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {hash} from '../../../../../scripts/files.mjs'

const here=import.meta.dirname,version=resolve(here,'..')
const cache=resolve(version,'../../../../.cache/starship-fpv/v001.15-lab/inspection')
const json=p=>JSON.parse(readFileSync(p))
const read=(filename,options)=>execFileSync(filename,options,{encoding:'utf8',maxBuffer:1<<24})
const master=json(join(version,'manifest.json'))
const code=await hash(import.meta.filename)
const windows=[
  {frame:1315,label:'一级钢板',x:592,y:680},
  {frame:2488,label:'二级穿云',x:640,y:960},
  {frame:2545,label:'隔热瓦',x:424,y:1840},
  {frame:2740,label:'塔架夹臂',x:896,y:1744}
]
const mode=process.argv[2]
assert(['hd','uhd','sequence'].includes(mode))
const hd=mode==='hd'
const project=hd?resolve(version,'../v001.14'):version
const manifest=json(join(project,'manifest.json'))
const generation=manifest.variants[0]
const run=hd?json(join(project,'runs',generation.output.run_id+'.json')):json(join(here,'RUN_2f8c1b88-f899-45f1-91b1-661821752511.json'))
assert.equal(run.status,'completed')
const [output]=run.outputs
assert.equal(output.generation_id,generation.generation_id)
const video=join(project,output.path)
assert.equal(await hash(video),output.sha256)
const evidence={project_id:master.project_id,version:manifest.version,run:run.id,sha256:output.sha256,
  code_sha256:code,created_at:new Date().toISOString(),ffmpeg:run.tools.ffmpeg}
mkdirSync(cache,{recursive:true})
const probe=JSON.parse(read('ffprobe',['-v','error','-select_streams','v:0','-show_streams','-of','json',video])).streams[0]
const fps=60
const [a,b]=probe.time_base.split('/').map(Number)
assert.equal(probe.start_pts,0)
assert.equal(probe.avg_frame_rate,'60/1')
assert.equal(+probe.nb_frames,3474)
assert.equal(probe.color_space,'bt709')
assert.equal(probe.width,hd?1080:2160)
assert.equal(probe.height,hd?1920:3840)
const common=['-nostdin','-xerror','-v','error','-threads','5']
const color=':in_color_matrix=bt709:in_range=limited:out_range=full,format=rgb24'
if(mode!=='sequence'){
  const cuts=[]
  const scale=hd?2:1
  for(const {frame,label,x,y} of windows){
    const box=[736/scale,480/scale,x/scale,y/scale]
    const pts=frame*b/(a*fps)
    assert(Number.isInteger(pts))
    const crop=join(cache,mode+'-'+frame+'.png')
    const filter='select=eq(pts\\,'+pts+'),crop='+box.join(':')+',scale=iw:ih'+color
    execFileSync('ffmpeg',[...common,'-copyts','-ss',String(frame/fps-.25),'-i',video,
      '-vf',filter,'-fps_mode','passthrough','-frames:v','1','-n',crop],{stdio:'inherit'})
    cuts.push({label,frame,pts,box,sha256:await hash(crop),size:statSync(crop).size})
  }
  writeFileSync(join(cache,mode+'.json'),JSON.stringify({...evidence,time_base:probe.time_base,cuts},null,2)+'\n',{flag:'wx'})
  console.log(cuts.map(c=>[c.frame,c.box,c.size]))
}else{
  const indices=[0,299,367,485,631,803,968,1036,1135,1315,1496,1552,1724,1932,2115,2254,2370,2488,2545,2739,2804,3108,3305,3473]
  const out='outputs/sequence.png',board=join(version,out),measure='scale=180:320:flags=area,format=yuv420p,signalstats'
  const select=indices.map(i=>'eq(n\\,'+i+')').join('+')
  const filter='[0:v]split[full][mini];[full]select='+select+',scale=234:416:flags=lanczos'+color+
    ',tile=6x4:padding=2[board];[mini]'+measure+',metadata=mode=print:file=signals.txt[stats]'
  assert(!existsSync(board))
  execFileSync('ffmpeg',[...common,'-i',video,'-filter_complex',filter,'-map','[board]','-frames:v','1',
    '-n',board,'-map','[stats]','-f','null','-'],{stdio:'inherit',cwd:cache})
  const records=readFileSync(join(cache,'signals.txt'),'utf8').trim().split(/^frame:/m).slice(1).map(
    block=>Object.fromEntries([...block.matchAll(/lavfi\.signalstats\.(YAVG|YMAX|YDIF)=([0-9.e+\-]+)/g)]
      .map(([,key,value])=>[key,Number(value)])))
  assert.equal(records.length,3474)
  const summary=values=>{
    assert(values.every(Number.isFinite))
    const sorted=values.slice().sort((a,b)=>a-b),half=Math.floor(sorted.length/2)
    return {min:sorted[0],median:sorted.length%2?sorted[half]:(sorted[half]+sorted[half-1])/2,max:sorted.at(-1)}
  }
  const dy=records.slice(1).map(f=>f.YDIF)
  const analysis={filter:measure,frames:records.length,adjacent_pairs:dy.length,
    brightness:summary(records.map(r=>r.YAVG)),motion:summary(dy),
    black_peak_y_at_most_24:records.filter(r=>r.YMAX<=24).length,
    identical_luma_pairs:dy.filter(y=>y===0).length,
    checkpoints:[300,358,985,1552,1932,2488,2739,2804,2810,3305,3430,3473].map(frame=>({frame,dy:records[frame].YDIF}))}
  const grid={path:out,sha256:await hash(board),frames:indices,cell:[234,416],layout:[6,4]}
  const crops=['hd','uhd'].map(id=>json(join(cache,id+'.json')))
  assert(crops.every(x=>x.code_sha256===code))
  writeFileSync(join(here,'inspection.json'),JSON.stringify({...evidence,grid,analysis,crops},null,2)+'\n',{flag:'wx'})
  console.log(analysis)
}
