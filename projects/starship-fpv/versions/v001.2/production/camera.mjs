// Flight 16 as a spatial multiple exposure. A single off-axis perspective lens
// starts at the survey camera. A stroke on the supplied still is a ray, not a
// world coordinate. The fourth column gives distance along the optical axis.
import {Vector3, Quaternion, Matrix4} from 'three'
import {writeFileSync} from 'node:fs'
import {join} from 'node:path'
import tracks from './flight16/tracks.json' with {type:'json'}
import {pose,sample} from './flight16/motion.ts'

const rad=Math.PI/180, Z=new Vector3(0,0,1)
const R=new Vector3(Math.cos(41*rad),-Math.sin(41*rad),0), F=Z.clone().cross(R)
const smooth=(a,b,x)=>{const p=Math.min(1,Math.max(0,(x-a)/(b-a)));return p*p*(3-2*p)}
const origin=F.clone().multiplyScalar(-800).addScaledVector(Z,1.42)
export function survey(x,y,q){
  return origin.clone().addScaledVector(F,800*q).addScaledVector(R,(x-255)*q/.64).addScaledVector(Z,(761-y)*q/.64)
}
export function project(p) {
  const delta=p.clone().sub(origin),q=delta.dot(F)/800
  return [255+.64*delta.dot(R)/q,761-.64*delta.z/q,q]
}
// Screen pixels in the supplied 514 x 812 annotation. Only the 431 x 767
// rectangle starting at (43,23) is the film. No crop or plate is rendered.
// time, position (x,y,depth), point of regard (x,y,depth), roll in degrees
const stations=[
 [0,110,725,0,255,761,1,0],
 [1.55,110,725,0,255,761,1,0],
 [2.10,110,725,.023,246,750,1,-2],
 [2.65,121,709,.103,234,682,1,-6],
 [3.34,167,652,.285,240,584,1,-10],
 [4.10,226,587,.542,262,503,1.03,-5],
 [4.83,271,535,.784,271,456,.974,9],
 [5.44,284,491,.908,271,437,.961,21],
 [5.86,277,466,.926,268,424,.98,23],
 [6.38,238,444,.949,277,405,.986,2],
 [6.83,239,409,.966,281,362,1.013,-23],
 [7.43,289,359,.989,283,321,1.026,-22],
 [7.82,292,324,1.013,286,296,1.044,7],
 [8.27,257,301,1.029,286,266,1.064,31],
 [8.72,270,266,1.04,288,245,1.071,6],
 [9.15,300,230,1.059,290,220,1.084,-25],
 [9.64,319,199,1.075,293,198,1.093,-31],
 [10.04,284,195,1.053,263,221,1.104,-13],
 [10.63,219,186,1.012,138,237,1.05,11],
 [11.24,149,216,.996,126,264,1.046,31],
 [11.82,100,265,1.012,129,310,1.046,35],
 [12.23,90,307,1.037,137,323,1.055,21],
 [12.76,128,323,1.028,145,326,1.055,-17],
 [13.15,157,316,1.021,143,326,1.055,-32],
 [13.53,161,291,1.042,142,329,1.066,-8],
 [13.93,136,307,1.041,136,329,1.058,26],
 [14.47,118,366,1.028,149,416,1.078,31],
 [14.94,121,424,1.042,157,426,1.071,16],
 [15.34,148,454,1.064,158,422,1.088,-13],
 [15.73,174,451,1.052,154,422,1.076,-26],
 [16.05,190,436,1.038,152,422,1.071,-22],
 [16.43,166,437,1.016,173,423,1.090,9],
 [16.92,159,493,.996,236,480,1.025,22],
 [17.39,223,491,.969,274,474,1.001,7],
 [17.88,278,477,.944,310,459,.98,-16],
 [18.38,336,459,.913,330,446,.959,-30],
 [18.81,372,422,.946,344,389,1.021,-15],
 [19.24,378,374,.996,352,373,1.039,18],
 [19.67,351,354,1.017,351,381,1.041,29],
 [20.02,338,357,1.026,354,380,1.044,6],
 [20.39,361,365,1.016,353,369,1.049,-26],
 [20.91,402,320,.983,387,264,1.04,-32],
 [21.37,404,273,.96,387,242,1.045,-13],
 [21.85,382,237,.936,367,268,1.056,15],
 [22.29,392,190,.90,332,307,1.046,23],
 [22.85,421,163,.710,279,377,1.016,16],
 [23.54,439,149,.385,267,429,1,5],
 [24.12,443,145,.254,262,443,1,1]
]
// Cubic Hermite through the winding stroke, with bounded per-axis tangents.
// The low pass on the aim is continuous through the tight hand-drawn hooks.
function stroke(t) {
  if(t<=0)return stations[0]
  const i=Math.min(stations.length-2,stations.findLastIndex(k=>k[0]<=t))
  const a=stations[Math.max(0,i-1)],b=stations[i],d=stations[i+1],e=stations[Math.min(i+2,stations.length-1)]
  const u=(t-b[0])/(d[0]-b[0])
  return b.map((v,j)=>{
    const slope=(r,s)=>r===s?0:(s[j]-r[j])/(s[0]-r[0])
    const bounded=(p,q)=>p*q<=0?0:2*p*q/(p+q)
    const m=slope(b,d)
    return v+(d[j]-v)*u*u*(3-2*u)+(d[0]-b[0])*u*(1-u)*((1-u)*bounded(slope(a,b),m)-u*bounded(m,slope(d,e)))
  })
}
function direction(t) {
  const [,x,y,q,a,b,w]=stroke(t)
  return survey(a,b,w).sub(survey(x,y,q)).normalize()
}
export function camera(t){
  const [,x,y,q,,,,bank]=stroke(t)
  const eye=survey(x,y,q),dir=new Vector3(),bearing=new Vector3()
  // The gimbal tracks the pass. Bank follows a longer average of the bearing,
  // so a near-vertical climb cannot spin the horizon around the optical axis.
  const spread=79+39*smooth(10,12,t)+33*smooth(18,19,t)
  for(let j=-34;j<=34;j++){
    const aim=direction(Math.min(24.12,t+j/30))
    dir.addScaledVector(aim,Math.exp(-j*j/spread))
    bearing.addScaledVector(aim,Math.exp(-j*j/(spread*2.45)))
  }
  dir.normalize()
  const right=bearing.cross(Z).projectOnPlane(dir).normalize().applyAxisAngle(dir,bank*rad)
  const up=right.clone().cross(dir)
  const lift=smooth(1.55,4.83,t)
  const tan=.75+.24*smooth(2.35,5.45,t)+.105*smooth(9,12,t)+.03*smooth(21.35,23.96,t)
  return {eye,dir,right,up,tan,shift:(1-lift)*(761-406.5)/512,lateral:(1-lift)*3.5/512,bank}
}
// Phase stays continuous through the 90-frame exposure cadence. Ease down
// time as the pilot enters the formation, allowing a close pass at each epoch.
function phase(t){
  if(t<1.9)return .356-.85+(t/3)
  if(t<3.2)return .356-(3.2-t)**2/7.8
  return .356+.00015*(t-3.2)**2+.28*smooth(22,24,t)
}
const layers=[
  [],
  [1,1.09,1.175,1.052,.975,.982,1.034,1.075,1.107,1.157,1.22,1.31,1.42,1.54,1.68],
  [1.46,1.38,1.29,1.173,1.132,1.061,1.055,1.074,1.165,1.135,1.095,1.028,1],
  [1.254,1.144,1.068,1.042,.958,.919,.936,1.067,.997,1]
]
export function fleet(t){
  const f=phase(t), rows=pose(7+90*(f-Math.floor(f))).slice(1)
  return rows.map(([x,y,scale,tilt,h,el,az,alpha,type,u,jet,beam])=>{
    const id=Math.floor(u+.000001)
    const [depth]=sample(layers[type].map((k,n)=>[n+.356,k]),u)
    const pixels=scale*h*Math.cos(el)
    // Reconstruct the three paths in front of the original fixed viewpoint.
    const tip=survey(43+x*431/540,23+y*767/960,depth)
    const axis=R.clone().multiplyScalar(Math.sin(tilt)).addScaledVector(Z,Math.cos(tilt)).normalize()
    const yaw=az+41*rad+(type===2?2.28:type===1?.86:0)
    const across=R.clone().multiplyScalar(Math.cos(tilt)).addScaledVector(Z,-Math.sin(tilt))
    const xAxis=across.clone().multiplyScalar(Math.cos(yaw)).addScaledVector(F,Math.sin(yaw))
    const yAxis=axis.clone().cross(xAxis)
    const rot=new Quaternion().setFromRotationMatrix(new Matrix4().makeBasis(xAxis,yAxis,axis))
    const natural=pixels*depth/.801/h
    const size=natural*(type===1?1.04:type===2?1.23:1.19)
    const base=tip.clone().addScaledVector(axis,-size*h)
    const length=jet*depth/.801*(type===1?.78:1)
    const width=beam*depth/.801
    const center=tip.clone().lerp(base,.5)
    return {base,axis,rot,size,center,tip,h,type,id,u,alpha,length,width}
  }).filter(o=>o.alpha>.015&&o.size>0)
}
export function cue(frame) {
  const t=frame/30, c=camera(t), ships=fleet(t)
  const actors=ships.map(s=>{
    const near=Math.max(0,c.eye.distanceTo(s.center)-s.size*s.h*.5)
    return [...s.base.toArray(),s.size,...s.rot.toArray(),...s.axis.toArray(),s.type,
      s.u,s.length,s.width,s.alpha, ...s.center.toArray(),near]
  })
  if(actors.length>40)throw Error('Actor capacity')
  const mid=camera(Math.round(frame)/30)
  const focus=mid.eye.clone().addScaledVector(mid.dir,70)
  const packed=[...c.eye.toArray(),c.tan,...c.right.toArray(),frame,...c.up.toArray(),c.shift,
    ...c.dir.toArray(),c.lateral,...focus.toArray(),actors.length,...actors.flat()]
  return packed.concat(Array(820-packed.length).fill(0))
}
// Exposure duration in frames. Keep the central ray exactly at each frame
// time. Tighten the shutter on high angular velocities and the closest skim.
export const exposureSamples=13
export function shutter(t){
  const pass=(a,b,r)=>smooth(a-r,a,t)*smooth(b+r,b,t)
  const banking=Math.max(pass(5.9,9.6,.74),pass(11.23,16.9,.85),pass(17.6,20.68,.6),pass(21.74,22.37,.57))
  const hull=Math.max(pass(7.54,7.94,.31),pass(12.56,13.05,.38),pass(17.68,18.36,.29),pass(19.87,20.41,.46))
  return .255-.081*banking-.069*hull-.114*pass(13.88,14.26,.37)
}
export function sampleFrame(i,j){
  return i+((j+.5)/exposureSamples-.5)*shutter(i/30)
}
export function writeCues(folder){
  const out=new Float32Array(720*exposureSamples*820)
  for(let i=0;i<720;i++)for(let j=0;j<exposureSamples;j++)
    out.set(cue(sampleFrame(i,j)),820*(exposureSamples*i+j))
  if(!out.every(Number.isFinite))throw Error('Bad coordinate')
  writeFileSync(join(folder,'cues.bin'),Buffer.from(out.buffer))
}
