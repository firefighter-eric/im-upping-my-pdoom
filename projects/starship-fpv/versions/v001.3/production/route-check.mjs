// Reconstruct the real winding about the moving, tilting long axis. Do not
// count camera roll, image motion, heading keys or a pan in place as a lap.
import assert from 'node:assert/strict'
import {Matrix4,Quaternion,Vector3} from 'three'
import {camera,fleet,orbits,fps,frames,exposureSamples,sampleFrame} from './camera.mjs'

const F=new Vector3(Math.sin(41*Math.PI/180),Math.cos(41*Math.PI/180),0)
const deg=180/Math.PI, round=x=>Number(x.toFixed(6))
const stats=orbits.map(()=>[])
let prev,priorStep=0,maxStep=0,maxChange=0,maxRoll=0,last=-Infinity
for(let i=0;i<frames;i++){
  for(let j=0;j<exposureSamples;j++){
    const t=sampleFrame(i,j)
    assert(t>last)
    last=t
  }
  const t=i/fps,ships=fleet(t),c=camera(t,ships)
  const basis=new Matrix4().makeBasis(c.right,c.up,c.dir.clone().negate())
  assert(Math.abs(basis.determinant()-1)<1e-8)
  const q=new Quaternion().setFromRotationMatrix(basis)
  const step=prev?deg*prev.angleTo(q):0
  maxStep=Math.max(maxStep,step)
  maxChange=Math.max(maxChange,Math.abs(priorStep-step))
  maxRoll=Math.max(maxRoll,Math.abs(c.bank))
  priorStep=step
  prev=q
  for(const [k,o] of orbits.entries()){
    if(t<o.start||t>o.end)continue
    const s=ships.find(s=>s.type===o.type&&s.id===o.id)
    const d=c.eye.clone().sub(s.center), across=F.clone().cross(s.axis).normalize()
    const x=d.dot(across),y=-d.dot(F),depth=-d.dot(c.dir)
    assert(depth>0)
    const screenX=.5-d.dot(c.right)/(1.125*depth*c.tan)
    const screenY=.5+d.dot(c.up)/(2*depth*c.tan)
    assert(screenX>.2&&screenX<.8&&screenY>.12&&screenY<.88)
    stats[k].push({a:Math.atan2(x,y),r:Math.hypot(x,y),eye:c.eye.z,target:s.center.z})
  }
}
const laps=stats.map((rows,k)=>{
  const {type,id,start,end,sense}=orbits[k]
  let sweep=0
  for(let n=1;n<rows.length;n++){
    const a=rows[n-1],b=rows[n],delta=b.a-a.a
    const increment=Math.atan2(Math.sin(delta),Math.cos(delta))
    assert(increment>0&&increment*deg<1.25)
    assert((b.eye-a.eye)*sense>0&&(b.target-a.target)*sense>0)
    sweep+=increment
  }
  assert(Math.abs(sweep*deg-360)<1e-6)
  const bounds=key=>[rows[0][key],rows.at(-1)[key]].map(round)
  return {type,id,start,end,degrees:round(sweep*deg),reversals:0,subject_center_in_frame:true,
    radius_m:[Math.min(...rows.map(r=>r.r)),Math.max(...rows.map(r=>r.r))].map(round),
    camera_z_m:bounds('eye'),target_z_m:bounds('target')}
})
assert(maxStep<1.2&&maxChange<.012)
console.log(JSON.stringify({fps,frames,ordered_samples:frames*exposureSamples,
  peak_camera_step_deg:round(maxStep),peak_step_change_deg:round(maxChange),peak_bank_deg:round(maxRoll),laps},null,2))
