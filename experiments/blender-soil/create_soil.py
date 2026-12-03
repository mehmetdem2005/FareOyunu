# Run with Blender --background --factory-startup --python create_soil.py -- output_directory
import bpy, numpy as np, math, pathlib, sys, json, hashlib
from mathutils import noise, Vector
out=pathlib.Path(sys.argv[sys.argv.index('--')+1]).resolve()
out.mkdir(parents=True,exist_ok=True)
N=1024
rng=np.random.default_rng(82171)
y,x=np.mgrid[0:N,0:N].astype(np.float32)/N
def field(k):
    grid=rng.random((k,k),dtype=np.float32)
    u=x*k; v=y*k
    i=u.astype(np.int32); j=v.astype(np.int32)
    a=u-i; b=v-j
    a=a*a*(3-2*a); b=b*b*(3-2*b)
    return ((1-a)*(1-b)*grid[j%k,i%k]+a*(1-b)*grid[j%k,(i+1)%k]+(1-a)*b*grid[(j+1)%k,i%k]+a*b*grid[(j+1)%k,(i+1)%k]).astype(np.float32)
def unit(a):
    return np.clip((a-np.percentile(a,2))/(np.percentile(a,98)-np.percentile(a,2)+1e-8),0,1)
def fb(freqs,weights):
    return sum(w*field(k) for k,w in zip(freqs,weights))/sum(weights)
broad=unit(fb([3,7,15,29],[.52,.27,.14,.07]))
clods=unit(fb([27,53,101,197],[.40,.30,.20,.10]))
fine=unit(fb([139,263,511,1024],[.36,.30,.21,.13]))
grain=unit(.55*field(511)+.45*rng.random((N,N),dtype=np.float32))
# Rounded and angular small pebbles: toroidal stamping; all distances are periodic.
stones=np.zeros((N,N),np.float32)
stone_tone=np.zeros_like(stones)
for _ in range(1650):
    cx,cy=rng.uniform(0,N,2); r=float(np.clip(rng.lognormal(1.02,.64),1.0,15))
    aspect=rng.uniform(.48,1); angle=rng.uniform(0,2*np.pi); phase=rng.uniform(0,2*np.pi)
    reach=int(np.ceil(r*1.6))+2
    xx=np.arange(int(cx)-reach,int(cx)+reach+1); yy=np.arange(int(cy)-reach,int(cy)+reach+1)
    dx,dy=np.meshgrid(xx-cx,yy-cy)
    u=(dx*np.cos(angle)+dy*np.sin(angle))/r; v=(-dx*np.sin(angle)+dy*np.cos(angle))/(r*aspect)
    theta=np.arctan2(v,u); rho=np.sqrt(u*u+v*v)/(1+.13*np.cos(theta*3+phase)+.07*np.sin(theta*5+phase))
    mask=np.clip((1-rho)*3,0,1); dome=np.sqrt(np.maximum(0,1-rho*rho))*mask
    ix=np.ix_(yy%N,xx%N); prev=stones[ix]; new=dome*rng.uniform(.48,1)
    stone_tone[ix]=np.where(new>prev,mask*rng.uniform(.45,1),stone_tone[ix])
    stones[ix]=np.maximum(prev,new)
# Muted mineral/organic soil color, no baked directional lighting.
t=unit(.20*broad+.52*clods+.28*fine)
palette=np.array([[.205,.126,.072],[.285,.184,.112],[.365,.253,.166],[.443,.327,.228],[.525,.412,.304]],np.float32)
def ramp(t,p):
    z=np.clip(t,0,1)*(len(p)-1); i=np.minimum(z.astype(np.int32),len(p)-2); f=(z-i)[...,None]
    return p[i]*(1-f)+p[i+1]*f
rgb=ramp(t,palette)
rgb*= (.87+.26*grain)[...,None]
rock=ramp(unit(.48*stone_tone+.32*clods+.20*fine),np.array([[.22,.18,.14],[.36,.31,.25],[.51,.46,.38]],np.float32))
blend=np.clip(stones*1.4,0,1)[...,None]
rock*= (.88+.24*fine)[...,None]
rgb=np.clip(rgb*(1-blend)+rock*blend,0,1)
height=.45*clods+.15*broad+.13*fine+.07*grain+.20*stones
# Derivatives across wrapped tile: tangent-space OpenGL +Y.
gx=(np.roll(height,-1,axis=1)-np.roll(height,1,axis=1))*.5
gy=(np.roll(height,-1,axis=0)-np.roll(height,1,axis=0))*.5
normal=np.stack([-gx*5.2,-gy*5.2,np.ones_like(gx)],axis=-1)
normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
normal=normal*.5+.5
# Use Blender Image API for image generation and material setup.
# rgb is defined in sRGB; convert to linear before Blender saves sRGB PNG.
def srgb_to_linear(a):
    return np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4)
def save_image(name,a,color):
    im=bpy.data.images.new(name,width=a.shape[1],height=a.shape[0],alpha=False,float_buffer=False)
    im.colorspace_settings.name='sRGB' if color else 'Non-Color'
    rgba=np.ones((a.shape[0],a.shape[1],4),np.float32)
    # Blender byte image pixel setters store encoded RGB values for byte images.
    rgba[:,:,:3]=a
    im.pixels.foreach_set(rgba.ravel())
    im.update()
    im.filepath_raw=str(out/(name+'.png')); im.file_format='PNG'; im.save()
    im.pack()
    return im
albedo=save_image('soil_albedo_1k',rgb,True)
nmap=save_image('soil_normal_gl_1k',normal,False)
# Unlit 2x2 inspection image proves tile layout without illumination/shadows.
preview=save_image('soil_tile_preview_2x2',np.tile(rgb,(2,2,1)),True)
bpy.ops.wm.read_factory_settings(use_empty=True)
# Load and pack the generated maps into standalone editable material file.
albedo=bpy.data.images.load(str(out/'soil_albedo_1k.png')); albedo.colorspace_settings.name='sRGB'; albedo.pack()
nmap=bpy.data.images.load(str(out/'soil_normal_gl_1k.png')); nmap.colorspace_settings.name='Non-Color'; nmap.pack()
mat=bpy.data.materials.new('Mobile Soil | 2 samples'); mat.use_nodes=True
nodes=mat.node_tree.nodes; links=mat.node_tree.links; nodes.clear()
uv=nodes.new('ShaderNodeTexCoord'); uv.location=(-720,100)
tex=nodes.new('ShaderNodeTexImage'); tex.image=albedo; tex.extension='REPEAT'; tex.location=(-450,200)
nor=nodes.new('ShaderNodeTexImage'); nor.image=nmap; nor.extension='REPEAT'; nor.location=(-450,-100)
nm=nodes.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value=.8; nm.location=(-160,-100)
p=nodes.new('ShaderNodeBsdfPrincipled'); p.location=(100,200); p.inputs['Roughness'].default_value=.86; p.inputs['Metallic'].default_value=0
o=nodes.new('ShaderNodeOutputMaterial'); o.location=(450,200)
links.new(uv.outputs['UV'],tex.inputs['Vector']); links.new(uv.outputs['UV'],nor.inputs['Vector'])
links.new(tex.outputs['Color'],p.inputs['Base Color']); links.new(nor.outputs['Color'],nm.inputs['Color']); links.new(nm.outputs['Normal'],p.inputs['Normal']); links.new(p.outputs['BSDF'],o.inputs['Surface'])
bpy.ops.mesh.primitive_plane_add(size=1)
obj=bpy.context.object; obj.name='One meter soil tile'; obj.data.materials.append(mat)
# No lamps, no displacement, no geometry beyond one plane.
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Mobile_Soil.blend'))
# Explicit checks and report.
assert len([n for n in nodes if n.type=='TEX_IMAGE'])==2
assert not [o for o in bpy.data.objects if o.type=='LIGHT']
assert np.isfinite(rgb).all() and np.isfinite(normal).all()
assert np.max(np.abs(np.linalg.norm(normal*2-1,axis=-1)-1))<1e-5
def edge_ratio(a):
    edge=(np.mean(np.abs(a[:,0]-a[:,-1]))+np.mean(np.abs(a[0]-a[-1])))/2
    inner=(np.mean(np.abs(np.diff(a,axis=0)))+np.mean(np.abs(np.diff(a,axis=1))))/2
    return float(edge/inner)
ratios={'albedo':edge_ratio(rgb),'normal':edge_ratio(normal)}
assert max(ratios.values())<1.6, ratios
report={'blender':bpy.app.version_string,'size':N,'seed':82171,'edge_ratio':ratios,'texture_samples':2,'roughness':.86,'metallic':0,'lights':0,'displacement':False,'estimated_rgba8_with_mips_bytes':11184808,'files':{}}
for f in sorted(out.glob('*')):
    if f.is_file(): report['files'][f.name]={'bytes':f.stat().st_size,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()}
(out/'report.json').write_text(json.dumps(report,indent=2))
(out/'README.txt').write_text('Original procedural dry soil, 1 meter tile. 1024 square sRGB albedo + OpenGL tangent normal (linear). Use albedo only for lowest GPU cost; normal optional; roughness constant 0.86 and metallic 0. No displacement, parallax or AO map. PNG size is not GPU memory. Use mipmaps and mobile texture compression after importing into Godot. No changes to P18. Preview is a flat 2x2 albedo tile, not a lit render.\n')
print('SOIL_ASSET_OK',json.dumps(report))
