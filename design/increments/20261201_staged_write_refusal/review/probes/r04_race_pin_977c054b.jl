# Cold review probe r04, adapted to 977c054b's `layout` keyword: a deterministic pin of `_normalize`'s race arm, the state a
# roster change racing a `stage!` leaves: the call read the harness writer compiled
# before a `detach!`, and the claim index after it. Written as the test it proposes.
using Test
include(joinpath(pwd(), "test", "utils.jl"))
module R04b
using Redstone, Test
import Redstone: Simulation, init!, set, attach!, detach!, DiagnosticError, OutOfClaimEntry
using Main: Group, Sum, Pad, Enumerated
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0)); input_wires = ("a" => "s/a", "b" => "s/b"))
@testset "a face a racing roster change released is recorded, never refused (§11.4, D-492)" begin
    sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
    dev = Pad("d")
    attach!(sim, dev, Enumerated("a"))
    init!(sim, set(u = (a = 0.0, b = 0.0)))
    stale = sim.plane.harness                 # the surface a racing call read: `b`
    detach!(sim, dev)                         # `a` released, off the index too
    batch = Redstone._normalize(stale, ("a" => 1.0, "b" => 2.0), sim.plane.claimedby,
                                sim.plane.harness_diag;
                                layout = sim.model.exec.act.layout)
    @test batch !== nothing && batch.mask == (true,)
    entry = only((@atomic sim.plane.harness_diag.batch).ring)
    @test entry isa OutOfClaimEntry && entry.face === :a && entry.incumbent === nothing &&
          entry.surface == [:b]
end
end
