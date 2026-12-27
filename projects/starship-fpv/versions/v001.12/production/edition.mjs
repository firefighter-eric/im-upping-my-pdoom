import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {randomUUID} from 'node:crypto'
import {existsSync,constants} from 'node:fs'
import {mkdir, readdir, readFile, appendFile, writeFile, copyFile, rename, unlink} from 'node:fs/promises'
import path from 'node:path'
import YAML from 'yaml'
import {loadVersion, outputIdentity, readJson, saveJson, inside} from '../../../../../scripts/project.mjs'
import {fingerprint, hash} from '../../../../../scripts/files.mjs'
import {inspectVideo, sourceAudio} from '../../../../../scripts/media.mjs'
import {rendererFiles} from '../../../../../scripts/renderer.mjs'
import {validateParent,versionDir,version,slug,base,parentVersion,parameters,audio,audioId,destination,python} from './spatial.mjs'
import {proof,mux} from './mux.mjs'
import {meters} from './meters.mjs'

const local=f=>inside(versionDir,f), source=f=>inside(base,f), date=()=>new Date().toISOString()
const entry='production/mux.mjs'
const preflight=async()=>{
  const v=await loadVersion(slug,version),m=v.manifest
  assert.equal(version,'v001.12')
  assert.equal(m.parent_version,parentVersion)
  assert.equal(m.status,'draft')
  assert.equal(m.variants.length,1)
  assert(!m.variants[0].output)
  await mkdir(local('runs'),{recursive:true})
  assert(!(await readdir(local('runs'))).some(x=>x.startsWith('RUN_')))
  return {v,m,parent:await validateParent()}
}
async function dependencies(){
  const data={},data_hashes={}
  const collect=async dir=>{
    for(const f of (await readdir(local(dir),{withFileTypes:true})).sort((a,b)=>a.name.localeCompare(b.name))) {
      if(f.name==='__pycache__'||f.name==='.DS_Store')continue
      const rel=dir+'/'+f.name
      if(f.isDirectory())await collect(rel)
      else if(rel!==entry) {
        assert(f.isFile())
        const key=rel.replace(/[^a-z0-9]+/gi,'_')
        assert(!data[key])
        data[key]=rel
        data_hashes[key]=await hash(local(rel))
      }
    }
  }
  await collect('production')
  return {data,data_hashes}
}
function pictureInput(parent){
  const m=parent.manifest,v=m.variants[0],out=v.output
  return {project_id:m.project_id,version:m.version,generation_id:v.generation_id,run_id:out.run_id,
    path:'versions/'+m.version+'/'+out.path,sha256:out.sha256,size_bytes:out.size_bytes,
    codec:out.codec,frames:out.frame_count,operation:'copy original H.264 packets and timestamps'}
}
async function prepare(id){
  const {v,m,parent}=await preflight()
  const from=parent.manifest,dir=destination(id),cache=f=>inside(dir,f)
  const a=await readJson(cache('audition.json'))
  assert.equal(a.status,'completed')
  assert.equal(a.version,version)
  assert.deepEqual(a.parameters,parameters)
  assert.deepEqual(a.inputs,{reference:from.inputs.reference,music:from.inputs.music})
  for(const [file,digest] of Object.entries(a.files))assert.equal(await hash(cache(file)),digest,file)
  for(const [file,digest] of Object.entries(a.dependencies))assert.equal(await hash(local('production/'+file)),digest,file)
  const track=cache('audition.m4a'),identity=await fingerprint(track)
  const inputs={...a.inputs,parent_mix:from.inputs.audio,
    audio:{source_id:audioId,path:audio,sha256:identity.sha256}}
  const picture=pictureInput(parent)
  const {width,height,fps,duration_seconds,target_frames,fixed_view_frames,music_start_frame,shot_count,camera,music,catches,final_view}=from.settings
  const settings={width,height,fps,duration_seconds,target_frames,fixed_view_frames,music_start_frame,shot_count,camera,music,catches,final_view,
    source_version:from.version,picture,encoding:{video:'copy',audio:'copy',video_render:false},
    sound:{source:audioId,profile:'AAC-LC stereo',...parameters}}
  const sound=meters(track,track,{...m,settings,inputs})
  const balance=JSON.parse(execFileSync(python,[local('production/levels.py'),dir],{encoding:'utf8'}))
  assert.deepEqual(sound.audio_stream,a.audio)
  const tools={...a.tools,numpy:a.meters.numpy,scipy:a.meters.scipy}
  const record={id:audioId,version:'v011',rights:{status:'TBD'},path:audio,...identity,type:'source-audio',
    local_only:true,origin:'versions/'+version+'/production/spatial.mjs',
    source_ids:[inputs.music.source_id,inputs.reference.source_id],format:'AAC-LC 48 kHz stereo',
    duration_seconds:a.audio.duration,audio_packet_hash:a.audio.packetHash,tools,parameters,measured:sound.loudness}
  const metadata=source('project.yaml')
  const previous=await readFile(metadata,'utf8')
  const suffix='\n'+YAML.stringify([record],{lineWidth:0}).trimEnd().split('\n').map(s=>'  '+s).join('\n')+'\n'
  const prior=v.metadata.sources.find(s=>s.id===audioId || s.path===audio)
  if(!prior){
    assert.deepEqual(YAML.parse(previous),v.metadata)
    assert.deepEqual(YAML.parse(previous+suffix),{...v.metadata,sources:[...v.metadata.sources,record]})
    assert(!existsSync(source(audio)))
    await copyFile(track,source(audio),constants.COPYFILE_EXCL)
    assert.equal(await hash(source(audio)),identity.sha256)
    assert.equal(await readFile(metadata,'utf8'),previous)
    await appendFile(metadata,suffix)
  }else{
    assert.deepEqual(prior,record)
    assert.equal(await hash(source(audio)),identity.sha256)
  }
  const capture='runs/selected-audio.json'
  const sha256=await hash(local(entry))
  const draft={...m,
    request:['一级二级回来的时候，靠近火箭声音就大一点，远离就小一点，注意不要把歌盖住了。画面不用重新渲染，直接用现在这版。'],
    model:'No generative model used',method:'Stereo post-production from original sources, followed by FFmpeg stream copy',
    source_usage:{
      picture,reference:'使用《星舰双回收 · 第 16 飞》的原始音轨提取发射和回收的发动机声。',
      music:'按父版本的入点、原速、增益和尾拍使用《清明上河图》DJ 版。保持原始立体声。',
      parent_mix:'用父版配方重建未压缩基准，旧音轨只用于核对，不叠加到新混音。',
      audio:'使用相机和两台飞行器的喷口间距、水平投影和尾焰状态控制两次回收的强度、声像和频谱。'},
    renderer:{path:entry,source_directory:'production',entrypoint:'node',engine:'ffmpeg-stream-copy',sha256,files:{[entry]:sha256}},
    treatment_sha256:await hash(local('TREATMENT.md')),inputs,settings,...await dependencies(),
    variants:[{...m.variants[0],label:'穿云逐焰 · 空间音效版',description:'原画一镜到底。两次回收时，轰鸣和气流跟随喷口靠近、绕行、远离，在塔边渐息。保留五秒原声和完整的歌曲收尾。'}]}
  await saveJson(local(capture),{...a,tools,project_id:m.project_id,generation_id:m.variants[0].generation_id,
    audio_source:record,reference_mix:inputs.parent_mix,picture,levels:balance,encoded_checks:sound})
  draft.sound_receipt={path:capture,sha256:await hash(local(capture))}
  await saveJson(local('manifest.json'),draft)
  console.log('Prepared',version,record.id,sound.loudness,identity)
}
async function assemble(){
  const {v,m,parent}=await preflight()
  const variant=m.variants[0],out=outputIdentity(m,variant),dest=local(out.path),partial=dest+'.partial.mp4'
  assert(!existsSync(dest)&&!existsSync(partial))
  assert.deepEqual(m.settings.picture,pictureInput(parent))
  assert.deepEqual(m.source_usage.picture,m.settings.picture)
  assert.deepEqual(m.renderer.files,await rendererFiles(v))
  assert.equal(m.renderer.sha256,await hash(local(entry)))
  assert.equal(m.treatment_sha256,await hash(local('TREATMENT.md')))
  assert.deepEqual({data:m.data,data_hashes:m.data_hashes},await dependencies())
  assert.equal(await hash(local(m.sound_receipt.path)),m.sound_receipt.sha256)
  for(const input of Object.values(m.inputs)){
    const ref=v.metadata.sources.find(s=>s.id===input.source_id)
    assert.equal(ref.path,input.path)
    assert.equal(input.sha256,ref.sha256)
    assert.deepEqual(await fingerprint(source(input.path)),{sha256:ref.sha256,size_bytes:ref.size_bytes})
  }
  const picture=source(m.settings.picture.path),audioFile=source(m.inputs.audio.path)
  const sound=sourceAudio(audioFile,m.settings)
  assert.deepEqual(sound,(await readJson(local(m.sound_receipt.path))).audio)
  assert.equal(sound.duration,m.settings.duration_seconds)
  const log={id:'RUN_'+randomUUID(),version,project_id:m.project_id,status:'running',purpose:'full-render',
    operation:'audio post-production and lossless stream copy of existing video, zero new picture frames rendered',
    started_at:date(),variants:[variant.id],generation_id:out.id,request:m.request,settings:m.settings,
    picture:m.settings.picture,inputs:m.inputs,audio_sha256:m.inputs.audio.sha256,sound_receipt:m.sound_receipt,
    treatment_sha256:m.treatment_sha256,renderer_sha256:m.renderer.sha256,
    renderer_files:m.renderer.files,data_hashes:m.data_hashes,outputs:[]}
  const logPath=local('runs/'+log.id+'.json')
  await mkdir(path.dirname(dest),{recursive:true})
  await saveJson(logPath,log)
  try{
    log.tools={node:process.version}
    for(const tool of ['ffmpeg','ffprobe'])log.tools[tool]=execFileSync(tool,['-version'],{encoding:'utf8'}).split('\n')[0]
    mux(picture,audioFile,partial)
    const {report,video}=inspectVideo(partial,m.settings,sound)
    const a=report.streams.find(s=>s.codec_type==='audio')
    assert.equal(video.codec_name,'h264')
    assert.equal(report.streams.length,2)
    assert.deepEqual([a.codec_name,a.channels,+a.sample_rate,+a.duration],['aac',2,48000,sound.duration])
    log.verification=proof(picture,audioFile,partial,m.settings)
    log.audio_checks=meters(partial,audioFile,m,true)
    assert.equal(await hash(picture),m.settings.picture.sha256)
    const evidence=await fingerprint(partial)
    await rename(partial,dest)
    log.outputs.push({variant:variant.id,generation_id:out.id,path:out.path,...evidence,
      audio_packet_hash:sound.packetHash,full_decode:'passed'})
    log.status='completed'
    console.log(log.id,log.outputs,log.audio_checks.loudness)
  }catch(e){
    log.status='failed'
    log.error=e.message.replaceAll(base,'.')
    throw e
  }finally{
    log.ended_at=date()
    await saveJson(logPath,log)
  }
}
const [mode,id]=process.argv.slice(2)
assert((mode==='--prepare'&&process.argv.length===4)||(mode==='--mux'&&process.argv.length===3))
const lock=local('.render.lock')
await writeFile(lock,String(process.pid),{flag:'wx'})
try{
  if(mode==='--prepare')await prepare(id)
  else await assemble()
}finally{
  await unlink(lock)
}
