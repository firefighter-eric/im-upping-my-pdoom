import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import path from 'node:path'
import {hash} from '../../../../../scripts/files.mjs'

export const engine='sources/references/flight16-double-catch.mp4'
export const music='sources/audio/BV1bdzEBNEQg-v001.m4a'
export const audio='sources/audio/score-v006.m4a'
export const musicSha256='62b3090cc7fd497a973ff4b91f47aa52a8b0f25cdd463ddd79e53015d2a1aea6'
export const mix={
  music_range_seconds:[3,50], source_in_sample:2190, onset_ramp_samples:192,
  music_gain:.60, opening_gain:.74, opening_fade_s:[2.79,3.28],
  engine_gain:.043, highpass_hz:26, under_music_lowpass_hz:1250,
  under_music_eq:{hz:120,q:1.1,gain_db:-3.5},
  engine_loop_seconds:30, crossfade_seconds:1.25,
  // Each flyby has a different approach and departure. The two fast tails
  // follow the engine cutoffs at the rails, leaving the music uncompressed.
  passes:[
    {start:3.15,peak:5.94,end:8.45,level:.142},
    {start:8.6,peak:10.42,end:12.65,level:.10},
    {start:15.66,peak:18.08,end:19.75,level:.119},
    {start:19.82,peak:22.43,end:23.27,level:.159},
    {start:32.75,peak:35.97,end:38.62,level:.116},
    {start:39.32,peak:42.31,end:43.13,level:.158}
  ],
  bed_fade_s:[42.83,43.5], fade_out_seconds:1.18, sample_rate:48000,aac_kbps:320
}

export function filters(fade=true) {
  const [enter,duration]=mix.music_range_seconds,hz=mix.sample_rate,source=mix.source_in_sample
  const start=enter*hz,end=source+(duration-enter)*hz
  const ramp=(a,b)=>'(.5-.5*cos(PI*clip((t-'+a+')/'+(b-a)+',0,1)))'
  const dry='('+mix.opening_gain+'*(1-'+ramp(...mix.opening_fade_s)+'))'
  const env=[mix.engine_gain,...mix.passes.map(p=>
    '('+(p.level-mix.engine_gain)+')*'+ramp(p.start,p.peak)+'*(1-'+ramp(p.peak,p.end)+')')].join('+')
  const bed='('+env+')*'+ramp(...mix.opening_fade_s)+'*(1-'+ramp(...mix.bed_fade_s)+')'
  const apply=g=>"aeval='val(0)*("+g+")|val(1)*("+g+")':c=stereo"
  const eq=mix.under_music_eq
  return [
    '[0:a:0]aresample='+hz+',atrim=start_sample='+source+':end_sample='+end+
      ',asetpts=N/SR/TB,afade=t=in:ns='+mix.onset_ramp_samples+',volume='+mix.music_gain+
      ',adelay='+start+'S:all=1,asetpts=N/SR/TB[music]',
    '[1:a:0]aresample='+hz+',atrim=end_sample='+hz*mix.engine_loop_seconds+',asetpts=N/SR/TB,asplit=2[first][second]',
    '[first][second]acrossfade=ns='+hz*mix.crossfade_seconds+':c1=qsin:c2=qsin,atrim=end_sample='+
      duration*hz+',asetpts=N/SR/TB,highpass=f='+mix.highpass_hz+',asplit=2[dry][pass]',
    '[dry]'+apply(dry)+'[launch]',
    '[pass]lowpass=f='+mix.under_music_lowpass_hz+',equalizer=f='+eq.hz+':width_type=q:w='+eq.q+
      ':g='+eq.gain_db+','+apply(bed)+'[amb]',
    '[launch][amb]amix=inputs=2:duration=first:normalize=0,asetpts=N/SR/TB[foley]',
    '[music][foley]amix=inputs=2:duration=first:normalize=0,asetpts=N/SR/TB'+
      (fade?',afade=t=out:curve=hsin:st='+(duration-mix.fade_out_seconds)+':d='+mix.fade_out_seconds:'')+'[score]'
  ].join(';')
}
if(process.argv[1]&&path.resolve(process.argv[1])===import.meta.filename) {
  const cwd=path.resolve(import.meta.dirname,'../../..')
  assert.equal(await hash(path.join(cwd,music)),musicSha256)
  assert.equal(await hash(path.join(cwd,engine)),'ab1bfcd06c8659a86965fdc9f5fd1cae9be7ca302e0136108c2cc058d3446112')
  execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-n','-i',music,'-i',engine,'-filter_complex',filters(),
    '-map','[score]','-map_metadata','-1','-map_chapters','-1','-c:a','aac','-profile:a','aac_low',
    '-b:a',mix.aac_kbps+'k','-ar',String(mix.sample_rate),'-ac','2','-movflags','+faststart',audio],{cwd,stdio:'inherit'})
}
