# Charter Q1 and Q3: construction paths, inference and allocation across a
# roster change and a second run. Run on both trees.
#   julia --startup-file=no --project=<tree>/test probe_construct.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const R = Redstone
println("tree: ", pathof(Redstone))

chain() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"), input_wires = ("u" => "p/u",))
other() = Group((; p = Plant(), f = Fn{Float64,Bool}(>(0.0)));
                local_wires = ("p/y" => "f/u",), input_wires = ("u" => "p/u",))

try_(label, f) = println(rpad(label, 46), try
        r = f(); "ok: " * string(typeof(r))[1:min(end, 120)]
    catch err
        "throws " * string(nameof(typeof(err)))
    end)

# --- Q1 ---
println("methods(Simulation):")
for m in methods(Simulation); println("  ", m.sig); end
model = Model(chain(); Δt_frame = 1//10)
model2 = Model(other(); Δt_frame = 1//10)
M, ST, ST2 = typeof(model), typeof(model.exec.table), typeof(model2.exec.table)
println("ST == ST2: ", ST == ST2)
ctl() = R.Control(5.0)
mkrun(m) = (t = m.exec.table; R.Run(R.RunLog(true, true, R._whole_ranges(t.blocks), Symbol[], String[], 1, typemax(Int), t),
                                   nothing, nothing, nothing, 0, 0, false))
if isdefined(R, :Run) && hasmethod(R.Control, Tuple{Float64})
    try_("Simulation{M,ST2}(model, plane2, ctl, run)", () -> Simulation{M,ST2}(model, R.DataPlane{ST2}(model.exec.act.layout), ctl(), mkrun(model)))
    try_("Simulation{M,ST}(model, plane, ctl, run)", () -> Simulation{M,ST}(model, R.DataPlane{ST}(model.exec.act.layout), ctl(), mkrun(model)))
    try_("Simulation{M}(model, plane2, ctl, run)", () -> Simulation{M}(model, R.DataPlane{ST2}(model.exec.act.layout), ctl(), mkrun(model)))
    try_("Simulation(model, plane2, ctl, run)", () -> Simulation(model, R.DataPlane{ST2}(model.exec.act.layout), ctl(), mkrun(model)))
    try_("Simulation(model, ctl, run) [positional]", () -> Simulation(model, ctl(), mkrun(model)))
    try_("the positional again on a claimed model", () -> Simulation(model, ctl(), mkrun(model)))
end
try_("Published{ST}(nothing) store ST2 snapshot", () -> begin
    pub = R.Published{ST}(nothing)
    s2 = Simulation(model2); init!(s2, set(u = (u = 1.0,)))
    @atomic pub.latest = latest(s2)
end)
sim = Simulation(Model(chain(); Δt_frame = 1//1000))
println("isconcretetype(typeof(sim)) = ", isconcretetype(typeof(sim)),
        ", fieldtypes concrete: ", all(isconcretetype, fieldtypes(typeof(sim))))
println("DataPlane fields concrete: ", [(n, isconcretetype(t)) for (n, t) in zip(fieldnames(typeof(sim.data_plane)), fieldtypes(typeof(sim.data_plane))) if !isconcretetype(t)])

# --- Q3 ---
rt(f, types) = only(Base.return_types(f, types))
per_frame(sim) = begin
    adv(n) = (init!(sim, set(u = (u = 1.0,)); log_signals = false, log_status = false);
              allocated_bytes(step!, sim; frames = n))
    adv(1000)
    a = adv(1000); b = adv(2000)
    r = (b - a) / 1000
    stop!(sim); step!(sim)
    r
end
take_then_gather(h) = gather(h, latest(h))
println("bare sim: B/frame ", per_frame(sim))
h = attach!(sim, Pad("a"), Readout(y = get_output("p", :y)))
println("after attach: B/frame ", per_frame(sim), "  latest(sim) ", rt(latest, (typeof(sim),)))
take_then_gather(h); println("take_then_gather B ", allocated_bytes(take_then_gather, h), " rt ", rt(take_then_gather, (typeof(h),)))
h2 = attach!(sim, Pad("b"), Enumerated("u"))
println("second attach: B/frame ", per_frame(sim))
detach!(sim, h2 === nothing ? nothing : sim.data_plane.roster[end].dev)
println("after detach: B/frame ", per_frame(sim))
take_then_gather(h); println("take_then_gather B after detach ", allocated_bytes(take_then_gather, h))
# a second run with a device that waits and gathers
mutable struct Waiter <: AbstractDevice; n::Int; end
function loop(d::Waiter, handle)
    while running(handle)
        s = wait_next_snapshot(handle)
        s === nothing || (gather(handle, s); d.n += 1)
    end
end
w = Waiter(0)
hw = attach!(sim, w, Readout(y = get_output("p", :y)))
for k in 1:2
    init!(sim, set(u = (u = 1.0,)); log_signals = false, log_status = false)
    bytes = allocated_bytes(run!, sim; t_end = 0.5, pace = 1.0)
    println("paced run $k with waiter: bytes $(bytes), frames ", latest(sim).frame, ", waits ", w.n,
            ", B/frame ", round(bytes / max(latest(sim).frame, 1); digits = 1))
end
println("wait_next_snapshot rt ", rt(wait_next_snapshot, (typeof(hw),)))
println("_stop_hit rt ", rt(R._stop_hit, (typeof(sim), Vector{Bool})))
