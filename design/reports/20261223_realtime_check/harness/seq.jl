include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
for f in ARGS[2:end]; r = RedstoneTests.run_file(f, tempname()); println("SEQ ", f, " ", r); flush(stdout); end
