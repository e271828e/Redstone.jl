# Charter items 1 and 3: for every marked face of every controller, a loop
# from the controller's own `u` into that face builds; and the same loop with
# that one face's mark stripped is refused as an AlgebraicCycle, so a build
# test per face would kill a mutant that drops it. Also: no unmarked face is
# unread by `y_feedthrough` (each unmarked face, looped, is refused as a
# cycle, which is right, and the per-face reads are checked by reading).
include(joinpath(isempty(ARGS) ? pwd() : ARGS[1], "test", "RedstoneTests.jl"))
module P06
using ..RedstoneTests
const R = RedstoneTests
import Redstone
import Redstone: AbstractComponent, NoFeedthrough, x_init, s_init, u_types, y_types,
    y_feedthrough, y_state, x_deriv, s_update
using Redstone: build, Group, AlgebraicCycle, diagnostics, Build, LinearizeDual
using Redstone.Library: PID, DiscretePID, LQRTracker, DiscreteLQRTracker, Fn, AsPort
using StaticArrays

struct OneStripped{C, F} <: AbstractComponent
    inner::C
end
OneStripped(c, f::Symbol) = OneStripped{typeof(c), f}(c)
unmark(::Type{NoFeedthrough{P}}) where {P} = P
unmark(P) = P
function u_types(c::OneStripped{C, F}) where {C, F}
    decl = u_types(c.inner)
    NamedTuple{keys(decl)}(map(k -> k === F ? unmark(decl[k]) : decl[k], keys(decl)))
end
y_types(c::OneStripped) = y_types(c.inner)
y_feedthrough(c::OneStripped, b) = y_feedthrough(c.inner, b)
x_init(c::OneStripped{<:Union{PID, LQRTracker}}) = x_init(c.inner)
x_deriv(c::OneStripped{<:Union{PID, LQRTracker}}, b) = x_deriv(c.inner, b)
s_init(c::OneStripped{<:Union{DiscretePID, DiscreteLQRTracker}}) = s_init(c.inner)
y_state(c::OneStripped{<:Union{DiscretePID, DiscreteLQRTracker}}, b) = y_state(c.inner, b)
s_update(c::OneStripped{<:Union{DiscretePID, DiscreteLQRTracker}}, b) = s_update(c.inner, b)

function loop_through(c, face)
    ut = map(unmark, u_types(c))
    U = y_types(c).u
    T = ut[face]
    fb = T === U ? Fn{U, T}(u -> u) : Fn{U, T}(u -> zero(T))
    others = [k for k in keys(ut) if k !== face]
    Group((; c, fb); local_wires = ("c/u" => "fb/u", "fb/y" => "c/$face"),
          input_wires = Tuple(String(k) => "c/$k" for k in others))
end

outcome(f) = (err = R.failure(f); err === nothing ? :builds :
              (err isa Redstone.DiagnosticError{Vector{Redstone.Diagnostic}} && any(d -> d isa AlgebraicCycle, diagnostics(err))) ? :cycle :
              Symbol("other: ", sprint(showerror, err)[1:min(end, 160)]))

function main()
    pid_kw = (Kp = 1.0, Ki = AsPort(), Kd = 0.2, Tt = AsPort(), hold = true, tracking = true)
    tr = R.tracker_loop_gains()
    trk_kw = (K_fbk = tr.K_fbk, K_fwd = tr.K_fwd, K_int = AsPort(), Tt = AsPort(), hold = true, tracking = true)
    for c in (PID(; pid_kw...), DiscretePID(; pid_kw...), LQRTracker(; trk_kw...), DiscreteLQRTracker(; trk_kw...))
        name = nameof(typeof(c))
        for face in keys(u_types(c))
            marked = u_types(c)[face] <: NoFeedthrough
            m = outcome(() -> build(loop_through(c, face); activations = (Float64, LinearizeDual)))
            s = marked ? outcome(() -> build(loop_through(OneStripped(c, face), face))) : :n_a
            println(rpad(string(name), 20), rpad(string(face), 12), marked ? "marked  " : "unmarked",
                    "  loop: ", rpad(string(m), 8), "  stripped: ", s)
        end
    end
end
end
P06.main()
