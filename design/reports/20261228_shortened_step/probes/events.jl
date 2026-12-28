include("common.jl")
# the peer's event model rebuilt: a state relaxing to 1, reset to 0 by a localized event, beside an oscillator
struct Relax <: AbstractComponent; level::Float64; end
x_init(::Relax) = (q = 0.0,); m_init(::Relax) = (n = 0,); y_types(::Relax) = (q = Float64,)
y_state(::Relax, (; x)) = (q = x.q,); x_deriv(::Relax, (; x)) = (q = 1 - x.q,)
rg(c::Relax, (; x)) = x.q - c.level
rh(::Relax, (; m)) = (x = (q = 0.0,), m = (n = m.n + 1,))
state_events(::Relax) = (r = StateEvent(rg, rh; localized = true),)
summed(d, stop) = (v = Float64[]; t = 0.0; while t < stop - d / 2; t += d; push!(v, t); end; v)
show_row(name, alg, mk; kw...) = println(rpad(name, 34), rpad(alg isa BS3 ? "BS3" : "DP5", 4), rpad(alg.reltol, 8),
    join(("$r $(f.acc + f.rej)/$(f.rej)" for (r, f) in ((r, fly(r, mk(), alg; kw...)) for r in (:now, :sliver))), "   "))
algs = (BS3(), BS3(reltol = 1e-5, abstol = 1e-8), DP5(reltol = 1e-5, abstol = 1e-8))
for alg in algs
    for per in (0.22, 0.92)
        show_row("event every $per s", alg, () -> Group((; p = Osc(1.0), b = Relax(1 - exp(-per)))); h_max = 1, t_end = 100.0)
    end
    show_row("event 0.22 s, tick 0.1 s", alg, () -> Group((; p = Osc(1.0), b = Relax(1 - exp(-0.22)), a = Tick()); sample_times = (; a = Absolute(1//10))); h_max = 1, t_end = 100.0)
    for (n, at) in (("vdp tick 0.1, no land_at", ()), ("vdp tick 0.1, 0:0.1:60", 0:0.1:60), ("vdp tick 0.1, t += 0.1", summed(0.1, 60.0)))
        show_row(n, alg, () -> rig(VdP(1.0); tick = 1//10); h_max = 1, t_end = 60.0, land_at = at)
    end
end
