import {duration,takeoff,events,bpm} from './timeline.mjs'

export const engine='sources/references/flight16-double-catch.mp4'
export const music='sources/audio/BV1bdzEBNEQg-v001.m4a'
export const audio='sources/audio/score-v008.m4a'
export const musicSha256='62b3090cc7fd497a973ff4b91f47aa52a8b0f25cdd463ddd79e53015d2a1aea6'
export const mix={
  music_range_seconds:[takeoff,duration], source_in_sample:2190, onset_ramp_samples:192,
  music_gain:.60, opening_gain:.74, opening_fade_s:[4.77,5.29],
  engine_gain:.036, highpass_hz:26, under_music_lowpass_hz:1250,
  under_music_eq:{hz:120,q:1.1,gain_db:-3.5},
  engine_loop_seconds:30, crossfade_seconds:1.25,
  // Each flyby has a different approach and departure. The two fast tails
  // follow the engine cutoffs at the rails, leaving the music uncompressed.
  passes:[
    {start:5.13,peak:8.12,end:10.16,level:.149},
    {start:10.16,peak:11.88,end:15.99,level:.157},
    {start:18.30,peak:21.28,end:22.65,level:.12},
    {start:22.79,peak:25.22,end:26.36,level:.166},
    {start:36.38,peak:39.92,end:42.21,level:.102},
    {start:42.75,peak:46.02,end:47.30,level:.15}
  ],
  bed_fade_s:[46.69,47.47], fade_out_seconds:.39, sample_rate:48000,aac_kbps:320,
  bpm, events, release:'original phrase and decay'
}

// The source has a natural cadence after 100 beats. Keep its original
// stereo field through the last attack. Only the quiet end tapers to zero.
export function filters() {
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
      ',afade=t=out:curve=hsin:ss='+Math.round((duration-mix.fade_out_seconds)*hz)+':ns='+Math.round(mix.fade_out_seconds*hz)+'[score]'
  ].join(';')
}
