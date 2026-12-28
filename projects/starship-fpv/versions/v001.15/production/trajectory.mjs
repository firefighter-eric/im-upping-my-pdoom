// Flight 16. One clock drives the original three trains of exposures, the
// moving local reference frames and a single world-space perspective camera.
import {Vector3,Quaternion,Matrix4} from 'three'
import layout from './flight16/flight16-layout.json' with {type:'json'}
import record from './flight16/tracks.json' with {type:'json'}
import {pose,sample,origin as gateOrigin,cycle} from './flight16/motion.ts'
import {shipSite,shipTower} from './site.mjs'

const fps=60
export const takeoff=3
const rad=Math.PI/180, tau=2*Math.PI
const Z=new Vector3(0,0,1), R=new Vector3(Math.cos(41*rad),-Math.sin(41*rad),0)
const F=Z.clone().cross(R), origin=F.clone().multiplyScalar(-800).addScaledVector(Z,1.42)
const sat=u=>Math.max(0,Math.min(1,u))
const smooth=u=>{u=sat(u);return u*u*u*(10+u*(6*u-15))}
const ease=(a,b,x)=>smooth((x-a)/(b-a))
const mix=(a,b,w)=>a+(b-a)*w
const edgeSpeed=32

// The original multiple exposure belongs to the wide shot. The camera
// still needs hidden flight paths to solve the two continuous transfers.
export const isolateAt=3.88, swaps=[829.5/fps,1709.5/fps]
export const orbits=[
  {type:1,id:41,start:360/fps, end:750/fps,  bearing:30,   scale:1,sense:1, close:.397,outer:.92, tilt:19,climb:.44,bias:-.025},
  {type:3,id:42,start:950/fps, end:1340/fps, bearing:489,  scale:1,sense:-1,close:.38,outer:1.14, tilt:19,climb:.41,bias:.02},
  {type:2,id:44,start:2130/fps,end:2520/fps, bearing:1039, scale:1,sense:-1,close:.45,outer:1.37,tilt:17,climb:.39,bias:.025}
]
const hero=(type,id)=>orbits.find(o=>o.type===type&&o.id===id)
const subject=(ships,o)=>ships.find(s=>s.type===o.type&&s.id===o.id)
const tracks=[null,record.stack,record.ship,record.booster]
const lengths=[0,124.4,52.1,72.3]
const shipHeight=lengths[2]
const seat=layout.railHeight.booster
export const catches=[
  {id:42,t:orbits[1].end+.7,base:seat-layout.contacts['super-heavy-b23']},
  {id:44,t:orbits[2].end+.9,base:seat-layout.contacts['starship-s43']}
]
// Closed mesh positions include both pads. Both vehicles use the same
// rail height; the different pin heights determine the two nozzle planes.
export const armOpen=t=>1-ease(21.5,22.85,t)
export const shipArmOpen=t=>1-ease(41.58,42.77,t)
// Restore the already parked booster while it is completely behind the lens.
export const revealAt=2579.5/fps
const soft=(s,d)=>d*Math.log1p(Math.exp(s/d))

// Advance along the original Hermite paths by distance. Invert the vertical
// measurement in each track so the world-space vertical velocity is smooth
// even where the recorded spacing and the apparent focal length change.
const lookup=tracks.map((track,k)=>{
  if(!k)return
  const sign=k===1?-1:1,last=track.at(-1)[0]
  const table=Array.from({length:4097},(_,i)=>sample(track,last*i/4096)[1]*sign)
  return y=>{
    const v=y*sign
    if(v<=table[0])return 0
    if(v>=table.at(-1))return last
    let l=0,h=4096
    while(h-l>1){
      const m=(l+h)>>1
      if(v<table[m])h=m
      else l=m
    }
    return (l+(v-table[l])/(table[h]-table[l]))*last/4096
  }
})
function flight(o,s) {
  const k=o.type, p=soft(s+3.35,1.4)
  const raw=100+22*p+5.9*p*p*(k===2?1.13:1)
  const touchdown=k===3?catches[0]:catches[1]
  const remaining=Math.max(0,s+touchdown.t-o.end)
  const finalHeight=touchdown.base+lengths[k]*.5
  const z=k===1?mix(layout.placements['super-heavy-b23'][2]+lengths[1]/2,raw,ease(-4.95,0,s)):
    mix(finalHeight+14.5*remaining**2,raw-(k===2?soft(raw-1520,110):0),ease(2,5.65,s))
  const y=k===1?690-(z-250)/1.34:k===3?767-(z-250)/2.27:779-(z-250)/3.39
  const track=tracks[k],lo=track[0][2],hi=track.at(-1)[2]
  const safe=k===1?hi+soft(y-hi,33)-soft(y-lo,10):lo+soft(y-lo,25)-soft(y-hi,12)
  const u=lookup[k](safe),[x,,,tilt,jet,beam]=sample(tracks[k],u)
  // The two returns have their own approach lanes. Lateral offsets fall
  // away as the vehicles line up on the launch site.
  const high=ease(130,1070,z), low=ease(108,260,z)
  const across=k===1?(x-265)*1.16:k===3?(x-265)*1.24+21:(x-265)*1.13-21*low
  const forward=k===1?-28+38*high:k===3?16+65*high:17+30*high
  const yaw=k===1?5-4*Math.sin(.5*u)+.86/rad:
    k===3?5+146*sat((6.5-u)/4)+15*Math.sin(2.17*u):
      -12-15*sat((u-7)/5)+8*Math.sin(.81*u)+2.28/rad
  return {u,tilt,jet,beam,across,forward,yaw,z}
}
function live(o,t){
  const {type,id,scale:size}=o, h=lengths[type]
  const s=o.sense===1?t-o.start:o.end-t
  const now=flight(o,s)
  // Symmetric, time-centred averaging of measured attitude damps short
  // tracking wobbles on the return. Follow the 3-D centre without lag.
  let angle=0,yaw=0,x=0
  for(let j=-6;j<=6;j++){
    const a=j===0?now:flight(o,s+j*.176)
    const w=(1+Math.cos(j*Math.PI/7))/14
    angle+=w*(type===2?flight(o,s+j*.176-.26*ease(4.8,6.4,s)).tilt:a.tilt)
    yaw+=w*a.yaw
    x+=w*a.across
  }
  // Finish the high-altitude flip before the last orbit. Both stages
  // are fully vertical and centred before entering the open arms.
  const align=type===1?ease(191,394,now.z):ease(181,505,now.z)
  const tilt=rad*angle*align*(type===2?.74+.26*ease(6.5,8.3,s):1)
  const center=R.clone().multiplyScalar(x*align).addScaledVector(F,now.forward*align).addScaledVector(Z,now.z)
  // Move the high approach together with its camera to the other tower.
  // Both ends of this cross-range leg have zero velocity and acceleration.
  if(type===2)center.addScaledVector(shipSite,ease(30.2,35.5,t))
  const {u,jet,beam}=now
  const length=type===1?Math.max(62,jet*1.11):jet*(type===3?1.37:1.56)
  const width=type===1?6.1:Math.max(2.7,beam*1.6)
  const throttle=type===1?ease(-5.4,-4.62,s):t>=catches[type===3?0:1].t?0:
    ease(type===3?-.7:-.9,type===3?-.45:-.6,s)
  const plume=type===1?Math.min(length,Math.max(8,now.z-h/2)):mix(Math.max(12,length),length,align)
  // S43 has opposed, symmetric catch pins. Keep the shield down for the
  // horizontal approach, then settle on the other valid pin orientation
  // after the flip. Its steel flank now faces the receding camera.
  const roll=type===2?mix(yaw,221,ease(34.6,40.8,t)):mix(41,yaw,align)
  return model(center,tilt,roll*rad,h,size,type,id,u,plume*throttle,width,throttle)
}
function model(center,tilt,yaw,h,size,type,id,u,length,width,alpha){
  const axis=R.clone().multiplyScalar(Math.sin(tilt)).addScaledVector(Z,Math.cos(tilt))
  const transverse=R.clone().multiplyScalar(Math.cos(tilt)).addScaledVector(Z,-Math.sin(tilt))
  const xAxis=transverse.clone().multiplyScalar(Math.cos(yaw)).addScaledVector(F,Math.sin(yaw))
  const rot=new Quaternion().setFromRotationMatrix(new Matrix4().makeBasis(xAxis,axis.clone().cross(xAxis),axis))
  const base=center.clone().addScaledVector(axis,-h*size*.5)
  const tip=center.clone().addScaledVector(axis,h*size*.5)
  return {base,center,axis,rot,tip,h,size,type,id,u,length,width,alpha}
}
export function fleet(t){
  const phaseNow=.154+.085*t+.32*(1-Math.exp(-.65*t))
  const ships=t>=isolateAt?[]:pose(gateOrigin+cycle*(phaseNow%1)).slice(1).flatMap(([x,y,scale,tilt,h,el,az,alpha,type,u,jet,beam])=>{
    const epoch=Math.round(u-phaseNow),id=epoch<0?19-epoch:epoch
    if(alpha<=.015 || (type===1&&epoch===0))return []
    const depth=1.44+.071*Math.max(0,type===1?epoch:11-epoch)+(type===2?.18:0)
    const natural=scale*Math.cos(el)*depth/.801
    const size=natural*(type===1?1.04:type===2?1.24:1.19)
    const center=origin.clone().addScaledVector(F,800*depth)
      .addScaledVector(R,(43+x*431/540-255)*depth/.64-h*natural*.5*Math.sin(tilt))
      .addScaledVector(Z,(738-y*767/960)*depth/.64-h*natural*.5*Math.cos(tilt))
    const yaw=az+41*rad+(type===2?2.28:type===1?.86:0)
    return model(center,tilt,yaw,h,size,type,id,u,jet*depth/.801*(type===1?.78:1),beam*depth/.801,alpha)
  })
  for(const o of orbits){
    const s=o.sense===1?t-o.start:o.end-t
    if(s>18.4)continue
    const caught=catches.find(a=>a.id===o.id)
    ships.push(live(o,caught?Math.min(t,caught.t):t))
  }
  return ships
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
const lowerPass=t=>ease(7.28,9.65,t)*ease(11.88,9.69,t)
function rig(ships,o,t){
  const body=subject(ships,o), u=sat((t-o.start)/(o.end-o.start)), H=o.scale*body.h
  const z=o.sense*(2*smooth(u)-1)
  // r and z are independent. A cos/sin pair perpendicular to the tilted
  // vehicle is preserved when solving for a prescribed world altitude.
  const cz=body.axis.z, anchor=body.center.clone().addScaledVector(body.axis,(o.climb*z+o.bias)*H/cz)
  // Climb alongside the engine skirt, then accelerate past the tank seams.
  // Ease the vertical offset in metres. The horizon remains on the same arc.
  if(o.type===1)anchor.z-=29.5*lowerPass(t)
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
// One continuous climb away from the first catch. Look back at the tower
// as it drops beneath us. Lift the nose through the upper layer, reveal the
// ship in horizontal flight, overtake, and arc down as it stands up.
function climb(t,ships){
  const b=orbits[1],ship=orbits[2],stop=(b.end+2.25)
  const coast=sat((t-b.end)/2.25), w=smooth(coast)
  const heading=b.bearing+360+72*(coast-coast**4*(2.5-3*coast+coast*coast))
  const x=sat((t-stop)/(ship.start-stop))
  // An integral of a smooth speed profile with zero entry speed,
  // ending on the same 32 deg/s tangent as the ship orbit.
  const delta=ship.bearing-(b.bearing+360+36)
  const angle=heading+delta*x**3*(10-15*x+6*x*x)+edgeSpeed*(ship.start-stop)*x**3*(-4+7*x-3*x*x)
  const low=ships.find(a=>a.id===42)
  const p=low?rig(ships,b,t):{anchor:new Vector3(0,0,68),radius:b.outer*lengths[3],tiltScale:1,pitch:19,bank:3}
  p.radius=mix(72.3*b.outer,50,w)
  p.anchor.lerp(new Vector3(0,0,68),w)
  p.tiltScale=mix(p.tiltScale,1,w)
  const high=subject(ships,ship)
  const r=mix(mix(354,228,ease(29.45,32.9,t)),ship.scale*ship.outer*shipHeight,ease(32.15,ship.start,t))
  const launch=ease(24.15,30.2,t), arrival=ease(32.52,ship.start,t)
  const upper=high?.center.clone()??new Vector3()
  const zd=high?high.center.z+(ship.bias+ship.climb)*shipHeight:0
  if(high&&t>34.17){
    const k=ease(34.17,35.5,t)
    upper.addScaledVector(high.axis,k*(ship.bias+ship.climb)*shipHeight/high.axis.z)
    p.tiltScale=mix(p.tiltScale,1/high.axis.z,k)
  }
  const z=mix(p.anchor.z,1350,ease(24.05,33.52,t))
  p.anchor.lerp(upper,launch)
  p.anchor.z=mix(z,zd,arrival)
  p.radius=mix(p.radius,r,launch)
  p.pitch=19+7*w-45*ease(24.45,27.22,t)+62*ease(27.26,30.37,t)-60*ease(30.4,34.68,t)
  p.pitch-=10*ease(32,34.05,t)*ease(35.5,34.05,t)
  p.bank=3-7*ease(24.9,27.49,t)+9*ease(27.5,30.85,t)-2*ease(32.4,35.3,t)
  const aperture=.86+.105*ease(22.4,25.6,t)*ease(31.2,28.5,t)
  const c=fly(p,angle,aperture-.28*ease(28.9,31.68,t)*ease(35.34,32.32,t))
  c.lateral=(.123+.116*w)*ease(27.25,24.05,t)
  return c
}
function drawBack(t,ships){
  const o=orbits.at(-1),a=rig(ships,o,t)
  // Continue the last lap on its tangent. Integrate the angular velocity,
  // then pull away in a long arc. The lens frames the actual two sites,
  // with the near stage gradually giving the far booster room on the left.
  const dt=t-o.end,w=ease(42,43.86,t)
  const offset=new Vector3(510,-145,42)
  const endRadius=Math.hypot(offset.x,offset.y)
  const start=o.bearing+360, yaw=(start+49)%360
  const sweep=Math.atan2(-offset.y,-offset.x)/rad-yaw
  const stop=6.75,coast=2*sweep/edgeSpeed-stop,ramp=stop-coast
  const x=sat((Math.min(dt,stop)-coast)/ramp)
  const angle=start+edgeSpeed*(Math.min(dt,stop)-ramp*x**4*(2.5-3*x+x*x))
  const pull=ease(43.68,50,t), framing=ease(43.48,48.65,t)
  const r=mix(a.radius,60,w)
  a.radius=mix(r,endRadius,pull)
  // Let the horizontal sweep settle first. The continuing descent supplies
  // vertical parallax between the two sites until the last kick. Integrate a
  // smooth rate profile so the endpoint has no velocity or acceleration.
  const elapsed=Math.min(6.32,Math.max(0,t-43.68))
  const integral=u=>u**4*(2.5-3*u+u*u)
  const entry=4.09,brake=.36
  const down=(entry*integral(sat(elapsed/entry))+Math.max(0,elapsed-entry)-
    brake*integral(sat((elapsed-6.32+brake)/brake)))/(6.32-.5*(entry+brake))
  a.anchor.lerp(shipSite.clone().setZ(70),w).lerp(shipSite.clone().setZ(offset.z),down)
  a.tiltScale=mix(a.tiltScale,1,w)
  a.bank*=1-w
  const aim=mix(a.anchor.z+r*Math.tan(mix(a.pitch,30,w)*rad),77+21.4*(pull-down),framing)
  a.pitch=Math.atan2(aim-a.anchor.z,a.radius)/rad
  const span=mix(.86*r,endRadius*.212,ease(43.4,49.8,t))
  const c=fly(a,angle,span/a.radius)
  // The camera's azimuth and the lens pan are independent. Blend the
  // screen-space aim as the booster comes through the left edge.
  const azimuth=q=>Math.atan2(q.y-c.eye.y,q.x-c.eye.x)/rad
  const bisector=.5*(azimuth(new Vector3())+azimuth(shipTower))
  const pan=(bisector-azimuth(shipSite))*ease(46.25,48.55,t)
  const trim=-.148*(1-ease(42.5,44.8,t))+.0058*ease(45.38,48.08,t)
  return lens(c.eye,angle+pan,c.pitch,c.bank,c.tan,0,trim)
}
export function camera(t,ships=fleet(t)){
  const first=orbits[0]
  // Lock only the coastal tripod. The exposure train, launch and atmospheric
  // clock keep advancing through the five seconds before the music enters.
  const shift=354.5/512,lateral=3.5/512
  if(t<=takeoff)return lens(origin.clone(),0,0,0,.75,shift,lateral)
  if(t<first.start) {
    const a=rig(ships,first,t), w=ease(takeoff,first.start,t)
    // Ease both radius and lens with zero endpoint velocity and acceleration.
    // The integral ramps yaw up to the orbit's angular speed by the handoff.
    const ramp=2*first.bearing/edgeSpeed
    const u=sat(1+(t-first.start)/ramp)
    const angle=edgeSpeed*ramp*u**4*(2.5-3*u+u*u)
    a.radius=mix(-origin.dot(F),a.radius,w)
    const b=fly(a,angle)
    // Clear the foreground before accelerating across the water. Keep
    // the stack close to the centreline while bending into the first lap.
    const arc=Math.sin(Math.PI*w)**2
    const eye=b.eye.addScaledVector(R,-10*arc)
    eye.z=mix(origin.z+1.8*ease(takeoff,takeoff+.62,t),eye.z,w)
    return lens(eye,b.angle,b.pitch*w+3.5*arc,b.bank*w,
      mix(.75,.86,w),(1-w)*shift,(1-w)*lateral)
  }
  for(const o of orbits){
    if(t>=o.start&&t<=o.end){
      const c=fly(rig(ships,o,t),turnAngle(o,t))
      if(o.type===1){
        c.tan+=.042*lowerPass(t)
        c.shift=-.032*lowerPass(t)
      }
      if(o.type===3)c.lateral=.123*ease(20.3,o.end,t)
      if(o.type===2){
        c.lateral=-.148*ease(40,o.end,t)
        // Trim the bottom of the view across the back of the lap, before
        // the other tower can graze the bottom corners of the image.
        const rise=ease(37.28,38.56,t)*ease(40.26,39.05,t)
        c.shift=.21*rise
        c.tan-=.104*rise
      }
      return c
    }
  }
  const next=orbits[1]
  if(t<next.start){
    const dt=next.start-first.end,u=(t-first.end)/dt
    const advance=next.bearing-first.bearing-360
    const angle=first.bearing+360+u*advance+(edgeSpeed*dt-advance)*Math.sin(tau*u)/tau
    const a=rig(ships,first,t),b=rig(ships,next,t)
    const bridge=(4*u*(1-u))**3,w=smooth(u),rise=-71*bridge
    const arc=fly({anchor:a.anchor.lerp(b.anchor,w).addScaledVector(Z,rise),
      radius:mix(a.radius,b.radius,w)+119*bridge*(1+.95*(2*u-1)**2),
      pitch:mix(a.pitch,b.pitch,w)-rise*.233,tiltScale:mix(a.tiltScale,b.tiltScale,w),bank:3},
      angle,.86-.257*bridge)
    // Pass between the two flight lanes. The stack clears frame left before
    // the descending vehicle crosses in from the right. The lens, position
    // and heading corrections have zero velocity and acceleration at each end.
    const x=2*u-1
    const eye=arc.eye.addScaledVector(R,bridge*(-155.5+33*x))
      .addScaledVector(F,bridge*(13-92*x)).addScaledVector(Z,bridge)
    return lens(eye,arc.angle+bridge*(-21.7+11*x),arc.pitch,arc.bank,arc.tan)
  }
  if(t<orbits[2].start)return climb(t,ships)
  return drawBack(t,ships)
}
// Only the returned actors can enter the Metal TLAS, cast shadows, appear
// in secondary paths or emit exhaust. Only the launch exposures precede
// the live subject. The final parked booster follows it in the cue.
export function visible(t,paths=fleet(t)){
  const o=orbits[t<swaps[0]?0:t<swaps[1]?1:2]
  const active=subject(paths,o)
  if(!active)throw Error('Missing subject at '+t)
  const trails=t>=isolateAt?[]:paths.filter(s=>!hero(s.type,s.id))
  const ships=[...trails,active]
  if(t>=revealAt)ships.push(subject(paths,orbits[1]))
  return {ships,weight:1-ease(takeoff,isolateAt,t),id:o.id,focus:trails.length}
}
export function cue(frame){
  const t=frame/fps,paths=fleet(t),c=camera(t,paths)
  const {ships,weight,id,focus}=visible(t,paths)
  const actors=ships.map(s=>{
    const range=Math.max(0,c.eye.distanceTo(s.center)-s.size*s.h*.5)
    // Preserve the authored distance field for each active actor.
    const near=hero(s.type,s.id)&&range<440?0:range
    return [...s.base.toArray(),s.size,...s.rot.toArray(),...s.axis.toArray(),s.type,
      s.u,s.length,s.width,s.alpha,...s.center.toArray(),near]
  })
  if(actors.length>39)throw Error('Actor capacity')
  const packed=[...c.eye.toArray(),c.tan,...c.right.toArray(),frame*.5,...c.up.toArray(),c.shift,
    ...c.dir.toArray(),c.lateral,weight,id,focus,actors.length,...actors.flat()]
  return packed.concat(Array(816-packed.length).fill(0),shipSite.x,shipSite.y,shipArmOpen(t),armOpen(t))
}
