include(joinpath(pwd(), "test", "repl.jl"))
using Random
const Rs = Redstone
rng = Xoshiro(7)
ri(b) = max(1, rand(rng, 1:(big(1) << rand(rng, 1:b))) % Int)
rr() = (n = ri(63); d = rand(rng, Bool) ? ri(63) : rand(rng, Bool) ? 1 : ri(20); rand(rng, 1:4) == 1 ? 1//d : n//d)
plant_rig2() = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",))
b_tick, b_cont, b_both = nothing, build(feedback_model()), nothing
function pick()
    k = rand(rng, 1:3)
    k == 1 ? (build(Group((; c = TickCounter()); sample_times = (; c = Relative(ri(62))))), true) :
    k == 2 ? (b_cont, false) :
    (build(Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",), sample_times=(; a = Relative(ri(20))))), true)
end
stats = Dict{Symbol,Int}(); bump(s) = stats[s] = get(stats, s, 0) + 1
lim = big(typemax(Int128)); tl = time()
bad = 0
while time() - tl < 45
    bld, disc = pick()
    f, h = rr(), rr()
    kw = disc ? (; Δt_base = rand(rng,Bool) ? f : rr()) : (;)
    dep = try Deployment(bld; Δt_frame = f, h_max = rand(rng,1:3)==1 ? f : h, kw...) catch e; e isa Rs.DiagnosticError || (println("DEPLOY ", typeof(e), " ", (f,h,kw)); bump(:deploythrow)); bump(:refused); continue end
    bump(:deployed)
    L = dep.lattice
    for _ in 1:6
        t0 = rand(rng, Bool) ? rr() : -rr(); rand(rng,1:10)==1 && (t0 = rand(rng, (typemin(Int)//1, typemin(Int)//typemax(Int), typemax(Int)//1, 1//typemax(Int), typemax(Int)//(typemax(Int)-1))))
        o = try Rs._origin(:init!, t0, dep) catch e; e isa Rs.DiagnosticError || println("ORIGIN ", typeof(e), " ", t0); nothing end
        c = Rs._clock_at(t0, dep)
        # exact grid integers
        big(c.origin)//big(c.scale) == big(t0) && big(c.unit)//big(c.scale) == big(L.unit) || println("GRID ", t0)
        steps = cld(big(L.frame) * denominator(L.bound), numerator(L.bound))
        P = c.last_position
        D = maximum(r -> big(r.D), dep.schedule.rows; init = big(0)) * L.base
        # maximality and safety
        safe(p) = (max(big(c.origin),0) + big(c.unit)*p)*steps ≤ lim && p + D ≤ typemax(Int)
        (P == 0 || safe(big(P))) && !(safe(big(P)+1)) || (P == 0 && !safe(big(1))) || println("LIMIT ", (f, h, kw, t0, P))
        if o === nothing; bump(:origin_refused); P ≥ L.frame && println("REFUSED ROOM ", t0); continue; end
        bump(:admitted)
        for k in unique((1, fld(P, L.frame), rand(rng, 1:fld(P, L.frame))))
            orig = (k-1)*L.frame
            pos = rand(rng, 0:L.frame-1)
            units = rand(rng, 1:L.frame-pos)
            st = cld(big(units)*denominator(L.bound), numerator(L.bound))
            st ≤ typemax(Int) || println("STEPS")
            for i in unique((0, 1, Int(st), rand(rng, 1:Int(st))))
                got = Rs._instant(c, orig+pos, i, units, Int(st))
                ex = big(t0) + (big(orig)+pos + big(i)*units//st)*big(L.unit)
                n = big(c.origin)*st + big(c.unit)*((big(orig)+pos)*st + big(i)*units)
                abs(n) ≤ lim && big(c.scale)*st ≤ lim || println("WRAP ", (f,h,kw,t0,k))
                (got === Float64(ex)) || (global bad += 1; bad < 6 && println("FLOAT ", got, " ", Float64(ex), " ", (f,h,kw,t0,k,i)))
                Rs._exact_instant(c, orig+pos, i, units, Int(st)) == ex || println("EXACT")
                bump(:instants)
            end
            if !isempty(dep.schedule.rows)
                (tick, at) = Rs._next_due(dep.schedule.rows, L.base, orig+pos)
                exact = minimum(r -> begin q = fld(big(orig)+pos, L.base) + 1; r.Φ + max(big(0), cld(q - r.Φ, r.D))*r.D end, dep.schedule.rows)
                tick == exact && at == exact*L.base || println("DUE ", (f,h,kw,t0,k,pos), " ", (tick, exact))
            end
        end
        for r in (widemul(typemax(Int), L.frame),); r ≤ P && L.frame > 1 && println("K"); end
    end
end
println(stats, " bad ", bad)
