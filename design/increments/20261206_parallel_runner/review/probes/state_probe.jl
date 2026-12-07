# Planted as the first statement of test_declare: dumps what a file can read of its process.
let out = joinpath("/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/probes/state",
                   string(get(ENV, "STATE_TAG", "untagged"), "_", getpid(), ".txt"))
    mkpath(dirname(out))
    lines = String[]
    put(k, v) = push!(lines, string(k, " = ", repr(v)))
    put("pwd", pwd()); put("ARGS", ARGS); put("PROGRAM_FILE", PROGRAM_FILE)
    put("isinteractive", isinteractive()); put("active_project", Base.active_project())
    put("LOAD_PATH", LOAD_PATH); put("DEPOT_PATH", DEPOT_PATH)
    put("stdout type", typeof(stdout)); put("stderr type", typeof(stderr)); put("stdin type", typeof(stdin))
    put("stdout color", get(stdout, :color, nothing)); put("displaysize", displaysize(stdout))
    put("threadid", Threads.threadid()); put("threadpool", Threads.threadpool())
    put("nthreads", (Threads.nthreads(:default), Threads.nthreads(:interactive)))
    put("task sticky", current_task().sticky); put("is root task", current_task() === Base.roottask)
    put("BLAS threads", LinearAlgebra.BLAS.get_num_threads())
    put("BLAS config", string(LinearAlgebra.BLAS.get_config()))
    put("testset depth", Test.get_testset_depth()); put("rand", rand())
    put("logger", typeof(Base.CoreLogging.current_logger()))
    put("global logger", typeof(Base.CoreLogging.global_logger()))
    put("min log level", Base.CoreLogging.min_enabled_level(Base.CoreLogging.current_logger()))
    put("julia_cmd", Base.julia_cmd())
    o = Base.JLOptions()
    for f in fieldnames(typeof(o))
        v = getfield(o, f)
        v isa Ptr{UInt8} && v != C_NULL ? put("JLOptions.$f", unsafe_string(v)) :
        v isa Ptr ? put("JLOptions.$f", v == C_NULL ? "NULL" : "set") : put("JLOptions.$f", v)
    end
    for k in sort(collect(keys(ENV)))
        put("ENV $k", ENV[k])
    end
    write(out, join(lines, "\n"), "\n")
end
