import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {GLTFLoader} from 'three/examples/jsm/loaders/GLTFLoader.js'
import {MeshoptDecoder} from 'three/examples/jsm/libs/meshopt_decoder.module.js'
import {Vector3,Box3,Matrix3,DoubleSide} from 'three'
const v=path.resolve(import.meta.dirname,'..'),project=path.resolve(v,'../..'),root=path.resolve(project,'../..')
const cache=path.join(root,'.cache/aircraft-atlas/materials-23')
const loader=new GLTFLoader().setMeshoptDecoder(MeshoptDecoder)
const m=JSON.parse(fs.readFileSync(v+'/manifest.json'))
fs.mkdirSync(cache,{recursive:true})
const sha=b=>createHash('sha256').update(b).digest('hex')
// Five 16-byte vectors. Keep this in sync with Vertex and the BLAS stride.
const stride=20
const vec=new Vector3(),n=new Vector3()
for(let id of (process.argv.length>2?process.argv.slice(2).map(Number):Array.from({length:20},(_,i)=>i+1))){
 const src=m.inputs['aircraft_'+id],b=fs.readFileSync(project+'/'+src.path)
 if(sha(b)!==src.sha256)throw Error('changed '+id)
 const gltf=await loader.parseAsync(b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength),'')
 const {scene}=gltf
 const inventory=new Map()
 scene.updateMatrixWorld(true)
 let nv=0,ni=0
 scene.traverse(o=>{if(o.isMesh){nv+=o.geometry.attributes.position.count;ni+=o.geometry.index.count}})
 const reference=[2,12].includes(id)?new Float32Array(nv*12):null
 const vert=new Float32Array(nv*stride),idx=new Uint32Array(ni)
 let vi=0,ii=0
 const nodes=[],parts=[],full=new Box3()
 function bake(o,parent){
  let j=parent
  if(o.userData.part||o.userData.motion||parent<0){
   j=nodes.length
   nodes.push({parent,...o.userData,name:o.name,local:o.matrix.elements,world:o.matrixWorld.elements})
  }
  if(o.isMesh){
   const g=o.geometry,mat=o.material,mw=o.matrixWorld,nm=new Matrix3().getNormalMatrix(mw)
   const flip=mw.determinant()<0
   let {position:A,normal:N,color:K}=g.attributes
   if(!N)throw Error('missing normal')
   const {r,g:green,b}=mat.color
   const rough=mat.roughness,metal=mat.metalness
   const coat=mat.clearcoat??0,coatRough=mat.clearcoatRoughness??0
   const blend=mat.transparent,alpha=blend?mat.opacity:1,double=mat.side===DoubleSide
   const light=mat.emissive.clone().multiplyScalar(mat.emissiveIntensity).toArray()
   // Do not silently drop texture, cutoff, volume or unsupported lobes in a future model.
   if(mat.alphaTest>0||mat.map||mat.emissiveMap||mat.roughnessMap||mat.metalnessMap||
      mat.clearcoatMap||mat.clearcoatRoughnessMap||mat.normalMap||mat.alphaMap||mat.transmission>0)
     throw Error('Unhandled material on '+mat.name)
   const fields=[coat,coatRough,alpha,Number(double),...light,Number(blend)]
   if(![rough,metal,...fields].every(Number.isFinite))throw Error(mat.name)
   const entry=inventory.get(mat.name)??{name:mat.name,color:mat.color.toArray(),rough,metal,alpha,blend,double,coat,coatRough,light,
     emissiveFactor:mat.emissive.toArray(),emissiveStrength:mat.emissiveIntensity,vertices:0,primitives:0,colored:0}
   entry.vertices+=A.count;entry.primitives++;if(K)entry.colored+=A.count
   inventory.set(mat.name,entry)
   // Reproduce the v002.2 input layout only for matched comparison cameras.
   const legacyLens=/glass|visor|pane\b|canopy.*tint|glaz|perspex|window.*smok|plexi/i.test(mat.name)&&!/gasket|post|panel|trim|frame|seam|visor rail/i.test(mat.name)
   const box=new Box3();let off=ii
   for(let k=0;k<A.count;k++){
    vec.fromBufferAttribute(A,k).applyMatrix4(mw);n.fromBufferAttribute(N,k).applyMatrix3(nm).normalize();box.expandByPoint(vec)
    let j=stride*(vi+k);vec.toArray(vert,j);vert[j+3]=parts.length;n.toArray(vert,j+4)
    vert[j+7]=rough;vert[j+8]=r*(K?K.getX(k):1);vert[j+9]=green*(K?K.getY(k):1);vert[j+10]=b*(K?K.getZ(k):1);vert[j+11]=metal
    if(reference){
     const offset=12*(vi+k)
     for(let n=0;n<12;n++)reference[offset+n]=vert[j+n]
     reference[offset+7]=legacyLens?.105:Math.min(.88,Math.max(.09,mat.roughness))
     reference[offset+11]=legacyLens?.51:mat.metalness
     if(legacyLens&&mat.opacity<.95)reference.set([.018,.048,.08],offset+8)
    }
    vert.set(fields,j+12)
    if(blend&&K?.itemSize===4)vert[j+14]*=K.getW(k)
   }
   const arr=g.index.array
   for(let q=0;q<arr.length;q+=3){idx[ii++]=arr[q]+vi;idx[ii++]=arr[q+(flip?2:1)]+vi;idx[ii++]=arr[q+(flip?1:2)]+vi}
   vi+=A.count;full.union(box)
   const part=nodes[j].part
   const item={node:j,part,mat:mat.name,center:box.getCenter(new Vector3()).toArray(),size:box.getSize(new Vector3()).toArray(),off,count:ii-off}
   // Some lettering and seam meshes span both wings. Preserve their
   // original vertices and classify the two disjoint islands separately.
   if((id===16&&/wing_seams|wing_lights|inlet_liner/.test(part))||(id===1&&/wing-details|wing-insignia/.test(part))){
    const left=[],right=[]
    for(let q=off;q<ii;q+=3){
     const c=(vert[idx[q]*stride]+vert[idx[q+1]*stride]+vert[idx[q+2]*stride])/3
     const group=c<0?left:right
     group.push(idx[q],idx[q+1],idx[q+2])
    }
    const seen=new Set()
    for(const [sign,indices] of [[-1,left],[1,right]]){
     if(!indices.length)continue
     idx.set(indices,off)
     for(const k of indices){
      if(seen.has(k)&&vert[k*stride+3]!==parts.length)throw Error('A connected mark crosses the symmetry plane')
      seen.add(k);vert[k*stride+3]=parts.length
     }
     parts.push({...item,center:[sign,...item.center.slice(1)],off,count:indices.length})
     off+=indices.length
    }
   }else parts.push(item)
  }
  for(const c of o.children)bake(c,j)
 }
 bake(scene,-1,null)
 if(reference){
  fs.mkdirSync(cache+'/baseline',{recursive:true})
  fs.writeFileSync(cache+'/baseline/'+id+'.vertices',Buffer.from(reference.buffer))
 }
 const data=cache+'/'+id
 fs.writeFileSync(data+'.materials.json',JSON.stringify({id,source:src.source_id,sha256:src.sha256,stride:stride*4,materials:[...inventory.values()]},null,2)+'\n')
 fs.writeFileSync(data+'.vertices',Buffer.from(vert.buffer));fs.writeFileSync(data+'.indices',Buffer.from(idx.buffer))
 fs.writeFileSync(data+'.json',JSON.stringify({id,sha256:src.sha256,vertices:nv,indices:ni,center:full.getCenter(new Vector3()).toArray(),size:full.getSize(new Vector3()).toArray(),parts,nodes}))
 console.log(id,nv,ni/3,parts.length)
}
