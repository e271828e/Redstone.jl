# R1: the reviewer's behavior probes of the classifier under Bool and enum leaves.
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test ../classifier_selector_review_probes/r1_behaviors.jl
include(joinpath(pwd(), "test/repl.jl"))
import Redstone: ws_init

function refusal(model)
    try
        build(model); "BUILT"
    catch err
        err isa DiagnosticError || return "THREW $(typeof(err)): $(sprint(showerror, err))"[1:min(end, 300)]
        only(diagnostics(err))
    end
end
show_d(label, d) = d isa AbstractString ? println(rpad(label, 46), d) :
    !(d isa AlgebraicCycle) ? println(rpad(label, 46), "refused: ", typeof(d), " ", message(d)) :
    println(rpad(label, 46), "$(d.classification), dead $(d.dead), traced $(d.traced)")
loop2(p; through = :a, extra = ()) = Group((; p, g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/$through"), input_wires = extra)

# 1. A sampled member with a `Bool` leaf: under `flag` the arm branches on the tagged `v`,
#    so the global tracer refuses and the fallback runs; `a` routes only under `flag`.
struct SampledFlag <: AbstractComponent end
x_init(::SampledFlag) = nothing
u_types(::SampledFlag) = (a = Float64, b = Float64, flag = Bool)
y_types(::SampledFlag) = (y = Float64,)
y_direct(::SampledFlag, (; u)) = (y = u.flag ? (u.a > 0 ? 2u.a : -u.a) : u.b,)
show_d("1 sampled + Bool, loop through a", refusal(loop2(SampledFlag(); extra = ("b" => "p/b", "flag" => "p/flag"))))
show_d("1 sampled + Bool, loop through b", refusal(loop2(SampledFlag(); through = :b, extra = ("a" => "p/a", "flag" => "p/flag"))))
# Two Bools: a routes only under f1 && f2, and the global tracer refuses under every combination
struct SampledTwoFlags <: AbstractComponent end
x_init(::SampledTwoFlags) = nothing
u_types(::SampledTwoFlags) = (a = Float64, b = Float64, f1 = Bool, f2 = Bool)
y_types(::SampledTwoFlags) = (y = Float64,)
y_direct(::SampledTwoFlags, (; u)) = (y = (u.b > 0 ? 1.0 : 2.0) * (u.f1 && u.f2 ? u.a : u.b),)
show_d("1b sampled + two Bools, through a", refusal(Group((; p = SampledTwoFlags(), g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "g/out" => "p/b"), input_wires = ("f1" => "p/f1", "f2" => "p/f2"))))

# 2. An enum with one instance.
@enum Solo ONLY
struct SoloPick <: AbstractComponent end
x_init(::SoloPick) = nothing
u_types(::SoloPick) = (a = Float64, b = Float64, k = Solo)
y_types(::SoloPick) = (y = Float64,)
y_direct(::SoloPick, (; u)) = (y = u.k == ONLY ? u.a : u.b,)
show_d("2 one-instance enum, through a", refusal(loop2(SoloPick(); extra = ("b" => "p/b", "k" => "p/k"))))
show_d("2 one-instance enum, through b", refusal(loop2(SoloPick(); through = :b, extra = ("a" => "p/a", "k" => "p/k"))))

# 4. A `Bool` face inside the cluster: the flag comes from a cluster member.
struct FlagOf <: AbstractComponent end
x_init(::FlagOf) = nothing
u_types(::FlagOf) = (e = Float64,)
y_types(::FlagOf) = (y = Bool,)
y_direct(::FlagOf, (; u)) = (y = false,)
show_d("4 Bool face from inside the cluster", refusal(Group((; p = FlagPick(), g = Gain(1.0), f = FlagOf());
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "p/y" => "f/e", "f/y" => "p/flag"), input_wires = ("b" => "p/b",))))
show_d("4b Bool face in cluster, a external", refusal(Group((; p = FlagPick(), f = FlagOf());
    local_wires = ("p/y" => "f/e", "f/y" => "p/flag"), input_wires = ("b" => "p/b", "a" => "p/a"))))

# 5. A mode store that is one bare `Bool`.
struct BareModePick <: AbstractComponent end
x_init(::BareModePick) = nothing
m_init(::BareModePick) = false
u_types(::BareModePick) = (a = Float64, b = Float64)
y_types(::BareModePick) = (y = Float64,)
y_direct(::BareModePick, (; m, u)) = (y = m ? 2u.a : u.b,)
show_d("5 bare Bool mode, through a", refusal(loop2(BareModePick(); extra = ("b" => "p/b",))))
# 5b. A bare enum mode store.
@enum Gear LOW HIGH
struct BareEnumModePick <: AbstractComponent end
x_init(::BareEnumModePick) = nothing
m_init(::BareEnumModePick) = LOW
u_types(::BareEnumModePick) = (a = Float64, b = Float64)
y_types(::BareEnumModePick) = (y = Float64,)
y_direct(::BareEnumModePick, (; m, u)) = (y = m == HIGH ? 2u.a : u.b,)
show_d("5b bare enum mode, through a", refusal(loop2(BareEnumModePick(); extra = ("b" => "p/b",))))
# 5c. An empty mode store.
struct EmptyModePick <: AbstractComponent end
x_init(::EmptyModePick) = nothing
m_init(::EmptyModePick) = (;)
u_types(::EmptyModePick) = (a = Float64, b = Float64, flag = Bool)
y_types(::EmptyModePick) = (y = Float64,)
y_direct(::EmptyModePick, (; m, u)) = (y = u.flag ? 2u.a : u.b,)
show_d("5c empty mode store, through a", refusal(loop2(EmptyModePick(); extra = ("b" => "p/b", "flag" => "p/flag"))))

# 6. A workspace and a stage-1 hand-down beside the substituted modes.
struct WsModePick <: AbstractComponent end
x_init(::WsModePick) = (q = 1.0,)
m_init(::WsModePick) = (engaged = false, gear = LOW)
ws_init(::WsModePick, ::Type{T}) where {T} = (tmp = Vector{T}(undef, 1),)
u_types(::WsModePick) = (a = Float64, b = Float64)
y_types(::WsModePick) = (z = Float64, y = Float64)
y_state(::WsModePick, (; x)) = (z = 2x.q,)
x_deriv(::WsModePick, (; x)) = (q = -x.q,)
function y_direct(::WsModePick, (; m, u, y_x, ws))
    ws.tmp[1] = m.engaged && m.gear == HIGH ? u.a : u.b
    (y = ws.tmp[1] + y_x.z,)
end
show_d("6 ws + hand-down + Bool&enum modes, a", refusal(loop2(WsModePick(); extra = ("b" => "p/b",))))
show_d("6 ws + hand-down + Bool&enum modes, b", refusal(loop2(WsModePick(); through = :b, extra = ("a" => "p/a",))))

# 8. An `Int8` and a `Symbol` leaf: neither is enumerated.
struct IntPick <: AbstractComponent end
x_init(::IntPick) = nothing
u_types(::IntPick) = (a = Float64, b = Float64, k = Int8)
y_types(::IntPick) = (y = Float64,)
y_direct(::IntPick, (; u)) = (y = u.k == 1 ? u.a : u.b,)
show_d("8 Int8 leaf, through a", refusal(loop2(IntPick(); extra = ("b" => "p/b", "k" => "p/k"))))
struct SymbolPick <: AbstractComponent end
x_init(::SymbolPick) = nothing
u_types(::SymbolPick) = (a = Float64, b = Float64, k = Symbol)
y_types(::SymbolPick) = (y = Float64,)
y_direct(::SymbolPick, (; u)) = (y = u.k === :auto ? u.a : u.b,)
d = refusal(loop2(SymbolPick(); extra = ("b" => "p/b", "k" => "p/k")))
show_d("8b Symbol leaf, through a", d)
d isa AlgebraicCycle && println("   message: ", message(d))

# 9. A `Bool` inside an opaque face (a struct holding a `Symbol`).
struct Tagged
    on::Bool
    name::Symbol
end
Tagged() = Tagged(false, :none)
struct OpaquePick <: AbstractComponent end
x_init(::OpaquePick) = nothing
u_types(::OpaquePick) = (a = Float64, b = Float64, cmd = Tagged)
y_types(::OpaquePick) = (y = Float64,)
y_direct(::OpaquePick, (; u)) = (y = u.cmd.on ? u.a : u.b,)
show_d("9 Bool inside an opaque face, through a", refusal(loop2(OpaquePick(); extra = ("b" => "p/b", "cmd" => "p/cmd"))))

# 10. A `Union{Nothing, Bool}` face.
struct MaybePick <: AbstractComponent end
x_init(::MaybePick) = nothing
u_types(::MaybePick) = (a = Float64, b = Float64, flag = Union{Nothing, Bool})
y_types(::MaybePick) = (y = Float64,)
y_direct(::MaybePick, (; u)) = (y = u.flag === true ? u.a : u.b,)
show_d("10 Union{Nothing,Bool} face, through a", refusal(loop2(MaybePick(); extra = ("b" => "p/b", "flag" => "p/flag"))))

# 11. A struct parametric on its enum type, nested in a mode store.
struct Setting{K}
    key::K
    on::Bool
end
struct ParamEnumModePick <: AbstractComponent end
x_init(::ParamEnumModePick) = nothing
m_init(::ParamEnumModePick) = (setting = Setting(LOW, false),)
u_types(::ParamEnumModePick) = (a = Float64, b = Float64)
y_types(::ParamEnumModePick) = (y = Float64,)
y_direct(::ParamEnumModePick, (; m, u)) = (y = m.setting.key == HIGH && m.setting.on ? u.a : u.b,)
show_d("11 Setting{Gear} in modes, through a", refusal(loop2(ParamEnumModePick(); extra = ("b" => "p/b",))))

# 14. Order of substitution against collection: an enum input and a Bool mode, routed
#     only under one pair; a mismatched order would hand a Bool to the enum.
struct MixedPick <: AbstractComponent end
x_init(::MixedPick) = nothing
m_init(::MixedPick) = (on = false, gear = LOW)
u_types(::MixedPick) = (a = Float64, b = Float64, gear = Gear, flag = Bool)
y_types(::MixedPick) = (y = Float64,)
y_direct(::MixedPick, (; m, u)) = (y = u.gear == HIGH && !u.flag && m.on && m.gear == LOW ? u.a : u.b,)
show_d("14 mixed enum/Bool, inputs and modes, a", refusal(loop2(MixedPick(); extra = ("b" => "p/b", "gear" => "p/gear", "flag" => "p/flag"))))

# 15. Ruling 7: a throw in the face synthesis (a `NamedTuple` face on the loop) and a throw in
#     the declarations at the tracer scalar.
struct TuplePacker <: AbstractComponent end
x_init(::TuplePacker) = nothing
u_types(::TuplePacker) = (u = Float64,)
y_types(::TuplePacker) = (y = @NamedTuple{on::Bool, gain::Float64},)
y_direct(::TuplePacker, (; u)) = (y = (on = false, gain = u.u),)
struct TuplePick2 <: AbstractComponent end
x_init(::TuplePick2) = nothing
u_types(::TuplePick2) = (b = Float64, cmd = @NamedTuple{on::Bool, gain::Float64})
y_types(::TuplePick2) = (y = Float64,)
y_direct(::TuplePick2, (; u)) = (y = u.cmd.on ? u.cmd.gain : u.b,)
show_d("15 NamedTuple face on the loop", refusal(Group((; p = TuplePick2(), q = TuplePacker());
    local_wires = ("p/y" => "q/u", "q/y" => "p/cmd"), input_wires = ("b" => "p/b",))))
# 16. An `InternalInvariant` from a member's evaluation must leave the build.
struct InvariantArm <: AbstractComponent end
x_init(::InvariantArm) = nothing
u_types(::InvariantArm) = (a = Float64, b = Float64, flag = Bool)
y_types(::InvariantArm) = (y = Float64,)
y_direct(::InvariantArm, (; u)) = (y = u.flag ? throw(Redstone.InternalInvariant("arm")) : u.a + u.b,)
show_d("16 InternalInvariant in a member", refusal(loop2(InvariantArm(); extra = ("b" => "p/b", "flag" => "p/flag"))))

# 17. Sixty-four flags: structural at once, no overflow.
t = @elapsed d = refusal(Group((p = AllFlagsPick{64}(), g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a"), input_wires = ("b" => "p/b", "flags" => "p/flags")))
show_d("17 64 flags ($(round(t; digits = 2)) s)", d)
