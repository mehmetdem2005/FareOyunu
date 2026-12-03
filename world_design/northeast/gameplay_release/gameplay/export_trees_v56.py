from parseblend import *
import random,math,json,io
from PIL import Image
from pathlib import Path
out=Path(os.environ['TREE_EXPORT_DIR']);out.mkdir(exist_ok=True,parents=True)
meshes=[]; imgs={}
for block in blocks:
 d=block[5]
 if block[0]==b'IM\0\0':
  name=st(get(d,'ID','name'))[2:];a=s.unpack('<Q',get(d,'Image','packedfiles')[:8])[0];pf=byaddr[get(byaddr[a][5],'ImagePackedFile','packedfile','Q')][5];raw=byaddr[get(pf,'PackedFile','data','Q')][5][:get(pf,'PackedFile','size','i')];imgs[name]=Image.open(io.BytesIO(raw)).copy()
 if block[0]!=b'ME\0\0':continue
 layers={}
 for k in ['vdata','pdata','ldata']:
  cd=get(d,'Mesh',k);raw=byaddr[get(cd,'CustomData','layers','Q')][5]
  for j in range(get(cd,'CustomData','totlayer','i')):
   l=raw[j*120:(j+1)*120];name=st(get(l,'CustomDataLayer','name'));layers[name]=byaddr[get(l,'CustomDataLayer','data','Q')][5]
 rest=np.frombuffer(layers['rest_position_tree'],'<f4').reshape(-1,3).copy(); corner=np.frombuffer(layers['.corner_vert'],'<i4'); uv=np.frombuffer(layers['UVMap'],'<f4').reshape(-1,2).copy();uv[:,1]=1-uv[:,1]
 offsets=np.frombuffer(byaddr[get(d,'Mesh','poly_offset_indices','Q')][5],'<i4');tri=np.array([[a,a+j,a+j+1] for a,b in zip(offsets[:-1],offsets[1:]) for j in range(1,b-a-1)],np.int32)
 print(st(get(d,'ID','name')),rest.min(0),rest.max(0),len(tri));meshes.append((rest,corner,uv,tri,offsets))
G={'asset':{'version':'2.0','generator':'Direct Blender 4.3 SDNA extraction; source seed deformation'},'scene':0,'scenes':[{'nodes':[]}],'nodes':[],'meshes':[],'materials':[],'textures':[],'images':[],'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}],'bufferViews':[],'accessors':[],'buffers':[{'byteLength':0}]};bin=bytearray()
def view(raw,target=None):
 while len(bin)%4:bin.append(0)
 i=len(G['bufferViews']);d={'buffer':0,'byteOffset':len(bin),'byteLength':len(raw)};bin.extend(raw)
 if target:d['target']=target
 G['bufferViews'].append(d);return i
def acc(a,typ,component=5126,target=34962):
 a=np.ascontiguousarray(a);d={'bufferView':view(a.tobytes(),target),'componentType':component,'count':len(a),'type':typ}
 if typ=='VEC3':d.update(min=a.min(0).tolist(),max=a.max(0).tolist())
 i=len(G['accessors']);G['accessors'].append(d);return i
def texture(im,alpha=False):
 im=im.convert('RGBA' if alpha else 'RGB');im.thumbnail((1024,1024),Image.Resampling.LANCZOS);f=io.BytesIO();im.save(f,format='PNG' if alpha else 'JPEG',**({} if alpha else {'quality':90}));idx=len(G['images']);G['images'].append({'bufferView':view(f.getvalue()),'mimeType':'image/png' if alpha else 'image/jpeg'});G['textures'].append({'sampler':0,'source':idx});return idx
def mat(name,diff,norm=None,arm=None,root=False,canopy=False):
 al=texture(imgs[diff],canopy);p={'baseColorTexture':{'index':al},'metallicFactor':0,'roughnessFactor':.88 if canopy else 1};m={'name':name,'pbrMetallicRoughness':p}
 if norm:m['normalTexture']={'index':texture(imgs[norm]),'scale':.8}
 if arm:
  a=imgs[arm].convert('RGB'); ar=np.asarray(a).copy();ar[:,:,1]=np.maximum(ar[:,:,1],int(.72*255));ar[:,:,2]=0;t=texture(Image.fromarray(ar));p['metallicRoughnessTexture']={'index':t};m['occlusionTexture']={'index':t,'strength':.8}
 if root:
  rr=np.asarray(imgs['Rough'].convert('L').resize((1024,1024))).copy();rr=np.maximum(rr,190);a=np.stack([np.full_like(rr,255),rr,np.zeros_like(rr)],-1);p['metallicRoughnessTexture']={'index':texture(Image.fromarray(a))}
 if canopy:m.update(alphaMode='MASK',alphaCutoff=.46,doubleSided=True)
 G['materials'].append(m)
mat('Root','Diffuse','nor_gl',root=True)
for k in ['trunk_a','bark','trunk_b']:mat(k,f'pine_tree_01_{k}_diff_1k.jpg',f'pine_tree_01_{k}_nor_gl_1k.jpg',f'pine_tree_01_{k}_arm_1k.jpg')
mat('Needles','canopy.png',canopy=True)
def deform(rest,seed,years):
 if seed==471 and years==30:return rest.copy()
 rng=random.Random(seed);variation=float(seed!=471);vary=lambda l,h:variation*rng.uniform(l,h)
 height=(years/30)**.5*(1+vary(-.10,.10));girth=(years/30)**.72*(1+vary(-.18,.25));crown=(years/30)**.58*(1+vary(-.18,.22));lean=vary(-.60,.60);twist=vary(-.32,.32);root_span=vary(-.20,.26);phase=rng.uniform(-math.pi,math.pi);age_shape=math.log(years/30)
 x,y,z=rest.T;r=np.hypot(x,y);a=np.arctan2(y,x);h=np.maximum(0,z)/10;outer=1-np.exp(-r*r/.25);root=np.exp(-np.maximum(z,0)*3);spread=girth+(crown-girth)*outer;spread*=1+root_span*root*outer*np.cos(2*a+phase);spread*=1+variation*outer*(.10*np.sin(a+z*.65+phase)+.065*np.cos(2*a-z*.35));turn=twist*(h+outer*.35*np.sin(z*.83+phase));stretch=height*(1+.07*age_shape*(1-h));sag=outer*r*(-.07*age_shape+variation*.075*np.sin(a+phase+z*.4));return np.stack([spread*(x*np.cos(turn)-y*np.sin(turn))+lean*h*h,spread*(y*np.cos(turn)+x*np.sin(turn))+lean*h*h*np.sin(phase),z*stretch+sag*np.minimum(1,h*2)],-1)
def primitive(i,seed,age,lod):
 rest,corner,uv,tri,offsets=meshes[i];v=deform(rest,seed,age);v=v[:,[0,2,1]];v[:,2]*=-1
 if lod and i==4:
  # keep both triangles per selected needle card; deterministic half canopy
  tri=tri.reshape(-1,2,3)[::2].reshape(-1,3)
 if lod and i not in (1,4):return None
 idx=corner[tri];t=v[idx];fn=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);norm=np.zeros_like(v)
 for j in range(3):np.add.at(norm,idx[:,j],fn)
 norm/=np.maximum(np.linalg.norm(norm,axis=1,keepdims=True),1e-10)
 co=tri.ravel();key=np.column_stack([corner[co],uv[co]]);uniq,inv=np.unique(key,axis=0,return_inverse=True);vi=uniq[:,0].astype(int)
 # normals on each card are independent by original vertex
 return {'attributes':{'POSITION':acc(v[vi].astype('<f4'),'VEC3'),'NORMAL':acc(norm[vi].astype('<f4'),'VEC3'),'TEXCOORD_0':acc(uniq[:,1:].astype('<f4'),'VEC2')},'indices':acc(inv.astype('<u4'),'SCALAR',5125,34963),'material':i}
variants=[(471,30),(832,12),(2191,18),(4187,25),(7301,33),(9083,42),(17011,52),(31019,65),(42061,6),(51137,9),(61231,15),(72139,22),(83177,36),(94253,48),(105019,72),(116009,85)]
for j,(seed,age) in enumerate(variants):
 for lod in (0,1):
  p=[a for i in range(5) if (a:=primitive(i,seed,age,lod)) is not None];name=f'Pine_{j}_LOD{lod}';G['meshes'].append({'name':name,'primitives':p});G['nodes'].append({'name':name,'mesh':len(G['meshes'])-1,'extras':{'seed':seed,'age':age,'lod':lod}});G['scenes'][0]['nodes'].append(len(G['nodes'])-1)
G['buffers'][0]['byteLength']=len(bin);js=json.dumps(G,separators=(',',':')).encode();js+=b' '*((-len(js))%4);bin.extend(b'\0'*((-len(bin))%4));raw=s.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(bin))+s.pack('<I4s',len(js),b'JSON')+js+s.pack('<I4s',len(bin),b'BIN\0')+bin;(out/'pine_seed_variants.glb').write_bytes(raw);print('GLB',len(raw), 'variants',variants)
