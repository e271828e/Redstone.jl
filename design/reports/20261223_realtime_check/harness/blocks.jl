# blocks.jl <tree> : the LLVM basic blocks of every test function, and of each testset of test_trim compiled alone
using InteractiveUtils
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
const T = RedstoneTests
function blocks(f)
    s = sprint(io -> code_llvm(io, f, (); raw = true, dump_module = false, optimize = true, debuginfo = :none))
    c = count(l -> occursin(r"^[^ ;].*:(\s+; preds.*)?$", l), eachline(IOBuffer(s))) + 1
    m = match(r"gcframe\d* = alloca \[(\d+) x ptr\]", s)
    (c, m === nothing ? 0 : parse(Int, m[1]))
end
rows = [(blocks(T.test_function(n))..., n) for n in T.FILES]
for r in sort(rows; rev = true); println("FILE ", r[3], " blocks ", r[1], " slots ", r[2]); end
top = Meta.parseall(read(joinpath(ARGS[1], "test", "test_trim.jl"), String))
fn = only(e for e in top.args if e isa Expr && e.head === :function && e.args[1] == :(test_trim()))
sets = filter(e -> e isa Expr && e.head === :macrocall, fn.args[2].args)
rows = map(enumerate(sets)) do (i, e)
    f = Core.eval(T, Expr(:function, Expr(:call, Symbol("sub_", i)), e))
    (Base.invokelatest(blocks, f)..., i, first(string(e.args[3]), 80))
end
for r in rows; println("SET ", r[3], " blocks ", r[1], " slots ", r[2], " ", r[4]); end
println("TOTAL ", sum(first, rows))
