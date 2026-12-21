# Peak debt of a first paced replay with three devices. arg: precompile _discard_staged! per writer before (true/false)
include(joinpath(pwd(), "test", "repl.jl"))
n = 10
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
sim = Simulation(wide(n); Δt_frame = 1//100)
attach!(sim, Pad("p"), Enumerated("a1", "a2", "a3")); attach!(sim, Pad("q"), Enumerated("a4", "a5")); attach!(sim, TailProbe(), NoClaim())
init!(sim, wide_zero(n))
rec = Trace(trace(sim).header, trace(sim).schemas,
    [TraceBatch(3, 1, Pair{Int,Any}[1 => 1.0]), TraceBatch(5, 2, Pair{Int,Any}[2 => 1.0]), TraceBatch(6, 4, Pair{Int,Any}[2 => 1.0])], 20)
if parse(Bool, ARGS[1])
    pl = sim.data_plane
    for w in [[Redstone._handle(e).writer for e in pl.roster]; pl.harness]
        precompile(Redstone._discard_staged!, (typeof(w), Redstone.DiagCell, Int))
    end
end
d = map(1:2) do _
    replay!(sim, rec; pace = 1); round(1e3latest(sim).status.pacer.peak_debt; digits = 1)
end
println("paced replay, 3 devices, discard compiled first=$(ARGS[1]): peak debt ms, first $(d[1]), second $(d[2])")
