# D-504's reworded claim: a count below zero was refused as UserCodeFraming.
# Run in named_ports_review_old (3b49047d), as p4_old_refusals.jl.
using Test
include(joinpath(pwd(), "test", "utils.jl"))
function report(label, f)
    err = failure(f)
    msg = err === nothing ? "BUILT" : err isa DiagnosticError ? "$(typeof(err)): $(first(sprint(showerror, err), 140))" :
          "$(typeof(err)): $(first(sprint(showerror, err), 140))"
    println(rpad(label, 40), replace(msg, '\n' => ' '))
end
fed0(c) = Group((; k = Constant(1.0), c = c))
report("SumJunction{Float64,-1} in a group", () -> build(fed0(SumJunction{Float64, -1}())))
report("Or{-2} in a group", () -> build(fed0(Or{-2}())))
report("Pack{Float64,-1} in a group", () -> build(fed0(Pack{Float64, -1}())))
report("Unpack{Float64,-1} in a group", () -> build(fed0(Unpack{Float64, -1}())))
report("Pack{Float64,-1} as the root", () -> build(Pack{Float64, -1}()))
report("Unpack{Float64,-1} as the root", () -> build(Unpack{Float64, -1}()))
