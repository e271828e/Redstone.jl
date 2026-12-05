# P05: a port whose NamedTuple field names are no identifier: does it build, and
# do the names the framework prints resolve?
module P05
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
const NT = NamedTuple{(Symbol("x.y"), Symbol("a b"), Symbol("v[1]")),Tuple{Float64,Float64,Float64}}
struct Odd <: AbstractComponent end
x_init(::Odd) = (q = 0.5,)
y_types(::Odd) = (p = NT,)
y_state(::Odd, (; x)) = (p = NT((x.q, 2x.q, 3x.q)),)
x_deriv(::Odd, (; x)) = (q = -x.q,)
model = Model(single(Odd()); Δt_frame = 1//10)
init!(model)
println("built; leaf_names = ", leaf_names(NT))
for name in leaf_names(NT)
    r = try gather(model, get_output("c", "p." * name)) catch err; err isa DiagnosticError ? (diagnostic(err).reason, diagnostic(err).step) : typeof(err) end
    println("p.", name, " => ", repr(r))
end
println("whole => ", gather(model, get_output("c", :p)))
# unstorable position spelled with such a name
struct OddChar <: AbstractComponent end
x_init(::OddChar) = (q = 0.5,)
u_types(::OddChar) = (k = NamedTuple{(Symbol("a.b"),),Tuple{Char}},)
y_types(::OddChar) = (q = Float64,)
y_state(::OddChar, (; x)) = (q = x.q,)
x_deriv(::OddChar, (; x)) = (q = -x.q,)
d = try build(fed(OddChar(), :k)); nothing catch err; diagnostic(err) end
println("IllegalPortType position: ", d === nothing ? "built" : repr(getfield(d, :position)))
end
