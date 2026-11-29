"""Bounded offline numerical reference. No runtime/editor integration."""
import math

def _point_segment(p,a,b):
    dx,dy=b[0]-a[0],b[1]-a[1]
    t=max(0.,min(1.,((p[0]-a[0])*dx+(p[1]-a[1])*dy)/(dx*dx+dy*dy)))
    return math.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dy)

def _segment_distance(a,b,c,d):
    def cross(p,q,r): return (q[0]-p[0])*(r[1]-p[1])-(q[1]-p[1])*(r[0]-p[0])
    if cross(a,b,c)*cross(a,b,d)<0 and cross(c,d,a)*cross(c,d,b)<0:
        return 0.
    return min(_point_segment(a,c,d),_point_segment(b,c,d),_point_segment(c,a,b),_point_segment(d,a,b))

def _validate_path(points,radius):
    # Conservative reference: reject nonadjacent overlapping influence
    # and near reversals rather than assign conflicting longitudinal heights.
    for a,b,c in zip(points,points[1:],points[2:]):
        u=(b[0]-a[0],b[1]-a[1]); v=(c[0]-b[0],c[1]-b[1])
        if (u[0]*v[0]+u[1]*v[1])/(math.hypot(*u)*math.hypot(*v)) < -0.7071067811865476:
            raise ValueError("near reversal")
    for i in range(len(points)-1):
        for j in range(i+2,len(points)-1):
            if _segment_distance(points[i],points[i+1],points[j],points[j+1]) < 2*radius:
                raise ValueError("overlapping path")

def plan(grid, width, height, spacing, points, radius, rise, profile=0):
    if width<1 or height<1 or len(grid)!=width*height or not math.isfinite(spacing) or spacing<=0:
        raise ValueError("grid")
    if not 2<=len(points)<=64 or not math.isfinite(radius) or radius<2*spacing or radius>24 or not math.isfinite(rise) or abs(rise)>40 or profile not in (0,1,2,3):
        raise ValueError("limits")
    seg=[]; length=0.
    for a,b in zip(points,points[1:]):
        if not all(math.isfinite(v) and abs(v)<=1e7 for v in (*a,*b)): raise ValueError("point")
        dx,dy=b[0]-a[0],b[1]-a[1]; d=math.hypot(dx,dy)
        if d<spacing: raise ValueError("segment")
        seg.append((a,dx,dy,d,length)); length+=d
    if length>256: raise ValueError("length")
    _validate_path(points,radius)
    x0=max(0,math.floor((min(p[0] for p in points)-radius)/spacing)); x1=min(width-1,math.ceil((max(p[0] for p in points)+radius)/spacing))
    y0=max(0,math.floor((min(p[1] for p in points)-radius)/spacing)); y1=min(height-1,math.ceil((max(p[1] for p in points)+radius)/spacing))
    if (x1-x0+1)*(y1-y0+1)*len(seg)>2_000_000: raise ValueError("work")
    for px,py in (points[0],points[-1]):
        ix,iy=round(px/spacing),round(py/spacing)
        if not (0<=ix<width and 0<=iy<height) or not math.isfinite(grid[iy*width+ix]): raise ValueError("endpoint")
    base=grid[round(points[0][1]/spacing)*width+round(points[0][0]/spacing)]
    out={}
    def smooth(t): return t*t*(3-2*t)
    for y in range(y0,y1+1):
        for x in range(x0,x1+1):
            old=grid[y*width+x]
            if not math.isfinite(old): continue
            best=(math.inf,0.)
            for a,dx,dy,d,offset in seg:
                px,py=x*spacing-a[0],y*spacing-a[1]
                u=max(0.,min(1.,(px*dx+py*dy)/(d*d)))
                dist=math.hypot(px-u*dx,py-u*dy)
                if dist<best[0]: best=(dist,(offset+u*d)/length)
            dist,t=best
            if dist>=radius: continue
            p=t if profile==0 else smooth(t) if profile==1 else smooth(max(0.,min(1.,(t-.375)*4 if profile==2 else t*2)))
            value=old+(base+rise*p-old)*(1-smooth(dist/radius))
            if value!=old: out[y*width+x]=value
    return out
