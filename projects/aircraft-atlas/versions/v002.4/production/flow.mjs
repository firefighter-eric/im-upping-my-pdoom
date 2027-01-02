// Flow origins are measured in metres on the existing GLBs, in glTF axes.
// An attached emitter shares its node's matrix, so an opening door occludes
// the stream, and the stream follows the gimbal throughout the motion.
import {Vector3} from 'three'
import {s} from './rig.mjs'
export const flowStride=4+16*12
const front=[0,0,1], aft=[0,0,-1], up=[0,1,0], down=[0,-1,0]
// Signed mode: -1 intake, 1 core jet, 2 fan bypass, 3 rotor, 4 rectangular
// nozzle, 5 lift fan downwash. Height and colour are illustrative.
const jets=new Map([
 [13,[.70,1.92,-7.04,.45,5.3,4]],
 [14,[1.46,2.22,-8.52,.51,5.5,1]],
 [15,[.72,1.96,-7.07,.46,4.8,1]],
 [16,[.79,2.11,-9.42,.59,5.9,1]],
 [17,[1.43,1.61,-8.64,.57,5.3,1]],
 [19,[4.29,2.40,-13.63,.78,9.1,1]]
])
// [lateral centre, height, fan face, bypass lip, core lip, fan radius]
const pods=new Map([
 [2,[[6.08,1.91,6.3,3.96,3.42,.97]]],
 [3,[[9.91,2.70,8.88,5.36,3.96,1.44]]],
 [4,[[10.50,2.70,9.23,5.54,3.60,1.50]]],
 [5,[[11.96,2.54,9.51,5.82,3.71,1.33],[21.21,3.63,.90,-2.80,-4.95,1.33]]],
 [6,[[14.8,3.01,12.40,8.36,6.40,1.47],[25.70,3.86,4.68,.65,-1.30,1.47]]],
 [8,[[9.79,4.87,17.62,13.82,12.59,1.16],[17.43,4.49,13.03,9.25,8.0,1.16],[25.06,4.01,8.56,4.77,3.50,1.16]]]
])
export function flowFrame(shot,idx,r,u,stroke,amount){
 const frame=new Float32Array(flowStride)
 if(shot.mode==='ground'||idx>=43)return frame
 const {id}=shot
 const emit=(pos,axis,radius,length,kind,strength,speed=1.1,scale=1,node='')=>{
  if(strength<=.002)return
  const m=r.mount(node)
  const center=new Vector3(...pos).applyMatrix4(m)
  const d=new Vector3(...axis).normalize()
  const localX=new Vector3(1,0,0).transformDirection(m)
  d.transformDirection(m)
  const v=[...center,radius,...d,length,...localX,kind,strength,speed,scale,frame[0]*.137+idx*.027]
  if(v.some(x=>!Number.isFinite(x))||frame[0]>=12)throw Error('Invalid flow pose '+idx)
  frame.set(v,4+16*frame[0]++)
 }
 const both=[-1,1]
 const fade=s(0,.115,u)*(1-s(.93,1,u))
 const intact=1-s(0,.075,amount)
 // Avoid implying a running engine while the assembly is separated.
 const running=shot.action==='burst'?intact:1
 if(id===12){
  const opened=s(.53,.705,stroke)
  if(idx===25)emit([0,2.83,2.55],[0,1,.29],.525,2.98,-1,opened,.93,1.13)
  if(idx===26){
   emit([0,2.86,2.55],[0,1,.29],.525,2.54,-1,.76,.96,.81)
   emit([0,1.21,2.37],down,.56,4.25,5,opened,1.04,1.23)
   emit([0,2.016,-6.055],aft,.54,4.32,1,1,1.19,1.31,'thrust_pose')
  }
 }else if(id===11){
  for(const side of both){
   const node=side===1?'tilt-port':'tilt-starboard'
   emit([side*7.10,6.21,1.973],down,5.01,10.34,3,.85*fade,.85,1.04,node)
  }
 }else if(id===10&&idx===22){
  for(const side of both)for(const [x,z] of [[4.025,9.18],[8.772,8.89]])
    emit([x*side,5.787,z],aft,1.81,8.23,3,.62*fade,1.32,.8)
 }else if(id===1&&(idx===1||idx===3)){
   emit([0,2.406,4.35],[0,-.1917,-.98146],1.58,4.4,3,.67*fade,1.18,.8)
 }else if(pods.has(id)&&![4,5,6,11,12,14,15,18].includes(idx)){
   // Engine close-ups and whole-aircraft views have different useful lengths.
   for(const side of both)for(const [x,y,z,lip,core,R] of pods.get(id)){
    if((shot.mode==='fan'||idx===9)&&side<0)continue
    const power=running*(id===8?.56:idx===9?1:shot.mode==='fan'?.92:idx===8?.92:id===5||id===6?.61:.73)
    if(idx!==9){
     const length=idx===4?2.6:shot.mode==='fan'?4.45:6.7*R
     emit([side*x,y,z],front,R*.96,length,-1,power,1.03,idx===4?1.24:1)
    }
    if(idx!==4&&idx!==16){
     emit([side*x,y,lip],aft,R*1.055,(idx===9?5.1:8.45)*R,2,power*.91,1.15,idx===9?1.22:.91)
     if(idx===9||shot.mode==='fan'||idx===10)
      emit([side*x,y,core],aft,R*.47,(idx===9?5.5:9.68)*R,1,power,1.45,idx===9?1.07:.89)
    }
   }
 }else if(jets.has(id)&&![27,29,31,32,33].includes(idx)){
   const [x,y,z,R,L,k]=jets.get(id)
   for(const sg of both)emit([x*sg,y,z],aft,R,idx===27?2.30:L,k,(idx===27?.64:.79)*fade*running,1.29,idx===27?.9:.94)
 }else if(id===18){
   for(const sg of both)for(const x of [4.4,6.04])emit([sg*x,2.9,-17.56],aft,.65,12,1,.68*fade,1.13,.78)
 }
 return frame
}
