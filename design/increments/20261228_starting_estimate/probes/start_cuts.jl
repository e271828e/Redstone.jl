# Every run cut by an instant, a prefix of the whole one but for its last step, to the bit,
# with `h_max_start` in place. The cuts fall inside the probe, around the first steps' ends
# within a few ulps, and later.
include("est.jl")
drive = (x,t) -> SVector((sin(3t) - x[1])/0.3)
square = (x,t) -> SVector(-50x[1]^2)
function run_to(f, x0, alg, bound, cap, t0, cut, horizon)
    m = Model(Group((; c = ODE(f, x0))); h_max = bound, h_max_start = cap, algorithm = alg)
    init!(m; t0); rows = [(m.exec.clock.t, copy(m.exec.xbuf))]
    while m.exec.clock.t < min(cut, t0 + horizon) && length(rows) < 200
        step!(m; land_at = cut); push!(rows, (m.exec.clock.t, copy(m.exec.xbuf)))
    end
    rows
end
runs = bad = 0
for alg in (BS3(), DP5(reltol = 1e-7, abstol = 1e-9)), (f, x0) in ((drive, SVector(0.0)), (kep, SVector(0.2,0.0,0.0,3.0)), (square, SVector(1.0))),
    bound in (1//1, 100//1), cap in (bound, 1//1000), t0 in (0, 3)
    whole = run_to(f, x0, alg, bound, cap, t0, Inf, 6.0)
    clocks = [w[1] for w in whole]
    near = [nudge(t, k) for t in clocks[2:min(end, 5)] for nudge in (prevfloat, nextfloat) for k in (1, 3, 4, 5, 9)]
    cuts = [t0 .+ [1e-12, 1e-9, 1e-7, 1e-6, 1e-5, 1e-4, 1e-3, 0.01, 0.05, 0.5, 5.0]; near; nextfloat.(Float64(t0), (3, 4, 5, 9))...]
    for cut in cuts
        cut > t0 || continue
        c = run_to(f, x0, alg, bound, cap, t0, cut, 6.0); n = length(c) - 1
        global runs += 1
        c[1:n] == whole[1:n] || (global bad += 1; println("PARTED ", (nameof(typeof(alg)), bound, cap, t0, cut)))
    end
end
println("cut runs $runs, parted $bad")
