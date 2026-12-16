# Reviewer's first-use probe: the first trim! and the first linearize on a bare
# Model in a fresh process, on a transfer function and a limited integrator.
#
#   julia --startup-file=no --project=<tree> rv_firstuse.jl <tree>
tree = ARGS[1]
using Redstone
using Redstone: Group, Model, init!, set, TrimProblem, reads, get_deriv, trim!, linearize, taps,
    get_state, get_input, get_output
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const L = Redstone.Library

rig() = Group((
        tf = L.TransferFunction(num = [1.0, 2.0], den = [1.0, 3.0, 2.0, 0.5]),
        lim = L.LimitedIntegrator(lower = -10.0, upper = 10.0));
    local_wires = ("tf/y" => "lim/u",),
    input_wires = ("f" => "tf/u",),
    output_wires = ("lim/out" => "y",))

model = Model(rig(); Δt_frame = 1//50)
init!(model, set(u = (f = 0.0,)))
problem = TrimProblem(
    guess = (d = 0.1,), lower = (d = -5.0,), upper = (d = 5.0,),
    condition = d -> set(u = (f = d.d,)),
    reads = reads(ẋ = get_deriv("lim")),
    residuals = (r, d) -> (ẋ = r.ẋ,),
    tolerances = (ẋ = 1e-9,))
t_trim = @elapsed trim!(model, problem; baseline = set(u = (f = 0.0,)))
t_lin = @elapsed linearize(model, taps(x = (i = get_state("lim"),), u = (f = get_input("", :f),),
                                       y = (y = get_output("", :y),)))
println(basename(tree), " ", round(t_trim; digits = 3), " ", round(t_lin; digits = 3))
