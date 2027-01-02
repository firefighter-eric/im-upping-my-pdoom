// Supplemental comparison of the two registered cuts, with no scene re-render.
import fs from 'node:fs'
import path from 'node:path'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
process.chdir(path.dirname(import.meta.dirname))
const sha=f=>createHash('sha256').update(fs.readFileSync(f)).digest('hex')
const read=file=>JSON.parse(fs.readFileSync(file))
const ff=(...args)=>execFileSync('ffmpeg',['-v','error','-nostdin','-xerror','-n',...args])
const m=read('manifest.json'), p=m.parent_media,now=m.variants[0]
const a='../../'+p.path,b=now.output.path,dest='runs/sequence.mp4'
assert.equal(sha(a),p.sha256)
assert.equal(sha(b),now.output.sha256)
const reference=read('data/storyboard.json')
const chosen=reference.shots.filter(s=>[2,12].includes(s.id))
const poster=[291,346,394,435,507,1781,1860]
const labels=['风扇正面','短舱展开','扇叶拆解','发动机回装','翼下双涡扇','升力风扇','转向喷口']
let n=0
const chapters=chosen.map((s,i)=>{
 const part=labels[i],start=n,frames=s.to-s.from
 n+=frames
 return {plane:s.id===2?'C919':'F-35B',part,frames,start,end:n,poster:poster[i]-s.from,sourceFrame:s.from,posterPath:'runs/cut-'+i+'.jpg'}
})
assert.equal(n,432)
const clip="select='between(n,267,554)+between(n,1743,1886)',settb=1/30,setpts=N"
const graph='[0:v]'+clip+'[old];[1:v]'+clip+'[next];[old][next]vstack=inputs=2:shortest=1[packed]'
const res={project_id:m.project_id,version:m.version,variant:now.id,created_at:new Date().toISOString(),purpose:'review aid using original frames of both registered cuts',status:'running',
 script_sha256:sha('runs/sequence.mjs'),source:[p.sha256,now.output.sha256],graph,chapters}
const save=(flag='w')=>fs.writeFileSync('runs/sequence.json',JSON.stringify(res,null,2)+'\n',{flag})
save('wx')
try{
 ff('-i',a,'-i',b,'-filter_complex',graph,'-map','[packed]','-an','-map_metadata','-1','-map_chapters','-1',
  '-c:v','libx264','-preset','fast','-pix_fmt','yuv420p','-crf','10','-r','30','-fps_mode','cfr',
  '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-video_track_timescale','90000',
  '-force_key_frames',chapters.map(s=>(s.start/30).toFixed(9)).join(','),'-movflags','+faststart',dest)
 const probe=JSON.parse(execFileSync('ffprobe',['-v','error','-count_frames','-show_streams','-of','json',dest]))
 const {nb_read_frames,width,height,duration,avg_frame_rate}=probe.streams[0]
 assert.deepEqual([probe.streams.length,+nb_read_frames,width,height,+duration,avg_frame_rate],[1,n,1280,1440,14.4,'30/1'])
 ff('-i',dest,'-map','0:v:0','-f','null','-')
 res.file={path:dest,sha256:sha(dest),frames:n,width,height,duration:+duration,frame_rate:avg_frame_rate}
 for(const [i,c] of chapters.entries()){
  const t=(poster[i]/30).toFixed(9)
  assert.ok(c.poster>=0&&c.poster<c.frames)
  ff('-ss',t,'-i',a,'-ss',t,'-i',b,'-filter_complex','[0:v][1:v]vstack','-frames:v','1','-q:v','2',c.posterPath)
  ff('-ss',t,'-i',b,'-vf','crop=1068:580:106:72,scale=308:168:flags=lanczos,setsar=1','-frames:v','1','-q:v','2','runs/seq-'+i+'.jpg')
 }
 res.status='passed'
 console.log(res.file)
}catch(e){res.status='failed';throw e}
finally{res.finished_at=new Date().toISOString();save()}
