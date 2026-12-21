# New signatures per generated function, and per expression helper, from `build` through the first
# `step!` of one model: ./run.sh <tree> counts.jl <scenario>
include(joinpath(@__DIR__, "models.jl"))
const R = Redstone
scenario = Symbol(ARGS[1])
watched = Method[]
for mod in (R, R.Library), name in names(mod; all = true)
    isdefined(mod, name) || continue
    f = getfield(mod, name); f isa Function || continue
    for m in methods(f)
        (isdefined(m, :generator) || m.name in (:_bundle_expr, :_reconstruct_expr, :_rebuild_expr, :_flatten_expr,
            :_mreconstruct_expr, :_mflatten_expr, :_accepts, :_atom, :leaf_types, :leaf_eltypes, :_cell_key)) &&
            !(m in watched) && push!(watched, m)
    end
end
mis(m) = Set{Any}(mi for mi in Base.specializations(m) if mi !== nothing)
before = Dict(m => mis(m) for m in watched)
root = model(scenario); cond = condition(scenario)
sim = Simulation(build(root); Δt_frame = 1//1000); init!(sim, cond); step!(sim)
closures = Set{Any}(); widths = Dict{Symbol,Set{Any}}()
for m in sort(watched; by = m -> (string(m.file), m.line))
    new = setdiff(mis(m), before[m])
    extra = ""
    if m.name in (:make_bundle, :make_handler_bundle)
        for mi in new
            E = Base.unwrap_unionall(mi.specTypes.parameters[2])
            E isa DataType && isconcretetype(E) || continue
            names_ = (R.StageEntry => (3, 4), R.RHSEntry => (2, 3), R.UpdateEntry => (nothing, 2), R.EventEntry => (5, 6))
            for (W, (xi, bi)) in names_
                E <: W || continue
                xi === nothing && continue
                push!(closures, (E.parameters[xi], m.name === :make_handler_bundle ? :gather_input_barrier : :gather_input, length(E.parameters[bi])))
            end
        end
    end
    isempty(new) || println(rpad(string(basename(string(m.file)), ":", m.line, " ", m.name), 42), length(new), extra)
end
println("distinct (XT, gather, bundle length) with XT !== Nothing: ", count(c -> c[1] !== Nothing, closures),
        ", with Nothing: ", count(c -> c[1] === Nothing, closures), "; distinct XT: ",
        length(unique(c[1] for c in closures if c[1] !== Nothing)))
