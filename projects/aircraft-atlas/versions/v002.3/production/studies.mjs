// Synchronized QA cameras. The two passes share meshes, transforms, weather and frame numbers.
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
import {cache} from './rig.mjs'
const dir=path.dirname(import.meta.dirname)
process.chdir(dir)
const read=file=>JSON.parse(fs.readFileSync(file))
const hash=f=>createHash('sha256').update(fs.readFileSync(f)).digest('hex')
const m=read('manifest.json'),old='../'+m.parent_version
const parent=read(old+'/manifest.json')
assert.equal(m.status,'draft')
assert.deepEqual(parent.inputs,m.inputs)
assert.equal(parent.version,'v002.2')
assert.equal(m.parent_media.sha256,parent.variants[0].output.sha256)
assert.equal(process.argv[2],'--views')
const receipt='runs/studies.json'
const job=(exe,args)=>execFileSync(exe,args,{stdio:'inherit'})
const verify=(f,value)=>assert.equal(hash(f),value,f)
const files={}
for(const [key,f] of Object.entries(parent.data))if(f.startsWith('production/')){
 verify(old+'/'+f,parent.data_hashes[key])
 files[old+'/'+f]=parent.data_hashes[key]
}
const production=['atlas.mm','world.metal','surface.metal','stream.metal','weather.metal','airfield.metal','MetalGuides.metal','MetalHistory.h','MetalShutter.metal','MetalExposure.h','type.h','rig.mjs','lens.mjs','details.mjs','flow.mjs','prepare.mjs','audit.mjs','studies.mjs','build.sh']
for(const name of production)files['production/'+name]=hash('production/'+name)
for(const name of ['before','after'])assert.ok(!fs.existsSync(cache+'/'+name+'.mkv'))
const now=()=>new Date().toISOString()
const info={project_id:m.project_id,version:m.version,variant:m.variants[0].id,started:now(),status:'running',
 purpose:'paired detail studies only',source_files:files,inputs:[m.inputs.aircraft_2,m.inputs.aircraft_12],
 settings:{fps:30,width:1280,height:720,mode:'fast',seed:147},passes:[]}
const store=(flag='w')=>fs.writeFileSync(receipt,JSON.stringify(info,null,2)+'\n',{flag})
store('wx')
try{
 for(const f of ['prepare','audit','details'])job(process.execPath,['production/'+f+'.mjs',...(f==='prepare'?['2','12']:[])])
 job('sh',['production/build.sh'])
 job('xcrun',['--sdk','macosx','clang++','-std=c++20','-Wall','-O3','-fobjc-arc','-Wno-c++11-narrowing',
  ...['Foundation','Metal','MetalFX','CoreGraphics','CoreText'].flatMap(x=>['-framework',x]),
  old+'/production/atlas.mm','-o',cache+'/baseline/atlas'])
 const shots=read(cache+'/study.json'),ref=cache+'/baseline/'
 assert.equal(shots.length,6)
 const common=['study.json',...new Set(shots.flatMap(s=>[s.motion,s.motion+'.air',s.meshes[0]+'.pack']))]
 info.shared=Object.fromEntries(common.map(f=>{
  const sha=hash(cache+'/'+f)
  verify(ref+f,sha)
  return [f,sha]
 }))
 info.shots=shots.map(({index,id,desc,from,to,cam,end,light,focal})=>({index,id,desc,from,to,cam,end,light,focal}))
 info.frames=shots.reduce((n,s)=>n+s.to-s.from,0)
 assert.equal(info.frames,522)
 for(const [name,root,engine] of [['before',ref,old+'/production'],['after',cache+'/','production']]){
  const dest=cache+'/'+name+'.mkv'
  const cmd='"$1/atlas" "$1" "$2" study | ffmpeg -nostdin -v error -xerror -n -f rawvideo -pix_fmt rgba -s 1280x720 -r 30 -i pipe:0 -an -pix_fmt bgr0 -c:v ffv1 -level 3 -slicecrc 1 "$3"'
  const pass={name,engine,cmd,binary:hash(root+'atlas'),vertices:[2,12].map(id=>hash(root+id+'.vertices')),start:now()}
  info.passes.push(pass)
  store()
  job('/bin/bash',['-o','pipefail','-c',cmd,'study',root,engine,dest])
  const measured=execFileSync('ffprobe',['-v','error','-select_streams','v:0','-count_packets','-show_entries','stream=nb_read_packets','-of','csv=p=0',dest])
  assert.equal(+measured.toString(),info.frames)
  pass.frames=info.frames;pass.finish=now();pass.sha256=hash(dest)
 }
 for(const [f,sha] of Object.entries(files))verify(f,sha)
 info.status='completed'
}catch(e){
 info.status='failed'
 info.error=e.message.split('\n')[0].replaceAll(path.resolve(dir,'../../../..'),'<root>')
 throw e
}finally{info.finished=now();store()}
