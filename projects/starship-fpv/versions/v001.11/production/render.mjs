// Derived from 3d-studio scripts/flight16/render.mjs. All inputs are local snapshots.
// Run through edition.mjs. --board is a non-deliverable, full-shutter framing check.
import {execFileSync,spawn} from 'node:child_process'
import {mkdirSync,readFileSync,writeFileSync,existsSync} from 'node:fs'
import {resolve,join,basename} from 'node:path'
import {pipeline} from 'node:stream/promises'
import {writeCues,frames,exposureSamples,bankOut} from './camera.mjs'
import {audio} from './soundtrack.mjs'

const src=import.meta.dirname, root=resolve(src,'../../../../..')
const board=process.argv[2]==='--board'
const output=process.argv[2]
if(!board && (!output?.endsWith('.partial.mp4') || existsSync(output)))throw Error('Run via edition.mjs')
const version=basename(resolve(src,'..'))
const work=join(root,'.cache/starship-fpv'), dir=join(work,board?version+'-board':version)
const project=resolve(src,'../../..')
mkdirSync(dir,{recursive:true})
const shader=join(dir,'offline.metal'), binary=join(dir,'render')
const file=name=>readFileSync(join(src,name),'utf8')
const shared=['common','material','exhaust','air'].map(k=>file('flight16/'+k+'.glsl')).join('\n')
writeFileSync(shader,'#define SHUTTER_STEPS '+exposureSamples+'\n'+file('film.metal').replace('// __SHARED__',shared)
  .replace('// __FPV__',file('perspective.metal'))
  .replace('// __SCENE__',file('scene.metal'))
  .replace('// __NOZZLES__',file('nozzles.metal'))
  .replace('// __FLOW__',file('flow.metal'))
  .replace('// __COASTAL__',file('coastal.metal'))
  .replace('// __TRANSPORT__',file('transport.metal')))
const run=(tool,args)=>execFileSync(tool,args,{stdio:'inherit'})
run('xcrun',['--sdk','macosx','clang++','-Wall','-std=c++20','-O3','-fobjc-arc',
  '-DSHUTTER_STEPS='+exposureSamples,'-DBANK_OUT='+bankOut,'-framework','Foundation',
  '-framework','Metal',join(src,'render.mm'),'-o',binary])
if(!board || !existsSync(join(dir,'terrain.mesh')) || !existsSync(join(dir,'booster.surface')))
  run(process.execPath,[join(src,'geometry.mjs'),dir])
run(process.execPath,[join(src,'contact-check.mjs'),dir])
run(process.execPath,[join(src,'plumes.mjs'),dir])
writeCues(dir)
const ff=['-nostdin','-v','error']
const [first,count,step,width,cols]=board?process.argv.slice(3,8).map(Number):[0,frames,1,720,1]
if(![first,count,step,width,cols].every(Number.isInteger))throw Error('Supply first count step width columns')
if(first<0 || first+step*(count-1)>=frames)throw Error('Only source frames 0–3473')
const args=[String(width),String(first),String(count),String(step),dir,shader]
if(board && process.argv[8]){
  const selection=process.argv[8].split(',').map(Number)
  if(selection.length!==count || selection.some(f=>!Number.isInteger(f)||f<0||f>=frames))throw Error('Invalid board frame list')
  args.push(selection.join(','))
}
const raw=[...ff,'-f','rawvideo','-pixel_format','rgba','-video_size',width+'x'+(width*16/9),'-framerate','60','-i','pipe:0']
const encodeArgs=board?[...raw,'-vf','tile='+cols+'x'+Math.ceil(count/cols)+':padding=1','-frames:v','1','-y',join(dir,'board.png')]:
  [...raw,'-i',join(project,audio),'-map','0:v:0','-map','1:a:0','-c:a','copy','-c:v','libx264',
  '-vf','scale=in_range=full:out_range=limited:out_color_matrix=bt709,format=yuv420p',
  '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-crf','12','-preset','medium',
  '-g','90','-force_key_frames','36,45','-movie_timescale','48000','-movflags','+faststart','-n',output]
function done(child) {
  return new Promise((ok,bad)=>{
    child.once('error',bad)
    child.once('close',(code,signal)=>code===0?ok():bad(Error(child.spawnfile+' exited '+(signal||code))))
  })
}
const render=spawn(binary,args,{stdio:['ignore','pipe','inherit']})
const encode=spawn('ffmpeg',encodeArgs,{stdio:['pipe','ignore','inherit']})
try{await Promise.all([done(render),done(encode),pipeline(render.stdout,encode.stdin)])}
catch(err){render.kill();encode.kill();throw err}
