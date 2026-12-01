import Redstone: Simulation, trim!, set, at, combine, override, init!, run!, series, reads, get_output, get_output_face,
    Group, Relative, build, Deployment, logged
import RedstoneExamples: Longitudinal, level_flight, autopilot, cruise
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set()).solution
println("== no Δt_base")
try
    Simulation(autopilot(solution); Δt_frame = 1//400)
catch err
    showerror(stdout, err)
end
println()
println("== Simulation with")
s = Simulation(autopilot(solution); Δt_frame = 1//400, Δt_base = 1//200)
display(s); println()
println("== Deployment")
display(Deployment(build(autopilot(solution)); Δt_frame = 1//400, Δt_base = 1//200)); println()
println("== build")
display(build(autopilot(solution))); println()
