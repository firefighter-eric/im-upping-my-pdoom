// Check the binary data consumed on the GPU, independently of the GLB import table.
import fs from 'node:fs'
import {GLTFLoader} from 'three/examples/jsm/loaders/GLTFLoader.js'
import {MeshoptDecoder} from 'three/examples/jsm/libs/meshopt_decoder.module.js'
import path from 'node:path'
import assert from 'node:assert/strict'
import {cache} from '../production/rig.mjs'
import {hash} from '../../../../../scripts/files.mjs'
process.chdir(path.dirname(import.meta.dirname))
const json=p=>JSON.parse(fs.readFileSync(p))
const m=json('manifest.json'),story=json('data/storyboard.json'),list=json('data/materials.json').models
const run=fs.readdirSync('runs').find(f=>/^RUN_.*\.json$/.test(f))
const record=json('runs/'+run)
const report={project_id:m.project_id,version:m.version,variant:m.variants[0].id,run_id:record.id,
  checked_at:new Date().toISOString(),script_sha256:await hash('runs/verify-inputs.mjs'),models:[],shots:[]}
const cast=(b,T)=>new T(b.buffer,b.byteOffset,b.length/T.BYTES_PER_ELEMENT)
async function checkModel({id,source,sha256,counts,table}){
 const filename=id+'.vertices',v=cast(fs.readFileSync(cache+'/'+filename),Float32Array)
 assert.equal(await hash(cache+'/'+filename),record.prepared[filename])
 const mesh=json(cache+'/'+id+'.json')
 const rows=new Map(table.map(mat=>[mat.name,mat]))
 const refs=mesh.parts.map(part=>rows.get(part.mat))
 assert.ok(refs.every(Boolean))
 assert.equal(mesh.sha256,sha256)
 assert.equal(v.length,counts.vertices*20)
 const expected=refs.map(r=>new Float32Array([r.rough,...r.color,r.metal,r.coat,r.coatRough,r.alpha,Number(r.double),...r.light,Number(r.blend)]))
 // Some Blender FLOAT_COLOR values are negative. The renderer must retain the
 // exact source signal and clamp the final interpolated pigment in the shader.
 const colors=new Map(),extended=new Map()
 if(counts.colorVertices){
  const src=fs.readFileSync('../../'+m.inputs['aircraft_'+id].path)
  const gltf=await new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).parseAsync(src.buffer.slice(src.byteOffset,src.byteOffset+src.length),'')
  let start=0
  gltf.scene.traverse(o=>{
   if(!o.isMesh)return
   const {position,color}=o.geometry.attributes
   if(color)colors.set(start,{first:start,end:start+position.count,color})
   start+=position.count
  })
  assert.equal(start,counts.vertices)
 }
 let colorBlock,checkedColors=0
 const used=new Map()
 let n=0
 for(let k=0;k<v.length;k+=20){
  if(colorBlock?.end===n)colorBlock=undefined
  if(!colorBlock&&colors.has(n))colorBlock=colors.get(n)
  if(colorBlock)checkedColors++
  const part=v[k+3],row=refs[part],p=expected[part]
  if(!p)throw Error('invalid part '+id+'/'+part)
  for(let j=0;j<13;j++){
   const actual=v[k+7+j]
   if(j>=1&&j<=3&&colorBlock){
    const idx=n-colorBlock.first,attr=colorBlock.color
    const channel=j===1?attr.getX(idx):j===2?attr.getY(idx):attr.getZ(idx)
    if(!Number.isFinite(actual)||actual!==Math.fround(row.color[j-1]*channel))throw Error('Bad vertex colour '+id+'/'+part)
    if(actual<0||actual>1){
     const e=extended.get(row.name)??{part:mesh.parts[part].part,material:row.name,values:0,least:Infinity,greatest:-Infinity}
     e.values++;e.least=Math.min(actual,e.least);e.greatest=Math.max(actual,e.greatest);extended.set(row.name,e)
    }
   }else if(actual!==p[j])throw Error('channel '+j+' mismatch on '+id+'/'+part)
  }
  used.set(row,(used.get(row)??0)+1)
  n++
 }
 assert.equal(checkedColors,counts.colorVertices)
 assert.equal(used.size,counts.materials)
 for(const [row,n] of used)assert.equal(row.vertices,n)
 report.models.push({id,source,vertices:n,checkedColors,outOfUnitRange:[...extended.values()],material_records:used.size,primitives:counts.primitives,channels:'passed'})
}
for(const model of list)await checkModel(model)
const shots=json(cache+'/film.json')
const boneCount=name=>{
 const fd=fs.openSync(cache+'/'+name+'.pack','r'),h=Buffer.alloc(16)
 try{fs.readSync(fd,h,0,16,0);return h.readUInt32LE(4)}finally{fs.closeSync(fd)}
}
for(const [index,s] of shots.entries()){
 const {from,to,motion,meshes}=s
 const bones=meshes.reduce((n,mesh)=>n+boneCount(mesh),0)
 const stride=16+16*bones
 const pos=cast(fs.readFileSync(cache+'/'+motion),Float32Array)
 const air=cast(fs.readFileSync(cache+'/'+motion+'.air'),Float32Array)
 assert.equal(await hash(cache+'/'+motion),record.prepared[motion])
 assert.equal(await hash(cache+'/'+motion+'.air'),record.prepared[motion+'.air'])
 assert.equal(pos.length,stride*(to-from))
 assert.equal(air.length,196*(to-from))
 let peak=0,flowFrames=0
 for(let f=from;f<to;f++){
  const p=(f-from)*stride,a=(f-from)*196
  assert.equal(pos[p+12],Math.fround(f/m.settings.fps))
  assert.ok(pos[p+3]>0)
  if(f>from)assert.ok(pos[p+12]>pos[p+12-stride])
  const count=air[a]
  assert.ok(Number.isInteger(count)&&count>=0&&count<=12)
  if(count>0)flowFrames++
  if(s.mode==='ground'||index>=43)assert.equal(count,0)
  peak=Math.max(peak,count)
  for(let i=0;i<count;i++){
   const start=a+4+16*i
   const size=Math.hypot(air[start+4],air[start+5],air[start+6])
   assert.ok(Math.abs(size-1)<1e-5&&air[start+3]>0&&air[start+7]>0)
  }
 }
 report.shots.push({index,aircraft:s.id,bones,from,to,flow_frames:flowFrames,peak_streams:peak})
}
report.frames=report.shots.reduce((n,s)=>n+s.to-s.from,0)
report.vertices=report.models.reduce((n,s)=>n+s.vertices,0)
report.materials=report.models.reduce((n,s)=>n+s.material_records,0)
assert.deepEqual([report.shots.length,report.frames,report.materials,report.models.length],[45,5837,1169,20])
assert.ok([8,25,26].every(i=>report.shots[i].flow_frames>0))
assert.deepEqual(story.shots.map(s=>[s.from,s.to]),shots.map(s=>[s.from,s.to]))
fs.writeFileSync('runs/inputs-verified.json',JSON.stringify(report,null,2)+'\n',{flag:'wx'})
console.log('Verified',report.vertices,'vertices',report.materials,'materials',report.frames,'frames')
