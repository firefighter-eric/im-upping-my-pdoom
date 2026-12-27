// Allow the end of the sung phrase to decay into a short stereo space.
// The last chord drives eight damped, mutually coupled delay lines.
export const release={
  send_from_s:48.20,send_full_s:48.80,dry_end_s:49.14,dry_fade_s:.22,
  decay_seconds:2.60,wet:.62,cutoff_hz:5500,bass_rolloff_hz:116,
  lines_samples:[1471,1613,1823,2029,2207,2459,2729,3041],end_fade_s:.23
}
export function finish(samples,rate,cfg=release){
  const rise=x=>.5-.5*Math.cos(Math.PI*Math.max(0,Math.min(1,x)))
  const damp=1-Math.exp(-2*Math.PI*cfg.cutoff_hz/rate)
  const roll=1-Math.exp(-2*Math.PI*cfg.bass_rolloff_hz/rate)
  const lines=cfg.lines_samples.map(n=>({out:0,signal:new Float64Array(n),pos:0,
    gain:Math.pow(.001,n/(cfg.decay_seconds*rate))}))
  const end=samples.length/2
  let loL=0,loR=0
  for(let i=Math.floor(cfg.send_from_s*rate);i<end;i++){
    const time=i/rate,send=rise((time-cfg.send_from_s)/(cfg.send_full_s-cfg.send_from_s))
    const dry=rise((cfg.dry_end_s-time)/cfg.dry_fade_s)
    const tail=rise((end-i)/(rate*cfg.end_fade_s))
    const l=samples[2*i]*dry,r=samples[2*i+1]*dry
    loL+=roll*(l-loL)
    loR+=roll*(r-loR)
    let mix=0,L=0,R=0
    for(let j=0;j<lines.length;j++){
      const d=lines[j]
      d.out+=damp*(d.signal[d.pos]-d.out)
      mix+=d.out
      L+=(j&2?-1:1)*d.out
      R+=(j&4?-1:1)*d.out
    }
    // Orthogonal Householder reflection keeps the feedback gain bounded.
    for(let j=0;j<lines.length;j++){
      const d=lines[j],feed=(j&1?r-loR:l-loL)*send*.5*(j===0||j===3||j===4||j===6?-1:1)
      d.signal[d.pos]=feed+d.gain*(d.out-.25*mix)
      d.pos=(d.pos+1)%d.signal.length
    }
    samples[2*i]=(l+cfg.wet*.35355339*L)*tail
    samples[2*i+1]=(r+cfg.wet*.35355339*R)*tail
  }
  return samples
}
