import struct as s, numpy as np
from pathlib import Path
import os
b=Path(os.environ['TREE_BLEND_SOURCE']).read_bytes(); blocks=[]; p=12
while p+24<=len(b):
 code,size,addr,sdna,n=s.unpack_from('<4siQii',b,p); d=b[p+24:p+24+size]; blocks.append((code,size,addr,sdna,n,d));p+=24+size
 if code==b'ENDB':break
D=next(x[5] for x in blocks if x[0]==b'DNA1');p=8;nn=s.unpack_from('<I',D,p)[0];p+=4
names=[]
for i in range(nn):q=D.index(b'\0',p);names.append(D[p:q].decode());p=q+1
p=(p+3)&~3;assert D[p:p+4]==b'TYPE';p+=4;nt=s.unpack_from('<I',D,p)[0];p+=4;types=[]
for i in range(nt):q=D.index(b'\0',p);types.append(D[p:q].decode());p=q+1
p=(p+3)&~3;assert D[p:p+4]==b'TLEN';p+=4;lengths=s.unpack_from('<'+'H'*nt,D,p);p+=nt*2;p=(p+3)&~3;assert D[p:p+4]==b'STRC';p+=4;ns=s.unpack_from('<I',D,p)[0];p+=4;structs=[];bytype={}
import re
for i in range(ns):
 t,n=s.unpack_from('<HH',D,p);p+=4;fields=[];off=0
 for j in range(n):
  ft,fn=s.unpack_from('<HH',D,p);p+=4;name=names[fn];count=np.prod([int(x) for x in re.findall(r'\[(\d+)\]',name)],dtype=int);size=(8 if '*' in name.split('[')[0] else lengths[ft])*count;fields.append((types[ft],name,off,int(size)));off+=size
 structs.append((types[t],fields,lengths[t]));bytype[types[t]]=structs[-1]
byaddr={x[2]:x for x in blocks if x[2]}
def field(typ,n):return next(f for f in bytype[typ][1] if f[1].lstrip('*').split('[')[0]==n)
def get(d,typ,n,fmt=None):
 t,k,o,z=field(typ,n);v=d[o:o+z];return s.unpack('<'+fmt,v)[0] if fmt else v
def st(d):return d.split(b'\0')[0].decode(errors='replace')
if __name__=='__main__':
 from collections import Counter
 print(Counter(x[0] for x in blocks).most_common(20))
 for typ in ['ID','Object','Mesh','CustomData','CustomDataLayer','Image','PackedFile','ImagePackedFile','Material']:
  print(typ,bytype[typ]);
 for x in blocks:
  if x[0] in (b'OB\0\0',b'ME\0\0',b'IM\0\0',b'MA\0\0'):
   print(x[:5],st(get(x[5],'ID','name')), 'type',structs[x[3]][0])
