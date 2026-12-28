# ARGS: model, what. In a fresh process: seconds from `build` to the end of the first `evaluate!`.
ENV["NO_TRIM"] = "1"
include("models.jl"); include("jac.jl")
root = Dict("longitudinal" => () -> Longitudinal(), "chain100" => () -> chain(50), "typed100" => () -> chain(50; cell = i -> TypedCell{i}(100.0 + i, 0.3)))[ARGS[1]]()
kw = (h_max = 1//200,)
function first_eval(T)
    model = Model(build(root), T; kw...); evaluate!(model); model
end
t0 = time_ns(); c0 = Base.cumulative_compile_time_ns()
Base.cumulative_compile_timing(true)
if ARGS[2] == "f64"
    first_eval(Float64); t = (time_ns() - t0) / 1e9
    println(join((ARGS..., round(t; digits = 3)), ","))
elseif ARGS[2] == "dual"
    first_eval(ServiceDual); t = (time_ns() - t0) / 1e9
    println(join((ARGS..., round(t; digits = 3)), ","))
else        # the nominal first, then what a backend under source A adds, and under source B
    m = first_eval(Float64); t1 = time_ns(); n = length(m.executor.xbuf)
    if ARGS[2] == "addA"
        s = _scratch(m, ServiceDual); evaluate!(s); t2 = time_ns()
        b = m.deployment.build
        p = LiftPlan(s.executor, m.executor, b.structure, b.outputs); jacobian_a!(zeros(n, n), p); t3 = time_ns()
        println(join((ARGS..., round((t1 - t0) / 1e9; digits = 3), round((t2 - t1) / 1e9; digits = 3), round((t3 - t2) / 1e9; digits = 3)), ","))
    else
        jacobian_fwd!(zeros(n, n), m, zeros(n), zeros(n)); t2 = time_ns()
        println(join((ARGS..., round((t1 - t0) / 1e9; digits = 3), round((t2 - t1) / 1e9; digits = 3)), ","))
    end
end
