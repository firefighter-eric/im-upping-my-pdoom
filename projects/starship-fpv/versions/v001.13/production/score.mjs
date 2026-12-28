// Exact excerpt boundaries in the 60 Hz editorial timeline. All intervals are half-open.
export const regions=[[1260,1380],[2430,2550],[2700,2820]]
export const sourceFrames=regions.flatMap(([a,b])=>Array.from({length:b-a},(_,i)=>a+i))
export const audio='sources/audio/metal-ab-v001.m4a'
export const audioID='STARSHIP_FPV_AUDIO_V012'
export const mix={
  sample_rate:48000,channels:2,aac_kbps:320,duration_seconds:6,
  samples_per_frame:800,source_frames:regions,edge_in_samples:[576,288,288],
  edge_out_samples:[288,288,4800],respeed:1
}
export const sourceMix='sources/audio/score-v009.m4a'
export const sourceHash='39dfb1a492d896882110dd0126d7728b40b8feda836461b23a13f887efc1d32e'
export const referenceHash='802fe9ab9ee58cfc70e3d58a7e63efddd607d0f201916bdf493feaf4348b8f62'
export const visualHash='cb34e8a64f18f6dfb3c76f6a7ea4fba1d7cb5e84c842d1f72c4a4952e974a018'
