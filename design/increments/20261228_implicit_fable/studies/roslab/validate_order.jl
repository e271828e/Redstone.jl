include("rosenbrock.jl"); using .Ros, LinearAlgebra, Printf
const M = Ros
# slope over the successive halvings, the median of the three finest above roundoff
function slope(errs, hs)
    s = [log(errs[i]/errs[i+1])/log(hs[i]/hs[i+1]) for i in 1:length(errs)-1 if errs[i+1] > 3e-13]
    isempty(s) ? NaN : s[end]
end
ord(P, T, hs, ex; kw...) = slope([maximum(abs, M.solve(P, T; fixed=h, kw...).xs[end] .- ex) for h in hs], hs)
nonstiff!(dx, x, u, t) = (dx[1] = x[1]*(1 - x[2]) + 0.1x[3]; dx[2] = x[2]*(x[1] - 1.5); dx[3] = sin(x[1]) - x[3]^2*x[2]; nothing)
nonstifft!(dx, x, u, t) = (nonstiff!(dx, x, u, t); dx[1] += cos(3t)*x[2]; dx[3] += sin(2t)^2; nothing)
NS = M.Prob(name="ns", f! = nonstiff!, x0=[1.2, 0.8, 0.5], tend=2.0)
NT = M.Prob(name="nt", f! = nonstifft!, x0=[1.2, 0.8, 0.5], tend=2.0)
const λ = 1e6
PR = M.Prob(name="pr", f! = (dx, x, u, t) -> (dx[1] = -λ*(x[1] - sin(t + 0.7)) + cos(t + 0.7); nothing), x0=[sin(0.7)], tend=2.0)
const ε = 1e-6
KA = M.Prob(name="kaps", f! = (dx, x, u, t) -> (dx[1] = -(1/ε + 2)*x[1] + x[2]^2/ε; dx[2] = x[1] - x[2] - x[2]^2; nothing), x0=[1.0, 1.0], tend=1.0)
fine(P) = M.solve(P, M.tab("Rodas5P"); fixed=P.tend/4096).xs[end]
exNS, exNT = fine(NS), fine(NT); exPR = [sin(2.7)]; exKA = [exp(-2.0), exp(-1.0)]
wrong(J) = (J .= [0.7 -1.3 0.4; 2.1 -0.6 -0.9; -1.1 0.8 0.3])       # a fixed arbitrary matrix
hs = [2.0/2^k for k in 4:9]; hw = [2.0/2^k for k in 5:10]
hp = [2.0/2^k for k in 3:7]; hk = [1.0/2^k for k in 3:7]
@printf("%-10s %2s %2s %2s %3s | %5s %5s | %5s %5s | %5s %5s | %5s %5s | %5s %5s | %7s %7s %3s\n", "method", "p", "s", "nf", "W",
        "ns", "err^", "Wns", "J=0", "nt", "ft=0", "PR", "PRft0", "Kaps", "Kstl", "R(inf)", "Re(inf)", "SA")
for T in M.METHODS
    # the order of the estimate, from one step
    ee = map([0.1/2^k for k in 0:4]) do h
        r = M.solve(M.Prob(name="1", f! = nonstiff!, x0=NS.x0, tend=h), T; fixed=h, record=true, rt=0.0, at=1.0)
        r.recs[1].err
    end
    ke = slope(ee, [0.1/2^k for k in 0:4])
    s = M.nstages(T); Γ = inv(LowerTriangular(Matrix(Diagonal(fill(1/T.γ, s)) - T.C))); α = T.A*Γ; b = Γ' * T.b
    β = α + Γ; sa = maximum(abs, β[s, :] - b) < 1e-9
    # the error-estimate's own limit
    Rinf = real(M.stability(T, -1e10)); Re = real(M.stability(T, -1e10; w=T.b .- T.e))
    @printf("%-10s %2d %2d %2d %3s | %5.2f %5.2f | %5.2f %5.2f | %5.2f %5.2f | %5.2f %5.2f | %5.2f %5.2f | %7.3f %7.3f %3s\n", T.name, T.p, s, T.fresh, T.w ? "yes" : "no",
        ord(NS, T, hs, exNS), ke, ord(NS, T, hw, exNS; jac=wrong), ord(NS, T, hw, exNS; jac=:zero),
        ord(NT, T, hs, exNT), ord(NT, T, hw, exNT; ft=:zero),
        ord(PR, T, hp, exPR), ord(PR, T, hp, exPR; ft=:zero), ord(KA, T, hk, exKA), ord(KA, T, hk, exKA; age=4),
        Rinf, Re, sa ? "yes" : "no")
end
# A-stability along the imaginary axis and the left half plane
println("\nmax |R(iy)|, and the smallest angle where |R|<=1 on the ray")
for T in M.METHODS
    m = maximum(abs(M.stability(T, im*y)) for y in exp10.(range(-3, 6, 4000)))
    ang = 90.0
    for a in 90:-0.25:0
        ok = all(abs(M.stability(T, -r*cis(deg2rad(a)))) <= 1 + 1e-9 for r in exp10.(range(-3, 6, 1500)))
        if ok; ang = a; break; end
    end
    @printf("%-10s  max|R(iy)|-1 = %9.2e  alpha = %5.2f\n", T.name, m - 1, ang)
end
