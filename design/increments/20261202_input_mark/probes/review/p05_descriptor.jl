# Charter item 5: the descriptor at 3.0 against its schema, for a marked bare
# contract, a root input into a marked face, failures carrying the mark's
# diagnostics, and whether the schema itself enforces the flag's placement.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
module P05
using ..RedstoneTests
const R = RedstoneTests
import Redstone
import Redstone: AbstractComponent, NoFeedthrough, Pinned, x_init, u_types, y_types,
    y_feedthrough, y_state, x_deriv
using Redstone: build, descriptor, Group
using JSON, JSONSchema
const SCHEMA = Schema(JSON.parsefile(joinpath(pkgdir(Redstone), "src", "descriptor.json")))

struct BareMarkedOK <: AbstractComponent end
x_init(::BareMarkedOK) = 0.0
u_types(::BareMarkedOK) = NoFeedthrough{Pinned{Float64}}
y_types(::BareMarkedOK) = Float64
y_feedthrough(::BareMarkedOK, (; x)) = x
x_deriv(::BareMarkedOK, (; u)) = u

valid(v) = (p = JSON.parse(JSON.json(v)); r = JSONSchema.validate(SCHEMA, p); r === nothing ? "valid" : "INVALID: " * sprint(show, r)[1:min(end, 300)])

function main()
    # A bare marked contract as the root: its face and the root input.
    v = descriptor(build(BareMarkedOK()))
    node = v.build.structure.nodes[1]
    println("bare marked root: ", valid(v))
    println("   inputs = ", node.inputs)
    println("   root_inputs = ", v.build.structure.root_inputs)
    # A bare marked contract inside a group, fed from a root input.
    g = Group((; c = BareMarkedOK()); input_wires = ("w" => "c/u",))
    v = descriptor(build(g))
    println("bare marked in group: ", valid(v), "  ", R.node_at(v.build, "c").inputs, "  ", v.build.structure.root_inputs)
    # Failures: the probe's refusal, the misplaced mark, the cycle.
    for (tag, f) in (("MarkedReader", () -> build(R.MarkedReader())),
                     ("BareMarkedReader", () -> build(R.BareMarkedReader())),
                     ("MarkedPort", () -> build(R.MarkedPort())),
                     ("NestedMark", () -> build(R.single(R.NestedMark()))),
                     ("cycle", () -> build(R.marked_loop(R.UnmarkedSum()))))
        err = R.failure(f)
        v = descriptor(err)
        println(tag, " failure: ", valid(v), "  failure keys = ", keys(v.failure), " ", (haskey(v.failure, :diagnostics) ? [(d.kind, get(d, :payload, nothing)) for d in v.failure.diagnostics] : ""))
    end
    # Does the schema hold the flag to inputs? Forge the writer's output.
    v = JSON.parse(JSON.json(descriptor(build(R.marked_loop()))))
    nodes = v["build"]["structure"]["nodes"]
    sum_node = only(n for n in nodes if n["path"] == "sum")
    delete!(sum_node["inputs"][2], "no_feedthrough")
    println("input face without no_feedthrough: ",
            JSONSchema.validate(SCHEMA, v) === nothing ? "valid (schema does not require it)" : "invalid")
    v = JSON.parse(JSON.json(descriptor(build(R.marked_loop()))))
    sum_node = only(n for n in v["build"]["structure"]["nodes"] if n["path"] == "sum")
    sum_node["outputs"][1]["no_feedthrough"] = true
    println("output face with no_feedthrough: ",
            JSONSchema.validate(SCHEMA, v) === nothing ? "valid (schema admits it)" : "invalid")
    v = JSON.parse(JSON.json(descriptor(build(R.marked_loop()))))
    v["build"]["structure"]["root_inputs"] = [Dict("name"=>"z","type"=>"Float64","kind"=>Dict("kind"=>"float"),"pinned"=>false,"pinned_by"=>[],"no_feedthrough"=>true)]
    println("root input with no_feedthrough: ",
            JSONSchema.validate(SCHEMA, v) === nothing ? "valid" : "invalid (refused)")
end
end
P05.main()
