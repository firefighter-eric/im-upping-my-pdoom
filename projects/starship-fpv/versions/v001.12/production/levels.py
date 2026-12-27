"""Distance and foreground balance checks on a selected, isolated effects stem."""
from pathlib import Path
import sys
import json
import numpy as np
from scipy.signal import butter, sosfiltfilt

path = Path(sys.argv[1])
ctl = json.loads((path/"motion.json").read_text())
p = ctl["parameters"]
sr, fps = p["sample_rate"], p["trajectories_hz"]
song, fx, old, new = [np.fromfile(path/(f + ".raw"), dtype="<f4").reshape(-1,2)
                      for f in ["song","returns","old","mix"]]
assert old.shape == new.shape == song.shape == fx.shape

def band(x, frequencies):
    return sosfiltfilt(butter(3, frequencies, btype="bandpass", fs=sr, output="sos"), x, axis=0)

def db(x):
    return round(float(10*np.log10(max(1e-16,np.mean(np.square(x,dtype=np.float64))))),3)

def at(t, width=.68):
    return slice(round(sr*(t-width/2)), round(sr*(t+width/2)))

phone = p["protection"]["band_hz"]
voice = [1100,4300]
fx_mobile, music_mobile = [band(x.mean(axis=1),phone) for x in [fx,song]]
fx_vocal, music_vocal = [band(x.mean(axis=1),voice) for x in [fx,song]]
fx_stereo = band(fx, phone)

def compare(t, width=.68):
    i = at(t, width)
    return dict(center_s=t, interval_s=width, returns_dbfs=db(fx[i]), music_dbfs=db(song[i]),
        fx_minus_music_db=round(db(fx[i])-db(song[i]),3),
        change_from_parent_db=round(db(fx[i])-db(old[i]-song[i]),3),
        mobile_fx_minus_music_db=round(db(fx_mobile[i])-db(music_mobile[i]),3),
        vocal_band_fx_minus_music_db=round(db(fx_vocal[i])-db(music_vocal[i]),3),
        right_minus_left_mobile_db=round(db(fx_stereo[i,1])-db(fx_stereo[i,0]),3),
        mono_change_db=round(db(fx[i].mean(axis=1))-db(fx[i]),3))

start = round(p["inherited_bed_until_s"]*sr)
after = round(p["resume_original_s"]*sr)
assert np.array_equal(new[:start],old[:start]) and np.array_equal(old[after:],new[after:])
assert np.array_equal(new[27*sr:31*sr],song[27*sr:31*sr])
begin = round(p["replace_by_s"]*sr)
error = np.max(np.abs(new[begin:after].astype(float) - fx[begin:after] - song[begin:after]))
assert error < 1e-7
checks = []
for j,track in enumerate(ctl["tracks"]):
    peak = track["nearest_frame"]/fps
    cut = track["rows"][-1][0]/fps
    segments = [compare(t) for t in [[16.85,18.1,20.5,21.5,peak,23.6,25.12],
        [34.5,37.1,39.0,41.0,peak,44.6,45.74]][j]]
    closest = segments[4]
    assert -15 < closest["fx_minus_music_db"] < -8
    assert closest["change_from_parent_db"] > 8 and closest["mono_change_db"] > -1
    assert closest["returns_dbfs"] > max(x["returns_dbfs"] for x in segments[:2])+7
    assert closest["returns_dbfs"] > segments[-1]["returns_dbfs"]+3
    assert segments[0 if j==0 else 3]["right_minus_left_mobile_db"] > 1
    assert segments[6 if j==0 else 2]["right_minus_left_mobile_db"] < -.25
    trajectory = np.array(track["rows"])
    valid = (trajectory[:,0]/fps>=track["visible_from_s"]+.3)&(trajectory[:,0]/fps<cut-.56)
    marked = trajectory[valid]
    levels = np.array([db(fx[at(frame/fps,.4)]) for frame in marked[:,0]])
    corr = np.corrcoef(-np.log(marked[:,1]),levels)[0,1]
    assert corr>.86
    at_maximum = float(marked[levels.argmax(),0]/fps)
    assert abs(at_maximum-peak)<.5
    assert not fx[round((cut+p["tail_s"])*sr):round((cut+1.7)*sr)].any()
    scans = [compare(float(t),.44) for t in np.arange(track["visible_from_s"]+.3,cut,.04)]
    worst = {key:max(row[key] for row in scans) for key in ("fx_minus_music_db","mobile_fx_minus_music_db","vocal_band_fx_minus_music_db")}
    assert worst["mobile_fx_minus_music_db"] < -4.5 and worst["vocal_band_fx_minus_music_db"] < -8
    checks.append(dict(name=track["name"],nearest_s=peak,nearest_distance_m=track["distance_m"],
        maximum_400ms_s=at_maximum,correlation_level_vs_negative_log_distance=float(corr),
        segments=segments, max_440ms_diff_db=worst, cut_s=cut, post_cut_220ms_dbfs=db(fx[at(cut+.11,.22)])))
print(json.dumps(dict(meters="Stereo RMS in 680 ms windows unless noted. Mono filters approximate small speakers and voice presence only.",
          mono_band_hz=phone,voice_band_hz=voice, original_before_s=start/sr,original_after_s=after/sr,
          unaltered_song_peak_sample_error=float(error), stages=checks)))
