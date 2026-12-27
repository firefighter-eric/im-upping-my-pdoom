// Same opening, music and engine passes as the first 50 s mix. Preserve the
// lead-in to the closing beat and let it ring without starting a new line.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import path from 'node:path'
import {hash} from '../../../../../scripts/files.mjs'
import {engine,music,musicSha256,filters,mix as wide} from './score.mjs'
import {finish,release} from './release.mjs'
export {engine,music,musicSha256}

export const audio='sources/audio/score-v007.m4a'
const {fade_out_seconds,...bed}=wide
export const mix={...bed,release}

if(process.argv[1]&&path.resolve(process.argv[1])===import.meta.filename){
  const cwd=path.resolve(import.meta.dirname,'../../..')
  assert.equal(await hash(path.join(cwd,music)),musicSha256)
  assert.equal(await hash(path.join(cwd,engine)),'ab1bfcd06c8659a86965fdc9f5fd1cae9be7ca302e0136108c2cc058d3446112')
  const hz=String(mix.sample_rate)
  const dry=execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',music,'-i',engine,
    '-filter_complex',filters(false),'-map','[score]','-ar',hz,'-ac','2','-f','f32le','pipe:1'],
    {cwd,maxBuffer:32*1024*1024})
  assert.equal(dry.length,8*mix.sample_rate*mix.music_range_seconds[1])
  const pcm=finish(new Float32Array(dry.buffer,dry.byteOffset,dry.length/4),mix.sample_rate)
  assert(pcm.every(x=>Math.abs(x)<1),'Mix clips before encoding')
  execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-n','-f','f32le','-ar',hz,'-ac','2','-i','pipe:0',
    '-map_metadata','-1','-map_chapters','-1','-c:a','aac','-profile:a','aac_low','-b:a',mix.aac_kbps+'k',
    '-ar',hz,'-ac','2','-movflags','+faststart',audio],{cwd,input:dry})
}
