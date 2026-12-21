# hot_count.jl: a device that stages in a hot loop beside an unpaced run, and the
# drains its writer's frame tops tried, skipped (the word busy) and applied.
# `_drain!` is replaced in the probe's process by a copy that counts, before
# the door compiles the thunks. Run from a tree's root:
#   julia -t auto --project=test --startup-file=no ../probes/hot_count.jl <seconds>
include(joinpath(pwd(), "test", "repl.jl"))
const SECONDS = parse(Float64, get(ARGS, 1, "200"))
const COUNTS = zeros(Int, 3)          # tried, skipped, applied; the loop's task alone writes them
@eval Redstone function _drain!(table, writer::Writer, trc, writer_index::Int)
    cell = writer.cell
    Main.COUNTS[1] += 1
    old, taken = GC.@preserve cell unsafe_replace!(_cell_address(cell), CELL_PENDING, CELL_BUSY,
                                                   :acquire, :monotonic)
    taken || (old == CELL_BUSY && (Main.COUNTS[2] += 1); return false)
    Main.COUNTS[3] += 1
    batch = _held_batch(cell)
    _leave!(cell, CELL_EMPTY)
    _record_and_apply!(table, writer.addrs, batch, trc, writer_index)
    true
end
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)
sink_root() = Group((; sink = Sink()); input_wires = ("a" => "sink/a", "b" => "sink/b", "c" => "sink/c", "d" => "sink/d"))
sink_zero() = set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0))
# stages its four inputs at every pass, and with `reads` reads each back as a GUI would
mutable struct HotStager <: AbstractDevice
    reads::Bool
    @atomic stages::Int
end
function loop(dev::HotStager, handle)
    k = 0.0
    while running(handle)
        k += 1.0
        stage!(handle, "a" => k, "b" => k, "c" => SVector(k, k, k), "d" => k)
        if dev.reads
            for slot in 1:4
                pending(handle, slot)
            end
        end
        @atomic dev.stages += 1
    end
    nothing
end
for reads in (false, true)
    sim = Simulation(sink_root(); Δt_frame = 1//1000)
    dev = HotStager(reads, 0)
    attach!(sim, dev, Enumerated("a", "b", "c", "d"))
    init!(sim, sink_zero(); log_signals = false, log_status = false); run!(sim; t_end = 0.2)   # compile
    init!(sim, sink_zero(); log_signals = false, log_status = false)
    fill!(COUNTS, 0); @atomic dev.stages = 0
    g0 = Base.gc_num()
    wall = @elapsed run!(sim; t_end = SECONDS)
    gcs = Base.GC_Diff(Base.gc_num(), g0)
    frames = sim.run.frame
    # each frame tries the device's writer and the harness's
    tried, skipped, applied = COUNTS[1] - frames, COUNTS[2], COUNTS[3]
    println("threads=", Threads.nthreads(), " reads=", reads, " seconds=", SECONDS, " wall_s=", round(wall; digits = 2),
            " frames=", frames, " stages=", dev.stages, " device_drains_tried=", tried,
            " skipped=", skipped, " applied=", applied,
            " skipped_per_1e6_tries=", round(1e6 * skipped / tried; digits = 1),
            " gcs=", gcs.pause, " B_per_frame=", round(Int, gcs.allocd / frames))
end
