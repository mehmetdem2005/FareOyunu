#pragma once
#include <atomic>
#include <array>
#include <chrono>
#include <cstdint>
#include <mutex>
#include <thread>
#include <functional>
namespace fare_prof {
enum Stage { terrain_physics_tick, terrain_initialize, terrain_mesher_setup, ocean_mesher_setup, displacement_setup, displacement_update, terrain_snap, terrain_raycast, terrain_intersection, clipmap_snap, mesh_types, mesh_generate, mesh_upload_commands, clipmap_generate, clipmap_offsets, mesh_instance_update, mesh_aabb_update, clipmap_clear, collision_update, collision_build, collision_heightfield, collision_shape_upload, collision_transform, collision_visibility, collision_position_read, region_directory_load, region_load, map_update, normal_query, surface_height_query, modified_height_query, texture_id_query, mesh_height_query, height_range, region_add, height_query, shader_source_generate, shader_update_cpu, uniform_update, material_update, shader_param, instancer_update, instancer_region, instancer_multimesh, instancer_update_mmis, render_transform_submit, render_visibility_submit, render_aabb_submit, collision_shape_data_submit, collision_cache_lookup, clipmap_region_scan, clipmap_instance_loop, stage_count };
inline constexpr const char *names[] = { "terrain_physics_tick", "terrain_initialize", "terrain_mesher_setup", "ocean_mesher_setup", "displacement_setup", "displacement_update", "terrain_snap", "terrain_raycast", "terrain_intersection", "clipmap_snap", "mesh_types", "mesh_generate", "mesh_upload_commands", "clipmap_generate", "clipmap_offsets", "mesh_instance_update", "mesh_aabb_update", "clipmap_clear", "collision_update", "collision_build", "collision_heightfield", "collision_shape_upload", "collision_transform", "collision_visibility", "collision_position_read", "region_directory_load", "region_load", "map_update", "normal_query", "surface_height_query", "modified_height_query", "texture_id_query", "mesh_height_query", "height_range", "region_add", "height_query", "shader_source_generate", "shader_update_cpu", "uniform_update", "material_update", "shader_param", "instancer_update", "instancer_region", "instancer_multimesh", "instancer_update_mmis", "render_transform_submit", "render_visibility_submit", "render_aabb_submit", "collision_shape_data_submit", "collision_cache_lookup", "clipmap_region_scan", "clipmap_instance_loop" };
static_assert(sizeof(names)/sizeof(names[0])==stage_count);
inline std::atomic<bool> enabled{false};
inline uint64_t now_ns() {
    return uint64_t(std::chrono::duration_cast<std::chrono::nanoseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count());
}
inline const uint64_t origin_ns=now_ns();
struct Counter {
    std::atomic<uint64_t> calls{0}, inclusive_ns{0}, self_ns{0}, max_ns{0};
    std::array<std::atomic<uint64_t>,8> histogram{};
};
inline std::array<Counter,stage_count> counters{};
inline constexpr uint64_t bounds_ns[]={1000,10000,50000,100000,500000,1000000,5000000};
struct Event { uint64_t start_ns,duration_ns,self_ns,thread; int stage; };
inline std::array<Event,256> events{};
inline size_t event_count=0;
inline std::mutex event_mutex;
inline std::atomic<uint64_t> event_dropped{0};
struct Scope;
inline thread_local Scope *active_scope=nullptr;
struct Scope {
    Stage id;
    uint64_t start=0,child=0;
    Scope *parent=nullptr;
    bool active=false;
    explicit Scope(Stage s):id(s),active(enabled.load(std::memory_order_relaxed)) {
        if (!active) return;
        parent=active_scope; active_scope=this; start=now_ns();
    }
    Scope(const Scope&)=delete;
    Scope& operator=(const Scope&)=delete;
    ~Scope() {
        if (!active) return;
        const uint64_t finish=now_ns();
        const uint64_t elapsed=finish-start;
        const uint64_t own=elapsed>child?elapsed-child:0;
        active_scope=parent;
        if (parent) parent->child+=elapsed;
        Counter &c=counters[id];
        c.inclusive_ns.fetch_add(elapsed,std::memory_order_relaxed);
        c.self_ns.fetch_add(own,std::memory_order_relaxed);
        uint64_t peak=c.max_ns.load(std::memory_order_relaxed);
        while (peak<elapsed && !c.max_ns.compare_exchange_weak(peak,elapsed,std::memory_order_relaxed)) {}
        size_t b=0;
        while (b<7 && elapsed>bounds_ns[b]) ++b;
        c.histogram[b].fetch_add(1,std::memory_order_relaxed);
        c.calls.fetch_add(1,std::memory_order_release);
        // No blocking on game threads. Slow records may be lost; count every loss.
        if (elapsed>=1000000) {
            std::unique_lock<std::mutex> lock(event_mutex,std::try_to_lock);
            if (!lock.owns_lock() || event_count==events.size()) {
                event_dropped.fetch_add(1,std::memory_order_relaxed);
            } else {
                events[event_count++]={start-origin_ns,elapsed,own,
                    uint64_t(std::hash<std::thread::id>{}(std::this_thread::get_id())) & 0x001fffffffffffffULL,int(id)};
            }
        }
    }
};
}
#define FARE_JOIN_I(a,b) a##b
#define FARE_JOIN(a,b) FARE_JOIN_I(a,b)
#define FARE_PROFILE(stage) fare_prof::Scope FARE_JOIN(fare_profile_scope_,__LINE__)(fare_prof::stage)
