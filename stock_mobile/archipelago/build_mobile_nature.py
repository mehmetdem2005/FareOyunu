"""Build bounded textured game meshes offline; no downloaded scan geometry."""
import math, random, struct, json, pathlib, hashlib, sys
from PIL import Image, ImageDraw
from math import sin,cos,pi,sqrt
OUT=pathlib.Path(sys.argv[1]); OUT.mkdir(parents=True,exist_ok=True)
def add(a,b): return tuple(x+y for x,y in zip(a,b))
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def mul(a,s): return tuple(x*s for x in a)
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(a):
    n=sqrt(sum(x*x for x in a))
    return mul(a,1/n) if n>1e-9 else (0,1,0)
class Mesh:
    def __init__(self): self.p=[];self.n=[];self.uv=[];self.i=[]
    def vert(self,p,n,uv):
        i=len(self.p);self.p.append(p);self.n.append(unit(n));self.uv.append(uv);return i
    def tri(self,a,b,c): self.i.extend((a,b,c))
    def tube(self,a,b,r0,r1,sides,repeat=1):
        axis=unit(sub(b,a)); u=unit(cross(axis,(0,0,1) if abs(axis[2])<.9 else (1,0,0)));v=cross(axis,u)
        k=len(self.p)
        for j in range(2):
            for i in range(sides+1):
                t=2*pi*i/sides; normal=add(mul(u,cos(t)),mul(v,sin(t)))
                self.vert(add((a,b)[j],mul(normal,(r0,r1)[j])),normal,(i/sides,j*repeat))
        for i in range(sides):
            x=k+i;y=x+sides+1
            self.tri(x,x+1,y);self.tri(x+1,y+1,y)
    def card(self,a,b,width,angle):
        axis=unit(sub(b,a)); u=unit(cross(axis,(0,1,0) if abs(axis[1])<.95 else (1,0,0)));v=cross(axis,u)
        side=mul(add(mul(u,cos(angle)),mul(v,sin(angle))),width/2)
        normal=unit(cross(side,axis));k=len(self.p)
        for p,uv in [(sub(a,mul(side,.34)),(0,1)),(add(a,mul(side,.34)),(1,1)),(add(b,side),(1,0)),(sub(b,side),(0,0))]:
            self.vert(p,normal,uv)
        self.tri(k,k+1,k+2);self.tri(k,k+2,k+3)
def png_textures():
    rng=random.Random(180)
    for kind in ["bark","stone"]:
        im=Image.new("RGB",(256,256)); pixels=im.load()
        for y in range(256):
            for x in range(256):
                if kind=="bark":
                    value=12*sin(x*.47+2*sin(y*.038))+10*sin(x*.12+sin(y*.027))+rng.uniform(-12,12);base=(87,65,46)
                else:
                    value=15*sin(x*.09+y*.11)+10*sin(x*.25-y*.07)+rng.uniform(-13,13);base=(112,111,101)
                pixels[x,y]=tuple(max(0,min(255,int(v+value))) for v in base)
        im.save(OUT/(kind+".png"),optimize=True)
    for kind in ["pine","leaf"]:
        im=Image.new("RGBA",(512,512),(35,65,28,0));d=ImageDraw.Draw(im)
        rng=random.Random(872 if kind=="pine" else 325)
        d.line((256,505,256,22),fill=(91,72,45,255),width=9)
        for i in range(18):
            y=470-i*24; width=int(220*(1-i/20)**.65)
            for side in [-1,1]:
                ex=256+side*width;ey=y-rng.randint(45,90)
                d.line((256,y,ex,ey),fill=(80,70,39,255),width=4)
                for j in range(22 if kind=="pine" else 12):
                    t=(j+1)/(23 if kind=="pine" else 13)
                    x=256+(ex-256)*t; yy=y+(ey-y)*t
                    for sign in [-1,1]:
                        length=rng.randint(14,43) if kind=="pine" else rng.randint(17,34)
                        px=x+side*length*.65;py=yy+sign*length
                        c=(rng.randint(33,65),rng.randint(75,126),rng.randint(27,53),255)
                        if kind=="pine": d.line((x,yy,px,py),fill=c,width=rng.randint(2,4))
                        else: d.ellipse((px-10,py-8,px+11,py+9),fill=c)
        im.save(OUT/(kind+".png"),optimize=True)
def tree(kind,lod):
    wood,leaf=Mesh(),Mesh(); rng=random.Random(392 if kind=="pine" else 648)
    trunk=[(0,0,0),(.012,.25,-.01),(-.012,.5,.012),(.01,.75,.02),(0,1,0)]
    sides=[10,6,4][lod]
    for j in range(4):
        wood.tube(trunk[j],trunk[j+1],.026*(1-j/4)+.002,.026*(1-(j+1)/4)+.001,sides,2)
    levels=9 if kind=="pine" else 7
    for row in range(levels):
        h=.22+row*(.72/(levels-1))
        for j in range(7):
            angle=j*2*pi/7+row*2.39+rng.uniform(-.16,.16)
            reach=(.35*(1-h)**.68 if kind=="pine" else .29*sin(pi*(.18+.73*(h-.22)/.72))) * rng.uniform(.82,1.13)
            rise=rng.uniform(.025,.075) if kind=="pine" else rng.uniform(.08,.18)
            a=(0,h,0);b=(cos(angle)*reach,h+rise,sin(angle)*reach)
            if j % [1,2,3][lod]!=0 or (lod==2 and (row%2!=0 or j==6)): continue
            mid=add(a,mul(sub(b,a),.57))
            wood.tube(a,mid,.008*(1-h)+.002,.003, [6,4,3][lod])
            if lod==0: wood.tube(mid,b,.003,.001,4)
            width=max(.046,reach*(.75 if kind=="pine" else 1.15))
            leaf.card(mid,b,width,.20);leaf.card(mid,b,width,1.72)
            if lod==0:
                for off in [-.55,.55]:
                    tip=(b[0]+cos(angle+off)*reach*.37,b[1]+.035,b[2]+sin(angle+off)*reach*.37)
                    leaf.card(mid,tip,width*.67,.7)
    leaf.card((0,.85,0),(0,1.02,0),.13,0);leaf.card((0,.85,0),(0,1.02,0),.13,pi/2)
    return [wood,leaf],["bark",kind]
def rock(lod):
    m=Mesh();sectors=[16,10,6][lod]; rings=[7,4,3][lod]
    for j in range(rings+1):
        phi=pi*j/rings
        for i in range(sectors+1):
            theta=2*pi*i/sectors
            r=1+.13*sin(theta*3+phi*2)+.09*cos(theta*5-phi*4)
            x=.58*sin(phi)*cos(theta)*r;z=.42*sin(phi)*sin(theta)*r;y=(1+cos(phi))*.5*r
            if j==0:y=1
            if j==rings:y=0
            m.vert((x,y,z),unit((x,(y-.5)*1.2,z)),(i/sectors,j/rings))
    for j in range(rings):
        for i in range(sectors):
            a=j*(sectors+1)+i;b=a+sectors+1
            if j!=0:m.tri(a,a+1,b)
            if j!=rings-1:m.tri(a+1,b+1,b)
    return [m],["stone"]
def export(name,meshes,kinds):
    binary=bytearray(); views=[];accessors=[];images=[];textures=[];materials=[];prims=[]
    def view(data,target=None):
        while len(binary)%4:binary.append(0)
        item={"buffer":0,"byteOffset":len(binary),"byteLength":len(data)}
        if target:item["target"]=target
        binary.extend(data);views.append(item);return len(views)-1
    def accessor(values,typ,comp,target):
        n={"VEC3":3,"VEC2":2,"SCALAR":1}[typ]
        vals=values if n==1 else [v for a in values for v in a]
        fmt="f" if comp==5126 else "I"
        a={"bufferView":view(struct.pack("<"+str(len(vals))+fmt,*vals),target),"componentType":comp,"count":len(values),"type":typ}
        if typ=="VEC3":
            a.update(min=[min(v[i] for v in values) for i in range(3)],max=[max(v[i] for v in values) for i in range(3)])
        accessors.append(a);return len(accessors)-1
    for mesh,kind in zip(meshes,kinds):
        image=(OUT/(kind+".png")).read_bytes()
        images.append({"bufferView":view(image),"mimeType":"image/png"});textures.append({"source":len(images)-1})
        mat={"name":kind,"pbrMetallicRoughness":{"baseColorTexture":{"index":len(textures)-1},"metallicFactor":0,"roughnessFactor":.88}}
        if kind in ["pine","leaf"]:mat.update(alphaMode="MASK",alphaCutoff=.42,doubleSided=True)
        materials.append(mat)
        prims.append({"attributes":{"POSITION":accessor(mesh.p,"VEC3",5126,34962),"NORMAL":accessor(mesh.n,"VEC3",5126,34962),"TEXCOORD_0":accessor(mesh.uv,"VEC2",5126,34962)},"indices":accessor(mesh.i,"SCALAR",5125,34963),"material":len(materials)-1,"mode":4})
    d={"asset":{"version":"2.0","generator":"Fare mobile nature"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"name":name,"mesh":0}],"meshes":[{"primitives":prims}],"materials":materials,"images":images,"textures":textures,"bufferViews":views,"accessors":accessors,"buffers":[{"byteLength":len(binary)}]}
    j=json.dumps(d,separators=(",",":")).encode();j+=b" "*((-len(j))%4);binary.extend(b"\0"*((-len(binary))%4))
    data=struct.pack("<4sII",b"glTF",2,12+8+len(j)+8+len(binary))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(binary),b"BIN\0")+binary
    file=OUT/(name+".glb");file.write_bytes(data)
    return {"triangles":sum(len(m.i)//3 for m in meshes),"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest(),"surfaces":len(meshes)}
png_textures()
report={}
limits={"pine_tree_01":[1900,650,220],"island_tree_03":[1800,650,220],"boulder_01":[300,100,40]}
for id,caps in limits.items():
    report[id]=[]
    for lod,cap in enumerate(caps):
        meshes,kinds=rock(lod) if id=="boulder_01" else tree("pine" if id=="pine_tree_01" else "leaf",lod)
        result=export(id+"_lod"+str(lod),meshes,kinds)
        assert 0<result["triangles"]<=cap,(id,lod,result,cap)
        assert result["bytes"]<800000,(id,lod,result)
        report[id].append(result)
    assert report[id][0]["triangles"]>report[id][1]["triangles"]>report[id][2]["triangles"],id
for name in ["bark","stone","pine","leaf"]:(OUT/(name+".png")).unlink()
(OUT/"mobile_nature.json").write_text(json.dumps(report,indent=2))
assert sum(v["bytes"] for a in report.values() for v in a)<5000000
print("ARCHIPELAGO_MOBILE_ASSETS_OK",json.dumps(report),flush=True)
