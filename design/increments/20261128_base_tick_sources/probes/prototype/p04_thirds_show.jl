# Part A: the Schedule's REPL form for three base ticks of 1//10.
using Redstone
import Redstone: AbstractComponent, Group, Relative, Deployment, build, s_init, y_types, y_state, s_update
struct Tick <: AbstractComponent end
s_init(::Tick) = (n = 0,)
y_types(::Tick) = (n = Int,)
y_state(::Tick, (; s)) = (n = s.n,)
s_update(::Tick, (; s)) = (n = s.n + 1,)
thirds = Deployment(build(Group((; a = Tick()); sample_times = (; a = Relative(3)))); Δt_frame = 1//10)
show(stdout, MIME("text/plain"), thirds.schedule); println()
