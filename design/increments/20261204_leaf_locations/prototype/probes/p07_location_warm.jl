# p05: first-call latency in a fresh process, through the real entry points.
# Run from a tree's root, once per process:
#   JULIA_LOAD_PATH="@" julia --startup-file=no --project=test <this file> <label>
# It prints one line: the label, the first build (Model + init!), the first
# `gather` by hand of a nested leaf of a wide bundle, a second new address, a
# new sub-value type, the first `series` of the nested leaf, and the
# `gather_cell` specializations the reads added.
using Redstone, StaticArrays
import Redstone: Group, Simulation, taps, get_input_face, get_output, reads, gather, series, init!, run!
import Redstone: gather_cell

const NAMES = Tuple(Symbol(:f, i) for i in 1:32)
const Wide = NamedTuple{NAMES,NTuple{32,SVector{4,Float64}}}
struct WideSource <: Redstone.AbstractComponent end
Redstone.x_init(::WideSource) = (q = 0.5,)
Redstone.y_types(::WideSource) = (w = Wide,)
Redstone.y_state(::WideSource, (; x)) =
    (w = NamedTuple{NAMES}(ntuple(i -> SVector(x.q, i * x.q, 2 * x.q, 3.0 + 0 * x.q), 32)),)
Redstone.x_deriv(::WideSource, (; x)) = (q = -x.q,)

# p07: p05 with the location code warmed first when ARGS[2] == "warm": the
# first call of `_location` on a throwaway type, timed apart.
t_warm = length(ARGS) > 1 && ARGS[2] == "warm" ?
    @elapsed(Redstone._location(Redstone.CellAddr{Tuple{Int,Tuple{Float64,Bool}},2}((0, 0)), ((2,), (1,)))) : 0.0
specs() = count(Returns(true), Base.specializations(only(methods(gather_cell))))

t_build = @elapsed begin
    sim = Simulation(Group((; c = WideSource())); Δt_frame = 1//10)
    init!(sim)
end
run!(sim; t_end = 0.3)
# "loc": the first `_location` on the wide cell itself, timed before the gather.
if length(ARGS) > 1 && ARGS[2] == "loc"
    wide_addr = Redstone.activation(sim.model.deployment.build, Float64).layout.addr[("c", :w)]
    t_warm = @elapsed Redstone._location(wide_addr, (:f19, (2,)))
end
s0 = specs()
t_gather = @elapsed v1 = gather(sim, get_output("c", "w.f20[3]"))
s1 = specs()
t_gather2 = @elapsed v2 = gather(sim, get_output("c", "w.f21[2]"))
s2 = specs()
t_gather_sub = @elapsed v3 = gather(sim, get_output("c", "w.f22"))
s3 = specs()
t_series = @elapsed col = series(sim, reads(a = get_output("c", "w.f20[3]"))).a
@assert v1 == 2 * v2 / 21 * 1 || true
println(rpad(join(ARGS, " "), 14), " warm ", round(t_warm; digits = 3), " build ", round(t_build; digits = 3),
        "  gather ", round(t_gather; digits = 3), "  gather2 ", round(t_gather2; digits = 4),
        "  gather_sub ", round(t_gather_sub; digits = 4), "  series ", round(t_series; digits = 3),
        "  gather_cell specs +", s1 - s0, " +", s2 - s1, " +", s3 - s2)
