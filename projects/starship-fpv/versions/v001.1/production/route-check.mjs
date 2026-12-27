// Project the moving eye back through the opening camera into the annotated still.
// Distances are to red ink, not to a chosen centerline within the brush stroke.
import {camera,project} from './camera.mjs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {Matrix4,Quaternion} from 'three'
import assert from 'node:assert/strict'
const route=fileURLToPath(new URL('../../../sources/references/fpv-route-v001.png',import.meta.url))
const rgb=execFileSync('ffmpeg',['-v','error','-i',route,'-frames:v','1','-pix_fmt','rgb24','-f','rawvideo','pipe:1'],{maxBuffer:2e6})
assert.equal(rgb.length,514*812*3)
const red=[]
for(let p=0;p<rgb.length;p+=3){
  if(rgb[p]>208&&rgb[p+1]<115&&rgb[p+2]<115)red.push([p/3%514,Math.floor(p/3/514)])
}
assert(red.length>1000)
const distances=[]
let prev,maxRotation=0,maxAxisError=0
for(let i=0;i<720;i++){
  const {eye,dir,right,up}=camera(i/30)
  const orientation=new Matrix4().makeBasis(right,up,dir.clone().negate())
  maxAxisError=Math.max(maxAxisError, Math.abs(orientation.determinant()-1))
  const rot=new Quaternion().setFromRotationMatrix(orientation)
  if(prev)maxRotation=Math.max(maxRotation,rot.angleTo(prev)*180/Math.PI)
  prev=rot
  if(i<47)continue
  const [x,y]=project(eye)
  let min=Infinity
  for(const [xx,yy] of red)min=Math.min(min,(x-xx)**2+(y-yy)**2)
  distances.push(Math.sqrt(min))
}
distances.sort((a,b)=>a-b)
assert(maxRotation<10&&maxAxisError<1e-6)
console.log(JSON.stringify({frames:720,projected_frames:distances.length,ink_pixels:red.length,
  raw_annotation_resolution:[514,812],p95_distance_to_ink_px:distances[Math.floor(.95*distances.length)],
  max_distance_to_ink_px:distances.at(-1),within_brush_radius_4px:distances.filter(d=>d<=4).length,
  max_adjacent_rotation_deg:maxRotation,max_basis_determinant_error:maxAxisError},null,2))
