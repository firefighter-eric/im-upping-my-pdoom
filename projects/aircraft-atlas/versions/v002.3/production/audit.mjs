// Compare the loader output against the GLB JSON before recording any images.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {cache} from './rig.mjs'
const dir=path.resolve(import.meta.dirname,'..')
const read=f=>JSON.parse(fs.readFileSync(f))
const m=read(dir+'/manifest.json')
const result={project_id:m.project_id,version:m.version,variant:m.variants[0].id,
 layout:'Linear RGB. The 80-byte vertex retains material, vertex tint, coat, opacity, sidedness and emission.',models:[]}
for(const id of [2,12]){
 const info=read(cache+'/'+id+'.materials.json'),src=m.inputs['aircraft_'+id]
 const b=fs.readFileSync(path.resolve(dir,'../..',src.path))
 assert.equal(createHash('sha256').update(b).digest('hex'),src.sha256)
 assert.equal(info.sha256,src.sha256)
 assert.equal(b.toString('ascii',0,4),'glTF')
 const g=JSON.parse(b.subarray(20,20+b.readUInt32LE(12)))
 const list=info.materials
 assert.equal(g.materials.length,list.length)
 assert.equal(g.textures?.length??0,0)
 assert.equal(g.images?.length??0,0)
 // Repeated engines and lights share mesh IDs. Count every visible instance.
 const prims=[]
 function expand(idx){
  const node=g.nodes[idx]
  if(node.mesh!==undefined)prims.push(...g.meshes[node.mesh].primitives)
  for(const child of node.children??[])expand(child)
 }
 for(const root of g.scenes[g.scene??0].nodes)expand(root)
 const vertices=prims.reduce((sum,p)=>sum+g.accessors[p.attributes.POSITION].count,0)
 let ncolors=0
 for(const prim of prims){
  if(prim.attributes.COLOR_0!==undefined)ncolors+=g.accessors[prim.attributes.COLOR_0].count
  assert.ok(Object.keys(prim.attributes).every(k=>['POSITION','NORMAL','COLOR_0'].includes(k)))
 }
 assert.equal(vertices,list.reduce((n,row)=>n+row.vertices,0))
 assert.equal(ncolors,list.reduce((n,row)=>n+row.colored,0))
 assert.equal(fs.statSync(cache+'/'+id+'.vertices').size,vertices*80)
 assert.equal(fs.statSync(cache+'/baseline/'+id+'.vertices').size,vertices*48)
 const table=[]
 for(const source of g.materials){
  const row=list.find(x=>x.name===source.name)
  assert.ok(row?.primitives>0,source.name)
  const {pbrMetallicRoughness:p,extensions:x={}}=source
  assert.ok(Object.keys(x).every(k=>['KHR_materials_clearcoat','KHR_materials_emissive_strength'].includes(k)))
  const coat=x.KHR_materials_clearcoat??{}
  const base=p.baseColorFactor??[1,1,1,1]
  const strength=x.KHR_materials_emissive_strength?.emissiveStrength??1
  assert.ok(!source.alphaMode||['OPAQUE','BLEND'].includes(source.alphaMode))
  assert.deepEqual(row.color,base.slice(0,3))
  assert.equal(row.alpha,source.alphaMode==='BLEND'?base[3]:1)
  assert.equal(row.blend,source.alphaMode==='BLEND')
  assert.equal(row.metal,p.metallicFactor??1)
  assert.equal(row.rough,p.roughnessFactor??1)
  assert.equal(row.double,source.doubleSided??false)
  assert.equal(row.coat,coat.clearcoatFactor??0)
  assert.equal(row.coatRough,coat.clearcoatRoughnessFactor??0)
  assert.equal(row.emissiveStrength,strength)
  assert.deepEqual(row.light,(source.emissiveFactor??[0,0,0]).map(c=>c*strength))
  table.push(row)
 }
 const counts={materials:list.length,clearcoat:list.filter(r=>r.coat>0).length,
  blend:list.filter(r=>r.blend).length,emissive:list.filter(r=>r.light.some(Boolean)).length,
  doubleSided:list.filter(r=>r.double).length,vertexColors:list.filter(r=>r.colored).length,
  primitives:prims.length,vertices,colorVertices:ncolors,images:0}
 result.models.push({id,source:src.source_id,sha256:src.sha256,extensions:g.extensionsUsed,counts,table})
 console.log(id,counts)
}
const output=dir+'/data/materials.json'
if(process.argv[2]==='--record'&&m.status==='draft')fs.writeFileSync(output,JSON.stringify(result,null,2)+'\n',{flag:'wx'})
else assert.deepEqual(result,read(output))
