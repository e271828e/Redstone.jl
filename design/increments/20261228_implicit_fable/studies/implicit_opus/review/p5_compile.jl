# P5: what a model of new types compiles under each method, from Simulation to the end of a first run.
using Redstone, StaticArrays
import Redstone: Simulation, Group, init!, run!, step!, set, Rodas5P, DP5, BS3, AbstractComponent, x_init, x_deriv, y_state, y_types, u_types, build
for (k, alg) in enumerate((DP5(), Rodas5P(), DP5(), Rodas5P(), DP5(), Rodas5P()))
    M = Module(Symbol("M", k)); Core.eval(M, :(using Redstone, StaticArrays; import Redstone: AbstractComponent, Group, x_init, x_deriv, y_state, y_types, u_types, x_projection))
    names = [Symbol("C", i) for i in 1:24]
    for (i, n) in enumerate(names)
        Core.eval(M, quote
            struct $n <: AbstractComponent end
            x_init(::$n) = (v = SVector(1.0, 0.5), z = 0.0); u_types(::$n) = (l = Float64,); y_types(::$n) = (o = Float64, w = SVector{2,Float64})
            y_state(::$n, (; x)) = (o = x.z + $i, w = x.v); x_deriv(::$n, (; x, u, t)) = (v = SVector(-$(i)*x.v[1]*x.v[2] + sin(t), x.v[1] - u.l), z = exp(-x.z^2) - u.l)
            x_projection(::$n, x) = (v = x.v / sqrt(1 + x.v[1]^2), z = x.z)
        end)
    end
    root = Core.eval(M, :(Group(NamedTuple{$(Tuple(names))}(($([:($n()) for n in names]...),)); local_wires = ($([ "C$i/o" => "C$(mod1(i+1,24))/l" for i in 1:24]...),))))
    stats = Base.invokelatest() do
        a = @timed b = build(root); s = @timed sim = Simulation(b; h_max = 1//100, algorithm = alg); i = @timed init!(sim); r = @timed run!(sim; t_end = 0.05); r2 = @timed (init!(sim); run!(sim; t_end = 0.05))
        round.(1e3 .* (a.time, s.time, i.time, r.time, r2.time); digits = 1)
    end
    println(rpad(string(nameof(typeof(alg))), 9), "ms: build ", stats[1], "  Simulation ", stats[2], "  init! ", stats[3], "  first run! ", stats[4], "  second ", stats[5])
end
# the projections of the second executor alone, compiled by the door and never run
let k = 9
    M = Module(:M9); Core.eval(M, :(using Redstone, StaticArrays; import Redstone: AbstractComponent, Group, x_init, x_deriv, y_state, y_types, u_types, x_projection))
    for i in 1:24; n = Symbol("C", i); Core.eval(M, quote
        struct $n <: AbstractComponent end
        x_init(::$n) = (q = SVector(1.0, 0.5, 0.0, 0.0), z = 0.0); y_types(::$n) = (o = Float64,); y_state(::$n, (; x)) = (o = x.z + $i,); x_deriv(::$n, (; x)) = (q = -x.q, z = -x.z)
        x_projection(::$n, x) = (q = x.q / sqrt(sum(abs2, x.q)), z = x.z) end); end
    root = Core.eval(M, :(Group(NamedTuple{$(Tuple(Symbol.("C", 1:24)))}(($([:($(Symbol("C", i))()) for i in 1:24]...),)))))
    sim = Base.invokelatest(Simulation, root; h_max = 1, algorithm = Rodas5P())
    seeded = sim.model.stepper.jacobian.executor
    t = @elapsed for c in seeded.events.projections; precompile(Redstone._run_chunk, (typeof(c),)); end
    u = @elapsed Redstone._compile_chunks!(seeded)
    println("second executor: projections alone ", round(1e3t), " ms, the rest ", round(1e3u), " ms")
end
