# Whether a clock alone gives back a fixed-step run's position: the next due tick and the
# step's index in its span. It walks a schedule forward on integers, then recovers both at
# every step's end, and at a point inside every step, from the clock.
# From the repo's root: julia --project=test <this file>
import Redstone: _instant, _next_due, _clock_integers, Model, Deployment, Absolute, AbstractComponent, Group
import Redstone: s_init, y_types, y_state, s_update

struct Count <: AbstractComponent end
s_init(::Count) = 0
y_types(::Count) = (n = Int,)
y_state(::Count, (; s)) = (n = s,)
s_update(::Count, (; s)) = s + 1

"The step ends of a span: its due ticks and its count of equal steps."
steps_in(units, bound) = cld(units * denominator(bound), numerator(bound))

"The last base tick at or before `t` that is due, 0 for the origin, by comparing clocks."
function last_due(rows, base, integers, t, unit)
    guess = max(floor(Int, (t - _instant(integers..., 0)) / (unit * base)) + 2, 0)
    for tick in guess:-1:1
        any(row -> mod(tick - row.Φ, row.D) == 0, rows) || continue
        _instant(integers..., tick * base) ≤ t && return tick
    end
    0
end

"The next due tick and the first step's end past `t`, as its index in the span."
function recover(rows, lattice, integers, t)
    from = last_due(rows, lattice.base, integers, t, Float64(lattice.unit)) * lattice.base
    (due, due_at) = _next_due(rows, lattice.base, from)
    n = steps_in(due_at - from, lattice.bound)
    i = findfirst(i -> _instant(integers..., from, i, due_at - from, n) > t, 1:n)
    (due, i)
end

function check(periods, h_max, t₀; ticks = 20_000)
    children = NamedTuple{Tuple(Symbol(:c, i) for i in eachindex(periods))}(Tuple(Count() for _ in periods))
    times = NamedTuple{keys(children)}(Tuple(Absolute(p) for p in periods))
    deployment = Deployment(Group(children; sample_times = times); Δt_frame = 1000, h_max)
    rows, lattice = deployment.schedule.rows, deployment.lattice
    integers = _clock_integers(t₀, deployment)
    from, checked, wrong = 0, 0, 0
    for _ in 1:ticks
        (due, due_at) = _next_due(rows, lattice.base, from)
        n = steps_in(due_at - from, lattice.bound)
        for i in 1:n
            t = _instant(integers..., from, i - 1, due_at - from, n)          # the end before step `i`
            inside = (t + _instant(integers..., from, i, due_at - from, n)) / 2   # a stop or a `t*`
            checked += 2
            wrong += (recover(rows, lattice, integers, t) != (due, i)) +
                     (recover(rows, lattice, integers, inside) != (due, i))
        end
        from = due_at
    end
    println(rpad("periods $(join(periods, ", ")), h_max $h_max, t₀ $(Float64(t₀))", 74), checked, " positions, ", wrong, " wrong")
end
for t₀ in (0//1, -3//10, rationalize(Int, 1.766e9))
    check((1//10,), 1//40, t₀)
    check((7//100, 13//100), 1//30, t₀)
    check((1//10, 1001//10000), 1//200, t₀)
end
