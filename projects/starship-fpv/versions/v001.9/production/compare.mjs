// Native-size review comparison. Only the left panel holds its last frame
// for four seconds. The new shot and its full AAC stream continue untouched.
import {execFileSync} from 'node:child_process'
import {existsSync, readFileSync, renameSync, writeFileSync} from 'node:fs'
import {resolve} from 'node:path'
import assert from 'node:assert/strict'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'
import {outputIdentity} from '../../../../../scripts/project.mjs'

const dir=resolve(import.meta.dirname,'..'),parent=resolve(dir,'../v001.7')
const read=file=>JSON.parse(readFileSync(file))
const m=read(resolve(dir,'manifest.json')),prior=read(resolve(parent,'manifest.json'))
assert.equal(m.version,'v001.9')
assert.equal(prior.settings.target_frames,2760)
assert.equal(m.settings.target_frames,3000)
const before=prior.variants[0].output,after=outputIdentity(m,m.variants[0])
const run=read(resolve(dir,'runs',process.argv[2]))
assert.equal(run.status,'completed')
assert.equal(run.generation_id,after.id)
const left=resolve(parent,before.path),right=resolve(dir,after.path)
assert.equal(await hash(left),before.sha256)
assert.equal(await hash(right),run.outputs[0].sha256)
assert.equal(await hash(import.meta.filename),m.data_hashes.production_compare_mjs)
const clip=resolve(dir,'../..',m.inputs.audio.path)
assert.equal(await hash(clip),m.inputs.audio.sha256)
const audio=sourceAudio(clip,m.settings)
const name='outputs/starship-v001.7-vs-v001.9.mp4'
const result=resolve(dir,name),partial=result+'.partial.mp4'
assert(!existsSync(result)&&!existsSync(partial))
const graph='[0:v]setpts=PTS-STARTPTS,tpad=stop_mode=clone:stop=240[left];'+
  '[1:v]setpts=PTS-STARTPTS[right];[left][right]hstack=inputs=2:shortest=1[pair]'
const encoding=['-c:v','libx264','-crf','12','-preset','medium','-g','90','-pix_fmt','yuv420p',
  '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:a','copy','-movflags','+faststart']
execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',left,'-i',right,'-filter_complex',graph,
  '-map','[pair]','-map','1:a:0',...encoding,'-n',partial],{stdio:'inherit'})
inspectVideo(partial,{...m.settings,width:1440},audio)
execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',partial,'-f','null','-'],{stdio:'inherit'})
renameSync(partial,result)
const report={project_id:m.project_id,version:m.version,role:'side-by-side-review',time:new Date().toISOString(),
  run_id:run.id,source_generation_id:after.id,frame_ranges_half_open:true,
  left:{version:prior.version,sha256:before.sha256,frames:[0,2760],hold_last_frame:[2760,3000]},
  right:{version:m.version,sha256:run.outputs[0].sha256,frames:[0,3000]},
  graph,encoding,duration_seconds:50,width:1440,height:1280,fps:60,frame_count:3000,full_decode:'passed',
  audio_packet_hash:audio.packetHash,output:{path:name,...await fingerprint(result)}}
writeFileSync(resolve(dir,'runs/comparison.json'),JSON.stringify(report,null,2)+'\n',{flag:'wx'})
console.log(report.output)
