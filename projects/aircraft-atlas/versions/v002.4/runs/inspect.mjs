// Review both the encoded movie and its 21 visible chapter cells.
// An isolated --test invocation exercises the decoder on the stress clips.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {execFileSync,spawnSync} from 'node:child_process'
import {cache} from '../production/rig.mjs'
import {hash} from '../../../../../scripts/files.mjs'
process.chdir(path.dirname(import.meta.dirname))
const read=p=>JSON.parse(fs.readFileSync(p))
const manifest=read('manifest.json'),{chapters,shots}=read('data/storyboard.json')
const {settings:cfg,variants:[variant]}=manifest
const sample=process.argv[2]==='--test'
// Also allow read-only checks while the registry makes its independent count.
if(!sample&&!variant.output){
 const receipts=fs.readdirSync('runs').filter(f=>/^RUN_.*\.json$/.test(f)).map(f=>read('runs/'+f))
 const complete=receipts.filter(r=>r.status==='completed'&&r.version===manifest.version&&r.project_id===manifest.project_id)
 assert.equal(complete.length,1)
 variant.output=complete[0].outputs.find(o=>o.generation_id===variant.generation_id)
}
const N=sample?192:cfg.target_frames
const source=sample?cache+'/tests/stress.mp4':variant.output.path
const temp=fs.mkdtempSync(path.join(cache,sample?'test-read-':'read-'))
const hex=b=>createHash('sha256').update(b).digest('hex')
const args=['-nostdin','-v','error','-xerror','-n']
const ff=(...a)=>execFileSync('ffmpeg',[...args,...a],{maxBuffer:1e7})
const probe=(file,params)=>JSON.parse(execFileSync('ffprobe',['-v','error',...params,'-of','json',file],{maxBuffer:10e6}))
const check={date:new Date().toISOString(),project_id:manifest.project_id,version:manifest.version,variant:variant.id,
 generation_id:variant.generation_id,output_sha256:await hash(source),script_sha256:await hash('runs/inspect.mjs'),human_review:'pending'}
console.log('Decoded analysis scratch folder',path.basename(temp))
if(!sample){
 assert.equal(variant.output.sha256,check.output_sha256)
 const packets=name=>probe(name,['-select_streams','a:0','-show_packets','-show_data_hash','sha256','-show_entries','packet=pts,dts,duration,size,data_hash:packet_side_data=skip_samples,discard_padding']).packets
 const ref='../../../spacex-fleet/versions/v001.11/'
 const former=read(ref+'manifest.json')
 const music='../../'+manifest.inputs.audio.path
 const original=packets(music),studio=packets(ref+former.variants[0].output.path),delivery=packets(source)
 check.audio_packets=delivery.length
 check.audio_detail_sha256=[original,studio,delivery].map(arr=>hex(JSON.stringify(arr)))
 assert.equal(original.length,4189)
 assert.deepEqual(original,delivery)
 assert.deepEqual(studio,delivery)
 check.identical_payloads_sizes_times_and_padding={original:true,spacex:true}
 const mp4=probe(source,['-show_chapters','-show_streams','-show_format'])
 const video=mp4.streams.find(s=>s.codec_type==='video'),audio=mp4.streams.find(s=>s.codec_type==='audio')
 assert.deepEqual([video.width,video.height,video.avg_frame_rate,video.r_frame_rate,video.codec_name,video.profile,video.level,video.pix_fmt,video.color_space,video.color_transfer,video.color_primaries],
  [3840,2160,'60/1','60/1','h264','High',52,'yuv420p','bt709','bt709','bt709'])
 assert.equal(mp4.streams.filter(s=>s.codec_type==='audio').length,1)
 assert.equal(audio.codec_name,'aac')
 check.media={duration:Number(video.duration),audio_duration:Number(audio.duration),delta_ms:Math.abs(video.duration-audio.duration)*1000,bytes:+mp4.format.size,bitrate:+video.bit_rate,
  audio_rate:+audio.sample_rate,channels:audio.channels,width:video.width,height:video.height,frame_rate:video.avg_frame_rate,codec:video.codec_name,profile:video.profile,level:video.level,color:video.color_space}
 assert.ok(check.media.delta_ms<1000/60)
 assert.equal(mp4.chapters.length,chapters.length)
 check.chapters=mp4.chapters.map((c,i)=>{
  assert.equal(c.tags.title,chapters[i].title)
  assert.ok(Math.abs(c.start_time-chapters[i].frame/60)<.001)
  assert.ok(Math.abs(c.end_time-chapters[i].end/60)<.001)
  return {title:c.tags.title,start:+c.start_time,end:+c.end_time}
 })
 const stream=probe(source,['-select_streams','v:0','-show_packets','-show_entries','packet=pts,dts,duration,flags']).packets
 assert.equal(stream.length,N)
 assert.equal(video.time_base,'1/90000')
 const pts=[...stream].sort((a,b)=>a.pts-b.pts)
 check.bad_timestamps=pts.filter((p,i)=>p.pts!==1500*i||p.duration!==1500||i>0&&stream[i].dts<=stream[i-1].dts).length
 check.cuts_at_keyframes=shots.filter(s=>pts[s.from].flags.includes('K')).length
 assert.equal(check.bad_timestamps,0)
 assert.equal(check.cuts_at_keyframes,45)
 check.n_shots=shots.length
 check.max_cut_error_seconds=Math.max(...shots.map(s=>Math.abs(s.from/60-s.cue)))
 check.flight_seconds=shots.filter(s=>s.mode!=='ground').reduce((n,s)=>n+s.to-s.from,0)/60
 check.ground_seconds=N/60-check.flight_seconds
 check.scene_coverage=[...new Set(shots.map(s=>s.id))]
 check.disassembly_groups=[...new Set(shots.filter(s=>s.action==='burst').map(s=>s.id))]
}
const mark=(i,fraction)=>shots[i].from+Math.floor((shots[i].to-shots[i].from)*fraction)
const selected=[.58,.43,.45,.5,.5,.49,.53,.55,.62,.56,.66,.55,.46,.53,.55,.5,.59,.86,.44,.83,.78,.46,.5,.75,.39,.77,.74,.55,.65,.43,.57,.47,.49,.5,.46,.51,.76,.51,.75,.6,.5,.51,.79,.77,.56]
const feature=selected.map((x,i)=>mark(i,x))
const lineup=[2,8,10,11,13,16,17,19,20,22,24,26,28,30,31,33,35,37,40,42]
lineup.forEach((id,i)=>assert.equal(shots[id].id,i+1))
const aero=[mark(8,.23),mark(8,.8),mark(25,.35),mark(25,.93),mark(26,.48),mark(26,.81)]
const eye=[mark(27,.19),mark(27,.5),mark(27,.81)]
const boundaries=shots.slice(1).flatMap(s=>[s.from-1,s.from])
const samples=sample?[0,24,48,72,96,120,144,168]:[...new Set([...feature,...aero,...eye,...boundaries])].sort((a,b)=>a-b)
const motion='blackdetect=d=0.17:pic_th=0.95:pix_th=0.1,freezedetect=n=-48dB:d=0.33'
// Keep the expression tree shallow even with both sides of every cut.
const groups=[]
for(let k=0;k<samples.length;k+=12)groups.push('('+samples.slice(k,k+12).map(x=>'eq(n,'+x+')').join('+')+')')
const pick=groups.join('+')
const graph='[0:v]split=3[pic][line][frames];[pic]scale=384:216:flags=area,format=yuv420p,'+motion+',extractplanes=y[luma];'+
 '[line]crop=3840:6:0:2044,scale=1260:2:flags=area,format=rgb24[menu];'+
 "[frames]select='"+pick+"',scale=1280:720:flags=lanczos,setsar=1[select]"
const result=spawnSync('ffmpeg',['-nostdin','-hide_banner','-v','info','-xerror','-n','-i',source,'-filter_complex_threads','5','-filter_complex',graph,
 '-map','[luma]','-fps_mode','passthrough','-pix_fmt','gray','-f','rawvideo',temp+'/luma.y',
 '-map','[menu]','-fps_mode','passthrough','-pix_fmt','rgb24','-f','rawvideo',temp+'/rail.rgb',
 '-map','[select]','-fps_mode','passthrough','-q:v','2','-start_number','0',temp+'/check-%03d.jpg'],{encoding:'utf8',maxBuffer:4e6})
if(result.status!==0)throw Error(result.stderr.slice(-1800))
const luma=fs.openSync(temp+'/luma.y','r'),cells=fs.openSync(temp+'/rail.rgb','r')
const y=Buffer.alloc(384*216),c=Buffer.alloc(1260*2*3)
assert.equal(fs.fstatSync(luma).size,N*y.length)
assert.equal(fs.fstatSync(cells).size,N*c.length)
const changes=[],dark=[],errors=[],lowRepeats=[],hashes=new Set(),pictures=[]
let previous=-1
for(let n=0;n<N;n++){
 assert.equal(fs.readSync(luma,y,0,y.length,null),y.length)
 assert.equal(fs.readSync(cells,c,0,c.length,null),c.length)
 const digest=hex(y)
 if(hashes.has(digest))lowRepeats.push(n)
 hashes.add(digest)
 let score=-Infinity,cell=-1,bright=0
 for(let j=0;j<21;j++){
  let red=0
  for(let iy=0;iy<2;iy++)for(let dx=-4;dx<=4;dx++){
   const k=(iy*1260+j*60+30+dx)*3
   red+=c[k]-.5*(c[k+1]+c[k+2])
  }
  if(red/18>score){cell=j;score=red/18}
 }
 if(score<6){
  for(let k=0;k<y.length;k+=11)bright=Math.max(bright,y[k])
  if(bright<=28&&(n>N-25||n<6)){dark.push(n);continue}
 }
 const match=chapters.findIndex(s=>s.frame<=n&&s.end>n)
 if(!sample&&(match!==cell||score<5))errors.push({frame:n,match,cell,score,bright})
 if(previous!==cell)changes.push({frame:n,cell,name:shots[0].directory[cell]})
 previous=cell
}
fs.closeSync(luma);fs.closeSync(cells)
const rail={method:'Average a 9 by 2-pixel patch in each of 21 cells after area sampling rows 2044 to 2049. Check strongest red against the active chapter. Separately record fades to near black.',
 output_sha256:check.output_sha256,tested_frames:N,visible_frames:N-dark.length,black_tail_frames:dark,errors,changes,representative_frames:lineup.map(i=>feature[i])}
check.motion_check={filter:motion,detected:result.stderr.split(/[\n\r]/).filter(l=>/black_start|lavfi.freezedetect/.test(l)).map(s=>s.replace(/\[.*?\]\s*/,'')),
 size:'384 x 216 luma',distinct_downsampled_images:hashes.size,nonunique_downsampled_frames:lowRepeats,decoded_luma_sha256:await hash(temp+'/luma.y')}
check.frames=N
console.log({frames:N,railChanges:changes.length,dark,errors:errors.slice(0,3),lowRepeats:lowRepeats.slice(0,15),motion:check.motion_check.detected})
const still=n=>temp+'/check-'+String(samples.indexOf(n)).padStart(3,'0')+'.jpg'
for(const n of samples)assert.ok(fs.statSync(still(n)).size>2000)
function sheet(name,frames,width,grid,target=temp){
 const stem=temp+'/'+name+'-'
 frames.forEach((n,i)=>fs.linkSync(still(n),stem+String(i).padStart(3,'0')+'.jpg'))
 ff('-i',stem+'%03d.jpg','-vf','scale='+width+':-2:flags=lanczos,tile='+grid+':padding=4:margin=4:color=0x112436','-frames:v','1','-q:v','2',target+'/'+name+'.jpg')
}
if(sample){
 sheet('decoder',samples,336,'2x4')
 console.log('Decoder test passed')
 process.exit(0)
}
const save=(name,val)=>fs.writeFileSync('runs/'+name+'.json',JSON.stringify(val,null,2)+'\n',{flag:'wx'})
save('directory',rail)
sheet('lineup',lineup.map(i=>feature[i]),512,'4x5','runs')
sheet('highlights',[2,6,8,12,17,18,24,25,26,33,36,43].map(i=>feature[i]),640,'3x4','runs')
sheet('airflow',aero,656,'2x3','runs')
sheet('cuts',feature,344,'5x9','runs')
sheet('nozzles',eye,550,'1x3')
for(let i=0;i<4;i++)sheet('bound-'+i,boundaries.slice(i*22,i*22+22),342,'4x6')
const native=(frame,name,width)=>{
 const t=((frame-.1)/60).toFixed(9),target='runs/'+name+'.jpg'
 ff('-ss',t,'-i',source,'-map','0:v:0',...(width?['-vf','scale='+width+':-2:flags=lanczos']:[]),'-an','-frames:v','1','-q:v','2',target)
 pictures.push({frame,path:target,width:width??3840})
}
native(mark(1,.61),'cover',1920)
native(mark(44,.44),'end',1920)
for(const [i,name] of [[6,'c919-fan'],[8,'c919'],[25,'f35b-canopy'],[26,'f35b'],[33,'j20'],[27,'f22a']])native(feature[i],name)
check.stills=pictures
check.cut_frames=feature
check.rail_errors=errors.length
save('inspection',check)
assert.equal(errors.length,0)
assert.deepEqual(changes.map(r=>r.frame),chapters.map(s=>s.frame))
assert.ok(dark.every(n=>n>=N-15))
assert.ok(lowRepeats.every(n=>dark.includes(n)))
console.log('Inspection passed')
