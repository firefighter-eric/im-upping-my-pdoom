// Inverse advection in each stage's coordinate system. Integrating the
// instantaneous wind matters during the flip: rotating a long displacement
// by the newest attitude used to sweep the entire field sideways in a frame.
import {Vector3} from 'three'
import {fleet,visible} from './trajectory.mjs'
import {frames,fps,phaseFrame} from './timeline.mjs'

function wind(i) {
  const f=phaseFrame(i),t=f/fps
  const {ships,focus,id}=visible(t,fleet(t))
  const s=ships[focus],up=s.type===1
  const rate=(up?.52:s.type===2?.64:.69)*.286
  const velocity=new Vector3(0,0,up?rate:-rate).applyQuaternion(s.rot.clone().invert())
  return {id,clock:f*.5,velocity,offset:new Vector3()}
}
function catalogue() {
  const table=[]
  for(let i=-1;i<=frames;i++){
    const row=wind(i),prior=table.at(-1)
    if(prior&&row.id===prior.id){
      const dt=(row.clock-prior.clock)*.5
      row.offset.copy(prior.offset).addScaledVector(prior.velocity,dt).addScaledVector(row.velocity,dt)
    }
    table.push(row)
  }
  return table
}
let table
// Immutable after construction. A frame and a random-access board sample
// produce the same displacement, independent of the render start or order.
export function advection(frame,id,clock){
  table??=catalogue()
  const k=Math.floor(frame),a=table[k+1],b=table[k+2]
  if(a.id!==b.id){
    // The actors change completely outside the gate. Extrapolate each wind
    // by less than one frame, never interpolate between unrelated volumes.
    const r=a.id===id?a:b
    if(r.id!==id)throw Error('No air field for active stage')
    return r.offset.clone().addScaledVector(r.velocity,clock-r.clock)
  }
  if(id!==a.id)throw Error('Air and subject clocks disagree')
  const dt=clock-a.clock,u=.5*dt/(b.clock-a.clock)
  return a.offset.clone().addScaledVector(a.velocity,dt*(1-u)).addScaledVector(b.velocity,dt*u)
}
