// Native, single-run, native-resolution UHD production master. Never changes a reviewed version.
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
import {sourceAudio,inspectVideo} from '../../../../../scripts/media.mjs'

const dir=path.dirname(import.meta.dirname),file=path.join(dir,'manifest.json')
const version=await loadVersion(path.basename(path.resolve(dir,'../..')),path.basename(dir))
const {manifest:m,metadata,projectDirectory}=version
const cache=path.join(ROOT,'.cache/spacex-v10'),command=process.argv[2]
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
const force='expr:'+chapterList.map(row=>'eq(n,'+row.frame+')').join('+')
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
 '-i',audio,'-f','ffmetadata','-i',chapterFile,'-map','0:v:0','-map','1:a:0','-map_metadata','2','-map_chapters','2',
 '-vf','scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=lanczos+accurate_rnd+full_chroma_int,format=p010le,setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709',
 '-c:v',s.encoding.encoder,'-allow_sw','0','-profile:v','main10','-tag:v',s.encoding.tag,
 '-b:v',s.encoding.target_kbps+'k','-maxrate',s.encoding.max_kbps+'k','-bufsize',s.encoding.buffer_kbits+'k',
 '-bf',String(s.encoding.b_frames),'-g',String(s.encoding.gop_max),'-force_key_frames',force,'-color_range','tv',
 '-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709',
 '-c:a','copy','-movie_timescale','441000','-movflags','+faststart+write_colr','-metadata','title='+variant.label
]
if(!tool('ffmpeg',['-hide_banner','-h','encoder=hevc_videotoolbox']).includes('p010le'))throw Error('10-bit HEVC unavailable')
function checkPicture(v,count){
 if(v.codec_name!=='hevc'||v.codec_tag_string!=='hvc1'||v.profile!=='Main 10'||v.pix_fmt!==s.encoding.format||
    v.width!==s.width||v.height!==s.height||v.avg_frame_rate!=='60/1'||+v.nb_frames!==count||
    v.color_space!=='bt709'||v.color_range!=='tv'||v.color_transfer!=='bt709'||v.color_primaries!=='bt709')
   throw Error('HEVC / SDR metadata or frame count mismatch '+JSON.stringify(v))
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
 const frames=execFileSync(binary,[...driver,'917','949','950','1757','4085','5237'],{env:safeEnv,maxBuffer:430e6})
 if(frames.length!==6*3840*2160*8)throw Error('RGBA16 transport mismatch')
 const sample=path.join(cache,'preflight-six.mp4')
 execFileSync('ffmpeg',[...contract.slice(0,contract.indexOf('pipe:0')+1).map(x=>x==='-n'?'-y':x),
  '-an',...contract.slice(contract.indexOf('-vf'),contract.indexOf('-c:a')),'-movflags','+faststart+write_colr',sample],{input:frames})
 const v=JSON.parse(tool('ffprobe',['-v','error','-show_streams','-of','json',sample])).streams[0]
 checkPicture(v,6)
 execFileSync('ffmpeg',['-v','error','-xerror','-i',sample,'-f','null','-'])
 console.log('Decoded',v.nb_frames,'samples',v.codec_tag_string,v.profile,v.pix_fmt,v.color_space)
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
 chapters:chapterList,ffmetadata:ffmeta,encoder:contract.map(x=>x===audio?m.inputs.audio.path:x===chapterFile?'track.ffmeta':x),frames_per_packet:1,
 driver:'production/film.mm full, Metal, one centre exposure with depth-gated motion shutter at 0.40 (main camera), centered inserts, 4x MSAA, CoreText, triangle ray traced light visibility, contact, diffuse colour return with shadow tests, up to one specular bounce and hit-point visibility, paired plume sources, depth-capped volumetric jets, geometry-guided filtering, MetalFX native temporal denoising, velocity shutter, 16-bit RGBA to 10-bit BT.709 HEVC via VideoToolbox hardware',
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
 const film=spawn(binary,[...driver,'full'],{env,stdio:['ignore','pipe','inherit']})
 const video=spawn('ffmpeg',[...contract,partial],{stdio:['pipe','ignore','inherit']})
 const results=await Promise.allSettled([watch(film),watch(video),pipeline(film.stdout,video.stdin)])
 for(const result of results)if(result.status==='rejected')throw result.reason
 const {video:stream,report}=inspectVideo(partial,s,src)
 checkPicture(stream,s.target_frames)
 const sound=report.streams.find(x=>x.codec_type==='audio')
 if(sound.sample_rate!=='44100'||sound.channels!==2||+sound.duration_ts!==4289526||+sound.start_time!==0||+stream.start_time!==0)throw Error('Audio or picture timebase mismatch')
 execFileSync('ffmpeg',['-v','error','-xerror','-i',partial,'-f','null','-'])
 checkChapterTrack(partial)
 receipt.timing={path:'runs/native-times.csv',...await fingerprint(trace)}
 const fp=await fingerprint(partial)
 await link(partial,output)
 await unlink(partial)
 receipt.outputs.push({variant:variant.id,generation_id:identity.id,path:identity.path,...fp})
 receipt.validation={chapters:chapterList.length,title:variant.label,full_decode:'passed',audio_packets:'identical',picture_frames:+stream.nb_read_frames,codec:stream.codec_name,profile:stream.profile,colour:stream.color_space,pixel_format:stream.pix_fmt,audio_sample_rate:+sound.sample_rate}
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
