# walk.jl <label>: µs a frame of n distinct cheap components and of the event models, and the first run
using Redstone
import Redstone: x_init, m_init, u_types, y_types, y_state, x_deriv, state_events, StateEvent, Group, AbstractComponent, Model, Simulation, init!, set, frame!, step!, run!, RK4, Heun
struct Th{K} <: AbstractComponent end
x_init(::Th{K}) where K = (; q = K * 0.001); u_types(::Th) = (; u = Float64); y_types(::Th) = (; q = Float64); y_state(::Th, (; x)) = (; q = x.q); x_deriv(::Th{K}, (; x, u)) where K = (; q = u.u - 0.1K * x.q)
big(n) = Group(NamedTuple{ntuple(i -> Symbol(:c, i), n)}(ntuple(i -> Th{i}(), n)); local_wires = Tuple(["c$i/q" => "c$(mod1(i + 1, n))/u" for i in 1:n]))
struct Saw <: AbstractComponent; rate::Float64; end
x_init(::Saw) = (q = 0.0,); y_types(::Saw) = (q = Float64,); y_state(::Saw, (; x)) = (q = x.q,); x_deriv(s::Saw, _) = (q = s.rate,)
saw_guard(::Saw, (; x)) = x.q - 1.0; saw_handler(::Saw, (; x)) = (x = (q = x.q - 1.0,),); state_events(::Saw) = (wrap = StateEvent(saw_guard, saw_handler),)
struct Watch <: AbstractComponent; level::Float64; end
x_init(::Watch) = nothing; m_init(::Watch) = (n = 0, t = 0.0); u_types(::Watch) = (sig = Float64,); y_types(::Watch) = (n = Int,); y_state(::Watch, (; m)) = (n = m.n,)
watch_guard(w::Watch, (; u)) = u.sig ≥ w.level; watch_handler(::Watch, (; m, t)) = (m = (n = m.n + 1, t = t),); state_events(::Watch) = (cross = StateEvent(watch_guard, watch_handler),)
ev(n) = Group(NamedTuple{ntuple(i -> Symbol(:u, i), n)}(ntuple(i -> Group((; saw = Saw(1.0 + i / 7), w = Watch(0.5)); local_wires = ("saw/q" => "w/sig",)), n)))
run(m, n) = for k in 1:n; frame!(m, k); end
function go(name, root)
    t = @elapsed begin m = Model(root; Δt_frame = 1//1000, chunk_size = parse(Int, get(ENV, "CS", "16"))); init!(m); run(m, 100) end
    reps = parse(Int, get(ENV, "REPS", "40"))
    init!(m); e = @elapsed run(m, 1000); n = clamp(round(Int, 1000 * 0.02 / e), 1000, 100000)
    b = minimum(1:reps) do _; init!(m); @elapsed run(m, n); end
    println("DATA ", ARGS[1], " ", name, " ", round(1e9b / n; digits = 1), " ", round(t; digits = 3))
end
ns = haskey(ENV, "NS") ? parse.(Int, split(ENV["NS"], ",")) : [1, 4, 16, 32, 64, 80, 128, 200, 300]
go("warmup", big(2))
for n in ns; go("d$n", big(n)); end
for n in (1, 8, 20, 40, 100); go("ev$n", ev(n)); end
