# step.jl <repeats>: the time of a warm step, the best of the repeats, and the bytes a step allocates.
using Redstone
include("models.jl")
include("aircraft.jl")
const repeats = parse(Int, ARGS[1])

bytes(advance!, n) = @allocated advance!(n)

# `prepare!()` puts the model at its start and `advance!(n)` runs `n` steps from there.
function report(row, prepare!, advance!)
    prepare!(); advance!(100)
    prepare!(); t = @elapsed advance!(1000)
    n = clamp(round(Int, 1000 * 0.02 / t), 1000, 100_000)      # about 20 ms
    best = minimum(1:repeats) do _
        prepare!(); GC.gc(false)
        @elapsed advance!(n)
    end
    # The difference of two lengths leaves out what a run costs once.
    prepare!(); bytes(advance!, 2000)
    prepare!(); short = bytes(advance!, 2000)
    prepare!(); long = bytes(advance!, 6000)
    println("DATA ", row, " ns ", round(1e9best / n; digits = 1))
    println("DATA ", row, " bytes ", round((long - short) / 4000; digits = 2))
end

# A whole run of a simulation, with its publications and its log.
for scenario in (:small, :aircraft, :repeated, :distinct)
    sim = Simulation(model(scenario); rates(scenario)...)
    condition, h = start(scenario), Float64(first(rates(scenario)))
    report(scenario, () -> init!(sim, condition), n -> run!(sim; t_end = n * h))
end

# The small model under the implicit method, whose steps `h_max` sets. The older trees have none.
if isdefined(Redstone, :Rodas5P)
    sim = Simulation(model(:small); rates(:small)..., algorithm = Redstone.Rodas5P())
    h = Float64(first(rates(:small)))
    report("small_Rodas5P", () -> init!(sim, start(:small)), n -> run!(sim; t_end = n * h))
end

# The step loop alone, over components of a nanosecond or two, where a dynamic call shows.
function report_model(row, root)
    m = Model(root; step_length(1 // 1000)...)
    report(row, () -> init!(m), n -> step_model!(m, n))
end
for n in (1, 16, 64, 300); report_model("types_$n", cheap(n)); end
for n in (1, 20, 100); report_model("events_$n", event_units(n)); end
