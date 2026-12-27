import {writeFileSync} from 'node:fs'
import {join} from 'node:path'
import * as track from './trajectory.mjs'
import {fps,frames,takeoff,phaseFrame,phase,timeFor} from './timeline.mjs'

export {fps,frames,takeoff}
export const exposureSamples=7
export const isolateAt=timeFor(track.isolateAt),revealAt=timeFor(track.revealAt)
export const swaps=track.swaps.map(timeFor)
export const orbits=track.orbits.map(o=>({...o,start:timeFor(o.start),end:timeFor(o.end)}))
export const catches=track.catches.map(o=>({...o,t:timeFor(o.t)}))
export const armOpen=t=>track.armOpen(phase(t))
export const shipArmOpen=t=>track.shipArmOpen(phase(t))
export const fleet=t=>track.fleet(phase(t))
export const camera=(t,ships)=>track.camera(phase(t),ships)
export const visible=(t,paths)=>track.visible(phase(t),paths)
export const cue=frame=>track.cue(phaseFrame(frame))
export const sampleFrame=(i,j)=>i+((j+.5)/exposureSamples-.5)*.42
export function writeCues(folder){
  const out=new Float32Array(frames*exposureSamples*820)
  for(let i=0;i<frames;i++)for(let j=0;j<exposureSamples;j++)
    out.set(cue(sampleFrame(i,j)),820*(exposureSamples*i+j))
  if(!out.every(Number.isFinite))throw Error('Bad coordinate')
  writeFileSync(join(folder,'cues.bin'),Buffer.from(out.buffer))
}
