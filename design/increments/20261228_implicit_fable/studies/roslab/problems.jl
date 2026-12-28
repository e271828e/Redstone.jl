# The lab's own problems. `M` is the Ros module.
const ownprobs = let
    vdp = M.Prob(name="vdp", x0=[2.0, 0.0], tend=2000.0, scale=[1, 1e-3], soft=[(1,2)], couple=[(2,1)], stiff=[(2,2)], fast=[2],
        f! = (dx, x, u, t) -> (dx[1] = x[2]; dx[2] = 1000*(1 - x[1]^2)*x[2] - x[1]; nothing))
    rob = M.Prob(name="robertson", x0=[1.0, 0, 0], tend=1e5, logsamples=true, scale=[1, 1e-5, 1], soft=[(1,3)], couple=[(2,1),(2,3)], stiff=[(2,2)], fast=[2],
        f! = (dx, x, u, t) -> (a = 0.04x[1]; b = 1e4*x[2]*x[3]; c = 3e7*x[2]^2; dx[1] = -a + b; dx[2] = a - b - c; dx[3] = c; nothing))
    hires = M.Prob(name="hires", x0=[1.0, 0, 0, 0, 0, 0, 0, 0.0057], tend=321.8122, scale=fill(1e-3, 8), soft=[(1,2)], couple=[(6,4),(6,5)],
        stiff=[(6,8), (7,8), (8,8), (6,6), (7,6), (8,6)], fast=[6, 7, 8],
        f! = (dx, y, u, t) -> begin
            r = 280y[6]*y[8]
            dx[1] = -1.71y[1] + 0.43y[2] + 8.32y[3] + 0.0007
            dx[2] = 1.71y[1] - 8.75y[2]
            dx[3] = -10.03y[3] + 0.43y[4] + 0.035y[5]
            dx[4] = 8.32y[2] + 1.71y[3] - 1.12y[4]
            dx[5] = -1.745y[5] + 0.43y[6] + 0.43y[7]
            dx[6] = -r + 0.69y[4] + 1.71y[5] - 0.43y[6] + 0.69y[7]
            dx[7] = r - 1.81y[7]; dx[8] = -r + 1.81y[7]; nothing
        end)
    λ = 1e6
    pr = M.Prob(name="prothero", x0=[0.0], tend=10.0, timedep=true, stiff=[(1,1)], fast=[1],
        f! = (dx, x, u, t) -> (dx[1] = -λ*(x[1] - sin(t)) + cos(t); nothing))
    # a nonlinear one of the same kind: a slow state driven by a fast tracker
    pr2 = M.Prob(name="tracker", x0=[1.0, 0.0], tend=10.0, timedep=true, soft=[(1,2)], couple=[(2,1)], stiff=[(2,2)], fast=[2],
        f! = (dx, x, u, t) -> (dx[1] = -x[1] - x[1]*x[2] + 0.8; dx[2] = -1e4*(x[2] + 0.2x[2]^3 - x[1]^2*sin(3t)); nothing))
    # DC servo, electrical time constant 0.2 ms, digital PD at 50 Hz
    function servo!(dx, x, u, t, load, ripple)
        θ, ω, i = x
        dx[1] = ω
        dx[2] = (0.1i - 0.02ω - 0.02tanh(ω/0.05) - load) / 0.01
        dx[3] = (u[1] + ripple - 0.5i - 0.1ω) / 1e-4
        nothing
    end
    pd!(u, x, t, k) = (r = t < 0.2 ? 0.0 : t < 1.0 ? 1.0 : -0.5; u[1] = clamp(20*(r - x[1]) - 1.5x[2], -24, 24); nothing)
    servo = M.Prob(name="servo", x0=zeros(3), u0=[0.0], period=0.02, tend=2.0, tick! = pd!, soft=[(2,3)], couple=[(3,2)], stiff=[(3,3)], fast=[3],
        f! = (dx, x, u, t) -> servo!(dx, x, u, t, 0.0, 0.0))
    servof = M.Prob(name="servo_forced", timedep=true, x0=zeros(3), u0=[0.0], period=0.02, tend=2.0, tick! = pd!, soft=[(2,3)], couple=[(3,2)], stiff=[(3,3)], fast=[3],
        f! = (dx, x, u, t) -> servo!(dx, x, u, t, 0.2sin(20t), 2sin(60t)))
    # an analog current loop with a saturated drive: a kink in the stiff part
    satloop = M.Prob(name="satloop", x0=zeros(3), u0=[0.0], period=0.02, tend=2.0, soft=[(2,3)], couple=[(3,2)], stiff=[(3,3)], fast=[3],
        tick! = (u, x, t, k) -> (r = t < 0.2 ? 0.0 : t < 1.0 ? 1.0 : -0.5; u[1] = clamp(8*(r - x[1]) - 0.8x[2], -10, 10); nothing),
        f! = (dx, x, u, t) -> begin
            θ, ω, i = x
            v = clamp(5*(u[1] - i), -24.0, 24.0)
            dx[1] = ω; dx[2] = (0.1i - 0.02ω - 0.02tanh(ω/0.05)) / 0.01; dx[3] = (v - 0.5i - 0.1ω) / 1e-3; nothing
        end)
    # pitch with four bending modes, damping ratio 0.02, and a 2 ms elevator, digital at 50 Hz
    ωm = [80.0, 200.0, 350.0, 600.0]; gm = [1.0, 0.6, -0.4, 0.3]
    modes = M.Prob(name="modes", x0=zeros(11), u0=[0.0], period=0.02, tend=3.0, soft=[(1,11)], couple=[(2+2j,11) for j in 1:4],
        stiff=[(3+2(j-1)+1, 3+2(j-1)) for j in 1:4], fast=collect(3:10), scale=vcat(0.1, 0.1, fill(0.01, 8), 0.1),
        tick! = (u, x, t, k) -> (r = t < 0.1 ? 0.0 : t < 1.5 ? 0.1 : -0.05;
                                 u[1] = clamp(-3*(r - x[2]) + 1.2x[1], -0.4, 0.4); nothing),
        f! = (dx, x, u, t) -> begin
            q, θ, δ = x[1], x[2], x[11]
            dx[1] = -1.5q - 6.0sin(θ) - 12δ; dx[2] = q
            for j in 1:4
                η, v = x[1+2j], x[2+2j]
                dx[1+2j] = v; dx[2+2j] = -2*0.02*ωm[j]*v - ωm[j]^2*η + 60gm[j]*δ
            end
            dx[11] = (u[1] - δ) / 0.002; nothing
        end)
    # a rod of 40 cells, conductivity rising with temperature, radiation, a heater held at 2 Hz
    n = 40
    rod = M.Prob(name="rod40", x0=fill(300.0, n), u0=[0.0], period=0.5, tend=60.0, scale=fill(300.0, n),
        soft=[(n, n)], couple=[(6,5),(5,6)], stiff=[(i, j) for i in 1:5 for j in 1:7 if abs(i-j) <= 1], fast=collect(1:5),
        tick! = (u, x, t, k) -> (u[1] = clamp(20*(450 - x[8]), 0, 3000); nothing),
        f! = (dx, x, u, t) -> begin
            κ(a, b) = 200*(1 + 0.002*((a + b)/2 - 300))
            for i in 1:n
                l = i == 1 ? u[1] : κ(x[i-1], x[i])*(x[i-1] - x[i])
                r = i == n ? 5.0*(x[n] - 300) : κ(x[i], x[i+1])*(x[i] - x[i+1])
                dx[i] = l - r - 2e-9*(x[i]^4 - 300.0^4)
            end
            nothing
        end)
    [vdp, rob, hires, pr, pr2, servo, servof, satloop, modes, rod]
end
ownprob(name) = ownprobs[findfirst(p -> p.name == name, ownprobs)]

# The survey agent's models, from a snapshot of its file.
include("models_snapshot.jl")
function adapt(name, ctor; kw...)
    f!, x0, p, tspan, ticks = ctor()
    nh = length(p.held); nd = length(p.disc)
    g! = (dx, x, u, t) -> f!(dx, x, merge(p, (; held = u)), t)          # `held` leads in `u`
    tk! = ticks === nothing ? ((u, x, t, k) -> nothing) : (u, x, t, k) -> begin
        q = merge(p, (; held = u[1:nh], disc = u[nh+1:nh+nd])); ticks.tick!(q, x, t)
        u[1:nh] = q.held; u[nh+1:nh+nd] = q.disc; nothing
    end
    M.Prob(; name, f! = g!, x0 = float.(x0), u0 = vcat(p.held, p.disc), period = ticks === nothing ? 0.0 : ticks.period,
           tend = tspan[2], tick! = tk!, kw...)
end
const surveyprobs = let S = StiffModels
    h1 = (soft=[(2,1)], couple=[(5,6),(5,4)], stiff=[(5,5)], fast=[5], timedep=true)
    h4(N) = (soft=[(2,5)], couple=[(6+4j-2, 6+4j-1) for j in 1:N], stiff=[(6+4j-2, 6+4j-2) for j in 1:N], fast=[6+4j-2 for j in 1:N], timedep=true)
    [adapt("H1_1e3_50Hz", () -> S.H1(wf=1e3); h1...), adapt("H1_1e4_50Hz", () -> S.H1(wf=1e4); h1...),
     adapt("H1_1e4_400Hz", () -> S.H1(wf=1e4, rate=400); h1...), adapt("H1_1e4_cont", () -> S.H1(wf=1e4, rate=0); h1...),
     adapt("H2_1e4", () -> S.H2(we=1e4); soft=[(2,1)], couple=[(1,2)], stiff=[(1,1)], fast=[1]),
     adapt("H3_1e4", () -> S.H3(wf=1e4); soft=[(2,3)], couple=[(4,2)], stiff=[(4,4)], fast=[4]),
     adapt("H4_n20", () -> S.H4(N=2, M=3); h4(2)...), adapt("H4_n50", () -> S.H4(N=6, M=10); h4(6)...),
     adapt("H4_n100", () -> S.H4(N=11, M=25); h4(11)...),
     adapt("H5_1e4", () -> S.H5(wf=1e4); soft=[(1,3)], couple=[(5,6)], stiff=[(6,6)], fast=[6])]
end
const allprobs = vcat(ownprobs, surveyprobs)
theprob(name) = allprobs[findfirst(p -> p.name == name, allprobs)]
