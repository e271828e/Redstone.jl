# trial.jl <path of a test_show.jl> <label>: time one run of the file's tests in a fresh process
using Test
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
path, label = ARGS
f = RedstoneTests
Base.include(f.definitions, f, path); Base.include(f.test_functions, f, path)
fn = Base.invokelatest(getglobal, f, :test_show)
s = time()
ts = redirect_stdout(devnull) do; @testset "show" begin Base.invokelatest(fn) end; end
c = Test.get_test_counts(ts)
println(label, " ", VERSION, ": ", round(time() - s; digits = 1), " s, ", c.passes + c.cumulative_passes, " passed")
for n in sort(filter(n -> startswith(string(n), r"show_|test_show"), names(f; all = true)); by = string)
    g = Base.invokelatest(getglobal, f, n); g isa Function || continue
    for m in methods(g), mi in Base.specializations(m)
        print("  ", n, " ", length(Base.Compiler.compute_basic_blocks(Base.uncompressed_ast(m).code).blocks), " lowered blocks\n")
    end
end
# where each compiled instance's code runs: the symbol its `invoke` pointer names
for n in names(f; all = true)
    startswith(string(n), r"show_|test_show") || continue
    g = Base.invokelatest(getglobal, f, n); g isa Function || continue
    for m in methods(g), mi in Base.specializations(m)
        isdefined(mi, :cache) || (println("  ", n, " has no cache"); continue)
        ci = mi.cache
        while true
            fr = Base.StackTraces.lookup(ci.invoke)
            println("  ", n, " owner ", ci.owner, " invoke ", ci.invoke, " ", isempty(fr) ? "?" : fr[1].func, " specptr ", ci.specptr,
                    " inferred ", typeof(ci.inferred), " infer ", ci.time_infer_self, " compile ", ci.time_compile)
            isdefined(ci, :next) || break
            ci = ci.next
        end
    end
end
