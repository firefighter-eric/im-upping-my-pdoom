// Derived from 3d-studio scripts/flight16/render.mjs. All inputs are local snapshots.
// Run through edition.mjs. --board is a non-deliverable, single-sample framing check.
import {execFileSync,spawn} from 'node:child_process'
import {mkdirSync,readFileSync,writeFileSync,existsSync} from 'node:fs'
import {resolve,join} from 'node:path'
import {pipeline} from 'node:stream/promises'
import {writeCues} from './camera.mjs'

const src=import.meta.dirname, root=resolve(src,'../../../../..')
const board=process.argv[2]==='--board'
const output=process.argv[2]
if(!board && (!output?.endsWith('.partial.mp4') || existsSync(output)))throw Error('Run via edition.mjs')
const work=join(root,'.cache/starship-fpv'), dir=board?work:join(work,'v001.0')
const sources=resolve(src,'../../../sources')
mkdirSync(dir,{recursive:true})
const shader=join(dir,'offline.metal'), binary=join(dir,'render')
const file=name=>readFileSync(join(src,name),'utf8')
const shared=['common','material','exhaust','air'].map(k=>file('flight16/'+k+'.glsl')).join('\n')
writeFileSync(shader,file('film.metal').replace('// __SHARED__',shared)
  .replace('// __FPV__',file('perspective.metal')))
const run=(tool,args)=>execFileSync(tool,args,{stdio:'inherit'})
run('xcrun',['--sdk','macosx','clang++','-Wall','-std=c++20','-O3','-fobjc-arc','-framework','Foundation',
  '-framework','Metal',join(src,'render.mm'),'-o',binary])
if(!board || !existsSync(join(dir,'terrain.mesh')))run(process.execPath,[join(src,'geometry.mjs'),dir])
run(process.execPath,[join(src,'plumes.mjs'),dir])
writeCues(dir)
const ff=['-nostdin','-v','error']
const plate=join(dir,'opening.rgba')
if(!board || !existsSync(plate))run('ffmpeg',[...ff,'-y','-i',join(sources,'references/flight16-double-catch.mp4'),
  '-an','-frames:v','104','-pix_fmt','rgba','-f','rawvideo',plate])
const [first,count,step,width,cols]=board?process.argv.slice(3,8).map(Number):[0,384,1,720,1]
if(![first,count,step,width,cols].every(Number.isInteger))throw Error('Supply first count step width columns')
const args=[String(width),String(first),String(count),String(step),dir,shader]
if(board)args.push('draft')
const raw=[...ff,'-f','rawvideo','-pixel_format','rgba','-video_size',width+'x'+(width*16/9),'-framerate','30','-i','pipe:0']
const encodeArgs=board?[...raw,'-vf','tile='+cols+'x'+Math.ceil(count/cols)+':padding=1','-frames:v','1','-y',join(dir,'board.png')]:
  [...raw,'-i',join(sources,'audio/chase.m4a'),'-map','0:v:0','-map','1:a:0','-c:a','copy','-c:v','libx264',
  '-vf','scale=in_range=full:out_range=limited:out_color_matrix=bt709,format=yuv420p',
  '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-crf','16','-preset','medium',
  '-g','45','-movflags','+faststart','-n',output]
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
