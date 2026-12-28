// Native reference at left. The comparison is a review copy, not another camera take.
import {execFileSync} from 'node:child_process'
import {existsSync,readFileSync,renameSync,writeFileSync,mkdirSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {performance} from 'node:perf_hooks'
import assert from 'node:assert/strict'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'
import {outputIdentity} from '../../../../../scripts/project.mjs'
import {release,version,src,project} from './build.mjs'
import {audio,sourceFrames,referenceHash} from './score.mjs'
import {baseline,keep} from './original.mjs'
import {comparison} from './timing.mjs'
const json=file=>JSON.parse(readFileSync(join(version,file)))
const m=json('manifest.json')
const run=json('runs/'+process.argv[2])
const target=outputIdentity(m,m.variants[0]),movie=join(version,target.path)
const sound=sourceAudio(join(project,audio),m.settings)
assert.equal(m.version,'v001.13')
assert.equal(run.status,'completed')
assert.equal(run.outputs[0].generation_id,target.id)
assert.equal(await hash(movie),run.outputs[0].sha256)
assert.equal(await hash(baseline),referenceHash)
for(const file of ['compare.mjs','header.swift','timing.mjs','original.mjs','score.mjs'])
  assert.equal(await hash(join(src,file)),m.data_hashes['production_'+file.replace('.','_')])
const stats=comparison(),speed=comparison(true)
const measurements=Object.fromEntries(await Promise.all(['reference-times','hybrid-times','speed-times','throughput','throughput-speed']
  .map(async key=>[key,await hash(join(version,'runs',key+'.csv'))])))
const desc='outputs/Chase-MetalFX-AB.mp4',path=resolve(version,desc),partial=path+'.partial.mp4'
const receipt=join(version,'runs/compare.json')
assert(!existsSync(path)&&!existsSync(partial)&&!existsSync(receipt))
const folder=join(release,'margins'),bin=join(release,'margins-cli')
mkdirSync(folder,{recursive:true})
const start=performance.now()
execFileSync('xcrun',['swiftc','-module-cache-path',join(release,'swift-modules'),join(src,'header.swift'),'-o',bin])
execFileSync(bin,[folder,...stats.slice(0,3).flatMap(s=>[String(s.before.wall.mean_ms),String(s.after.wall.mean_ms)])])
const color='scale=out_color_matrix=bt709:out_range=limited,format=yuv420p'
const graph='[0:v]'+keep+'[a];[1:v]setpts=N/(60*TB)[b];[a][b]hstack=inputs=2:shortest=1[pair];'+
  '[2:v]'+color+',split[t][b0];[t]crop=1440:108:0:0[header];[b0]crop=1440:84:0:108[footer];'+
  '[header][pair][footer]vstack=inputs=3:shortest=1,setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709[review]'
const encoding=['-c:v','libx264','-crf','10','-preset','medium','-g','60','-force_key_frames','2,4','-pix_fmt','yuv420p',
    '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:a','copy',
    '-movie_timescale','48000','-movflags','+faststart']
const base=['-nostdin','-v','error','-xerror']
execFileSync('ffmpeg',[...base,'-i',baseline,'-i',movie,'-framerate','60','-i',join(folder,'margin-%03d.png'),
  '-filter_complex',graph,'-map','[review]','-map','1:a:0',...encoding,'-n',partial],{stdio:'inherit'})
const settings={...m.settings,width:1440,height:1472}
const {video,report}=inspectVideo(partial,settings,sound)
assert.equal(Number(report.streams.find(t=>t.codec_type==='audio').duration),6)
execFileSync('ffmpeg',[...base,'-i',partial,'-f','null','-'])
const info={time:new Date().toISOString(),project_id:m.project_id,version:m.version,run:run.id,
 purpose:'side-by-side-review',seconds_including_header_encode_and_decode:(performance.now()-start)/1000,
 left:{version:'v001.12',sha256:referenceHash,source_frames:sourceFrames},right:{version:m.version,sha256:run.outputs[0].sha256},
 timings:stats,speed_timings:speed,measurement_sha256:measurements,video_graph:graph,encoding,full_decode:'passed',audio_packet_hash:sound.packetHash,
 output:{path:desc,...await fingerprint(partial),width:video.width,height:video.height,frames:Number(video.nb_read_frames)}}
renameSync(partial,path)
writeFileSync(receipt,JSON.stringify(info,null,2)+'\n',{flag:'wx'})
console.log(info.output)
