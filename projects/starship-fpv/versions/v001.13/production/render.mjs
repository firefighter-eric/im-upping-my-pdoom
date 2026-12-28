// v001.13. The production call is single-use and is made by edition.mjs.
// Diagnostic stills, performance-only queries and the viewer are separate.
import {execFileSync,spawn} from 'node:child_process'
import {existsSync,readFileSync,writeFileSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {pipeline} from 'node:stream/promises'
import {performance} from 'node:perf_hooks'
import {hash} from '../../../../../scripts/files.mjs'
import {build,assets,project,version,release,lab,root} from './build.mjs'
import {audio,regions,sourceFrames} from './score.mjs'
import {prepareReference} from './original.mjs'
const spec=JSON.parse(readFileSync(join(version,'manifest.json')))
const action=process.argv[2],formal=action==='--capture-both'
const allowed=['--check','--validate','--verify-wipe','--inspect','--stages','--profile','--throughput','--view']
if(!formal && !allowed.includes(action))throw Error('Choose a diagnostic mode or --view')
const w=Number((!formal && process.argv[3]) || spec.settings.hybrid?.input_width || 720)
if(!Number.isInteger(w)||w%9||w<180||w>720)throw Error('Expected an internal width divisible by 9')
if(formal){
  if(spec.status!=='draft'||!existsSync(join(version,'.render.lock'))||process.argv.length!==5||
     spec.variants.length!==2)throw Error('Capture through edition.mjs')
  for(const [i,v] of spec.variants.entries()){
    const target=process.argv[3+i]
    if(!target || existsSync(target) || resolve(target)!==join(version,'outputs',
      v.generation_id+'_'+v.id+'_'+spec.version+'.mp4.partial.mp4'))throw Error('Unexpected target')
  }
}
const dir=formal?release:lab
const began=performance.now()
const {binary,shader}=build(dir)
const scene=assets()
const paths=[String(w),scene,shader]
const run=(mode,args=[])=>execFileSync(binary,[mode,...paths,...args],{stdio:'inherit'})
const raw=['-nostdin','-v','error','-xerror','-f','rawvideo','-pixel_format','rgba',
           '-video_size','720x1280','-framerate','60','-i','pipe:0']
const color='scale=in_range=full:out_range=limited:out_color_matrix=bt709,format=yuv420p,'+
            'setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709'
const encode=['-vf',color,'-c:v','libx264','-crf','12','-preset','medium','-g','60','-force_key_frames','2,4',
              '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
              '-movie_timescale','48000','-movflags','+faststart']
const end=child=>new Promise((ok,bad)=>{
  child.once('error',bad)
  child.once('close',(code,signal)=>code===0?ok():bad(Error(child.spawnfile+' exited '+(signal||code))))
})
async function video(mode,extra,params,width=w) {
  const gpu=spawn(binary,[mode,String(width),scene,shader,...extra],{stdio:['ignore','pipe','inherit']})
  const writer=spawn('ffmpeg',[...raw,...params],{stdio:['pipe','ignore','inherit']})
  try{await Promise.all([end(gpu),end(writer),pipeline(gpu.stdout,writer.stdin)])}
  catch(e){gpu.kill();writer.kill();throw e}
}
if(formal){
  const device=execFileSync('sysctl',['-n','machdep.cpu.brand_string'],{encoding:'utf8'}).trim()
  const setup=(performance.now()-began)/1000
  for(const [i,variant] of spec.variants.entries()){
    const key=variant.id==='preview'?'hybrid':'speed'
    const timings=join(version,'runs',key+'-times.csv')
    const evidence=join(version,'runs',key+'-timing.json')
    if(existsSync(timings)||existsSync(evidence))throw Error('Timing log exists')
    const preset=spec.settings.hybrid.presets[variant.id]
    const start=performance.now()
    await video('--capture',[timings],['-i',join(project,audio),'-map','0:v:0','-map','1:a:0',
      '-c:a','copy',...encode,'-n',process.argv[3+i]],preset[0])
    const record={date:new Date().toISOString(),variant:variant.id,
      intervals:regions,frames:sourceFrames.length,device,
      settings:{...spec.settings.hybrid,input_width:preset[0],input_height:preset[1]},
      preroll_each:16,wall_per_frame:'wait and RGBA readback, no output pipe',
      capture_including_startup_warmup_encoding_s:(performance.now()-start)/1000,
      shared_build_and_asset_verification_s:setup,encoder:encode,scene:scene.slice(root.length+1),
      hashes:{timings:await hash(timings),binary:await hash(binary),shader:await hash(shader),
      cues:await hash(join(scene,'cues.bin'))}}
    writeFileSync(evidence,JSON.stringify(record,null,2)+'\n',{flag:'wx'})
  }
}else if(action==='--check'||action==='--validate')run(action)
else if(action==='--throughput'||action==='--profile'){
  const log=process.argv[4]
  if(!log || !/^[a-z0-9-]+\.csv$/.test(log))throw Error('Use a fresh basename.csv in the diagnostic cache')
  run(action,[join(lab,log)])
}else if(action==='--verify-wipe')run(action,[await prepareReference()])
else if(action==='--view'){
  run(action,[await prepareReference(),...(process.argv[4]?[process.argv[4]]:[])])
}else{
  const frames=process.argv[4]||'1260,1315,1379,2430,2488,2549,2700,2740,2804'
  const cols=Number(process.argv[5]||3),size=Number(process.argv[6]||360)
  const name=process.argv[7]||'diagnostic'
  const warm=Number(process.argv[8]||16)
  if(!/^[a-z0-9-]+$/.test(name)||!/^\d+(,\d+)*$/.test(frames)||frames.split(',').length>24||
     !Number.isInteger(cols)||cols<1||cols>8||size%9||size<90||size>720||
     !Number.isInteger(warm)||warm<0||warm>120)throw Error('Invalid still inspection settings')
  const filter='scale='+size+':'+size*16/9+':flags=lanczos,tile='+cols+'x'+Math.ceil(frames.split(',').length/cols)+':padding=1'
  await video(action,[String(warm),frames],['-vf',filter,'-frames:v','1','-n',join(lab,name+'.png')])
}
