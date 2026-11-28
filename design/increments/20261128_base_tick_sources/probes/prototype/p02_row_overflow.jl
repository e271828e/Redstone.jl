# Part A: does a row whose exact period's product leaves `Int` deploy, and
# what float does each formula give? Run at cb47c437's code.
using Redstone
import Redstone: AbstractComponent, Group, Relative, Deployment, build
import Redstone: s_init, y_types, y_state, s_update
struct Tick <: AbstractComponent end
s_init(::Tick) = (n = 0,)
y_types(::Tick) = (n = Int,)
y_state(::Tick, (; s)) = (n = s.n,)
s_update(::Tick, (; s)) = (n = s.n + 1,)
for (D, base) in ((3, 1//10), (2^62, 3//7), (2^61 + 1, 5//3))
    g = Group((; a = Tick()); sample_times = (; a = Relative(D)))
    try
        dep = Deployment(build(g); Δt_frame = base, Δt_base = base)
        row = only(dep.schedule.rows)
        exact = big(D) * numerator(base) // denominator(base)
        nearest = Float64(BigFloat(numerator(exact); precision = 512) / denominator(exact))
        println("D=$D base=$base held=", repr(row.Δt), " nearest=", repr(nearest),
                " old_formula=", repr(D * Float64(base)),
                " rational_product_overflows=", (try; D * base; false; catch; true; end))
    catch err
        println("D=$D base=$base refused: ", sprint(showerror, err)[1:min(end, 300)])
    end
end
