"""Repair duplicate provider authorities emitted by the pinned Godot exporter.
Exact binary XML format and expected provider names are checked, fail closed.
Preserve resource map, string indices and all other manifest bytes.
"""
import sys, struct, zipfile
from pathlib import Path

def fix_manifest(raw):
    data=bytearray(raw)
    u16=lambda p:struct.unpack_from("<H",data,p)[0]
    u32=lambda p:struct.unpack_from("<I",data,p)[0]
    assert u16(0)==3 and u32(4)==len(data)
    off=8
    strings=[]; positions=[]; providers={}; vulkan_fixed=set()
    while off<len(data):
        typ,hs,size=struct.unpack_from("<HHI",data,off)
        assert size>=8 and off+size<=len(data)
        if typ==1:
            count,styles,flags,start,_=struct.unpack_from("<IIIII",data,off+8)
            assert flags&256==0, "Expected UTF16 Android manifest"
            for i in range(count):
                p=off+start+u32(off+hs+i*4)
                n=u16(p); assert n<32768
                p+=2
                strings.append(bytes(data[p:p+2*n]).decode("utf-16le"))
                positions.append((p,n))
        elif typ==0x102 and strings[u32(off+20)]=="provider":
            start,stride,num=struct.unpack_from("<HHH",data,off+24)
            attrs={}
            for i in range(num):
                p=off+16+start+i*stride
                key=strings[u32(p+4)]
                if key in ("name","authorities"):
                    assert data[p+15]==3
                    attrs[key]=u32(p+16)
                    assert u32(p+8) in (0xffffffff,attrs[key])
            providers[strings[attrs["name"]]]=attrs["authorities"]
        elif typ==0x102 and strings[u32(off+20)]=="uses-feature":
            start,stride,num=struct.unpack_from("<HHH",data,off+24)
            attrs={}
            for i in range(num):
                p=off+16+start+i*stride
                attrs[strings[u32(p+4)]]=p
            p=attrs.get("name")
            name=strings[u32(p+16)] if p is not None and data[p+15]==3 else ""
            if name in ("android.hardware.vulkan.level","android.hardware.vulkan.version"):
                for key in ("required","version"):
                    p=attrs[key]
                    assert data[p+15]==3
                    value=strings[u32(p+16)]
                    assert u32(p+8) in (0xffffffff,u32(p+16))
                    if key=="required":
                        assert value in ("true","false")
                        kind=0x12; number=0xffffffff if value=="true" else 0
                    else:
                        kind=0x10; number=int(value,0)
                        assert number==(1 if name.endswith(".level") else 0x401000)
                    struct.pack_into("<I",data,p+8,0xffffffff)
                    data[p+15]=kind
                    struct.pack_into("<I",data,p+16,number)
                    print("FARE_VULKAN_FIX",name,key,value,hex(kind),hex(number))
                vulkan_fixed.add(name)
        off+=size
    assert off==len(data)
    assert vulkan_fixed=={"android.hardware.vulkan.level","android.hardware.vulkan.version"}
    file_idx=providers["androidx.core.content.FileProvider"]
    startup_idx=providers["androidx.startup.InitializationProvider"]
    assert file_idx!=startup_idx
    old=strings[startup_idx]
    assert old==strings[file_idx] and old.endswith(".fileprovider")
    new=old[:-len("fileprovider")]+"startup_init"
    p,n=positions[startup_idx]
    assert len(new.encode("utf-16le"))==2*n
    data[p:p+2*n]=new.encode("utf-16le")
    print("FARE_PROVIDER_FIX",old,"->",new)
    return bytes(data)

src,dst=map(Path,sys.argv[1:])
with zipfile.ZipFile(src) as a,zipfile.ZipFile(dst,"w") as b:
    for info in a.infolist():
        if info.filename.startswith("META-INF/") and info.filename.endswith((".SF",".RSA",".DSA",".EC","MANIFEST.MF")):
            continue
        raw=a.read(info)
        if info.filename=="AndroidManifest.xml":raw=fix_manifest(raw)
        b.writestr(info,raw)
