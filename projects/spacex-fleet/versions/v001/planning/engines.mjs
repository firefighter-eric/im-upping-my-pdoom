import {Matrix4,Quaternion,Vector3} from 'three'
import fs from 'node:fs'
import path from 'node:path'
const studio=process.env.STUDIO_ROOT||path.resolve(import.meta.dirname,'../../../../../../3d-studio')
import assert from 'node:assert/strict'
const positions={}
for(const [id,n] of Object.entries({'falcon-1':1,'falcon-9-v1-0':9,'falcon-9':9,'falcon-heavy':27,'super-heavy-b23':33})){
 let b=fs.readFileSync(path.join(studio,'public/models',id+'.glb')),g=JSON.parse(b.toString('utf8',20,20+b.readUInt32LE(12)))
 let pos=[]
 function walk(i,parent){
  const o=g.nodes[i]
  const m=parent.clone().multiply(o.matrix?new Matrix4().fromArray(o.matrix):new Matrix4().compose(new Vector3(...o.translation||[0,0,0]),new Quaternion(...o.rotation||[0,0,0,1]),new Vector3(...o.scale||[1,1,1])))
  if((id==='falcon-1'?/^merlin-1c$/:/^(merlin-1[cd]|raptor-booster)-[0-9]+$/).test(o.name)) pos.push([m.elements[12],m.elements[14]].map(x=>+x.toFixed(4)))
  for(let j of o.children||[])walk(j,m)
 }
 g.scenes[g.scene||0].nodes.forEach(i=>walk(i,new Matrix4()))
 console.log(id,pos.length)
 assert.equal(n,pos.length);assert.equal(new Set(pos.map(p=>p.join())).size,n)
 positions[id]=pos
}
assert.deepEqual(positions,JSON.parse(fs.readFileSync(new URL('../data/engine-layouts.json',import.meta.url))).positions)
