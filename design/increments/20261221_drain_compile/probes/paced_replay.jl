# Peak debt of a process's first PACED REPLAY, the cure in the tree. args: faces, trace, discard(precompile _discard_staged! first)
include(joinpath(pwd(), "test", "repl.jl"))
n_faces, trace_switch, discard = parse(Int, ARGS[1]), parse(Bool, ARGS[2]), parse(Bool, ARGS[3])
n = n_faces ÷ 2
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
ms(s) = round(1e3s; digits = 3)
sim = Simulation(wide(n); Δt_frame = 1//100)
init!(sim, wide_zero(n))
recording = Trace(trace(sim).header, trace(sim).schemas,
                  [TraceBatch(1, 1, Pair{Int,Any}[1 => 1.0]), TraceBatch(10, 1, Pair{Int,Any}[2 => 1.0])], 20)
plane = sim.data_plane
count_spec(f) = sum(count(Returns(true), Base.specializations(m)) for m in methods(f))
t_discard = 0.0
if discard
    t_discard = @elapsed precompile(Redstone._discard_staged!, (typeof(plane.harness), typeof(plane.harness_diag), Int))
end
before = count_spec(Redstone._discard_staged!)
r = Float64[]; f = Float64[]
for k in 1:2
    replay!(sim, recording; pace = 1, trace = trace_switch)
    p = latest(sim).status.pacer
    push!(r, p.peak_debt); push!(f, p.forgiven)
end
println("paced replay faces=$n_faces trace=$trace_switch discard_precompiled=$discard ($(ms(t_discard)) ms): first peak ",
  ms(r[1]), " forgiven ", ms(f[1]), "; second peak ", ms(r[2]), "; _discard_staged! specializations ", before, " -> ", count_spec(Redstone._discard_staged!))
