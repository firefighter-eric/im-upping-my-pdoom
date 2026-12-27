// Reconstruct the real winding about the moving, tilting long axis. Do not
// count camera roll, image motion, heading keys or a pan in place as a lap.
import assert from 'node:assert/strict'
import {Matrix4,Quaternion,Vector3} from 'three'
import layout from './flight16/flight16-layout.json' with {type:'json'}
import {camera,fleet,armOpen,catches,orbits,fps,frames,exposureSamples,sampleFrame,takeoff,
  visible,isolateAt,swaps,cue,revealAt,shipArmOpen,bankOut} from './camera.mjs'
import {beatFrame,events,phase,phaseFrame,timeFor} from './timeline.mjs'
import {boosterTower,shipTower,shipSite} from './site.mjs'

const F=new Vector3(Math.sin(41*Math.PI/180),Math.cos(41*Math.PI/180),0)
const deg=180/Math.PI, round=x=>Number(x.toFixed(6))
const stats=orbits.map(()=>[])
const nozzleGate=[]
const turns=[]
// The coastal bank is a 14 × 24 m patch centred 784 m behind the tower,
// with local heights 0…1.297 m. Its entire bounding sphere must pass behind
// the eye before the offline renderer stops submitting the mesh.
const bank=F.clone().multiplyScalar(-784).setZ(.83+.65)
const bankRadius=Math.hypot(7,12,.65)
const tripod=camera(0),first=orbits[0],rocket=t=>fleet(t).find(s=>s.id===first.id)
assert.equal(takeoff,5)
assert.equal(beatFrame(0),takeoff*fps)
assert.equal(beatFrame(40),Math.round(catches[0].t*fps))
assert.equal(beatFrame(80),Math.round(catches[1].t*fps))
assert(events.every(e=>Math.abs(e.offset_ms)<=500/fps))
const arrival=beatFrame(96)/fps,rest=beatFrame(100)/fps
assert.equal(phase(arrival),47.75)
assert.equal(phase(rest),50)
assert(rocket(takeoff).center.z>rocket(0).center.z)
let locked=0,bankClearAt=null,bankInvisibleAt=null,maxTravel=0,lastScreen=null,previous=tripod
for(let i=0;i<=first.start*fps;i++){
  for(let j=0;j<exposureSamples;j++){
    const t=sampleFrame(i,j)/fps,c=camera(t)
    if(t<=takeoff){
      assert.deepEqual(c,tripod)
      locked++
    }
    const clear=bank.clone().sub(c.eye).dot(c.dir)+bankRadius<0
    if(clear&&bankClearAt===null)bankClearAt=t
    if(phaseFrame(t*fps)*.5>=bankOut && bankInvisibleAt===null){
      assert(clear&&bankClearAt!==null&&t>bankClearAt+.1)
      bankInvisibleAt=t
    }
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
assert(bankClearAt!==null&&bankClearAt<timeFor(155/30)&&maxTravel<.006)
assert(bankInvisibleAt!==null)
const opening={takeoff_s:takeoff,locked_samples:locked,bank_behind_camera_s:round(bankClearAt),bank_masked_s:round(bankInvisibleAt),
  peak_stack_center_step_normalized:round(maxTravel),orbit_entry_s:first.start}
let priorEye,sign=0
assert.deepEqual(orbits.map(o=>o.type),[1,3,2])
let prev,priorStep=0,maxStep=0,maxChange=0,maxRoll=0,last=-Infinity
for(let i=0;i<frames;i++){
  for(let j=0;j<exposureSamples;j++){
    const t=sampleFrame(i,j)
    assert(t>last && phaseFrame(t)>phaseFrame(last))
    last=t
  }
  const t=i/fps,ships=fleet(t),c=camera(t,ships)
  if(phase(t)>16)assert(!ships.some(s=>s.type===1&&s.id!==41))
  if(phase(t)>=24.5)assert(!ships.some(s=>s.type===1))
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
    if(o.type===1){
      const v=s.base.clone().sub(c.eye),forward=v.dot(c.dir)
      const x=.5+(v.dot(c.right)/forward-c.lateral)/(1.125*c.tan)
      const y=.5-(v.dot(c.up)/forward-c.shift)/(2*c.tan)
      assert(forward>0&&x>.18&&x<.82&&y>.53&&y<.90,'Nozzle outside safe view at '+t)
      nozzleGate.push(y)
    }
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
  const framesHeld=frames-at
  const origin=index?shipSite:new Vector3()
  const rotation=index?new Quaternion(0,0,1,0):new Quaternion()
  for(let i=at;i<at+framesHeld;i++){
    const f=fleet(i/fps),a=f.find(s=>s.id===id),c=camera(i/fps,f)
    assert.equal((index?shipArmOpen:armOpen)(i/fps),0)
    assert(a.size===1&&a.length===0&&a.alpha===0&&a.rot.angleTo(rotation)<1e-8)
    assert(a.base.distanceTo(origin.clone().setZ(seat-pin))<1e-6)
    if(i===at)assert(c.eye.z<seat)
  }
  const s=fleet(t).find(o=>o.id===id)
  return {stage,tower:index?1:2,frame:at,time_s:round(t),axis_xy_m:[s.base.x,s.base.y],
    base_z_m:round(s.base.z),pin_z_m:round(s.base.z+pin),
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
    const slipEnd=s.base.clone().addScaledVector(s.axis,s.type===1?78:s.type===2?49:86)
    const slipStart=s.base.clone().addScaledVector(s.axis,-6)
    const mist=Math.min(gap(slipEnd),gap(slipStart))-12.8
    const jetEnd=s.base.clone().addScaledVector(s.axis,-s.length*1.4)
    const jet=Math.min(gap(s.base),gap(jetEnd))-(2.85*s.width+2)
    assert(body>0&&jet>0&&mist>0,'Subject or plume in frame during handoff at '+t)
    return {id:o.id,hull_clearance_m:round(body),plume_clearance_m:round(jet),mist_clearance_m:round(mist)}
  })
}
const handoffs=swaps.map((t,i)=>{
  const firstFrame=Math.ceil(t*fps)
  const samples=[t,sampleFrame(firstFrame-1,0)/fps,sampleFrame(firstFrame,exposureSamples-1)/fps]
  const tests=samples.map(v=>clearances(i,v))
  return {first_frame:firstFrame,seconds:t,exit:i?'bottom':'left',enter:i?'top':'right',
    subjects:tests[0].map(({id},k)=>({id,min_hull_gap_m:Math.min(...tests.map(r=>r[k].hull_clearance_m)),
      min_plume_gap_m:Math.min(...tests.map(r=>r[k].plume_clearance_m)),
      min_mist_gap_m:Math.min(...tests.map(r=>r[k].mist_clearance_m))}))}
})
// Test the old catch against the four view planes during the ship orbit.
// For the pullback project conservative world-space bounds into the gate.
const box=(p,rx,ry,z0,z1)=>[-rx,rx].flatMap(x=>[-ry,ry].flatMap(y=>[z0,z1].map(
  z=>new Vector3(p.x+x,p.y+y,z))))
const subjects=[box(new Vector3(),9,9,61.8,135),box(boosterTower,11,12.5,0,145),
  box(shipSite,11,11,87,141),box(shipTower,11.45,12.5,0,145)]
const oldArms=box(new Vector3(0,12,0),12,16,107,129)
function outside(c,pts){
  return Math.max(...[c.right,c.up].flatMap((v,i)=>[-1,1].map(s=>{
    const n=v.clone().multiplyScalar(s).addScaledVector(c.dir,
      -(i?1:.5625)*c.tan-s*(i?c.shift:c.lateral)).normalize()
    return Math.min(...pts.map(p=>p.clone().sub(c.eye).dot(n)))
  })))
}
function screen(c,pts){
  const points=pts.map(p=>{
    const d=p.clone().sub(c.eye),z=d.dot(c.dir)
    assert(z>0)
    return [.5+(d.dot(c.right)/z-c.lateral)/(1.125*c.tan),.5-(d.dot(c.up)/z-c.shift)/(2*c.tan)]
  })
  const edge=i=>points.map(p=>p[i])
  return [Math.min(...edge(0)),Math.max(...edge(0)),Math.min(...edge(1)),Math.max(...edge(1))]
}
let minimum=40,maximum=0,priorWeight=1,single=0,wide=0,paired=0,composed=0
let clearance=Infinity,margin=Infinity,finalGate,lastRadius=0
const counts={41:0,42:0,44:0}
const flowChecks=[
  {range:[0,frames-1]}, {range:[2220,2359]}, {range:[2461,2510]}, {range:[2511,2640]}
].map(r=>({...r,steps:0,oldPeak:0,newPeak:0}))
let lastAir,centerAir,airSteps=0,peakRate=0
for(let i=0;i<frames;i++){
  const id=i<985?41:i<1932?42:44
  for(let j=0;j<exposureSamples;j++){
    const f=sampleFrame(i,j),t=f/fps,line=cue(f)
    const [weight,target,trails,actors]=line.slice(16,20)
    assert(line.length===820&&line.every(Number.isFinite))
    assert(weight<=priorWeight&&weight>=0)
    priorWeight=weight
    assert.equal(target,id)
    assert.equal(actors,trails+1+(t>=revealAt?1:0))
    assert.equal(line[20*(trails+1)+11],id===41?1:id===42?3:2)
    assert(line.slice(20*(actors+1),800).every(x=>x===0))
    assert(line.slice(803,816).every(x=>x===0))
    assert.deepEqual(line.slice(816),[shipSite.x,shipSite.y,shipArmOpen(t),armOpen(t)])
    // Reject a discontinuity between *any* shutter positions, even if
    // centered poses and the rendered film would look continuous.
    const offset=new Vector3().fromArray(line,800)
    if(lastAir?.id===id){
      const speed=offset.distanceTo(lastAir.offset)/(line[7]-lastAir.time)
      const limit=.286*(id===41?.52:id===42?.69:.64)
      assert(speed>0&&speed<=limit+1e-6)
      peakRate=Math.max(peakRate,speed)
      airSteps++
    }
    lastAir={id,time:line[7],offset}
    if(j===Math.floor(exposureSamples/2)){
      const inv=new Quaternion().fromArray(line,20*(trails+1)+4).invert()
      const before=new Vector3(0,0,id===41?1:-1).applyQuaternion(inv).multiplyScalar(.286*line[7]*(id===41?.52:.74))
      if(centerAir?.id===id){
        const oldStep=before.distanceTo(centerAir.before),step=offset.distanceTo(centerAir.offset)
        assert(step<.13)
        for(const s of flowChecks)if(i>s.range[0]&&i<=s.range[1]){
          s.steps++
          if(oldStep>s.oldPeak){s.oldPeak=round(oldStep);s.oldFrame=i}
          if(step>s.newPeak){s.newPeak=round(step);s.newFrame=i}
        }
      }
      centerAir={id,before,offset}
    }
    if(t<=takeoff){
      assert.equal(weight,1)
      assert.deepEqual(visible(t).ships,fleet(t))
      minimum=Math.min(minimum,actors)
      maximum=Math.max(maximum,actors)
      wide++
    }
    if(t>=isolateAt&&t<revealAt){
      assert.equal(actors,1)
      assert.equal(weight,0)
      single++
    }
    if(t>=swaps[1]&&t<revealAt){
      const c=camera(t)
      for(const pts of [subjects[0],subjects[1],oldArms]){
        const gap=outside(c,pts)
        assert(gap>0,'Earlier catch in view at '+t)
        clearance=Math.min(clearance,gap)
      }
    }
    if(t>=revealAt){
      const c=camera(t)
      assert.equal(weight,0)
      assert.equal(actors,2)
      assert.equal(line[51],3)
      assert.equal(line[33]+line[35]+line[53]+line[55]+line[818]+line[819],0)
      if(i===Math.ceil(revealAt*fps))for(const p of subjects[0])
        assert(p.clone().sub(c.eye).dot(c.dir)<0)
      if(phase(t)>=43.86){
        const radius=c.eye.clone().sub(shipSite).setZ(0).length()
        if(t<rest)assert(radius>lastRadius-1e-9,'Reversal in pullback')
        else assert(c.eye.distanceTo(camera(rest).eye)<1e-8 && Math.abs(c.tan-.212)<1e-9)
        lastRadius=radius
      }
      if(t>=arrival){
        const rects=subjects.map(pts=>screen(c,pts))
        for(const [k,[x0,x1,y0,y1]] of rects.entries()){
          margin=Math.min(margin,x0,y0,1-x1,1-y1)
          assert(margin>.02,'Clipped dual tower shot at '+t)
          if(k>0)assert(x0>rects[k-1][1],'Projected subjects overlap')
        }
        finalGate=rects.map(row=>row.map(round))
        composed++
      }
      paired++
    }
    counts[id]++
  }
}
assert(minimum>20&&maximum<=39&&single>2400*exposureSamples&&paired===(frames-2810)*exposureSamples&&composed===(frames-3305)*exposureSamples-Math.floor(exposureSamples/2))
const visibility={wide_samples:wide,wide_count:[minimum,maximum],fade_seconds:[takeoff,isolateAt],
  single_actor_samples:single,actor_count_until_reveal:1,active_samples:counts,handoffs,
  prior_catch_min_view_gap_m:round(clearance),two_actor_samples:paired,restore_behind_frame:Math.ceil(revealAt*fps),
  both_in_frame_from_s:arrival,both_in_frame_samples:composed,gate_margin:round(margin),
  final_gate_booster_t2_ship_t1:finalGate,final_distance_xy_m:round(lastRadius),
  tower_separation_m:round(shipTower.distanceTo(boosterTower))}
const end=camera(frames/fps)
const final_view={close_axis:'starship-s43',offset_m:end.eye.clone().sub(shipSite).toArray().map(round),
  vertical_half_angle_tangent:round(end.tan)}
const ascent_gate={frames:nozzleGate.length,base_center_y:[Math.min(...nozzleGate),Math.max(...nozzleGate)].map(round)}
assert(airSteps===frames*exposureSamples-3&&flowChecks[0].steps===frames-3)
assert(flowChecks[1].newPeak<.1&&flowChecks[1].oldPeak>3)
const air={units:'noise coordinates',shutter_intervals:airSteps,peak_per_clock:round(peakRate),center_steps:flowChecks}
console.log(JSON.stringify({fps,frames,events,opening,ascent_gate,turns,dockings,visibility,final_view,ordered_samples:frames*exposureSamples,
  air,peak_camera_step_deg:round(maxStep),peak_step_change_deg:round(maxChange),peak_bank_deg:round(maxRoll),laps},null,2))
