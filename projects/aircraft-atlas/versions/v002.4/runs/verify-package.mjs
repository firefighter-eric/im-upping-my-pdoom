// Verify the two already written MP4 files and finish the original full film.
// The previous standalone tag writer stopped on a JS identifier in its report.
// This program cannot render, mux or encode. It only reads, checks and files.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {loadVersion,outputIdentity,saveJson} from '../../../../../scripts/project.mjs'
import {rendererFiles} from '../../../../../scripts/renderer.mjs'
import {sourceAudio} from '../../../../../scripts/media.mjs'

process.chdir(path.dirname(import.meta.dirname))
const v=await loadVersion('aircraft-atlas','v002.4'),m=v.manifest,cfg=m.settings,variant=m.variants[0]
const movie=outputIdentity(m,variant).path
const read=p=>JSON.parse(fs.readFileSync(p))
const pre='provenance/first-mux.mp4',candidate=movie.replace('.mp4','.tagged.partial.mp4')
const archive=process.argv[2]==='--finish'
const original=archive?movie:pre,finished=archive?candidate:movie
const prior='runs/RUN_20270102095124587_ATLAS_PACKAGE.json',attempt=read(prior)
const pkg=attempt.packaging,render=read(pkg.parent_receipt),story=read(m.data.storyboard)
const now=()=>new Date().toISOString()
assert.equal(attempt.status,'failed')
assert.equal(render.status,'failed')
assert.equal(attempt.error,'k is not defined')
assert.equal(pkg.parent_sha256,await hash(pkg.parent_receipt))
assert.equal(pkg.script_sha256,await hash(pkg.script))
assert.equal(render.id,pkg.parent_run_id)
assert.equal(render.project_id,m.project_id)
assert.equal(render.version,m.version)
assert.deepEqual(render.settings,cfg)
assert.deepEqual(render.request,m.request)
assert.equal(render.timing.sha256,await hash(render.timing.path))
assert.equal(render.treatment_sha256,await hash('TREATMENT.md'))
assert.deepEqual(render.renderer_files,await rendererFiles(v))
assert.deepEqual(render.keyframes,story.shots.map(s=>s.from))
assert.deepEqual(render.chapters,story.chapters)
for(const [key,f] of Object.entries(m.data))assert.equal(render.data_hashes[key],await hash(f))
for(const input of Object.values(m.inputs))assert.equal(input.sha256,await hash('../../'+input.path))
assert.equal(pkg.input.sha256,await hash(original))
const tagHash=await fingerprint(finished)
const probe=(file,options)=>JSON.parse(execFileSync('ffprobe',['-v','error',...options,'-of','json',file],{maxBuffer:20e6}))
const meta=file=>probe(file,['-show_chapters','-show_streams'])
const before=meta(original),after=meta(finished),video=after.streams.find(s=>s.codec_type==='video')
assert.deepEqual(before.chapters,after.chapters)
for(const [j,chapter] of after.chapters.entries()){
 const s=story.chapters[j]
 assert.equal(s.title,chapter.tags.title)
 assert.ok(Math.abs(s.frame/60-chapter.start_time)<.001&&Math.abs(s.end/60-chapter.end_time)<.001)
}
assert.equal(after.chapters.length,21)
assert.deepEqual([video.codec_name,video.width,video.height,video.avg_frame_rate,video.r_frame_rate,video.profile,video.level,video.pix_fmt,
 video.color_primaries,video.color_transfer,video.color_space,video.color_range,video.time_base,video.field_order],
 ['h264',3840,2160,'60/1','60/1','High',52,'yuv420p','bt709','bt709','bt709','tv','1/90000','progressive'])
const verified={started_at:now(),script:'runs/verify-package.mjs',script_sha256:await hash('runs/verify-package.mjs'),
 package_receipt:prior,package_receipt_sha256:await hash(prior),step:'Verify existing stream copy and finalize the one full draw. No render or re-encode.'}
for(const kind of ['v','a']){
 const packets=f=>probe(f,['-select_streams',kind+':0','-show_packets','-show_data_hash','sha256','-show_entries',
  'packet=pts,dts,duration,flags,size,data_hash:packet_side_data=skip_samples,discard_padding']).packets
 const a=packets(original),b=packets(finished)
 assert.equal(a.length,kind==='v'?5837:4189)
 assert.equal(a.length,b.length)
 for(let i=0;i<a.length;i++)assert.deepEqual(a[i],b[i],kind+' packet '+i)
 const summary={packets:b.length,identical_payloads_flags_sizes_timestamps_and_padding:true,packet_table_sha256:createHash('sha256').update(JSON.stringify(b)).digest('hex')}
 if(kind==='v'){
  verified.video=summary
  const pts=b.slice().sort((a,b)=>a.pts-b.pts)
  assert.ok(pts.every((p,i)=>p.pts===1500*i&&p.duration===1500))
  assert.ok(render.keyframes.every(n=>pts[n].flags.includes('K')))
 }else verified.audio=summary
}
const audio=sourceAudio(finished,cfg)
assert.deepEqual(audio,sourceAudio('../../'+m.inputs.audio.path,cfg))
assert.equal(audio.packetHash,render.audio_packet_hash)
assert.ok(Math.abs(+video.duration-audio.duration)<1/cfg.fps)
console.log(verified.video,verified.audio)
if(!archive){console.log('Packet verification passed');process.exit(0)}
assert.ok(m.status==='draft'&&!variant.output&&!fs.existsSync(pre))
const id='RUN_'+verified.started_at.replace(/\D/g,'')+'_ATLAS_VERIFIED',file='runs/'+id+'.json'
const {error,finished_at,...take}=render
const receipt={...take,id,operation:'One full native draw, explicit colour metadata in stream copy, independent delivery verification',
 command:'node runs/verify-package.mjs --finish',drawing_command:render.command,status:'running',packaging:{...pkg,first_archive:pre},verification:verified}
fs.writeFileSync(file,JSON.stringify(receipt,null,2)+'\n',{flag:'wx'})
try{
 const log=execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-progress','pipe:1','-stats_period','5','-i',finished,
  '-map','0:v:0','-map','0:a:0','-fps_mode','passthrough','-f','null','-'],{encoding:'utf8'})
 const frames=Number([...log.matchAll(/^frame=(\d+)$/gm)].at(-1)?.[1])
 assert.equal(frames,cfg.target_frames)
 assert.ok(log.trim().endsWith('progress=end'))
 assert.deepEqual(await fingerprint(finished),tagHash)
 assert.equal(await hash(original),pkg.input.sha256)
 assert.equal(verified.script_sha256,await hash(verified.script))
 assert.equal(verified.package_receipt_sha256,await hash(prior))
 assert.ok(!fs.existsSync(pre))
 fs.renameSync(original,pre)
 fs.renameSync(finished,movie)
 verified.finished_at=now()
 receipt.cuts_at_keyframes=render.keyframes.length
 receipt.validation={frame_count:frames,video_duration:+video.duration,audio_duration:audio.duration,full_decode:'passed',
  source_audio_packets:'identical',parent_video_packets:'identical',human_review:'pending'}
 receipt.outputs=[{variant:variant.id,generation_id:variant.generation_id,path:movie,...tagHash}]
 receipt.status='completed'
 console.log(receipt.outputs,receipt.validation)
}catch(e){
 receipt.status='failed'
 receipt.error=String(e.message).slice(0,750)
 throw e
}finally{
 receipt.finished_at=now()
 await saveJson(file,receipt)
}
