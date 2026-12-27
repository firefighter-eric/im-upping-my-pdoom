// Verify the single previously assembled file. There is no encoder or mux step here.
// The first postflight compared an optional origin encoder tag even though mux.mjs
// explicitly strips incoming metadata. Require that exact difference and no other.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash,randomUUID} from 'node:crypto'
import {existsSync} from 'node:fs'
import {readdir, readFile, rename, writeFile} from 'node:fs/promises'
import {loadVersion,outputIdentity,inside,readJson} from '../../../../../scripts/project.mjs'
import {hash,fingerprint} from '../../../../../scripts/files.mjs'
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'
import {rendererFiles} from '../../../../../scripts/renderer.mjs'
import {meters} from '../production/meters.mjs'
import {board,validateParent} from '../production/spatial.mjs'

const start=new Date().toISOString()
const v=await loadVersion('starship-fpv','v001.12'),m=v.manifest
const parent=await validateParent()
const local=f=>inside(v.directory,f),source=f=>inside(v.projectDirectory,f)
const prev='runs/RUN_f6f81eaf-5a5a-4b34-a74e-d81ccc487bc4.json'
const failed=await readJson(local(prev)),variant=m.variants[0],out=outputIdentity(m,variant)
const dest=local(out.path),pending=dest+'.partial.mp4'
const complete=process.argv[2]==='--finish-existing-file'
const file=complete?pending:dest
if(complete){
  assert.equal(m.status,'draft')
  assert(!existsSync(dest))
  assert.deepEqual((await readdir(local('runs'))).filter(n=>n.startsWith('RUN_')),[prev.slice(5)])
}
assert.equal(failed.status,'failed')
assert.match(failed.error,/encoder: 'Lavc62.28.102 libx264'/)
assert.deepEqual(failed.settings,m.settings)
assert.deepEqual(failed.inputs,m.inputs)
assert.deepEqual(failed.request,m.request)
assert.equal(failed.project_id,m.project_id)
assert.equal(failed.generation_id,out.id)
assert.equal(failed.version,m.version)
assert.deepEqual(await rendererFiles(v),failed.renderer_files)
assert.equal(await hash(local(m.renderer.path)),failed.renderer_sha256)
assert.equal(await hash(local('TREATMENT.md')),failed.treatment_sha256)
assert.deepEqual(failed.data_hashes,m.data_hashes)
for(const [key,f] of Object.entries(m.data))assert.equal(await hash(local(f)),m.data_hashes[key])
for(const entry of Object.values(m.inputs))assert.equal(await hash(source(entry.path)),entry.sha256)
assert.equal(await hash(local(m.sound_receipt.path)),m.sound_receipt.sha256)
const picture=source(failed.picture.path),sound=source(m.inputs.audio.path)
assert.equal(await hash(picture),parent.manifest.variants[0].output.sha256)
const result=await fingerprint(file)
assert.equal(result.sha256,'802fe9ab9ee58cfc70e3d58a7e63efddd607d0f201916bdf493feaf4348b8f62')
const run=(app,args)=>execFileSync(app,['-v','error',...args],{encoding:'utf8',maxBuffer:16e6})
function probe(target,stream){
  return JSON.parse(run('ffprobe',['-select_streams',stream,'-show_streams','-show_packets','-show_entries',
    'stream=codec_name,codec_tag_string,profile,width,height,pix_fmt,time_base,start_pts,duration_ts,nb_frames,sample_rate,channels,extradata_hash:packet=pts,dts,duration,size,flags,data_hash',
    '-show_data_hash','sha256','-of','json',target]))
}
const sha=x=>createHash('sha256').update(x).digest('hex')
const packetReport={}
for(const [src,type] of [[picture,'v:0'],[sound,'a:0']]){
  const a=probe(src,type),b=probe(file,type)
  if(type==='v:0'){
    assert.equal(a.streams[0].tags.encoder,'Lavc62.28.102 libx264')
    assert.equal(b.streams[0].tags.encoder,undefined)
    delete a.streams[0].tags.encoder
    assert.equal(a.packets.length,m.settings.target_frames)
  }
  assert.deepEqual(a.streams,b.streams)
  assert.equal(a.packets.length,b.packets.length)
  for(const [i,x] of a.packets.entries()){
    assert.match(x.data_hash,/^SHA256:[a-f0-9]{64}$/)
    assert.deepEqual(x,b.packets[i])
  }
  packetReport[type]={count:a.packets.length,fields:'sha256 + PTS + DTS + duration + size + keyframe flags',
    identical:true,summary_sha256:sha(JSON.stringify(a.packets)),stream:b.streams[0]}
}
const hashes=async(name,video)=>{
  const f=inside(board,name+'.frames.sha256')
  const str=existsSync(f)&&complete?await readFile(f,'utf8'):run('ffmpeg',['-nostdin','-xerror','-i',video,
      '-map','0:v:0','-an','-fps_mode','passthrough','-f','framehash','-hash','sha256','pipe:1'])
  const n=str.split('\n').filter(x=>x.startsWith('0,')).length
  assert.equal(n,3474)
  return {n,frames_sha256:sha(str)}
}
const frames=await hashes('old',picture)
assert.deepEqual(frames,await hashes('new',file))
assert.equal(frames.frames_sha256,'96127dd1b91967b89a068326eab19cd9e0bc96f0af2cde6c45ef27bf10b52390')
const src=sourceAudio(sound,m.settings),{report,video}=inspectVideo(file,m.settings,src)
assert.equal(report.streams.length,2)
assert.equal(video.codec_name,'h264')
assert.equal(+video.duration,src.duration)
run('ffmpeg',['-xerror','-nostdin','-i',file,'-map','0:v:0','-map','0:a:0','-f','null','-'])
const checks=meters(file,sound,m,true)
assert.equal(checks.file_sha256,result.sha256)
assert.equal(await hash(file),result.sha256)
const {id,status,started_at,ended_at,error,outputs,...context}=failed
const receipt={...context,id:'RUN_'+randomUUID(),status:'completed',started_at:start,ended_at:new Date().toISOString(),
  operation:'Postflight validation of the existing single mux output. No repeat mux, picture render or re-encode.',
  original_assembly:{path:prev,id,sha256:await hash(local(prev)),status,started_at,ended_at,
    issue:'Encoder origin tag absent after explicit metadata stripping. All packet payloads and timestamps are identical.'},
  additional_verifier:{path:'runs/verify-existing-mux.mjs',sha256:await hash(import.meta.filename)},
  verification:{packets:packetReport,decoded_frames:frames,full_decode:'passed',missing_optional_tag:'video.tags.encoder'},
  audio_checks:checks,outputs:[{variant:variant.id,generation_id:out.id,path:out.path,...result,audio_packet_hash:src.packetHash,full_decode:'passed'}]}
if(complete){
  await rename(pending,dest)
  await writeFile(local('runs/'+receipt.id+'.json'),JSON.stringify(receipt,null,2)+'\n',{flag:'wx'})
}
console.log(receipt.outputs,checks.loudness,frames)
