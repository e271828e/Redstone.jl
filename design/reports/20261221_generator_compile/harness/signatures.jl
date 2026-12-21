# The whole `precompile` of an affected generated function on types new to the process, generator
# and emitted body together, after one warm-up type: ./run.sh <tree> signatures.jl
# Each row has types of its own. Every figure is in ms: the generator called alone, then `precompile`.
using Redstone, StaticArrays, ForwardDiff
const R = Redstone
const N_NEW = 5
const TB = R.SignalTable{@NamedTuple{var"Core.Float64"::Vector{Float64}}}
const V = Vector{Float64}
const C = R.ExecutionCursor
const CL = R.Clock{Float64}
const NT0 = NamedTuple{(),Tuple{}}
for row in 1:12, k in 0:N_NEW
    @eval struct $(Symbol(:P, row, :_, k)); a::Float64; b::Float64; end
end
port(row, k) = getfield(Main, Symbol(:P, row, :_, k))
state(row, k) = NamedTuple{(Symbol(:q, row, :_, k), Symbol(:v, row, :_, k)),Tuple{Float64,Float64}}
const U = @NamedTuple{u::R.CellAddr{Float64,1}}
wide(row, n) = NamedTuple{ntuple(i -> Symbol(:c, row, :_, i), n),NTuple{n,Float64}}
struct Box{T}; a::T; b::T; end
const D(k) = ForwardDiff.Dual{Val{k},Float64,2}

rows = [
    ("make_bundle, stage", R.make_bundle, k -> (R.StageEntry{typeof(sin),Int,state(1, k),(:x, :u, :t),U,NT0,NT0,CL,Nothing,Nothing,Nothing}, TB, V)),
    ("make_bundle, x_deriv", R.make_bundle, k -> (R.RHSEntry{Int,state(2, k),(:x, :u, :t),U,NT0,CL,Nothing,Nothing}, TB, V)),
    ("make_bundle, update", R.make_bundle, k -> (R.UpdateEntry{port(3, k),(:s, :u, :Δt),U,NT0,CL,Base.RefValue{Float64},Nothing}, TB, V)),
    ("make_bundle, event", R.make_bundle, k -> (R.EventEntry{typeof(sin),typeof(cos),Nothing,Int,state(4, k),(:x, :u, :t),U,NT0,CL,Nothing,Nothing}, TB, V)),
    ("make_handler_bundle", R.make_handler_bundle, k -> (R.EventEntry{typeof(sin),typeof(cos),Nothing,Int,state(5, k),(:x, :u, :t),U,NT0,CL,Nothing,Nothing}, TB, V)),
    ("reconstruct", R.reconstruct, k -> (Type{state(6, k)}, V, Int)),
    ("flatten!", R.flatten!, k -> (V, Int, port(7, k))),
    ("flatten_state!, named", R.flatten_state!, k -> (V, Int, NamedTuple{(:p,),Tuple{port(8, k)}}, Type{NamedTuple{(:p,),Tuple{port(8, k)}}}, Type{Float64}, String, Symbol, Symbol, Nothing)),
    ("flatten_state!, bare", R.flatten_state!, k -> (V, Int, port(9, k), Type{port(9, k)}, Type{Float64}, String, Symbol, Symbol, Nothing)),
    ("gather_cell", R.gather_cell, k -> (TB, R.CellAddr{port(10, k),1})),
    ("scatter_cell!", R.scatter_cell!, k -> (TB, R.CellAddr{port(11, k),1}, port(11, k))),
    ("scatter_group!, embedded Dual", R.scatter_group!, k -> (TB, R.CellAddr{Box{D(k)},1}, Box{Float64}, Type{D(k)}, String, Symbol)),
    ("map_input, new width", R.map_input, k -> (wide(1, 5 + k), R.TableBinding{wide(1, 5 + k)})),
    ("map_input, width 5", R.map_input, k -> (wide(100 + k, 5), R.TableBinding{wide(100 + k, 5)})),
]
function argsof(f, types)
    m = which(f, types)
    env = ccall(:jl_type_intersection_with_env, Any, (Any, Any), Tuple{typeof(f),types...}, m.sig)[2]
    m.generator.gen, (env..., typeof(f), types...)
end
ms(t) = round(1e3t; digits = 1)
# A mode per process, since the generator called alone would warm the `precompile` after it.
for (label, f, types) in rows
    ts = map(0:N_NEW) do k
        if ARGS[1] == "alone"
            gen, args = argsof(f, types(k))
            t0 = time_ns(); Base.invokelatest(gen, args...); (time_ns() - t0) / 1e9
        else
            @elapsed precompile(f, types(k)) || error("not compiled: $label")
        end
    end
    println(rpad(label, 32), ARGS[1], " warm-up ", ms(ts[1]), " new ", join(ms.(ts[2:end]), " "), " mean ", ms(sum(ts[2:end]) / N_NEW))
end
