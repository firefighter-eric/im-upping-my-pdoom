// Extract only the synchronized test intervals from the existing spatial master.
// No new synthesis, looping, pitch shifts or music mixing.
import {execFileSync} from 'node:child_process'
import {appendFileSync,existsSync,readFileSync,writeFileSync} from 'node:fs'
import {resolve} from 'node:path'
import assert from 'node:assert/strict'
import {parse,stringify} from 'yaml'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {sourceAudio} from '../../../../../scripts/media.mjs'
import {audio,audioID,mix,sourceHash,sourceMix,referenceHash} from './score.mjs'
const dir=resolve(import.meta.dirname,'..'),project=resolve(dir,'../..')
const json=path=>JSON.parse(readFileSync(path))
const catalog=resolve(project,'project.yaml')
const metadata=parse(readFileSync(catalog,'utf8'))
const dest=resolve(project,audio),source=resolve(project,sourceMix),record=resolve(dir,'runs/audio.json')
const existing=metadata.sources.find(s=>s.id==='STARSHIP_FPV_AUDIO_V011')
const reference=json(resolve(dir,'../v001.12/manifest.json'))
assert.equal(reference.variants[0].output.sha256,referenceHash)
assert.equal(existing.path,sourceMix)
assert.equal(existing.sha256,sourceHash)
assert.equal(await hash(source),sourceHash)
assert.equal(sourceAudio(source,reference.settings).packetHash,reference.variants[0].output.audio_packet_hash)
assert(!existsSync(dest)&&!existsSync(record)&&!metadata.sources.some(s=>s.path===audio||s.id===audioID))
const graph=mix.source_frames.map(([first,end],i)=>{
  const start=first*800,stop=end*800,out=mix.edge_out_samples[i]
  return '[0:a]atrim=start_sample='+start+':end_sample='+stop+',asetpts=PTS-STARTPTS,'+
    'afade=t=in:ss=0:ns='+mix.edge_in_samples[i]+',afade=t=out:ss='+(stop-start-out)+':ns='+out+'[a'+i+']'
}).join(';')+';[a0][a1][a2]concat=n=3:v=0:a=1[a]'
const parameters=['-nostdin','-v','error','-xerror','-i',source,'-filter_complex',graph,
 '-map','[a]','-c:a','aac','-ar','48000','-ac','2','-b:a','320k','-movie_timescale','48000','-n',dest]
execFileSync('ffmpeg',parameters,{stdio:'inherit'})
execFileSync('ffmpeg',['-v','error','-xerror','-i',dest,'-f','null','-'])
const sound=sourceAudio(dest,{fps:60,target_frames:360})
assert.equal(sound.duration,6)
const entry={id:audioID,version:'v012',rights:{status:'TBD'},path:audio,...await fingerprint(dest),
 type:'source-audio',local_only:true,origin:'versions/v001.13/production/soundtrack.mjs',source_ids:[existing.id],
 format:'AAC-LC 48 kHz stereo',duration_seconds:6,audio_packet_hash:sound.packetHash,
 tools:{node:process.version,ffmpeg:execFileSync('ffmpeg',['-version'],{encoding:'utf8'}).split('\n')[0]},
 parameters:mix}
const info={time:new Date().toISOString(),project_id:metadata.id,version:'v001.13',purpose:'three-excerpt spatial mix',
 code_sha256:await hash(import.meta.filename),configuration_sha256:await hash(resolve(import.meta.dirname,'score.mjs')),
 source_sha256:sourceHash,filters:graph,full_decode:'passed',output:entry}
const addition='\n'+stringify([entry],{lineWidth:0}).trimEnd().split('\n').map(s=>'  '+s+'\n').join('')
const before=readFileSync(catalog,'utf8')
assert.deepEqual(parse(before),metadata)
assert.deepEqual(parse(before+addition),{...metadata,sources:[...metadata.sources,entry]})
writeFileSync(record,JSON.stringify(info,null,2)+'\n',{flag:'wx'})
appendFileSync(catalog,addition)
console.log(entry.path,entry.sha256,sound.duration+' seconds')
