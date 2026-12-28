// Check the actual encoded movie, including edit lists and AAC packet timing.
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {join} from 'node:path'
import {readFileSync,readdirSync,writeFileSync,existsSync,mkdirSync} from 'node:fs'
import assert from 'node:assert/strict'
import {hash} from '../../../../../scripts/files.mjs'
import {src,version,release,project} from './build.mjs'
import {audio,referenceHash,parentHash,sourceHash,packetHash,width,height} from './score.mjs'
import {frames,duration,fps,events} from './timeline.mjs'

const json=p=>JSON.parse(readFileSync(p))
const runs=join(version,'runs')
const [runName]=readdirSync(runs).filter(p=>/^RUN_.*\.json$/.test(p))
const run=json(join(runs,runName))
const evidence=join(runs,'playback.json')
assert(!existsSync(evidence))
assert.equal(run.status,'completed')
assert.equal(run.outputs.length,1)
const out=run.outputs[0], movie=join(version,out.path)
const master=join(project,audio), original=join(project,'versions/v001.12')
const previous=join(original,json(join(original,'manifest.json')).variants[0].output.path)
const hd=join(project,'versions/v001.14')
const parent=join(hd,json(join(hd,'manifest.json')).variants[0].output.path)
assert.equal(await hash(parent),parentHash)
assert.equal(await hash(import.meta.filename),run.data_hashes.production_proof_mjs)
assert.equal(await hash(join(src,'playback.swift')),run.data_hashes.production_playback_swift)
assert.equal(await hash(movie),out.sha256)
assert.equal(await hash(master),sourceHash)
assert.equal(await hash(previous),referenceHash)
assert.equal(out.audio_packet_hash,packetHash)
const probe=(file,params)=>JSON.parse(execFileSync('ffprobe',['-v','error',...params,'-of','json',file],
  {maxBuffer:16*1024*1024}))
const packets=file=>probe(file,['-select_streams','a:0','-show_packets',
  '-show_entries','packet=pts,dts,duration,size,data_hash','-show_data_hash','sha256']).packets
const stream=packets(movie)
assert.equal(stream.length,2716)
for(const other of [master,previous,parent]){
  const expected=packets(other)
  assert.equal(stream.length,expected.length)
  for(let i=0;i<stream.length;i++)assert.deepEqual(stream[i],expected[i],'AAC packet '+i)
}
const {streams}=probe(movie,['-show_streams'])
const v=streams.find(s=>s.codec_type==='video'),a=streams.find(s=>s.codec_type==='audio')
assert.deepEqual([v.width,v.height,v.avg_frame_rate,v.pix_fmt,v.color_space,v.color_range],
  [width,height,fps+'/1','yuv420p','bt709','tv'])
assert.deepEqual([a.sample_rate,a.channels,a.channel_layout,a.time_base],['48000',2,'stereo','1/48000'])
assert.deepEqual([Number(v.start_time),Number(a.start_time),Number(v.duration),Number(a.duration)],[0,0,duration,duration])
const decoded=probe(movie,['-select_streams','v:0','-show_frames','-show_entries','frame=pts,key_frame']).frames
const [num,den]=v.time_base.split('/').map(Number)
assert.equal(decoded.length,frames)
decoded.forEach((f,i)=>assert.equal(f.pts*num*fps,i*den,'Video timestamp '+i))
const keys=events.map(e=>({frame:e.frame,keyframe:decoded[e.frame].key_frame===1}))
console.log('Verified all',decoded.length,'picture times and',stream.length,'AAC packets against v001.14, v001.12 and the master')
const swift=join(release,'native-playback'), modules=join(release,'swift-modules')
mkdirSync(modules,{recursive:true})
execFileSync('xcrun',['swiftc','-module-cache-path',modules,join(src,'playback.swift'),'-o',swift],{stdio:'inherit'})
const playback=JSON.parse(execFileSync(swift,[movie],{encoding:'utf8',timeout:170000}))
assert.equal(playback.status,'passed')
assert.equal(playback.errors,0)
assert.equal(playback.seeks.length,10)
assert(playback.checkpoints.at(-1)>=duration-.001)
assert(playback.checkpoints.every((t,i,arr)=>!i || t>=arr[i-1]))
const result={time:new Date().toISOString(),project_id:run.project_id,version:run.version,run_id:run.id,
  path:out.path,sha256:out.sha256,generated_by:run.data_hashes.production_proof_mjs,
  video:{width,height,fps,profile:v.profile,level:v.level,frames,first_pts:decoded[0].pts,last_pts:decoded.at(-1).pts,time_base:v.time_base,
    constant_interval:'1/60 s',events:keys,start_s:+v.start_time,duration_s:+v.duration},
  audio:{packets:stream.length,packet_hash:packetHash,timeline_hash:createHash('sha256').update(JSON.stringify(stream)).digest('hex'),
    compared_with:[sourceHash,referenceHash,parentHash],timestamps_and_payloads:'identical',sample_rate:+a.sample_rate,
    layout:a.channel_layout,start_s:+a.start_time,duration_s:+a.duration},playback}
writeFileSync(evidence,JSON.stringify(result,null,2)+'\n',{flag:'wx'})
console.log(playback.engine,playback.duration,playback.status,playback.seeks.length,'seeks')
