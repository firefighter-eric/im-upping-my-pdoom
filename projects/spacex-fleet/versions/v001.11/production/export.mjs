// Lossless HEVC prefix and AAC copy. Render only the independent end shot.
import {execFileSync, spawn} from 'node:child_process'
import {pipeline} from 'node:stream/promises'
import {randomUUID} from 'node:crypto'
import path from 'node:path'
import {existsSync} from 'node:fs'
import {writeFile, readdir, mkdir, open, unlink, link} from 'node:fs/promises'
import {isDeepStrictEqual as equal} from 'node:util'
import {ROOT,inside,loadVersion,outputIdentity,readJson,saveJson} from '../../../../../scripts/project.mjs'
import {rendererFiles} from '../../../../../scripts/renderer.mjs'
import {hash, fingerprint} from '../../../../../scripts/files.mjs'
import {sourceAudio} from '../../../../../scripts/media.mjs'

const dir=path.dirname(import.meta.dirname),file=path.join(dir,'manifest.json')
const version=await loadVersion(path.basename(path.resolve(dir,'../..')),path.basename(dir))
const {manifest:m,metadata,projectDirectory}=version
const cache=path.join(ROOT,'.cache/spacex-v11'),command=process.argv[2]
const variant=m.variants[0], identity=outputIdentity(m,variant)
const output=inside(dir,identity.path),audio=inside(projectDirectory,m.inputs.audio.path)
const local=f=>inside(dir,f),tool=(name,args)=>execFileSync(name,args,{encoding:'utf8',cwd:ROOT}).trim()
if(m.status!=='draft'||m.variants.length!==1||variant.output||existsSync(output))throw Error('New draft required')
if(!['--seal','--check','--render'].includes(command))throw Error('Specify --seal, --check or --render')
const runs=path.join(dir,'runs')
await mkdir(runs,{recursive:true})
if((await readdir(runs)).some(f=>f.startsWith('RUN_')))throw Error('Existing run record. No resubmission.')
const s=m.settings
if(s.width!==3840||s.height!==2160||s.fps!==60||s.target_frames!==5837||s.duration_seconds!==97.268163||s.render_mode!=='fast'||s.sampling.samples!==1||s.sampling.shutter!==.40||
  s.profile!=='production'||s.spatial_msaa!==4||s.encoding.tag!=='hvc1'||s.encoding.format!=='yuv420p10le'||
  s.encoding.encoder!=='hevc_videotoolbox'||s.encoding.allow_software!==false||s.encoding.target_kbps!==100000||s.encoding.max_kbps!==150000||s.encoding.buffer_kbits!==150000||s.encoding.gop_max!==120||s.encoding.b_frames!==0||s.motion_shutter.fraction_of_frame!==s.sampling.shutter)throw Error('UHD production gate mismatch')
const data={}
for(const folder of ['production','data']){
 for(const name of (await readdir(local(folder))).sort()){
  if(name==="__pycache__"||name.startsWith("."))continue
  const p=folder+'/'+name
  if(p===m.renderer.path)continue
  const key=folder==='production'?'production_'+name.replaceAll('.','_'):name.replace('.json','').replaceAll('-','_')
  data[key]=p
 }
}
const inputHashes={}
for(const item of Object.values(m.inputs)){
 const entry=metadata.sources.find(a=>a.id===item.source_id)
 const fp=await fingerprint(inside(projectDirectory,item.path))
 if(!entry||item.path!==entry.path||item.sha256!==entry.sha256||fp.sha256!==entry.sha256||fp.size_bytes!==entry.size_bytes)throw Error('Source mismatch '+item.path)
 inputHashes[item.source_id]=fp.sha256
}
const src=sourceAudio(audio,s)
const score=await readJson(local(data.score))
if(score.source_sha256!==m.inputs.audio.sha256||score.envelope.length!==s.target_frames||score.events.length!==58||score.bpm!==150)throw Error('Score mismatch')
const binding=await readJson(local(data.reused_prefix))
const parent=await loadVersion('spacex-fleet',m.parent_version)
const pv=parent.manifest.variants[0],prior=pv.output
const priorFile=inside(parent.directory,prior.path),split=binding.first_new_frame
const end=score.events.at(-1),newFrames=s.target_frames-split
if(m.parent_version!=='v001.10'||m.parent_version!==binding.version||binding.project_id!==m.project_id||
   pv.generation_id!==binding.generation_id||prior.run_id!==binding.run_id||
   prior.path!==binding.path||binding.sha256!==prior.sha256||await hash(priorFile)!==prior.sha256||
   prior.size_bytes!==binding.size_bytes||prior.audio_packet_hash!==src.packetHash||
   split!==5621||end.frame!==split||end.scene!=='end'||newFrames!==216||
   s.edit.copied_frames!==split||s.edit.rendered_frames!==newFrames||s.edit.first_rendered_frame!==split||
   !equal(parent.manifest.inputs,m.inputs))throw Error('Prefix binding or edit boundary mismatch')
const oldScore=await readJson(inside(parent.directory,parent.manifest.data.score))
const editedScore=structuredClone(oldScore)
editedScore.events.at(-1).event='片尾片名'
if(!equal(editedScore,score))throw Error('Only the shot label may change in the score')
for(const [k,h] of Object.entries(parent.manifest.data_hashes)){
 if(['score','production_cuts_txt','production_graphics_h','production_build_sh','production_preview_mjs',
    'production_prepare_mjs','production_rig-audit_py'].includes(k))continue
 if(!data[k]||await hash(local(data[k]))!==h)throw Error('Unexpected inherited change '+k)
}
const chart=await readJson(local(data.chapters))
const chapterList=chart.chapters,chapterFile=path.join(cache,'track.ffmeta')
if(chart.fps!==s.fps||chart.frames!==s.target_frames||chapterList.length!==11)throw Error('Chapter table mismatch')
for(const [i,c] of chapterList.entries()){
 const prev=i?chapterList[i-1].end_frame:0
 if(c.frame!==prev||c.frame>=c.end_frame||c.frame!==score.events.find(e=>e.beat===c.beat)?.frame||
    !/^\p{Script=Han}+$/u.test(c.title))throw Error('Invalid chapter '+i)
}
if(chapterList.at(-1).end_frame!==s.target_frames)throw Error('Incomplete chapter table')
const ffmeta=[';FFMETADATA1',...chapterList.flatMap(row=>[
 '[CHAPTER]','TIMEBASE=1/'+s.fps,'START='+row.frame,'END='+row.end_frame,'title='+row.title
]),''].join('\n')
function checkChapterTrack(file){
 const probe=JSON.parse(tool('ffprobe',['-v','error','-show_chapters','-show_entries','format_tags=title:chapter:chapter_tags=title','-of','json',file]))
 if(probe.format.tags.title!==variant.label||probe.chapters?.length!==chapterList.length)throw Error('Title or chapter count mismatch')
 for(const [i,row] of chapterList.entries()){
  const q=probe.chapters[i]
  if(q.tags.title!==row.title||Math.abs(+q.start_time-row.frame/s.fps)>.001||Math.abs(+q.end_time-row.end_frame/s.fps)>.001)throw Error('Broken chapter '+i)
 }
}
const hashes={}
for(const [k,p] of Object.entries(data))hashes[k]=await hash(local(p))
const renderer=await rendererFiles(version),main=renderer[m.renderer.path]
const treatment=await hash(local('TREATMENT.md'))
if(command==='--seal'){
 Object.assign(m,{data,data_hashes:hashes})
 m.renderer.sha256=main
 m.renderer.files=renderer
 await saveJson(file,m)
 console.log('Sealed draft',Object.keys(inputHashes).length,'sources',Object.keys(hashes).length,'data and production files')
 process.exit(0)
}
if(!equal(hashes,m.data_hashes)||!equal(data,m.data)||!equal(renderer,m.renderer.files)||main!==m.renderer.sha256)throw Error('Production inputs changed')
await mkdir(cache,{recursive:true})
await writeFile(chapterFile,ffmeta)
const contract=[
 '-nostdin','-n','-v','error','-f','rawvideo','-pixel_format','rgba64le','-video_size','3840x2160','-framerate','60','-i','pipe:0',
 '-map','0:v:0','-an',
 '-vf','scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=lanczos+accurate_rnd+full_chroma_int,format=p010le,setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709',
 '-c:v',s.encoding.encoder,'-allow_sw','0','-profile:v','main10','-tag:v',s.encoding.tag,
 '-b:v',s.encoding.target_kbps+'k','-maxrate',s.encoding.max_kbps+'k','-bufsize',s.encoding.buffer_kbits+'k',
 '-bf',String(s.encoding.b_frames),'-g',String(s.encoding.gop_max),'-force_key_frames','expr:eq(n,0)','-color_range','tv',
 '-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709',
 '-video_track_timescale','15360','-movflags','+faststart+write_colr'
]
if(!tool('ffmpeg',['-hide_banner','-h','encoder=hevc_videotoolbox']).includes('p010le'))throw Error('10-bit HEVC unavailable')
function checkPicture(v,count){
 if(v.codec_name!=='hevc'||v.codec_tag_string!=='hvc1'||v.profile!=='Main 10'||v.pix_fmt!==s.encoding.format||
    v.width!==s.width||v.height!==s.height||v.avg_frame_rate!=='60/1'||+v.nb_frames!==count||
    v.color_space!=='bt709'||v.color_range!=='tv'||v.color_transfer!=='bt709'||v.color_primaries!=='bt709')
   throw Error('HEVC / SDR metadata or frame count mismatch '+JSON.stringify(v))
}
// No B pictures are present. A new IDR at the original hard cut can
// follow the last copied P picture without changing any earlier packet.
const smoke=command==='--check'
const cutStart=smoke?5525:0,keep=split-cutStart
const name=smoke?'test':'release'
const prefix=path.join(cache,name+'-head.mp4'),tail=path.join(cache,name+'-credits-off.mp4')
const list=path.join(cache,name+'.ffconcat')
const ff=['-hide_banner','-loglevel','error','-nostdin',smoke?'-y':'-n']
const headArgs=[...ff,...(cutStart?['-ss',(cutStart/s.fps).toFixed(8)]:[]),'-i',priorFile,
 '-map','0:v:0','-c:v','copy','-frames:v',String(keep),'-an','-map_metadata','-1','-map_chapters','-1',
 '-video_track_timescale','15360','-tag:v','hvc1',prefix]
const assembleArgs=[...ff,'-auto_convert','0','-f','concat','-safe','1','-i',list,
 ...(smoke?['-map','0:v:0','-an','-map_chapters','-1','-map_metadata','-1']:
 ['-i',audio,'-f','ffmetadata','-i',chapterFile,'-map','0:v:0','-map','1:a:0','-map_metadata','2','-map_chapters','2']),
 '-c','copy','-tag:v','hvc1','-video_track_timescale','15360','-movie_timescale','441000',
 '-movflags','+faststart+write_colr','-metadata','title='+variant.label]
function inspect(file){
 return JSON.parse(tool('ffprobe',['-v','error','-show_streams','-show_data_hash','sha256','-of','json',file])).streams
}
function packets(file,selector){
 const json=execFileSync('ffprobe',['-v','error','-select_streams',selector,'-show_packets',
  '-show_data_hash','sha256','-show_entries','packet=pts,dts,duration,size,data_hash,flags','-of','json',file],
  {encoding:'utf8',maxBuffer:12e6})
 return JSON.parse(json).packets
}
const base=inspect(priorFile)[0]
checkPicture(base,s.target_frames)
if(base.time_base!=='1/15360'||+base.has_b_frames!==0||!base.extradata_hash)throw Error('Unexpected HEVC timing or configuration')
async function assemble(file,count){
 const n=keep+count
 const head=inspect(prefix)[0],last=inspect(tail)[0]
 checkPicture(head,keep);checkPicture(last,count)
 for(const v of [head,last]){
  if(v.time_base!==base.time_base||v.extradata_hash!==base.extradata_hash||+v.has_b_frames!==0)
   throw Error('HEVC configuration changed at splice')
 }
 const join=['ffconcat version 1.0','file '+path.basename(prefix),'duration '+(keep/s.fps).toFixed(9),'file '+path.basename(tail),''].join('\n')
 await writeFile(list,join)
 tool('ffmpeg',[...assembleArgs,file])
 const [stream,sound]=inspect(file)
 checkPicture(stream,n)
 if(stream.extradata_hash!==base.extradata_hash||stream.time_base!==base.time_base)throw Error('Output configuration changed')
 const old=packets(priorFile,'v:0'),combined=packets(file,'v:0'),fresh=packets(tail,'v:0')
 if(combined.length!==n||old.length!==5837||fresh.length!==count||!combined[keep].flags.includes('K'))
  throw Error('Missing access point or picture at edit')
 for(let i=0;i<n;i++){
  const q=combined[i],p=i<keep?old[cutStart+i]:fresh[i-keep]
  if(q.pts!==i*256||q.dts!==q.pts||q.duration!==256||q.size!==p.size||q.data_hash!==p.data_hash||
     (!smoke&&i<keep&&!equal(p,q)))throw Error('Unexpected packet at '+i)
 }
 if(!smoke){
  const orig=packets(audio,'a:0'),destination=packets(file,'a:0')
  if(orig.length!==4189||!equal(orig,destination)||!equal(packets(priorFile,'a:0'),destination))
    throw Error('Original AAC packets changed')
  if(sound.sample_rate!=='44100'||sound.channels!==2||+sound.duration_ts!==4289526||
     +sound.start_time!==0||+stream.start_time!==0||Math.abs(+stream.duration-src.duration)>=1/60)
    throw Error('Audio or picture timebase mismatch')
  checkChapterTrack(file)
  if(!chapterList.every(c=>combined[c.frame].flags.includes('K')))throw Error('Missing chapter keyframe')
 }
 // Decode all video and audio. The registration step independently counts frames.
 const progress=tool('ffmpeg',['-v','error','-nostdin','-xerror','-progress','pipe:1','-i',file,'-map','0:v:0',
    ...(smoke?[]:['-map','0:a:0']),'-fps_mode','passthrough','-f','null','-'])
 const frameCount=Number([...progress.matchAll(/^frame= *(\d+)$/gm)].at(-1)?.[1])
 if(!progress.endsWith('progress=end')||frameCount!==n)throw Error('Full decode did not produce every frame')
 return {stream,sound,frameCount,editProof:{copied_pictures:keep,new_pictures:count,
    video_packet_payloads_preserved:true,original_pts_dts_preserved:!smoke,first_new_frame_keyframe:true,
    matching_hevc_extradata:base.extradata_hash,original_audio_packets:smoke?0:4189}}
}
const safeEnv={...process.env}
for(const k of Object.keys(safeEnv))if(k.startsWith('FLEET_'))delete safeEnv[k]
tool(process.execPath,[local('production/prepare.mjs')])
tool('sh',[local('production/build.sh')])
const binary=path.join(cache,'film')
const driver=[cache,local('data'),local('production/studio.metal')]
if(command==='--check'){
 // Validate all camera assignments without rasterizing the movie before a single run.
 console.log(tool(binary,[...driver,'timeline']))
 // A sparse six-frame smoke test never creates a variant or a render receipt.
 const frames=execFileSync(binary,[...driver,'5621','5622','5660','5680','5771','5836'],{env:safeEnv,maxBuffer:430e6})
 if(frames.length!==6*3840*2160*8)throw Error('RGBA16 transport mismatch')
 tool('ffmpeg',headArgs)
 execFileSync('ffmpeg',[...contract.map(x=>x==='-n'?'-y':x),tail],{input:frames})
 const proof=await assemble(path.join(cache,'join-check.mp4'),6)
 console.log('Decoded join',proof.frameCount,proof.editProof)
 // Check the MP4 chapter track without a second movie or a delivery receipt.
 const test=path.join(cache,'chapters-only.mp4')
 execFileSync('ffmpeg',['-nostdin','-v','error','-y','-i',audio,'-f','ffmetadata','-i',chapterFile,
   '-map','0:a:0','-map_metadata','1','-map_chapters','1','-c:a','copy','-movie_timescale','441000','-metadata','title='+variant.label,test])
 checkChapterTrack(test)
 console.log('Preflight passed.',chapterList.length,'chapters. Audio',src)
 process.exit(0)
}
function watch(proc){
 return new Promise((resolve,reject)=>{
  proc.once('error',reject)
  proc.once('close',(code,signal)=>code===0?resolve():reject(Error(path.basename(proc.spawnfile)+' exit '+(code??signal))))
 })
}
const id='RUN_'+new Date().toISOString().replace(/[^0-9]/g,'')+'_'+randomUUID().slice(0,8)
const record=path.join(runs,id+'.json'),partial=output.replace(/\.mp4$/,'.partial.mp4')
const receipt={
 id,purpose:'full-render',status:'running',project_id:m.project_id,version:m.version,request:m.request,
 settings:s,renderer_sha256:main,renderer_files:renderer,treatment_sha256:treatment,
 audio_sha256:m.inputs.audio.sha256,source_audio_packet_hash:src.packetHash,input_sha256:inputHashes,
 data_hashes:hashes,outputs:[],rights:m.rights,started_at:new Date().toISOString(),
 tools:{macOS:tool('sw_vers',['-productVersion']),chip:tool('sysctl',['-n','machdep.cpu.brand_string']),
  ffmpeg:tool('ffmpeg',['-version']).split('\n')[0],clang:tool('xcrun',['clang++','--version']).split('\n')[0],
  node:process.version,three:(await readJson(path.join(ROOT,'node_modules/three/package.json'))).version,
  compiler_product_sha256:await hash(binary),package_lock_sha256:await hash(path.join(ROOT,'package-lock.json'))},
 chapters:chapterList,ffmetadata:ffmeta,encoder:contract,frames_per_packet:1,
 edit_source:binding,join_args:assembleArgs.map(x=>x===audio?m.inputs.audio.path:x===chapterFile?'track.ffmeta':x===list?path.basename(list):x),
 copy_args:headArgs.map(x=>x===priorFile?binding.path:x===prefix?path.basename(prefix):x),
 driver:'Stream copy frames 0..5620. Native Metal single-exposure hybrid RT and motion shutter at 4K60 only on frames 5621..5836. Fresh IDR. Full AAC copy and per-packet validation.',
 working_source:'3D Studio local GLB snapshots and Hip-hop Sports Rock Background Music For Videos (BV1T54y1F7YQ), no generated media models'
}
await mkdir(path.dirname(output),{recursive:true})
const lock=local('.render.lock')
const fd=await open(lock,'wx')
try{
 if(existsSync(partial)||existsSync(output)||(await readdir(runs)).some(f=>f.startsWith('RUN_')))throw Error('Output or previous attempt present')
 await saveJson(record,receipt)
 const trace=path.join(runs,'native-times.csv')
 const env={...safeEnv,FLEET_TIMINGS:trace}
 tool('ffmpeg',headArgs)
 const ids=Array.from({length:newFrames},(_,i)=>String(split+i))
 const film=spawn(binary,[...driver,...ids],{env,stdio:['ignore','pipe','inherit']})
 const video=spawn('ffmpeg',[...contract,tail],{stdio:['pipe','ignore','inherit']})
 const results=await Promise.allSettled([watch(film),watch(video),pipeline(film.stdout,video.stdin)])
 for(const result of results)if(result.status==='rejected')throw result.reason
 const {stream,sound,frameCount,editProof}=await assemble(partial,newFrames)
 receipt.splice=editProof
 receipt.timing={path:'runs/native-times.csv',...await fingerprint(trace)}
 const fp=await fingerprint(partial)
 await link(partial,output)
 await unlink(partial)
 receipt.outputs.push({variant:variant.id,generation_id:identity.id,path:identity.path,...fp})
 receipt.validation={chapters:chapterList.length,title:variant.label,full_decode:'passed',audio_packets:'identical',picture_frames:frameCount,codec:stream.codec_name,profile:stream.profile,colour:stream.color_space,pixel_format:stream.pix_fmt,audio_sample_rate:+sound.sample_rate}
 receipt.status='completed'
 console.log(identity.path,fp)
}catch(e){
 receipt.status='failed'
 receipt.message=String(e).replaceAll(ROOT,'.')
 throw e
}finally{
 receipt.finished_at=new Date().toISOString()
 receipt.elapsed_seconds=(Date.parse(receipt.finished_at)-Date.parse(receipt.started_at))/1000
 await saveJson(record,receipt)
 await fd.close()
 await unlink(lock)
}
