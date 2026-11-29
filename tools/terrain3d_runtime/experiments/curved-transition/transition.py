"""Bounded offline numerical reference. No runtime/editor integration."""
import math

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
