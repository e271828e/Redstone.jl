# Conference probe 2, run alike against both branches: a stage that is not finite in mid-attempt.
# The flow returns Inf past x = 0.5 and throws if it is ever given a NaN. A step that reaches past 0.5 in
# its second stage makes later stages NaN. Does the model's code meet that state?
using Redstone, StaticArrays, Printf, Logging
const R = Redstone
import Redstone: AbstractComponent, Model, BS3, DP5, Rodas5P, x_init, y_types, y_state, x_deriv, Group, init!, step!
quiet(f) = with_logger(f, NullLogger())
value(x) = R._seconds(x)
const MET = Ref(0)
struct Edge <: AbstractComponent end
x_init(::Edge) = SVector(0.0, 1.0)
y_types(::Edge) = Float64
y_state(::Edge, (; x)) = x[1]
function x_deriv(::Edge, (; x))
    (isnan(x[1]) || isnan(x[2])) && (MET[] += 1; throw(DomainError(value(x[1]), "the flow was given a NaN")))
    SVector(x[1] > 0.5 ? oftype(x[1], Inf) : one(x[1]), -x[2] + x[1])
end
fly!(m, t_end) = (while value(m.executor.clock.t) < t_end - 1e-12; step!(m; land_at = t_end); end; m)
# One substep of 1 s from x = 0, asked of the loop's own retry routine: the second stage stands at 0.64.
println("x' = 1 below 0.5 and Inf above: one substep of length 1 asked from x = 0, then what the loop accepted")
for (name, a) in (("Rodas5P", Rodas5P()), ("BS3", BS3()), ("DP5", DP5()))
    MET[] = 0
    result = try
        m = quiet(() -> Model(Group((; c = Edge())); h_max = 1, h_min = 1//10^9, algorithm = a))
        quiet(() -> init!(m))
        t_end = m.executor.clock.t + 1.0
        (h, _) = quiet(() -> R.integrate_substep!(m, 1.0, t_end, t_end))
        @sprintf("accepts a step of %.3g, x = %.6g", value(h), value(m.executor.xbuf[1]))
    catch err
        "throws " * replace(first(err isa R.StepError ? "StepError: " * sprint(showerror, err.cause) : sprint(showerror, err), 120), '\n' => ' ')
    end
    println("  ", rpad(name, 13), result, "   the flow met a NaN ", MET[], " times")
end
