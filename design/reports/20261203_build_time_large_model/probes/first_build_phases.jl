# The first build's compile trace, split by phase. Each mark is flushed, so its
# line bounds a phase in the trace.
#     FLEET=n julia --trace-compile=stderr --trace-compile-timing ... first_build_phases.jl
include(joinpath(@__DIR__, "common.jl"))
mark(name) = (println(stderr, "MARK ", name); flush(stderr))
mark("warm")
n = parse(Int, get(ENV, "FLEET", "1"))
one_aircraft()
mark("root")
root = fleet_root(n)
mark("first")
t1 = @elapsed R.build(root; activations = ACTS)
mark("second")
t2 = @elapsed R.build(root; activations = ACTS)
mark("end")
@printf("PHASES fleet %d first build %.3f s second %.3f s\n", n, t1, t2)
