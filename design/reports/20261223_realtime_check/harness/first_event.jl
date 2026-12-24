# compile time spent inside each frame of a fresh run, after init!; an event first fires at t = 0.5, a staged write lands at frame 300
using Redstone
import Redstone: AbstractComponent, Group, Simulation, StateEvent, init!, step!, stage!, set, x_init, m_init, u_types, y_types, y_state, x_deriv, state_events, s_init, s_update, sample_times, y_feedthrough
struct Ramp <: AbstractComponent end
x_init(::Ramp) = (q = 0.0,); u_types(::Ramp) = (w = Float64,); y_types(::Ramp) = (q = Float64,)
y_state(::Ramp, (; x)) = (q = x.q,); x_deriv(::Ramp, (; u)) = (q = 1.0 + 0u.w,)
struct Hit <: AbstractComponent end
x_init(::Hit) = nothing; m_init(::Hit) = (n = 0,); u_types(::Hit) = (s = Float64,); y_types(::Hit) = (n = Int,)
y_state(::Hit, (; m)) = (n = m.n,); state_events(::Hit) = (cross = StateEvent((_, (; u)) -> u.s - 0.5, (_, (; m)) -> (m = (n = m.n + 1,),)),)
root = Group((ramp = Ramp(), hit = Hit()); local_wires = ("ramp/q" => "hit/s",), input_wires = ("w" => "ramp/w",))
sim = Simulation(root; Δt_frame = 1//1000)
init!(sim, set(u = (w = 0.0,)))
Base.cumulative_compile_timing(true); ct() = Base.cumulative_compile_time_ns()[1]
function probe(sim, n)
    c = zeros(n); e = zeros(n)
    for k in 1:n
        k == 300 && stage!(sim, "w" => 1.0)
        a = ct(); t = time_ns(); step!(sim); e[k] = (time_ns() - t) / 1e6; c[k] = (ct() - a) / 1e6
    end
    c, e
end
step!(sim); c, e = probe(sim, 700)
for k in findall(>(0.5), e); println(ARGS[1], ": frame ", k + 1, " took ", round(e[k]; digits = 2), " ms, compiling ", round(c[k]; digits = 2), " ms"); end
println(ARGS[1], ": done, median frame ", round(sort(e)[350] * 1e3; digits = 2), " µs, hits ", Redstone.modes(sim, "hit").n)
