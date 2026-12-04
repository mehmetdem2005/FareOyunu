
// Process-wide counters; call only on the main scene thread. No engine/GPU sync.
void Terrain3D::set_native_profiler_enabled(bool p_enabled) {
    fare_prof::enabled.store(p_enabled,std::memory_order_relaxed);
}
Dictionary Terrain3D::get_native_profiler_snapshot() {
    using namespace fare_prof;
    const uint64_t begin=now_ns();
    Dictionary result, stages;
    Array upper, slow;
    for (auto bound:bounds_ns) upper.push_back(int64_t(bound));
    upper.push_back(-1);
    for (int i=0;i<stage_count;++i) {
        auto &c=counters[i];
        Dictionary d;
        d["calls"]=int64_t(c.calls.load(std::memory_order_acquire));
        d["inclusive_ns"]=int64_t(c.inclusive_ns.load(std::memory_order_relaxed));
        d["self_ns"]=int64_t(c.self_ns.load(std::memory_order_relaxed));
        d["max_ns"]=int64_t(c.max_ns.load(std::memory_order_relaxed));
        Array hist;
        for (auto &v:c.histogram) hist.push_back(int64_t(v.load(std::memory_order_relaxed)));
        d["histogram"]=hist;
        stages[String(names[i])]=d;
    }
    std::array<Event,256> copy{};
    size_t n=0;
    {
        std::unique_lock<std::mutex> lock(event_mutex);
        n=event_count;
        for (size_t i=0;i<n;i++) copy[i]=events[i];
        event_count=0;
    }
    for (size_t i=0;i<n;i++) {
        const auto &e=copy[i];
        Dictionary d;
        d["stage"]=String(names[e.stage]); d["start_ns"]=int64_t(e.start_ns);
        d["duration_ns"]=int64_t(e.duration_ns); d["self_ns"]=int64_t(e.self_ns);
        d["thread_token"]=int64_t(e.thread);
        slow.push_back(d);
    }
    result["schema"]=1; result["enabled"]=enabled.load(std::memory_order_relaxed);
    result["scope"]="process-wide Terrain3D extension; cumulative";
    result["clock"]="steady_clock monotonic relative to extension startup";
    result["snapshot_consistency"]="relaxed counters may differ during concurrent scopes";
    result["time_kind"]="CPU wall time, not thread CPU time or GPU execution";
    result["histogram_upper_ns"]=upper; result["stages"]=stages;
    result["slow_events"]=slow; result["slow_events_dropped_total"]=int64_t(event_dropped.load());
    result["snapshot_begin_ns"]=int64_t(begin-origin_ns);
    result["snapshot_end_ns"]=int64_t(now_ns()-origin_ns);
    result["snapshot_cost_ns"]=int64_t(now_ns()-begin);
    return result;
}
