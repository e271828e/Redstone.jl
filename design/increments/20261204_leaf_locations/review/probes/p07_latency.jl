# P07: first-call latency in a fresh process through the real entry points, on
# whichever tree is the working directory. One line per process:
#   JULIA_LOAD_PATH="@" julia --startup-file=no --project=test <this file> <label>
# build: Simulation + init! of a wide bundle source with a matrix state;
# gather1: first by-hand read of a nested leaf; gather2: a second new address of
# the same leaf type; sub: a new sub-value type; series: first series of the
# nested leaf; st1/st2/st3: first by-hand state reads with three chain types;
# st4: a second address of a seen chain type; and the `_state_location`
# specializations the state reads added (0 on the parent, which has none).
module P07
using Redstone, StaticArrays
import Redstone: Group, Simulation, get_output, get_state, reads, gather, series, init!, run!

const NAMES = Tuple(Symbol(:f, i) for i in 1:32)
const Wide = NamedTuple{NAMES,NTuple{32,SVector{4,Float64}}}
struct WideSource <: Redstone.AbstractComponent end
Redstone.x_init(::WideSource) = (q = 0.5, m = SMatrix{2,2}(1.0, 2.0, 3.0, 4.0), v = SVector(1.0, 2.0, 3.0))
Redstone.y_types(::WideSource) = (w = Wide,)
Redstone.y_state(::WideSource, (; x)) =
    (w = NamedTuple{NAMES}(ntuple(i -> SVector(x.q, i * x.q, 2 * x.q, 3.0 + 0 * x.q), 32)),)
Redstone.x_deriv(::WideSource, (; x)) = (q = -x.q, m = -x.m, v = -x.v)

specs(f) = isdefined(Redstone, f) ?
    sum(m -> count(Returns(true), Base.specializations(m)), methods(getfield(Redstone, f)); init = 0) : -1

t_build = @elapsed begin
    sim = Simulation(Group((; c = WideSource())); Δt_frame = 1//10)
    init!(sim)
end
run!(sim; t_end = 0.3)
t_gather1 = @elapsed v1 = gather(sim, get_output("c", "w.f20[3]"))
t_gather2 = @elapsed v2 = gather(sim, get_output("c", "w.f21[2]"))
t_sub = @elapsed v3 = gather(sim, get_output("c", "w.f22"))
t_series = @elapsed col = series(sim, reads(a = get_output("c", "w.f20[3]"))).a
s0 = specs(:_state_location)
t_st1 = @elapsed a1 = gather(sim, get_state("c", :q))
s1 = specs(:_state_location)
t_st2 = @elapsed a2 = gather(sim, get_state("c", "v[2]"))
s2 = specs(:_state_location)
t_st3 = @elapsed a3 = gather(sim, get_state("c", "m[1,2]"))
s3 = specs(:_state_location)
t_st4 = @elapsed a4 = gather(sim, get_state("c", "v[3]"))
s4 = specs(:_state_location)
used = (v1, v2, v3[1], length(col), a1, a2, a3, a4)
r(x) = round(x; digits = 4)
println(rpad(ARGS[1], 8), " build ", r(t_build), " gather1 ", r(t_gather1), " gather2 ", r(t_gather2),
        " sub ", r(t_sub), " series ", r(t_series), " st1 ", r(t_st1), " st2 ", r(t_st2), " st3 ", r(t_st3),
        " st4 ", r(t_st4), " used ", hash(used) % 10, " _state_location specs ", s0, "→", s1, "→", s2, "→", s3, "→", s4)
end
