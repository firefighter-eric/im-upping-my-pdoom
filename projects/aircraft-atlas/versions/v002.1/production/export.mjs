// One offline render per draft. Intermediates are rebuilt from the signed GLBs.
import {execFileSync} from 'node:child_process'
import {existsSync} from 'node:fs'
import {mkdir,readdir,writeFile} from 'node:fs/promises'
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
const cache=inside(ROOT,'.cache/aircraft-atlas/large-type')
const runs=inside(dir,'runs')
const story=await readJson(inside(dir,m.data.storyboard))
const action=process.argv[2]
if(!['--check','--render'].includes(action))throw Error('Choose --check or --render')
if(m.status!=='draft'||variant.output||m.variants.length!==1||existsSync(movie)||
 (await readdir(runs)).some(f=>f.startsWith('RUN_')))throw Error('Expected an unused draft')
if(cfg.width!==1280||cfg.height!==720||cfg.fps!==30||cfg.target_frames!==2919||cfg.render_mode!=='fast'||
 cfg.seed!==147||cfg.spatial_msaa!==4||cfg.sampling.samples!==1||cfg.sampling.shutter!==.4)throw Error('Renderer/settings mismatch')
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
const info=(name,args)=>execFileSync(name,args,{encoding:'utf8'}).trim().split('\n')[0]
const tools={node:process.version,three:(await readJson(inside(ROOT,'node_modules/three/package.json'))).version,
 ffmpeg:info('ffmpeg',['-version']),macOS:info('sw_vers',['-productVersion']),gpu:info('sysctl',['-n','machdep.cpu.brand_string']),
 clang:info('xcrun',['clang++','--version']),sdk:info('xcrun',['--show-sdk-version'])}
const chapters=';FFMETADATA1\n'+story.chapters.map(ch=>
 '[CHAPTER]\nTIMEBASE=1/30\nSTART='+ch.frame+'\nEND='+ch.end+'\ntitle='+ch.title+'\n').join('')
const keyframes=story.shots.map(s=>(Math.floor(s.from/cfg.fps*1e6)/1e6).toFixed(6)).join(',')
const pipe=`"$1/atlas" "$1" "$2" film 2>"$3" |
 ffmpeg -nostdin -hide_banner -loglevel error -xerror -n -f rawvideo -pixel_format rgba -video_size 1280x720 -framerate 30 -i pipe:0 \\
 -i "$4" -f ffmetadata -i "$6" -map 0:v:0 -map 1:a:0 -map_metadata 2 -map_chapters 2 \\
 -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -c:v libx264 -preset fast -crf 15 \\
 -force_key_frames "$7" -colorspace bt709 -color_primaries bt709 -color_trc bt709 -video_track_timescale 90000 \\
 -c:a copy -movflags +faststart "$5"`
await mkdir(cache,{recursive:true})
const chapterFile=path.join(cache,'chapters.ffmeta')
await writeFile(chapterFile,chapters)
console.log({tools,source,identity,frames:cfg.target_frames,inputs:Object.keys(m.inputs).length})
if(action==='--check')process.exit(0)
const now=()=>new Date().toISOString()
const id='RUN_'+now().replace(/\D/g,'')+'_ATLAS'
const receipt=path.join(runs,id+'.json'), log=path.join(runs,id+'.log')
const treatment=inside(dir,'TREATMENT.md')
const rec={
 id,project_id:m.project_id,version:m.version,variant:variant.id,purpose:'full-render',status:'running',started_at:now(),
 inputs:m.inputs,audio_sha256:m.inputs.audio.sha256,audio_packet_hash:source.packetHash,
 renderer_sha256:files[m.renderer.path],renderer_files:files,data_hashes:data,treatment_sha256:await hash(treatment),
 settings:cfg,request:m.request,method:m.method,model:m.model,tools,rights:m.rights,outputs:[],
 command:'node production/export.mjs --render',pipe,chapters:story.chapters,keyframes,
 preparation:['node production/prepare.mjs','node production/lens.mjs','sh production/build.sh']
}
await writeFile(receipt,JSON.stringify(rec,null,2)+'\n',{flag:'wx'})
try{
 const opts={cwd:dir,stdio:'inherit'}
 for(const f of ['production/prepare.mjs','production/lens.mjs'])execFileSync(process.execPath,[f],opts)
 execFileSync('sh',['production/build.sh'],opts)
 rec.binary_sha256=await hash(path.join(cache,'atlas'))
 rec.shots_sha256=await hash(path.join(cache,'film.json'))
 await saveJson(receipt,rec)
 execFileSync('/bin/bash',['-o','pipefail','-c',pipe,'atlas',cache,prod,log,audio,movie,chapterFile,keyframes],opts)
 await inputs()
 if(rec.treatment_sha256!==await hash(treatment))throw Error('Treatment changed during render')
 const {video}=inspectVideo(movie,cfg,source)
 const embedded=JSON.parse(execFileSync('ffprobe',['-v','error','-show_chapters','-of','json',movie])).chapters
 if(embedded.length!==story.chapters.length||embedded.some((c,i)=>c.tags.title!==story.chapters[i].title||
    Math.abs(Number(c.start_time)-story.chapters[i].frame/cfg.fps)>.001))throw Error('Chapter mismatch')
 rec.chapter_count=embedded.length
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
