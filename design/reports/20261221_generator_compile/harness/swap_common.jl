# Re-evaluates in Redstone, from one tree copy's text, the affected helpers and every generator that
# calls them. A generator runs in the world of its own definition, so a new helper alone changes nothing.
const SWAPPED = (:_atom, :_reconstruct_expr, :_rebuild_expr, :_flatten_expr, :_mreconstruct_expr, :_mflatten_expr,
                 :reconstruct, :flatten!, :flatten_state!, :gather_cell, :scatter_cell!, :_bundle_expr, :make_bundle,
                 :make_handler_bundle)
defined(ex) = ex isa Expr ? (ex.head === :macrocall ? defined(ex.args[end]) :
    ex.head in (:function, :(=), :where, :call, :(::)) ? defined(ex.args[1]) : nothing) : ex
function swap!(tree)
    n = 0
    for file in ("leaves.jl", "table.jl", "executor.jl")
        path = joinpath(@__DIR__, tree, "src", file)
        for ex in Meta.parseall(read(path, String); filename = path).args
            ex isa Expr && defined(ex) in SWAPPED && (Core.eval(Redstone, ex); n += 1)
        end
    end
    println("swapped ", n, " definitions from ", tree)
end
