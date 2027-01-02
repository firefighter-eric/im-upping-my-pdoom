// Preserve the parent MP4's closed GOPs on both sides of the C919 hard cuts.
// The encoder uses B pictures. Validate packet order and times independently.
import {execFileSync} from 'node:child_process'
import path from 'node:path'
import {writeFile} from 'node:fs/promises'
import assert from 'node:assert/strict'
import {inside,readJson} from '../../../../../scripts/project.mjs'
import {hash} from '../../../../../scripts/files.mjs'
const probe=(file,args)=>JSON.parse(execFileSync('ffprobe',['-v','error','-select_streams','v:0',...args,'-show_data_hash','sha256','-of','json',file],{maxBuffer:10e6}))
const packets=f=>probe(f,['-show_packets','-show_entries','packet=pts,dts,duration,size,flags,data_hash']).packets
const stream=f=>probe(f,['-show_streams']).streams[0]
const start=458,end=555,n=2919
const ff=(...args)=>execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-n',...args])
const scale=['-video_track_timescale','90000']
export async function planEdit(v,story,cache){
 const m=v.manifest,p=m.parent_media
 const parent=await readJson(inside(v.projectDirectory,'versions/'+p.version+'/manifest.json'))
 const old=parent.variants.find(x=>x.generation_id===p.generation_id)
 assert.equal(parent.project_id,m.project_id)
 assert.deepEqual(parent.inputs,m.inputs)
 assert.equal(p.version,m.parent_version)
 assert.equal(p.path,'versions/'+p.version+'/'+old.output.path)
 assert.deepEqual(p.replace_interval,[start,end])
 assert.equal(old.output.sha256,p.sha256)
 const file=inside(v.projectDirectory,p.path)
 assert.equal(await hash(file),p.sha256)
 const prior=await readJson(inside(v.projectDirectory,'versions/'+p.version+'/data/storyboard.json'))
 assert.deepEqual(story.shots,prior.shots)
 assert.deepEqual(story.chapters,prior.chapters)
 assert.deepEqual([story.shots[8].from,story.shots[8].to,story.shots[8].id],[start,end,2])
 const before=packets(file),base=stream(file)
 assert.equal(before.length,n)
 assert.equal(base.time_base,'1/90000')
 assert.equal(base.codec_name,'h264')
 assert.ok(base.extradata_hash)
 const intervals=[[0,start],[start,end],[end,n]]
 for(const [lo,hi] of intervals){
  assert.ok(before[lo].flags.includes('K'))
  assert.equal(before[lo].pts,lo*3000)
  for(let k=lo;k<hi;k++)assert.ok(before[k].pts>=lo*3000&&before[k].pts<hi*3000)
 }
 const part=name=>path.join(cache,name)
 const head=part('prefix.mp4'),center=part('c919.mp4'),tail=part('suffix.mp4')
 const copy=(from,to,out)=>ff(...(from?['-ss',(from/30).toFixed(9)]:[]),'-i',file,
  '-map','0:v:0','-an','-map_chapters','-1','-map_metadata','-1','-frames:v',String(to-from),'-c:v','copy',...scale,out)
 async function assemble(movie,audio,metadata){
  copy(0,start,head)
  copy(end,n,tail)
  const segments=[head,center,tail]
  const text=['ffconcat version 1.0']
  for(const [i,f] of segments.entries()){
   const s=stream(f),[lo,hi]=intervals[i]
   for(const k of ['extradata_hash','has_b_frames','time_base','avg_frame_rate','pix_fmt','width','height','color_primaries','color_space','color_transfer','color_range']){
    assert.equal(s[k],base[k],k+' mismatched in '+path.basename(f))
   }
   assert.equal(+s.nb_frames,hi-lo)
   text.push('file '+path.basename(f),'duration '+((hi-lo)/30).toFixed(9))
  }
  const list=part('clean-flow.ffconcat')
  await writeFile(list,text.join('\n')+'\n')
  ff('-auto_convert','0','-f','concat','-safe','1','-i',list,'-i',audio,'-f','ffmetadata','-i',metadata,
     '-map','0:v:0','-map','1:a:0','-map_metadata','2','-map_chapters','2','-c','copy',...scale,'-movflags','+faststart',movie)
  const after=packets(movie),patch=packets(center)
  assert.equal(after.length,n)
  assert.equal(stream(movie).extradata_hash,base.extradata_hash)
  assert.equal(patch.length,end-start)
  assert.ok(patch[0].flags.includes('K'))
  for(let k=0;k<n;k++){
   if(k<start||k>=end)assert.deepEqual(after[k],before[k])
   else{
    const src=patch[k-start]
    assert.deepEqual(after[k],{...src,pts:src.pts+start*3000,dts:src.dts+start*3000})
   }
  }
  return {parent:p,verified_ranges:intervals,rendered:end-start,copied:start+n-end,
    payload_and_timestamps:'identical to corresponding source packets',encoded_patch_sha256:await hash(center),
    codec_configuration:base.extradata_hash,video_time_base:base.time_base}
 }
 return {center,assemble}
}
