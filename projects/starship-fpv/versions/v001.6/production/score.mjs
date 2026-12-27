import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import path from 'node:path';
import {hash} from '../../../../../scripts/files.mjs';

// Music and engine remain provenance references. Extract the requested time
// interval from the existing mix so the comparison keeps the same balance.
export const engine = 'sources/references/flight16-double-catch.mp4';
export const music = 'sources/audio/BV1bdzEBNEQg-v001.m4a';
export const musicSha256 = '62b3090cc7fd497a973ff4b91f47aa52a8b0f25cdd463ddd79e53015d2a1aea6';
export const audio = 'sources/audio/score-v004.m4a';
export const master = 'sources/audio/score-v003.m4a';
export const masterSha256 = 'e1509bab79059d2e62e42146aa99b266620771e5e9b9ba904dcde6f281392da5';
export const mix = {
  source_range_seconds: [18, 20], music_range_seconds: [0, 2],
  sample_rate: 48000, source_in_sample: 864000, source_out_sample_exclusive: 960000,
  playback_rate: 1, aac_kbps: 320
};

if (process.argv[1] && path.resolve(process.argv[1]) === import.meta.filename) {
  const cwd = path.resolve(import.meta.dirname, '../../..');
  const probe = file => JSON.parse(execFileSync('ffprobe', ['-v', 'error', '-select_streams', 'a:0',
    '-show_streams', '-of', 'json', file], {cwd})).streams[0];
  assert.equal(await hash(path.join(cwd, master)), masterSha256);
  const input = probe(master);
  const {sample_rate: rate, source_in_sample: start, source_out_sample_exclusive: end} = mix;
  assert.equal(Number(input.sample_rate), rate);
  assert.equal(input.channels, 2);
  assert.deepEqual([start / rate, end / rate], mix.source_range_seconds);

  // Neither boundary lies on an AAC packet. Decode from the beginning to
  // account for priming, trim on the PCM sample clock and reset PTS to zero.
  execFileSync('ffmpeg', ['-nostdin', '-v', 'error', '-xerror', '-n', '-i', master, '-map', '0:a:0',
    '-af', 'atrim=start_sample=' + start + ':end_sample=' + end + ',asetpts=N/SR/TB',
    '-map_metadata', '-1', '-map_chapters', '-1', '-c:a', 'aac', '-profile:a', 'aac_low',
    '-b:a', mix.aac_kbps + 'k', '-ar', String(rate), '-ac', '2', '-movflags', '+faststart', audio],
  {cwd, stdio: 'inherit'});

  const out = probe(audio);
  assert.deepEqual([out.codec_name, out.profile, out.channels, out.sample_rate], ['aac', 'LC', 2, String(rate)]);
  assert.deepEqual([out.start_pts, out.time_base, out.duration_ts], [0, '1/' + rate, end - start]);
}
