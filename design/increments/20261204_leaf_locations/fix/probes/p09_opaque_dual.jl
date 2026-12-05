# P09: why the opaque tuple port refuses at `ProbeDual`.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using .RedstoneTests
const R = RedstoneTests
err = try R.build(R.TupleSource(); activations = (Float64, R.ProbeDual)); nothing catch e; e end
err === nothing ? println("built") : for d in R.diagnostics(err); println(typeof(d), " ", sprint(show, d)[1:min(end, 600)]); println(R.message(d)); end
