# The first build of a session, which compiles, beside the second. One process
# per fleet size: FLEET=n julia ... first_build.jl
# With --trace-compile=stderr --trace-compile-timing, the MARK lines bound each phase.
t_load = @elapsed include(joinpath(@__DIR__, "common.jl"))   # loads, trims and linearizes one aircraft
n = parse(Int, get(ENV, "FLEET", "1"))
println(stderr, "MARK one")
one = @timed one_aircraft()
println(stderr, "MARK root")
tree = @timed fleet_root(n)
root = tree.value
println(stderr, "MARK first")
first_build = @timed R.build(root; activations = ACTS)
println(stderr, "MARK second")
second = @timed R.build(root; activations = ACTS)
println(stderr, "MARK end")
@printf("FIRST fleet %3d  load+trim %6.2f s  one aircraft %6.3f s  root %7.3f s (compile %7.3f)  first build %8.3f s (compile %7.3f)  second %8.3f s\n",
        n, t_load, one.time, tree.time, tree.compile_time, first_build.time, first_build.compile_time, second.time)
