// Phase-match only the older render to the new trajectory. Both halves are
// native-size 720 × 1280. Preserve the new film's timeline and AAC packets.
import {execFileSync,spawn} from 'node:child_process'
import {existsSync,readFileSync,renameSync,writeFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {pipeline} from 'node:stream/promises'
import assert from 'node:assert/strict'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'
import {outputIdentity,ROOT} from '../../../../../scripts/project.mjs'
import {frames,phaseFrame,fps,duration} from './timeline.mjs'

export function selection(count){
  return Array.from({length:frames},(_,i)=>Math.min(count-1,Math.round(phaseFrame(i))))
}
export async function pair(left,right,path,folder,count) {
  const list=selection(count)
  assert.equal(list[0],0)
  assert.equal(list.at(-1),count-1)
  assert(list.every((v,i)=>!i||v>=list[i-1]))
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
  const decode=spawn('ffmpeg',[...base,'-i',left,'-map','0:v:0','-pix_fmt','yuv420p',
    '-f','rawvideo','pipe:1'],{stdio:['ignore','pipe','inherit']})
  const encode=spawn('ffmpeg',[...base,'-f','rawvideo','-pix_fmt','yuv420p','-video_size','720x1280',
    '-framerate',String(fps),'-i','pipe:0','-i',right,
    '-framerate',String(fps),'-loop','1','-i',png,'-filter_complex',graph,
    '-map','[review]','-map','1:a:0',...encoding,'-n',path],{stdio:['pipe','ignore','inherit']})
  const done=child=>new Promise((ok,bad)=>{
    child.once('error',bad)
    child.once('close',(code,signal)=>code===0?ok():bad(Error(child.spawnfile+' exited '+(signal||code))))
  })
  async function* align(input){
    const length=720*1280*3/2
    let frame=Buffer.allocUnsafe(length),written=0,index=0,used=0
    for await(const chunk of input){
      let offset=0
      while(offset<chunk.length){
        const n=chunk.copy(frame,written,offset,offset+length-written)
        written+=n
        offset+=n
        if(written===length){
          while(used<list.length && list[used]===index){used++;yield frame}
          frame=Buffer.allocUnsafe(length)
          written=0
          index++
        }
      }
    }
    assert.equal(written,0)
    assert.equal(index,count)
    assert.equal(used,frames)
  }
  try{await Promise.all([done(decode),done(encode),pipeline(decode.stdout,align,encode.stdin)])}
  catch(err){decode.kill();encode.kill();throw err}
  return {graph,encoding,header_sha256:await hash(png),left_frame_index:list}
}

async function main(){
  const dir=resolve(import.meta.dirname,'..'),parent=resolve(dir,'../v001.9')
  const read=file=>JSON.parse(readFileSync(file))
  const m=read(resolve(dir,'manifest.json')),prior=read(resolve(parent,'manifest.json'))
  assert.equal(m.version,'v001.10')
  assert.equal(prior.settings.target_frames,3000)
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
  const name='outputs/starship-v001.9-vs-v001.10.mp4'
  const result=resolve(dir,name),partial=result+'.partial.mp4'
  assert(!existsSync(result)&&!existsSync(partial))
  const details=await pair(left,right,partial,resolve(ROOT,'.cache/starship-fpv',m.version),3000)
  inspectVideo(partial,{...m.settings,width:1440,height:1376},audio)
  execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',partial,'-f','null','-'],{stdio:'inherit'})
  renameSync(partial,result)
  const report={project_id:m.project_id,version:m.version,role:'side-by-side-review',time:new Date().toISOString(),
    run_id:run.id,source_generation_id:after.id,frame_ranges_half_open:true,
    left:{version:prior.version,sha256:before.sha256,selection:'nearest trajectory frame; hold 2999 at end'},
    right:{version:m.version,sha256:run.outputs[0].sha256,frames:[0,frames]},
    ...details,duration_seconds:duration,width:1440,height:1376,fps,frame_count:frames,full_decode:'passed',
    audio_packet_hash:audio.packetHash,output:{path:name,...await fingerprint(result)}}
  writeFileSync(resolve(dir,'runs/comparison.json'),JSON.stringify(report,null,2)+'\n',{flag:'wx'})
  console.log(report.output)
}
if(process.argv[1]&&resolve(process.argv[1])===import.meta.filename)await main()
