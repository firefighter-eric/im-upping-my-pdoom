// Exercise both presets and the paired movie in AVPlayer, then export inspection frames.
import {execFileSync} from 'node:child_process'
import {join,basename} from 'node:path'
import {readFileSync,writeFileSync,existsSync} from 'node:fs'
import assert from 'node:assert/strict'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {src,version,release,root} from './build.mjs'
import {qa} from './original.mjs'
const json=path=>JSON.parse(readFileSync(join(version,path)))
const pair=json('runs/compare.json'),run=json('runs/'+pair.run+'.json')
const media=[...run.outputs,pair.output],swift=join(release,'native-playback')
const evidence=join(version,'runs/playback.json')
assert(!existsSync(evidence))
const result={time:new Date().toISOString(),project_id:pair.project_id,version:pair.version,
  generated_by:await hash(import.meta.filename),run_id:pair.run,checks:[],inspection:[]}
assert.equal(result.generated_by,run.data_hashes.production_proof_mjs)
assert.equal(await hash(join(src,'playback.swift')),run.data_hashes.production_playback_swift)
execFileSync('xcrun',['swiftc','-module-cache-path',join(release,'swift-modules'),join(src,'playback.swift'),'-o',swift])
for(const file of media){
  const movie=join(version,file.path)
  assert.equal(await hash(movie),file.sha256)
  const playback=JSON.parse(execFileSync(swift,[movie],{encoding:'utf8',timeout:55000}))
  assert.equal(playback.status,'passed')
  assert.equal(playback.errors,0)
  assert.equal(playback.seeks.length,6)
  result.checks.push({path:file.path,sha256:file.sha256,...playback})
  console.log(basename(movie),playback.duration,playback.status,playback.seeks.length,'seeks')
}
for(const index of [55,178,280]){
  const f=pair.left.source_frames[index],dest=join(qa,'frame-'+f+'.png')
  execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',join(version,pair.output.path),
    '-vf','select=eq(n\\,'+index+'),scale=in_color_matrix=bt709:in_range=limited:out_range=full,format=rgb24',
    '-frames:v','1','-n',dest],{stdio:'inherit'})
  result.inspection.push({source_frame:f,frame:index,path:dest.slice(root.length+1),...await fingerprint(dest)})
}
writeFileSync(evidence,JSON.stringify(result,null,2)+'\n',{flag:'wx'})
