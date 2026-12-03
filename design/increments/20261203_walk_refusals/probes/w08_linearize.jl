# linearize's `u` tap on a root input whose type has no walked type: a static
# vector whose bound refuses every scalar but a float, pinned by its consumer. At the
# tip `retype` throws in `_seeded_tap`; on the prototype the tap is refused.
module W08
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
struct Gain1{T<:AbstractFloat} <: FieldVector{2,T}
    v::T
    w::T
end
struct Decay <: AbstractComponent end
x_init(::Decay) = (x = 1.0,)
u_types(::Decay) = (k = Pinned{Gain1{Float64}},)
y_types(::Decay) = (y = Float64,)
y_state(::Decay, (; x)) = (y = x.x,)
x_deriv(::Decay, (; x, u)) = (x = -u.k[1] * x.x,)
model = fed(Decay(), :k)
sim = Simulation(model; Δt_frame = 1//10)
init!(sim, set(u = (in = Gain1(1.0, 0.0),)))
try
    lin = linearize(sim, taps(x = (x = get_state("c", :x),), u = (in = get_input_face("in[1]"),)))
    println("linearized: ", lin)
catch err
    d = err isa DiagnosticError ? only(diagnostics(err)) : err
    println(typeof(d), " ", d isa Redstone.Diagnostic ? (d.reason, d.pinning) : first(sprint(showerror, err), 200))
end
end
