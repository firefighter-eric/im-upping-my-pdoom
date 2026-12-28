// One editorial clock. Times are output frames at 60 Hz, including the
// fractional shutter offsets. The path is evaluated analytically at each one.
export const fps=60, frames=3474, takeoff=5, bpm=115, duration=frames/fps
export const beat=n=>takeoff+60*n/bpm
export const beatFrame=n=>Math.round(fps*beat(n))
export const events=[['departure',0],['booster',40],['ship',80],['two_towers',96],['rest',100]]
  .map(([name,n])=>({name,beats_after_entry:n,time_s:beat(n),frame:beatFrame(n),
    offset_ms:1000*(beatFrame(n)/fps-beat(n))}))

// Each knot binds an output frame to the flight parameter of the inherited
// rig, with a shared first derivative. Both second derivatives are zero.
// Even during the sound tail, particles, lighting and shutter time advance.
const knots=[
  [0,0,.47],[300,180,.915],[494,360,.95],[904,750,.98],[984.5,829.5,.96],
  [1115,950,.955],[1510,1340,1],[beatFrame(40),1382,1],
  [1931.5,1709.5,.90],[2360,2130,1],[2750,2520,1],[beatFrame(80),2574,1],
  [2809.5,2579.5,1],[2930,2657,.493],[beatFrame(96),2865,.81],[beatFrame(100),3000,1.06]
]
export function phaseFrame(frame){
  const i=knots.findIndex(k=>k[0]>frame)
  if(i<1){
    const [x,y,v]=knots[i===0?0:knots.length-1]
    return y+(frame-x)*v
  }
  const [x,y,v]=knots[i-1],[b,z,w]=knots[i]
  const dt=b-x,u=(frame-x)/dt,a=z-y-dt*v,d=dt*(w-v)
  return y+(frame-x)*v+u**3*(10*a-4*d+u*(-15*a+7*d+u*(6*a-3*d)))
}
export function outputFrame(source){
  const key=knots.find(k=>Math.abs(k[1]-source)<1e-8)
  if(key)return key[0]
  let a=0,b=frames
  for(let n=0;n<54;n++){
    const m=(a+b)/2
    if(phaseFrame(m)<source)a=m
    else b=m
  }
  return (a+b)/2
}
export const phase=t=>phaseFrame(t*fps)/fps
export const timeFor=t=>outputFrame(t*fps)/fps
