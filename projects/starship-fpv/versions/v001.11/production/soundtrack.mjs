import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import path from 'node:path'
import {hash} from '../../../../../scripts/files.mjs'
import {engine,music,musicSha256,filters,mix,audio} from './score.mjs'
export {engine,music,musicSha256,audio,mix}

if(process.argv[1]&&path.resolve(process.argv[1])===import.meta.filename){
  const cwd=path.resolve(import.meta.dirname,'../../..')
  assert.equal(await hash(path.join(cwd,music)),musicSha256)
  assert.equal(await hash(path.join(cwd,engine)),'ab1bfcd06c8659a86965fdc9f5fd1cae9be7ca302e0136108c2cc058d3446112')
  const temp=process.argv[2]==='--audition'
  assert(temp?process.argv.length===3:process.argv.length===2)
  assert(temp,'Reuse the registered V010 mix. Only a scratch audition may be created here.')
  const out=path.resolve(cwd,'../../.cache/starship-fpv/v001.11-board/audition.m4a')
  const hz=String(mix.sample_rate)
  const dry=execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',music,'-i',engine,
    '-filter_complex',filters(),'-map','[score]','-ar',hz,'-ac','2','-f','f32le','pipe:1'],
    {cwd,maxBuffer:32*1024*1024})
  assert.equal(dry.length,8*mix.sample_rate*mix.music_range_seconds[1])
  const pcm=new Float32Array(dry.buffer,dry.byteOffset,dry.length/4)
  assert(pcm.every(x=>Math.abs(x)<1),'Mix clips before encoding')
  execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-n','-f','f32le','-ar',hz,'-ac','2','-i','pipe:0',
    '-map_metadata','-1','-map_chapters','-1','-c:a','aac','-profile:a','aac_low','-b:a',mix.aac_kbps+'k',
    '-ar',hz,'-ac','2','-movie_timescale',hz,'-movflags','+faststart',out],{cwd,input:dry})
}
