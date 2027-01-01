// Native, single-run, offline 720p preview. Never changes a reviewed version.
import {execFileSync, spawn} from 'node:child_process'
import {pipeline} from 'node:stream/promises'
import {randomUUID} from 'node:crypto'
import path from 'node:path'
import {existsSync} from 'node:fs'
import {readdir, mkdir, open, unlink, link} from 'node:fs/promises'
import {isDeepStrictEqual as equal} from 'node:util'
import {ROOT,inside,loadVersion,outputIdentity,readJson,saveJson} from '../../../../../scripts/project.mjs'
import {rendererFiles} from '../../../../../scripts/renderer.mjs'
import {hash, fingerprint} from '../../../../../scripts/files.mjs'
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'

const dir=path.dirname(import.meta.dirname),file=path.join(dir,'manifest.json')
const version=await loadVersion(path.basename(path.resolve(dir,'../..')),path.basename(dir))
const {manifest:m,metadata,projectDirectory}=version
const cache=path.join(ROOT,'.cache/spacex-density'),command=process.argv[2]
const variant=m.variants[0], identity=outputIdentity(m,variant)
const output=inside(dir,identity.path),audio=inside(projectDirectory,m.inputs.audio.path)
const local=f=>inside(dir,f),tool=(name,args)=>execFileSync(name,args,{encoding:'utf8',cwd:ROOT}).trim()
if(m.status!=='draft'||m.variants.length!==1||variant.output||existsSync(output))throw Error('New draft required')
if(!['--seal','--check','--render'].includes(command))throw Error('Specify --seal, --check or --render')
const runs=path.join(dir,'runs')
await mkdir(runs,{recursive:true})
if((await readdir(runs)).some(f=>f.startsWith('RUN_')))throw Error('Existing run record. No resubmission.')
const s=m.settings
if(s.width!==1280||s.height!==720||s.fps!==30||s.target_frames!==3840||s.duration_seconds!==128||s.sampling.samples!==16||s.sampling.shutter!==.40)throw Error('Preview gate mismatch')
const data={}
for(const folder of ['production','data']){
 for(const name of (await readdir(local(folder))).sort()){
  if(name==="__pycache__"||name.startsWith("."))continue
  const p=folder+'/'+name
  if(p===m.renderer.path)continue
  const key=folder==='production'?'production_'+name.replaceAll('.','_'):name.replace('.json','').replaceAll('-','_')
  data[key]=p
 }
}
const inputHashes={}
for(const item of Object.values(m.inputs)){
 const entry=metadata.sources.find(a=>a.id===item.source_id)
 const fp=await fingerprint(inside(projectDirectory,item.path))
 if(!entry||item.path!==entry.path||item.sha256!==entry.sha256||fp.sha256!==entry.sha256||fp.size_bytes!==entry.size_bytes)throw Error('Source mismatch '+item.path)
 inputHashes[item.source_id]=fp.sha256
}
const src=sourceAudio(audio,s)
const score=await readJson(local(data.score))
if(score.source_sha256!==m.inputs.audio.sha256||score.envelope.length!==s.target_frames||score.events.length!==81||score.bpm!==114)throw Error('Score mismatch')
const hashes={}
for(const [k,p] of Object.entries(data))hashes[k]=await hash(local(p))
const renderer=await rendererFiles(version),main=renderer[m.renderer.path]
const treatment=await hash(local('TREATMENT.md'))
if(command==='--seal'){
 Object.assign(m,{data,data_hashes:hashes})
 m.renderer.sha256=main
 m.renderer.files=renderer
 await saveJson(file,m)
 console.log('Sealed draft',Object.keys(inputHashes).length,'sources',Object.keys(hashes).length,'data and production files')
 process.exit(0)
}
if(!equal(hashes,m.data_hashes)||!equal(data,m.data)||!equal(renderer,m.renderer.files)||main!==m.renderer.sha256)throw Error('Production inputs changed')
const contract=[
 '-nostdin','-n','-v','error','-f','rawvideo','-pixel_format','rgba','-video_size','1280x720','-framerate','30','-i','pipe:0',
 '-i',audio,'-map','0:v:0','-map','1:a:0','-map_metadata','-1','-map_chapters','-1',
 '-vf','scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p',
 '-c:v','libx264','-preset','medium','-crf','15','-threads','8','-g','60','-color_range','tv',
 '-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709',
 '-c:a','copy','-movflags','+faststart','-metadata','title=飞回 · SpaceX 飞行器图鉴'
]
if(!tool('ffmpeg',['-hide_banner','-h','encoder=libx264']).includes('yuv420p'))throw Error('H.264 unavailable')
tool(process.execPath,[local('production/prepare.mjs')])
tool('sh',[local('production/build.sh')])
const binary=path.join(cache,'film')
const driver=[cache,local('data'),local('production/studio.metal')]
if(command==='--check'){
 // Validate all camera assignments without rasterizing the movie before a single run.
 console.log(tool(binary,[...driver,'timeline']))
 // A sparse six-frame smoke test never creates a variant or a render receipt.
 const frames=execFileSync(binary,[...driver,'4','948','1310','2752','2890','3621'],{maxBuffer:24e6})
 if(frames.length!==6*1280*720*4)throw Error('Transport mismatch')
 execFileSync('ffmpeg',[...contract.slice(0,contract.indexOf('pipe:0')+1),'-an',...contract.slice(contract.indexOf('-vf'),contract.indexOf('-c:a')),'-f','null','-'],{input:frames})
 console.log('Preflight passed. Audio',src)
 process.exit(0)
}
function watch(proc){
 return new Promise((resolve,reject)=>{
  proc.once('error',reject)
  proc.once('close',(code,signal)=>code===0?resolve():reject(Error(path.basename(proc.spawnfile)+' exit '+(code??signal))))
 })
}
const id='RUN_'+new Date().toISOString().replace(/[^0-9]/g,'')+'_'+randomUUID().slice(0,8)
const record=path.join(runs,id+'.json'),partial=output.replace(/\.mp4$/,'.partial.mp4')
const receipt={
 id,purpose:'full-render',status:'running',project_id:m.project_id,version:m.version,request:m.request,
 settings:s,renderer_sha256:main,renderer_files:renderer,treatment_sha256:treatment,
 audio_sha256:m.inputs.audio.sha256,source_audio_packet_hash:src.packetHash,input_sha256:inputHashes,
 data_hashes:hashes,outputs:[],rights:m.rights,started_at:new Date().toISOString(),
 tools:{macOS:tool('sw_vers',['-productVersion']),chip:tool('sysctl',['-n','machdep.cpu.brand_string']),
  ffmpeg:tool('ffmpeg',['-version']).split('\n')[0],clang:tool('xcrun',['clang++','--version']).split('\n')[0],
  node:process.version,three:(await readJson(path.join(ROOT,'node_modules/three/package.json'))).version,
  compiler_product_sha256:await hash(binary),package_lock_sha256:await hash(path.join(ROOT,'package-lock.json'))},
 encoder:contract.map(x=>x===audio?m.inputs.audio.path:x),frames_per_packet:1,
 driver:'production/film.mm full, Metal, 16 shutter samples at shutter 0.40 (main camera), centered inserts, 4x MSAA, CoreText, 2048 square depth shadow',
 working_source:'3D Studio local GLB snapshots and R6 reference mix, no generated media models'
}
await mkdir(path.dirname(output),{recursive:true})
const lock=local('.render.lock')
const fd=await open(lock,'wx')
try{
 if(existsSync(partial)||existsSync(output)||(await readdir(runs)).some(f=>f.startsWith('RUN_')))throw Error('Output or previous attempt present')
 await saveJson(record,receipt)
 const film=spawn(binary,[...driver,'full'],{stdio:['ignore','pipe','inherit']})
 const video=spawn('ffmpeg',[...contract,partial],{stdio:['pipe','ignore','inherit']})
 const results=await Promise.allSettled([watch(film),watch(video),pipeline(film.stdout,video.stdin)])
 for(const result of results)if(result.status==='rejected')throw result.reason
 const {video:stream,report}=inspectVideo(partial,s,src)
 const sound=report.streams.find(x=>x.codec_type==='audio')
 if(sound.sample_rate!=='48000'||sound.channels!==2||+sound.duration!==128||+sound.start_time!==0||+stream.start_time!==0)throw Error('Audio or picture timebase mismatch')
 execFileSync('ffmpeg',['-v','error','-xerror','-i',partial,'-f','null','-'])
 const fp=await fingerprint(partial)
 await link(partial,output)
 await unlink(partial)
 receipt.outputs.push({variant:variant.id,generation_id:identity.id,path:identity.path,...fp})
 receipt.validation={full_decode:'passed',audio_packets:'identical',picture_frames:+stream.nb_read_frames,audio_sample_rate:+sound.sample_rate}
 receipt.status='completed'
 console.log(identity.path,fp)
}catch(e){
 receipt.status='failed'
 receipt.message=String(e).replaceAll(ROOT,'.')
 throw e
}finally{
 receipt.finished_at=new Date().toISOString()
 receipt.elapsed_seconds=(Date.parse(receipt.finished_at)-Date.parse(receipt.started_at))/1000
 await saveJson(record,receipt)
 await fd.close()
 await unlink(lock)
}
