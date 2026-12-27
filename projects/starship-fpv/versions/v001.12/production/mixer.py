"""Build two stereo return passes from the original Flight 16 recording."""
import json
from pathlib import Path
import sys
import numpy as np
import scipy
from scipy.ndimage import gaussian_filter1d
from scipy.signal import butter, sosfiltfilt, fftconvolve

folder = Path(sys.argv[1])
motion = json.loads((folder / "motion.json").read_text())
p = motion["parameters"]
sr = p["sample_rate"]
fps = p["trajectories_hz"]
N = round(p["duration_seconds"] * sr)
assert sr % fps == 0


def raw(name):
    x = np.fromfile(folder / (name + ".raw"), dtype="<f4").reshape((-1, 2))
    assert np.isfinite(x).all()
    return x


def write(name, x):
    with (folder / (name + ".raw")).open("xb") as stream:
        x.astype("<f4").tofile(stream)


def rms(x):
    return float(np.mean(np.square(x, dtype=np.float64)) ** .5)


def db(x):
    return float(20 * np.log10(max(float(x), 1e-8)))


def amp(level):
    return 10. ** (level / 20.)


def curve(t, a, b):
    return (.5 - .5 * np.cos(np.pi * np.clip((t-a)/(b-a), 0, 1)))


def filt(x, hz, kind="lowpass", order=3):
    return sosfiltfilt(butter(order, hz, kind, fs=sr, output="sos"), x, axis=0)


def level_slowly(x):
    # Preserve the crackle. Only remove long changes in the source recording.
    hop = sr // fps
    padded = np.pad(x, (0, (-len(x)) % hop), mode="reflect")
    energy = np.mean(padded.reshape(-1, hop)**2, axis=1)
    env = np.sqrt(gaussian_filter1d(energy, .42*fps))
    scale = (rms(x) / np.maximum(env, 1e-6))**.77
    return x * np.interp(np.arange(len(x)), (np.arange(len(env))+.5)*hop, scale)


def reflection(x, ship):
    # Discrete first reflections plus a diffuse, rapidly decaying, filtered tail.
    # All taps are causal. The image of the direct sound always arrives first.
    rng = np.random.default_rng(4443 if ship else 4242)
    a = filt(x, [110, 3800], "bandpass")
    w = round(p["tail_s"] * sr)
    ir = np.zeros((w, 2))
    for ch, taps in enumerate(([(.028, .42), (.057, -.29), (.098, .22), (.152, .15)],
                               [(.039, .41), (.069, -.28), (.109, .23), (.141, .14)])):
        for delay, gain in taps:
            ir[round(delay*sr*(.91 if ship else 1)), ch] += gain
        times = np.arange(w)/sr
        ir[:, ch] += rng.standard_normal(w)*curve(times,.045,.10)*np.exp(-times/.156)*.013
    wet = fftconvolve(a[:, None], ir, axes=0)[:len(x)]
    return wet * (rms(x)/max(1e-7, rms(wet)))


old, song, rocket = raw("old"), raw("song"), raw("rocket").mean(axis=1, dtype=np.float64)
assert old.shape == song.shape == (N, 2)
assert np.max(abs(song[:sr*5])) == 0
rocket = filt(rocket[:30*sr], [31, 9700], "bandpass")
returns = np.zeros((N, 2))
report = {"numpy": np.__version__, "scipy": scipy.__version__, "stages": []}


def stage_pass(stage, track):
    ship = stage["name"] == "ship"
    a = round(stage["start_s"]*sr)
    cut = stage["cutoff_frame"]/fps
    b = round((cut+p["tail_s"])*sr)
    times = np.arange(a,b)/sr
    sample = np.arange(b-a)
    rows = np.asarray(track["rows"])
    frame, distance, lateral, throttle, plume, cos_axis = rows.T
    assert frame[-1] == stage["cutoff_frame"] and frame[0] == a*fps/sr
    assert np.all(np.diff(frame) == 1) and len(times) == (frame[-1]-frame[0])*(sr//fps)+round(p["tail_s"]*sr)
    def ctl(values, width=0):
        if width > 0:
            values = gaussian_filter1d(values, fps*width, mode="nearest")
        return np.interp(times, frame/fps, values)

    d = ctl(distance, .032)
    pan = ctl(p["pan_limit"]*np.tanh(2.35*lateral), .075)
    velocity = np.gradient(distance)*fps
    pitch = 1 - p["max_pitch_delta"]*np.tanh(ctl(velocity,.095)/34)
    cursor = sr*stage["recording_in_s"] + stage["rate"]*np.cumsum(pitch)
    assert cursor[-1] < len(rocket)-1
    x = level_slowly(np.interp(cursor, np.arange(len(rocket)), rocket))
    # A moving stereo image above the bass, anchored low end for small speakers.
    proximity = np.clip(stage["range_ref_m"]/d, 0, 1)
    on_axis = .5+.5*ctl(cos_axis,.12)
    active = ctl(throttle)**.56
    power = ctl(np.minimum(1,plume/30),.23)
    approach = curve(times,stage["start_s"],stage["start_s"]+.64)
    attenuation = proximity**stage["range_exponent"] * (.88+.12*power)
    bass = filt(x, 155)
    mid = filt(x, 860)-bass
    hiss = filt(x, 6200)-filt(x, 860)
    # Keep definition between the dance kick and the voice. Leave the vocal
    # range in the foreground, and darken distant jets faster than their bass.
    bass = (.99 if ship else 1.02)*bass
    body = mid*(.84+.49*proximity)
    air = hiss*amp(stage["high_shelf_db"])*(.31+proximity**1.65)*(.9+.18*on_axis)
    bright = body+air
    direct = (bass+bright)*attenuation*active*approach
    difference = sr*p["itd_max_ms"]*.001*pan
    stereo = np.zeros((len(sample),2))
    high = bright*attenuation*active*approach
    low = bass*attenuation*active*approach
    for ch, sign in enumerate([-1,1]):
        delayed = np.interp(sample + .5*sign*difference, sample, high)
        stereo[:,ch] = low + delayed*np.sqrt(1+sign*pan)
    # The tower reflection comes up a little as the vehicles settle, then
    # decays with no synthetic impact over the already accented musical beat.
    wet = reflection(direct,ship)
    tower = curve(times,cut-2.48,cut-.28)
    stereo += wet * (.21+.075*proximity+.44*tower)[:,None]
    stereo *= (1+.12*tower)[:,None]
    closest = track["nearest_frame"]/fps
    measure = np.abs(times-closest) < .34
    stereo *= amp(stage["near_dbfs"])/rms(stereo[measure])
    # Reserve space for the song through a mono, small-speaker band. The
    # lookahead controller acts exclusively on the effects return. Work on
    # 10 ms energy blocks, independent of video frame cadence.
    protect = p["protection"]
    def mobile_power(y):
        band = filt(y.mean(axis=1),protect["band_hz"],"bandpass")
        hop = sr // 100
        y2 = np.pad(band**2,(0,(-len(band))%hop),mode="reflect")
        return gaussian_filter1d(y2.reshape(-1,hop).mean(axis=1),100*protect["smooth_s"])
    ratio = np.sqrt(mobile_power(stereo)/np.maximum(mobile_power(song[a:b]),1e-10))
    level = 20*np.log10(np.maximum(ratio,1e-7))+protect["margin_db"]
    reduction = np.logaddexp(0,level*1.25)/1.25
    trim = np.interp(sample,(np.arange(len(reduction))+.5)*(sr//100),gaussian_filter1d(reduction,6.8))
    stereo *= amp(-trim)[:,None]
    stereo *= (1-curve(times,cut+.48,cut+p["tail_s"]))[:,None]
    assert np.isfinite(stereo).all() and np.max(abs(stereo)) < .4
    returns[a:b] += stereo
    report["stages"].append({
        "name":stage["name"], "closest_frame":track["nearest_frame"], "closest_s":closest,
        "distance_m":track["distance_m"], "cut_s":cut, "tail_end_s":b/sr,
        "source_in_s":stage["recording_in_s"], "source_out_s":cursor[-1]/sr,
        "max_fx_trim_db":float(trim.max()),
        "pan_min_max":[float(pan.min()),float(pan.max())], "pitch_factor":[float(pitch.min()),float(pitch.max())],
        "near_dbfs":db(rms(stereo[measure])), "near_song_dbfs":db(rms(song[a:b][measure])),
        "after_cut_dbfs":db(rms(stereo[(times>=cut)&(times<cut+.22)])),
        "channel_correlation":float(np.corrcoef(stereo.T)[0,1])
    })


for stage, track in zip(p["stages"],motion["tracks"],strict=True):
    stage_pass(stage,track)

# Only replace the two return passes. Keep the exact original PCM on either side.
result = old.copy()
a, b = [round(p[k]*sr) for k in ["inherited_bed_until_s","resume_original_s"]]
ramp = curve(np.arange(a,b)/sr,a/sr,p["replace_by_s"])[:,None]
assert np.array_equal(old[b-1024:b+1024],song[b-1024:b+1024])
result[a:b] = old[a:b] + ramp*(song[a:b].astype(float)+returns[a:b]-old[a:b])
assert np.array_equal(result[:a],old[:a]) and np.array_equal(result[b:],old[b:])
assert np.array_equal(result[27*sr:31*sr],song[27*sr:31*sr])
assert np.max(np.abs(result)) < .93
report["pcm_peak_dbfs"] = db(np.max(np.abs(result)))
report["unchanged_pcm_s"] = [[0,a/sr],[b/sr,N/sr]]
write("returns", returns)
write("mix", result)
with (folder/"mix.json").open("x") as out:
    json.dump(report,out,indent=2)
    out.write("\n")
for r in report["stages"]:
    print(r["name"], "closest",round(r["closest_s"],3), "relative to song",round(r["near_dbfs"]-r["near_song_dbfs"],2),"dB")
print("Peak dBFS",round(report["pcm_peak_dbfs"],2))
