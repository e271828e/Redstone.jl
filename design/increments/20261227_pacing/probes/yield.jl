# What the yields cost an unpaced run of a small model, and when a device on the loop's own thread gets its turns.
# It runs on the trees before this increment too, whose loop yields at every frame. From the repo's root:
#     julia -t 1 --project=<tree>/test <this file> [frames, 200000]
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, set, attach!, AbstractDevice, AbstractBinding, is_input, claims, running,
    wait_next_snapshot, stage!, series, reads, get_input
const frames = parse(Int, get(ARGS, 1, "200000"))

# Stamps the loop's first and last derivative evaluation, since a run's time holds up to 10 ms of joining the device.
# The stamps cost every row the same, a clock read or a few a frame.
struct Watch <: AbstractComponent end
const FIRST, LAST = Ref(UInt64(0)), Ref(UInt64(0))
x_init(::Watch) = (q = 0.0,)
y_types(::Watch) = (q = Float64,)
y_state(::Watch, (; x)) = (q = x.q,)
x_deriv(::Watch, _) = (LAST[] = time_ns(); FIRST[] == 0 && (FIRST[] = LAST[]); (q = 0.0,))

struct Claim{F} <: AbstractBinding; faces::F; end
is_input(::Claim) = true
claims(binding::Claim) = binding.faces

# Waits for every snapshot. It stages one batch, as its body starts or at its first snapshot, or none.
mutable struct Waiter <: AbstractDevice; const stages::Symbol; turns::Int; thread::Int; end
Waiter(stages) = Waiter(stages, 0, 0)
function Redstone.loop(dev::Waiter, handle)
    dev.thread = Threads.threadid()
    dev.stages === :at_start && stage!(handle, "f" => 0.5)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) && snapshot !== nothing || continue
        dev.stages === :at_snapshot && dev.turns == 0 && stage!(handle, "f" => 0.5)
        dev.turns += 1
    end
end

function simulation(devices...)
    sim = Simulation(Group((; c = VdP(), w = Watch()); input_wires = ("f" => "c/f",)); Δt_frame = 1 // 1000)
    foreach(dev -> attach!(sim, dev, Claim(dev.stages === :never ? () : ("f",))), devices)
    sim
end
open!(sim) = init!(sim, set(u = (f = 0.0,)))

for devices in ((), (Waiter(:never),))
    sim = simulation(devices...)
    open!(sim); run!(sim; t_end = 1.0)
    times = map(1:5) do _
        open!(sim); GC.gc(); foreach(dev -> dev.turns = 0, devices); FIRST[] = 0
        run!(sim; t_end = frames / 1000)
        LAST[] - FIRST[]
    end
    println(isempty(devices) ? "no device:       " : "a waiting device:", " ", round(minimum(times) / frames; digits = 1),
            " ns a frame, the best of 5", isempty(devices) ? "" :
            ", and a turn every $(round(last(times) / 1e6 / only(devices).turns; digits = 3)) ms on thread $(only(devices).thread)")
end

# The loop runs on this script's thread.
for stages in (:at_start, :at_snapshot), count in (10, 100, frames)
    dev = Waiter(stages)
    sim = simulation(dev)
    open!(sim)
    run!(sim; t_end = count / 1000)
    read = series(sim, reads(f = get_input("", :f)))
    landed = findfirst(==(0.5), read.columns.f)
    println("a batch staged $stages, over $count frames, the device on thread $(dev.thread) and the loop on ",
            Threads.threadid(), ": ", landed === nothing ? "in no frame" : "in frame $(read.frame[landed])")
end
