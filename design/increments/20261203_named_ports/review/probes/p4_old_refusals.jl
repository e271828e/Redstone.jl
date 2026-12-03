# D-504's Rationale: "A count below one constructed before and never built,
# refused as BundleFieldError or IllegalPortType. A repeated name surfaced as
# Julia's duplicate field name in NamedTuple, with no component named."
# Run in the pre-increment tree (3b49047d), named_ports_review_old:
#   JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test -L test/repl.jl <this>
using Test
include(joinpath(pwd(), "test", "utils.jl"))

function report(label, f)
    err = failure(f)
    msg = err === nothing ? "BUILT" :
          err isa DiagnosticError ? "$(typeof(err)): $(first(sprint(showerror, err), 160))" :
          "$(typeof(err)): $(first(sprint(showerror, err), 200))"
    println(rpad(label, 50), msg)
end

fed0(c) = Group((; k = Constant(1.0), c = c))
report("SumJunction{Float64,0}() constructs", () -> SumJunction{Float64, 0}())
report("SumJunction{Float64,0} in a group", () -> build(fed0(SumJunction{Float64, 0}())))
report("Pack{Float64,0} in a group", () -> build(fed0(Pack{Float64, 0}())))
report("Or{0} in a group", () -> build(fed0(Or{0}())))
report("Unpack{Float64,0} fed a vector", () -> build(Group((; k = Constant(SVector{0, Float64}()), u = Unpack{Float64, 0}());
                                                         local_wires = ("k/y" => "u/u",))))
report("SumJunction{Float64,0} as the root", () -> build(SumJunction{Float64, 0}()))
report("SumJunction{Float64,-1} as the root", () -> build(SumJunction{Float64, -1}()))
# A repeated name in the old shape: a hand-built junction whose third parameter is a tuple.
report("Junction{F64,F64,(:a,:a)}(+) constructs", () -> Junction{Float64, Float64, (:a, :a)}(+))
report("u_types of it", () -> u_types(Junction{Float64, Float64, (:a, :a)}(+)))
