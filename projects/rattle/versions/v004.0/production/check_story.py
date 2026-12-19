from pathlib import Path
import json,zlib
v=Path(__file__).resolve().parents[1]
out={}
for count,h in [(4,"78017bdab5e0d9a69d982400db141181"),(7,"78017bdab5e0d9a69dc4900093211ea1")]:
    s=zlib.decompress(bytes.fromhex(h)).decode()
    assert s=="加油"*count
    out[h]=s
def naive(n):
    s='加油'
    while len(s)//2<n:
        s=s+s
    return len(s)//2
samples=[2,4,8,1024,1048576,7]
out['doubling']={n:naive(n) for n in samples}
assert list(out['doubling'].values())==[2,4,8,1024,1048576,8]
for n in [*range(1,65537),1048576]:
    k=1
    trace=[k]
    while k<n:
        q=min(k,n-k)
        assert 0<q<=k and k+q<=n
        k+=q
        trace.append(k)
    assert k==n
    if n in [7,701,1048576]:out[str(n)]=trace
out.update(tests=65537,scope="Teaching model only. zlib decompression plus finite checks, no Rattle run.",zlib=zlib.ZLIB_RUNTIME_VERSION)
(v/'provenance/check.json').write_text(json.dumps(out,indent=2,ensure_ascii=False)+'\n')
