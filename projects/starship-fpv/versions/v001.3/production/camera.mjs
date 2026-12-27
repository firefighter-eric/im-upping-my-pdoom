// Flight 16. One clock drives the original three trains of exposures, the
// moving local reference frames and a single world-space perspective camera.
import {Vector3,Quaternion,Matrix4} from 'three'
import {writeFileSync} from 'node:fs'
import {join} from 'node:path'
import {pose,origin as gateOrigin,cycle} from './flight16/motion.ts'

export const fps=60, frames=2760, exposureSamples=7
const rad=Math.PI/180, tau=2*Math.PI
const Z=new Vector3(0,0,1), R=new Vector3(Math.cos(41*rad),-Math.sin(41*rad),0)
const F=Z.clone().cross(R), origin=F.clone().multiplyScalar(-800).addScaledVector(Z,1.42)
const sat=u=>Math.max(0,Math.min(1,u))
const smooth=u=>{u=sat(u);return u*u*u*(10+u*(6*u-15))}
const ease=(a,b,x)=>smooth((x-a)/(b-a))
const mix=(a,b,w)=>a+(b-a)*w
const edgeSpeed=32

// Angles are unwrapped. The red curls describe winding numbers. Positive
// heights follow the two climbing stacks. Negative heights follow both returns.
export const orbits=[
  {type:1,id:3,start:360/fps, end:750/fps,  bearing:30,   depth:.966,scale:.78, sense:1, close:.39, outer:.88, tilt:18,climb:.47,bias:0},
  {type:1,id:4,start:950/fps, end:1340/fps, bearing:464,  depth:1.044,scale:.60,sense:1, close:.31,outer:.90, tilt:20,climb:.40,bias:-.123},
  {type:2,id:6,start:1540/fps,end:1930/fps, bearing:935,  depth:1.105,scale:.91,sense:-1,close:.46,outer:.94, tilt:17,climb:.395,bias:0},
  {type:3,id:2,start:2130/fps,end:2520/fps, bearing:1404, depth:.914,scale:.79, sense:-1,close:.375,outer:.925, tilt:19,climb:.445,bias:.078}
]
const hero=(type,id)=>orbits.find(o=>o.type===type&&o.id===id)
const subject=(ships,o)=>ships.find(s=>s.type===o.type&&s.id===o.id)
// A slow continuous sweep of the recorded epochs. Each stage keeps its
// identity across every wrap of the original 90-frame source clock.
const phase=t=>.154+.063*t+.32*(1-Math.exp(-.65*t))
const layers=[[],[1,1.11,1.196,.966,1.044,1.23,1.33,1.45,1.57],
  [1.59,1.42,1.315,1.28,1.22,1.28,1.105,1.186,1.278,1.28,1.22,1.103,1],
  [1.35,1.212,.914,1.149,1.31,1.23,1.134,1.102,1.084,1]]
export function fleet(t){
  const phaseNow=phase(t)
  return pose(gateOrigin+cycle*(phaseNow%1)).slice(1).map(([x,y,scale,tilt,h,el,az,alpha,type,u,jet,beam])=>{
    const epoch=Math.round(u-phaseNow),id=epoch<0?19-epoch:epoch
    const o=hero(type,id)
    const depth=o?.depth??layers[type][epoch]??(epoch<0?1:1.64+.074*(epoch-9))
    const axis=R.clone().multiplyScalar(Math.sin(tilt)).addScaledVector(Z,Math.cos(tilt))
    const transverse=R.clone().multiplyScalar(Math.cos(tilt)).addScaledVector(Z,-Math.sin(tilt))
    const yaw=az+41*rad+(type===2?2.28:type===1?.86:0)
    const xAxis=transverse.clone().multiplyScalar(Math.cos(yaw)).addScaledVector(F,Math.sin(yaw))
    const rot=new Quaternion().setFromRotationMatrix(new Matrix4().makeBasis(xAxis,axis.clone().cross(xAxis),axis))
    const natural=scale*Math.cos(el)*depth/.801
    const standIn=natural*(type===1?1.04:type===2?1.24:1.19)
    const lock=o?ease(o.start-6,o.start-2,t)*ease(o.end+8,o.end+3,t):0
    const size=mix(standIn,o?.scale??standIn,lock)
    // Follow the recorded centres even when a physical, fixed-size close
    // model replaces the scale inferred from the opening camera's projection.
    const center=origin.clone().addScaledVector(F,800*depth)
      .addScaledVector(R,(43+x*431/540-255)*depth/.64)
      .addScaledVector(Z,(738-y*767/960)*depth/.64).addScaledVector(axis,-h*natural*.5)
    const base=center.clone().addScaledVector(axis,-h*size*.5)
    const tip=center.clone().addScaledVector(axis,h*size*.5)
    const length=jet*depth/.801*(type===1?.78:1)
    const width=beam*depth/.801
    return {base,center,axis,rot,tip,h,size,type,id,u,length,width,alpha}
  }).filter(o=>o.size>0&&o.alpha>.015)
}
// An integrated speed ramp. Cruise speed is constant through the broad part
// of each turn. Both velocity and acceleration match the transfer at the ends.
function turnAngle(o,t) {
  const duration=o.end-o.start, dt=t-o.start, ramp=1.75
  const cruise=(360-edgeSpeed*ramp)/(duration-ramp)
  const a=sat(dt/ramp),b=sat((dt-duration+ramp)/ramp)
  const integral=u=>u**4*(2.5-3*u+u*u)
  const gain=ramp*(integral(a)-integral(b))+Math.max(0,dt-ramp)
  return o.bearing+edgeSpeed*dt+(cruise-edgeSpeed)*gain
}
function rig(ships,o,t){
  const body=subject(ships,o), u=sat((t-o.start)/(o.end-o.start)), H=o.scale*body.h
  const z=o.sense*(2*smooth(u)-1)
  // r and z are independent. A cos/sin pair perpendicular to the tilted
  // vehicle is preserved when solving for a prescribed world altitude.
  const cz=body.axis.z, anchor=body.center.clone().addScaledVector(body.axis,(o.climb*z+o.bias)*H/cz)
  return {anchor,radius:H*mix(o.outer,o.close,Math.sin(Math.PI*u)**4),
    tiltScale:1/cz,pitch:-o.tilt*z,bank:3+3.4*Math.sin(Math.PI*u)**4}
}
function lens(eye,angle,pitch,bank,tan,shift=0,lateral=0) {
  const yaw=angle*rad, elev=pitch*rad
  const right=R.clone().multiplyScalar(Math.cos(yaw)).addScaledVector(F,Math.sin(yaw))
  const dir=Z.clone().cross(right).multiplyScalar(Math.cos(elev)).addScaledVector(Z,Math.sin(elev))
  right.applyAxisAngle(dir,bank*rad)
  return {eye,dir,right,up:right.clone().cross(dir),bank,tan,shift,lateral,angle,pitch}
}
function fly(a,angle,tan=.86) {
  const x=Math.sin(angle*rad)*a.tiltScale, y=Math.cos(angle*rad)
  const eye=a.anchor.clone().addScaledVector(R,a.radius*x).addScaledVector(F,-a.radius*y)
  const bearing=angle+Math.atan2(x*y-y*Math.sin(angle*rad),y*y+x*Math.sin(angle*rad))/rad
  return lens(eye,bearing,a.pitch,a.bank,tan)
}
export function camera(t,ships=fleet(t)){
  const first=orbits[0],last=orbits[3]
  if(t<first.start) {
    const a=rig(ships,first,t), w=ease(1.32,6,t)
    const u=sat((t-4.125)/1.875)
    const angle=60*(u**4*(2.5-3*u+u*u))
    const b=fly(a,angle)
    // Approach on a rising arc. Lead the pan with the lift of the lens
    // shift. The position ends tangent to the first moving orbit.
    const eye=origin.clone().lerp(b.eye,w).addScaledVector(R,-54*Math.sin(Math.PI*w)**2)
    const lift=ease(1.55,5.42,t)
    return lens(eye,b.angle,b.pitch*lift+7*Math.sin(Math.PI*lift)**2,b.bank*w,
      mix(.75,.86,lift),(1-lift)*354.5/512,(1-lift)*3.5/512)
  }
  for(let i=0;i<orbits.length;i++){
    const o=orbits[i]
    if(t<=o.end)return fly(rig(ships,o,t),turnAngle(o,t))
    const next=orbits[i+1]
    if(next&&t<next.start){
      const dt=next.start-o.end,u=(t-o.end)/dt
      const advance=next.bearing-o.bearing-360
      const angle=o.bearing+360+u*advance+(edgeSpeed*dt-advance)*Math.sin(tau*u)/tau
      const a=rig(ships,o,t),b=rig(ships,next,t)
      const bridge=(4*u*(1-u))**3, w=smooth(u)-(i===2?.105:0)*bridge
      const rise=i===2?29*bridge:0
      return fly({anchor:a.anchor.lerp(b.anchor,w).addScaledVector(Z,rise),
        radius:mix(a.radius,b.radius,w)+[95,169,156][i]*bridge,
        pitch:mix(a.pitch,b.pitch,w)-rise*.30,tiltScale:mix(a.tiltScale,b.tiltScale,w),bank:3},
        angle,.86+.128*bridge)
    }
  }
  const a=rig(ships,last,t),u=sat((t-last.end)/4),w=smooth(u)
  const angle=last.bearing+360+128*(u-u**4*(2.5-3*u+u*u))
  a.radius=mix(a.radius,724,w)
  a.anchor.lerp(new Vector3(0,0,204),w)
  a.pitch=mix(a.pitch,28,w)
  a.tiltScale=mix(a.tiltScale,1,w)
  a.bank*=1-w
  return fly(a,angle,.86+.096*w)
}
export function cue(frame){
  const t=frame/fps,ships=fleet(t),c=camera(t,ships)
  const actors=ships.map(s=>{
    const range=Math.max(0,c.eye.distanceTo(s.center)-s.size*s.h*.5)
    // Keep all four close models detailed throughout the approach and transfers.
    const near=hero(s.type,s.id)&&range<440?0:range
    return [...s.base.toArray(),s.size,...s.rot.toArray(),...s.axis.toArray(),s.type,
      s.u,s.length,s.width,s.alpha,...s.center.toArray(),near]
  })
  if(actors.length>40)throw Error('Actor capacity')
  const focus=c.eye.clone().addScaledVector(c.dir,60)
  const packed=[...c.eye.toArray(),c.tan,...c.right.toArray(),frame*.5,...c.up.toArray(),c.shift,
    ...c.dir.toArray(),c.lateral,...focus.toArray(),actors.length,...actors.flat()]
  return packed.concat(Array(820-packed.length).fill(0))
}
export function sampleFrame(i,j){return i+((j+.5)/exposureSamples-.5)*.42}
export function writeCues(folder){
  const out=new Float32Array(frames*exposureSamples*820)
  for(let i=0;i<frames;i++)for(let j=0;j<exposureSamples;j++)
    out.set(cue(sampleFrame(i,j)),820*(exposureSamples*i+j))
  if(!out.every(Number.isFinite))throw Error('Bad coordinate')
  writeFileSync(join(folder,'cues.bin'),Buffer.from(out.buffer))
}
