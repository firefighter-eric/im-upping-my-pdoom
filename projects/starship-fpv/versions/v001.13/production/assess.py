"""Verify complete pair timing, compression, per-shot error and temporal changes.
Inputs are decoded directly from the local deliveries. No external weights."""
import csv
import hashlib
import json
import subprocess as sp
from datetime import datetime, timezone
from pathlib import Path

import numpy as np

here = Path(__file__).resolve().parents[1]
workspace = here.parents[3]
reports = here / 'runs'
cache = workspace / '.cache' / 'starship-fpv' / 'v001.13' / 'inspection'
cache.mkdir(parents=True, exist_ok=True)
pair = json.loads((reports / 'compare.json').read_text())
old_root = here.parent / 'v001.12'
old = old_root / json.loads((old_root / 'manifest.json').read_text())['variants'][0]['output']['path']
renders = json.loads((reports / (pair['run'] + '.json')).read_text())['outputs']
new = here / renders[0]['path']
speed = here / renders[1]['path']
side = here / pair['output']['path']
indices = pair['left']['source_frames']
assert indices == [j + first for first in (1260, 2430, 2700) for j in range(120)]
mask = "select='between(n,1260,1379)+between(n,2430,2549)+between(n,2700,2819)',setpts=N/(60*TB)"
base = ['ffmpeg', '-nostdin', '-v', 'error', '-xerror']
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
audio = here.parents[1] / 'sources' / 'audio' / 'metal-ab-v001.m4a'
master = audio.with_name('score-v009.m4a')
assert sha(old) == pair['left']['sha256']
assert sha(new) == pair['right']['sha256']
assert renders[1]['variant'] == 'speed' and sha(speed) == renders[1]['sha256']
assert sha(side) == pair['output']['sha256']


def check_streams(src, width, height):
    stream = json.loads(sp.check_output(['ffprobe', '-v', 'error', '-show_streams',
                                         '-of', 'json', src]))['streams']
    v, a = stream
    assert (v['width'], v['height'], v['nb_frames'], v['avg_frame_rate']) == (width, height, '360', '60/1')
    assert [v['color_range'], v['color_space'], v['color_transfer'], v['color_primaries']] == ['tv'] + ['bt709'] * 3
    assert (a['codec_name'], a['sample_rate'], a['channels']) == ('aac', '48000', 2)
    assert float(a['duration']) == float(v['duration']) == 6.0
    assert float(v['start_time']) == float(a['start_time']) == 0.0
    pts = json.loads(sp.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v',
                                      '-show_frames', '-show_entries', 'frame=pts_time', '-of', 'json', src]))
    times = np.array([float(p['pts_time']) for p in pts['frames']])
    assert len(times) == 360 and np.abs(times - np.arange(360)/60).max() < 1e-6
    return {'size': [width, height], 'frames': len(times), 'fps': 60, 'uniform_pts': True,
            'color': 'BT.709 limited', 'audio': 'AAC-LC stereo 48000 Hz', 'duration_seconds': 6.0}


def luma(src, width, height, vf='null'):
    return sp.Popen(base + ['-i', str(src), '-an', '-vf', vf + ',extractplanes=y',
                             '-fps_mode', 'passthrough', '-pix_fmt', 'gray', '-f', 'rawvideo', '-'],
                    stdout=sp.PIPE, bufsize=width*height*2)


def read(proc, width=720, height=1280):
    data = proc.stdout.read(width*height)
    if len(data) != width*height:
        raise RuntimeError('Video ended prematurely')
    return np.frombuffer(data, np.uint8).reshape(height, width).astype(np.int16)


def measure(name, a, b, vf_a, vf_b='null'):
    # FFmpeg compares the encoded YUV planes, not resized display captures.
    log = cache / (name + '.tsv')
    graph = ('[0:v]' + vf_a + '[a];[1:v]' + vf_b + '[b];[a][b]ssim=stats_file='
             + log.name + ':shortest=1')
    sp.run(base + ['-i', a, '-i', b, '-filter_complex', graph, '-an',
                   '-f', 'null', '-'], cwd=cache, check=True)
    rows = [dict(entry.split(':', 1) for entry in row.split() if ':' in entry)
            for row in log.read_text().splitlines()]
    assert len(rows) == 360
    return np.asarray([float(row['Y']) for row in rows])


def stereo(src):
    return np.frombuffer(sp.check_output(base + ['-i', src, '-vn', '-f', 'f32le', '-']),
                         dtype=np.float32).reshape(-1, 2)


def stats(seq):
    a = np.asarray(seq, dtype=float)
    return dict(mean=float(a.mean()), minimum=float(a.min()), p95=float(np.percentile(a, 95)), maximum=float(a.max()))


streams = [dict(path=str(path.relative_to(here)), **check_streams(path, w, h))
           for path, w, h in [(new, 720, 1280), (speed, 720, 1280), (side, 1440, 1472)]]
ssim = measure('same-frame', old, new, mask)
speed_ssim = measure('speed', old, speed, mask)
left = measure('left', old, side, mask, 'crop=720:1280:0:108')
right = measure('right', new, side, 'null', 'crop=720:1280:720:108')
assert min(left.min(), right.min()) > .97, 'A panel has been moved, shifted in time or excessively compressed'
g = luma(old, 720, 1280, mask)
h = luma(new, 720, 1280)
fast = luma(speed, 720, 1280)
master_audio, mix = stereo(master), stereo(audio)
assert mix.shape[0] >= 288000
rows, groups = [], []
try:
    for i, src in enumerate(indices):
        a, b, c = read(g), read(h), read(fast)
        diff = b - a
        d = {'output_index': i, 'source_index': src, 'source_seconds': src / 60, 'ssim_y': ssim[i],
             'ssim_speed_y': speed_ssim[i], 'mae_y': np.abs(diff).mean(), 'mean_delta_y': diff.mean(),
             'psnr_y': 20*np.log10(255/np.sqrt(np.mean(diff.astype(np.float32)**2))),
             'left_vs_old_ssim_y': left[i], 'right_vs_new_ssim_y': right[i]}
        if i % 120:
            d['temporal_difference_old'] = np.abs(a - last_a).mean()
            d['temporal_difference_new'] = np.abs(b - last_b).mean()
            d['temporal_difference_speed'] = np.abs(c - last_c).mean()
            d['temporal_residual_speed'] = np.abs(c - a - last_c + last_a).mean()
            d['temporal_residual'] = np.abs(diff - last_diff).mean()
            assert min(d['temporal_difference_new'], d['temporal_difference_speed']) > .02, 'Frozen frame'
        last_a, last_b, last_c, last_diff = a, b, c, diff
        rows.append(d)
    assert not g.stdout.read(1) and not h.stdout.read(1) and not fast.stdout.read(1)
    assert g.wait() == h.wait() == fast.wait() == 0
finally:
    for proc in (g, h, fast):
        if proc.poll() is None:
            proc.terminate()
            proc.wait()
for n in range(3):
    sub = rows[n*120:n*120+120]
    j = indices[n*120]*800
    a, b = master_audio[j:j+96000][1000:-5000], mix[n*96000:(n+1)*96000][1000:-5000]
    correlation = np.corrcoef(a.reshape(-1), b.reshape(-1))[0, 1]
    assert correlation > .995, 'Soundtrack excerpt mismatch'
    columns = list(rows[1])[3:]
    groups.append({'first': sub[0]['source_index'], 'last': sub[-1]['source_index'],
                   'min_ssim_frame': min(sub, key=lambda x: x['ssim_y'])['source_index'],
                   'peak_temporal_residual_frame': max(sub[1:], key=lambda x: x['temporal_residual'])['source_index'],
                   'excerpt_pcm_correlation_excluding_fades': correlation,
                   'measurements': {k: stats([r[k] for r in sub if k in r]) for k in columns}})
with (reports / 'frame-check.csv').open('x') as f:
    writer = csv.DictWriter(f, fieldnames=rows[1].keys(), lineterminator='\n')
    writer.writeheader()
    writer.writerows(rows)
summary = {'project_id': 'STARSHIP_FPV', 'version': 'v001.13', 'run': pair['run'],
           'time': datetime.now(timezone.utc).isoformat(), 'checks': streams, 'groups': groups,
           'ssim_y': stats(ssim), 'ssim_speed_y': stats(speed_ssim),
           'panel_left_ssim_y': stats(left), 'panel_right_ssim_y': stats(right),
           'assess_sha256': sha(Path(__file__)), 'rows_sha256': sha(reports / 'frame-check.csv'),
           'notes': 'SSIM-Y compares encoded 8-bit luma against existing film. Temporal residual uses adjacent errors, excluding cuts. Neither is a human quality score.'}
with (reports / 'frame-check.json').open('x') as f:
    json.dump(summary, f, indent=2)
    f.write('\n')
print(summary['ssim_y'], summary['panel_left_ssim_y'], summary['panel_right_ssim_y'])
