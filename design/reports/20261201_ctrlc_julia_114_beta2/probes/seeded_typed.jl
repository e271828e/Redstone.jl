# The typed code of the testset body at test_trim.jl:976, with ForwardDiff alone and no
# Redstone, abbreviated. Nothing here runs it. From the root of a tree resolved under the beta:
#   julia +1.14.0-beta2 --startup-file=no --project=test design/reports/20261201_ctrlc_julia_114_beta2/probes/seeded_typed.jl
using ForwardDiff, InteractiveUtils
struct Tag end
seeded(::Val{names}, x, ::Type{ForwardDiff.Dual{TG,Float64,N}}) where {names,TG,N} =
    NamedTuple{names}(
        ntuple(i -> ForwardDiff.Dual{TG}(Float64(x[i]),
                                         ForwardDiff.Partials(ntuple(j -> Float64(i == j), Val(N)))),
               Val(N)))
function body33()
    keys = Val(ntuple(i -> Symbol(:d, i), 33))
    T = ForwardDiff.Dual{Tag,Float64,33}
    x = collect(range(0.0, 1.0; length = 33))
    s = seeded(keys, x, T)
    v = ForwardDiff.value(s.d7)
    v
end
abbrev(s) = replace(s, r"@NamedTuple\{d1::.*?d33::ForwardDiff\.Dual\{Tag, Float64, 33\}\}" => "NT33",
                       r"NTuple\{33, ForwardDiff\.Dual\{Tag, Float64, 33\}\}" => "TUP33",
                       "ForwardDiff.Dual{Tag, Float64, 33}" => "DUAL")
for opt in (false, true)
    ci, rt = only(code_typed(body33, (); optimize = opt))
    println("=== optimize=", opt, "  return type ", abbrev(string(rt)))
    lines = split(abbrev(sprint(show, ci)), '\n')
    println("  ", length(lines), " lines; the last 14:")
    foreach(l -> println("  ", first(l, 210)), lines[max(1, end-13):end])
    hits = findall(l -> occursin("unreachable", l) || occursin("Union{}", l), lines)
    println("  lines with unreachable/Union{}: ", hits)
    for h in hits[1:min(end, 3)], l in lines[max(1, h-4):h]
        println("    ", first(l, 210))
    end
end
