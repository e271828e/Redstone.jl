# Cold review probe: edges — the transparent field name and the sample_times sugar,
# place!'s precedence for a leafless or StopFlag-holding type that is also misnamed.
# Run from the worktree: julia --startup-file=no --project=test <this file>
module PEdges
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
failure(f) = try f(); nothing catch err; err end
function show_diags(label, f)
    err = failure(f)
    println("== ", label)
    if err isa DiagnosticError
        for d in diagnostics(err)
            println("  ", nameof(typeof(d)), " ", d isa IllegalName ? (d.path, d.site, d.name, d.declaration, d.entry, d.position) : "")
            println("    ", message(d)[1:min(end, 300)])
        end
    elseif err === nothing
        println("  BUILT")
    else
        println("  OTHER ERROR: ", sprint(showerror, err)[1:min(end, 400)])
    end
    err
end

# 1. a transparent NamedTuple field named var"a/b", and the sample_times sugar on it
struct SlashTrans{U} <: AbstractComponent; var"a/b"::U; end
local_wires(::SlashTrans) = ()
transparent_container(::SlashTrans) = Symbol("a/b")
sample_times(::SlashTrans) = (var"a/b" = Relative(2),)
show_diags("transparent field var\"a/b\" + sample_times sugar on it", () -> build(SlashTrans((x = TickCounter(),))))
b = failure(() -> nothing) === nothing ? (try build(SlashTrans((x = TickCounter(),))) catch; nothing end) : nothing
b === nothing || println("  paths: ", paths(b.structure))

struct SpaceTrans{U} <: AbstractComponent; var"my units"::U; end
local_wires(::SpaceTrans) = ()
transparent_container(::SpaceTrans) = Symbol("my units")
sample_times(::SpaceTrans) = (var"my units" = Relative(2),)
show_diags("transparent field var\"my units\" + sample_times sugar on it", () -> build(SpaceTrans((x = TickCounter(),))))

# 2. place!'s precedence: a leafless type with a misnamed field, a StopFlag nested beside a misnamed field
struct Leafless; var"a b"::Tuple{}; end
struct FlagOdd; f::StopFlag; var"a b"::Float64; end
struct LeaflessPort <: AbstractComponent end
x_init(::LeaflessPort) = nothing
y_types(::LeaflessPort) = (p = Leafless,)
y_feedthrough(::LeaflessPort, _) = (p = Leafless(()),)
show_diags("port: leafless and misnamed", () -> build(LeaflessPort()))
struct FlagPort <: AbstractComponent end
x_init(::FlagPort) = nothing
y_types(::FlagPort) = (p = FlagOdd,)
y_feedthrough(::FlagPort, _) = (p = FlagOdd(StopFlag(), 1.0),)
show_diags("port: StopFlag nested and misnamed", () -> build(FlagPort()))

# 3. the descriptor of an IllegalName failure and a :tuple refusal, against the schema
err = failure(() -> build(Group((; g = Gain(1.0)); input_wires = ("a b" => "g/e",))))
println("== descriptor(err) kinds: ", [nameof(typeof(d)) for d in diagnostics(err)])
d1 = descriptor(err)
println("  ", d1.failure.diagnostics[1])
struct OddF{T}; var"x.y"::T; end
struct OddFP <: AbstractComponent end
x_init(::OddFP) = nothing
y_types(::OddFP) = (p = OddF{Float64},)
y_feedthrough(::OddFP, _) = (p = OddF(1.0),)
err2 = failure(() -> build(OddFP()))
d2 = descriptor(err2)
println("  ", d2.failure.diagnostics[1])
import JSON, JSONSchema
schema = JSONSchema.Schema(JSON.parsefile(joinpath(pwd(), "src", "descriptor.json")))
for d in (d1, d2)
    r = JSONSchema.validate(schema, JSON.parse(JSON.json(d)))
    println("  schema: ", r === nothing ? "valid" : r)
end
struct TT{U} <: AbstractComponent; units::U; end
local_wires(::TT) = ()
transparent_container(::TT) = :units
err3 = failure(() -> build(TT((Gain(1.0),))))
d3 = descriptor(err3)
println("  ", d3.failure.diagnostics[1])
r = JSONSchema.validate(schema, JSON.parse(JSON.json(d3)))
println("  schema: ", r === nothing ? "valid" : r)
end
