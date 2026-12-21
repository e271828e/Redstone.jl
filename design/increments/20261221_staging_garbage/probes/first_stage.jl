# first_stage.jl: the first `stage!` of a process, through the harness writer or a
# device's handle, after the door and a quiet frame. Run from a tree's root:
#   julia --project=test --startup-file=no first_stage.jl <faces> harness|device <split> <ahead>
# `split` compiles the shim alone first, timing it apart. `ahead` compiles at the
# door, for each distinct declared type, the one-pair shapes with a String and a
# Symbol key, as a door could. Every figure is in ms.
include(joinpath(pwd(), "test", "repl.jl"))
n_faces, route = parse(Int, ARGS[1]), ARGS[2]
split_shim, ahead = parse(Bool, ARGS[3]), parse(Bool, ARGS[4])
n = n_faces ÷ 2
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
ms(seconds) = round(1e3seconds; digits = 3)
sim = Simulation(wide(n); Δt_frame = 1//1000)
handle = route == "device" ? attach!(sim, Pad("gui"), Greedy()) : nothing
init!(sim, wide_zero(n))
writer = route == "device" ? handle.writer : sim.data_plane.harness
device = route == "device" ? handle.who : nothing
layout = route == "device" ? nothing : sim.model.exec.act.layout
t_ahead = 0.0
if ahead
    t_ahead = @elapsed for T in unique(writer.types), K in (String, Symbol)
        precompile(Redstone.stage_writes!, (Redstone.Writer, Tuple{Pair{K,T}}, Redstone.ClaimIndex,
                                            Redstone.DiagCell, typeof(device), typeof(layout)))
    end
end
step!(sim)                                         # the loop's own compile, nothing staged
t_shim = 0.0
if split_shim
    t_shim = @elapsed precompile(Redstone.stage_writes!, (Redstone.Writer, Tuple{Pair{String,Float64}},
                                                          Redstone.ClaimIndex, Redstone.DiagCell,
                                                          typeof(device), typeof(layout)))
end
target = route == "device" ? handle : sim
t_first = @elapsed stage!(target, "b$n" => 1.0)
t_second = @elapsed stage!(target, "a$n" => 1.0)
t_four = @elapsed stage!(target, "a1" => 1.0, "b1" => 2.0, :a2 => 3.0, :b2 => 4.0)
t_int = @elapsed stage!(target, "a1" => 1)
t_int_second = @elapsed stage!(target, "a1" => 2)
step!(sim)
@assert (n == 2 || signal(sim, "", Symbol("b$n")) === 1.0) && signal(sim, "", :a1) === 2.0   # b2 is the four pairs' at n = 2
println("faces=$n_faces $route split=$split_shim ahead=$ahead: ahead ", ms(t_ahead), ", shim alone ", ms(t_shim),
        ", first stage! ", ms(t_first), ", second ", ms(t_second), ", first of four pairs ", ms(t_four),
        ", first Int ", ms(t_int), ", second Int ", ms(t_int_second))
