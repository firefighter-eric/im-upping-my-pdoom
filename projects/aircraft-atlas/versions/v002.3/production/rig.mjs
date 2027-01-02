// Baked geometry is in metre-scale glTF rest coordinates. The same matrices
// drive primary visibility, reflections, cast shadows and previous positions.
import fs from 'node:fs'
import path from 'node:path'
import {Matrix4 as M,Vector3 as V,Quaternion as Q} from 'three'
const root=path.resolve(import.meta.dirname,'../../../../..')
export const cache=root+'/.cache/aircraft-atlas/materials-23'
export const rad=Math.PI/180
const mat=a=>new M().fromArray(a)
const trans=(x,y,z)=>new M().makeTranslation(x,y,z)
const rot=(z,x=0)=>new M().makeRotationZ(z*rad).multiply(new M().makeRotationX(x*rad))
const sat=t=>Math.min(1,Math.max(0,t))
export const s=(a,b,t)=>{let x=sat((t-a)/(b-a));return x*x*(3-2*x)}
const trip=([x,y,z])=>new V(x,z,-y)
function fraction(f,seq){
 if(!seq)return f
 for(let i=2;i<seq.length;i+=2)if(f<=seq[i])return seq[i-1]+(seq[i+1]-seq[i-1])*s(seq[i-2],seq[i],f)
 return seq.at(-1)
}
const wheel=/main[-_](strut|oleo|tire|wheel|tyre|doors|rim|wells|truck|bogie|leg|gear|braces|covers)|nose[-_](gear|strut|wheel|tire|tyre|rim|steer|oleo|door|bay|well)|wheel[-_]wells|^steering$|^steering_fork$|^brake_lines$|^main-shields$|^nose-shield$|^gear_doors$|^spray_comb$|^landing_lamps$|^front_(gear|oleo|well|yoke)|^fairing-doors$|^truck-and-strut$|^body_oleo$|^side_braces_and_locks$|^steering_links|^wing_oleo|^ya_registration_doors|^tail-skid|^skid-links|^doors$|^inboard-fittings$|^sponson_wells$|^nose_trunnions$/
const p51gear=/wheel|tyre|strut|doors|door-link|door-crank|tail-fork|main-bays|tail-well/
function visible(id,p,k){
 if(k==='fan')return p.center[0]>0&&/^(fan-blade|spinner|nacelle|outlet-guide|core-exhaust|cowl-latches)$/.test(p.part)
 if(k==='ground'||k==='detail'||id===11||id===10)return true
 if(id===1)return !p51gear.test(p.part)
 return !wheel.test(p.part)
}
// Move intact assemblies along their attachment axes. Each independent fan
// blade has its own pivot and azimuth. The markings travel with the shell.
function partMove(id,mode,p,pulse){
 const k=p.part,m=p.mat,[x,y,z]=p.center,sg=Math.sign(x),u=pulse
 if(mode==='fan'){
  const center=[6.082,1.909,6.21]
  let d=0,h=0
  if(k==='spinner')d=5.35
  if(k==='fan-blade'){
   const a=Math.atan2(y-center[1],x-center[0])
   return trans(Math.cos(a)*u*.50,Math.sin(a)*u*.50,3.35*u)
  }
  if(k==='outlet-guide')d=2.24
  if(k==='nacelle'){
   if(/Silver/.test(m))d=1.02
   if(/Titanium/.test(m))d=.58
   if(/Liner|Silence|Gasket/.test(m))d=-.38
   if(/Edge/.test(m))d=-.8
  }
  if(k==='core-exhaust')d=-2.57-(/Silver|Rivet|Gasket/.test(m)?.71:/Hot|Titanium/.test(m)?.35:0)
  if(k==='cowl-latches')h=0
  return trans(0,h*u,d*u)
 }
 let a=0,b=0,c=0
 if(id===16){
  if(/foreplane/.test(k)){a=1.6;b=.6;c=.3}
  if(/^wing|flap|aileron/.test(k)){a=2.45;b=-.33;c=-.42}
  if(/tail_fin|serial|tail_spine/.test(k)){a=.64;b=1.46;c=-.78}
  if(/exhaust|nozzle/.test(k)){a=.16;c=-1.5}
  if(/canopy|transparency/.test(k))b=1.72
  if(/seat|lap_belt/.test(k))b=.77
  if(/radome/.test(k))c=1.4
  if(/intake|inlet/.test(k)){a=.74;b=-.79}
  if(/ventral_fin/.test(k)){a=.5;b=-1.1}
 }
 if(id===8){
  if(/engine_cowl|engine_service|nacelle_livery|guide_vanes|fan|core_nozzle/.test(k)){
   a=2.2;b=-4.7;c=2.35
   if(k==='fan'){c+=6;b-=3.7}
   if(k==='core_nozzle')c-=5
  }
  if(/pylon/.test(k)){b=-2.2}
 }
 if(id===14){
  if(k==='exhaust_petals'){a=.46;c=-1.21}
  if(k==='exhaust_fittings'){a=.34;c=-.72}
  if(k==='exhaust_liner'){a=.16;c=-.27}
  if(/vertical_fin|fin_trim/.test(k)){b=.82;a=.27}
  if(/stabilator|plane_rim/.test(k)){a=.91}
 }
 if(id===4||id===2||id===6){
  const f=id===2?.6:1
  if(/fan|cowl|spinner|nacelle|guide|core-exhaust|reverser/.test(k)){a=3.25*f;b=-5.4*f;c=2.9*f}
  if(/fan-blade|spinner/.test(k)){c+=6.2*f}
  if(/fan-blade/.test(k)&&id===4){
   const ang=Math.atan2(y-2.68,x-sg*10.45)
   return trans((sg*a+.54*Math.cos(ang))*u,(b+.54*Math.sin(ang))*u,c*u)
  }
  if(/spinner/.test(k))c+=2*f
  if(/core-exhaust/.test(k))c-=4*f
  if(/pylon/.test(k)){a=1.9*f;b=-2.6*f}
  if(/aileron|flap|slat|tip|rib|high-lift|trailing|canoe|spoiler|sharklet/.test(k)){a=3.1*f;b=1.4*f;c=-2.1*f}
  if(/fin|rudder|wick/.test(k)){a=0;b=4.5*f;c=-2*f}
  if(/elevator|stabiliz|stabilise|^tail/.test(k)){a=3*f;c=-2*f}
 }
 if(id===1){
  if(/^wing|^flap$|aileron|landing-light/.test(k)&&k!=='wing-fairing'){a=1.14;b=-.51}
  if(/spinner|prop-blade/.test(k))c=1.14
  if(/hood|bubble|canopy-guide/.test(k))b=.95
  if(/rudder|fin/.test(k))b=.7
  if(/tailplane|elevator/.test(k)){a=0;c=-.62;b=.19}
 }
 return trans(sg*a*u,b*u,c*u)
}
export function rig(id,mode,action){
 const meta=JSON.parse(fs.readFileSync(cache+'/'+id+'.json'))
 const N=meta.nodes,P=meta.parts
 const motion=new Set(({nozzle:['nozzle'],droop:['nose','visor'],lift:['liftFan','nozzle'],whale:['hatch','lift'],open:['nose'],ramp:['hatch'],water:['gear','hatch','flap'],osprey:['tilt','gear','flap'],sweep:['sweep'],pitch:['elevator'],flaps:['flap']})[action]||[])
 const spin=/^(fan|propeller|rotor)$/
 const A=N.map(n=>{
  const rest=mat(n.local),inv=mat(n.world).invert(),pos=new V(),q=new Q(),scale=new V()
  rest.decompose(pos,q,scale)
  if(!n.motion)return {rest,inv}
  return {rest,inv,pos,q,scale,axis:trip(n.axis).normalize(),move:trip(n.travel||[0,0,0])}
 })
 // Blade edge coatings and the composite substrate share one translation.
 const roots=new Map()
 for(const p of P)if(p.part==='fan-blade'){
  if(!roots.has(p.node))roots.set(p.node,p.center)
  p.center=roots.get(p.node)
 }
 const center=meta.center
 const groups=[],map=new Map(),indices=[]
 const all=fs.readFileSync(cache+'/'+id+'.indices'),orig=new Uint32Array(all.buffer,all.byteOffset,all.length/4)
 const explode=action==='burst'
 const links=[]
 for(const [i,p] of P.entries()){
  if(!visible(id,p,mode)){links.push(0);continue}
  let j=p.node
  while(j!==-1&&!motion.has(N[j].motion)&&!spin.test(N[j].motion))j=N[j].parent
  const ref=explode?partMove(id,mode,p,1).elements.slice(12,15).map(x=>x.toFixed(3)).join('/'):''
  const tag=j+'|'+ref
  if(!map.has(tag)){map.set(tag,groups.length);groups.push({j,p,list:[],count:0})}
  const g=map.get(tag)
  links.push(g);groups[g].list.push(orig.subarray(p.off,p.off+p.count));groups[g].count+=p.count
 }
 const sorted=new Uint32Array(groups.reduce((t,g)=>t+g.count,0))
 let w=0
 for(let g of groups){indices.push(w,g.count);for(let l of g.list){sorted.set(l,w);w+=l.length}}
 let lastBase,lastWorld
 function mount(label){
   if(!label)return lastBase
   const j=N.findIndex(n=>n.part===label)
   if(j<0)throw Error('Unknown mount '+label)
   return lastBase.clone().multiply(lastWorld[j]).multiply(A[j].inv)
 }
 function pose(stroke,t,u,bank,place=[0,0,0],tilt=0,swivel=stroke){
  const base=trans(...place).multiply(trans(...center)).multiply(rot(bank,tilt+(id===1&&mode==='air'?12.8:0))).multiply(trans(...center.map(x=>-x)))
  const world=[]
  for(const [i,n] of N.entries()){
   const {rest,pos,q,scale,axis,move}=A[i]
   let local=rest
   if(motion.has(n.motion)||spin.test(n.motion)){
    let f=fraction(n.motion==='nozzle'?swivel:stroke,n.sequence)
    if(spin.test(n.motion))f=t*(mode==='fan'?.28:n.motion==='fan'?1.25:n.motion==='rotor'?2.2:2.9)
    local=new M().compose(pos.clone().addScaledVector(move,f),q.clone().multiply(new Q().setFromAxisAngle(axis,n.degrees*f*rad)),scale)
   }
   world[i]=n.parent<0?local:world[n.parent].clone().multiply(local)
  }
  lastWorld=world;lastBase=base
  return groups.flatMap(({p,j})=>{
   const m=base.clone()
   // The rotor turns around the translated engine, not vice versa.
   const outside=explode&&mode!=='fan'
   if(outside)m.multiply(partMove(id,mode,p,u))
   if(j>=0)m.multiply(world[j]).multiply(A[j].inv)
   if(explode&&!outside)m.multiply(partMove(id,mode,p,u))
   return m.elements
  })
 }
 return {meta,groups,indices,sorted,links:new Uint32Array(links),pose,mount}
}
