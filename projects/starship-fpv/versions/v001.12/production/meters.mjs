// Measure decoded signals and compare AAC packet payloads separately.
import {readFileSync} from 'node:fs'
import {execFileSync,spawnSync} from 'node:child_process'
import {resolve} from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {sourceAudio} from '../../../../../scripts/media.mjs'
import {mix,music,engine} from './score.mjs'
import {base} from './spatial.mjs'

export function meters(file,source,manifest,verify=false){
const hz=mix.sample_rate,songIn=mix.source_in_sample
  const [musicIn,duration]=mix.music_range_seconds
  const sha=path=>createHash('sha256').update(readFileSync(path)).digest('hex')
  const get=(path,fx='anull')=>{
   const b=execFileSync('ffmpeg',['-nostdin','-v','error','-xerror','-i',path,'-map','0:a:0','-af',fx,
     '-t',String(duration),'-ar',String(hz),'-ac','1','-f','f32le','-'],{maxBuffer:16e6})
   return new Float32Array(b.buffer,b.byteOffset,b.length/4)
  }
  const dB=x=>10*Math.log10(Math.max(1e-14,x))
  const f=(x,n=6)=>Number(x.toFixed(n))
  function rms(input,t,w) {
   let k=Math.round(t*hz),n=Math.round(w*hz),power=0
   assert(k>=0&&k+n<=input.length)
   for(let i=k;i<k+n;i++)power+=input[i]**2
   return f(dB(power/n),3)
  }
  const corr=(s,si,t,ti,n)=>{
   let st=0,ss=0,tt=0
   for(let i=0;i<n;i++){let a=s[si+i],b=t[ti+i];st+=a*b;ss+=a*a;tt+=b*b}
   return st/Math.sqrt(ss*tt)
  }
  const best=(s,si,t,ti,length,lag)=>{
   let r=-1,offset=0
   for(let k=-lag;k<=lag;k++){
     const v=corr(s,si,t,ti+k,length)
     if(v>r){r=v;offset=k}
   }
   return {correlation:f(r),offset_samples:offset}
  }
  const high='highpass=f=3100'
  const song=resolve(base,music),origin=resolve(base,engine)
  assert.equal(sha(song),manifest.inputs.music.sha256)
  assert.equal(sha(source),manifest.inputs.audio.sha256)
  assert.equal(sha(origin),manifest.inputs.reference.sha256)
  const reference=sourceAudio(source,manifest.settings)
  const delivery=sourceAudio(file,manifest.settings)
  assert.deepEqual(reference,delivery)
  const actual=get(file),raw=get(song),opening=get(origin,'highpass=f='+mix.highpass_hz)
  const signal=get(file,high),kick=get(song,high)
  assert.equal(actual.length,Math.round(hz*duration))
  const r0=f(corr(opening,0,actual,0,Math.round(4.72*hz)))
  assert(r0>.996)
  const attacks=mix.events.map(e=>{
   const k=Math.round(e.time_s*hz)
   const {correlation,offset_samples}=best(kick,songIn,signal,k,648,580)
   assert(Math.abs(offset_samples)<=4 && correlation>.50)
   const actual=(k+offset_samples)/hz
   const delta_ms=f(1000*(e.frame/manifest.settings.fps-actual),4)
   assert(Math.abs(delta_ms)<500/manifest.settings.fps)
   return {name:e.name,beats:e.beats_after_entry,frame:e.frame,grid_s:f(e.time_s),match_s:f(actual),
     reference_offset_samples:offset_samples,correlation,picture_minus_audio_ms:delta_ms}
  })
  const windows=[5,6.35,8.16,11.67,16.18,18.60,21.79,22.03,23.88,25.38,32.3,39.3,40.98,42.45,42.8,44.4,46.15,48.5,53.32,56.86].map(start=>{
   const base=Math.round(hz*start)
   const result=best(raw,base-musicIn*hz+songIn,actual,base,Math.round(.57*hz),70)
   assert(Math.abs(result.offset_samples)<=3)
   return {start_s:start,...result}
  })
  const before=corr(raw,songIn,actual,0+Math.round((musicIn-.51)*hz),Math.round(.41*hz))
  const post=f(corr(raw,songIn+Math.round((47.6-musicIn)*hz),actual,Math.round(47.6*hz),Math.round(9.89*hz)))
  assert(post>.99)
  const release=[57.1,57.2,57.3,57.4,57.5,57.6,57.7,57.8].map(start=>({start_s:start,dbfs:rms(actual,start,.10)}))
  const last=rms(actual,duration-.015,.015)
  assert(last< -68)
  assert(release[2].dbfs-release.at(-1).dbfs>40)
  const meters=spawnSync('ffmpeg',['-nostdin','-hide_banner','-i',file,'-map','0:a:0','-af','ebur128=peak=true',
   '-f','null','-'],{encoding:'utf8',stdio:['ignore','pipe','pipe'],maxBuffer:2e6})
  assert.equal(meters.status,0)
  const summary=meters.stderr.split('Summary:').at(-1)
  const loudness={integrated_lufs:+summary.match(/I:\s+(-?[0-9.]+) LUFS/)[1],true_peak_dbtp:+summary.match(/Peak:\s+(-?[0-9.]+) dBFS/)[1]}
  assert(loudness.true_peak_dbtp< -1.0)
  const report={loudness,version:manifest.version,created_at:new Date().toISOString(),
   generation_id:manifest.variants[0].generation_id,verified_movie:verify,file_sha256:sha(file),audio_sha256:sha(source),music_sha256:sha(song),
   rumble_sha256:sha(origin),sample_rate:hz,analyzed_mono_samples:actual.length,audio_stream:delivery,
   opening_rumble:{analyzed_s:[0,4.72],normalized_correlation:r0,highpass_hz:mix.highpass_hz},
   onset_reference:{source_in_sample:songIn,delay_samples:musicIn*hz,bpm:mix.bpm,pre_music_cross_correlation:f(before)},
   method:'Normalized cross-correlation against the first 13.5 ms of the source attack above 3.1 kHz. Search +/-580 samples around each scheduled beat. The music windows use full-band correlation over 570 ms, +/-70 samples. Offsets measure timing relative to the selected recording.',
   attacks,windows,post_capture_music_correlation:post,tail_100ms:release,tail_15ms_dbfs:last}
  return report
}
