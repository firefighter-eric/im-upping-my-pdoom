import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import path from 'node:path';
import {hash} from '../../../../../scripts/files.mjs';

// All file names are project-relative. Run once from the CLI, never when imported.
export const engine = 'sources/references/flight16-double-catch.mp4';
export const music = 'sources/audio/BV1bdzEBNEQg-v001.m4a';
export const audio = 'sources/audio/score-v003.m4a';
export const musicSha256 = '62b3090cc7fd497a973ff4b91f47aa52a8b0f25cdd463ddd79e53015d2a1aea6';
export const mix = {
  music_range_seconds: [3, 46], source_in_sample: 2190, onset_ramp_samples: 192,
  music_gain: 0.60, engine_gain: 0.070, opening_gain: 0.67, duck_seconds: 0.58,
  engine_loop_seconds: 30, crossfade_seconds: 1.25, crossfade_curve: 'qsin',
  engine_lowpass_hz: 560,
  passes: [
    {start: 6, end: 12.5, peak_gain: 0.145},
    {start: 15.83, end: 22.33, peak_gain: 0.155},
    {start: 25.67, end: 32.17, peak_gain: 0.087},
    {start: 35.5, end: 42, peak_gain: 0.15}
  ],
  fade_out_seconds: 1.3, sample_rate: 48000, aac_kbps: 256
};

if (process.argv[1] && path.resolve(process.argv[1]) === import.meta.filename) {
  const cwd = path.resolve(import.meta.dirname, '../../..');
  assert.equal(await hash(path.join(cwd, music)), musicSha256);
  assert.equal(await hash(path.join(cwd, engine)), 'ab1bfcd06c8659a86965fdc9f5fd1cae9be7ca302e0136108c2cc058d3446112');

  // Raised cosines keep the gain and slope continuous at both ends of each flyby.
  const duration = mix.music_range_seconds[1];
  const cue = mix.music_range_seconds[0];
  const start = cue * mix.sample_rate;
  const end = mix.source_in_sample + (duration - cue) * mix.sample_rate;
  // Only launch ambience during the establishing shot. Duck it under the first downbeat.
  const opening = '(' + mix.opening_gain + '-' + mix.engine_gain + ')*cos(PI*0.5*clip((t-' +
    (cue - mix.duck_seconds * 0.75) + ')/' + mix.duck_seconds + ',0,1))^2';
  const env = [mix.engine_gain, opening, ...mix.passes.map(({start, end, peak_gain}) =>
    '(' + peak_gain + '-' + mix.engine_gain + ')*sin(PI*clip((t-' + start + ')/(' + end + '-' + start + '),0,1))^2'
  )].join('+');
  const cut = seconds => 'aresample=' + mix.sample_rate + ',atrim=end_sample=' + seconds * mix.sample_rate + ',asetpts=N/SR/TB';
  const filters = [
    '[0:a:0]aresample=' + mix.sample_rate + ',atrim=start_sample=' + mix.source_in_sample +
      ':end_sample=' + end + ',asetpts=N/SR/TB,afade=t=in:ns=' + mix.onset_ramp_samples +
      ',volume=' + mix.music_gain + ',adelay=' + start + 'S:all=1,asetpts=N/SR/TB[music]',
    '[1:a:0]' + cut(mix.engine_loop_seconds) + ',asplit=2[first][second]',
    '[first][second]acrossfade=ns=' + mix.sample_rate * mix.crossfade_seconds +
      ':c1=' + mix.crossfade_curve + ':c2=' + mix.crossfade_curve + ',' + cut(duration) +
      ',lowpass=f=' + mix.engine_lowpass_hz + ",aeval='val(0)*(" + env + ")|val(1)*(" + env + ")':c=stereo[engine]",
    '[music][engine]amix=inputs=2:duration=first:normalize=0,asetpts=N/SR/TB,afade=t=out:curve=hsin:st=' +
      (duration - mix.fade_out_seconds) + ':d=' + mix.fade_out_seconds + '[score]'
  ].join(';');
  execFileSync('ffmpeg', ['-nostdin', '-v', 'error', '-xerror', '-n', '-i', music, '-i', engine,
    '-filter_complex', filters, '-map', '[score]', '-map_metadata', '-1', '-map_chapters', '-1',
    '-c:a', 'aac', '-profile:a', 'aac_low', '-b:a', mix.aac_kbps + 'k', '-ar', String(mix.sample_rate),
    '-ac', '2', '-movflags', '+faststart', audio], {cwd, stdio: 'inherit'});
}
