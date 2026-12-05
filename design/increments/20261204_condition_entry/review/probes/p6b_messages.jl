# Follow-ups to p6: x home with a scalar state; the width-4 Dual's cause; clause B
# raised from apply! by a Vector{Any} whose contents turn to Duals.
module P6b
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
struct FTag end
dd(v, slot = 1) = ForwardDiff.Dual{Nothing}(v, ntuple(i -> Float64(i == slot), 8)...)
fd(v) = ForwardDiff.Dual{FTag}(v, ntuple(i -> Float64(i == 1), 8)...)
w4(v) = ForwardDiff.Dual{Nothing}(v, 1.0, 0.0, 0.0, 0.0)
full(err) = err isa DiagnosticError ? sprint(showerror, err) : "RAW " * sprint(showerror, err)
f00 = rworld(0.0, 0.0)
for (label, tree, T) in (("foreign [x scalar @ D8]", rhomes(fd(1.0)).x, D8),
                         ("activation Dual [x scalar @ F64]", rhomes(dd(1.0)).x, Float64),
                         ("width-4 [u @ D8]", rhomes(w4(1.0)).u, D8),
                         ("width-4 [x @ D8]", rhomes(w4(1.0)).x, D8))
    e = try
        resolve_condition(tree, build(f00; activations = (Float64, T)), T); "no throw"
    catch err
        first(full(err), 700)
    end
    println(label, "\n    ", replace(e, "ForwardDiff.Dual{Nothing, Float64, 8}" => "D8"))
end
# clause B from apply!: a Vector{Any} compiles as a constant, then carries Duals
for home in (:u, :x)
    model = Model(f00, D8; Δt_frame = 1//10, Δt_base = 1//10)
    tree(v) = home === :u ? set(u = (in = v,)) : at("c", set(x = (p = v,)))
    e = try
        plan = compile_plan(tree(Any[1.0][1:1]), model.deployment.build, D8)  # scalar? no: a Vector
        "compiled"
    catch err
        first(full(err), 300)
    end
    println("Vector{Any} into scalar [$home]: ", e)
end
g = rworld(SVector(0.0, 0.0))
for home in (:u, :x)
    model = Model(g, D8; Δt_frame = 1//10, Δt_base = 1//10)
    tree(v) = home === :u ? set(u = (in = v,)) : at("c", set(x = (p = v,)))
    plan = compile_plan(tree(Any[1.0, 0.0]), model.deployment.build, D8)
    println("Authored: ", typeof(home === :u ? plan.inputs[1].authored : plan.xs[1].authored))
    e = try
        apply!(model.exec, plan, tree(Any[dd(1.0), dd(0.0)])); "no throw"
    catch err
        first(full(err), 700)
    end
    println("Vector{Any} later Duals [$home @ D8] apply!:\n    ", replace(e, "ForwardDiff.Dual{Nothing, Float64, 8}" => "D8"))
end
end
