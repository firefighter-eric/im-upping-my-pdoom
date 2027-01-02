// Native 4K60. Render all 45 cuts from the models. No decoded preview input.
import {execFileSync} from 'node:child_process'
import {existsSync} from 'node:fs'
import {mkdir,readdir,writeFile} from 'node:fs/promises'
import assert from 'node:assert/strict'
import {isDeepStrictEqual} from 'node:util'
import path from 'node:path'
import {loadVersion,inside,outputIdentity,readJson,saveJson,ROOT} from '../../../../../scripts/project.mjs'
import {hash,fingerprint} from '../../../../../scripts/files.mjs'
import {rendererFiles} from '../../../../../scripts/renderer.mjs'
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'
const v=await loadVersion('aircraft-atlas',path.basename(path.dirname(import.meta.dirname)))
const m=v.manifest, cfg=m.settings, variant=m.variants[0]
const dir=v.directory, prod=path.join(dir,'production')
const audio=inside(v.projectDirectory,m.inputs.audio.path)
const identity=outputIdentity(m,variant), movie=inside(dir,identity.path)
const cache=inside(ROOT,'.cache/aircraft-atlas/native-24')
const runs=inside(dir,'runs')
const story=await readJson(inside(dir,m.data.storyboard))
const action=process.argv[2]
if(!['--check','--render'].includes(action))throw Error('Choose --check or --render')
if(m.status!=='draft')throw Error('Expected draft')
await mkdir(runs,{recursive:true})
await mkdir(path.dirname(movie),{recursive:true})
if(variant.output||m.variants.length!==1||existsSync(movie)||
 (await readdir(runs)).some(f=>f.startsWith('RUN_')))throw Error('Expected an unused draft')
if(cfg.width!==3840||cfg.height!==2160||cfg.fps!==60||cfg.target_frames!==5837||cfg.render_mode!=='fast'||
 !cfg.ray_tracing||!cfg.native_metalfx||cfg.temporal_upscaling!==false||cfg.seed!==147||cfg.spatial_msaa!==4||cfg.sampling.samples!==1||cfg.sampling.shutter!==.4)throw Error('Renderer/settings mismatch')
if(story.project_id!==m.project_id||story.version!==m.version||story.variant!==variant.id||
 story.fps!==cfg.fps||story.shots.length!==45||new Set(story.shots.map(s=>s.id)).size!==20)throw Error('Wrong cut')
for(const group of [story.shots,story.chapters]){
 let at=0
 for(const shot of group){
  if((shot.from??shot.frame)!==at||(shot.to??shot.end)<=at)throw Error('Discontinuous edit')
  at=shot.to??shot.end
 }
 if(at!==cfg.target_frames)throw Error('Bad tail')
}
for(const item of Object.values(m.inputs)){
 const reg=v.metadata.sources.find(s=>s.id===item.source_id)
 const actual=await fingerprint(inside(v.projectDirectory,item.path))
 if(reg?.path!==item.path||reg.sha256!==item.sha256||item.sha256!==actual.sha256||
    reg.size_bytes!==actual.size_bytes)throw Error('Input changed '+item.source_id)
}
const clock=await readJson(inside(dir,m.data.beats))
if(clock.source_sha256!==m.inputs.audio.sha256||clock.source_id!==m.inputs.audio.source_id)throw Error('Beat source mismatch')
const source=sourceAudio(audio,cfg)
const files=await rendererFiles(v)
const inputs=async()=>{
 const data={}
 for(const [name,f] of Object.entries(m.data))data[name]=await hash(inside(dir,f))
 if(!isDeepStrictEqual(data,m.data_hashes)||!isDeepStrictEqual(await rendererFiles(v),files)||
    files[m.renderer.path]!==m.renderer.sha256)throw Error('Production file changed')
 return data
}
const data=await inputs()
const materials=await readJson(inside(dir,m.data.materials))
assert.equal(materials.models.length,20)
assert.equal(materials.models.reduce((n,model)=>n+model.counts.materials,0),1169)
for(const asset of materials.models)assert.equal(asset.sha256,m.inputs['aircraft_'+asset.id].sha256)
assert.equal(story.chapters.length,21)
for(const shot of story.shots)assert.ok(Math.abs(shot.from/cfg.fps-shot.cue)<=.5/cfg.fps+1e-7)
const previous=await readJson(inside(v.projectDirectory,'versions/'+m.parent_version+'/data/storyboard.json'))
assert.equal(previous.fps,30)
for(const [i,shot] of story.shots.entries()){
 const parent=previous.shots[i]
 const project=s=>Object.fromEntries(Object.entries(s).filter(([k])=>!['from','to','entry','exit','attack','closed'].includes(k)))
 assert.deepEqual(project(shot),project(parent))
 for(const k of ['from','to','entry','exit','attack','closed'])if(k in parent)assert.ok(Math.abs(shot[k]-2*parent[k])<=1)
}
const info=(name,args)=>execFileSync(name,args,{encoding:'utf8'}).trim().split('\n')[0]
const tools={node:process.version,three:(await readJson(inside(ROOT,'node_modules/three/package.json'))).version,
 ffmpeg:info('ffmpeg',['-version']),macOS:info('sw_vers',['-productVersion']),gpu:info('sysctl',['-n','machdep.cpu.brand_string']),
 clang:info('xcrun',['clang++','--version']),sdk:info('xcrun',['--show-sdk-version'])}
const chapters=';FFMETADATA1\n'+story.chapters.map(ch=>
 '[CHAPTER]\nTIMEBASE=1/60\nSTART='+ch.frame+'\nEND='+ch.end+'\ntitle='+ch.title+'\n').join('')
const keyframes=story.shots.map(s=>s.from)
const keys=keyframes.map(f=>(f/cfg.fps).toFixed(9)).join(',')
const pipe=String.raw`ATLAS_TIMINGS="$8" "$1/atlas" "$1" "$2" film 2>>"$3" |
 ffmpeg -nostdin -hide_banner -loglevel error -xerror -n -f rawvideo -pixel_format rgba -video_size 3840x2160 -framerate 60 -i pipe:0 \
 -i "$5" -f ffmetadata -i "$6" -map 0:v:0 -map 1:a:0 -map_metadata 2 -map_chapters 2 \
 -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -c:v libx264 -profile:v high -level:v 5.2 -preset fast -crf 15 \
 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -video_track_timescale 90000 \
 -force_key_frames "$7" -c:a copy -movflags +faststart "$4" 2>>"$3"`
await mkdir(cache,{recursive:true})
const chapterFile=path.join(cache,'chapters.ffmeta')
await writeFile(chapterFile,chapters)
console.log({tools,source,identity,frames:cfg.target_frames,inputs:Object.keys(m.inputs).length})
if(action==='--check')process.exit(0)
const now=()=>new Date().toISOString()
const id='RUN_'+now().replace(/\D/g,'')+'_ATLAS'
const receipt=path.join(runs,id+'.json'), log=path.join(runs,id+'.log')
const treatment=inside(dir,'TREATMENT.md')
const times=path.join(runs,'timing.csv')
const rec={
 id,project_id:m.project_id,version:m.version,variant:variant.id,purpose:'full-render',status:'running',started_at:now(),
 inputs:m.inputs,audio_sha256:m.inputs.audio.sha256,audio_packet_hash:source.packetHash,
 renderer_sha256:files[m.renderer.path],renderer_files:files,data_hashes:data,treatment_sha256:await hash(treatment),
 settings:cfg,request:m.request,method:m.method,model:m.model,tools,rights:m.rights,outputs:[],
 command:'node production/export.mjs --render',pipe,chapters:story.chapters,keyframes,
 timing:{path:'runs/timing.csv',wall:'GPU submission and readback up to CPU ownership, before pipe write'},
 preparation:['node production/prepare.mjs','node production/audit.mjs','node production/lens.mjs','sh production/build.sh']
}
await writeFile(receipt,JSON.stringify(rec,null,2)+'\n',{flag:'wx'})
try{
 const opts={cwd:dir,stdio:'inherit'}
 execFileSync(process.execPath,['production/prepare.mjs'],opts)
 execFileSync(process.execPath,['production/audit.mjs'],opts)
 execFileSync(process.execPath,['production/lens.mjs'],opts)
 execFileSync('sh',['production/build.sh'],opts)
 rec.binary_sha256=await hash(path.join(cache,'atlas'))
 rec.shots_sha256=await hash(path.join(cache,'film.json'))
 await saveJson(receipt,rec)
 const shots=await readJson(path.join(cache,'film.json'))
 assert.deepEqual(shots.map(s=>s.index),story.shots.map((_,i)=>i))
 rec.prepared={}
 const runtime=new Set(shots.flatMap(s=>[s.motion,s.motion+'.air',...s.meshes.map(k=>k+'.pack'),s.id+'.vertices']))
 for(const f of runtime)rec.prepared[f]=await hash(path.join(cache,f))
 rec.drawing_start=now()
 await saveJson(receipt,rec)
 execFileSync('/bin/bash',['-o','pipefail','-c',pipe,'atlas',cache,prod,log,movie,audio,chapterFile,keys,times],opts)
 rec.drawing_end=now()
 rec.timing={...rec.timing,...await fingerprint(times)}
 const rows=(await import('node:fs')).readFileSync(times,'utf8').trim().split('\n').slice(1)
 assert.equal(rows.length,cfg.target_frames)
 for(const [i,row] of rows.entries()){
  const [frame,cut,reset,gpu,wall]=row.split(',').map(Number)
  const shot=story.shots[cut]
  assert.ok(shot&&i===frame&&frame>=shot.from&&frame<shot.to&&gpu>0&&wall>0)
  assert.equal(reset,Number(frame===shot.from))
 }
 await inputs()
 if(rec.treatment_sha256!==await hash(treatment))throw Error('Treatment changed during render')
 const {video}=inspectVideo(movie,cfg,source)
 const embedded=JSON.parse(execFileSync('ffprobe',['-v','error','-show_chapters','-of','json',movie])).chapters
 if(embedded.length!==story.chapters.length||embedded.some((c,i)=>c.tags.title!==story.chapters[i].title||
    Math.abs(Number(c.start_time)-story.chapters[i].frame/cfg.fps)>.001))throw Error('Chapter mismatch')
 rec.chapter_count=embedded.length
 assert.equal(video.codec_name,'h264')
 assert.equal(video.pix_fmt,'yuv420p')
 assert.equal(video.color_space,'bt709')
 assert.equal(video.color_transfer,'bt709')
 assert.equal(video.color_primaries,'bt709')
 const packets=JSON.parse(execFileSync('ffprobe',['-v','error','-select_streams','v:0','-show_packets','-show_entries','packet=pts,flags,duration','-of','json',movie],{maxBuffer:8e6})).packets
 assert.equal(video.time_base,'1/90000')
 assert.equal(packets.length,cfg.target_frames)
 const sorted=packets.sort((a,b)=>a.pts-b.pts)
 assert.ok(sorted.every((p,i)=>p.pts===1500*i&&p.duration===1500))
 assert.ok(keyframes.every(f=>sorted[f].flags.includes('K')))
 rec.cuts_at_keyframes=keyframes.length
 execFileSync('ffmpeg',['-v','error','-xerror','-i',movie,'-map','0:v:0','-map','0:a:0','-f','null','-'],opts)
 rec.validation={frame_count:Number(video.nb_read_frames),video_duration:Number(video.duration),
  audio_duration:source.duration,full_decode:'passed',source_audio_packets:'identical',human_review:'pending'}
 rec.outputs.push({variant:variant.id,generation_id:identity.id,path:identity.path,...await fingerprint(movie)})
 rec.status='completed'
 console.log(rec.outputs,rec.validation)
}catch(err){
 rec.status='failed'
 rec.error=String(err.message).replaceAll(ROOT,'<root>')
 throw err
}finally{
 rec.finished_at=now()
 if(existsSync(log))rec.log={path:'runs/'+path.basename(log),...await fingerprint(log)}
 await saveJson(receipt,rec)
}
