from pathlib import Path
import json,zlib
v=Path(__file__).resolve().parents[1]
out={}
for count,h in [(4,"78017bdab5e0d9a69d982400db141181"),(7,"78017bdab5e0d9a69dc4900093211ea1")]:
    s=zlib.decompress(bytes.fromhex(h)).decode()
    assert s=="加油"*count
    out[h]=s
for n in range(1,65537):
    k=1
    trace=[k]
    while k<n:
        q=min(k,n-k)
        assert 0<q<=k and k+q<=n
        k+=q
        trace.append(k)
    assert k==n
    if n in [7,701]:out[str(n)]=trace
out.update(tests=65536,scope="Teaching model only. zlib decompression plus finite checks, no Rattle run.",zlib=zlib.ZLIB_RUNTIME_VERSION)
(v/'provenance/check.json').write_text(json.dumps(out,indent=2,ensure_ascii=False)+'\n')
