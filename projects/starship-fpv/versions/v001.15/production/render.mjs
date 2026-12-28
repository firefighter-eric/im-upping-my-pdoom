// Stream native RGBA frames to the encoder. No intermediate still sequence or upscaler.
import {execFileSync,spawn} from 'node:child_process'
import {existsSync,readFileSync,writeFileSync} from 'node:fs'
import {join,resolve,relative} from 'node:path'
import {pipeline} from 'node:stream/promises'
import {performance} from 'node:perf_hooks'
import {hash} from '../../../../../scripts/files.mjs'
import {build,assets,project,version,release,lab,root} from './build.mjs'
import {audio,width,height,preroll,encoding} from './score.mjs'
import {fps,frames,events} from './timeline.mjs'
import {timing} from './timing.mjs'

const spec=JSON.parse(readFileSync(join(version,'manifest.json')))
const action=process.argv[2], formal=action==='--capture'
if(!formal && !['--smoke','--validate'].includes(action))throw Error('Use --smoke, --validate or edition.mjs')
const variant=spec.variants[0]
const timings=join(version,'runs/native-times.csv'), evidence=join(version,'runs/native-timing.json')
const target=formal ? process.argv[3] : join(lab,'pipeline-'+Date.now()+'.mp4')
if(formal){
  if(spec.status!=='draft' || !existsSync(join(version,'.render.lock')) || process.argv.length!==4 ||
     spec.variants.length!==1 || variant.id!=='native4k')throw Error('Capture through edition.mjs')
  if(!target || existsSync(target) || resolve(target)!==join(version,'outputs',
    variant.generation_id+'_'+variant.id+'_'+spec.version+'.mp4.partial.mp4'))throw Error('Unexpected target')
  if(existsSync(timings)||existsSync(evidence))throw Error('Timing log exists')
}
const began=performance.now()
const {binary,shader}=build(formal?release:lab)
const scene=assets()
const raw=['-nostdin','-v','error','-xerror','-f','rawvideo','-pixel_format','rgba',
  '-video_size',width+'x'+height,'-framerate',String(fps),'-i','pipe:0']
// swscale is used only to convert full-range RGB to limited-range Rec.709, at 1:1.
const color='scale=iw:ih:in_range=full:out_range=limited:out_color_matrix=bt709,format=yuv420p,'+
  'setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709'
const encode=['-vf',color,'-c:v',encoding.codec,'-crf',String(encoding.crf),'-preset',encoding.preset,
  '-profile:v',encoding.profile,'-level:v',encoding.level,'-g',String(encoding.gop),
  '-force_key_frames','expr:'+events.map(e=>'eq(n,'+e.frame+')').join('+'),
  '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
  '-movie_timescale','48000','-movflags','+faststart']
const end=child=>new Promise((ok,bad)=>{
  child.once('error',bad)
  child.once('close',(code,signal)=>code===0?ok():bad(Error(child.spawnfile+' exited '+(signal||code))))
})
async function video(mode,extra,params) {
  const gpu=spawn(binary,[mode,scene,shader,...extra],{stdio:['ignore','pipe','inherit']})
  const writer=spawn('ffmpeg',[...raw,...params,...encode,'-n',target],{stdio:['pipe','ignore','inherit']})
  try{await Promise.all([end(gpu),end(writer),pipeline(gpu.stdout,writer.stdin)])}
  catch(e){gpu.kill();writer.kill();throw e}
}
if(formal){
  const device=execFileSync('sysctl',['-n','machdep.cpu.brand_string'],{encoding:'utf8'}).trim()
  const setup=(performance.now()-began)/1000
  const start=performance.now()
  await video('--capture',[timings],['-i',join(project,audio),'-map','0:v:0','-map','1:a:0','-c:a','copy'])
  const record={date:new Date().toISOString(),variant:variant.id,frames,device,
    settings:spec.settings.hybrid,pre_roll_frames:preroll,wall_per_frame:'render and RGBA readback excluding pipe',
    capture_including_startup_warmup_encoding_s:(performance.now()-start)/1000,
    build_and_asset_verification_s:setup,encoder:encode,scene:relative(root,scene),
    summary:timing(timings),
    hashes:{timings:await hash(timings),binary:await hash(binary),shader:await hash(shader),
      cues:await hash(join(scene,'cues.bin')),coast:await hash(join(scene,'coast.rgba')),
      volume:await hash(join(scene,'volume.bin'))}}
  writeFileSync(evidence,JSON.stringify(record,null,2)+'\n',{flag:'wx'})
}else if(action==='--validate'){
  execFileSync(binary,['--validate',scene,shader],{stdio:'inherit'})
}else{
  // A short, silent diagnostic under the ignored cache, never a registered variant.
  await video('--inspect',['0,294,980,1310,1927,2484,2735,3301,3462','12'],['-an'])
  console.error('Diagnostic:',relative(root,target))
}
