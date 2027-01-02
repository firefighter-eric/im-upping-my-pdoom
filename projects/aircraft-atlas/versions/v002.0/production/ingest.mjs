// Standalone, read-only import from local sources. Original media stay in place.
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import YAML from 'yaml'
import {execFileSync} from 'node:child_process'
const v=path.resolve(import.meta.dirname,'..'),p=path.resolve(v,'../..')
const fleet=path.resolve(p,'../spacex-fleet'),studio=process.env.STUDIO_ROOT||path.resolve(p,'../../../3d-studio')
const read=f=>JSON.parse(fs.readFileSync(f)), hash=f=>createHash('sha256').update(fs.readFileSync(f)).digest('hex')
let m=read(v+'/manifest.json');if(m.status!=='draft')throw Error('read-only')
const yaml=p+'/project.yaml',meta=YAML.parse(fs.readFileSync(yaml,'utf8'))
function take(src,rel,sha,info){
 if(hash(src)!==sha)throw Error('Source changed: '+src)
 const dest=path.join(p,rel)
 fs.mkdirSync(path.dirname(dest),{recursive:true})
 if(!fs.existsSync(dest))fs.copyFileSync(src,dest,fs.constants.COPYFILE_EXCL|fs.constants.COPYFILE_FICLONE)
 if(hash(dest)!==sha)throw Error('Destination conflict: '+rel)
 const item={...info,path:rel,sha256:sha,size_bytes:fs.statSync(dest).size,local_only:true,rights:'TBD'}
 const before=meta.sources.find(a=>a.id===item.id)
 if(before&&before.sha256!==sha)throw Error(item.id)
 if(!before)meta.sources.push(item)
 return item
}
const fdir=fleet+'/versions/v001.11/',fm=read(fdir+'manifest.json'),au=fm.inputs.audio
const a=take(fleet+'/'+au.path,'sources/audio/AIRCRAFT_ATLAS_MUSIC_v001.m4a',au.sha256,{
 id:'AIRCRAFT_ATLAS_MUSIC_V001',source:'spacex-fleet/v001.11 · '+au.source_id,source_url:'https://www.bilibili.com/video/BV1T54y1F7YQ',
 title:'Hip-hop Sports Rock Background Music For Videos',usage:'用户指定沿用上条片的完整配乐，原始授权未知，仅作本地审看。',duration_seconds:fm.settings.duration_seconds,codec:'aac',sample_rate:44100,channels:2})
const packet=f=>execFileSync('ffmpeg',['-v','error','-i',f,'-map','0:a:0','-c:a','copy','-f','hash','-hash','sha256','-'],{encoding:'utf8'}).trim()
if(packet(p+'/'+a.path)!==packet(fdir+fm.variants[0].output.path))throw Error('wrong music')
const score=read(fdir+'data/score.json')
if(score.source_sha256!==a.sha256||hash(fdir+'data/score.json')!==fm.data_hashes.score)throw Error('clock mismatch')
const inv=read(v+'/../v001/data/inventory.json')
const inputs={audio:{source_id:a.id,path:a.path,sha256:a.sha256}}
for(const [i,r] of inv.aircraft.entries()){
 const item=take(path.join(studio,r.model),'sources/models/'+r.id+'_v001.glb',r.sha256,{id:r.reference_id,source:'3d-studio@'+inv.commit+'/'+r.model,format:'GLB / metres'})
 inputs['aircraft_'+(i+1)]={source_id:item.id,path:item.path,sha256:item.sha256}
}
fs.writeFileSync(yaml,YAML.stringify(meta,{lineWidth:0}))
const write=(f,obj)=>fs.writeFileSync(v+'/'+f,JSON.stringify(obj,null,2)+'\n')
write('data/inventory.json',{...inv,version:'v002.0',plates:undefined})
write('data/beats.json',{project_id:meta.id,version:'v002.0',variant:'main',source_id:a.id,source_sha256:a.sha256,reference:'spacex-fleet/v001.11/data/score.json',reference_sha256:fm.data_hashes.score,bpm:score.bpm,pulses:score.pulses.map(b=>[b.pulse,b.time,b.relative_flux])})
m.inputs=inputs;m.request=['天空与停机坪，去掉铜色，参考 SpaceX 飞行器图鉴的画面及拆解效果。','沿用上一部作品的音乐。','整体节奏比 SpaceX 那一期稍微放缓。']
m.model='3D Studio · 20 架外观重建模型，未调用生成模型'
m.method='原生 Metal + MetalFX 高速版，独立三维关节、光线查询、程序天空及地面，原曲全长审看样片'
m.renderer={path:'production/export.mjs',engine:'metal',entrypoint:'native',sha256:'TBD'}
m.settings={width:1280,height:720,fps:30,duration_seconds:a.duration_seconds,target_frames:Math.ceil(a.duration_seconds*30),profile:'visual-development',render_mode:'fast',sampling:{mode:'fixed',samples:1,shutter:0.4},spatial_msaa:4,seed:147,audio:'Full AAC packet copy'}
m.variants[0].label='世界飞机图鉴 · 云上篇 · 720p 动态审看';m.variants[0].description='二十架飞机，云上飞行、机坪开舱、立体拆解，原速原曲。'
m.variants[0].known_issues=['仅为视觉审看，非正式成片。外观模型、收轮替代姿态和拆解过程用于视觉说明，不代表真实拆装顺序。']
write('manifest.json',m)
console.log(m.settings,a.sha256,packet(p+'/'+a.path))
