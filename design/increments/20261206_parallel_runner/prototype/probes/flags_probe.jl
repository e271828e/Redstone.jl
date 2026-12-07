# Starts workers the driver's way and reports, from inside one, the flags it runs under.
src = read(joinpath(ARGS[1], "test", "runtests.jl"), String)
src = replace(src, r"\nmain\(isempty\(ARGS\).*$"s => "\n")
src = replace(src, "include(\"files.jl\")" => "")
include_string(Main, src, joinpath(ARGS[1], "test", "runtests.jl"))
pid = only(start_workers(1))
report = remotecall_fetch(pid) do
    o = Base.JLOptions()
    (; check_bounds = o.check_bounds, depwarn = o.depwarn, warn_overwrite = o.warn_overwrite,
       startupfile = o.startupfile, code_coverage = o.code_coverage,
       tracked = o.tracked_path == C_NULL ? "" : unsafe_string(o.tracked_path),
       threads = (Threads.nthreads(:default), Threads.nthreads(:interactive)),
       load_path = copy(LOAD_PATH), env_load_path = get(ENV, "JULIA_LOAD_PATH", "<unset>"),
       project = Base.active_project(),
       blas = Main.RedstoneTests.LinearAlgebra.BLAS.get_num_threads(), blas_env = get(ENV, "OPENBLAS_NUM_THREADS", "<unset>"),
       julia_cmd = string(Base.julia_cmd()))
end
using LinearAlgebra
o = Base.JLOptions()
println("driver: blas=$(BLAS.get_num_threads()) check_bounds=$(o.check_bounds) depwarn=$(o.depwarn) warn_overwrite=$(o.warn_overwrite) startupfile=$(o.startupfile) cov=$(o.code_coverage) threads=$((Threads.nthreads(:default), Threads.nthreads(:interactive))) project=$(Base.active_project())")
foreach(p -> println("worker ", p), pairs(report))
