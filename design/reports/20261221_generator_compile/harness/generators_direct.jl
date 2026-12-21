# Runs every generator of Redstone directly, without inferring or compiling what it emits,
# on signatures new to the process, so the time is the generator's own. With --trace-compile
# it also lists what each new signature compiles.
# Each generator gets types of its own, so no row profits from an earlier one.
# `width` gives each new signature a new width too, which shows what compiles per tuple length.
#   julia --project=test --startup-file=no generators_direct.jl [width] [--mark]
using Redstone, StaticArrays
const WIDTH = "width" in ARGS
w(k, n) = WIDTH ? n + (k % 100) : n   # the width of signature `k`
const R = Redstone
all_modules = (R, R.Library)
gens = Method[]
for mod in all_modules, name in names(mod; all = true)
    isdefined(mod, name) || continue
    f = getfield(mod, name)
    f isa Function || continue
    for m in methods(f)
        m.module in all_modules && isdefined(m, :generator) && !(m in gens) && push!(gens, m)
    end
end
# Types new per `k`: `n` fields, distinct field names, a distinct nested struct.
# An `SVector` type is shared by the generators, so the nested field is a struct too.
for g in 1:42, k in 1:6
    j = 100g + k
    @eval struct $(Symbol(:Inner, j)); c::Float64; d::Float64; end
    @eval struct $(Symbol(:Leafy, j)); a::Float64; b::$(Symbol(:Inner, j)); end
end
leafy(k) = getfield(Main, Symbol(:Leafy, k))
nt(k, n, T = Float64) = NamedTuple{ntuple(i -> Symbol(:f, k, :_, i), n),NTuple{n,T}}
names_of(k, n) = ntuple(i -> Symbol(:f, k, :_, i), n)
rest(k) = ntuple(_ -> Float64, w(k, 2) - 1)
XT(k) = NamedTuple{names_of(k, w(k, 2)),Tuple{leafy(k),rest(k)...}}
P(k) = leafy(k)
CA(k) = R.CellAddr{P(k),1}
const TB = R.SignalTable{@NamedTuple{var"Core.Float64"::Vector{Float64}}}
const V = Vector{Float64}
const C = R.ExecutionCursor
tup(k, n) = Tuple{ntuple(i -> Val{(k, i)}, n)...}
addrs(k) = NamedTuple{names_of(k, w(k, 2)),Tuple{CA(k),(R.CellAddr{L,1} for L in rest(k))...}}
vals(k) = NamedTuple{names_of(k, w(k, 2)),Tuple{P(k),rest(k)...}}
CL = R.Clock{Float64}
stage(k) = R.StageEntry{typeof(sin),P(k),XT(k),(:x, :u, :t),addrs(k),NamedTuple{(),Tuple{}},addrs(k),CL,Nothing,Nothing,Nothing}
rhs(k) = R.RHSEntry{P(k),XT(k),(:x, :u, :y),addrs(k),addrs(k),CL,Nothing,Nothing}
upd(k) = R.UpdateEntry{P(k),(:s, :u, :Δt),addrs(k),addrs(k),CL,Base.RefValue{nt(k, w(k, 2))},Nothing}
evt(k) = R.EventEntry{typeof(sin),typeof(cos),Nothing,P(k),XT(k),(:x, :u, :m),addrs(k),addrs(k),CL,Nothing,Nothing}
batch(k) = R.Batch{Tuple{P(k),rest(k)...},NTuple{w(k, 2),Bool}}
SIGS = Dict{Tuple{Symbol,Int},Any}()       # (function, nth method by line) => k -> argument types
sig!(f, name, nth = 1) = SIGS[(name, nth)] = f
sig!(k -> (Type{XT(k)}, V, Int), :reconstruct)
sig!(k -> (V, Int, P(k)), :flatten!)
sig!(k -> (V, Int, XT(k), Type{XT(k)}, Type{Float64}, String, Symbol, Symbol, Nothing), :flatten_state!, 1)
sig!(k -> (V, Int, P(k), Type{P(k)}, Type{Float64}, String, Symbol, Symbol, Nothing), :flatten_state!, 2)
sig!(k -> (nt(k, w(k, 2)), Val{names_of(k, 1)}), :walk_steps)
sig!(k -> (tup(k, w(k, 3)), Val{k}), :_read_entries)
sig!(k -> (Val{Symbol(:pre, k)}, Val{w(k, 3)}), :resolve_names)
sig!(k -> (nt(k, w(k, 3)), Int, Val{(3k, 3k + 1, 3k + 2)}), :selected_input)
sig!(k -> (batch(k), batch(k)), :_merge)
sig!(k -> (TB, Tuple{CA(k),(R.CellAddr{L,1} for L in rest(k))...}, batch(k)), :_apply!)
sig!(k -> (nt(k, w(k, 2), Vector{UnitRange{Int}}), nt(k, w(k, 2), V), Int), :_cell_pages)
sig!(k -> (nt(k, w(k, 2), Matrix{Float64}), nt(k, w(k, 2), Vector{UnitRange{Int}}), nt(k, w(k, 2), V), Int), :_copy_ranges!)
sig!(k -> (batch(k),), :_record_size)
sig!(k -> (Ptr{UInt8}, batch(k)), :_store_entries!)
sig!(k -> (nt(k, w(k, 3)), R.TableBinding{nt(k, w(k, 3))}), :map_input)
sig!(k -> (tup(k, w(k, 3)), Val{k}), :_authored_values)
sig!(k -> (tup(k, w(k, 3)), R.Executor, Val{k}), :_writes!)
sig!(k -> (tup(k, w(k, 3)), Val{k}), :_sweep_prefixes)
sig!(k -> (stage(k), TB, V), :make_bundle, 1)
sig!(k -> (rhs(k), TB, V), :make_bundle, 2)
sig!(k -> (upd(k), TB, V), :make_bundle, 3)
sig!(k -> (evt(k), TB, V), :make_bundle, 4)
sig!(k -> (evt(k), TB, V), :make_handler_bundle)
for (name, rest) in ((:_project_chunks, (V, C)), (:_project_walk, (V, C)),
                     (:_guard_chunks, (TB, V, Vector{Bool}, V, C)), (:_guard_walk, (TB, V, Vector{Bool}, V, C)),
                     (:_fire_chunks, (TB, V, Vector{Bool}, C)), (:_fire_walk, (TB, V, Vector{Bool}, C)),
                     (:_walk, (TB, V, V, C)), (:_walk_at, (TB, V, V, C, Int)))
    sig!(k -> (tup(k, w(k, 3)), rest...), name)
end
sig!(k -> (tup(k, w(k, 3)),), :_walk_chunks, 1)
sig!(k -> (tup(k, w(k, 3)), Int), :_walk_chunks, 2)
# The successor's type equal to the store's never reaches the generator, so a permuted one does.
sig!(k -> (Base.RefValue{vals(k)}, NamedTuple{reverse(names_of(k, w(k, 2))),Tuple{rest(k)...,P(k)}}, String, Symbol), :_store_successor!)
sig!(k -> (Base.RefValue{vals(k)}, vals(k), String, Symbol, Nothing), :_merge_modes!)
sig!(k -> (TB, CA(k)), :gather_cell)
sig!(k -> (TB, CA(k), P(k)), :scatter_cell!)
sig!(k -> (addrs(k), TB), :gather_group)
sig!(k -> (TB, addrs(k), vals(k), Type{Float64}, String, Symbol), :scatter_group!, 1)
sig!(k -> (TB, CA(k), P(k), Type{Float64}, String, Symbol), :scatter_group!, 2)
sig!(k -> (nt(k, w(k, 2), V),), :_captured_blocks)
sig!(k -> (nt(k, w(k, 2), V), nt(k, w(k, 2), V)), :_copy_blocks!)

nth(m) = findfirst(==(m), sort(filter(g -> g.name === m.name, gens); by = g -> g.line))
sort!(gens; by = m -> (string(m.file), m.line))
missing_sigs = [(m.name, nth(m)) for m in gens if !haskey(SIGS, (m.name, nth(m)))]
println("generators: ", length(gens), " without a probe signature: ", missing_sigs)
function run_generator(gen, args)
    t0 = time_ns(); expr = Base.invokelatest(gen, args...); (time_ns() - t0) / 1e6, expr
end
argsof(m, types) = begin
    f = getfield(m.module, m.name)
    env = ccall(:jl_type_intersection_with_env, Any, (Any, Any), Tuple{typeof(f),types...}, m.sig)::Core.SimpleVector
    env[1] === Union{} && error("no match for $(m.name) $types")
    (env[2]..., typeof(f), types...)
end
mark = "--mark" in ARGS
for (g, m) in enumerate(gens)
    haskey(SIGS, (m.name, nth(m))) || continue
    ts = Float64[]; local expr
    for k in 1:6
        args = argsof(m, SIGS[(m.name, nth(m))](100g + k))
        mark && (println(stderr, "MARK ", basename(string(m.file)), ":", m.line, ":", m.name, " ", k); flush(stderr))
        t, expr = run_generator(m.generator.gen, args)
        push!(ts, t)
        mark && (println(stderr, "MARK none 0"); flush(stderr))
    end
    text = replace(string(Base.remove_linenums!(expr)), r"\s+" => " ")
    println(rpad(string(basename(string(m.file)), ":", m.line, " ", m.name), 44),
            " warm-up ", lpad(round(ts[1]; digits = 2), 6), "  new ", join(lpad.(round.(ts[2:end]; digits = 2), 6), " "),
            "   ", occursin("ConformanceFailure", text) ? "THROWS" : first(text, 60))
end
