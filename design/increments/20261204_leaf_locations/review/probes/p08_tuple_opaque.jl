# P08: an index step into a tuple that is an opaque leaf (it holds a Symbol).
module P08
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
struct SymTuple <: AbstractComponent end
x_init(::SymTuple) = (q = 0.5,)
y_types(::SymTuple) = (t = Tuple{Float64,Symbol},)
y_state(::SymTuple, (; x)) = (t = (x.q, :up),)
x_deriv(::SymTuple, (; x)) = (q = -x.q,)
model = Model(single(SymTuple()); Δt_frame = 1//10)
init!(model)
println("whole: ", gather(model, get_output("c", :t)))
for leaf in ("t[1]", "t[2]")
    r = try gather(model, get_output("c", leaf)) catch err
        err isa DiagnosticError ? (diagnostic(err).reason, diagnostic(err).step) : (typeof(err), sprint(showerror, err)[1:min(end, 120)])
    end
    println(leaf, " => ", r)
end
end
