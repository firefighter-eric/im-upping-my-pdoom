import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import path from 'node:path';
import {hash} from '../../../../../scripts/files.mjs';

// All file names are project-relative. Run once from the CLI, never when imported.
export const engine = 'sources/audio/inside.m4a';
export const music = 'sources/audio/BV1afxp6HE79-v001.m4a';
export const audio = 'sources/audio/score-v001.m4a';
export const musicSha256 = 'e84745465a72924ca600f39da1b1dee7adf1ad80e5ac5c88aca8604c4c877448';
export const mix = {
  music_range_seconds: [0, 24], music_gain: 0.58, engine_gain: 0.065,
  passes: [
    {start: 5.8, end: 10, peak_gain: 0.145},
    {start: 12, end: 16, peak_gain: 0.155},
    {start: 19, end: 21, peak_gain: 0.14}
  ],
  fade_out_seconds: 1, sample_rate: 48000, aac_kbps: 256
};

if (process.argv[1] && path.resolve(process.argv[1]) === import.meta.filename) {
  const cwd = path.resolve(import.meta.dirname, '../../..');
  assert.equal(await hash(path.join(cwd, music)), musicSha256);
  assert.equal(await hash(path.join(cwd, engine)), '01a7bebf1830caadc9fd1d6ee8e9c468544cd0b3b77d5b5a2123bf13ebc1d643');

  // Raised cosines keep the gain and slope continuous at both ends of each flyby.
  const duration = mix.music_range_seconds[1];
  const env = [mix.engine_gain, ...mix.passes.map(({start, end, peak_gain}) =>
    '(' + peak_gain + '-' + mix.engine_gain + ')*sin(PI*clip((t-' + start + ')/(' + end + '-' + start + '),0,1))^2'
  )].join('+');
  const cut = 'aresample=' + mix.sample_rate + ',atrim=end_sample=' + duration * mix.sample_rate + ',asetpts=PTS-STARTPTS';
  const filters = [
    '[0:a:0]' + cut + ',volume=' + mix.music_gain + '[music]',
    '[1:a:0]' + cut + ",aeval='val(0)*(" + env + ")|val(1)*(" + env + ")':c=stereo[engine]",
    '[music][engine]amix=inputs=2:duration=first:normalize=0,afade=t=out:curve=hsin:st=' +
      (duration - mix.fade_out_seconds) + ':d=' + mix.fade_out_seconds + '[score]'
  ].join(';');
  execFileSync('ffmpeg', ['-nostdin', '-v', 'error', '-xerror', '-n', '-i', music, '-i', engine,
    '-filter_complex', filters, '-map', '[score]', '-map_metadata', '-1', '-map_chapters', '-1',
    '-c:a', 'aac', '-profile:a', 'aac_low', '-b:a', mix.aac_kbps + 'k', '-ar', String(mix.sample_rate),
    '-ac', '2', '-movflags', '+faststart', audio], {cwd, stdio: 'inherit'});
}
