// Display silent, freshly rendered RGBA frames. No MP4 is opened or produced.
// Usage: node production/preview.mjs [--list | --bench] [first ignition hot]
import path from 'node:path'
import {readFile, access, mkdir} from 'node:fs/promises'
import {createHash,randomUUID} from 'node:crypto'
import {execFileSync,spawn} from 'node:child_process'
import {pipeline} from 'node:stream/promises'
import {once} from 'node:events'
import {existsSync} from 'node:fs'
const here=import.meta.dirname,v=path.dirname(here),root=path.resolve(v,'../../../..')
const cache=path.join(root,'.cache/spacex-v7'),bin=path.join(cache,'film')
const m=JSON.parse(await readFile(path.join(v,'manifest.json'),'utf8'))
const score=JSON.parse(await readFile(path.join(v,m.data.score),'utf8'))
const args=process.argv.slice(2)
if(args.includes('--list')){
 for(const c of score.events)console.log(c.scene.padEnd(14),String(c.frame).padStart(4),c.event)
 process.exit(0)
}
const bench=args.includes('--bench')
const choices=args.filter(x=>x!=='--bench')
const names=choices.length?choices:['first','ignition','hot','stage']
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
const env={...process.env,FLEET_INTERACTIVE:'1'}
delete env.FLEET_TIMINGS
if(bench)env.FLEET_TIMINGS=prepared
const command=[cache,path.join(v,'data'),path.join(here,'studio.metal'),...frames]
if(bench){
 const start=performance.now()
 execFileSync(bin,command,{env,stdio:['ignore','ignore','inherit']})
 console.log(JSON.stringify({mode:'native-720p-preview',frames:frames.length,scenes:names,
   seconds_including_startup:(performance.now()-start)/1000,measurements:path.relative(root,prepared)}))
}else{
 console.log('现场绘制，静音。空格暂停，S 单帧前进，Q 退出。')
 const display=spawn('ffplay',['-hide_banner','-v','error','-autoexit','-an','-framerate','30',
  '-f','rawvideo','-video_size','1280x720','-pixel_format','rgba','-window_title','SpaceX · MetalFX · 720p','-i','pipe:0'],
  {stdio:['pipe','ignore','inherit']})
 const film=spawn(bin,command,{env,stdio:['ignore','pipe','inherit']})
 let closed=false
 const player=once(display,'close').then(([code])=>{
  closed=true
  if(film.exitCode===null)film.kill('SIGTERM')
  if(code)throw Error('Playback exited '+code)
 })
 const result=once(film,'close').then(([code,signal])=>{
  if(code!==0&&code!==3&&signal!=='SIGTERM'&&signal!=='SIGPIPE')throw Error('Renderer error '+code)
 })
 try{
  await Promise.all([player,result,pipeline(film.stdout,display.stdin).catch(e=>{
   if(!['EPIPE','ERR_STREAM_PREMATURE_CLOSE'].includes(e.code))throw e
  })])
 }finally{
  if(!closed)display.kill('SIGTERM')
  if(film.exitCode===null)film.kill('SIGTERM')
 }
}
