# R4: cost at the cap under the sampled fallback, and many one-instance enum leaves.
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test ../classifier_selector_review_probes/r4_cost.jl
include(joinpath(pwd(), "test/repl.jl"))
function refusal(model)
    try build(model); "BUILT" catch err; err isa DiagnosticError || rethrow(); only(diagnostics(err)) end
end
struct SampledFlags{N} <: AbstractComponent end
x_init(::SampledFlags) = nothing
u_types(::SampledFlags{N}) where {N} = (a = Float64, b = Float64, flags = SVector{N, Bool})
y_types(::SampledFlags) = (y = Float64,)
y_direct(::SampledFlags, (; u)) = (y = all(u.flags) ? (u.a > 0 ? 2u.a : -u.a) : u.b,)
loop(p) = Group((; p, g = Gain(1.0)); local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                input_wires = ("b" => "p/b", "flags" => "p/flags"))
for N in (2, 16, 16)
    t = @elapsed d = refusal(loop(SampledFlags{N}()))
    println("SampledFlags{$N}: $(round(t; digits = 2)) s, $(d.classification), $(d.traced)")
end
@enum Solo ONLY
struct SoloMany{N} <: AbstractComponent end
x_init(::SoloMany) = nothing
u_types(::SoloMany{N}) where {N} = (a = Float64, b = Float64, ks = SVector{N, Solo})
y_types(::SoloMany) = (y = Float64,)
y_direct(::SoloMany, (; u)) = (y = u.ks[1] == ONLY ? u.a : u.b,)
for N in (8, 32, 64)
    t = @elapsed d = refusal(Group((; p = SoloMany{N}(), g = Gain(1.0)); local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                                   input_wires = ("b" => "p/b", "ks" => "p/ks")))
    println("SoloMany{$N}: $(round(t; digits = 2)) s, $(d isa AlgebraicCycle ? (d.classification, d.traced) : d)")
end
