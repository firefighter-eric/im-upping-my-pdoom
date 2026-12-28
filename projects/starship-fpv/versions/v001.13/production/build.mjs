// Native renderer, using macOS's installed Metal compiler at run time.
// This project needs neither an external framework nor an Xcode shader download.
import {execFileSync} from 'node:child_process'
import {mkdirSync,writeFileSync,readFileSync,existsSync} from 'node:fs'
import {resolve,join} from 'node:path'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
import {bankOut,exposureSamples,writeCues} from './camera.mjs'

export const src=import.meta.dirname, version=resolve(src,'..')
export const project=resolve(src,'../../..'), root=resolve(src,'../../../../..')
export const work=resolve(root,'.cache/starship-fpv')
export const lab=join(work,'v001.13-lab')
export const release=join(work,'v001.13')
const parent=resolve(version,'../v001.11')
const readJSON=p=>JSON.parse(readFileSync(p,'utf8'))
const digest=p=>createHash('sha256').update(readFileSync(p)).digest('hex')
const run=(tool,args)=>execFileSync(tool,args,{stdio:'inherit'})
const old=readJSON(join(parent,'runs/geometry-check.json')).files
const cues=readJSON(join(parent,'runs/active.json')).sha256
export function assets(){
  const preferred=join(work,'v001.11'), alternate=join(work,'v001.13-assets')
  const files=[...Object.keys(old),'volume.bin','coast.rgba','cues.bin']
  const cache=files.every(f=>existsSync(join(preferred,f))) ? preferred : alternate
  if(cache===alternate && files.some(f=>!existsSync(join(cache,f)))) {
    if(existsSync(cache))throw Error('Incomplete derived cache. Use a fresh working directory.')
    mkdirSync(cache,{recursive:true})
    for(const script of ['geometry.mjs','contact-check.mjs','plumes.mjs'])
      run(process.execPath,[join(src,script),cache])
    writeCues(cache)
  }
  const expected=readJSON(join(version,'runs/reference-timing.json')).hashes
  for(const [key,hash] of Object.entries({...old,'coast.rgba':expected.coast,'volume.bin':expected.volume,'cues.bin':cues})){
    if(digest(join(cache,key))!==hash)throw Error('Asset mismatch '+key)
  }
  return cache
}
export function build(dir=lab){
  mkdirSync(dir,{recursive:true})
  const shader=join(dir,'hybrid.metal'), binary=join(dir,'chase')
  const file=n=>readFileSync(join(src,n),'utf8')
  const shared=['common','material','exhaust','air'].map(k=>file('flight16/'+k+'.glsl')).join('\n')
  let code=file('film.metal').replace('// __SHARED__',shared)
  for(const [tag,key] of Object.entries({FPV:'perspective',SCENE:'scene',NOZZLES:'nozzles',FLOW:'flow',COASTAL:'coastal',TRANSPORT:'transport'}))
    code=code.replace('// __'+tag+'__',file(key+'.metal'))
  if(code.includes('// __'))throw Error('Shader fragment missing')
  writeFileSync(shader,code+'\n'+file('hybrid.metal'))
  run('xcrun',['--sdk','macosx','clang++','-std=c++20','-O3','-Wall','-fobjc-arc','-fno-fast-math',
    '-DSHUTTER_STEPS='+exposureSamples,'-DBANK_OUT='+bankOut,'-framework','Foundation',
    '-framework','AppKit','-framework','QuartzCore','-framework','Metal','-framework','MetalFX',
    join(src,'render.mm'),'-o',binary])
  return {binary,shader}
}
if(process.argv[1]===fileURLToPath(import.meta.url)){
  const {binary,shader}=build()
  console.error(JSON.stringify({binary,shader,assets:assets()}))
}
