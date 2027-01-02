// Package the two lossless, equally timed image streams for review.
import fs from 'node:fs'
import path from 'node:path'
import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
import {cache} from './rig.mjs'
import {hash} from '../../../../../scripts/files.mjs'
process.chdir(path.dirname(import.meta.dirname))
const cfg=JSON.parse(fs.readFileSync('data/compare.json'))
const r=JSON.parse(fs.readFileSync('runs/studies.json'))
assert.equal(r.status,'completed')
assert.equal(cfg.length,r.shots.length)
const now=()=>new Date().toISOString()
const out='runs/materials.mp4',sync='runs/sync.mp4'
const before=cache+'/before.mkv',after=cache+'/after.mkv'
for(const f of [out,sync,'runs/comparison.json'])assert.ok(!fs.existsSync(f))
for(const [i,f] of [before,after].entries())assert.equal(await hash(f),r.passes[i].sha256)
const job=(cmd,args)=>execFileSync(cmd,args,{stdio:'inherit'})
const ff=(...args)=>job('ffmpeg',['-nostdin','-xerror','-v','error','-n',...args])
const meta={project_id:r.project_id,version:r.version,variant:r.variant,purpose:'muted visual comparison',
  started:now(),fps:30,frames:r.frames,inputs:{},outputs:{},chapters:[]}
for(const f of ['production/compare.mjs','production/captions.swift','data/compare.json','runs/studies.json'])meta.inputs[f]=await hash(f)
const tool=cache+'/captions'
job('xcrun',['swiftc','-module-cache-path',cache+'/title-modules','production/captions.swift','-o',tool])
job(tool,[cache])
let start=0
const filters=['[0:v]settb=1/30,setpts=N,crop=1280:640:0:16,split[p0][a0]',
 '[1:v]settb=1/30,setpts=N,crop=1280:640:0:16,split[p1][a1]',
 '[p0][p1]vstack,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[sync]',
 ...[0,1].map(i=>'[a'+i+']crop=742:640:269:0,scale=640:552:flags=lanczos,setsar=1,format=rgb24[b'+i+']'),
 '[b0][b1]hstack,pad=1280:720:0:84[cut0]']
for(const [i,c] of cfg.entries()){
 const s=r.shots[i]
 assert.deepEqual([c.plane,c.part,c.frames],[s.id===2?'C919':'F-35B',s.desc,s.to-s.from])
 const end=start+c.frames
 meta.chapters.push({...c,start,end})
 filters.push('[cut'+i+']['+(2+i)+":v]overlay=format=rgb:eof_action=repeat:enable='between(n,"+start+','+(end-1)+")'[cut"+(i+1)+']')
 start=end
}
assert.equal(start,r.frames)
filters.push('[cut6]scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[compare]')
meta.filter_graph=filters.join(';')
const keys=meta.chapters.map(c=>(c.start/30).toFixed(9)).join(',')
const h264=['-an','-c:v','libx264','-preset','fast','-crf','13','-r','30','-fps_mode','cfr',
 '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-video_track_timescale','90000',
 '-force_key_frames',keys,'-movflags','+faststart']
const file='runs/comparison.json'
const write=(flag='w')=>fs.writeFileSync(file,JSON.stringify(meta,null,2)+'\n',{flag})
meta.status='running'
write('wx')
try{
 ff('-i',before,'-i',after,...cfg.flatMap((_,i)=>['-i',cache+'/title-'+i+'.png']),
    '-filter_complex',meta.filter_graph,'-map','[compare]',...h264,out,'-map','[sync]',...h264,sync)
 for(const f of [out,sync]){
  const probe=JSON.parse(execFileSync('ffprobe',['-v','error','-count_frames','-show_streams','-of','json',f]))
  assert.equal(probe.streams.length,1)
  const {codec_name:codec,nb_read_frames,width,height,avg_frame_rate:fps,duration}=probe.streams[0]
  assert.deepEqual([codec,+nb_read_frames,width,height,fps,+duration],['h264',522,1280,f===sync?1280:720,'30/1',17.4])
  ff('-i',f,'-map','0:v:0','-f','null','-')
  meta.outputs[f]={width,height,fps,frames:+nb_read_frames,duration:+duration,sha256:await hash(f),full_decode:'passed'}
 }
 const files=['C919','engine','C919-light','F-35B','nozzle','F-35B-light']
 for(const [i,c] of meta.chapters.entries()){
  const f='runs/'+files[i]+'.png'
  const pos=(c.start+c.poster)/30
  ff('-ss',pos.toFixed(8),'-i',out,'-frames:v','1',f)
  c.posterPath=f
  meta.outputs[f]={sha256:await hash(f),frame:c.start+c.poster}
 }
 meta.status='completed'
}catch(e){
 meta.status='failed'
 meta.error=e.message.split('\n')[0].replaceAll(path.resolve('../../../..'),'<root>')
 throw e
}finally{meta.finished=now();write()}
console.log(meta.status,meta.outputs[out])
