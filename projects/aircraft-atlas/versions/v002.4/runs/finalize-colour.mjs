// Post-production for a completed 5,837-frame draw whose first mux failed
// the transfer/primaries check. Never invoke the scene renderer or an encoder.
// Keep the first mux, all parent evidence and the failed validation intact.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {execFileSync} from 'node:child_process'
import {loadVersion,outputIdentity,saveJson} from '../../../../../scripts/project.mjs'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {sourceAudio} from '../../../../../scripts/media.mjs'
import {rendererFiles} from '../../../../../scripts/renderer.mjs'

process.chdir(path.dirname(import.meta.dirname))
const v=await loadVersion('aircraft-atlas','v002.4'),m=v.manifest,cfg=m.settings
const parent='runs/RUN_20270102093324332_ATLAS.json'
const first=JSON.parse(fs.readFileSync(parent)),variant=m.variants[0]
const movie=outputIdentity(m,variant).path
const pre='provenance/first-mux.mp4',tagged=movie.replace('.mp4','.tagged.partial.mp4')
const now=()=>new Date().toISOString()
assert.equal(process.argv[2],'--finalize')
assert.ok(m.status==='draft'&&!variant.output&&first.status==='failed')
assert.ok(first.error.includes('bt709')&&first.drawing_end&&first.outputs.length===0)
assert.ok(!fs.existsSync(pre)&&!fs.existsSync(tagged))
assert.equal(first.version,m.version)
assert.equal(first.project_id,m.project_id)
assert.deepEqual(first.settings,cfg)
assert.deepEqual(first.request,m.request)
assert.equal(first.treatment_sha256,await hash('TREATMENT.md'))
assert.equal(first.timing.sha256,await hash(first.timing.path))
assert.equal(first.log.sha256,await hash(first.log.path))
assert.ok(fs.readFileSync(first.log.path,'utf8').includes('delivered 5837 frames'))
assert.deepEqual(first.renderer_files,await rendererFiles(v))
for(const [name,src] of Object.entries(m.data))assert.equal(first.data_hashes[name],await hash(src))
for(const input of Object.values(m.inputs))assert.equal(input.sha256,await hash('../../'+input.path))
const source=sourceAudio('../../'+m.inputs.audio.path,cfg)
assert.equal(first.audio_packet_hash,source.packetHash)
const original=await fingerprint(movie)
const probe=(file,opts)=>JSON.parse(execFileSync('ffprobe',['-v','error',...opts,'-of','json',file],{maxBuffer:18e6}))
const meta=f=>probe(f,['-show_streams','-show_chapters'])
const before=meta(movie)
const video=({streams})=>streams.find(s=>s.codec_type==='video')
const tags=v=>[v.color_primaries??'unknown',v.color_transfer??'unknown',v.color_space,v.color_range]
assert.deepEqual(tags(video(before)),['unknown','unknown','bt709','tv'])
assert.equal(+video(before).nb_frames,cfg.target_frames)
const start=now(),id='RUN_'+start.replace(/\D/g,'')+'_ATLAS_PACKAGE',file='runs/'+id+'.json'
const mux=['-nostdin','-hide_banner','-v','error','-xerror','-n','-i',movie,'-map','0:v:0','-map','0:a:0','-map_metadata','0','-map_chapters','0',
 '-c','copy','-bsf:v','h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1',
 '-color_primaries:v','bt709','-color_trc:v','bt709','-colorspace:v','bt709','-video_track_timescale','90000','-movflags','+faststart',tagged]
const info={started_at:start,operation:'BT.709 signalling only, stream copy, no new scene rendering or encoding',parent_run_id:first.id,
 parent_status:first.status,parent_receipt:parent,parent_sha256:await hash(parent),script:'runs/finalize-colour.mjs',
 script_sha256:await hash('runs/finalize-colour.mjs'),input:{path:movie,...original},before:tags(video(before)),command:['ffmpeg',...mux]}
const {finished_at,error,...draw}=first
const receipt={...draw,id,status:'running',operation:'Native full film with separate bitstream metadata finalization',
 command:'node runs/finalize-colour.mjs --finalize',drawing_command:first.command,packaging:info}
fs.writeFileSync(file,JSON.stringify(receipt,null,2)+'\n',{flag:'wx'})
try{
 execFileSync('ffmpeg',mux,{stdio:['ignore','ignore','inherit']})
 const after=meta(tagged),a=video(after),b=video(before)
 assert.deepEqual(tags(a),['bt709','bt709','bt709','tv'])
 info.after=tags(a)
 assert.deepEqual(after.chapters,before.chapters)
 assert.equal(after.chapters.length,21)
 for(const k of ['width','height','level','profile','codec_name','pix_fmt','r_frame_rate','avg_frame_rate','time_base','nb_frames','duration','field_order'])
  assert.equal(a[k],b[k],k)
 assert.deepEqual([a.width,a.height,a.codec_name,a.profile,a.level,a.pix_fmt,a.avg_frame_rate,a.time_base],[3840,2160,'h264','High',52,'yuv420p','60/1','1/90000'])
 function packets(f,kind){
  return probe(f,['-select_streams',kind+':0','-show_packets','-show_data_hash','sha256',
   '-show_entries','packet=pts,dts,duration,flags,size,data_hash:packet_side_data=skip_samples,discard_padding']).packets
 }
 for(const kind of ['v','a']){
  const lhs=packets(movie,kind),rhs=packets(tagged,kind)
  assert.equal(lhs.length,kind==='v'?5837:4189)
  assert.equal(lhs.length,rhs.length)
  for(let k=0;k<lhs.length;k++)assert.deepEqual(lhs[k],rhs[k],kind+' packet '+k)
  info[k==='v'?'video':'audio']={packets:lhs.length,identical_payloads_flags_sizes_timestamps_and_padding:true,
   packet_table_sha256:createHash('sha256').update(JSON.stringify(lhs)).digest('hex')}
  if(kind==='v'){
   const sorted=rhs.sort((p,q)=>p.pts-q.pts)
   assert.ok(sorted.every((p,j)=>p.pts===1500*j&&p.duration===1500))
   assert.ok(first.keyframes.every(n=>sorted[n].flags.includes('K')))
   receipt.cuts_at_keyframes=first.keyframes.length
  }
 }
 const audio=sourceAudio(tagged,cfg)
 assert.deepEqual(audio,source)
 assert.ok(Math.abs(+a.duration-source.duration)<1/cfg.fps)
 console.log(info.video,info.audio,'Full file decode started')
 await saveJson(file,receipt)
 const log=execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-progress','pipe:1','-stats_period','5','-i',tagged,
  '-map','0:v:0','-map','0:a:0','-fps_mode','passthrough','-f','null','-'],{encoding:'utf8'})
 const n=Number([...log.matchAll(/^frame=(\d+)$/gm)].at(-1)?.[1])
 assert.equal(n,cfg.target_frames)
 assert.ok(log.trim().endsWith('progress=end'))
 const out=await fingerprint(tagged)
 assert.deepEqual(await fingerprint(movie),original)
 assert.equal(await hash(parent),info.parent_sha256)
 assert.equal(await hash(info.script),info.script_sha256)
 fs.mkdirSync('provenance',{recursive:true})
 if(fs.existsSync(pre))throw Error('Already finalized')
 fs.renameSync(movie,pre)
 fs.renameSync(tagged,movie)
 info.input.path=pre
 info.finished_at=now()
 receipt.validation={frame_count:n,video_duration:+a.duration,audio_duration:audio.duration,full_decode:'passed',
   source_audio_packets:'identical',parent_video_packets:'identical',human_review:'pending'}
 receipt.outputs=[{variant:variant.id,generation_id:variant.generation_id,path:movie,...out}]
 receipt.status='completed'
 console.log(receipt.outputs,receipt.validation)
}catch(err){
 receipt.status='failed'
 receipt.error=String(err.message).slice(0,700)
 throw err
}finally{
 receipt.finished_at=now()
 await saveJson(file,receipt)
}
