"""Freeze planning references only. The external models stay in 3D Studio."""
from pathlib import Path
import os,json,hashlib,subprocess
from PIL import Image
V=Path(__file__).resolve().parents[1]
S=Path(os.environ.get('STUDIO_ROOT',V.parents[4]/'3d-studio'))
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def save(p,d):p.write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':
    shots=read(V/'data/storyboard.json')['shots']
    src=S/'src/aviation/published.json'
    cat=read(src)
    assert len(cat)==len(shots)==20 and set(cat)=={s[1] for s in shots}
    rows=[];plates={}
    for i,(_,key,label,*rest) in enumerate(shots,1):
        a=cat[key]; model=S/f'public/models/aviation/{key}.glb'
        info=S/f'scripts/aviation/{key}.json'; meta=read(info)
        assert digest(model)==a['sha256']
        row=dict(id=key,name=meta['name'],label=label,category=meta['category'],model=str(model.relative_to(S)),reference_id='AIRCRAFT_ATLAS_MODEL_%02d_V001'%i,
                 sha256=a['sha256'],size_bytes=model.stat().st_size,xyz_m=a['size'],motions=a['motions'],study=str(info.relative_to(S)),study_sha256=digest(info),about=meta['about'],limits=meta['limits'],links=meta['sources'])
        rows.append(row)
        names=['preview',rest[-1]]
        if i in (1,8,17,18,19,20):names+=['ortho-plan']
        if i==17:names+=['action-planDatum-p0','action-planDatum-p50']
        if i==18:names+=['action-droop-p0','action-droop-p55']
        if i==11:names+=['action-side-p0','action-side-p100']
        for n in dict.fromkeys(names):
            p=S/(f'public/models/aviation/{key}.webp' if n=='preview' else f'output/aviation/{key}/{n}.png')
            sha=digest(p)
            if n=='preview':assert sha==a['previewSHA256']
            if n.startswith('ortho-'):
                ortho=read(p.parent/'ortho.json')
                assert sha==ortho['views'][n[6:]]['sha']
            with Image.open(p) as im:
                plates[f'{i}/{n}']=dict(id='AIRCRAFT_ATLAS_PLATE_%03d_V001'%(1+len(plates)),path=str(p.relative_to(S)),sha256=sha,px=im.size,format=im.format)
    save(V/'data/inventory.json',dict(project_id='AIRCRAFT_ATLAS',version='v001',variant='main',studio='3d-studio',commit=subprocess.check_output(['git','-C',str(S),'rev-parse','HEAD'],text=True).strip(),catalog=str(src.relative_to(S)),catalog_sha256=digest(src),rights='TBD',aircraft=rows,plates=plates))
    print(len(rows),len(plates))
