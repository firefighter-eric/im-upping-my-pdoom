// Original 540 x 960 long-lens gate -> one B23 approach in the Z-up assembly.
// A single exposure supplies lateral displacement, descent, attitude and throttle.
// Depth, the compressed approach clock and the FPV move are shot choreography.
import tracks from './flight16/tracks.json' with {type:'json'}
import layout from './flight16/flight16-layout.json' with {type:'json'}
import {sample} from './flight16/motion.ts'
import {Vector3} from 'three'
import {writeFileSync} from 'node:fs'
import {join} from 'node:path'
const rad=Math.PI/180, up=new Vector3(0,0,1)
const ease=(a,b,v)=>{let k=Math.max(0,Math.min(1,(v-a)/(b-a)));return k*k*(3-2*k)}
const contact=layout.contacts['super-heavy-b23']
const rest=layout.railHeight.booster-contact
const [endX,endY]=sample(tracks.booster,9.58)
export function flight(t){
  const u=4+(96-tracks.origin)/tracks.cycle + .482*t
  const [x,y,len,angle,jet,beam]=sample(tracks.booster,u)
  const lean=angle*rad*(1-ease(8.25,9.25,u))
  const d=(x-endX)/.795, side=.68*(1-ease(5.25,7.1,u))
  const axis=new Vector3(.76*Math.sin(lean),-.65*Math.sin(lean),Math.cos(lean)).normalize()
  const base=new Vector3(side*d,-1.64*d,rest+(endY-y)/.795+contact).addScaledVector(axis,-contact)
  const open=.561*(1-ease(7.56,8.96,u))
  return {base,axis,u,open,jet:jet*72.3/len,beam:beam*72.3/len}
}
// seconds after handoff, camera xyz, aim xyz, bank, vertical field of view.
// The first leg rides with the stage. The second dives through the tower throat.
const moving=[
 [-.32,-325,-627, -126, 0,0,31,   2,46],
 [0,   -215,-417, -65,  0,0,31,  10,54],
 [.38, -106,-219,  19,  0,0,33,  20,60],
 [.85,  -45, -95,  71,  0,0,38,  12,69],
 [1.36, -15, -42,  92,  1,0,45, -15,83],
 [1.85,  -1, -20,  88,  1,0,51, -38,96],
 [2.27,   5, -10,  76,  1,0,52, -23,101],
 [2.63,   4,  -7,  60,  1,0,42,   5,102],
 [3.05,  -1,  -7,  36, -1,0,20,  32,104],
 [3.46,  -6,  -7,  14, -2,0, 3,  34,105],
 [3.93,  -9, -10,  -5, -1,0,-2,   6, 99],
 [4.40,  -6, -15, -11,  0,1,-3, -27, 94],
 [4.88,   2, -13,  -9,  0,1,-2, -36, 94],
 [5.28,   8,  -7,  -5,  0,4, 5, -19, 99],
 [5.60,  11, 0,  4,  0,14,16,  10,101],
]
function point(f,x,y,z){return f.base.clone().addScaledVector(f.axis,Math.max(0,z)).add(new Vector3(x,y,Math.min(0,z)))}
const keys=moving.map(([t,x,y,z,i,j,k,b,f])=>{
 const stage=flight(t)
 return [t,...point(stage,x,y,z).toArray(),...point(stage,i,j,k).toArray(),b,f]
}).concat([
 [5.94, 10,-24,118,  0,  0,127,  31, 98],
 [6.25,  6,-11,132, -1, 10,126,  36, 98],
 [6.54,  0,  1,135,  0, 13,117,  14,103],
 [6.82, -3, 10,126,  1, 16,105, -19,106],
 [7.06,  0, 14,115, 12, 13,101, -55,106],
 [7.32, 10, 13,104, 18,  0, 96, -57,102],
 [7.62, 21,  6, 95,  4,-10, 87, -34, 93],
 [8.02, 31, -9, 85,  0, -3, 91,  -7, 87],
 [8.50, 34,-26, 79, -1,  3, 96,  13, 83],
 [9.10, 28,-45, 81,  0,  7, 95,  10, 84],
 [9.65, 18,-53, 86,  0,  8, 96,   2, 81],
 [10.2, 10,-57, 90,  0,  9, 97,   0, 80]
])
// Cubic, time-weighted, continuous velocity on the entire chase, including the handoff.
function spline(t){
 const i=Math.min(keys.length-2,Math.max(0,keys.findLastIndex(row=>row[0]<=t)))
 const a=keys[Math.max(i-1,0)], b=keys[i], c=keys[i+1], d=keys[Math.min(i+2,keys.length-1)]
 const h=c[0]-b[0], u=(t-b[0])/h
 return b.map((v,k)=>v+u*u*(3-2*u)*(c[k]-v)+h*u*(1-u)*
 ((1-u)*(c[k]-a[k])/(c[0]-a[0])-u*(d[k]-v)/(d[0]-b[0])))
}
export function cue(frame){
 const t=Math.max(-.32,(frame-96)/30), f=flight(t)
 const [,x,y,z,i,j,k,bank,fov]=spline(t)
 const eye=new Vector3(x,y,z), dir=new Vector3(i,j,k).sub(eye).normalize()
 const buffeting=(.0015+.004*Math.exp(-((t-4.43)**2)/.61))*ease(0,1,t)
 dir.add(new Vector3(Math.sin(t*51.3), Math.sin(t*43.8), Math.sin(t*67)).multiplyScalar(buffeting)).normalize()
 const right=dir.clone().cross(up).normalize().applyAxisAngle(dir,bank*rad)
 const top=right.clone().cross(dir)
 const q=Math.max(0,(frame-69)/27)
 const zoom=1+1.98*q*q*q
 const [tx,ty,len,tilt]=sample(tracks.booster,4+(frame-tracks.origin)/tracks.cycle)
 const kx=1-1/zoom
 const cropX=270+(tx-.5*len*Math.sin(tilt*rad)-270)*Math.min(1,kx*1.50)
 const cropY=480+(ty+.5*len-480)*Math.min(1,kx*1.50)
 return [...eye.toArray(),Math.tan(.5*fov*rad),...right.toArray(),frame,...top.toArray(),f.open,
    ...dir.toArray(),f.u,...f.base.toArray(),f.jet,...f.axis.toArray(),f.beam,
    cropX,cropY,zoom,bank*rad*ease(84,96,frame)]
}
export function writeCues(folder){
 const data=[]
 for(let i=0;i<384;i++)for(let j=0;j<4;j++)
   data.push(...cue(i+(j-1.5)*.14))
 writeFileSync(join(folder,'cues.bin'),Buffer.from(new Float32Array(data).buffer))
}
