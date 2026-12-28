include("common.jl")
import Redstone: u_types
# A flow that takes sqrt(x), at rest until a switch turns on, then a decay. The true state never falls below zero.
struct Plant2 <: AbstractComponent; λ::Float64; end
x_init(::Plant2) = 1.0; u_types(::Plant2) = (on = Bool,); y_types(::Plant2) = Float64
y_state(::Plant2, (; x)) = x
x_deriv(c::Plant2, (; x, u)) = (sqrt(x); u.on ? -c.λ * x : 0.0)
struct Switch <: AbstractComponent; n::Int; end          # on from its n-th tick
s_init(::Switch) = (k = 0,); y_types(::Switch) = (on = Bool,)
y_state(c::Switch, (; s)) = (on = s.k >= c.n,); s_update(::Switch, (; s)) = (k = s.k + 1,)
struct Alarm <: AbstractComponent; at::Float64; end      # on from a localized event at `at`
x_init(::Alarm) = (q = 0.0,); m_init(::Alarm) = (on = false,); y_types(::Alarm) = (on = Bool,)
y_state(::Alarm, (; m)) = (on = m.on,); x_deriv(::Alarm, _) = (q = 1.0,)
ag(c::Alarm, (; x)) = x.q - c.at; ah(::Alarm, _) = (m = (on = true,),)
state_events(::Alarm) = (go = StateEvent(ag, ah; localized = true),)
ticked(λ, per, n) = Group((; p = Plant2(λ), k = Switch(n)); local_wires = ("k/on" => "p/on",), sample_times = (; k = Absolute(per)))
evented(λ, at) = Group((; p = Plant2(λ), k = Alarm(at)); local_wires = ("k/on" => "p/on",))
function outcome(rule, root, alg, t_end, at)
    try; f = fly(rule, root, alg; h_max = 1, t_end, land_at = at); (:ok, f.acc + f.rej, f.rej)
    catch e; occursin("DomainError", sprint(showerror, e)) || rethrow(); (:throw, 0, 0) end
end
const RULE_TRIED = Symbol(get(ARGS, 1, "sliver"))       # or `bounded`, the full rule
function table(name, cases)
    for mk in (BS3, DP5)
        thr = Dict(k => 0 for k in (:now, :sliver, :uncut)); new = 0; gone = 0; n = 0; rn = 0; rs = 0; an = 0; as = 0; ex = nothing
        for (root, t_end, at, key) in cases, tol in (1e-3, 1e-5, 1e-7)
            alg = mk(reltol = tol, abstol = tol / 1000); n += 1
            a = outcome(:now, root(), alg, t_end, at); b = outcome(RULE_TRIED, root(), alg, t_end, at); c = outcome(:now, root(), alg, t_end, ())
            thr[:now] += a[1] === :throw; thr[:sliver] += b[1] === :throw; thr[:uncut] += c[1] === :throw
            if b[1] === :throw && a[1] === :ok; new += 1; (c[1] === :ok && (rn += 1)); ex === nothing && (ex = (key, tol)); end
            gone += a[1] === :throw && b[1] === :ok
            if a[1] === :ok && b[1] === :ok; an += a[2]; as += b[2];  end
        end
        println(rpad(name, 30), mk, " n=$n  throws: today $(thr[:now]), $RULE_TRIED $(thr[:sliver]), no tiny step at all $(thr[:uncut])   new $new gone $gone   attempts $an -> $as, new throws in cases that run fine with no tiny step: $rn   first new: $ex")
    end
end
gaps = (1e-3, 1e-5, 1e-7, 1e-10)
table("tick right after a tiny step", [(() -> ticked(λ, per, n), Float64(n * per) + 3 / λ, [Float64(n * per) - g], (λ, per, n, g))
    for λ in (2.0, 5.0, 10.0, 30.0), per in (1//10, 1//2, 1//1), n in (2, 5), g in gaps])
table("event right before one", [(() -> evented(λ, at), at + 3 / λ, [at + g], (λ, at, g)) for λ in (2.0, 5.0, 10.0, 30.0), at in (0.7, 1.3, 3.1), g in gaps])
table("event right after one", [(() -> evented(λ, at), at + 3 / λ, [at - g], (λ, at, g)) for λ in (2.0, 5.0, 10.0, 30.0), at in (0.7, 1.3, 3.1), g in gaps])
table("event between two instants", [(() -> evented(λ, at), at + 3 / λ, [at - g, at + g], (λ, at, g)) for λ in (2.0, 5.0, 10.0, 30.0), at in (0.7, 1.3, 3.1), g in gaps])
