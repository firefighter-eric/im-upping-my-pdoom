"""Read-only remeasurement. Match v001.11's seven moving intensity patches and 26 edge probes.
The original result is a numerical cross-check, not an input to the estimates."""
from pathlib import Path
from datetime import datetime, timezone
import sys
import hashlib
import subprocess
import warnings
import json

import numpy as np
import scipy
from scipy.ndimage import map_coordinates

here = Path(__file__).resolve().parent
v = here.parent
root = v.parents[3]
old = v.parent / 'v001.12'
read = lambda p: json.loads(p.read_text())
run = read(here / (read(here / 'compare.json')['run'] + '.json'))
ref = read(old / 'manifest.json')['variants'][0]['output']
previous = read(v.parent / 'v001.11/runs/temporal-comparison.json')
cues = root / run['scene_cache'] / 'cues.bin'


def digest(file):
    with file.open('rb') as src:
        return hashlib.file_digest(src, 'sha256').hexdigest()


assert digest(cues) == run['reference']['hashes']['cues']
centers = np.memmap(cues, dtype='f4', mode='r').reshape(3474, 13, 820)[:, 6]
dot = lambda x, y: np.sum(x*y, axis=-1)


def window(lo, hi):
    # S43. Use the exact center pose at each source frame, prior to any sampling jitter.
    c = centers[lo:hi+1].astype('d')
    assert np.all(c[:, 17] == 44)
    a = c[np.arange(len(c))[:, None], 20 + 20*c[:, 18:19].astype(int) + np.arange(20)]
    assert np.all(a[:, 11] == 2)
    pos, axis, camera = a[:, 16:19], a[:, 8:11], c[:, :3]
    focal = 640/c[:, 3]
    t = np.clip((c[:, 7]-90)/75, 0, 1)
    lens = t*t*(3-2*t)

    def project(point):
        q = point-camera
        distance = dot(q, c[:, 12:15])
        x = focal*(dot(q, c[:, 4:7])/distance-c[:, 15])
        y = focal*(c[:, 11]-dot(q, c[:, 8:11])/distance)
        r2 = (x*x+y*y)/1280**2
        f = 1-lens*(.063-.21*r2)
        for _ in range(6):
            f = 1-lens*(.063-.21*r2/f**2)
        return np.stack((360+x/f, 640+y/f), axis=1), focal/distance/f

    rings = []
    for h in (.14,.26,.38,.50,.62,.74,.82):
        xy, scale = project(pos+axis*(h-.5)*52.1)
        rings.append((np.round(xy/2).astype(int), scale*1.12))
    u = camera-pos
    transverse = u-axis*dot(u, axis)[:, None]
    length = np.linalg.norm(transverse, axis=1)[:, None]
    front = transverse/length
    side = np.cross(axis, front)
    locations = []
    grid = np.arange(-7, 7.01, .25)
    for sign in (-1, 1):
        radius = 4.5
        tangent = front*radius**2/length + sign*side*radius*np.sqrt(1-(radius/length)**2)
        for h in np.linspace(.32, .64, 13):
            p = pos+axis*(h-.5)*52.1
            xy = project(p+tangent)[0]
            normal = xy-project(p)[0]
            normal /= np.linalg.norm(normal, axis=1)[:, None]
            uv = xy[:, None, :] + normal[:, None, :]*grid[None, :, None]
            locations.append(uv[:, :, ::-1]*.5-.5)
    return rings, np.stack(locations, axis=1), grid


def measure(luma, start, end):
    rings, locations, grid = window(start, end)
    assert len(luma) == len(locations)
    patches = np.full((len(luma), 7), np.nan)
    for ring, (xy, r) in enumerate(rings):
        for i, ((x,y), half) in enumerate(zip(xy,r)):
            if 2 <= half and min(y, x, 640-y, 360-x) > half+1:
                h = int(half)
                patches[i,ring] = luma[i,y-h:y+h+1,x-h:x+h+1].mean()
    delta = np.abs(np.diff(patches,axis=0))
    peak = np.unravel_index(np.nanargmax(delta), delta.shape)
    profiles = np.stack([map_coordinates(img, np.moveaxis(points, -1, 0), order=1,
                                         cval=np.nan, output='d')
                         for img, points in zip(luma, locations)])
    g = np.abs(profiles[:,:,12:]-profiles[:,:,:-12])
    contrast = np.max(g,-1)
    offsets = grid[6:-6]
    best = offsets[np.nan_to_num(g,nan=-1).argmax(-1)]
    weight = np.maximum(0, g-contrast[:,:,None]*.18)*(np.abs(offsets-best[:,:,None])<=2.25)
    with np.errstate(invalid='ignore'):
        est = np.where((contrast>23)&(np.abs(best)<3.7), (weight*offsets).sum(-1)/weight.sum(-1), np.nan)
    err = (est[1:-1]-.5*(est[:-2]+est[2:])).reshape((len(luma)-2,2,13))
    with warnings.catch_warnings():
        warnings.filterwarnings('ignore', message='All-NaN slice encountered')
        sides = np.where(np.isfinite(err).sum(-1)>=5, np.abs(np.nanmedian(err,axis=-1)), np.nan)
    assert np.isfinite(sides).any()
    return dict(range_inclusive=[start,end], max_step=round(float(delta[peak]),4),
                max_at=int(peak[0]+start+1), valid_steps=int(np.isfinite(delta).sum()),
                step_p95=round(float(np.nanpercentile(delta,95)),4),
                valid_triplet_sides=int(np.isfinite(sides).sum()),
                p95_abs_px=round(float(np.nanpercentile(sides,95)),4),
                peak_px=round(float(np.nanmax(sides)),4), above_one_px=int((sides>1).sum()))


result = {}
for key, directory, item in [('reference',old,ref), ('native',v,run['outputs'][0]), ('speed',v,run['outputs'][1])]:
    file = directory / item['path']
    assert digest(file) == item['sha256']
    mask = 'between(n,2430,2549)+between(n,2700,2819)' if key=='reference' else 'between(n,120,359)'
    data = subprocess.check_output(['ffmpeg','-nostdin','-loglevel','error','-xerror','-i',file,'-an',
            '-vf',"select='"+mask+"',scale=360:640:flags=area,format=gray",'-fps_mode','passthrough',
            '-f','rawvideo','-'])
    gray = np.frombuffer(data,dtype=np.uint8).reshape(240,640,360)
    result[key] = {'sha256':item['sha256'], 'cloud':measure(gray[31:81],2461,2510),
                   'backlight':measure(gray[81:120],2511,2549),
                   'arms':measure(gray[121:225],2701,2804)}
    print(key,result[key]['cloud'],result[key]['arms'])
assert result['reference']['cloud']['max_step']==previous['luminance']['windows']['cloud']['sections']['after']['step']['peak']
assert result['reference']['cloud']['p95_abs_px']==previous['registration']['after']['cloud']['p95_abs_px']
summary = dict(date=datetime.now(timezone.utc).isoformat(), run_id=run['id'], code=digest(Path(__file__)),
               python=sys.version.split()[0], numpy=np.__version__, scipy=scipy.__version__, results=result,
               cues=run['reference']['hashes']['cues'], baseline_crosscheck='passed',
               notes='360x640 full-range area scaled luma. Max step of 7 tracked patch means. Edge displacement measured in 720x1280 pixels vs neighbors after camera and hull motion, 5 or more visible tangents per side. Occlusions can change the detected edge or reduce sample count.')
with (here/'registration.json').open('x') as dest:
    json.dump(summary,dest,indent=2,allow_nan=False)
    dest.write('\n')
