# Probe 4: the default operating point's seeded write, `_embed` then the scatter
# (master) against the scatter alone (this increment). Run from a tree's root:
#   julia --startup-file=no --project=test <probes>/p4_seeded_write.jl
# The statement measured is the loop body of `_linearize`'s default branch, on
# the cells `linearize` itself builds; the whole call is measured beside it.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
include(joinpath(pwd(), "test", "imports.jl"))
const fed = RedstoneTests.fed
using .RedstoneTests, BenchmarkTools, ForwardDiff, StaticArrays, Redstone, Test
const RT = RedstoneTests
import Redstone: scatter_cell!, _scratch
has_embed = isdefined(Redstone, :_embed)
println("tree: ", pwd())
for (label, world, value, taps_) in (
        ("LeafPose root input", fed(RT.PoseConsumer(), "pose"),
         RT.LeafPose(SVector(0.75, 0.0, 0.0), SMatrix{2,2}(1.0, 0.0, 0.0, 1.0)), taps(x = (q = get_state("c", :q),))),
        ("CountedPair root input", fed(RT.Drifting{RT.CountedPair{Float64}}(), :k),
         RT.CountedPair(2.0, 0.5), taps(x = (x = get_state("c", :x),))),
        ("Float64 root input (Pendulum)", fed(RT.Pendulum(), :u), 0.3, taps(x = (θ = get_state("c", :θ),))))
    sim = Simulation(world; Δt_frame = 1//10)
    init!(sim, set(u = (in = value,)))
    model = sim.model
    model_build = model.deployment.build
    T = LinearizeDual
    act = activation(model_build, T)
    seeded = _scratch(model, T)
    nominal_addr = model.exec.act.layout.addr[("", :in)]
    addr = act.layout.addr[("", :in)]
    store, nominal_store = seeded.exec.store, model.exec.store
    embed_write(store, nominal_store, addr, nominal_addr) =
        scatter_cell!(store, addr, Redstone._embed(_port_type(addr), gather_cell(nominal_store, nominal_addr), T))
    plain_write(store, nominal_store, addr, nominal_addr) =
        scatter_cell!(store, addr, gather_cell(nominal_store, nominal_addr))
    embed_write(store, nominal_store, addr, nominal_addr); plain_write(store, nominal_store, addr, nominal_addr)
    b_embed = @ballocated $embed_write($store, $nominal_store, $addr, $nominal_addr)
    b_plain = @ballocated $plain_write($store, $nominal_store, $addr, $nominal_addr)
    # The dynamic loop exactly as `_linearize` runs it: `addr` is read off a Dict,
    # so the scatter dispatches at runtime.
    face_loop_embed(seeded, model) = for face in model.deployment.build.structure.root_inputs
        a = act.layout.addr[("", face)]
        v = gather_cell(model.exec.store, model.exec.act.layout.addr[("", face)])
        scatter_cell!(seeded.exec.store, a, Redstone._embed(_port_type(a), v, T))
    end
    face_loop_plain(seeded, model) = for face in model.deployment.build.structure.root_inputs
        v = gather_cell(model.exec.store, model.exec.act.layout.addr[("", face)])
        scatter_cell!(seeded.exec.store, act.layout.addr[("", face)], v)
    end
    face_loop_embed(seeded, model); face_loop_plain(seeded, model)
    l_embed = @ballocated $face_loop_embed($seeded, $model)
    l_plain = @ballocated $face_loop_plain($seeded, $model)
    linearize(sim, taps_)
    whole = @ballocated linearize($sim, $taps_)
    println(rpad(label, 32), " statement: embed+scatter $b_embed B, scatter $b_plain B | loop: embed $l_embed B, plain $l_plain B | whole linearize $whole B")
end
