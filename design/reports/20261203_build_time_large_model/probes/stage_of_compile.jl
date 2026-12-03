# Which compiler stage holds the time of one method specialized on the root's
# type: `Pair(::String, ::Root)`, as `Structure`'s constructor calls it.
include(joinpath(@__DIR__, "common.jl"))
using InteractiveUtils
function pairs_root(n)
    names = Tuple(Symbol(:a, i) for i in 1:n)
    Group(NamedTuple{names}(Tuple(one_aircraft() for _ in 1:n)))   # no wires: the type alone matters
end
stages(T) = (
    typed = @elapsed(code_typed(Pair, (String, T))),
    llvm_raw = @elapsed(code_llvm(devnull, Pair, (String, T); optimize = false, debuginfo = :none)),
    llvm_opt = @elapsed(code_llvm(devnull, Pair, (String, T); optimize = true, debuginfo = :none)),
    native = @elapsed(code_native(devnull, Pair, (String, T); debuginfo = :none)))
stages(typeof(pairs_root(1)))                    # the reflection itself compiles here
for n in parse.(Int, split(get(ENV, "SIZES", "2,5,8,9,10,11,12,13,16,20"), ","))
    root = pairs_root(n)
    T = typeof(root)
    s = stages(T)
    call = @elapsed Base.invokelatest(Pair, "", Base.inferencebarrier(root))   # the build's own dynamic call
    @printf("STAGE n %2d sizeof %6d bytes inline %-5s fields %5d  typed %6.3f  llvm raw %6.3f  llvm opt %6.3f  native %6.3f  first call %6.3f s\n",
            n, sizeof(T), Base.allocatedinline(T), R.nleaves === nothing ? 0 : length(string(T)) ÷ 1000, s.typed, s.llvm_raw, s.llvm_opt, s.native, call)
end
