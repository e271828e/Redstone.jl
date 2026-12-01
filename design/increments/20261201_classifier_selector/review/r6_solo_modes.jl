# R6: many one-instance enum leaves in a mode store: one combination, but the product's arity grows.
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test ../classifier_selector_review_probes/r6_solo_modes.jl
include(joinpath(pwd(), "test/repl.jl"))
@enum Solo ONLY
struct SoloModes{N} <: AbstractComponent end
x_init(::SoloModes) = nothing
m_init(::SoloModes{N}) where {N} = (ks = SVector{N, Solo}(ntuple(_ -> ONLY, N)),)
u_types(::SoloModes) = (a = Float64, b = Float64)
y_types(::SoloModes) = (y = Float64,)
y_direct(::SoloModes, (; m, u)) = (y = m.ks[1] == ONLY ? u.a : u.b,)
for N in (8, 64, 256)
    t = @elapsed d = try build(Group((; p = SoloModes{N}(), g = Gain(1.0)); local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                                     input_wires = ("b" => "p/b",))); "BUILT"
                     catch err; err isa DiagnosticError ? only(diagnostics(err)) : rethrow() end
    println("SoloModes{$N}: $(round(t; digits = 2)) s, ", d isa AlgebraicCycle ? (d.classification, d.traced) : d)
end
