import {readFileSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
import {regions,sourceFrames} from './score.mjs'
const runs=resolve(import.meta.dirname,'../runs')
export function timing(file,warm){
  const [keys,...rows]=readFileSync(file,'utf8').trim().split(/\r?\n/)
  assert.equal(keys,'source_frame,warmup,gpu_ms,wall_ms')
  const all=rows.map((s,i)=>{
    const [frame,warmup,gpu,wall]=s.split(',').map(Number)
    const n=Math.floor(i/(120+warm)),pos=i%(120+warm)-warm
    assert(frame===regions[n][0]+pos && warmup===Number(pos<0))
    assert(gpu>0 && wall>0 && wall>=gpu-.1)
    return {frame,warmup,gpu,wall}
  })
  const values=all.filter(r=>r.warmup===0)
  assert.deepEqual(values.map(r=>r.frame),sourceFrames)
  const stats=(seq,key)=>{
    const a=seq.map(r=>r[key]).sort((x,y)=>x-y)
    const sum=a.reduce((x,y)=>x+y,0)
    return {total_s:sum/1000,mean_ms:sum/a.length,fps:a.length*1000/sum,
      median_ms:(a[a.length/2-1]+a[a.length/2])/2,p95_ms:a[Math.ceil(.95*a.length)-1],worst_ms:a.at(-1),
      within_60Hz:a.filter(t=>t<=1000/60).length,within_30Hz:a.filter(t=>t<=1000/30).length}
  }
  const groups=[...regions.map(([a,b])=>values.filter(v=>v.frame>=a && v.frame<b)),values]
  return groups.map((g,i)=>({frames:g.length,source:regions[i]||'combined',gpu:stats(g,'gpu'),wall:stats(g,'wall')}))
}
export function comparison(fast=false){
  const a=timing(join(runs,'reference-times.csv'),1)
  const b=timing(join(runs,fast?'speed-times.csv':'hybrid-times.csv'),16)
  const [header,...rows]=readFileSync(join(runs,fast?'throughput-speed.csv':'throughput.csv'),'utf8').trim().split(/\r?\n/)
  assert.equal(header,'trial,first,frames,elapsed_ms,gpu_ms,fps')
  const trials=rows.map(s=>{
    const [number,first,frames,ms,gpu,fps]=s.split(',').map(Number)
    assert(frames===120 && ms>0 && gpu>0 && Math.abs(fps-120000/ms)<.0001)
    return {number,first,ms,gpu,fps}
  })
  assert.equal(trials.length,9)
  for(const [f] of regions)for(let n=1;n<=3;n++)
    assert.equal(trials.filter(t=>t.first===f && t.number===n).length,1)
  return a.map((before,i)=>{
    const after=b[i],t=trials.filter(t=>i===3 || t.first===regions[i][0])
    return {before,after,speedup:before.wall.mean_ms/after.wall.mean_ms,
      gpu_speedup:before.gpu.mean_ms/after.gpu.mean_ms,
      throughput_fps:120000*t.length/t.reduce((s,r)=>s+r.ms,0),
      independent_fps:[1,2,3].map(n=>t.filter(v=>v.number===n)).map(samples=>
        120000*samples.length/samples.reduce((s,r)=>s+r.ms,0))}
  })
}
if(process.argv[1]===fileURLToPath(import.meta.url))console.log(JSON.stringify(comparison(),null,2))
