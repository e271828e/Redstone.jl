# The examples' testset, run from the mutant's copy of the tree. It throws if a test fails.
run(`$(Base.julia_cmd()) --startup-file=no --project=examples/test examples/test/runtests.jl longitudinal`)
