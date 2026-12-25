# Every call in Redstone's compiled image whose choice of method a new method could change.
using Redstone
const R = Redstone
inred(m) = (p = parentmodule(m); p === R || startswith(string(p), "Redstone."))
all_methods = Method[]; Base.visit(m -> (m isa Method && inred(m) && push!(all_methods, m); true), Core.methodtable)
live(mi) = (out = Core.CodeInstance[]; isdefined(mi, :cache) || return out; c = mi.cache;
    while true; c.owner === nothing && c.max_world == typemax(UInt) && isdefined(c, :edges) && push!(out, c); isdefined(c, :next) || break; c = c.next; end; out)
wh(m) = string(basename(string(m.file)), ":", m.line, " ", m.name)
function fname(sig)
    sig = Base.unwrap_unionall(sig); sig isa DataType && !isempty(sig.parameters) || return ("?", nothing)
    F = sig.parameters[1]; F = Base.unwrap_unionall(F)
    F === typeof(Core.kwcall) && length(sig.parameters) > 2 && (F = Base.unwrap_unionall(sig.parameters[3]))
    F isa DataType || return ("?", nothing)
    if F <: Type
        P = isempty(F.parameters) ? Any : Base.unwrap_unionall(F.parameters[1])
        return P isa DataType ? ("Type{$(nameof(P))}", parentmodule(P)) : ("Type{?}", nothing)
    end
    (string(F.name.singletonname), F.name.module)
end
# the edges of one compiled function: its static callees and its open calls
function split_edges(ci)
    callees, open = Any[], Any[]; e = ci.edges; j = 1
    while j <= length(e)
        x = e[j]
        if x isa Int; sig = e[j+1]; push!(open, sig); j += 2 + abs(x)
        elseif x isa Core.CodeInstance || x isa Core.MethodInstance
            mi = x isa Core.CodeInstance ? (x.def isa Core.MethodInstance ? x.def : x.def.def) : x
            push!(callees, mi); Base.isdispatchtuple(mi.specTypes) || push!(open, mi.specTypes); j += 1
        elseif x isa Core.Binding; j += 1
        else j += 2; end
    end
    callees, filter(s -> !Base.isdispatchtuple(s), open)
end
function main()
    ours = Dict{Any,Any}()
    for m in all_methods, mi in Base.specializations(m); cs = live(mi); isempty(cs) || (ours[mi] = split_edges(cs[1])); end
    # what a call at real types reaches, the workload's own functions left out
    todo = Any[mi for mi in keys(ours) if Base.isdispatchtuple(mi.specTypes) && !occursin("workload", string(mi.def.name))]; seen = Set(todo)
    while !isempty(todo)
        for c in ours[pop!(todo)][1]; haskey(ours, c) && !(c in seen) && (push!(seen, c); push!(todo, c)); end
    end
    extended = Set(string(nameof(f)) for f in R.DECLARATION_FAMILY)
    found = Dict{Tuple{String,String},Int}()
    for mi in seen, sig in ours[mi][2]
        (name, mod) = fname(sig)
        mod !== nothing && (mod === R || startswith(string(mod), "Redstone.")) && !(name in extended) && continue
        key = (wh(mi.def), name); found[key] = get(found, key, 0) + 1
    end
    println(length(ours), " compiled, ", length(seen), " reached at real types, ", length(found), " open calls to functions others extend, in ", length(unique(first.(keys(found)))), " functions")
    by = Dict{String,Int}(); foreach(k -> by[k[2]] = get(by, k[2], 0) + 1, keys(found))
    println("  most open: ", join(["$k $v" for (k, v) in first(sort(collect(by); by = last, rev = true), 22)], ", "))
    open(ARGS[1], "w") do io; foreach(k -> println(io, rpad(k[1], 50), k[2]), sort!(collect(keys(found)))); end
end
main()
