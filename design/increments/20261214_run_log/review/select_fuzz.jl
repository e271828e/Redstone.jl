# Random selections against the whole log: every read the selection answers
# equals the whole log's column, every other read is :not_logged, and every
# selected read is answered. Run without --check-bounds, so @inbounds holds.
include(joinpath(@__DIR__, "thin_fuzz_setup.jl"))
for f in ("test_stepper.jl", "test_trace.jl", "test_log.jl", "test_readers.jl")
    include(joinpath(T, f))
end
randperm(n) = sortperm(rand(n))
models = [("mixed_bare", () -> Simulation(mixed_bare_model(); Δt_frame = 1//10, Δt_base = 1//10), set(u = (u = 0.3, p = 0.1)), 2.0),
          ("pose", () -> Simulation(Group((; c = PoseSource(), src = Sawtooth(1.0))); Δt_frame = 1//10), set(), 3.0),
          ("seam", () -> seam_sim(Heun()), set(u = (ref = 0.7,)), 2.0)]
bad = Any[]; nchecked = 0
for (name, mk, cond, tend) in models
    whole = mk(); init!(whole, cond; log_max = 7); run!(whole; t_end = tend)
    E = every_cell(whole); labels = collect(keys(E.selectors))
    for trial in 1:25
        pick = labels[randperm(length(labels))[1:rand(1:min(4, length(labels)))]]
        S = Redstone._reads(NamedTuple{Tuple(pick)}(Tuple(E.selectors[l] for l in pick)))
        sel = mk(); init!(sel, cond; log_max = 7, log_signals = S, log_status = rand(Bool)); run!(sel; t_end = tend)
        for l in labels
            R1 = Redstone._reads(NamedTuple{(l,)}((E.selectors[l],)))
            a = series(whole, R1)
            b = try series(sel, R1) catch err; err end
            global nchecked += 1
            if b isa Exception
                d = only(diagnostics(b))
                (d isa ReadResolution && d.reason === :not_logged && !(l in pick)) || push!(bad, (name, pick, l, :refused, d))
            else
                (a.t == b.t && a.boundary == b.boundary && isequal(a.columns, b.columns)) || push!(bad, (name, pick, l, :differs))
            end
        end
    end
end
println("checked ", nchecked, " bad ", length(bad)); foreach(b -> println(b), first(bad, 5))
