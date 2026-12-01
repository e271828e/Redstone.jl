# The NamedTuple constructor that `f` calls, `NamedTuple{names}(args::Tuple)`, for
# names unknown and args a Tuple{Float64,Float64}: its source before optimization
# (what constant propagation re-infers) and its optimized IR (what semi-concrete
# evaluation re-interprets), and the effects that decide between the two.
#   julia +1.14.0-beta2 --startup-file=no [--check-bounds=no] ctor_ir.jl
const C = Base.Compiler
sig = Tuple{Type{NamedTuple{N}} where N, Tuple{Float64,Float64}}
println("VERSION ", VERSION, "  check_bounds option ", Base.JLOptions().check_bounds)
src, rt = only(Base.code_typed_by_type(sig; optimize = false))
println("-- unoptimized, return ", rt)
for (i, s) in enumerate(src.code)
    println("  %", i, " = ", s, "  ::", src.ssavaluetypes[i])
end
ir, rt = only(Base.code_ircode_by_type(sig))
println("-- optimized IR, return ", rt)
for i in 1:length(ir.stmts)
    println("  %", i, " = ", ir.stmts[i][:stmt], "  ::", ir.stmts[i][:type])
end
println("-- effects of the call: ", Base.infer_effects(NamedTuple{N} where N, (Tuple{Float64,Float64},)))
