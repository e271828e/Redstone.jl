# Every t* of a run of curved guards: halted there, restored, and gone on, against the whole run.
# CUTS=1 lays land_at instants inside the steps. SHIPPED form of `_fixed_length`, or FORM=clocks.
# Run it from the root of the tree: TREE=$PWD JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(@__DIR__, "bits.jl"))
mutable struct HaltAt <: Rs.StepHooks; n::Int; at::Int; ts::Vector{Float64}; m::Any; end
Rs.step_start!(::HaltAt) = false
Rs.settled!(h::HaltAt) = (push!(h.ts, h.m.exec.clock.t); (h.n += 1) == h.at)
curved(ths) = Group(merge((; f = TransferFunction(num = (1.0,), den = (0.02, 0.01, 1.0))), NamedTuple{Tuple(Symbol("s", i) for i in eachindex(ths))}(Tuple(Stamper(th) for th in ths)));
    input_wires = ("in" => "f/u",), local_wires = Tuple("f/y" => "s$i/sig" for i in eachindex(ths)))
ahead(L, t) = (i = findfirst(l -> !Rs._reached(t, l, 0.0), L); i === nothing ? Inf : L[i])
take!(m, hooks, L) = step!(m, hooks; land_at = ahead(L, m.exec.clock.t))
function trial(rng, cuts)
    ths = sort(rand(rng, 4) .* 1.6); h = rand(rng, 5:40)//100; rtol = rand(rng, (1e-6, 1e-4, 1e-3))
    L = cuts ? sort(rand(rng, 6) .* 12 .* Float64(h)) : Float64[]
    d = Deployment(curved(Tuple(ths)); h_max = h, localization_reltol = rtol, algorithm = rand(rng, (RK4(), Heun())))
    pt = set(u = (in = 1.0,)); n = 0; diff = 0; incut = 0; ex = nothing
    w = Model(d); hw = HaltAt(0, -1, Float64[], w); init!(w, pt); for _ in 1:12; take!(w, hw, L); end
    for at in 2:length(hw.ts)-1
        (any(k -> hw.ts[at] == Float64(k * h), 0:12) || hw.ts[at] in L) && continue
        n += 1
        k = floor(Int, hw.ts[at] / h); incut += any(l -> k * h < l < (k + 1) * h, L)
        q = Model(d); hq = HaltAt(0, at, Float64[], q); init!(q, pt); while !take!(q, hq, L); end
        r = Model(d); restore!(r, checkpoint(q)); hr = HaltAt(0, -1, Float64[], r); while r.exec.clock.t < hw.ts[end] - 1e-9; take!(r, hr, L); end
        g = HaltAt(0, -1, Float64[], q); while q.exec.clock.t < hw.ts[end] - 1e-9; take!(q, g, L); end
        (hw.ts[at+1:end] == hr.ts == g.ts && w.exec.xbuf == r.exec.xbuf == q.exec.xbuf) || (diff += 1; ex === nothing && (ex = (h, ths, rtol, hw.ts[at], L)))
    end
    n, diff, incut, ex
end
function main(cuts)
    rng = Xoshiro(3); n = d = c = 0; ex = nothing
    for _ in 1:400; (a, b, i, e) = trial(rng, cuts); n += a; d += b; c += i; ex === nothing && (ex = e); end
    println(cuts ? "cut steps: " : "whole steps: ", n, " halts at a t*, ", c, " in a step that an instant cuts, ", d, " gone on differ, e.g. ", ex)
end
main(false); main(true)
