import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {mkdir, readFile, writeFile} from 'node:fs/promises'
import path from 'node:path'
import {ROOT, loadVersion, inside} from '../../../../../scripts/project.mjs'
import {hash} from '../../../../../scripts/files.mjs'
import {sourceAudio} from '../../../../../scripts/media.mjs'
import {fleet, camera, catches, swaps, fps} from './camera.mjs'
import {duration, frames, beatFrame} from './timeline.mjs'
import {engine, music, filters, mix} from './score.mjs'

export const versionDir = path.resolve(import.meta.dirname,'..')
export const version = path.basename(versionDir), slug = 'starship-fpv'
export const board = path.join(ROOT,'.cache',slug,version+'-board')
export const python = process.env.STARSHIP_PYTHON || path.join(ROOT,'.venv/bin/python')
export const base = path.resolve(versionDir,'../..')
export const parentVersion = 'v001.11'
export const audioId = 'STARSHIP_FPV_AUDIO_V011', audio = 'sources/audio/score-v009.m4a'
export const inputs = {reference:engine,music}
export const geometryFiles = ['camera.mjs','advection.mjs','site.mjs','trajectory.mjs','timeline.mjs',
  'flight16/tracks.json','flight16/flight16-layout.json','flight16/motion.ts','score.mjs']
export const parameters = {
  sample_rate:mix.sample_rate, channels:2, aac_kbps:mix.aac_kbps, duration_seconds:duration,
  music_gain:mix.music_gain, music_range_seconds:mix.music_range_seconds, source_in_sample:mix.source_in_sample,
  onset_ramp_samples:mix.onset_ramp_samples, music_rate:1, fade_out_seconds:mix.fade_out_seconds, bpm:mix.bpm,
  opening_gain:mix.opening_gain, opening_fade_s:mix.opening_fade_s, highpass_hz:mix.highpass_hz,
  inherited_bed_until_s:15.56, replace_by_s:16.45, resume_original_s:47.54,
  trajectories_hz:fps, channels_layout:'stereo', music_ducking_db:0, events:mix.events,
  stages:[
    {name:'booster',id:42,start_s:15.50, cutoff_frame:beatFrame(40), recording_in_s:1.2, rate:.934,
      range_ref_m:44,range_exponent:1.12, near_dbfs:-26.7, high_shelf_db:1.1},
    {name:'ship',id:44,start_s:31.75, cutoff_frame:beatFrame(80), recording_in_s:12.55, rate:1.037,
      range_ref_m:35,range_exponent:1.025, near_dbfs:-24.4, high_shelf_db:1.9}
  ], max_pitch_delta:.058, pan_limit:.56, itd_max_ms:.32, tail_s:.76,
  protection:{band_hz:[190,7400], margin_db:6.5, smooth_s:.155}
}
export async function validateParent() {
  const p=await loadVersion(slug,parentVersion), m=p.manifest, v=m.variants[0]
  assert.equal(m.project_id,'STARSHIP_FPV')
  assert.equal(v.generation_id,'STARSHIP_FPV_V001_R011_001')
  assert.equal(v.output.sha256,'cb34e8a64f18f6dfb3c76f6a7ea4fba1d7cb5e84c842d1f72c4a4952e974a018')
  assert.equal(await hash(inside(p.directory,v.output.path)),v.output.sha256)
  assert.deepEqual([m.settings.target_frames,m.settings.fps,m.settings.duration_seconds],[frames,fps,duration])
  assert.deepEqual(m.settings.music.events,mix.events)
  assert.equal(m.rights.status,'TBD')
  for(const f of geometryFiles) {
    const rel='production/'+f, key=Object.keys(m.data).find(k=>m.data[k]===rel)
    assert(key,rel)
    assert.equal(await hash(inside(versionDir,rel)),m.data_hashes[key],rel)
    assert.equal(await hash(inside(p.directory,rel)),m.data_hashes[key],rel)
  }
  for(const [key,file] of Object.entries({...inputs,audio:m.inputs.audio.path})){
    const i=m.inputs[key], s=p.metadata.sources.find(a=>a.id===i.source_id)
    assert.equal(i.path,file)
    assert.equal(i.path,s.path)
    assert.equal(i.sha256,s.sha256)
    assert.equal(await hash(inside(base,file)),s.sha256)
  }
  assert.equal(sourceAudio(inside(base,m.inputs.audio.path),m.settings).packetHash,v.output.audio_packet_hash)
  return p
}

// Evaluate only the numeric pose functions of the original shot, once per frame.
// The off-centre lens shift is important as each stage moves across a tower.
export function tracks(){
  return parameters.stages.map((stage,j)=>{
    assert.equal(catches[j].id,stage.id)
    assert.equal(Math.round(catches[j].t*fps),stage.cutoff_frame)
    const rows=[]
    for(let frame=Math.round(stage.start_s*fps);frame<=stage.cutoff_frame;frame++){
      const t=frame/fps, paths=fleet(t), lens=camera(t,paths), vehicle=paths.find(s=>s.id===stage.id)
      const v=vehicle.base.clone().sub(lens.eye), d=v.length()
      const front=v.dot(lens.dir), x=v.dot(lens.right)
      const screen=(x/Math.max(.23*d,front)-lens.lateral)/(lens.tan*9/16)
      // Limit the angle while a source is still outside the narrow portrait frame.
      rows.push([frame,d,Math.max(-1,Math.min(1,screen)),vehicle.alpha,vehicle.length,v.dot(vehicle.axis)/d])
    }
    assert.equal(rows.at(-1)[3],0)
    const nearest=rows.reduce((a,b)=>a[1]<=b[1]?a:b)
    return {name:stage.name,visible_from_s:swaps[j],nearest_frame:nearest[0],distance_m:nearest[1],
      columns:['frame','distance_m','screen_x','throttle','plume_m','axis_cos'],rows}
  })
}
export function destination(id){
  assert.match(id,/^[a-z][a-z0-9-]{0,30}$/)
  return inside(board,id)
}
const run=(app,args)=>execFileSync(app,args,{cwd:ROOT,encoding:'utf8',maxBuffer:4e6})
const ffargs=['-nostdin','-v','error','-xerror','-n']
export async function audition(id){
  const parent=await validateParent()
  const v=await loadVersion(slug,version)
  assert.equal(v.manifest.status,'draft')
  const dir=destination(id)
  await mkdir(board,{recursive:true})
  await mkdir(dir)
  const dest=file=>inside(dir,file)
  const config={parameters,tracks:tracks()}
  await writeFile(dest('motion.json'),JSON.stringify(config)+'\n',{flag:'wx'})
  const hz=String(parameters.sample_rate)
  // Split the music BEFORE the old mix, so the new passes replace the old ones.
  const graph=filters().replace('[music][foley]amix','[music]asplit=2[before][song];[before][foley]amix')
  const stem=(tag,name)=>['-map',tag,'-ar',hz,'-ac','2','-f','f32le',dest(name+'.raw')]
  run('ffmpeg',[...ffargs,'-i',inside(base,music),'-i',inside(base,engine),'-filter_complex',graph,
    ...stem('[score]','old'),...stem('[song]','song'),...stem('1:a:0','rocket')])
  console.log(run(python,[path.join(import.meta.dirname,'mixer.py'),dir]).trim())
  const track=dest('audition.m4a')
  run('ffmpeg',[...ffargs,'-f','f32le','-ar',hz,'-ac','2','-i',dest('mix.raw'),'-map_metadata','-1','-map_chapters','-1',
    '-c:a','aac','-profile:a','aac_low','-b:a',mix.aac_kbps+'k','-ar',hz,'-ac','2','-movie_timescale',hz,'-movflags','+faststart',track])
  const files={}
  for(const name of ['motion.json','old.raw','song.raw','rocket.raw','returns.raw','mix.raw','audition.m4a','mix.json'])files[name]=await hash(dest(name))
  const deps={}
  for(const name of [...geometryFiles,'spatial.mjs','mixer.py'])deps[name]=await hash(inside(import.meta.dirname,name))
  const report={status:'completed',created_at:new Date().toISOString(),audition:id,version,
    tools:{node:process.version,ffmpeg:run('ffmpeg',['-version']).split('\n')[0],
      python:run(python,['-V']).trim()},inputs:{reference:parent.manifest.inputs.reference,music:parent.manifest.inputs.music},
    parameters,files,dependencies:deps,meters:JSON.parse(await readFile(dest('mix.json'),'utf8')),
    audio:sourceAudio(track,parent.manifest.settings)}
  await writeFile(dest('audition.json'),JSON.stringify(report,null,2)+'\n',{flag:'wx'})
  console.log(report.audio)
}
if(process.argv[1]&&path.resolve(process.argv[1])===import.meta.filename){
  assert.equal(process.argv.length,4)
  assert.equal(process.argv[2],'--audition')
  await audition(process.argv[3])
}
