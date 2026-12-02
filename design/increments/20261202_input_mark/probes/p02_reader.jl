include(joinpath(pwd(), "test", "RedstoneTests.jl"))
const R = RedstoneTests
for c in (R.MarkedReader(), R.BareMarkedReader())
    err = R.failure(() -> R.build(R.single(c)))
    println(nameof(typeof(c)), ": ", typeof(err), " => ", [typeof(d) for d in R.diagnostics(err)])
    for d in R.diagnostics(err); println("   ", d); end
end
