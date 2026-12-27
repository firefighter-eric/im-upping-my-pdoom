// Reconstruct the real winding about the moving, tilting long axis. Do not
// count camera roll, image motion, heading keys or a pan in place as a lap.
import assert from 'node:assert/strict'
import {Matrix4,Quaternion,Vector3} from 'three'
import layout from './flight16/flight16-layout.json' with {type:'json'}
import {camera,fleet,armOpen,catches,orbits,fps,frames,exposureSamples,sampleFrame,takeoff,
  visible,isolateAt,swaps,cue} from './camera.mjs'

const F=new Vector3(Math.sin(41*Math.PI/180),Math.cos(41*Math.PI/180),0)
const deg=180/Math.PI, round=x=>Number(x.toFixed(6))
const stats=orbits.map(()=>[])
const turns=[]
// The coastal bank is a 14 × 24 m patch centred 784 m behind the tower,
// with local heights 0…1.297 m. Its entire bounding sphere must pass behind
// the eye before the offline renderer stops submitting the mesh.
const bank=F.clone().multiplyScalar(-784).setZ(.83+.65)
const bankRadius=Math.hypot(7,12,.65)
const tripod=camera(0),first=orbits[0],rocket=t=>fleet(t).find(s=>s.id===first.id)
assert.equal(takeoff,3)
assert(rocket(takeoff).center.z>rocket(0).center.z)
let locked=0,bankClearAt=null,maxTravel=0,lastScreen=null,previous=tripod
for(let i=0;i<=first.start*fps;i++){
  for(let j=0;j<exposureSamples;j++){
    const t=sampleFrame(i,j)/fps,c=camera(t)
    if(t<=takeoff){
      assert.deepEqual(c,tripod)
      locked++
    }
    const clear=bank.clone().sub(c.eye).dot(c.dir)+bankRadius<0
    if(clear&&bankClearAt===null)bankClearAt=t
    if(bankClearAt!==null)assert(clear)
  }
  const t=i/fps,c=camera(t)
  if(t>takeoff){
    assert(c.eye.z>previous.eye.z&&c.tan>previous.tan&&c.shift<previous.shift)
  }
  const d=rocket(t).center.clone().sub(c.eye),z=d.dot(c.dir)
  const x=.5+(d.dot(c.right)/z-c.lateral)/(1.125*c.tan)
  const y=.5-(d.dot(c.up)/z-c.shift)/(2*c.tan)
  assert(z>0&&Math.abs(x-.5)<.04&&y>.39&&y<.92)
  if(lastScreen)maxTravel=Math.max(maxTravel,Math.hypot(x-lastScreen.x,y-lastScreen.y))
  lastScreen={x,y}
  previous=c
}
assert(bankClearAt!==null&&bankClearAt<155/30&&maxTravel<.006)
const opening={takeoff_s:takeoff,locked_samples:locked,bank_behind_camera_s:round(bankClearAt),
  peak_stack_center_step_normalized:round(maxTravel),orbit_entry_s:first.start}
let priorEye,sign=0
assert.deepEqual(orbits.map(o=>o.type),[1,3,2])
let prev,priorStep=0,maxStep=0,maxChange=0,maxRoll=0,last=-Infinity
for(let i=0;i<frames;i++){
  for(let j=0;j<exposureSamples;j++){
    const t=sampleFrame(i,j)
    assert(t>last)
    last=t
  }
  const t=i/fps,ships=fleet(t),c=camera(t,ships)
  if(t>16)assert(!ships.some(s=>s.type===1&&s.id!==41))
  if(t>=24.5)assert(!ships.some(s=>s.type===1))
  if(priorEye!==undefined){
    const move=Math.sign(c.eye.z-priorEye)
    if(move&&sign&&sign!==move)turns.push({frame:i-1,t:(i-1)/fps,z:round(priorEye)})
    if(move)sign=move
  }
  priorEye=c.eye.z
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
    const screenX=.5-(d.dot(c.right)/depth+c.lateral)/(1.125*c.tan)
    const screenY=.5+(d.dot(c.up)/depth+c.shift)/(2*c.tan)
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
assert.equal(turns.length,3)
assert(turns[1].z<80&&turns[2].z>1300)
const dockings=catches.map(({id,t},index)=>{
  const stage=index?'starship-s43':'super-heavy-b23'
  const pin=layout.contacts[stage],seat=layout.railHeight.booster
  const at=Math.round(t*fps)
  const framesHeld=index?frames-at:180
  for(let i=at;i<at+framesHeld;i++){
    const f=fleet(i/fps),a=f.find(s=>s.id===id),c=camera(i/fps,f)
    assert.equal(armOpen(i/fps),0)
    assert(a.size===1&&a.length<1e-9&&Math.abs(a.rot.w-1)<1e-8)
    assert(a.base.distanceTo(new Vector3(0,0,seat-pin))<1e-6)
    if(i===at)assert(c.eye.z<seat)
  }
  const s=fleet(t).find(o=>o.id===id)
  return {stage,frame:at,time_s:round(t),base_z_m:round(s.base.z),pin_z_m:round(s.base.z+pin),
    eye_z_m:round(camera(t).eye.z),rail_z_m:seat,closed:true,engine_off:true,held_frames_tested:framesHeld}
})
// Conservative capsules for the GLB (including the fins) and luminous
// volume. Positive clearance puts the whole object beyond the chosen edge.
function clearances(index,t) {
  const paths=fleet(t),cam=camera(t,paths)
  const components=index===0?[cam.right,1.125*.5]:[cam.up,1]
  return orbits.slice(index,index+2).map((o,k)=>{
    const s=paths.find(s=>s.id===o.id)
    const side=k?1:-1
    const bias=index?cam.shift:cam.lateral
    const n=components[0].clone().multiplyScalar(side)
      .addScaledVector(cam.dir,-components[1]*cam.tan-side*bias).normalize()
    const gap=p=>p.clone().sub(cam.eye).dot(n)
    const body=Math.min(gap(s.base),gap(s.tip))-9.6
    const jetEnd=s.base.clone().addScaledVector(s.axis,-s.length*1.4)
    const jet=Math.min(gap(s.base),gap(jetEnd))-(2.85*s.width+2)
    assert(body>0&&jet>0,'Subject or plume in frame during handoff at '+t)
    return {id:o.id,hull_clearance_m:round(body),plume_clearance_m:round(jet)}
  })
}
const handoffs=swaps.map((t,i)=>{
  const firstFrame=Math.ceil(t*fps)
  const samples=[t,sampleFrame(firstFrame-1,0)/fps,sampleFrame(firstFrame,exposureSamples-1)/fps]
  const tests=samples.map(v=>clearances(i,v))
  return {first_frame:firstFrame,seconds:t,exit:i?'bottom':'left',enter:i?'top':'right',
    subjects:tests[0].map(({id},k)=>({id,min_hull_gap_m:Math.min(...tests.map(r=>r[k].hull_clearance_m)),
      min_plume_gap_m:Math.min(...tests.map(r=>r[k].plume_clearance_m))}))}
})
let minimum=40,maximum=0,priorWeight=1,single=0,wide=0
const counts={41:0,42:0,44:0}
for(let i=0;i<frames;i++){
  const id=i<830?41:i<1710?42:44
  for(let j=0;j<exposureSamples;j++){
    const f=sampleFrame(i,j),t=f/fps,line=cue(f)
    const [weight,target,trails,actors]=line.slice(16,20)
    assert(line.length===820&&line.every(Number.isFinite))
    assert(weight<=priorWeight&&weight>=0)
    priorWeight=weight
    assert.equal(target,id)
    assert.equal(actors,trails+1)
    assert.equal(line[20*actors+11],id===41?1:id===42?3:2)
    assert(line.slice(20*(actors+1),819).every(x=>x===0))
    if(t<=takeoff){
      assert.equal(weight,1)
      assert.deepEqual(visible(t).ships,fleet(t))
      minimum=Math.min(minimum,actors)
      maximum=Math.max(maximum,actors)
      wide++
    }
    if(t>=isolateAt){
      assert.equal(actors,1)
      assert.equal(weight,0)
      single++
    }
    counts[id]++
  }
}
assert(minimum>20&&maximum<=39&&single>17000)
const visibility={wide_samples:wide,wide_count:[minimum,maximum],fade_seconds:[takeoff,isolateAt],
  single_actor_samples:single,actor_count_after_fade:1,active_samples:counts,handoffs}
console.log(JSON.stringify({fps,frames,opening,turns,dockings,visibility,ordered_samples:frames*exposureSamples,
  peak_camera_step_deg:round(maxStep),peak_step_change_deg:round(maxChange),peak_bank_deg:round(maxRoll),laps},null,2))
