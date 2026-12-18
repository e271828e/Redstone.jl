# Inference and allocation probe of the periphery's reads, through the real
# entry points.
#
#   julia --startup-file=no --project=<tree>/test probes/infer.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
println("tree: ", pathof(Redstone))
println("Simulation parameters: ", Base.unwrap_unionall(Simulation).parameters)

const R = Redstone
rt(f, types) = only(Base.return_types(f, types))
show_rt(label, f, types) = (t = rt(f, types);
    println(rpad(label, 34), t, isconcretetype(t) ? "  [concrete]" : ""))

sim = Simulation(R.workload_loop(); Δt_frame = 1//1000)
handle = attach!(sim, Pad("r"), Readout(y = get_output("plant"), u = get_output("actuator")))
init!(sim, set(u = (disturbance = 0.0,)))
run!(sim; t_end = 0.6)            # the counter past 511
println("counter: ", sim.control.counter)
S, H = typeof(sim), typeof(handle)

# --- inference ---
show_rt("latest(sim)", latest, (S,))
show_rt("latest(handle)", latest, (H,))
show_rt("wait_next_snapshot(handle)", wait_next_snapshot, (H,))
show_rt("_stop_hit(sim, mask)", R._stop_hit, (S, Vector{Bool}))
show_rt("_stop_hit(overloaded sim, mask)", R._stop_hit, (typeof(Simulation(overloaded(); Δt_frame = 1//10)), Vector{Bool}))
pass(handle) = (snapshot = latest(handle); out = gather(handle, snapshot); out.y + out.u)
wait_pass(handle) = (snapshot = wait_next_snapshot(handle); gather(handle, snapshot))
show_rt("latest then gather", pass, (H,))
show_rt("wait then gather", wait_pass, (H,))
show_rt("publish!(sim, roster, nothing)", R.publish!, (S, Vector{R.RosterEntry}, Nothing))

# The dynamic calls left in the loop's publication.
function dynamic_calls(f, types)
    ci = only(code_typed(f, types; optimize = true)).first
    calls = String[]
    for stmt in ci.code
        stmt isa Expr && stmt.head === :call || continue
        callee = stmt.args[1]
        callee isa GlobalRef && (callee = getglobal(callee.mod, callee.name))
        callee isa Core.Builtin && continue
        push!(calls, sprint(show, stmt)[1:min(end, 120)])
    end
    calls
end
println("publish! dynamic calls: ", dynamic_calls(R.publish!, (S, Vector{R.RosterEntry}, Nothing)))
println("_stop_hit dynamic calls: ", dynamic_calls(R._stop_hit, (typeof(Simulation(overloaded(); Δt_frame = 1//10)), Vector{Bool})))
println("wait_next_snapshot dynamic calls: ", dynamic_calls(wait_next_snapshot, (H,)))

# --- allocations ---
pass(handle)
function loop_pass(handle, n)
    acc = 0.0
    for _ in 1:n
        acc += pass(handle)::Float64
    end
    acc
end
loop_pass(handle, 10)
const N = 100_000
println("device gather bytes per pass: ", allocated_bytes(loop_pass, handle, N) / N)
for k in 1:3
    handle.last_seen = sim.control.counter - 1
    println("wait bytes past 511: ", allocated_bytes(wait_next_snapshot, handle))
end
println("latest(handle) bytes: ", allocated_bytes(latest, handle))
println("latest(sim) bytes: ", allocated_bytes(latest, sim))
stop_sim = Simulation(overloaded(); Δt_frame = 1//10)
init!(stop_sim)
mask = Bool[false]
println("_stop_hit on a requester: ", R._stop_hit(stop_sim, mask) === nothing ? "none holding" : "holding")
println("_stop_hit bytes: ", allocated_bytes(R._stop_hit, stop_sim, mask))
roster = sim.data_plane.roster
R.publish!(sim, roster)
println("publish! bytes: ", allocated_bytes(R.publish!, sim, roster))
