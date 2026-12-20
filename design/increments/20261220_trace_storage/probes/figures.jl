# Unpaced figures of the trace's storage, from wt. Run from wt:
#   julia --project=test --startup-file=no ../probes/figures.jl <section> [args]
# sections: sizes, mapping, door, decode <minutes>
include(joinpath(pwd(), "test", "repl.jl"))
using Statistics
const R = Redstone
four() = Group((; s = Sum(sa = 1.0, sb = 1.0), t = Sum(sa = 1.0, sb = 1.0));
               input_wires = ("a" => "s/a", "b" => "s/b", "c" => "t/a", "d" => "t/b"))
four_zero() = set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0))
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
q(v) = round.(quantile(v, (0.5, 0.99, 1.0)); sigdigits = 3)

section = ARGS[1]
if section == "sizes"
    sim = Simulation(four(); Δt_frame = 1//1000)
    init!(sim, four_zero())
    stage!(sim, "a" => 1.0, "b" => 2.0, "c" => 3.0, "d" => 4.0); step!(sim)
    println("record of four Float64: ", sim.run.trace.used, " B")
    w = Simulation(wide(150); Δt_frame = 1//1000)
    init!(w, wide_zero(150))
    stage!(w, "b77" => 1.0); step!(w)
    println("record of one face of 300: ", w.run.trace.used, " B; page ", w.run.trace.page_bytes,
            " B; largest record ", R._largest_record(R._face_types(w.model.exec.act.layout,
                                                                  last(only(w.run.trace.schemas)))), " B")
elseif section == "mapping"
    # the mapping alone: `_reserved` of one page, each kept so none is reused
    kept = Vector{Vector{UInt8}}()
    R._reserved(Vector{UInt8}, (2^20,))
    t_map = Float64[]
    for i in 1:500
        t0 = time_ns(); page = R._reserved(Vector{UInt8}, (2^20,)); push!(t_map, (time_ns() - t0) / 1e3)
        push!(kept, page)
    end
    println("map one page (µs) median/p99/max: ", q(t_map))
    # first touch of every 16 KiB system page of a fresh page, as the records do in passing
    t_touch = Float64[]
    for page in kept[1:200]
        t0 = time_ns()
        for j in 1:16384:length(page); page[j] = 0x01; end
        push!(t_touch, (time_ns() - t0) / 1e3)
    end
    println("first touch of a page's 64 system pages (µs) median/p99/max: ", q(t_touch))
    # `_record!` itself, the records that map a page against the others
    sim = Simulation(four(); Δt_frame = 1//1000)
    init!(sim, four_zero())
    trc = sim.run.trace
    batch = R.Batch((1.0, 2.0, 3.0, 4.0), (true, true, true, true))
    R._record!(trc, 1, batch)
    mapping, plain = Float64[], Float64[]
    for i in 1:16384 * 40
        n = length(trc.pages)
        t0 = time_ns(); R._record!(trc, 1, batch); dt = (time_ns() - t0) / 1e3
        push!(length(trc.pages) > n ? mapping : plain, dt)
    end
    println("_record! mapping a page (µs), n=", length(mapping), " median/p99/max: ", q(mapping))
    println("_record! otherwise (µs), n=", length(plain), " median/p99/max: ", q(plain))
elseif section == "door"
    sim = Simulation(four(); Δt_frame = 1//1000)
    init!(sim, four_zero())
    for trace_switch in (true, false, true, false)
        GC.gc()
        times, bytes = Float64[], Int[]
        for i in 1:60
            before = R.LOG_MAPPED[]
            GC.enable(false)
            t = @elapsed init!(sim, four_zero(); trace = trace_switch)
            push!(bytes, R.LOG_MAPPED[] - before)
            GC.enable(true)
            push!(times, 1e6t)
        end
        println("init! trace = $trace_switch (µs) median/p99/max: ", q(times[11:end]),
                "; mapped per door ", unique(bytes), " B")
    end
    times = Float64[]
    for i in 1:200
        t0 = time_ns(); R._reserve_trace(sim, :init!, Pair{String,Vector{Symbol}}[], true)
        push!(times, (time_ns() - t0) / 1e3)
    end
    println("_reserve_trace alone (µs) median/p99/max: ", q(times[11:end]))
elseif section == "decode"
    minutes = parse(Float64, ARGS[2])
    frames = round(Int, minutes * 60_000)
    sim = Simulation(four(); Δt_frame = 1//1000)
    init!(sim, four_zero())
    roster = sim.data_plane.roster
    t_rec = @elapsed for k in 1:frames
        stage!(sim, "a" => k + 0.5, "b" => -k, "c" => k / 3, "d" => 2.0^-(k % 50))
        drain!(sim, roster)
    end
    trc = sim.run.trace
    storage = length(trc.pages) * trc.page_bytes
    written = (length(trc.pages) - 1) * trc.page_bytes + trc.used
    println("$minutes min at 1 kHz: $frames records in $(round(t_rec; digits = 1)) s; storage ",
            length(trc.pages), " pages = ", round(storage / 1e6; digits = 1), " MB mapped, ",
            round(written / 1e6; digits = 1), " MB written")
    GC.gc()
    trace(sim)                       # compiled
    GC.gc()
    before = Base.gc_num()
    t = @elapsed decoded = trace(sim)
    d = Base.GC_Diff(Base.gc_num(), before)
    println("trace(sim): ", round(t; digits = 2), " s, ", round(d.allocd / 1e6; digits = 1), " MB allocated, ",
            Base.gc_alloc_count(d), " objects, ", d.pause, " collections, ",
            round(d.total_time / 1e9; digits = 2), " s of collection; ", length(decoded.batches), " records")
    GC.gc()
    t_full = @elapsed GC.gc(true)
    println("a full collection with the decoded trace alive: ", round(1e3t_full; digits = 1), " ms")
    decoded = nothing
    GC.gc()
    t_full = @elapsed GC.gc(true)
    println("a full collection after it is dropped: ", round(1e3t_full; digits = 1), " ms")
end
