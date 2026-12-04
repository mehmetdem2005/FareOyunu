#include "fare_native_profiler.h"
#include <cassert>
#include <chrono>
#include <thread>
#include <vector>
int main(){
    using namespace fare_prof;
    { FARE_PROFILE(clipmap_snap); }
    assert(counters[clipmap_snap].calls.load()==0);
    enabled=true;
    {
        FARE_PROFILE(terrain_physics_tick);
        { FARE_PROFILE(clipmap_snap); std::this_thread::sleep_for(std::chrono::milliseconds(2)); }
    }
    auto &parent=counters[terrain_physics_tick];
    auto &child=counters[clipmap_snap];
    assert(parent.calls==1 && child.calls==1);
    assert(parent.inclusive_ns>=child.inclusive_ns);
    assert(parent.self_ns+child.inclusive_ns==parent.inclusive_ns);
    std::vector<std::thread> workers;
    for(int i=0;i<4;i++) workers.emplace_back([]{for(int j=0;j<10000;j++){FARE_PROFILE(height_query);}});
    for(auto &w:workers) w.join();
    assert(counters[height_query].calls==40000);
    uint64_t sum=0;
    for(auto &v:counters[height_query].histogram) sum+=v.load();
    assert(sum==40000);
    enabled=false;
    { FARE_PROFILE(height_query); }
    assert(counters[height_query].calls==40000);
}
