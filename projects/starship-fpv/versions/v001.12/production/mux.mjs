// This edition never opens a video encoder. Keep both source streams intact.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'

const run=(name,args)=>execFileSync(name,['-v','error',...args],{encoding:'utf8',maxBuffer:16e6})
const sha=s=>createHash('sha256').update(s).digest('hex')
function packets(file,stream) {
  const resp=JSON.parse(run('ffprobe',['-select_streams',stream,'-show_streams','-show_packets',
    '-show_entries','stream=codec_name,codec_tag_string,profile,width,height,pix_fmt,time_base,start_pts,duration_ts,nb_frames,sample_rate,channels,extradata_hash:packet=pts,dts,duration,size,flags,data_hash',
    '-show_data_hash','sha256','-of','json',file]))
  assert.equal(resp.streams.length,1)
  const track=resp.streams[0]
  const rows=resp.packets.map(({pts,dts,duration,size,flags,data_hash})=>{
    assert(data_hash.startsWith('SHA256:'))
    return [pts,dts,duration,size,flags,data_hash]
  })
  return {track,count:rows.length,start:rows[0][0],payload:sha(rows.map(r=>r[5]).join('\n')),
    timing_and_data:sha(JSON.stringify(rows))}
}

function frameHashes(file) {
  const frames=run('ffmpeg',['-nostdin','-xerror','-i',file,'-map','0:v:0','-an','-fps_mode','passthrough',
    '-f','framehash','-hash','sha256','pipe:1']).split('\n').filter(x=>x && !x.startsWith('#'))
  return {count:frames.length,sha256:sha(frames.join('\n'))}
}

export function proof(picture,audio,file,settings){
  const video=packets(picture,'v:0')
  assert.equal(video.count,settings.target_frames)
  assert.deepEqual(packets(file,'v:0'),video,'Picture packet payloads or timestamps changed')
  const pcm=packets(audio,'a:0')
  assert.deepEqual(packets(file,'a:0'),pcm,'AAC packet payloads or timestamps changed')
  const decoded=frameHashes(picture)
  assert.equal(decoded.count,settings.target_frames)
  assert.deepEqual(frameHashes(file),decoded,'Decoded pictures or timestamps changed')
  run('ffmpeg',['-nostdin','-xerror','-i',file,'-map','0:v:0','-map','0:a:0','-f','null','-'])
  return {video, audio:pcm, decoded, compressed_video_and_timing:'identical to parent',aac_and_timing:'identical to selected mix',
    decoded_frames:'identical to parent',full_decode:'passed'}
}
export function mux(picture,audio,file){
  run('ffmpeg',['-nostdin','-n','-xerror','-i',picture,'-i',audio,'-map','0:v:0','-map','1:a:0',
    '-c:v','copy','-c:a','copy','-map_metadata','-1','-map_chapters','-1','-movie_timescale','48000',
    '-movflags','+faststart',file])
}
