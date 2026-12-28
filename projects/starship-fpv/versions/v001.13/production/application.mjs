// Package the exact tested executable and Metal source into a local macOS bundle.
// External references stay in this workspace. No installation, network or keychain.
import {execFileSync} from 'node:child_process'
import {copyFileSync,mkdirSync,readFileSync,existsSync,writeFileSync} from 'node:fs'
import {join,relative,basename} from 'node:path'
import {hash} from '../../../../../scripts/files.mjs'
import {prepareReference,frames} from './original.mjs'
import {assets,release,version,lab} from './build.mjs'
import assert from 'node:assert/strict'
const smoke=process.argv[2]==='--smoke'
const qa=await prepareReference()
const dir=smoke?lab:release,cache=assets()
const binary=join(dir,'chase'),msl=join(dir,'hybrid.metal')
const spec=JSON.parse(readFileSync(join(version,'manifest.json')))
const inputWidth=smoke?Number(process.argv[3]):spec.settings.hybrid.input_width
assert(inputWidth>=180 && inputWidth<=720 && inputWidth%9===0)
if(!smoke){
  const evidence=JSON.parse(readFileSync(join(version,'runs/hybrid-timing.json')))
  assert.equal(evidence.hashes.shader,await hash(msl))
  assert.equal(evidence.hashes.binary,await hash(binary))
}
const name=smoke?'Chase Lab':'追焰-MetalFX'
const folder=join(qa,name+'.app'),contents=join(folder,'Contents')
const viewer=join(contents,'MacOS','Chase'),shader=join(contents,'Resources','hybrid.metal')
if(!smoke&&existsSync(folder))throw Error('Local application exists')
mkdirSync(join(contents,'MacOS'),{recursive:true})
mkdirSync(join(contents,'Resources'),{recursive:true})
copyFileSync(binary,viewer)
copyFileSync(msl,shader)
const entries={CFBundleName:name,CFBundleDisplayName:name,CFBundleExecutable:basename(viewer),
 CFBundleIdentifier:smoke?'local.starshipfpv.lab':'local.starshipfpv.metal-comparison',
 CFBundlePackageType:'APPL',CFBundleVersion:'13',CFBundleShortVersionString:'1.13',
 LSMinimumSystemVersion:'27.0',NSHighResolutionCapable:true,
 NSPrincipalClass:'NSApplication',SceneCache:relative(qa,cache),TraceWidth:inputWidth}
const plist=join(contents,'Info.plist')
writeFileSync(plist,JSON.stringify(entries))
execFileSync('plutil',['-convert','xml1',plist])
execFileSync('codesign',['--force','--sign','-','--timestamp=none',folder])
execFileSync('codesign',['--verify','--strict',folder])
if(!smoke){
 const proof={date:new Date().toISOString(),purpose:'local-native-comparison',app:basename(folder),
  location:'output/qa/starship-fpv/v001.13',width:inputWidth,scene:relative(qa,cache),
  engine_binary_before_local_signing:await hash(binary),signed_executable:await hash(viewer),shader:await hash(shader),
  reference_rgba:await hash(frames),requires_stored_reference:true,sound:false}
 writeFileSync(join(version,'runs/application.json'),JSON.stringify(proof,null,2)+'\n',{flag:'wx'})
}
console.log(folder)
