// Check the saved evidence against one another and against the movie.
// Run with --record once after playback. Without it, verify all file hashes.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import vm from 'node:vm'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'

process.chdir(path.dirname(import.meta.dirname))
const load=p=>JSON.parse(fs.readFileSync(p))
const m=load('manifest.json'),v=m.variants[0],cfg=m.settings
const {chapters,shots}=load(m.data.storyboard)
const watch=fs.readFileSync('watch.html','utf8')
const script=watch.match(/<script>([\s\S]*?)<\/script>/)[1]
new vm.Script(script)
const names=shots[0].directory
const cells=JSON.parse(script.match(/^const chapters=(.*)$/m)[1])
assert.deepEqual(cells,chapters.map(({frame,end},i)=>({name:names[i],frame,end})))
assert.ok(script.includes('const rate='+cfg.fps+','))
assert.ok(shots.every(s=>!JSON.stringify(s).match(/进气|排气/)))
const inputs=load('runs/inputs-verified.json'),models=load(m.data.materials).models
assert.equal(inputs.script_sha256,await hash('runs/verify-inputs.mjs'))
assert.equal(inputs.models.length,20)
assert.equal(inputs.frames,cfg.target_frames)
assert.equal(inputs.shots.length,shots.length)
assert.equal(inputs.materials,1169)
for(const [i,row] of models.entries()){
 const raw=inputs.models[i]
 assert.deepEqual([raw.id,raw.channels,raw.checkedColors,raw.vertices,raw.material_records],
   [row.id,'passed',row.counts.colorVertices,row.counts.vertices,row.counts.materials])
}
const sums=Object.fromEntries(Object.keys(models[0].counts).map(k=>[k,models.reduce((n,r)=>n+r.counts[k],0)]))
const stress=load('runs/stress-stats.json')
assert.equal(stress.source_sha256,await hash('runs/stress.csv'))
assert.deepEqual([stress.history_resets,stress.all_samples.frames],[8,192])
const stressHashes=fs.readFileSync('runs/stress.md5','utf8').trim().split('\n').filter(l=>l.startsWith('0,')).map(l=>l.split(',').at(-1).trim())
assert.equal(stressHashes.length,192)
assert.equal(new Set(stressHashes).size,192)
if(process.argv.includes('--preflight')){
 console.log('Static viewer, model data, frame table and stress checks passed',sums)
 process.exit(0)
}
const out=v.output,run=load('runs/'+out.run_id+'.json')
const clock=load('runs/timing-stats.json'),d=load('runs/directory.json')
const i=load('runs/inspection.json'),p=load('runs/playback.json')
for(const e of [run,inputs,i])assert.deepEqual([e.project_id,e.version,e.variant],[m.project_id,m.version,v.id])
assert.ok(['review','approved','superseded'].includes(m.status))
assert.equal(run.packaging.parent_run_id,inputs.run_id)
assert.equal(run.packaging.parent_sha256,await hash(run.packaging.parent_receipt))
assert.equal(run.packaging.script_sha256,await hash(run.packaging.script))
assert.equal(run.verification.script_sha256,await hash(run.verification.script))
assert.equal(run.verification.package_receipt_sha256,await hash(run.verification.package_receipt))
assert.ok(run.verification.video.identical_payloads_flags_sizes_timestamps_and_padding)
assert.ok(run.verification.audio.identical_payloads_flags_sizes_timestamps_and_padding)
assert.equal(run.verification.video.packets,5837)
assert.equal(run.verification.audio.packets,4189)
assert.equal(run.status,'completed')
assert.equal(run.validation.full_decode,'passed')
assert.equal(run.validation.source_audio_packets,'identical')
assert.deepEqual(run.settings,cfg)
assert.equal(cfg.render_mode,'fast')
assert.ok(cfg.ray_tracing&&cfg.native_metalfx&&!cfg.temporal_upscaling)
assert.equal(i.script_sha256,await hash('runs/inspect.mjs'))
const actual=await fingerprint(out.path)
assert.equal(out.size_bytes,actual.size_bytes)
for(const val of [run.outputs[0].sha256,out.sha256,i.output_sha256,d.output_sha256])assert.equal(val,actual.sha256)
assert.ok(watch.includes('src="'+out.path+'"')&&watch.includes('href="'+out.path+'"'))
assert.deepEqual([out.width,out.height,out.frame_rate,out.frame_count],[3840,2160,'60/1',5837])
assert.equal(clock.source_sha256,await hash('runs/timing.csv'))
assert.equal(clock.source_sha256,run.timing.sha256)
assert.equal(clock.history_resets,shots.length)
assert.equal(clock.all_samples.frames,out.frame_count)
assert.equal(d.tested_frames,out.frame_count)
assert.equal(d.errors.length,0)
assert.deepEqual(d.changes.map(r=>r.frame),chapters.map(c=>c.frame))
assert.equal(i.bad_timestamps,0)
assert.equal(i.cuts_at_keyframes,shots.length)
assert.equal(i.chapters.length,chapters.length)
assert.equal(i.audio_packets,4189)
assert.equal(new Set(i.audio_detail_sha256).size,1)
// The two-plane comparison stops dollying at 43% of its duration. Validate
// the sole low-motion warning against the camera move AND decoded 4K frames.
const duo=shots.find(s=>s.duo)
const [start,duration,end]=['start','duration','end'].map((label,index)=>{
 const prefix='lavfi.freezedetect.freeze_'+label+': '
 const line=i.motion_check.detected[index]
 assert.ok(line.startsWith(prefix))
 return Number(line.slice(prefix.length))
})
assert.equal(i.motion_check.detected.length,3)
assert.ok(Math.abs(start+duration-end)<.00001)
const first=Math.round(start*cfg.fps),last=Math.round(end*cfg.fps)
const rest=duo.from+Math.ceil((duo.to-duo.from-1)*.43)
assert.ok(Math.abs(first-rest)<=1&&last<=duo.to&&last>=duo.to-8)
const full=fs.readFileSync('runs/wing-and-end.sha256','utf8').trim().split('\n').filter(s=>s.startsWith('0,')).map((row,j)=>{
 const [,dts,pts,length,bytes,digest]=row.split(',').map(s=>s.trim())
 assert.deepEqual([+dts,+pts,+length,+bytes],[j,j,1,cfg.width*cfg.height*1.5])
 assert.match(digest,/^[a-f0-9]{64}$/)
 return digest
})
assert.equal(full.length,out.frame_count-duo.from)
const stillCamera=full.slice(first-duo.from,last-duo.from+1)
assert.equal(stillCamera.length,last-first+1)
assert.equal(new Set(stillCamera).size,stillCamera.length)
const duplicates=full.flatMap((value,j)=>full.indexOf(value)===j?[]:[duo.from+j])
assert.ok(duplicates.every(n=>d.black_tail_frames.includes(n)))
assert.ok(i.motion_check.nonunique_downsampled_frames.every(n=>d.black_tail_frames.includes(n)))
assert.ok(d.black_tail_frames.every(n=>n>=out.frame_count-15))
assert.equal(p.status,'passed')
assert.equal(p.errors,0)
assert.equal(p.rate,1)
assert.equal(p.muted,true)
assert.ok(Math.abs(p.duration-out.duration_seconds)<.001)
assert.deepEqual(p.chapterTargets,chapters.map(c=>c.frame/cfg.fps))
assert.ok(p.checkpoints.every((t,j)=>j===0||t>=p.checkpoints[j-1]))
assert.ok(p.checkpoints.at(-1)>=p.duration-.001)
assert.equal(p.seeks.length,38)
assert.ok(p.seeks.every(([t,a,b])=>Math.abs(a-t)<.017&&b-a>=.26))
const files={}
if(run.log&&fs.existsSync(run.log.path))assert.equal(await hash(run.log.path),run.log.sha256)
const evidence=fs.readdirSync('runs').sort().filter(s=>!s.startsWith('.')&&!s.endsWith('.log')&&s!=='quality.json')
for(const name of ['watch.html','QA.md',...evidence.map(s=>'runs/'+s)]){
 files[name]=await fingerprint(name)
}
const proof={
 project_id:m.project_id,version:m.version,variant:v.id,generation_id:v.generation_id,run_id:run.id,
 output_sha256:out.sha256,size_bytes:out.size_bytes,files,
 initial_render_run_id:inputs.run_id,colour_tags:run.packaging.after,
 retained_first_mux:{path:run.packaging.first_archive,sha256:run.packaging.input.sha256},
 film:cfg,media:i.media,models:models.length,attributes:sums,
 out_of_range_source_colors:inputs.models.flatMap(r=>r.outOfUnitRange.map(c=>({id:r.id,...c}))),
 airflow_shots:inputs.shots.filter(s=>s.flow_frames>0).map(s=>s.index),
 measured:{stress:stress.all_samples,render:clock.all_samples,history_resets:clock.history_resets,
  draw_and_encode_s:(Date.parse(run.drawing_end)-Date.parse(run.drawing_start))/1000,
  run_including_validation_s:(Date.parse(run.finished_at)-Date.parse(run.started_at))/1000},
 frame_count:i.frames,chapters:i.chapters.length,cuts_at_keyframes:i.cuts_at_keyframes,
 full_decode:run.validation.full_decode,motion:i.motion_check,packet_count:i.audio_packets,
 motion_review:{shot:shots.indexOf(duo),first,last,full_resolution_distinct_frames:stillCamera.length,
  design:'Wingspan comparison, camera rests after the zoom',duplicates_in_final_fade:duplicates},
 audio:i.identical_payloads_sizes_times_and_padding,frame_timestamp_errors:i.bad_timestamps,
 visible_rail_frames:d.visible_frames,directory_errors:d.errors.length,black_tail:d.black_tail_frames,
 playback:{engine:p.engine,muted:p.muted,full_playback:p.status,checkpoints:p.checkpoints.length,seeks:p.seeks.length,errors:p.errors},
 human_review:'pending',rights:m.rights.status,release:'local review only'
}
if(process.argv.includes('--record')){
 fs.writeFileSync('runs/quality.json',JSON.stringify({...proof,checked_at:new Date().toISOString()},null,2)+'\n',{flag:'wx'})
}else{
 const {checked_at,...saved}=load('runs/quality.json')
 assert.ok(Number.isFinite(Date.parse(checked_at)))
 assert.deepEqual(proof,saved)
}
console.log('Verified',actual.sha256,Object.keys(files).length,'evidence files')
