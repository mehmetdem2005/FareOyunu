import numpy as np
from scipy import ndimage as ndi
from PIL import Image, ImageDraw
import json, pathlib, sys
N=1536; SEED=341026; TARGET=1100000
out=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else 'out');out.mkdir(parents=True,exist_ok=True)
rng=np.random.default_rng(SEED)
z,x=np.mgrid[:N,:N].astype(np.float32)+.5

def noise(s):
    a=rng.standard_normal((s,s)).astype(np.float32)
    return ndi.map_coordinates(a,[(z/N*(s-1)),(x/N*(s-1))],order=3,mode='reflect').astype(np.float32)

def pathfield(points,values=None):
    from scipy.interpolate import CubicSpline, PchipInterpolator
    points=np.asarray(points,float)
    u=np.r_[0,np.cumsum(np.linalg.norm(np.diff(points,axis=0),axis=1))]
    t=np.linspace(0,u[-1],int(u[-1]*2)+1)
    xy=CubicSpline(u,points,axis=0,bc_type='natural')(t)
    hv=PchipInterpolator(u,values if values is not None else np.zeros(len(points)))(t)
    ix=np.clip(np.rint(xy[:,0]-.5).astype(int),0,N-1);iz=np.clip(np.rint(xy[:,1]-.5).astype(int),0,N-1)
    path=np.ones((N,N),bool);path[iz,ix]=False
    height=np.zeros((N,N),np.float32);height[iz,ix]=hv
    d,idx=ndi.distance_transform_edt(path,return_indices=True)
    return ndi.gaussian_filter(d.astype(np.float32),1.5),ndi.gaussian_filter(height[tuple(idx)],3)

# A single asymmetric rock island; west promontory and southwest recessed harbour.
poly=[(185,397),(100,355),(165,258),(320,210),(440,100),(620,135),(765,72),(900,151),(1070,117),(1190,230),(1330,255),(1390,400),(1325,535),(1440,690),(1370,835),(1410,1000),(1260,1100),(1190,1265),(1030,1320),(900,1430),(755,1350),(625,1280),(575,1170),(500,1120),(450,1195),(310,1250),(205,1150),(135,1010),(210,890),(155,760),(235,640),(170,540)]
im=Image.new('L',(N,N));ImageDraw.Draw(im).polygon(poly,fill=1);mask=np.asarray(im)>0
sd=(ndi.distance_transform_edt(mask)-ndi.distance_transform_edt(~mask)).astype(np.float32)
coast=sd+22*noise(18)+8*noise(47)+2.5*noise(130)
lo=float(coast.min());hi=float(coast.max());best=None
for _ in range(26):
    t=(lo+hi)/2; labs,k=ndi.label(coast>t); counts=np.bincount(labs.ravel());counts[0]=0
    main=int(counts.argmax()); area=int(counts[main]); err=abs(area-TARGET)
    if best is None or err<best[0]: best=(err,t,labs==main)
    if area>TARGET: lo=t
    else: hi=t
    if err==0: break
_,t,land=best
coast=coast-t
coast=np.where(land,np.maximum(coast,.0001),np.minimum(coast,-.0001)).astype(np.float32)
spine=[(485,300),(670,310),(780,425),(1010,385),(1115,540),(1060,740),(1160,915),(1000,1110)]
d,h=pathfield(spine,[178,283,337,375,318,253,280,158]); H=h*np.exp(-(d/190)**2)
for pts,hs,w in [([(780,425),(575,570),(355,620)],[300,210,105],105), ([(1010,385),(1200,315),(1320,410)],[330,270,165],100), ([(1060,740),(860,805),(710,970)],[240,175,95],130), ([(1000,1110),(820,1220),(750,1340)],[158,108,65],90)]:
    d,h=pathfield(pts,hs);H=np.maximum(H,h*np.exp(-(d/w)**2))
detail=12*noise(12)+5*noise(29)+2.2*noise(80)+.45*noise(220)+.10*noise(520)
H+=34+detail
east=np.clip((x-850)/450,0,1); north=np.clip((420-z)/350,0,1)
width=110-76*np.maximum(east,north*.6)
H=np.maximum(H,8)*np.clip(coast/width,0,1)**.82
river=[(900,570),(815,650),(765,725),(680,790),(600,890),(540,995),(495,1080),(460,1190),(405,1280)]
for pts,hs,wide,bed in [(river,[136,111,85,61,42,25,11,0,-12],95,11), ([(540,455),(575,535),(615,635),(680,790)],[118,94,78,61],55,5), ([(1130,680),(1055,760),(920,820),(765,725)],[130,104,95,85],48,5), ([(1190,620),(1250,690),(1325,755),(1450,800)],[150,91,35,-10],42,5)]:
    d,b=pathfield(pts,hs); valley=b+3+65*(d/wide)**1.45
    valley+=detail*.32
    H=H-np.logaddexp(0,(H-valley)/9)*9
    channel=b+np.maximum(0,d-bed)*1.1+detail*.10
    blend=np.clip((bed*2.4-d)/(bed*1.4),0,1);blend=blend*blend*(3-2*blend)
    H=H*(1-blend)+np.minimum(H,channel)*blend
dp=((x-410)/106)**2+((z-1050)/122)**2; mix=np.exp(-dp*1.5)
H=H*(1-mix)+np.minimum(H,8+.027*np.sqrt((x-410)**2+(z-1050)**2))*mix
r=((x-905)/95)**2+((z-295)/72)**2; a=np.exp(-r*2); H=H*(1-a)+np.minimum(H,166+3*noise(40))*a
pass_points=[(410,1050),(405,930),(465,810),(520,700),(565,615),(610,525),(650,420),(715,340),(810,300),(905,295)]
d,b=pathfield(pass_points,[8,22,37,55,72,95,115,136,153,170]);blend=np.exp(-(np.maximum(d-12,0)/34)**2)
H=H*(1-blend)+(b+np.clip(detail*.08,-1.5,1.5))*blend
H=ndi.gaussian_filter(H,1.8)
H=np.where(land,np.maximum(.15,H),-np.minimum(92,(-coast)*.28+.1)).astype(np.float32)
labels,n=ndi.label(land); areas=np.bincount(labels.ravel())[1:]; assert n==1,(n,sorted(areas)[-5:]);assert abs(land.sum()-TARGET)<5
assert np.isfinite(H).all() and np.array_equal(H>0,land)
np.save(out/'NE_height_1m_RF32.npy',H); H.astype('<f4').tofile(out/'NE_height_1m_RF32.raw')
import matplotlib;matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.colors import LightSource, LinearSegmentedColormap, Normalize
fig,ax=plt.subplots(figsize=(10,10),dpi=160);fig.patch.set_facecolor('#101d27')
landc=LinearSegmentedColormap.from_list('land',['#a4ac83','#b0aa8c','#968979','#c3b9a9','#f2eee4']); waterc=LinearSegmentedColormap.from_list('depth',['#223c4d','#50798a']);base=np.where(land[...,None],landc(Normalize(0,410)(H))[...,:3],waterc(Normalize(-92,0)(H))[...,:3]); shade=LightSource(azdeg=315,altdeg=45).hillshade(H,vert_exag=1,dx=1,dy=1)
base=np.clip(base*(.67+.55*shade[...,None]),0,1)
ax.imshow(base,extent=(0,N,N,0));ax.contour(x,z,H,levels=[0,50,100,150,200,250,300,350],colors='#272d30',linewidths=.35,alpha=.45)
ax.set_xticks(np.arange(0,N+1,256));ax.set_yticks(np.arange(0,N+1,256));ax.grid(alpha=.13,color='white');ax.tick_params(colors='#d7e1e7',labelsize=8)
for px,pz,tx,tz,label in [(410,1050,95,1340,'A  Liman havzasi'),(680,790,105,740,'B  Ana kanyon'),(905,295,825,90,'C  Gizli plato'),(1010,385,1140,145,'D  Ana sirt'),(1260,860,1210,1170,'E  Dogu ucurumlari'),(565,615,95,480,'F  Bati gecidi')]:
    ax.annotate(label,(px,pz),(tx,tz),color='white',fontsize=9,arrowprops=dict(arrowstyle='-',color='white',lw=.8),bbox=dict(boxstyle='round,pad=.28',fc='#172933',ec='#7c9198',alpha=.92))
ax.plot([80,280],[1455,1455],color='white',lw=3);ax.text(180,1435,'200 m',ha='center',color='white',fontsize=9)
ax.set_title('KUZEYDOGU ADASI / TOPOGRAFYA V1\nKara 1.10 km²  •  1 m tasarim gridi  •  Yalniz arazi',color='white',fontsize=15,pad=18);ax.set_xlabel('X (m)',color='white');ax.set_ylabel('Z (m, guney)',color='white');fig.tight_layout();fig.savefig(out/'NE_topography.png',facecolor=fig.get_facecolor());plt.close(fig)
gz,gx=np.gradient(H);slope=np.degrees(np.arctan(np.hypot(gx,gz)))
report={'seed':SEED,'grid':[N,N],'spacing_m':1,'land_m2':int(land.sum()),'connected_components':int(n),'elevation_min_m':float(H.min()),'elevation_max_m':float(H.max()),'land_slope_p50_deg':float(np.median(slope[land])),'land_slope_p95_deg':float(np.percentile(slope[land],95)),'pass_core_slope_p95_deg':float(np.percentile(slope[(d<4)&land],95)),'pass_core_land_fraction':float(land[d<4].mean()),'harbour_low_slope_area_m2':int(((dp<1)&land&(slope<10)).sum()),'harbour_anchor_xz':[410,1050],'harbour_anchor_height_m':float(H[1050,410]),'plateau_anchor_xz':[905,295],'plateau_anchor_height_m':float(H[295,905]),'data':'little-endian float32 metres; row=z south; cell centres at .5 m; sea datum 0','status':'design DEM only; no Godot import, no streaming/physics verification; no physical hydraulic or thermal erosion simulation'}
(out/'NE_report.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
