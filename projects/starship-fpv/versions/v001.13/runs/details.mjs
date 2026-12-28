// A supplementary inspection image. Keep source pixels at 1:1.
import {readFileSync,writeFileSync,existsSync,mkdirSync,renameSync} from 'node:fs'
import {join,resolve,relative} from 'node:path'
import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
import {fingerprint,hash} from '../../../../../scripts/files.mjs'
import {baseline,decode,qa} from '../production/original.mjs'
import {release,version,root} from '../production/build.mjs'
const dir=import.meta.dirname, sub=join(release,'inspection')
const load=p=>JSON.parse(readFileSync(join(dir,p+'.json')))
const pair=load('compare'),run=load(pair.run)
const ffmpeg=args=>execFileSync('ffmpeg',['-v','error','-nostdin','-xerror',...args],{maxBuffer:128<<20})
const movies=[baseline,...run.outputs.map(x=>join(version,x.path))]
const sources=[pair.left.sha256,...run.outputs.map(x=>x.sha256)]
const rows=[[1315,110,170],[2545,83,215],[2790,115,394],[2740,236,868]]
const path=join(qa,'details.png'),log=join(dir,'details.json')
assert(!existsSync(path)&&!existsSync(log))
mkdirSync(sub,{recursive:true})
const checks=[]
for (const [col,media] of movies.entries()){
  assert.equal(await hash(media),sources[col])
  for(const [row,[frame,x,y]] of rows.entries()){
    const f=col===0?frame:pair.left.source_frames.indexOf(frame)
    assert(f>=0)
    const file=join(sub,row+'-'+col+'.rgba')
    const rgb=ffmpeg(['-i',media,'-an','-vf','select=eq(n\\,'+f+'),'+decode+',crop=448:248:'+x+':'+y,
      '-frames:v','1','-f','rawvideo','-'])
    assert.equal(rgb.length,448*248*4)
    writeFileSync(file,rgb)
    checks.push({frame,x,y,col,row,decoded_rgba:await hash(file)})
  }
}
const ms=[pair.timings.at(-1).before,...[pair.timings,pair.speed_timings].map(m=>m.at(-1).after)]
  .map(t=>t.wall.mean_ms.toFixed(2))
const draw=join(dir,'details.swift'),tool=join(sub,'board')
execFileSync('xcrun',['swiftc','-module-cache-path',join(release,'swift-modules'),draw,'-o',tool])
const dest=join(sub,'details.png')
execFileSync(tool,[sub,dest,...ms,...rows.map(r=>String(r[0]))])
const out=ffmpeg(['-i',dest,'-pix_fmt','rgba','-f','rawvideo','-'])
assert.equal(out.length,1420*1428*4)
for(const {col,row} of checks){
  const rgba=readFileSync(join(sub,row+'-'+col+'.rgba'))
  for(let y=0;y<248;y++){
    const off=((194+302*row+y)*1420+28+458*col)*4
    assert(out.subarray(off,off+448*4).equals(rgba.subarray(y*448*4,(y+1)*448*4)))
  }
}
renameSync(dest,path)
const note={time:new Date().toISOString(),run_id:run.id,sources,ms,checks,size:[448,248],
  artifact:{path:relative(root,path),...await fingerprint(path)},verified_rgba:'exact',
  code:{extract:await hash(import.meta.filename),draw:await hash(draw)}}
writeFileSync(log,JSON.stringify(note,null,2)+'\n',{flag:'wx'})
console.log(note.artifact)
