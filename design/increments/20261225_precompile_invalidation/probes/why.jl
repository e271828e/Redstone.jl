# For every Redstone method a package's load discards directly, the calls in it on untyped values.
using Redstone
const LOG = ccall(:jl_debug_method_invalidation, Any, (Cint,), 1)
for p in ARGS; @eval using $(Symbol(p)); end
ccall(:jl_debug_method_invalidation, Any, (Cint,), 0)
isred(mi) = mi isa Core.MethodInstance && mi.def isa Method && startswith(string(parentmodule(mi.def)), "Redstone")
wh(mi) = string(basename(string(mi.def.file)), ":", mi.def.line, " ", mi.def.name)
# entry points: the Redstone instance at the least depth of its chain
entries = Dict{Any,Set{String}}()
let block = Any[]
    for i in eachindex(LOG)
        x = LOG[i]
        if x isa Method && i < length(LOG) && LOG[i+1] isa String
            owner = Dict{Int,Any}()
            for j in 1:length(block)-1
                mi = block[j] isa Core.CodeInstance ? block[j].def : block[j]
                (mi isa Core.MethodInstance && block[j+1] isa Integer) || continue
                k = Int(block[j+1])
                filter!(p -> p.first < k, owner)
                isred(mi) || continue
                isempty(owner) && push!(get!(entries, mi, Set{String}()), string(x.name))
                owner[k] = mi
            end
            empty!(block)
        elseif !(x isa Method) && !(x isa String && i > 1 && LOG[i-1] isa Method); push!(block, x); end
    end
end
CC = Core.Compiler
argt(ci, a) = a isa Core.SSAValue ? CC.widenconst(ci.ssavaluetypes[a.id]) : a isa Core.Argument ? CC.widenconst(ci.slottypes[a.n]) :
              a isa GlobalRef ? (isdefined(a.mod, a.name) ? Core.Typeof(getglobal(a.mod, a.name)) : Any) : a isa QuoteNode ? Core.Typeof(a.value) : Core.Typeof(a)
seen = Set{String}()
for (mi, names) in sort(collect(entries); by = p -> wh(p.first))
    w = wh(mi); w in seen && continue; push!(seen, w)
    println("## ", w, "   [", join(names, " "), "]")
    r = try Base.code_typed_by_type(mi.specTypes; debuginfo = :source) catch; continue end
    isempty(r) && continue
    ci = r[1][1]; ci isa Core.CodeInfo || continue
    out = String[]
    for (pc, s) in enumerate(ci.code)
        s isa Expr && s.head === :(=) && (s = s.args[2])
        (s isa Expr && s.head in (:call, :invoke)) || continue
        args = s.head === :invoke ? s.args[2:end] : s.args
        f = args[1]; ts = [argt(ci, a) for a in args[2:end]]
        F = argt(ci, f)
        (F <: Core.Builtin || F <: Core.IntrinsicFunction) && continue
        any(T -> T isa Type && !isconcretetype(T) && !(T isa DataType && T <: Type), ts) || any(T -> T === Type, ts) || continue
        lines = try [string(basename(string(l.file)), ":", l.line) for l in Base.IRShow.buildLineInfoNode(ci.debuginfo, mi, pc)] catch; String[] end
        push!(out, string("     ", first(string(f), 40), "(", join((first(string(T), 34) for T in ts), ", "), ")  @ ", join(filter(l -> isfile(joinpath(pkgdir(Redstone), "src", first(split(l, ':')))) , lines), " < ")))
    end
    foreach(println, first(unique(out), 7))
end
