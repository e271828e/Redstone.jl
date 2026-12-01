# Does step!(; t_end) close the run, and does `==` compare two equal Series?
import Redstone: Simulation, Group, init!, step!, run!, series, reads, get_output, lifecycle, termination, set
import Redstone.Library: Integrator
model = Integrator(x0 = 0.0)
sim = Simulation(model; Δt_frame = 1//10)
init!(sim, set(u = 1.0))
step!(sim; t_end = 1)
@show lifecycle(sim) termination(sim)
try
    step!(sim; t_plus = 1)
catch err
    println(sprint(showerror, err))
end
a = Simulation(model; Δt_frame = 1//10); init!(a, set(u = 1.0)); run!(a; t_end = 1)
b = Simulation(model; Δt_frame = 1//10); init!(b, set(u = 1.0)); run!(b; t_end = 1)
sa, sb = series(a, reads(y = get_output(""))), series(b, reads(y = get_output("")))
@show sa == sb sa.t == sb.t sa.columns == sb.columns isequal(sa, sb)
