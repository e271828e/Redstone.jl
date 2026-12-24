# frame.jl: the loop's own work a frame, unpaced: median, p99.9, worst (ns), over 40k frames, logging on under a finite bound.
include(joinpath(@__DIR__, "common.jl"))
const NF = 40_000; const TT = zeros(UInt64, 5NF); const TN = Ref(0)
struct Clk <: AbstractComponent end
x_init(::Clk) = (q = 0.0,); y_types(::Clk) = (q = Float64,); y_state(::Clk, (; x)) = (q = x.q,)
x_deriv(::Clk, (; t)) = (t isa Float64 && (i = TN[] += 1; i <= 5NF && (TT[i] = time_ns())); (q = 1.0,))
struct Cheap{K} <: AbstractComponent; a::Float64; end       # a body of a nanosecond or two, K tells types apart
x_init(::Cheap) = (q = 1.0,); y_types(::Cheap) = (q = Float64,); y_state(::Cheap, (; x)) = (q = x.q,); x_deriv(c::Cheap, (; x)) = (q = -c.a * x.q,)
clk(m) = (; clk = Clk(), m...)
stop = Ref(false)
function dispatcher(d, h)                                  # dynamic calls on another thread, over many types and sites
    v = Any[1, 2.0, 3f0, "a", :b, 0x01, Int8(1), (1, 2), [1], 1 // 2, 'c', nothing, true, 1im]
    f = Any[string, typeof, isbits, sizeof ∘ typeof, hash, repr]
    while running(h); for g in f, x in v; g(x); end; d.n += 1; yield(); end
end
function report(label, root; kw...)
    dev = get(kw, :dev, false); alg = get(kw, :alg, (;)); ikw = get(kw, :ikw, (; log_max = 4096)); base = get(kw, :base, (;))
    sim = Simulation(root; Δt_frame = DT, alg..., base...)
    dev && attach!(sim, Dev(dispatcher), Claim(()))
    init!(sim; ikw...); run!(sim; t_end = 0.5)
    q = [Float64[] for _ in 1:3]
    for _ in 1:4
        init!(sim; ikw...); GC.gc(); TN[] = 0; run!(sim; t_end = NF * 1e-3)
        g = [Float64(TT[4k+1] - TT[4k-3]) for k in 1000:(NF - 2)]; sort!(g)
        push!(q[1], g[end÷2]); push!(q[2], g[ceil(Int, 0.999end)]); push!(q[3], g[end])
    end
    @printf("%-5s %-34s median %8.0f  p99.9 %8.0f  worst %9.0f  ns (best of 4 runs; worsts %s us)\n", TREE, label, map(minimum, q)..., join(round.(q[3] ./ 1e3; digits = 0), "/"))
    flush(stdout)
end
report("harness model, 10240 cells", Group(clk(many(:w, [Wide{64}() for _ in 1:160]))))
report("harness model, log off", Group(clk(many(:w, [Wide{64}() for _ in 1:160]))); ikw = (; log_signals = false, log_status = false))
for n in (1, 16, 64, 128, 300); report("$n cheap, distinct types", Group(clk(many(:c, [Cheap{i}(0.1i / n) for i in 1:n])))); end
report("300 cheap, 2 types", Group(clk(many(:c, [Cheap{i % 2}(0.1i / 300) for i in 1:300]))))
report("300 cheap, BS3", Group(clk(many(:c, [Cheap{i}(0.1i / 300) for i in 1:300]))); alg = (; algorithm = BS3(), h_min = 1//10^7))
report("40 event units, firing in turn", Group(clk(many(:s, [Saw{Bool}(100.0 + i) for i in 1:40]))))
report("300 cheap + dispatching device", Group(clk(many(:c, [Cheap{i}(0.1i / 300) for i in 1:300]))); dev = true)
m = loops(100); report("100 plants + 100 controllers", Group((; clk = Clk(), m = m)); base = (; Δt_base = DT))
