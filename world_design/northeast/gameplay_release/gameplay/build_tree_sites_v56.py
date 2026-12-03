"""Run on the original V5.5 scatter.json once; output a new file (never mutate input)."""
import json,random,sys
from pathlib import Path
d=json.loads(Path(sys.argv[1]).read_text());assert 'tree_sites' not in d and len(d['trees'])==400
rng=random.Random(94072356);ages=[30,12,18,25,33,42,52,65,6,9,15,22,36,48,72,85];sites=[]
for i,a in enumerate(d['trees']):
 seed=rng.randrange(1,2**31);rr=random.Random(seed);variant=(i%16 if i<16 else rr.choices(range(16),weights=[10,8,8,10,10,8,6,4,4,5,8,9,9,7,3,2])[0]);a[3]=variant;a[4]=round(a[4]*rr.uniform(.83,1.14),7);a[5]=rr.random()*6.283185307;sites.append({'id':i,'seed':seed,'age':ages[variant],'variant':variant})
d['tree_sites']=sites;Path(sys.argv[2]).write_text(json.dumps(d,separators=(',',':')))
