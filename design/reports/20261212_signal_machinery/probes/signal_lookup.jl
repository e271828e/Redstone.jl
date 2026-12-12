# What a `signal` read by path costs on a wide table: `signal_addr` lists and
# sorts the names at the path before it looks the name up. Baseline tree.
using Redstone
const R = Redstone
import Redstone: Simulation, init!, step!, signal, latest, Group, gather, get_output

wide(n) = Group(NamedTuple{ntuple(i -> Symbol(:s, i), n)}(
    ntuple(i -> R.Library.Step(t_step = 0.5, after = Float64(i)), n)))
for n in (100, 1000)
    sim = Simulation(wide(n); Δt_frame = 1//100)
    init!(sim); step!(sim)
    snapshot = latest(sim)
    layout = sim.model.exec.act.layout
    path = "s$(n ÷ 2)"
    signal(snapshot, path); gather(snapshot, get_output(path))
    key = (path, :y)
    direct(layout, store, key) = R.gather_cell(store, layout.addr[key])
    direct(layout, snapshot.store, key)
    reps = 200
    t_signal = minimum(@elapsed(signal(snapshot, path)) for _ in 1:reps)
    t_gather = minimum(@elapsed(gather(snapshot, get_output(path))) for _ in 1:reps)
    t_direct = minimum(@elapsed(direct(layout, snapshot.store, key)) for _ in 1:reps)
    b_signal = @allocated signal(snapshot, path)
    println(n, " cells: signal ", round(t_signal * 1e6, digits = 2), " µs, ", b_signal, " B;  gather(selector) ",
            round(t_gather * 1e6, digits = 2), " µs;  dict lookup + gather_cell ",
            round(t_direct * 1e6, digits = 2), " µs")
end
