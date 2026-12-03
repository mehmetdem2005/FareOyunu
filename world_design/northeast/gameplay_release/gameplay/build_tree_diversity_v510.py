"""Offline crown re-authoring of the user's supplied pine meshes. No generated texture or new root geometry.
Variant 0 is unchanged. Other variants use coherent, age/seed specific crown shape fields and
remove complete branch/card components in matched lower whorl sectors; root/collar arrays remain exact.
"""
import json,struct,sys,math
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
source=Path(sys.argv[1]);out=Path(sys.argv[2]);raw=source.read_bytes();n=struct.unpack_from('<I',raw,12)[0];g=json.loads(raw[20:20+n]);buf=bytearray(raw[28+n:]);rows=[]
DT={5126:'<f4',5125:'<u4',5123:'<u2'};WIDTH={'SCALAR':1,'VEC2':2,'VEC3':3}
def view(i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];return a,v,v.get('byteOffset',0)+a.get('byteOffset',0)
def read(i):
 a,v,off=view(i);return np.frombuffer(buf,dtype=DT[a['componentType']],count=a['count']*WIDTH[a['type']],offset=off).reshape(a['count'],-1).copy()
def write(i,data):
 a,v,off=view(i);data=np.ascontiguousarray(data,dtype=DT[a['componentType']]);raw=data.tobytes();assert len(raw)<=v['byteLength'];buf[off:off+len(raw)]=raw;a['count']=len(data);v['byteLength']=len(raw)
 if 'min' in a:a['min']=data.min(0).tolist();a['max']=data.max(0).tolist()
def comp(v,f):
 _,inv=np.unique(v.round(5),axis=0,return_inverse=True);a=inv[f];edges=np.concatenate([a[:,[0,1]],a[:,[1,2]],a[:,[2,0]]]);N=int(inv.max())+1;_,labels=connected_components(coo_matrix((np.ones(len(edges)),(edges[:,0],edges[:,1])),shape=(N,N)).tocsr(),directed=False);return labels[inv]
# Deliberately different natural-looking profiles: narrow young, broad mature, open old, asymmetrical windswept.
vertical=[1.0,1.45,1.24,1.12,.95,.88,.75,.64,1.78,1.65,1.38,1.20,.93,.81,.60,.52]
styles=[(1,0,0,0),(0.67,.32,.08,.00),(1.30,-.13,.14,.08),(.84,.34,.18,.13),(1.41,-.22,.12,.05),(.94,.10,.28,.15),(1.24,-.37,.18,.25),(.83,-.26,.29,.30),(.62,.22,.08,.00),(.77,.31,.17,.07),(1.13,.22,.13,.02),(.95,.39,.18,.12),(1.44,-.38,.19,.12),(1.19,-.18,.30,.25),(.89,-.40,.32,.30),(1.35,-.28,.33,.34)]
# Keep original root/trunk and attachments, spatial warp acts progressively away from main stem.
for vid in range(16):
 near=g['meshes'][vid*2]; needle=next(p for p in near['primitives'] if g['materials'][p['material']]['name']=='Needles');nv=read(needle['attributes']['POSITION']);height=float(nv[:,1].max());radius=float(np.linalg.norm(nv[:,[0,2]],axis=1).max());scale,slope,asym,prune=styles[vid];seed=g['nodes'][vid*2]['extras']['seed'];rng=np.random.default_rng(seed);phase=float(rng.uniform(-math.pi,math.pi));phase2=float(rng.uniform(-math.pi,math.pi));wind=float(rng.uniform(-.2,.2))
 trunk=next(p for p in near['primitives'] if g['materials'][p['material']]['name']=='trunk_a');tv=read(trunk['attributes']['POSITION']);tf=read(trunk['indices']).reshape(-1,3);cut=float(tv[tf[tv[tf,1].min(1)<.28],1].max())+.002;power=vertical[vid]
 def warp(v):
  x,y,z=v.T;r=np.hypot(x,z);a=np.arctan2(z,x);h=np.clip(y/height,0,1.2);outer=1-np.exp(-(r/max(radius*.16,.05))**2)
  shape=scale+slope*(2*h-1)+asym*np.cos(a-phase)*(1.0-.42*h)+.055*np.sin(3*a+phase2+h*6)
  k=1+(shape-1)*outer;rot=.18*asym*np.sin(h*6+phase)*outer
  xx=k*(x*np.cos(rot)-z*np.sin(rot))+wind*radius*h*h*outer
  zz=k*(z*np.cos(rot)+x*np.sin(rot))+wind*radius*h*h*outer*math.sin(phase)
  yy=y+(.12*asym*height*np.cos(a-phase)+.035*height*slope)*outer*(1-h)
  # Shared monotonic trunk/crown height map: juvenile trees keep low whorls,
  # old trees have longer bare stems. Preserve the full baked base exactly.
  yy=np.where(yy>cut,cut+(height-cut)*np.maximum((yy-cut)/(height-cut),0)**power,yy)
  weight=np.clip((y-cut)/max(height*.12,.01),0,1);weight=weight*weight*(3-2*weight)
  return np.stack([x+(xx-x)*weight,y+(yy-y)*weight,z+(zz-z)*weight],-1).astype(np.float32)
 for lod in (0,1):
  mesh=g['meshes'][vid*2+lod];stats={}
  for p in mesh['primitives']:
   name=g['materials'][p['material']]['name'];f=read(p['indices']).reshape(-1,3);old=len(f)
   if vid==0 or name not in ('trunk_a','bark','trunk_b','Needles'):
    stats[name]=[old,old];continue
   at=p['attributes'];v=read(at['POSITION']);norm=read(at['NORMAL']);uv=read(at['TEXCOORD_0']);labels=comp(v,f)
   # Complete components, never random individual triangles. The same spatial pruning field is used for bark and cards.
   ids=np.unique(labels);keep=np.ones(len(ids),bool)
   for j,i in enumerate(ids):
    vv=v[labels==i];x,y,z=vv.mean(0);h=y/height;r=math.hypot(x,z)/radius;a=math.atan2(z,x)
    score=.53+.30*math.sin(3*a+phase+4*h)+.17*math.cos(7*h+phase2)
    # Lower, peripheral whorls only; preserve top and near-trunk branch attachments.
    if name!='trunk_a' and h<.74 and r>.19 and score<prune:keep[j]=False
   mask=keep[np.searchsorted(ids,labels[f[:,0]])];f=f[mask];assert len(f)>0
   # Transform normals with the local inverse-transpose of the common spatial field.
   moved=warp(v);eps=1e-3;J=np.stack([(warp(v+np.eye(3,dtype=np.float32)[i]*eps)-warp(v-np.eye(3,dtype=np.float32)[i]*eps))/(2*eps) for i in range(3)],axis=-1)
   newnorm=np.linalg.solve(np.transpose(J,(0,2,1)),norm[...,None])[...,0];newnorm/=np.maximum(np.linalg.norm(newnorm,axis=1,keepdims=True),1e-8);assert np.isfinite(newnorm).all()
   if name=='trunk_a':
    # Preserve original vertex order, indices and all baked collar data.
    base=v[:,1]<=cut;moved[base]=v[base];newnorm[base]=norm[base];write(at['POSITION'],moved);write(at['NORMAL'],newnorm);stats[name]=[old,old]
   else:
    used,inv=np.unique(f,return_inverse=True);write(at['POSITION'],moved[used]);write(at['NORMAL'],newnorm[used]);write(at['TEXCOORD_0'],uv[used]);write(p['indices'],inv.reshape(-1,1));stats[name]=[old,len(f)]
  rows.append({'variant':vid,'seed':seed,'age':g['nodes'][vid*2]['extras']['age'],'lod':lod,'profile':styles[vid],'vertical_profile':power,'triangles':stats})
g['asset']['generator']+='; V5.10 coherent crown styles';js=json.dumps(g,separators=(',',':')).encode();js+=b' '*((-len(js))%4);buf.extend(b'\0'*((-len(buf))%4));out.write_bytes(struct.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(buf))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(buf),b'BIN\0')+buf);out.with_name('tree_diversity_v510.json').write_text(json.dumps(rows,indent=2));print('TREE_DIVERSITY',[(r['variant'],r['age'],sum(x[1] for x in r['triangles'].values())) for r in rows if r['lod']==0])
