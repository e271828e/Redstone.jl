# A digest of every logged value of runs without devices, unpaced and paced. Two trees agree to the bit where they
# print the same. From the repo's root, once a tree:
#     julia --project=<tree>/test <this file>
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, series, reads, get_output, state, RK4, Heun
const takes_lead = :lead in Base.kwarg_decl(only(methods(run!, (Simulation,))))

# The final state stands for the states the log does not hold.
digest(read, final) = string(foldl((h, column) -> foldl((h, v) -> hash(reinterpret(UInt64, Float64(v)), h), column; init = h),
                                   (read.t, read.boundary, read.columns.y, final); init = UInt(0)); base = 16)
rows = (("oscillator, RK4", osc, "c", :p, (; Δt_frame = 1 // 1000)),
        ("oscillator, Heun", osc, "c", :p, (; Δt_frame = 1 // 300, algorithm = Heun())),
        ("oscillator, BS3", osc, "c", :p, (; Δt_frame = 1 // 50, algorithm = BS3(), h_min = 1 // 10^6)),
        ("sampled loop", loop(1 // 100), "c", :p, (; Δt_frame = 1 // 200)),
        ("relay", () -> Group((; r = Relay(0.0123))), "r", :q, (; Δt_frame = 1 // 500)))
for (name, make, path, port, rates) in rows, pacing in ((;), (pace = 10,), (pace = 10, margin = 0), (pace = 10, lead = 0))
    haskey(pacing, :lead) && !takes_lead && continue
    sim = Simulation(make(); rates...)
    init!(sim; log_max = Inf)
    run!(sim; t_end = 5.0, pacing...)
    read = series(sim, reads(y = get_output(path, port)))
    println(rpad(name, 18), rpad(isempty(pacing) ? "unpaced" : string(pacing), 28), length(read.t), " boundaries  ", digest(read, values(state(sim, path))))
end
