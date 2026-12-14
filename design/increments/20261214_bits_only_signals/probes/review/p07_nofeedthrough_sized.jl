# D-520's deferral reached through a `NoFeedthrough` mark: the payload's
# `declared` is the unmarked type, which the message re-walks for the position.
include(joinpath(@__DIR__, "p01_defs.jl"))
const SP = SizedVector{2,Float64,Vector{Float64}}
struct Holds; data::SP; end
err = failure(() -> build(Group((; b = CCons{NoFeedthrough{SP}}()); input_wires = ("in" => "b/q",))))
for d in diagnostics(err)
    println(typeof(d).name.name, " ", d.site, " ", d.reason, " ", repr(d.position), " declared=", d.declared)
    println("  ", message(d))
end
# What the message would do if `declared` carried the entry as written:
println(refused_position(NoFeedthrough{SP}))
