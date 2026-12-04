# Probe 3: where the hot path's framing sits (record §5). Run from the worktree root:
#   julia --startup-file=no --project=test ../condition_entry_probes/p3_framing.jl
# Variant A, as built: the try/catch inside `Authored`'s call, around the conversion.
# Variant B: `Authored`'s call converts with no try, and the framing is one
# try/catch around the whole `apply!`, as trim's hosting boundary would hold it.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
include(joinpath(pwd(), "test", "imports.jl"))
const fed = RedstoneTests.fed
using .RedstoneTests, BenchmarkTools, ForwardDiff, StaticArrays, Redstone, Test
const RT = RedstoneTests
import Redstone: _passes_frame, walk_steps

# The calls left un-inlined in the optimized body: the names of their methods.
function invokes(f, types)
    out = String[]
    for stmt in first(code_typed(f, types; optimize = true)).first.code
        stmt isa Expr && stmt.head === :invoke || continue
        target = stmt.args[1]
        target isa Core.CodeInstance && (target = target.def)
        target isa Core.ABIOverride && (target = target.def)
        push!(out, string(target.def.name))
    end
    out
end

# Steps 2 and 3 on the hot path at `D8`, as test_conditions.jl's pin.
const D8 = RT.D8
model = Model(RT.held_world(RT.StrictPair{Float64}(0.0, 0.0)), D8; Δt_frame = 1//10, Δt_base = 1//10)
tree(a) = combine(set(u = (in = SVector(a, D8(0.5)),)), at("c", set(x = (p = SVector(1.0, 0.5),))))
plan = compile_plan(tree(D8(1.0)), model.deployment.build, D8)
later = tree(D8(2.0))
# A conversion that can throw: `GuardedPair`'s validating constructor at the `Dual`.
guarded_model = Model(RT.held_world(RT.GuardedPair{Float64}(1.0, 0.0)), D8; Δt_frame = 1//10, Δt_base = 1//10)
guarded_tree(a) = combine(set(u = (in = SVector(a, D8(0.5)),)), at("c", set(x = (p = (1.0, 0.5),))))
guarded_plan = compile_plan(guarded_tree(D8(1.0)), guarded_model.deployment.build, D8)
guarded_later = guarded_tree(D8(2.0))

# trim's per-iteration write, test_trim.jl's pin: step 1 alone.
sim = Simulation(fed(RT.Pendulum(), :u); Δt_frame = 1//10)
trim_build = sim.model.deployment.build
TD = ForwardDiff.Dual{TrimTag,Float64,1}
exec = compile(trim_build, activation(trim_build, TD), sim.model.deployment.schedule;
               chunk_size = sim.model.exec.chunk_size, algorithm = sim.model.deployment.algorithm)
seeded(v) = (θ = ForwardDiff.Dual{TrimTag}(v, 1.0),)
trim_plan = compile_plan(override(RT.pend_base(), RT.decide_θ(seeded(0.1))), trim_build, TD)
trim_tree = override(RT.pend_base(), RT.decide_θ(seeded(0.2)))

function measure(label, f, args...)
    f(args...)
    bytes = @ballocated $f($(args)...)
    t = @belapsed $f($(args)...)
    println(rpad(label, 46), " ", lpad(bytes, 4), " B  ", lpad(round(t * 1e9; digits = 1), 7), " ns  invokes: ",
            invokes(f, Tuple{map(typeof, args)...}))
end

println("--- variant A: framing inside `Authored`, around the conversion")
measure("steps 2+3 apply!", apply!, model.exec, plan, later)
measure("trim step-1 apply!", apply!, exec, trim_plan, trim_tree)
measure("guarded steps 2+3 apply!", apply!, guarded_model.exec, guarded_plan, guarded_later)
println("  the `Authored` call alone, step 3:")
au = plan.inputs[1].authored
measure("  Authored step 3", au, later)

# Variant B: the call with no try, and the framing around `apply!`.
@eval Redstone @inline (authored::Authored{P,L})(tree) where {P,L} = convert(L, walk_steps(tree, Val(P)))::L
function framed_apply!(exec, plan, tree)
    try
        apply!(exec, plan, tree)
    catch err
        _passes_frame(err) && rethrow()
        throw(DiagnosticError(UserCodeFraming(fn = "convert", cause = err)))
    end
end
println("--- variant B: no try in `Authored`; one try around `apply!`, trim's boundary")
measure("steps 2+3 apply! (unframed)", apply!, model.exec, plan, later)
measure("steps 2+3 framed_apply!", framed_apply!, model.exec, plan, later)
measure("guarded apply! (unframed)", apply!, guarded_model.exec, guarded_plan, guarded_later)
measure("guarded framed_apply!", framed_apply!, guarded_model.exec, guarded_plan, guarded_later)
measure("trim step-1 framed_apply!", framed_apply!, exec, trim_plan, trim_tree)
measure("  Authored step 3 (no try)", au, later)
