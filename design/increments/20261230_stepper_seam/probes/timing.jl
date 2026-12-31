# timing.jl <repeats>: the time of a warm step under the adaptive methods, in the bench's form.
# `small` accepts every attempt, at the length `h_max` sets. In `kicked` a tick moves a fast state
# every 0.1 s, so attempts are rejected, and a step there is a tick's period.
using Redstone
include(joinpath(@__DIR__, "../../../tools/bench/models.jl"))
import Redstone: BS3, DP5, Rodas5P
const repeats = parse(Int, ARGS[1])

struct Lag <: AbstractComponent; rate::Float64; end
x_init(::Lag) = (fast = 0.0, slow = 1.0)
u_types(::Lag) = (u = Float64,)
y_types(::Lag) = (y = Float64,)
y_state(::Lag, (; x)) = (y = x.fast,)
x_deriv(c::Lag, (; x, u)) = (fast = c.rate * (u.u - x.fast), slow = x.fast - x.slow)
struct Flip <: AbstractComponent end
s_init(::Flip) = (level = 1.0,)
y_types(::Flip) = (u = Float64,)
y_feedthrough(::Flip, (; s)) = (u = s.level,)
s_update(::Flip, (; s)) = (level = -s.level,)
kicked() = Group((lag = Lag(200.0), flip = Flip()); local_wires = ("flip/u" => "lag/u",))

function report(row, prepare!, advance!)
    prepare!(); advance!(100)
    prepare!(); t = @elapsed advance!(100)
    n = clamp(round(Int, 100 * 0.02 / t), 100, 100_000)      # about 20 ms
    best = minimum(1:repeats) do _
        prepare!(); GC.gc(false)
        @elapsed advance!(n)
    end
    println("DATA ", row, " ns ", round(1e9best / n; digits = 1))
end
for (name, algorithm) in (("BS3", BS3()), ("DP5", DP5()), ("Rodas5P", Rodas5P()))
    small = Simulation(model(:small); rates(:small)..., algorithm)
    report("small_$name", () -> init!(small, start(:small)), n -> run!(small; t_end = n * 1e-3))
    rig = Simulation(kicked(); h_max = 1//10, Δt_base = 1//10, algorithm)
    report("kicked_$name", () -> init!(rig), n -> run!(rig; t_end = n * 0.1))
end
