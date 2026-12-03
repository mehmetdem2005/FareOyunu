from pathlib import Path
import json, numpy as np, sys
p=Path(sys.argv[1]);g=p/'gameplay'
def write(f,s):Path(f).write_text(s)
# Bake source vegetation locations, using existing height and painted control maps. All positions fixed in data.
h=np.fromfile(p/'northeast/NE_height_1m_RF32.raw',dtype='<f4').reshape(1536,1536); c=np.fromfile(p/'northeast/paint/control.raw',dtype='<u4').reshape(1536,1536)
base=(c>>27)&31; overlay=(c>>22)&31; ids=np.where(((c>>14)&255)>127,overlay,base); gy,gx=np.gradient(h); slope=np.hypot(gx,gy)
rng=np.random.default_rng(551827); rows=[]
# Density follows the already-painted surface, not a uniform carpet. Keep cliffs and beaches naturally sparse.
grass_ids=[0,1,7,10,12,14,22]; scrub_ids=[0,1,2,7,8,10,11,12,13,14,17,22,23]
for kind,spacing in [(0,2.4),(1,7.5)]:
 z,x=np.mgrid[1:1534:spacing,1:1534:spacing]; x=x.ravel()+rng.uniform(-spacing*.43,spacing*.43,x.size);z=z.ravel()+rng.uniform(-spacing*.43,spacing*.43,z.size)
 xi=np.clip(x.astype(int),0,1534);zi=np.clip(z.astype(int),0,1534);mid=ids[zi,xi];y=h[zi,xi]
 allowed=(y>1.5)&(slope[zi,xi]<(0.82 if kind==0 else .58))
 probability=np.where(np.isin(mid,grass_ids if kind==0 else scrub_ids),.83 if kind==0 else .48,.16 if kind==0 else .035)
 probability=np.where(np.isin(mid,[4,6,19,20,21,24,26,27]),.008,probability)
 allowed&=rng.random(x.size)<probability
 for xx,zz,yy,mm in zip(x[allowed],z[allowed],y[allowed],mid[allowed]):
  if kind==0: variant=int(rng.integers(0,3));height=float(rng.uniform(.80,2.20)) if mm in grass_ids else float(rng.uniform(.45,1.25))
  else: variant=int(rng.integers(3,5));height=float(rng.uniform(2.0,4.8))
  rows.append((xx,zz,float(yy),variant,height,float(rng.uniform(0,2*np.pi))))
# Existing rock and tree exclusion computed offline, avoiding obvious interpenetration.
from scipy.spatial import cKDTree
scatter=json.loads((g/'assets/scatter.json').read_text());a=np.asarray(rows,dtype=np.float32);tree=np.array(scatter['trees']);rocks=np.array(scatter['rocks']);t=cKDTree(tree[:,[0,2]]);r=cKDTree(rocks[:,[0,2]]);td,ti=t.query(a[:,:2]);rd,ri=r.query(a[:,:2]);a=a[(td>np.maximum(1.5,tree[ti,4]*.18))&(rd>np.maximum(.8,rocks[ri,4]*.45))]
# Binary records sorted by world cell. 24 bytes per record, plus compact JSON index.
cell=np.floor(a[:,:2]/24).astype(int); order=np.lexsort((cell[:,0],cell[:,1]));a=a[order];cell=cell[order];index={};start=0
for i in range(1,len(a)+1):
 if i==len(a) or np.any(cell[i]!=cell[start]):index[f'{cell[start,0]},{cell[start,1]}']=[start,i-start];start=i
veg=g/'assets/vegetation';veg.mkdir(exist_ok=True);a.astype('<f4').tofile(veg/'layout.bin');write(veg/'layout.json',json.dumps({'cell_size':24,'records':len(a),'grass':int((a[:,3]<3).sum()),'shrubs':int((a[:,3]>=3).sum()),'cells':index},separators=(',',':')))
print('plants',len(a),'grass',int((a[:,3]<3).sum()),'shrubs',int((a[:,3]>=3).sum()),'cells',len(index))
