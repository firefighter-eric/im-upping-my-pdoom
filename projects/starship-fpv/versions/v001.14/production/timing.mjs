import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {frames} from './timeline.mjs'
import {preroll} from './score.mjs'

// [first frame inclusive, active subject, number of physical actors in the scene]
const transitions=[[0,41,37],[53,41,36],[288,41,35],[358,41,1],[985,42,1],[1932,44,1],[2810,44,2]]
function stats(rows) {
  const sorted=rows.slice().sort((a,b)=>a-b)
  const mean=sorted.reduce((a,b)=>a+b,0)/rows.length
  return {mean_ms:mean,median_ms:sorted[Math.floor(rows.length/2)],
    p95_ms:sorted[Math.ceil(rows.length*.95)-1],max_ms:sorted.at(-1),effective_fps:1000/mean}
}
export function timing(file) {
  const [header,...rows]=readFileSync(file,'utf8').trim().split(/\r?\n/)
  assert.equal(header,'frame,warmup,focus,vehicles,gpu_ms,wall_ms')
  assert.equal(rows.length,frames+preroll)
  const all=rows.map((s,i)=>{
    const values=s.split(',').map(Number)
    assert.equal(values.length,6)
    assert(values.every(Number.isFinite))
    const [frame,warm,focus,vehicles,gpu,wall]=values
    assert.equal(frame,i-preroll)
    assert.equal(warm,Number(frame<0))
    const expected=transitions.findLast(([from])=>from<=Math.max(0,frame))
    assert.deepEqual([focus,vehicles],expected.slice(1))
    assert(gpu>0 && wall>0)
    return {frame,gpu,wall}
  })
  const active=all.slice(preroll)
  return {frames:active.length,preroll,transitions,gpu:stats(active.map(r=>r.gpu)),
    render_and_readback:stats(active.map(r=>r.wall)),
    phases:[0,300,985,1552,1932,2804,3305,frames].slice(0,-1).map((from,i,a)=>{
      const until=a[i+1]??frames
      return {from,until,gpu:stats(active.slice(from,until).map(r=>r.gpu))}
    })}
}
