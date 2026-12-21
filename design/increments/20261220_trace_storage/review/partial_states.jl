# What trace(sim) decodes at each instant inside one `_record!` call: the
# record's stores replayed by hand, in the write's own order, past the cursor.
include(joinpath(@__DIR__, "prelude.jl"))
four() = Group((; s = Sum(sa = 1.0, sb = 1.0), t = Sum(sa = 1.0, sb = 1.0));
               input_wires = ("a" => "s/a", "b" => "s/b", "c" => "t/a", "d" => "t/b"))
sim = Simulation(four(); Δt_frame = 1//10)
init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0)))
stage!(sim, "a" => 1.5, "b" => 2.5, "c" => 3.5, "d" => 4.5); step!(sim)
trc = sim.run.trace
page = trc.pages[end]
show_state(label) = try
    println(label, ": ", trace(sim).batches)
catch err
    println(label, ": threw ", sprint(showerror, err))
end
show_state("complete")
GC.@preserve page begin
    base = pointer(page) + trc.used
    unsafe_store!(Ptr{Int64}(base), 2)
    show_state("frame stored")
    unsafe_store!(Ptr{Int32}(base + 8), Int32(1))
    show_state("writer stored, n not yet")
    unsafe_store!(Ptr{Int32}(base + 12), Int32(4))
    show_state("n stored, first position not yet")
    for i in 1:4
        unsafe_store!(Ptr{Int32}(base + 16 + 12 * (i - 1)), Int32(i))
    end
    show_state("positions stored, values not yet (or not yet visible)")
end
