# What recovering a fixed-step run's position from its clock costs, beside today's lookup of the
# next due instant. From the repo's root: julia --project=test <this file>
using Redstone
import Redstone: _instant, _next_due, _clock_integers, Model, Deployment, Absolute, AbstractComponent, Group, frame!, init!
import Redstone: s_init, y_types, y_state, s_update, x_init, x_deriv
struct Count <: AbstractComponent end
s_init(::Count) = 0; y_types(::Count) = (n = Int,); y_state(::Count, (; s)) = (n = s,); s_update(::Count, (; s)) = s + 1
struct Osc <: AbstractComponent end
x_init(::Osc) = (p = 1.0, v = 0.0); y_types(::Osc) = (p = Float64,); y_state(::Osc, (; x)) = (p = x.p,); x_deriv(::Osc, (; x)) = (p = x.v, v = -x.p)
# O(1) recovery: guess from floats, correct by comparing clocks, walk rows for the previous due tick
@inline prev_due(rows, tick) = (b = typemin(Int); for r in rows; b = max(b, tick - mod(tick - r.Φ, r.D)); end; max(b, 0))
function recover(rows, lattice, ints, t, unit)
    tick = floor(Int, (t - _instant(ints..., 0)) / (unit * lattice.base))
    _instant(ints..., (tick + 1) * lattice.base) ≤ t && (tick += 1)
    tick > 0 && _instant(ints..., tick * lattice.base) > t && (tick -= 1)
    from = prev_due(rows, tick) * lattice.base
    (due, due_at) = _next_due(rows, lattice.base, from)
    units = due_at - from
    n = cld(units * denominator(lattice.bound), numerator(lattice.bound))
    start = _instant(ints..., from)
    i = clamp(floor(Int, (t - start) / (unit * units) * n) + 1, 1, n)
    while i > 1 && _instant(ints..., from, i - 1, units, n) > t; i -= 1; end
    while i < n && _instant(ints..., from, i, units, n) ≤ t; i += 1; end
    (due, i)
end
function run(rows, lattice, ints, unit, ts); s = 0; for t in ts; (a, b) = recover(rows, lattice, ints, t, unit); s += a + b; end; s; end

due(rows, base, ps) = (s = 0; for p in ps; (a, b) = _next_due(rows, base, p); s += a + b; end; s)
back(rows, ps) = (s = 0; for p in ps; s += prev_due(rows, p); end; s)
clk(ints, ps) = (s = 0.0; for p in ps; s += _instant(ints..., p); end; s)
clki(ints, ps, n) = (s = 0.0; for p in ps; s += _instant(ints..., p, 3, 10, n); end; s)
best(f, n) = (f(); minimum(@elapsed(f()) for _ in 1:15) / n * 1e9)
for m in (1, 4, 16)
    kids = NamedTuple{Tuple(Symbol(:c, i) for i in 1:m)}(Tuple(Count() for _ in 1:m))
    world = Group(merge(kids, (; o = Osc())); sample_times = NamedTuple{keys(kids)}(Tuple(Absolute(i // 100) for i in 1:m)))
    d = Deployment(world; Δt_frame = 1//100)
    ints = _clock_integers(0//1, d); rows, lat = d.schedule.rows, d.lattice
    N = 100_000; ts = [0.0025k for k in 1:N]; ps = collect(1:N); unit = Float64(lat.unit)
    println(m, " components:  next due ", round(best(() -> due(rows, lat.base, ps), N); digits = 1),
            "  previous due ", round(best(() -> back(rows, ps), N); digits = 1),
            "  one clock ", round(best(() -> clk(ints, ps), N); digits = 1),
            "  one clock in a span ", round(best(() -> clki(ints, ps, 4), N); digits = 1),
            "  whole recovery ", round(best(() -> run(rows, lat, ints, unit, ts), N); digits = 1), " ns")
end
