# A sweep of small models under the default bound, each simulation dropped:
# the footprint, the logs' mapped bytes and the full collections every 50.
using Redstone, StaticArrays
import Redstone: x_init, y_types, y_state, x_deriv
using Redstone: AbstractComponent, Group, Simulation, init!, run!
struct Small <: AbstractComponent end
x_init(::Small) = (q = 0.0,)
y_types(::Small) = (v = SVector{8,Float64},)
y_state(::Small, (; x)) = (v = SVector{8,Float64}(ntuple(_ -> x.q, Val(8))),)
x_deriv(::Small, (; x)) = (q = 1.0,)
foot() = (s = read(`footprint -p $(getpid())`, String); m = match(r"Footprint:\s*([\d.]+ \w+)", s); m === nothing ? "?" : m[1])
const N = parse(Int, get(ARGS, 1, "400"))
const FRAMES = parse(Int, get(ARGS, 2, "200"))
@noinline function one(k)
    sim = Simulation(Group(NamedTuple{ntuple(i -> Symbol(:s, i), 8)}(ntuple(_ -> Small(), 8))); Δt_frame = 1 // 1000)
    init!(sim); run!(sim; t_end = FRAMES // 1000)
    k == 1 && isdefined(Redstone, :LOG_MAPPED) && println("one log: ", round(Redstone._mapped_bytes(sim.run.log) / 2^20; digits = 1), " MiB mapped, ",
                      round(first(Redstone._log_bytes(sim.run.log)) / 2^20; digits = 1), " MiB of pages, half of memory ",
                      Sys.total_memory() ÷ 2^21, " MiB")
    nothing
end
full0 = Base.gc_num().full_sweep
t = @elapsed for k in 1:N
    one(k)
    k % 50 == 0 && println(k, ": footprint ", foot(), ", mapped ", (isdefined(Redstone, :LOG_MAPPED) ? Redstone.LOG_MAPPED[] ÷ 2^20 : -1),
                           " MiB, full collections ", Base.gc_num().full_sweep - full0)
end
println("total ", round(t; digits = 1), " s")
