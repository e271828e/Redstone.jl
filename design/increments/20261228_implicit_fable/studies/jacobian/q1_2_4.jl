include("models.jl"); include("jac.jl")
using BenchmarkTools, Printf
BenchmarkTools.DEFAULT_PARAMETERS.seconds = 1.0
only_names = isempty(ARGS) ? nothing : ARGS
ns(b) = minimum(b).time
println("versions julia $(VERSION), threads $(Threads.nthreads()), blas $(BLAS.get_num_threads())")
@printf("%-13s %4s %5s | %8s %8s %6s | %7s %7s %7s | %9s %9s %9s | allocs A B refresh\n", "model", "n", "comps", "f64 ns", "dual ns", "ratio",
        "held ns", "state", "all", "A ns", "Bfwd ns", "Bctr ns")
rows = Any[]
for (name, make) in probe_models()
    only_names === nothing || name in only_names || continue
    sim = make(); model = sim.model; ex = model.executor
    n = length(ex.xbuf)
    p = LiftPlan(model)
    J, Jf, Jc, x₀, f₀ = zeros(n, n), zeros(n, n), zeros(n, n), zeros(n), zeros(n)
    R = reference_A(model)
    # poison the scratch, so a missed copy shows
    fill!(p.dual.xbuf, D8(NaN)); p.dual.clock.t = D8(NaN)
    fill!(p.d_dst, D8(NaN)); fill!(p.f_dst, NaN)
    for (a, _) in p.blocks; a .= rand(eltype(a), length(a)); end
    jacobian_a!(J, p)
    jacobian_fwd!(Jf, model, x₀, f₀); jacobian_ctr!(Jc, model, x₀, f₀)
    t64 = ns(@benchmark evaluate!($ex)); td = ns(@benchmark evaluate!($(p.dual)))
    th = ns(@benchmark refresh_held!($p)); ts = ns(@benchmark refresh_state!($p)); tall = ns(@benchmark refresh!($p))
    tA = ns(@benchmark jacobian_a!($J, $p)); tB = ns(@benchmark jacobian_fwd!($Jf, $model, $x₀, $f₀)); tC = ns(@benchmark jacobian_ctr!($Jc, $model, $x₀, $f₀))
    al = (allocated_bytes(jacobian_a!, J, p), allocated_bytes(jacobian_fwd!, Jf, model, x₀, f₀), allocated_bytes(refresh!, p))
    @printf("%-13s %4d %5d | %8.1f %8.1f %6.2f | %7.1f %7.1f %7.1f | %9.1f %9.1f %9.1f | %s\n", name, n,
            length(model.deployment.build.structure.components), t64, td, td / t64, th, ts, tall, tA, tB, tC, al)
    @printf("    units of f64:  A %.1f  Bfwd %.1f  Bctr %.1f | held copy / dual eval %.3f | plan: plain %d lifted %d blocks %d mode groups %d (stores %d)\n",
            tA / t64, tB / t64, tC / t64, th / td, length(p.plain), length(p.lifted), length(p.blocks), length(p.modes), sum(g -> length(g.dst), p.modes; init = 0))
    i = argmax(abs.(Jf .- R))
    @printf("    |A-ref| abs %.2e rel %.2e bitwise %s | Bfwd abs %.2e rel %.2e at %s ref %.4g | Bctr abs %.2e rel %.2e | max|ref| %.3g\n",
            maxabs(J, R), maxrel(J, R), J == R, maxabs(Jf, R), maxrel(Jf, R), Tuple(i), R[i], maxabs(Jc, R), maxrel(Jc, R), maximum(abs, R))
    flush(stdout)
end
