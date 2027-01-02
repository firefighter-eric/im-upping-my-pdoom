import {flowFrame} from './flow.mjs'
// Camera keys are [bearing, elevation, field width in metres, aim x,y,z,
// screen offset x,y in fractions of image, aircraft bank, horizon cant].
import fs from 'node:fs'
import path from 'node:path'
import {rig,cache,s,rad} from './rig.mjs'
const v=path.resolve(import.meta.dirname,'..')
const {fps}=JSON.parse(fs.readFileSync(v+'/manifest.json')).settings
const speed=fps/30
const bytes=a=>Buffer.from(a.buffer,a.byteOffset,a.byteLength)
const built=new Map()
function connect(id,mode,action){
 const key=[id,mode,action].join('-')
 if(built.has(key))return built.get(key)
 let r=rig(id,mode,action),stem=cache+'/'+key
 const ranges=new Uint32Array([id,r.groups.length,r.links.length,r.sorted.length,...r.indices])
 fs.writeFileSync(stem+'.pack',Buffer.concat([bytes(ranges),bytes(r.links),bytes(r.sorted)]))
 // Keep the light motion rig only. All triangles live in the cache.
 for(let g of r.groups)delete g.list
 delete r.sorted
 r.key=key;built.set(key,r)
 return r
}
export function build(shots,name,only=-1){
 const records=[]
 for(const [idx,shot] of shots.entries()){
  if(only!==-1&&!only.includes(idx))continue
  const {id,mode='air',action='none',from,to,cam,end=cam,focal=1.85,light=0}=shot
  const r=connect(id,mode,action)
  const list=[r]
  if(shot.duo)list.push(connect(1,'air','none'))
  const a=cam,b=end,duration=(to-from)/fps
  const stream=[],flows=[]
  for(let f=from;f<to;f++){
   let u=(f-from)/(to-from-1),t=f/fps
   const x=shot.duo?s(0,.43,u):.46*u+.54*s(0,1,u)
   const q=action==='burst'?(f-shot.attack)/(shot.closed-shot.attack):u
   let amount=s(.035,.365,q)*(1-s((shot.closed-shot.attack)/fps<3?.765:.829,1,q))
   let stroke=s(.085,.88,u)
   if(shot.stroke)stroke=shot.stroke[0]+(shot.stroke[1]-shot.stroke[0])*s(.035,.94,u)
   const mix=(i,D=0)=>((a[i]??D)*(1-x)+(b[i]??a[i]??D)*x)
   let width=Math.exp(Math.log(a[2])*(1-x)+Math.log(b[2])*x)
   if(action==='burst'&&mode!=='fan')width*=1+.115*amount
   // Keep the outer wing and detached parts away from the reading area.
   if(name==='film'&&!shot.duo&&[2,6,33,36].includes(idx))width*=1.085
   if(name==='film'&&idx===19)width*=1.075
   if(name==='film'&&idx===20)width*=1.09
   if(name==='film'&&idx===24)width*=1.12
   if(name==='film'&&idx===25)width*=1.08
   if(name==='film'&&idx===36)width*=1.06
   if(shot.zoom)width*=1+shot.zoom*Math.sin(x*Math.PI)
   const center=r.meta.center
   let focus=[mix(3,center[0]),mix(4,center[1]*.78),mix(5,0)]
   const env=mode==='ground'?1:0
   const exposure=shot.exposure??1
   const fade=(name==='film'?s(-.07,.3,t)*(1-s(96.44,97.26,t)):1)
   const ink=(shot.holdIn?1:s(0,4*speed,f-from))*(shot.holdOut?1:1-s(0,3*speed,f-to+1+3*speed))
   const frame=[...focus,width,mix(0),mix(1),focal,mix(9),mix(6),mix(7,-.012)+(idx===26?.025:0),env,light,t,exposure,fade,ink]
   frame.push(...r.pose(stroke,t,amount,mix(8),[0,0,0],shot.pitch??0,shot.swivel?shot.swivel[0]+(shot.swivel[1]-shot.swivel[0])*s(.015,.879,u):stroke))
   flows.push(bytes(flowFrame(shot,idx,r,u,stroke,amount)))
   if(shot.duo)frame.push(...list[1].pose(0,t,0,0,shot.duo))
   if(frame.some(q=>!Number.isFinite(q)))throw Error('nonfinite frame '+f)
   stream.push(bytes(new Float32Array(frame)))
  }
  fs.writeFileSync(cache+'/'+name+idx+'.motion',Buffer.concat(stream))
  fs.writeFileSync(cache+'/'+name+idx+'.motion.air',Buffer.concat(flows))
  records.push({...shot,index:idx,duration,meshes:list.map(l=>l.key),motion:name+idx+'.motion'})
 }
 fs.writeFileSync(cache+'/'+name+'.json',JSON.stringify(records,null,2))
}
if(process.argv[1]===import.meta.filename)build(JSON.parse(fs.readFileSync(v+'/data/storyboard.json')).shots,'film')
