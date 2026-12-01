# R3: a Symbol face and a Bool inside an opaque face, each fed by a component (not a root input).
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test ../classifier_selector_review_probes/r3_opaque.jl
include(joinpath(pwd(), "test/repl.jl"))
function refusal(model)
    try
        build(model); "BUILT"
    catch err
        err isa DiagnosticError || return "THREW $(typeof(err))"
        only(diagnostics(err))
    end
end
struct SymSource <: AbstractComponent end
x_init(::SymSource) = nothing
y_types(::SymSource) = (y = Symbol,)
y_state(::SymSource, _) = (y = :manual,)
struct SymbolPick <: AbstractComponent end
x_init(::SymbolPick) = nothing
u_types(::SymbolPick) = (a = Float64, b = Float64, k = Symbol)
y_types(::SymbolPick) = (y = Float64,)
y_direct(::SymbolPick, (; u)) = (y = u.k === :auto ? u.a : u.b,)
d = refusal(Group((; p = SymbolPick(), g = Gain(1.0), ks = SymSource());
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a", "ks/y" => "p/k"), input_wires = ("b" => "p/b",)))
println("Symbol face: ", d isa AlgebraicCycle ? (d.classification, d.dead, d.traced) : d)
d isa AlgebraicCycle && println("  ", message(d))

struct Tagged
    on::Bool
    name::Symbol
end
struct TaggedSource <: AbstractComponent end
x_init(::TaggedSource) = nothing
y_types(::TaggedSource) = (y = Tagged,)
y_state(::TaggedSource, _) = (y = Tagged(false, :x),)
struct OpaquePick <: AbstractComponent end
x_init(::OpaquePick) = nothing
u_types(::OpaquePick) = (a = Float64, b = Float64, cmd = Tagged)
y_types(::OpaquePick) = (y = Float64,)
y_direct(::OpaquePick, (; u)) = (y = u.cmd.on ? u.a : u.b,)
d = refusal(Group((; p = OpaquePick(), g = Gain(1.0), ts = TaggedSource());
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a", "ts/y" => "p/cmd"), input_wires = ("b" => "p/b",)))
println("Bool inside opaque face: ", d isa AlgebraicCycle ? (d.classification, d.dead, d.traced) : d)
d isa AlgebraicCycle && println("  ", message(d))
