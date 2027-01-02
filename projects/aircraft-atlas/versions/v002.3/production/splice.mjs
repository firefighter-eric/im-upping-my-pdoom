// Preserve the parent MP4's closed GOPs outside the two aircraft chapters.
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
const ranges=[[267,555],[1743,1887]],n=2919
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
 assert.deepEqual(p.replace_intervals,ranges)
 assert.equal(p.end_exclusive,true)
 assert.equal(old.output.sha256,p.sha256)
 const file=inside(v.projectDirectory,p.path)
 assert.equal(await hash(file),p.sha256)
 const prior=await readJson(inside(v.projectDirectory,'versions/'+p.version+'/data/storyboard.json'))
 assert.deepEqual(story.shots,prior.shots)
 assert.deepEqual(story.chapters,prior.chapters)
 const ids=[2,12]
 const timelines=ids.map((id,i)=>{
  const group=story.shots.filter(s=>s.id===id)
  assert.deepEqual([group[0].from,group.at(-1).to],ranges[i])
  assert.ok(group.every((s,j)=>j===0||group[j-1].to===s.from))
  return group
 })
 const before=packets(file),base=stream(file)
 assert.equal(before.length,n)
 assert.equal(base.time_base,'1/90000')
 assert.equal(base.codec_name,'h264')
 assert.ok(base.extradata_hash)
 const intervals=[[0,ranges[0][0]],ranges[0],[ranges[0][1],ranges[1][0]],ranges[1],[ranges[1][1],n]]
 for(const [lo,hi] of intervals){
  assert.ok(before[lo].flags.includes('K'))
  assert.equal(before[lo].pts,lo*3000)
  for(let k=lo;k<hi;k++)assert.ok(before[k].pts>=lo*3000&&before[k].pts<hi*3000)
 }
 const part=name=>path.join(cache,name)
 const segments=['prefix','c919','middle','f35b','suffix'].map(x=>part(x+'.mp4'))
 const patches=timelines.map((shots,i)=>({
  id:ids[i],file:segments[1+i*2],name:'body'+ids[i],
  keys:shots.map(s=>((s.from-shots[0].from)/30).toFixed(9)).join(','),
  indices:shots.map(s=>story.shots.indexOf(s))
 }))
 const copy=(from,to,out)=>ff(...(from?['-ss',(from/30).toFixed(9)]:[]),'-i',file,
  '-map','0:v:0','-an','-map_chapters','-1','-map_metadata','-1','-frames:v',String(to-from),'-c:v','copy',...scale,out)
 async function assemble(movie,audio,metadata){
  for(const i of [0,2,4])copy(...intervals[i],segments[i])
  const text=['ffconcat version 1.0']
  for(const [i,f] of segments.entries()){
   const s=stream(f),[lo,hi]=intervals[i]
   for(const k of ['extradata_hash','has_b_frames','time_base','avg_frame_rate','pix_fmt','width','height','color_primaries','color_space','color_transfer','color_range']){
    assert.equal(s[k],base[k],k+' mismatched in '+path.basename(f))
   }
   assert.equal(+s.nb_frames,hi-lo)
   text.push('file '+path.basename(f),'duration '+((hi-lo)/30).toFixed(9))
  }
  const list=part('materials.ffconcat')
  await writeFile(list,text.join('\n')+'\n')
  ff('-auto_convert','0','-f','concat','-safe','1','-i',list,'-i',audio,'-f','ffmetadata','-i',metadata,
     '-map','0:v:0','-map','1:a:0','-map_metadata','2','-map_chapters','2','-c','copy',...scale,'-movflags','+faststart',movie)
  const after=packets(movie),patchHashes={}
  assert.equal(after.length,n)
  assert.equal(stream(movie).extradata_hash,base.extradata_hash)
  let rendered=0
  for(const [i,[lo,hi]] of intervals.entries()){
   if(i%2===0){
    assert.deepEqual(after.slice(lo,hi),before.slice(lo,hi))
    continue
   }
   const patch=packets(segments[i]), group=timelines[(i-1)/2]
   assert.equal(patch.length,hi-lo)
   for(const shot of group)assert.ok(patch.some(pkt=>pkt.flags.includes('K')&&pkt.pts===(shot.from-lo)*3000))
   for(const [j,src] of patch.entries()){
    assert.deepEqual(after[lo+j],{...src,pts:src.pts+lo*3000,dts:src.dts+lo*3000})
   }
   rendered+=patch.length
   patchHashes[path.basename(segments[i])]=await hash(segments[i])
  }
  return {parent:p,verified_ranges:intervals,rendered,copied:n-rendered,
    payload_and_timestamps:'identical to corresponding source packets',encoded_patch_sha256:patchHashes,
    codec_configuration:base.extradata_hash,video_time_base:base.time_base}
 }
 return {patches,assemble}
}
