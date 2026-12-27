# The clock's `last_position` against `BigInt`, over random deployments and origins: that no
# integer of a span it admits wraps, and how far it falls below the largest safe one. The
# largest takes the exact longest gap between due instants, where the code takes the least D₀.
# From the repo's root: SECONDS=60 SEED=7 julia --project=test <this file>
include(joinpath(pwd(), "test", "repl.jl"))
using Random
const Rs = Redstone
const LIM, TOP = big(typemax(Int128)), big(typemax(Int))
rng = Xoshiro(parse(Int, get(ENV, "SEED", "7")))
ri(b) = max(1, rand(rng, 1:(big(1) << rand(rng, 1:b))) % Int)
rr() = (n = ri(63); d = rand(rng, Bool) ? ri(63) : rand(rng, Bool) ? 1 : ri(20); rand(rng, 1:4) == 1 ? 1//d : n//d)
const FREE = build(feedback_model())
function pick()
    n = rand(rng, 0:4)
    n == 0 && return FREE
    scale = ri(rand(rng, (1, 20, 58)))
    periods = [scale * rand(rng, 1:12) for _ in 1:n]
    rates = [Relative(D, rand(rng, 0:D-1)) for D in periods]
    ticks = NamedTuple{ntuple(i -> Symbol(:a, i), n)}(ntuple(_ -> TickCounter(), n))
    build(Group((; c = Plant(), ticks...); input_wires = ("in" => "c/u",),
                sample_times = NamedTuple{keys(ticks)}(Tuple(rates))))
end
# The longest distance between two due instants, from the ticks of one hyperperiod.
function longest_gap(rows)
    H = lcm(big.(getfield.(rows, :D)))
    ticks = sort!(unique!(reduce(vcat, [collect(big(r.Φ):r.D:H-1) for r in rows])))
    maximum(diff([ticks; ticks[1] + H]))
end
count = Dict{Symbol,Int}(); bump(s, n = 1) = count[s] = get(count, s, 0) + n
faults = 0; fault(what, x...) = (global faults += 1; faults < 20 && println(what, " ", x))
ratios, bindings = Float64[], Dict{Symbol,Vector{Float64}}()
stop_at = time() + parse(Float64, get(ENV, "SECONDS", "45"))
while time() < stop_at
    bld, adaptive = pick(), rand(rng, 1:4) == 1
    h_max, Δt = rr(), rr()
    adaptive && h_max.den > typemax(Int) ÷ 2 && continue          # its half leaves `Int`
    grid = bld === FREE ? (;) : (; Δt_base = Δt)
    method = adaptive ? (; h_min = h_max.num // 2h_max.den, algorithm = Redstone.BS3()) : (;)
    dep = try
        Deployment(bld; h_max, grid..., method...)
    catch err
        err isa Rs.DiagnosticError || fault("DEPLOY", typeof(err), h_max, Δt)
        bump(:refused); continue
    end
    bump(:deployed)
    rows, (; unit, bound, steps, period) = dep.schedule.rows, Rs._grid(dep)
    ticked = !isempty(rows)
    # an adaptive method with nothing discrete counts nothing
    adaptive && !ticked && (iszero(unit) || fault("UNIT", h_max); bump(:counts_nothing); continue)
    gap = ticked ? longest_gap(rows) : big(1)
    exact_steps(units) = adaptive ? big(1) : cld(big(units) * denominator(bound), numerator(bound))
    # the bound as declared, not as clamped
    adaptive || exact_steps(gap) == cld(gap * big(unit), big(h_max)) || fault("BOUND", h_max, Δt)
    for _ in 1:6
        t₀ = rand(rng, Bool) ? rr() : -rr()
        rand(rng, 1:10) == 1 && (t₀ = rand(rng, (typemin(Int)//1, typemin(Int)//typemax(Int), typemax(Int)//1,
                                                 1//typemax(Int), typemax(Int)//(typemax(Int)-1))))
        clock = Rs._clock_at(t₀, dep)
        P, O, U, S = big(clock.last_position), big(clock.origin), big(clock.unit), big(clock.scale)
        O // S == big(t₀) && U // S == big(unit) || fault("GRID", t₀)
        # the largest safe position: by `Int128` at the exact gap, and by each row's last tick
        by_products = fld(div(LIM, exact_steps(gap)) - max(O, 0), U)
        by_ticks = ticked ? minimum(r -> TOP - mod(TOP - r.Φ, r.D), rows) - 1 : TOP - 1
        largest = clamp(min(by_products, by_ticks), 0, TOP)
        P ≤ largest || fault("UNSAFE", h_max, Δt, t₀, P, largest)
        first_due = ticked ? big(Rs._next_due(rows, 0)) : big(1)
        admitted = try Rs._origin(:init!, t₀, dep); true catch err
            err isa Rs.DiagnosticError || fault("ORIGIN", typeof(err), t₀); false end
        admitted == (first_due ≤ P) || fault("DOOR", t₀, P)
        if !admitted
            bump(first_due ≤ largest ? :refused_with_room : :refused_origins); continue
        end
        bump(:admitted)
        push!(ratios, Float64(P / largest))
        push!(get!(bindings, by_products < by_ticks ? :products : :ticks, Float64[]), Float64(P / largest))
        prev(tick) = ticked ? big(Rs._last_due(rows, Int(tick))) : max(big(tick), 0)
        last_due = prev(P)
        for due in unique((first_due, last_due, prev(rand(rng, first_due:P))))
            due < 1 && continue
            start = prev(due - 1)
            # the next due instant from `start`, and the one past the last, which is only compared
            for tick in (start, due)
                next = ticked ? minimum(r -> tick + 1 + mod(r.Φ - tick - 1, big(r.D)), rows) : tick + 1
                all(r -> tick + 1 + mod(r.Φ - tick - 1, big(r.D)) ≤ TOP, rows) || fault("TICK WRAPS", h_max, Δt, t₀, tick)
                got = ticked ? Rs._next_due(rows, Int(tick)) : Int(tick) + 1
                got == next || fault("DUE", h_max, Δt, t₀, tick)
            end
            units, n = due - start, exact_steps(due - start)
            n ≤ steps || fault("STEPS", n, steps)
            adaptive || units * denominator(bound) ≤ TOP || fault("COUNT WRAPS", h_max, Δt)
            for i in unique((big(0), big(1), n, rand(rng, 1:n)))
                places = start * n + i * units
                all(v -> abs(v) ≤ LIM, (O * n, U * places, O * n + U * places, S * n, U * units)) ||
                    fault("WRAPS", h_max, Δt, t₀, due, i)
                exact = big(t₀) + (start + i * units // n) * big(unit)
                Rs._instant(clock, Int(start), Int(i), Int(units), Int(n)) === Float64(exact) || fault("FLOAT", h_max, Δt, t₀, due, i)
                Rs._exact_instant(clock, Int(start), Int(i), Int(units), Int(n)) == exact || fault("EXACT", t₀)
                bump(:instants)
            end
        end
    end
end
println(count, "\nfaults ", faults)
println("last position over the largest safe one: least ", minimum(ratios), ", equal to 1e-15 in ",
        Base.count(>(1 - 1e-15), ratios), " of ", length(ratios))
for (what, r) in bindings
    println("  where the ", what, " bind the largest: ", length(r), " cases, least ", minimum(r),
            ", below 0.999 in ", Base.count(<(0.999), r), ", below 0.5 in ", Base.count(<(0.5), r))
end
