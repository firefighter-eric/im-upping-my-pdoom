"""Cut to the voice, preserving question beats, announcements and the two holds."""
from pathlib import Path
import json,numpy as np,soundfile as sf,subprocess,re,hashlib,sys
from scipy.signal import sosfilt,butter
from scipy.ndimage import uniform_filter1d
v=Path(__file__).resolve().parents[1]
board=json.loads((v/'data/board.json').read_text())['shots']
work=Path(sys.argv[1]);S=48000;fsize=1600
voices={};parts=[]
alts=['12-0','14-0','31-0','44-0','48-1','50-0','57-0']
for shot in board:
    i=shot['shot'];shot['cues']=[]
    for j,t in enumerate(shot['dialogue'].split('　')):
        key=f'{i:02d}-{j}'
        file=('line'+str(i-1) if i<6 else key+('.alt' if key in alts else ''))+'.wav'
        if key in ['07-0','48-1','49-1']:file=key+'.diction.wav'
        p=v/'audio/lines'/file
        a,s=sf.read(p);assert s==24000
        # Reduce internal dead air only, never cut a word.
        rms=np.sqrt(np.mean(a.reshape(-1,240)**2,axis=1));ix=np.where(rms>rms.max()*.014)[0]
        for k in np.where(np.diff(ix)>25)[0][::-1]:
            a=np.r_[a[:(ix[k]+11)*240],a[(ix[k+1]-9)*240:]]
        a=a[max(0,(ix[0]-4)*240):]
        offset=1;tail=3
        if i==29:tail=14 if j==0 else 10
        if i in (18,30,39,54):tail=9 if j==len(shot['dialogue'].split('　'))-1 else 3
        if i in [42,43,44,45,46]:tail=6
        if i==47:offset=11;tail=43
        if i==48 and j==0:tail=8
        if i==62:tail=19
        if i==63:tail=43
        if i==66:tail=10
        if i==68:tail=15
        if i==69:offset=18;tail=17
        if i<=5:tail=[2,1,5,14,9][i-1]
        t=t.split('： ')[-1]
        rate=1.48
        if i in (42,43,44,45,46,47,48,53,63,66,67,68,69):rate=1.15
        if (i==48 and j==1) or i==7:rate=1.51
        if i==57:rate=1.12
        if i in [16,21,24,36,11,12]:rate=1.61
        if i==33 and j:rate=1.2
        if i in [59,61]:rate=1.29
        cue=dict(key=key,shot=i,file=file,sha256=hashlib.sha256(p.read_bytes()).hexdigest(),text=t,before=offset,after=tail,weight=len(a)/24000/rate,source_seconds=len(a)/24000)
        if i<=5:cue['fixed']=[80,40,50,50,50][i-1]-offset-tail
        if i==65:cue['fixed']=76
        if i==69:cue['fixed']=49
        shot['cues'].append(cue);parts.append(cue);voices[key]=a
free=4800-sum(c['before']+c['after']+c.get('fixed',0) for c in parts)
scale=free/sum(c['weight'] for c in parts if 'fixed' not in c)
cursor=0;partial=0
dry=np.zeros(4800*fsize)
for sh in board:
    i=sh['shot'];sh['start_frame']=cursor
    for c in sh['cues']:
        a=voices[c['key']]
        if 'fixed' in c:n=c['fixed']
        else:
            n=round(partial+c['weight']*scale)-round(partial);partial+=c['weight']*scale
        start=cursor+c['before'];stop=start+n;cursor=stop+c['after'];rate=len(a)/(800*n)
        c.update(start=start,end=stop,tempo=round(rate,6))
        raw=subprocess.run(['ffmpeg','-v','error','-f','f32le','-ar','24000','-ac','1','-i','pipe:0','-af',f'highpass=f=83,atempo={rate}','-ar','48000','-f','f32le','pipe:1'],input=a.astype('<f4').tobytes(),check=True,capture_output=True).stdout
        x=np.frombuffer(raw,dtype='<f4').astype(float)
        x=x[:n*fsize+1100];x[:400]*=np.linspace(0,1,400);x[-780:]*=np.linspace(1,0,780)
        if i in [42,44,46,47,69]:
            x=sosfilt(butter(2,[210,5800],fs=S,btype='bandpass',output='sos'),x)
        env=np.sqrt(np.maximum(uniform_filter1d(x**2,6200),1e-9))
        x=x/(.64*np.std(x)+.36*env)
        x=.623*np.tanh(.155*x/.623)
        dry[start*fsize:start*fsize+len(x)]+=x
    sh['end_frame']=cursor
    print(i,sh['start_frame'],cursor-sh['start_frame'],[round(c['tempo'],2) for c in sh['cues']])
assert cursor==4800
sf.write(work/'dry.wav',dry,S,'PCM_24')
(v/'data/storyboard.json').write_text(json.dumps(dict(project_id='MAGIC_METRO_001',version='v001.4',variant='film',timing='zero-based frames, exclusive end. in/out retain the original layout seconds',fps=30,duration=160,shots=board),ensure_ascii=False,indent=2)+'\n')
