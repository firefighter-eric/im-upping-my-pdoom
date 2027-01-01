import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {execFileSync} from 'node:child_process'
import YAML from 'yaml'
import {GLTFLoader} from 'three/examples/jsm/loaders/GLTFLoader.js'
import {MeshoptDecoder} from 'three/examples/jsm/libs/meshopt_decoder.module.js'
import {Vector3,Matrix3,Box3} from 'three'
const v=path.resolve(import.meta.dirname,'..'),project=path.resolve(v,'../..'),root=path.resolve(project,'../..')
const studio=process.env.STUDIO_ROOT||path.resolve(root,'../3d-studio')
const cache=path.resolve(root,'.cache/spacex-v11')
fs.mkdirSync(cache,{recursive:true})
import {fittings} from './fittings.mjs'
const details=fittings(cache)
if(JSON.stringify(details)!==JSON.stringify(JSON.parse(fs.readFileSync(v+'/data/fittings.json'))))throw Error('Macro fittings changed')
const sha=b=>createHash('sha256').update(b).digest('hex')
const aliases={one:'falcon-1',square:'falcon-9-v1-0',nine:'falcon-9',heavy:'falcon-heavy',cargo:'dragon-1',crew:'crew-dragon',link:'starlink-v2-mini',hop:'starhopper',sn:'starship-sn15',ship:'starship-s43',boost:'super-heavy-b23',tower:'starbase-tower-2',arms:'starbase-chopsticks',gallery:'starbase-raptor-gallery',mount:'starbase-mount-2',qd:'starbase-ship-qd',pez:'starship-pez-dispenser',mag:'starlink-group-31-3'}
const loader=new GLTFLoader().setMeshoptDecoder(MeshoptDecoder)
loader.register(()=>({name:"LOCAL_MATERIALS",loadTexture(){return Promise.resolve(null)}}))
const inv=JSON.parse(fs.readFileSync(v+'/data/inventory.json'))
const registry=YAML.parse(fs.readFileSync(project+'/project.yaml','utf8'))
import {slice} from './components.mjs'
let evidence={},slices={},materials={}
// Classify the registered finish on each primitive before instancing. Never
// infer metal from brightness. Geometry and normals remain in their GLB space.
// Keep glass, its conductors, textile and foil distinct even on a
// consolidated mesh. Names are the original GLB primitive labels.
const refinements=new Map([
 [1,'ceramic-black eg-ceramic'],
 [2,'cargo-ring cargo-riser cargo-strut cargo-shield m2-cap m2-hood m2-door'],
 [3,'wing-web d1-back'],
 [4,'track-eye pez-clear'],
 [5,'eg-enamel early-blue navy eg-cap pez-blue pez-sock'],
 [8,'s43-seam seam'],
 [9,'black-screw cargo-stopper contact draco f16-edge link-face m2-liner pez-drive pez-edge pez-nut pez-pocket sb-cap shield-edge trunk-frame v3-billet'],
 [11,'backsheet blizzard parachute-door radiator mc-wall m2-light'],
 [12,'eg-tape cargo-tape'],
 [14,'charred-rim scorched m2-streak eg-oil pez-grease'],
 [15,'gasket s43-seal seal eg-cord sb-cable eg-soft nadir-damper pez-lead air-hood'],
 [16,'mc-linen cargo-sash cargo-braid capsule-silk pez-cord'],
 [17,'sb-base sb-concrete sb-expansion t2-board t2-form t2-fresh'],
 [18,'foil-gold'],
 [19,'coverlay pv-terminal pv-tab pv-interconnect pv-film cargo-trace intercell-dark'],
 [20,'mirror-hemming cargo-reflector polished-face flat-mirror']
].flatMap(([tag,names])=>names.split(' ').map(name=>[name,tag])))
function finish(mat){
 if(refinements.has(mat))return refinements.get(mat)
 if (/^s43-tile|tps-tiles|test-ceramic|thermal-pad/.test(mat)) return 1
 if (/bell-|eg-bell|niobium/.test(mat)) return 6
 if (/weld|tack|silver-rim/.test(mat)) return 8
 if (/copper|brass|foil-gold|spun-bronze/.test(mat)) return 7
 if (/foil|blanket|insulation|braid/.test(mat)) return 12
 if (/rime|thin-ice|frosted/.test(mat)) return 13
 if (/^(cell-|pv-|intercell|cargo-cell|cargo-silicon|cargo-trace)/.test(mat)) return 10
 if (/steel|brushed|alumini|silver|galvan|sb-zinc/.test(mat)) return 2
 if (/alloy|titanium|eg-iris|eg-bright|eg-trim|rim|flange|cast|rail|shoe|chain|pez-pin|m2-plate/.test(mat)) return 9
 if (/carbon|graphite/.test(mat)) return 3
 if (/mirror|glass|optical|polished-face|lens|smoked/.test(mat)) return 4
 if (/enamel|ivory|ceramic-white|primer|paint|silk|capsule-ceramic|white/.test(mat)) return 11
 if (/red|orange|yellow/.test(mat)) return 5
 if (/rust|heat|soot|charred|oxide|stain/.test(mat)) return 14
 return 0
}
for(const [id,key] of Object.entries(aliases)){
 const item=inv.inventory.find(i=>i.id===key)
 const rel='sources/models/'+key+'_v001.glb',dest=path.join(project,rel)
 if(!fs.existsSync(dest)){
   const source=path.resolve(studio,item.path)
   if(sha(fs.readFileSync(source))!==item.sha256)throw Error(key)
   fs.copyFileSync(source,dest,fs.constants.COPYFILE_EXCL|fs.constants.COPYFILE_FICLONE)
 }
 const b=fs.readFileSync(dest)
 if(sha(b)!==item.sha256)throw Error(key)
 const entry={id:'SPACEX_FLEET_'+key.toUpperCase().replaceAll('-','_')+'_V001',path:rel,sha256:item.sha256,size_bytes:b.length,format:'glTF binary, metres',source:'3d-studio@'+inv.commit+'/'+item.path,rights:'TBD',local_only:true}
 if(!registry.sources.some(s=>s.id===entry.id&&s.sha256===entry.sha256))throw Error('Missing registered '+key)
 let scene=(await loader.parseAsync(b.buffer.slice(b.byteOffset,b.byteOffset+b.length),'')).scene
 if(id==="gallery"){const root=scene.getObjectByName(key); for(const child of [...root.children])if(!child.name.startsWith("eg-exhibit-"))root.remove(child)}
 scene.updateMatrixWorld(true)
 let nv=0,ni=0,parts=[],bounds=new Box3(),vb,ib
 scene.traverse(m=>{if(m.isMesh){nv+=m.geometry.attributes.position.count;ni+=m.geometry.index.count}})
 vb=new Float32Array(nv*12);ib=new Uint32Array(ni)
 let vi=0,ii=0,range=[]
 // Bone IDs repeat for each booster. All vertices are in the model's rest space.
 function mesh(m,base,part,prefix=""){
   let name=m.userData.name||m.name.replace(/_\d+$/,"")
   if(id==="mag"&&/^sl31-bus-/.test(name))part=Number(name.slice(-2))
   if(id==="mount"&&/^m2-station-/.test(name))part=Number(name.slice(-2))
   if(id==="cargo"&&/^solar-pivot-/.test(name))part=name.endsWith("starboard")?32:33
   if(id==="link"&&/^solar-wing-/.test(name))part=name.endsWith("left")?32:33
   if(id==="qd"&&name==="sqd-swing")part=41
   if(id==="qd"&&name==="sqd-disconnect")part=42
   if(name==='side-booster-left')base=32
   if(name==='side-booster-right')base=64
   if(name==='second-stage')part=1
   if(name==='fairing-left')part=2
   if(name==='fairing-right')part=3
   if(name==='nose-pivot')part=4
   if(name==='unpressurized-trunk')part=5
   if(name==='cs-starboard')part=6
   if(name==='cs-port')part=7
   if(Number.isFinite(m.userData.azimuth)&&m.userData.articulation==='landing-leg')part=8+Math.round((m.userData.azimuth-Math.PI/4)*2/Math.PI+4)%4
   if(Number.isFinite(m.userData.azimuth)&&m.userData.articulation==='grid-fin')part=12+Math.round((m.userData.azimuth-Math.PI/4)*2/Math.PI+4)%4
   if(Number.isFinite(m.userData.azimuth)&&m.userData.articulation==='leg-brace')part=16+Math.round((m.userData.azimuth-Math.PI/4)*2/Math.PI+4)%4
   if(/^landing-strut-[1-6]$/.test(name))part=19+Number(name.slice(-1))
   if(m.isMesh){
    const {position,normal}=m.geometry.attributes,idx=m.geometry.index
    range.push({path:prefix+"/"+name,at:vi,n:position.count,first:ii,len:idx.count})
    const {color,metalness,roughness,name:mat}=m.material
    const nm=new Matrix3().getNormalMatrix(m.matrixWorld),p=new Vector3(),n=new Vector3()
    const tag=finish(mat)
    materials[mat]=tag
    for(let j=0;j<idx.count;j++)ib[ii++]=idx.getX(j)+vi
    for(let j=0;j<position.count;j++){
      p.fromBufferAttribute(position,j).applyMatrix4(m.matrixWorld)
      n.fromBufferAttribute(normal,j).applyNormalMatrix(nm)
      bounds.expandByPoint(p)
      vb.set([p.x,p.y,p.z,base+part,n.x,n.y,n.z,metalness,color.r,color.g,color.b,roughness+2*tag],12*vi++)
    }
    parts[base+part]=(parts[base+part]||0)+idx.count/3
   }
   for(const ch of m.children)mesh(ch,base,part,prefix+"/"+name)
 }
 mesh(scene,0,0)
 slice(cache,id,range,vb,ib,slices)
 if(id==='arms'&&(parts[6]<10000||parts[7]<10000))throw Error('Missing complete arm groups')
 if(vi!==nv||ii!==ni||!vb.every(Number.isFinite))throw Error(id+' '+vi+' '+nv+' '+vb.findIndex(x=>!Number.isFinite(x)))
 let data=Buffer.concat([Buffer.from(new Uint32Array([nv,ni]).buffer),Buffer.from(vb.buffer),Buffer.from(ib.buffer)])
 fs.writeFileSync(path.join(cache,id+'.bin'),data)
 evidence[id]={key,sha256:entry.sha256,derived:sha(data),triangles:ni/3,bounds:[bounds.min.toArray(),bounds.max.toArray()],parts}
 console.log(id,ni/3,...evidence[id].bounds.map(q=>q.map(z=>z.toFixed(2)).join(',')),Object.keys(parts).join(','))
}
const archive=JSON.stringify(Object.fromEntries(Object.entries(materials).sort()),null,2)+'\n'
if(process.argv.includes('--snapshot-finishes')){
fs.writeFileSync(v+'/data/components.json',JSON.stringify(slices,null,2)+'\n')

fs.writeFileSync(v+'/data/geometry.json',JSON.stringify(evidence,null,2)+'\n')
fs.writeFileSync(v+'/data/finishes.json',archive)
}else if(fs.readFileSync(v+'/data/finishes.json','utf8')!==archive||JSON.stringify(slices)!==JSON.stringify(JSON.parse(fs.readFileSync(v+'/data/components.json')))||JSON.stringify(evidence)!==JSON.stringify(JSON.parse(fs.readFileSync(v+'/data/geometry.json'))))throw Error('Geometry changed')
