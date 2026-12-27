// A seekable, packet-copied inspection excerpt from the one continuous take.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {existsSync,readFileSync,renameSync,writeFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {outputIdentity} from '../../../../../scripts/project.mjs'

const dir=resolve(import.meta.dirname,'..')
const json=file=>JSON.parse(readFileSync(resolve(dir,file)))
const m=json('manifest.json'), run=json('runs/'+process.argv[2])
const id=outputIdentity(m,m.variants[0]), movie=resolve(dir,id.path)
assert.equal(m.version,'v001.10')
assert.equal(run.status,'completed')
assert.equal(run.generation_id,id.id)
assert.equal(await hash(import.meta.filename),m.data_hashes.production_ending_mjs)
assert.equal(await hash(movie),run.outputs[0].sha256)
const start=m.settings.encoding.seek_point_s, duration=(m.settings.target_frames-start*m.settings.fps)/m.settings.fps
const count=duration*m.settings.fps
assert.equal(start,45)
assert.equal(count,774)
const name='outputs/starship-v001.10-landing-and-cadence.mp4'
const result=resolve(dir,name), part=result+'.partial.mp4'
assert(!existsSync(result)&&!existsSync(part))
const ff=(bin,args)=>execFileSync(bin,['-v','error',...args],{encoding:'utf8',maxBuffer:16*1024*1024})
const probe=(file,args)=>JSON.parse(ff('ffprobe',[...args,'-of','json',file]))
const frames=probe(movie,['-skip_frame','nokey','-select_streams','v:0','-show_entries','frame=pts_time']).frames
assert(frames.some(row=>Number(row.pts_time)===start))
ff('ffmpeg',['-nostdin','-xerror','-ss',String(start),'-i',movie,'-map','0:v:0','-map','0:a:0',
  '-c','copy','-map_metadata','-1','-map_chapters','-1','-movie_timescale','48000','-movflags','+faststart','-n',part])
const info=probe(part,['-count_frames','-show_entries',
  'stream=codec_type,codec_name,duration,start_time,nb_read_frames,avg_frame_rate,width,height,channels,sample_rate'])
const video=info.streams.find(s=>s.codec_type==='video'), audio=info.streams.find(s=>s.codec_type==='audio')
assert.equal(info.streams.length,2)
assert.deepEqual([video.codec_name,video.width,video.height,video.avg_frame_rate,+video.nb_read_frames],
  ['h264',720,1280,'60/1',count])
assert.deepEqual([audio.codec_name,+audio.sample_rate,audio.channels],['aac',48000,2])
for(const track of [video,audio]){
  assert.equal(Number(track.start_time),0)
  assert.equal(Number(track.duration),duration)
}
const packets=(file,stream)=>probe(file,['-select_streams',stream,'-show_packets','-show_data_hash','sha256',
  '-show_entries','packet=pts_time,data_hash']).packets
function verify(stream){
  const original=packets(movie,stream), cut=packets(part,stream), length=cut.length
  assert(length>0&&length<original.length)
  for(const [i,packet] of cut.entries()){
    const before=original[original.length-length+i]
    assert.equal(packet.data_hash,before.data_hash)
    assert(Math.abs(+before.pts_time-start-Number(packet.pts_time))<.000002)
  }
  return length
}
const packetCounts={video:verify('v:0'),audio_including_preroll:verify('a:0')}
assert.equal(packetCounts.video,count)
ff('ffmpeg',['-nostdin','-xerror','-i',part,'-f','null','-'])
renameSync(part,result)
const report={project_id:m.project_id,version:m.version,run_id:run.id,source_generation_id:id.id,
  source_sha256:run.outputs[0].sha256,role:'ending-review',created_at:new Date().toISOString(),
  source_range_seconds:[start,start+duration],start_frame:start*m.settings.fps,duration_seconds:duration,frames:count,
  packet_counts:packetCounts,unchanged_video_and_audio_packets:true,relative_timestamps_checked:true,
  full_decode:'passed',video,audio,output:{path:name,...await fingerprint(result)}}
writeFileSync(resolve(dir,'runs/ending.json'),JSON.stringify(report,null,2)+'\n',{flag:'wx'})
console.log(report.output,packetCounts)
