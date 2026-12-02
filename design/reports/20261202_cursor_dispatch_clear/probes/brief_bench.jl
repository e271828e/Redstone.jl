# The brief's own benchmark, run against a variant installed as a package:
#     julia --startup-file=no -t 1 --project=bench/pkgs/<v>/test -L bench/pkgs/<v>/test/repl.jl bench/brief_bench.jl
using BenchmarkTools
# PERTURB=n compiles n throwaway functions and keeps n small arrays alive first,
# which moves the code and the heap objects that follow: a different placement
# of the same variant.
const PERTURB = parse(Int, get(ENV, "PERTURB", "0"))
const KEEP = Any[]
for i in 1:PERTURB
    f = @eval $(Symbol(:junk, i))(x) = x^$i + $i * sin(x)
    push!(KEEP, (Base.invokelatest(f, 1.0), zeros(7 * i)))
end
import Redstone: Model, frame!
# BENCH=chain is the brief's model. BENCH=forty is forty closed loops of
# `feedback_model()`, 120 stage-2 entries, 40 with state: short chains of three
# and stages of mixed size, as `test_executor.jl` builds it.
const BENCH = get(ENV, "BENCH", "chain")
if BENCH == "chain"
    N = 64
    names = Tuple(Symbol(:g, i) for i in 1:N)
    root = Group(NamedTuple{(:plant, names...)}((Plant(), (Gain(1.0) for _ in 1:N)...));
                 local_wires = (("plant/y" => "g1/e"), (("g$i/out" => "g$(i+1)/e") for i in 1:N-1)...),
                 input_wires = ("in" => "plant/u",))
    initial = set(u = (in = 1.0,))
else
    root = Group(NamedTuple{ntuple(i -> Symbol(:m, i), 40)}(ntuple(_ -> feedback_model(), 40));
                 input_wires = ("ref" => ntuple(i -> "m$(i)/ref", 40),))
    initial = set(u = (ref = 0.5,))
end
model = Model(root; Δt_frame = 1//100)
init!(model, initial)
k = Ref(0)
step_frame!(model, k) = (k[] += 1; frame!(model, k[]))
print(basename(dirname(dirname(Base.active_project()))), " ", BENCH, " perturb ", PERTURB, " ns per frame:")
for _ in 1:3
    print(" ", round(1e9 * @belapsed(step_frame!($model, $k)); digits = 1))
end
println()
