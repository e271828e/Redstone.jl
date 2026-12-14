# An abstract `y_types` entry whose parameter bound refuses the marker scalar:
# the D-520 deferral names `:not_concrete` because `_entry_refusal` reads the
# site `:port` as concrete-or-cause. The mutant entry_site_blind gives `:scalar_bound`.
include(joinpath(@__DIR__, "p01_defs.jl"))
abstract type AT{T<:AbstractFloat} end
err = failure(() -> build(Group((; a = CEmit{AT{Float64}}()))))
for d in diagnostics(err)
    println(typeof(d).name.name, " ", d.site, " ", d.reason, " ", repr(d.position), " declared=", d.declared)
end
