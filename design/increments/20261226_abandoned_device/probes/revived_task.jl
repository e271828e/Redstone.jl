# An abandoned task whose blocking call returns during the next run: it loops on in
# that run, and its `shutdown!` closes the connection that run opened.
# julia --startup-file=no --project=test -t 4 <this file>
include(joinpath(@__DIR__, "..", "..", "..", "..", "test", "RedstoneTests.jl"))
const CT = Main.RedstoneTests
const C = CT.Redstone

# A cooperative loop, written as the guide teaches, whose one blocking call outlasts the timeout.
mutable struct Slow <: C.AbstractDevice
    gate::Channel{Nothing}
    conn::Int                      # the "socket": which run's init! opened it, 0 when closed
    inits::Int
    log::Vector{Any}
end
Slow() = Slow(Channel{Nothing}(1), 0, 0, Any[])
function C.init!(d::Slow)
    d.inits += 1
    d.conn = d.inits
    push!(d.log, (:init, d.conn))
end
function C.loop(d::Slow, h)
    mine = d.inits
    mine == 1 && take!(d.gate)     # run 1's body blocks past the timeout
    passes = 0
    while C.running(h)
        C.wait_next_snapshot(h)
        passes += 1
        C.stage!(h, "a" => 100.0 * mine)
        passes == 3 && mine == 1 && break
    end
    push!(d.log, (:loop_end, mine, passes))
end
function C.shutdown!(d::Slow)
    push!(d.log, (:shutdown_closes, d.conn))
    d.conn = 0
end

sim = CT.Simulation(CT.two_root_inputs(); Δt_frame = 1 // 10, join_timeout = 0.2)
dev = Slow()
C.attach!(sim, dev, CT.Enumerated("a"))
C.init!(sim, C.set(u = (a = 0.0, b = 0.0)))
C.run!(sim; t_end = 0.3, pace = 1)
println("run 1 over: ", C.lifecycle(sim), "  log = ", dev.log)
C.init!(sim, C.set(u = (a = 0.0, b = 0.0)))
Timer(_ -> put!(dev.gate, nothing), 0.3)
C.run!(sim; t_end = 1.5, pace = 1)
sleep(0.3)
println("run 2 over: ", C.termination(sim).source, "  conn = ", dev.conn)
foreach(e -> println("  ", e), dev.log)
