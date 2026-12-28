# D-579 with ticks, localized events in the first step, `h_max_start`, a list in `land_at`, and origins far from 0.
include("head.jl")
rng = Xoshiro(parse(Int, get(ENV, "SEED", "1")))
rows(sim) = (l = series(sim, reads(c = get_output("c"))); collect(zip(l.t, l.c)))
flows = ((t0 -> ((t, x) -> SVector(sin(3(t - t0)) - x[1]))), (t0 -> ((t, x) -> -50 .* x .* x)), (t0 -> ((t, x) -> SVector(0.2 - sqrt(abs(x[1]))))),
         (t0 -> ((t, x) -> SVector(1e4 * (t - t0)))))
runs = parted = 0; inside = 0; deadline = time() + 70
while time() < deadline
    t0 = rand(rng, (0, 1//3, 5, 1798000000)); f = Vec(rand(rng, flows)(t0), SVector(rand(rng, (0.0, 1.0))))
    period = rand(rng, (nothing, 1//10, 1//400, 1//7)); event = rand(rng, (0, 1, 1)); 
    comps = (; c = f); event == 1 && (comps = merge(comps, (; b = Bouncer(1.0, rand(rng, (1e-7, 1e-4, 3e-3, 0.1))))))
    period === nothing || (comps = merge(comps, (; a = TickCounter())))
    rig = period === nothing ? Group(comps) : Group(comps; sample_times = (; a = Absolute(period)))
    h_max = rand(rng, (1//100, 1, 100)); h_max_start = rand(rng, (h_max, h_max // 1000))
    alg = rand(rng, (BS3(), DP5(), BS3(reltol = 1e-6, abstol = 1e-9)))
    make() = Simulation(rig; h_max, h_max_start, algorithm = alg)
    lands = rand(rng, ((), (t0 + 1//2^30,), (t0 + 1//1000, t0 + 1//10)))
    whole = make(); init!(whole; t0, land_at = lands); step!(whole; steps = 12); all_rows = rows(whole)
    ts = first.(all_rows)
    first_end = ts[2]
    cuts = Float64[t0 + (first_end - t0) * rand(rng); collect(t0 .+ (1e-13, 1e-9, 1e-7, 1e-6, 1e-4)); [nudge(t, k) for t in ts[2:4] for nudge in (nextfloat, prevfloat) for k in (1, 4, 5)]; nextfloat(Float64(t0), 5)]
    for t_end in cuts
        t0 < t_end < ts[end] || continue
        s = make(); init!(s; t0, land_at = lands); run!(s; t_end)
        part = rows(s); n = length(part) - 1
        global runs += 1; global inside += t_end < first_end
        # the last step may hold `t*` boundaries of its own
        k = something(findfirst(i -> i > length(all_rows) || part[i] != all_rows[i], 1:n), n + 1) - 1
        closed = s.model.steps - 1
        w = make(); init!(w; t0, land_at = lands); closed > 0 && step!(w; steps = closed)
        k ≥ length(rows(w)) - 0 || k == n || (global parted += 1; println("PARTED ", (; t0, period, event, h_max, h_max_start, alg, lands, t_end, k, n)))
    end
end
println("runs $runs (inside the first step $inside), parted $parted")
