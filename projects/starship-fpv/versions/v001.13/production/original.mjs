// Left side of the interactive wipe only. Use the v001.12 H.264 stream at
// original size, output Rec.709 YUV -> full range RGB, no scaling or fps filter.
import {execFileSync} from 'node:child_process'
import {existsSync,mkdirSync,readFileSync,renameSync,statSync} from 'node:fs'
import {resolve,join} from 'node:path'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
import {hash} from '../../../../../scripts/files.mjs'
import {referenceHash,regions,sourceFrames} from './score.mjs'
const root=resolve(import.meta.dirname,'../../../../..'),latest=resolve(import.meta.dirname,'../../v001.12')
export const qa=resolve(root,'output/qa/starship-fpv/v001.13')
export const baseline=join(latest,JSON.parse(readFileSync(join(latest,'manifest.json'))).variants[0].output.path)
export const keep="select='"+regions.map(([a,b])=>'between(n,'+a+','+(b-1)+')').join('+')+"',setpts=N/(60*TB)"
export const decode='scale=in_color_matrix=bt709:in_range=limited:out_range=full,format=rgba'
export const frames=join(qa,'original.rgba')
export async function prepareReference(){
  mkdirSync(qa,{recursive:true})
  assert.equal(await hash(baseline),referenceHash)
  if(!existsSync(frames)){
    const file=frames+'.partial'
    execFileSync('ffmpeg',['-nostdin','-loglevel','error','-xerror','-i',baseline,'-an',
     '-vf',keep+','+decode,'-fps_mode','passthrough','-f','rawvideo','-n',file],{stdio:'inherit'})
    assert.equal(statSync(file).size,sourceFrames.length*720*1280*4)
    renameSync(file,frames)
  }
  assert.equal(statSync(frames).size,sourceFrames.length*720*1280*4)
  return qa
}
if(process.argv[1]===fileURLToPath(import.meta.url))console.log(await prepareReference())
