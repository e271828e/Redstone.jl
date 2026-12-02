# S6: a real Unitful quantity at a root input under the prototype, from an
# environment that develops the worktree and adds Unitful offline.
using Pkg
Pkg.activate(joinpath(@__DIR__, "unitful_env"))
Pkg.offline(true)
Pkg.develop(path = joinpath(@__DIR__, "..", "probe_value"))
Pkg.add(["Unitful", "StaticArrays"])
using Redstone, Unitful, StaticArrays
import Redstone: AbstractComponent, Group, build, x_init, u_types, y_types, y_feedthrough,
                 ProbeDual, activation, retype, DiagnosticError, message
struct Reader{P} <: AbstractComponent end
x_init(::Reader) = nothing
u_types(::Reader{P}) where {P} = (q = P,)
y_types(::Reader) = (s = Float64,)
y_feedthrough(::Reader, _) = (s = 1.0,)
Meters = typeof(1.0u"m")
for P in (Meters, SVector{2,Meters}, @NamedTuple{d::Meters, v::typeof(1.0u"m/s")})
    outcome = try
        b = build(Group((; c = Reader{P}()); input_wires = ("in" => "c/q",)); activations = (Float64, ProbeDual))
        v0 = last(only(activation(b, Float64).layout.root_inputs))
        v1 = last(only(activation(b, ProbeDual).layout.root_inputs))
        "builds: $(v0) ; dual typed as walked: $(typeof(v1) === retype(ProbeDual, P))"
    catch err
        err isa DiagnosticError ? "refused: " * message(err.carried isa Vector ? first(err.carried) : err.carried) :
                                  "RAW $(typeof(err))"
    end
    println(P, " => ", outcome)
end
