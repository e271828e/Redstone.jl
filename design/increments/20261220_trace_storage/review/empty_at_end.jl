# A hand-built record with no entries that ends a page exactly, replayed with
# the trace on: 16 382 records of 64 B, four of 28 B, then the empty one of 16 B.
include(joinpath(@__DIR__, "prelude.jl"))
four() = Group((; s = Sum(sa = 1.0, sb = 1.0), t = Sum(sa = 1.0, sb = 1.0));
               input_wires = ("a" => "s/a", "b" => "s/b", "c" => "t/a", "d" => "t/b"))
zero4() = set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0))
src = Simulation(four(); Δt_frame = 1//10)
init!(src, zero4())
for k in 1:16_389
    k ≤ 16_382 ? stage!(src, "a" => k + 0.5, "b" => -k, "c" => k / 3, "d" => 2.0^-k) :
                 stage!(src, "b" => Float64(k))
    step!(src)
end
rec = trace(src)
edited = copy(rec.batches)
edited[16_387] = TraceBatch(16_387, 1, Pair{Int,Any}[])
hand = Trace(rec.header, rec.schemas, edited, rec.frames)
tgt = Simulation(four(); Δt_frame = 1//10)
init!(tgt, zero4())
replay!(tgt, hand)
out = trace(tgt)
println("pages ", length(tgt.run.trace.pages), " used ", tgt.run.trace.used)
println("replayed trace equals the hand-built one: ", same_batches(out.batches, edited),
        " (", length(out.batches), " of ", length(edited), ")")
