# Probe 4b: how soon a real Redstone frame (the harness's 10240-cell model, no burn) reaches a
# safepoint. Thread 2 steps frames for 40 ms; the main thread asks for a young collection 5 ms
# in and reads the collector's time-to-safepoint.  julia -t auto --project=<tree>/test p4b... <tree>
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
model(cells) = Group(NamedTuple{ntuple(i -> Symbol(:w, i), cells ÷ 64)}(ntuple(_ -> Wide{64}(), cells ÷ 64)))
sim = Simulation(model(10240); Δt_frame = 1 // 1000); init!(sim; log = false); step!(sim; frames = 100)
t = @elapsed step!(sim; frames = 1000); println("frame: ", round(t, digits = 3), " ms per frame (step!, 1000 frames)")
for trial in 1:5
    started = Threads.Atomic{Bool}(false)
    task = Task(() -> (started[] = true; t0 = time_ns(); while time_ns() - t0 < 40_000_000; step!(sim); end))
    task.sticky = true; ccall(:jl_set_task_tid, Cint, (Any, Cint), task, 2); schedule(task)
    while !started[]; end
    t0 = time_ns(); while time_ns() - t0 < 5_000_000; end
    GC.gc(false); wait(task)
    println("trial $trial: time_to_safepoint ", round(Base.gc_num().time_to_safepoint / 1e3, digits = 1), " µs")
end
