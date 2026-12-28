# H3 with the contact located as an event (ContinuousCallback on H3_guard, restart after it) against the plain kink.
include("survey.jl")
@printf "%-12s %-14s %-6s | no event: acc rej nf err_rng_step | event: acc rej nf err_rng_step events\n" "scenario" "method" "rtol"
for sc in ("H3_1e3", "H3_1e4", "H3_1e5"), m in METHODS, (r, a) in ((1e-3, 1e-6), (1e-6, 1e-9))
    m[1] in ("BS3", "DP5", "Rosenbrock23", "Rodas3", "Rodas3P", "ROS34PW2_J1", "Rodas4", "Rodas4P", "Rodas5P", "TRBDF2", "KenCarp3", "KenCarp4", "RadauIIA5", "FBDF") || continue
    ref = deserialize("refs/$sc.jls"); con = Dict(SCENARIOS)[sc]; rg = maximum(abs, reduce(hcat, ref.U), dims=2)[:]
    out = map((false, true)) do ev
        f!, x0, p, ts, _ = con(); c = CountF(f!, p, 0, 0); n = Ref(0)
        cb = ev ? ContinuousCallback((u, t, i) -> u[3], i -> (n[] += 1; SciMLBase.derivative_discontinuity!(i, true)); save_positions=(false, false)) : nothing
        s = solve(ODEProblem(ODEFunction{true,SciMLBase.FullSpecialize}(c), x0, ts, nothing), m[4]; reltol=r, abstol=a, internalnorm=maxn, callback=cb, verbose=NOVERB)
        e = maximum(maximum(abs.(u .- hermite(ref.dense, t)) ./ (a .+ r .* rg)) for (u, t) in zip(s.u[2:end], s.t[2:end]))
        (s.stats.naccept, s.stats.nreject, c.nr, e, n[])
    end
    @printf "%-12s %-14s %-6g | %5d %4d %6d %9.3g | %5d %4d %6d %9.3g %d\n" sc m[1] r out[1][1:4]... out[2]...
end
