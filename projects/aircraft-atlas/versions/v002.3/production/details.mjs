// Extra views are rendered from geometry by the two engines. No upscaling.
import fs from 'node:fs'
import path from 'node:path'
import {build} from './lens.mjs'
import {cache} from './rig.mjs'
const root=path.resolve(import.meta.dirname,'..')
const story=JSON.parse(fs.readFileSync(root+'/data/storyboard.json'))
const view=(id,label,from,focus,width,a,b,light,duration=90,zoom=1,bank=0)=>{
 const chapter=id-1
 const key=([az,el],w)=>[az,el,w,...focus,0,0,bank,0]
 return {id,chapter,desc:label,study:true,silent:true,from,to:from+duration,entry:from,exit:from+duration,
    focal:2.37,light,menu:[label,id===2?'C919':'F-35B'],directory:story.shots[0].directory,
    cam:key(a,width),end:key(b,width*zoom)}
}
const targets=[
 view(2,'驾驶舱风挡',456,[.62,4.47,17.49],6.77,[33,9],[61,10],1.15,108,.92),
 view(2,'发动机唇口',337,[6.13,1.87,6.3],6.82,[12,0],[42,5],1.35,90,.94),
 view(2,'翼尖航行灯',458,[16.29,4.39,-1.63],1.13,[65,13],[99,24],1.15,63,.83),
 view(12,'座舱盖',1743,[-.14,2.96,4.80],6.23,[-57,13],[-96,11],-.68,108,1.04),
 view(12,'尾喷口',1803,[-.2,2.03,-6.39],4.03,[-132,12],[-171,4],-1.72,90,.9),
 view(12,'翼尖航行灯',1803,[-5.25,2.26,-2.77],1.04,[-54,12],[-102,28],-.95,63,.72)
]
build(targets,'study')
const file=cache+'/study.json'
const shots=JSON.parse(fs.readFileSync(file))
for(const f of new Set(['study.json',...shots.flatMap(s=>[s.motion,s.motion+'.air',s.meshes[0]+'.pack'])])){
 const dst=cache+'/baseline/'+f
 if(!fs.existsSync(dst))fs.symlinkSync('../'+f,dst)
}
