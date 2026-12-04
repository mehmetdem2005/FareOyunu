#pragma once
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <algorithm>

namespace fare_p5 {
struct Query { float x,z,anchor; };
struct Hit { float height,nx,ny,nz; };
struct Region {
    const float *heights=nullptr;
    std::size_t count=0;
    int n=0;
    float spacing=0, ox=0, oz=0;
    // Conservative XZ occupancy mask: a nonzero cell means native fallback.
    const uint8_t *blocked=nullptr;
    std::size_t blocked_count=0;
    bool certified=false;
};
inline bool valid(const Region &r) {
    return r.certified && r.heights && r.blocked && r.n>0 && r.n<=2048 &&
        r.count==std::size_t(r.n+1)*(r.n+1) && r.blocked_count==std::size_t(r.n)*r.n &&
        std::isfinite(r.spacing) && r.spacing>0 && std::isfinite(r.ox) && std::isfinite(r.oz);
}
inline bool predict(const Region &r, const Query &q, Hit &out) {
    if (!valid(r) || !std::isfinite(q.x) || !std::isfinite(q.z) || !std::isfinite(q.anchor)) return false;
    const double lx=(double(q.x)-r.ox)/r.spacing, lz=(double(q.z)-r.oz)/r.spacing;
    if (!(lx>=0 && lz>=0 && lx<r.n && lz<r.n)) return false;
    const int x=int(lx), z=int(lz), stride=r.n+1;
    const double u=lx-x,v=lz-z, margin=std::max(.0002,.002/double(r.spacing));
    if (std::min({u,v,1-u,1-v})<=margin || std::abs(u-v)<=margin) return false;
    // Also check the retry ray's cell, including the region edge.
    const double rx=(double(q.x)+.007-r.ox)/r.spacing, rz=(double(q.z)+.011-r.oz)/r.spacing;
    if (!(rx>=0 && rz>=0 && rx<r.n && rz<r.n)) return false;
    if (r.blocked[z*r.n+x] || r.blocked[int(rz)*r.n+int(rx)]) return false;
    const double a=r.heights[r.n-z+x*stride], b=r.heights[r.n-z+(x+1)*stride];
    const double c=r.heights[r.n-z-1+x*stride], d=r.heights[r.n-z-1+(x+1)*stride];
    if (!std::isfinite(a)||!std::isfinite(b)||!std::isfinite(c)||!std::isfinite(d)) return false;
    const double dx=u>v?b-a:d-c, dz=u>v?d-b:c-a;
    const double h=a+u*dx+v*dz;
    const double nx=-dx/r.spacing,nz=-dz/r.spacing,inv=1/std::sqrt(1+nx*nx+nz*nz);
    if (!std::isfinite(h) || !std::isfinite(inv) || inv<=.18 ||
        h>=double(q.anchor)+.618 || h<=double(q.anchor)-.748) return false;
    out={float(h),float(nx*inv),float(inv),float(nz*inv)};
    return true;
}
} // namespace fare_p5
