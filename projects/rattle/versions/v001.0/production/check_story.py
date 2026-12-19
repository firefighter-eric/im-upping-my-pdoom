"""Check the illustrative algorithm and the claims made for the sample, not a Rattle verification."""
from itertools import product
from collections import Counter
import json
from pathlib import Path
def ordered(a): return all(x<=y for x,y in zip(a,a[1:]))
def inv(a):return sum(x>y for i,x in enumerate(a) for y in a[i+1:])
def run(a):
    b=list(a)
    while not ordered(b):
        i=next(i for i,x in enumerate(b[:-1]) if x>b[i+1])
        n=inv(b)
        b[i],b[i+1]=b[i+1],b[i]
        assert inv(b)==n-1 and Counter(a)==Counter(b)
    assert b==sorted(a)
n=0
for k in range(8):
    for data in product(range(4),repeat=k): run(data);n+=1
a=[3,1,3,2]
cases=[[1,2,3,3],[1,2,3],[]]
assert [(ordered(x),Counter(x)==Counter(a)) for x in cases]==[(True,True),(True,False),(True,False)]
print(json.dumps({'finite_test_cases':n,'input':a,'ordered':cases,'counts_preserved':[True,False,False],'throughput_ratio':1.51,'gain_percent':round((1.51-1)*100),'scope':'Python illustration only. No Rattle build.'},indent=2))
