# The body of the testset at test_trim.jl:976, alone. From the root of a tree resolved under the beta:
#   julia +1.14.0-beta2 --startup-file=no --project=test design/reports/20261201_ctrlc_julia_114_beta2/probes/seeded_body.jl
using Test, ForwardDiff, Redstone
using Redstone: _seeded, TrimTag

function body()
    decision_keys = Val(ntuple(i -> Symbol(:d, i), 33))
    T = ForwardDiff.Dual{TrimTag, Float64, 33}
    d = collect(range(0.0, 1.0; length = 33))
    seeded = _seeded(decision_keys, d, T)
    println(stderr, "seeded built: ", typeof(seeded).name.name, " with ", length(seeded), " fields")
    v = ForwardDiff.value(seeded.d7)
    println(stderr, "value read: ", v)
    @test v === d[7]
    @test ForwardDiff.partials(seeded.d7).values === ntuple(j -> Float64(j == 7), 33)
end
println(stderr, "VERSION ", VERSION, " check-bounds ", Base.JLOptions().check_bounds)
body()
println(stderr, "end")
