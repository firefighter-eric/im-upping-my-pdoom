// Render fresh RGBA frames, optionally monitoring the corresponding soundtrack. No delivery file is opened.
// Usage: node production/preview.mjs [--list | --bench [--native] | --music] [first ignition hot]
import path from 'node:path'
import {readFile, access, mkdir} from 'node:fs/promises'
import {createHash,randomUUID} from 'node:crypto'
import {execFileSync,spawn} from 'node:child_process'
import {pipeline} from 'node:stream/promises'
import {Readable} from 'node:stream'
import {once} from 'node:events'
import {existsSync} from 'node:fs'
const here=import.meta.dirname,v=path.dirname(here),root=path.resolve(v,'../../../..')
const cache=path.join(root,'.cache/spacex-v10'),bin=path.join(cache,'film')
const m=JSON.parse(await readFile(path.join(v,'manifest.json'),'utf8'))
const score=JSON.parse(await readFile(path.join(v,m.data.score),'utf8'))
const args=process.argv.slice(2)
if(args.includes('--list')){
 for(const c of score.events)console.log(c.scene.padEnd(14),String(c.frame).padStart(4),c.event)
 process.exit(0)
}
const bench=args.includes('--bench')
const music=args.includes('--music')
const native=args.includes('--native')
if(native&&!bench)throw Error('Use --native with --bench')
if(bench&&music)throw Error('Choose either timing measurements or monitored playback')
const choices=args.filter(x=>x!=='--bench'&&x!=='--music'&&x!=='--native')
const names=choices.length?choices:music?['constellation','hot','release','launch','ascent','stage']:['first','ignition','hot','stage']
const clips=names.flatMap(n=>{
 if(n==='all')return score.events
 const c=score.events.find(x=>x.scene===n)
 if(!c)throw Error('Unknown shot '+n+' (see --list)')
 return [c]
})
const frames=clips.flatMap(c=>Array.from({length:c.end_frame-c.frame},(_,i)=>String(c.frame+i)))
if(frames.length>m.settings.target_frames)throw Error('Choose a shorter sequence')
const sha=async file=>createHash('sha256').update(await readFile(file)).digest('hex')
for(const [k,f] of Object.entries(m.data)){
 if(await sha(path.join(v,f))!==m.data_hashes[k])throw Error('Unsealed code or data: '+f)
}
if(existsSync(path.join(v,'.render.lock')))throw Error('Production render active. Leave its cache untouched.')
await mkdir(cache,{recursive:true})
const run=(cmd,params)=>execFileSync(cmd,params,{cwd:root,stdio:['ignore','ignore','inherit']})
const prepared=path.join(cache,'preview-'+randomUUID().slice(0,8)+'.csv')
const deps=await Promise.all(['geometry','components','fittings'].map(k=>readFile(path.join(v,m.data[k]),'utf8').then(JSON.parse)))
const cached=Object.entries(deps[0]).map(([k,v])=>[k+'.bin',v.derived])
for(const [k,e] of Object.entries(deps[1]))cached.push([k+'.bin',e.sha256],[k+'.parts',e.layers_sha256])
cached.push(['collar.bin',deps[2].sha256])
let rebuild=false
for(const [name,expected] of cached){
 const file=path.join(cache,name)
 if(!existsSync(file)||await sha(file)!==expected){rebuild=true;break}
}
if(rebuild)run(process.execPath,[path.join(here,'prepare.mjs')])
run('sh',[path.join(here,'build.sh')])
await access(bin)
const env={...process.env}
for(const k of Object.keys(env))if(k.startsWith('FLEET_'))delete env[k]
if(!native)env.FLEET_INTERACTIVE='1'
if(bench)env.FLEET_TIMINGS=prepared
const command=[cache,path.join(v,'data'),path.join(here,'studio.metal'),...frames]
if(bench){
 const start=performance.now()
 execFileSync(bin,command,{env,stdio:['ignore','ignore','inherit']})
 console.log(JSON.stringify({mode:native?'native-2160p60-fast-no-encode':'native-720p60-monitor',frames:frames.length,scenes:names,
   seconds_including_startup:(performance.now()-start)/1000,measurements:path.relative(root,prepared)}))
}else{
 // Decode the registered source once. Exactly 735 stereo sample frames
 // belong to each picture. Trim AAC padding at the real soundtrack end.
 // Even non-contiguous, reordered selections keep their original audio.
 const video=['-f','rawvideo','-framerate','60','-video_size','1280x720','-pixel_format','rgba','-i','pipe:0']
 const title=['-window_title','SpaceX · MetalFX · 720p60']
 let mix=null
 if(music){
  const source=path.resolve(v,'../..',m.inputs.audio.path)
  if(await sha(source)!==m.inputs.audio.sha256||score.source_sha256!==m.inputs.audio.sha256)throw Error('Music input mismatch')
  const hz=44100,bytes=4,limit=4289526
  const pcm=execFileSync('ffmpeg',['-nostdin','-v','error','-i',source,'-map','0:a:0',
   '-f','s16le','-ac','2','-ar',String(hz),'pipe:1'],{maxBuffer:bytes*(limit+1024)})
  if(pcm.length<bytes*limit||pcm.length>bytes*(limit+1023))throw Error('Unexpected source duration')
  const at=f=>bytes*Math.min(limit,f*(hz/m.settings.fps))
  mix=Buffer.concat(clips.map(c=>pcm.subarray(at(c.frame),at(c.end_frame))))
  if(Math.abs(mix.length/bytes-frames.length*735)>=735)throw Error('Monitoring timeline mismatch')
  console.log('原曲同步试听，'+(mix.length/bytes)+' 个立体声采样点，'+frames.length+' 帧。')
 }
 console.log('现场绘制'+(music?'，声音为时钟。':'，静音。')+'空格暂停，S 单帧前进，Q 退出。')
 const display=spawn('ffplay',['-hide_banner','-v','error','-autoexit',...title,...(music?
  ['-sync','audio','-framedrop','-f','nut','-i','pipe:0']:['-an',...video])],
  {stdio:['pipe','ignore','inherit']})
 // A raw NUT stream carries timestamps. Nothing is written to a movie or
 // sent to the network. The production renderer always copies AAC directly.
 const mux=music?spawn('ffmpeg',['-nostdin','-hide_banner','-v','error',...video,
  '-f','s16le','-ar','44100','-ac','2','-i','pipe:3','-map','0:v:0','-map','1:a:0',
  '-c:v','rawvideo','-threads:v','2','-pix_fmt','yuv420p','-c:a','pcm_s16le',
  '-f','nut','pipe:1'],{stdio:['pipe','pipe','inherit','pipe']}):null
 const film=spawn(bin,command,{env,stdio:['ignore','pipe','inherit']})
 const stop=p=>{if(p&&p.exitCode===null&&p.signalCode===null)p.kill('SIGTERM')}
 let closed=false
 const player=once(display,'close').then(([code])=>{
  closed=true
  stop(mux);stop(film)
  if(code)throw Error('Playback exited '+code)
 })
 const watch=(p,name)=>once(p,'close').then(([code,signal])=>{
  if(code!==0&&!closed)throw Error(name+' failed '+(code??signal))
 })
 const pipe=(from,to)=>pipeline(from,to).catch(e=>{
  if(!['EPIPE','ERR_STREAM_PREMATURE_CLOSE','ECONNRESET'].includes(e.code))throw e
 })
 try{
  const workers=[player,watch(film,'Renderer'),pipe(film.stdout,(mux??display).stdin)]
  if(mux)workers.push(watch(mux,'Audio monitor'),pipe(Readable.from([mix]),mux.stdio[3]),pipe(mux.stdout,display.stdin))
  await Promise.all(workers)
 }finally{
  stop(display);stop(mux);stop(film)
 }
}
