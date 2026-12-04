#include "triangle_kernel.h"
#include <cassert>
#include <chrono>
#include <iostream>
#include <limits>
#include <random>
#include <vector>
using namespace fare_p5;
int main() {
    constexpr int n=512, s=n+1;
    std::vector<float> data(s*s);
    std::vector<uint8_t> blocked(n*n,0);
    std::mt19937 rng(81925);
    std::uniform_real_distribution<float> height(-.25f,.25f), uv(.05f,.95f);
    for(auto &h:data) h=height(rng);
    for(int z=100;z<116;++z) for(int x=100;x<116;++x) blocked[z*n+x]=1;
    data[n-30+30*s]=std::numeric_limits<float>::quiet_NaN();
    Region r{data.data(),data.size(),n,.5f,-256.f,-256.f,blocked.data(),blocked.size(),true};
    std::vector<Query> queries;
    for(int i=0;i<200000;++i) {
        int x=rng()%n,z=rng()%n;
        queries.push_back({r.ox+(x+uv(rng))*r.spacing,r.oz+(z+uv(rng))*r.spacing,0});
    }
    // Independent barycentric reference: do not use the candidate's gradients.
    int accepted=0, rejected=0; double worst=0, worst_normal=0;
    for(auto q:queries) {
        Hit hit{};
        if(!predict(r,q,hit)){++rejected;continue;}
        ++accepted;
        double lx=(double(q.x)-r.ox)/r.spacing,lz=(double(q.z)-r.oz)/r.spacing;
        int x=int(lx),z=int(lz);double u=lx-x,v=lz-z;
        double a=data[n-z+x*s],b=data[n-z+(x+1)*s],c=data[n-z-1+x*s],d=data[n-z-1+(x+1)*s];
        double expected=u>v?(1-u)*a+(u-v)*b+v*d:(1-v)*a+(v-u)*c+u*d;
        double e=std::abs(hit.height-expected);worst=std::max(worst,e);
        double ex=u>v?r.spacing:0,ez=u>v?0:r.spacing;
        double ey=u>v?b-a:c-a;
        double fx=r.spacing,fz=r.spacing,fy=d-a;
        double nx=ey*fz-ez*fy,ny=ez*fx-ex*fz,nz=ex*fy-ey*fx;
        if(ny<0){nx=-nx;ny=-ny;nz=-nz;}
        double norm=std::sqrt(nx*nx+ny*ny+nz*nz);
        worst_normal=std::max(worst_normal,std::max({std::abs(nx/norm-hit.nx),std::abs(ny/norm-hit.ny),std::abs(nz/norm-hit.nz)}));
    }
    assert(accepted>180000 && rejected>0 && worst<1e-6 && worst_normal<1e-6);
    Hit hit{}; Query safe{r.ox+4.11f,r.oz+5.21f,0};
    assert(!predict(r,{r.ox+50.1f,r.oz+50.2f,0},hit));
    assert(!predict(r,{r.ox+15.1f,r.oz+15.2f,0},hit));
    assert(!predict(r,{r.ox+4.f,r.oz+5.2f,0},hit));
    assert(!predict(r,{safe.x,safe.z,10},hit));
    assert(!predict(r,{NAN,0,0},hit));
    r.certified=false;assert(!predict(r,safe,hit));r.certified=true;
    volatile double checksum=0;
    std::vector<double> ns;
    for(int k=0;k<7;++k){
        auto start=std::chrono::steady_clock::now();
        for(auto q:queries) if(predict(r,q,hit)) checksum+=hit.height;
        auto end=std::chrono::steady_clock::now();
        ns.push_back(std::chrono::duration<double,std::nano>(end-start).count()/queries.size());
    }
    std::sort(ns.begin(),ns.end());
    std::cout<<"P5_NATIVE_KERNEL_PASS accepted="<<accepted<<" rejected="<<rejected<<" max_height_error="<<worst<<" max_normal_error="<<worst_normal<<" median_ns_per_attempt="<<ns[3]<<" checksum="<<checksum<<"\n";
}
