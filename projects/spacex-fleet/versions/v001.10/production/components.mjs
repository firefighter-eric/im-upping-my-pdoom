// Slices and crease edges are derived from the registered GLBs in their bind poses.
// Weld split normals inside one primitive, never across neighboring assemblies.
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
const sha=b=>createHash('sha256').update(b).digest('hex')
const extracts={
 one:{merlin:/\/merlin-1c\//,pump:/merlin-pump-and-exhaust/,kestrel:/\/kestrel\//},
 nine:{md:/\/merlin-1d-01\//,octa:/\/merlin-1d\/|\/octaweb/,fin:/\/grid-fin-1\//,leg:/\/landing-leg-1\/|\/leg-brace-1\//,mvac:/\/merlin-vacuum\//},
 square:{box:/\/merlin-1c\//},
 heavy:{twentyseven:/\/merlin-1d\/|\/octaweb/},
 crew:{dock:/\/docking-system\//,cap:/\/dragon-capsule\//},
 cargo:{cbm:/cbm-ring|berthing-hatch-foil|grapple-fixture/},
 link:{panel:/\/solar-pair\//,bus:/^(?!.*solar-pair)/,laser:/forward-laser-1/},
 ship:{ceramic:/s43-row-/,sbay:/raptor-ship|rvac-ship|s43-engine/,hatch:/s43-payload-port/,shoe:/s43-pin-starboard/},
 boost:{rbank:/raptor-booster|block-three-engine-sockets|thrust-shield/,truss:/\/integral-interstage\//,bfin:/grid-fin-hinge-1\//},
 gallery:{r1:/eg-exhibit-1\//,r2:/eg-exhibit-2\//,r3:/eg-exhibit-3\//},
 arms:{rail:/cs-starboard\/.*cs-landing-rail/},
 qd:{plugs:/\/sqd-disconnect\//},pez:{drive:/\/pez-drive-a\//},
 mount:{latch:/m2-station-01\//},mag:{sat:/sl31-bus-01\//},
}
function splitMesh(v,idx,seed,base,lines,offset){
 const n=v.length/12,parent=new Uint32Array(n),snap=new Map(),id=new Uint32Array(n)
 for(let j=0;j<n;j++){
  const x=12*j,key=Math.round(v[x]*5000)+':'+Math.round(v[x+1]*5000)+':'+Math.round(v[x+2]*5000)
  if(!snap.has(key))snap.set(key,j)
  id[j]=parent[j]=snap.get(key)
 }
 function root(j){while(j!==parent[j]){parent[j]=parent[parent[j]];j=parent[j]}return j}
 const edgeMap=new Map()
 function edge(a,b){
  let x=id[a],y=id[b];if(x===y)return
  const i=root(x),j=root(y)
  if(i!==j)parent[Math.max(i,j)]=Math.min(i,j)
  if(!lines)return
  const key=x>y?x*n+y:y*n+x
  const entry=edgeMap.get(key)
  if(entry===undefined){edgeMap.set(key,[a,b]);return}
  if(entry===null)return
  const prev=entry[0]
  let t=(id[prev]===id[a]?a:b)
  const dot=v[12*prev+4]*v[12*t+4]+v[12*prev+5]*v[12*t+5]+v[12*prev+6]*v[12*t+6]
  if(dot<.944)lines.push(a+offset,b+offset)
  edgeMap.set(key,null)
 }
 for(let j=0;j<idx.length;j+=3){
  const a=idx[j],b=idx[j+1],c=idx[j+2];edge(a,b);edge(b,c);edge(c,a)
 }
 for(const e of edgeMap.values())if(e)lines.push(offset+e[0],offset+e[1])
 const groups=new Map()
 for(let k=0;k<n;k++){
  const j=root(k);let g=groups.get(j)
  if(!g){g=[Infinity,Infinity,Infinity,-Infinity,-Infinity,-Infinity,0];groups.set(j,g)}
  for(let t=0;t<3;t++){const z=v[12*k+t];g[t]=Math.min(g[t],z);g[3+t]=Math.max(g[3+t],z)}
 }
 let count=0
 for(const g of groups.values()){
  g[6]=((++count+base)*.61803398875)%1
  for(let j=0;j<3;j++)g[j]=(g[j]+g[j+3])*.5
 }
 for(let k=0;k<n;k++){
  const a=groups.get(root(k))
  seed.set([a[0],a[1],a[2],a[6]],k*4)
 }
 return count
}
export function slice(cache,key,range,vb,ib,record){
 for(const [name,pattern] of Object.entries(extracts[key]||{})){
  const sub=range.filter(m=>pattern.test(m.path))
  if(!sub.length)throw Error('No geometry '+name)
  const nv=sub.reduce((s,m)=>s+m.n,0),ni=sub.reduce((s,m)=>s+m.len,0)
  const vertices=new Float32Array(nv*12),indices=new Uint32Array(ni),seed=new Float32Array(nv*4)
  let i=0,k=0,groups=0,lines=[]
  const lo=[Infinity,Infinity,Infinity],hi=lo.map(x=>-x)
  for(const m of sub){
   const verts=vb.subarray(m.at*12,(m.at+m.n)*12),tri=ib.slice(m.first,m.first+m.len).map(a=>a-m.at)
   vertices.set(verts,i*12)
   const e=m.path.match(/\/(merlin-1[dDcC]|raptor-booster|raptor-ship|rvac-ship)-(\d+)\//)
   let part=e?Number(e[2])+(e[1]==='rvac-ship'?3:0):0
   if(name==='twentyseven'&&part)part+=m.path.includes('side-booster-left')?9:m.path.includes('side-booster-right')?18:0
   for(let j=0;j<m.n;j++){
    vertices[(i+j)*12+3]=part
    for(let d=0;d<3;d++){const x=verts[j*12+d];lo[d]=Math.min(lo[d],x);hi[d]=Math.max(hi[d],x)}
   }
   groups+=splitMesh(verts,tri,seed.subarray(i*4,(i+m.n)*4),groups,lines,i)
   for(let j=0;j<tri.length;j++)indices[k++]=i+tri[j]
   i+=m.n
  }
  const origin=lo.map((x,d)=>(hi[d]+x)*.5)
  if(['box','octa','twentyseven','rbank','sbay'].includes(name))origin.fill(0)
  for(let i=0;i<nv;i++)for(let j=0;j<3;j++){vertices[i*12+j]-=origin[j];seed[i*4+j]-=origin[j]}
  const toBuf=a=>Buffer.from(a.buffer)
  const bin=Buffer.concat([toBuf(new Uint32Array([nv,ni])),toBuf(vertices),toBuf(indices)])
  const aux=Buffer.concat([toBuf(seed),toBuf(new Uint32Array(lines))])
  fs.writeFileSync(path.join(cache,name+'.bin'),bin)
  fs.writeFileSync(path.join(cache,name+'.parts'),aux)
  const size=hi.map((x,i)=>+(x-lo[i]).toFixed(4))
  record[name]={from:key,filter:pattern.source,primitives:sub.length,islands:groups,creases:lines.length/2,triangles:ni/3,origin,size,sha256:sha(bin),layers_sha256:sha(aux)}
  console.log('part',name,groups,ni/3,lines.length/2,size.join(' '),origin.map(x=>x.toFixed(2)).join(' '))
 }
}
