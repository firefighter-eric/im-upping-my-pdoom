"""Read-only cross-checks for the registered GLBs, derived assemblies and musical cues.

Run after both versions' geometry caches have been populated. Prints a JSON receipt.
The caches are optional for all playback and encoded-media checks.
"""
import collections
import datetime
import hashlib
import json
from pathlib import Path
import numpy as np

here=Path(__file__).resolve().parents[1]
root=here.parents[3]
def load(f):
    return json.loads(f.read_text())
def digest(f):
    with f.open('rb') as source: return hashlib.file_digest(source,'sha256').hexdigest()
parent=here.parent/'v001.8'  # Last complete edition at the original 30 fps.
assert load(here/'manifest.json')['inputs']==load(here.parent/'v001.10/manifest.json')['inputs']
def table(edition):
    info=load(edition/'manifest.json')
    folder=edition/'data'
    data={k:load(folder/(k+'.json')) for k in ('geometry','components','fittings','finishes','score','tempo','chapters')}
    data['manifest']=info
    assert data['score'].setdefault('fps',info['settings']['fps'])==data['tempo']['fps']==info['settings']['fps']
    data['cache']=root/'.cache'/('spacex-v'+str(int(edition.name.split('.')[1])))
    data['meshes']={**data['geometry'],**data['components'],'collar':data['fittings']}
    for src in info['inputs'].values():
        assert digest(edition.parents[1]/src['path'])==src['sha256']
    return data
before,after=map(table,(parent,here))
assert before['manifest']['inputs']==after['manifest']['inputs']
assert set(before['meshes'])==set(after['meshes'])
assert set(before['finishes'])==set(after['finishes'])
def buffers(data,key):
    src=data['meshes'][key]
    file=data['cache']/(key+'.bin')
    checksum=digest(file)
    assert checksum==src.get('derived',src['sha256']),key
    if 'layers_sha256' in src:
        assert digest(file.with_suffix('.parts'))==src['layers_sha256']
    nv,ni=map(int,np.fromfile(file,'<u4',count=2))
    assert ni==3*src['triangles'] and file.stat().st_size==8+48*nv+4*ni,key
    vb=np.memmap(file,dtype='<f4',mode='r',offset=8,shape=(nv,12))
    ib=np.memmap(file,dtype='<u4',mode='r',offset=8+48*nv,shape=(ni,))
    return checksum,vb,ib
rows=[]
for key in sorted(before['meshes']):
    old,x,ix=buffers(before,key)
    new,y,iy=buffers(after,key)
    assert np.array_equal(ix,iy),key
    assert np.array_equal(x[:,:11].view('<u4'),y[:,:11].view('<u4')),key
    assert before['meshes'][key].get('layers_sha256')==after['meshes'][key].get('layers_sha256'),key
    changes=int(np.count_nonzero(x[:,11]!=y[:,11]))
    rows.append(dict(mesh=key,vertices=len(x),triangles=len(ix)//3,changed_finish_codes=changes,
                     parent_sha256=old,derived_sha256=new))
classes=load(here/'data/finish-classes.json')
totals=collections.Counter(after['finishes'].values())
assert all(str(k) in classes for k in totals)
by_class=[dict(index=k,name=classes[str(k)],named_materials=totals[k]) for k in sorted(totals)]
diff={k:[before['finishes'][k],v] for k,v in after['finishes'].items() if v!=before['finishes'][k]}
s,t=before['score'],after['score']
assert s['source_sha256']==t['source_sha256']==after['manifest']['inputs']['audio']['sha256']
assert s['fps']==30 and t['fps']==60
assert len(s['events'])==len(t['events'])==58
assert [(a['scene'],a['beat'],a['seconds']) for a in s['events']]==[(b['scene'],b['beat'],b['seconds']) for b in t['events']]
assert [(a['name'],a['seconds']) for a in before['tempo']['accent_marks']]==[(b['name'],b['seconds']) for b in after['tempo']['accent_marks']]
assert [a['title'] for a in before['chapters']['chapters']]==[b['title'] for b in after['chapters']['chapters']]
def errors(table):
    return round(max(abs(a['seconds']-a['frame']/table['fps'])*1000 for a in table['events'][1:]),4)
def frames(d):return sum(a['end_frame']-a['frame'] for a in d['events'])
assert frames(t)==5837 and frames(s)==2919
print(json.dumps(dict(date=datetime.datetime.now(datetime.timezone.utc).isoformat(),
      reference=parent.name,edition=here.name,registered_inputs=len(after['manifest']['inputs']),unchanged_indices_positions_normals_bones_rgb_metal_and_layer_tables=True,
      combined_triangles_including_reused_subsets=sum(a['triangles'] for a in rows),
      standalone_glbs=len(after['geometry']),derived_assemblies=len(after['components']),extra_procedural_accessory=1,
      named_materials=len(after['finishes']),reassigned=len(diff),class_count=len(totals),classes=by_class,
      anchors_unchanged=dict(shots=len(t['events']),accents=len(after['tempo']['accent_marks']),chapters=len(after['chapters']['chapters'])),
      max_cut_quantization_error_ms=dict(before=errors(s),after=errors(t)),buffers=rows,changes=diff),
      ensure_ascii=False,indent=2))
