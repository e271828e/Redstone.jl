# emit.jl <tree> <first files|-> <out.ll>
using InteractiveUtils
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
for f in split(ARGS[2], ','); f == "-" || Base.invokelatest(getfield(RedstoneTests, Symbol("test_", f))); end
println(stderr, "BEFORE")
for (tag, opt) in (("opt", true), ("raw", false))
    open(ARGS[3] * "." * tag * ".ll", "w") do io
        code_llvm(io, RedstoneTests.test_trim, (); raw = true, dump_module = true, optimize = opt, debuginfo = :default)
    end
end
open(ARGS[3] * ".typed", "w") do io; show(io, MIME"text/plain"(), only(code_typed(RedstoneTests.test_trim, ()))); end
println(stderr, "AFTER")
