# The workload's statements one by one at top level, as a REPL session runs them.
using Redstone
isempty(ARGS) || ARGS[1] == "plain" || @eval using $(Symbol(ARGS[1]))
const SRC = Meta.parseall(read(joinpath(pkgdir(Redstone), "src", "precompile.jl"), String)).args
bodies = Any[]
for ex in SRC
    ex isa Expr && ex.head === :function && ex.args[1] isa Expr && ex.args[1].head === :call &&
        ex.args[1].args[1] in (:loop_workload, :recording_workload, :primitive_workload) || continue
    append!(bodies, filter(e -> e isa Expr, ex.args[2].args))
end
startswith(pathof(Redstone), ARGS[2]) || error(pathof(Redstone))
const M = Redstone
const LOCALS = Set(ex.args[1] for ex in bodies if ex.head === :(=) && ex.args[1] isa Symbol)
rename(x) = x isa Symbol && x in LOCALS ? Symbol(:session_, x) : x
function rename(ex::Expr)
    ex.head === :kw && return Expr(:kw, ex.args[1], rename(ex.args[2]))
    ex.head in (:tuple, :parameters) && return Expr(ex.head, (a isa Expr && a.head === :(=) ? Expr(:(=), a.args[1], rename(a.args[2])) : rename(a) for a in ex.args)...)
    Expr(ex.head, map(rename, ex.args)...)
end
map!(rename, bodies, bodies)
function go(M, bodies)
    Base.cumulative_compile_timing(true)
    t = Base.cumulative_compile_time_ns()[1]
    foreach(ex -> Core.eval(M, ex), bodies)
    (Base.cumulative_compile_time_ns()[1] - t) / 1e6
end
println(rpad(isempty(ARGS) ? "plain" : ARGS[1], 18), " REPL session ", round(Int, go(M, bodies)), " ms compiling")
