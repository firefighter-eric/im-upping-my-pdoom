// Original frames on both sides, native size and synchronized by common timestamps.
import {execFileSync} from 'node:child_process'
import {existsSync,readFileSync,renameSync,writeFileSync} from 'node:fs'
import {resolve} from 'node:path'
import assert from 'node:assert/strict'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'
import {outputIdentity,ROOT} from '../../../../../scripts/project.mjs'
import {frames,fps,duration} from './timeline.mjs'

export function selection(count){
  assert.equal(count,frames)
  return Array.from({length:frames},(_,i)=>i)
}
export async function pair(left,right,path,folder,count) {
  const list=selection(count)
  const binary=resolve(folder,'header'),png=resolve(folder,'versions.png')
  execFileSync('xcrun',['swiftc','-module-cache-path',resolve(folder,'swift-modules'),
    resolve(import.meta.dirname,'header.swift'),'-o',binary])
  execFileSync(binary,[folder])
  const graph='[0:v][1:v]hstack=inputs=2:shortest=1[pair];'+
    '[2:v]scale=out_color_matrix=bt709:out_range=limited,format=yuv420p[top];'+
    '[top][pair]vstack=inputs=2:shortest=1[review]'
  const encoding=['-c:v','libx264','-crf','12','-preset','medium','-g','90','-pix_fmt','yuv420p',
    '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:a','copy',
    '-movie_timescale','48000','-movflags','+faststart']
  const base=['-nostdin','-v','error','-xerror']
  execFileSync('ffmpeg',[...base,'-i',left,'-i',right,'-framerate',String(fps),'-loop','1','-i',png,
    '-filter_complex',graph,'-map','[review]','-map','1:a:0',...encoding,'-n',path],{stdio:'inherit'})
  return {graph,encoding,header_sha256:await hash(png),left_frame_index:list}
}

async function main(){
  const dir=resolve(import.meta.dirname,'..'),parent=resolve(dir,'../v001.10')
  const read=file=>JSON.parse(readFileSync(file))
  const m=read(resolve(dir,'manifest.json')),prior=read(resolve(parent,'manifest.json'))
  assert.equal(m.version,'v001.11')
  assert.equal(prior.settings.target_frames,frames)
  assert.deepEqual(m.inputs.audio,prior.inputs.audio)
  assert.equal(m.data_hashes.production_trajectory_mjs,prior.data_hashes.production_trajectory_mjs)
  assert.equal(m.data_hashes.production_timeline_mjs,prior.data_hashes.production_timeline_mjs)
  assert.equal(m.settings.target_frames,frames)
  const before=prior.variants[0].output,after=outputIdentity(m,m.variants[0])
  const run=read(resolve(dir,'runs',process.argv[2]))
  assert.equal(run.status,'completed')
  assert.equal(run.generation_id,after.id)
  const left=resolve(parent,before.path),right=resolve(dir,after.path)
  assert.equal(await hash(left),before.sha256)
  assert.equal(await hash(right),run.outputs[0].sha256)
  for(const key of ['production_compare_mjs','production_timeline_mjs','production_header_swift'])
    assert.equal(await hash(resolve(dir,m.data[key])),m.data_hashes[key])
  const clip=resolve(dir,'../..',m.inputs.audio.path)
  assert.equal(await hash(clip),m.inputs.audio.sha256)
  const audio=sourceAudio(clip,m.settings)
  const name='outputs/starship-v001.10-vs-v001.11.mp4'
  const result=resolve(dir,name),partial=result+'.partial.mp4'
  assert(!existsSync(result)&&!existsSync(partial))
  const details=await pair(left,right,partial,resolve(ROOT,'.cache/starship-fpv',m.version),frames)
  inspectVideo(partial,{...m.settings,width:1440,height:1376},audio)
  execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',partial,'-f','null','-'],{stdio:'inherit'})
  renameSync(partial,result)
  const report={project_id:m.project_id,version:m.version,role:'side-by-side-review',time:new Date().toISOString(),
    run_id:run.id,source_generation_id:after.id,frame_ranges_half_open:true,
    left:{version:prior.version,sha256:before.sha256,selection:'same frame index throughout'},
    right:{version:m.version,sha256:run.outputs[0].sha256,frames:[0,frames]},
    ...details,duration_seconds:duration,width:1440,height:1376,fps,frame_count:frames,full_decode:'passed',
    audio_packet_hash:audio.packetHash,output:{path:name,...await fingerprint(result)}}
  writeFileSync(resolve(dir,'runs/comparison.json'),JSON.stringify(report,null,2)+'\n',{flag:'wx'})
  console.log(report.output)
}
if(process.argv[1]&&resolve(process.argv[1])===import.meta.filename)await main()
