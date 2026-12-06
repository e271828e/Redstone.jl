# Cold review probe: the policy's reach and names wrong in two ways.
# Run from the worktree: julia --startup-file=no --project=test <this file>
module PReach
using Redstone, StaticArrays
import Redstone: AbstractComponent, x_init, s_init, m_init, u_types, y_types, y_state,
    y_feedthrough, x_deriv, s_update, local_wires, input_wires, output_wires,
    transparent_container, Group, build, diagnostics, DiagnosticError, message,
    input_passthrough, output_passthrough, IllegalName, TransparentContainerUnknown, sample_times

failure(f) = try f(); nothing catch err; err end
function show_diags(label, f)
    err = failure(f)
    println("== ", label)
    if err isa DiagnosticError
        for d in diagnostics(err)
            println("  ", nameof(typeof(d)), " ", d isa IllegalName ?
                    (d.path, d.site, d.name, d.declaration, d.entry, d.position) : "")
            println("    ", message(d))
        end
    elseif err === nothing
        println("  BUILT")
    else
        println("  OTHER ERROR: ", sprint(showerror, err)[1:min(end, 400)])
    end
end

struct Odd{T}; var"x.y"::T; ok::T; end
const OddAlias = Odd{Float64}
struct Wrap{T}; inner::T; end

struct Src <: AbstractComponent; k::Float64; end
x_init(::Src) = nothing
y_types(::Src) = (out = Float64,)
y_feedthrough(s::Src, b) = (out = s.k,)
struct G <: AbstractComponent; k::Float64; end
x_init(::G) = nothing
u_types(::G) = (e = Float64,)
y_types(::G) = (out = Float64,)
y_feedthrough(g::G, (; u)) = (out = g.k * u.e,)

# 1. root input through an alias, and a parametric struct
struct AliasIn <: AbstractComponent end
x_init(::AliasIn) = nothing
u_types(::AliasIn) = (w = OddAlias,)
y_types(::AliasIn) = (y = Float64,)
y_feedthrough(::AliasIn, (; u)) = (y = u.w.ok,)
show_diags("root input via alias", () -> build(AliasIn()))

# 2. a struct inside an SArray inside a tuple, in a port
struct DeepPort <: AbstractComponent end
x_init(::DeepPort) = nothing
y_types(::DeepPort) = (p = Tuple{Float64,SVector{2,Wrap{Odd{Float64}}}},)
y_feedthrough(::DeepPort, _) = (p = (1.0, SVector(Wrap(Odd(1.0, 2.0)), Wrap(Odd(1.0, 2.0)))),)
show_diags("port: tuple > SArray > struct > struct", () -> build(DeepPort()))

# 3. a NamedTuple nested in a store (s), with a misnamed key at depth 3
struct NestStore <: AbstractComponent end
s_init(::NestStore) = (a = (b = (var"c d" = 1,),),)
y_types(::NestStore) = (n = Int,)
y_state(::NestStore, _) = (n = 1,)
s_update(::NestStore, (; s)) = s
show_diags("s store nested NamedTuple", () -> build(NestStore()))

# 4. a container of containers with a misnamed inner key
struct Nested <: AbstractComponent; units::Any; end
local_wires(::Nested) = ()
show_diags("container of containers", () -> build(Nested((a = (var"b c" = Src(1.0),),))))

# 5. a Group built from another Group, children replaced
g0 = Group((; a = Src(1.0)))
show_diags("Group(g; children) with a bad key", () -> build(Group(g0; children = (var"a b" = Src(1.0),))))

# 6. a name wrong in two ways: a face non-identifier and duplicated
show_diags("face 'a b' twice", () -> build(Group((; g = G(1.0), h = G(2.0)); input_wires = ("a b" => "g/e", "a b" => "h/e"))))
# 7. a store key misnamed with an unstorable value
struct BadStore <: AbstractComponent end
s_init(::BadStore) = (var"q r" = [1.0],)
y_types(::BadStore) = (n = Int,)
y_state(::BadStore, _) = (n = 1,)
s_update(::BadStore, (; s)) = s
show_diags("s key misnamed + IllegalStoreField value", () -> build(BadStore()))
# 8. an x key misnamed with an illegal state leaf
struct BadX <: AbstractComponent end
x_init(::BadX) = (var"q r" = 1,)
y_types(::BadX) = (y = Float64,)
y_state(::BadX, _) = (y = 0.0,)
x_deriv(::BadX, _) = (var"q r" = 0,)
show_diags("x key misnamed + IllegalStateLeaf value", () -> build(BadX()))
# 9. a port key misnamed whose type also opens a misnamed field
struct BadPortBoth <: AbstractComponent end
x_init(::BadPortBoth) = nothing
y_types(::BadPortBoth) = (var"p q" = Odd{Float64},)
y_feedthrough(::BadPortBoth, _) = (var"p q" = Odd(1.0, 2.0),)
show_diags("port key misnamed + misnamed field", () -> build(BadPortBoth()))
# 10. a contract key empty and duplicated at a primitive root? empty key only
struct TwoEmpty <: AbstractComponent end
x_init(::TwoEmpty) = nothing
u_types(::TwoEmpty) = NamedTuple{(Symbol(""),)}((Float64,))
y_types(::TwoEmpty) = NamedTuple{(Symbol(""),)}((Float64,))
y_feedthrough(::TwoEmpty, (; u)) = NamedTuple{(Symbol(""),)}((1.0,))
show_diags("empty key on both contracts at a primitive root", () -> build(TwoEmpty()))
# 11. inner primitive input entry with misnamed field type, fed from a root face
struct OddIn <: AbstractComponent end
x_init(::OddIn) = nothing
u_types(::OddIn) = (w = Odd{Float64},)
y_types(::OddIn) = (y = Float64,)
y_feedthrough(::OddIn, (; u)) = (y = u.w.ok,)
struct OddOut <: AbstractComponent end
x_init(::OddOut) = nothing
y_types(::OddOut) = (w = Odd{Float64},)
y_feedthrough(::OddOut, _) = (w = Odd(1.0, 2.0),)
show_diags("inner input fed by a producer of a misnamed type", () -> build(Group((; p = OddOut(), c = OddIn()); local_wires = ("p/w" => "c/w",))))
# 12. a misnamed field inside a handle-typed root input: handle refused first
# 13. transparent NamedTuple whose field name is misnamed (not a segment, not checked)
struct TransOdd{U} <: AbstractComponent; var"my units"::U; end
local_wires(::TransOdd) = ()
transparent_container(::TransOdd) = Symbol("my units")
show_diags("transparent NamedTuple field named var\"my units\" (expected BUILT)", () -> build(TransOdd((a = Src(1.0),))))
show_diags("transparent tuple field named var\"my units\"", () -> build(TransOdd((Src(1.0),))))
# 14. transparent tuple in a mixed state? a transparent tuple that is also ContainerMixed
show_diags("transparent tuple, mixed", () -> build(TransOdd((Src(1.0), 2.0))))
# 15. a transparent declaration naming a non-container plus a misnamed child key elsewhere: collected together?
struct TwoWrong{U} <: AbstractComponent; units::U; var"b c"::Src; end
local_wires(::TwoWrong) = ()
transparent_container(::TwoWrong) = :units
show_diags("transparent tuple + misnamed field child in one pass", () -> build(TwoWrong((Src(1.0),), Src(2.0))))
# 16. sample_times keyed by a misnamed name
show_diags("sample_times key 'a b'", () -> build(Group((; a = Src(1.0)); sample_times = (var"a b" = 0.1,))))
# 17. passthrough with a bad sep
show_diags("passthrough sep='.'", () -> build(Group((; g = G(1.0)); input_wires = gg -> input_passthrough(gg, "g"; sep = "."))))
show_diags("passthrough default over 'units/1' of a tuple", () -> build(Group((; r = Nested((G(1.0),))); input_wires = ("e" => "r/units/1/e",))))
# 18. the empty face name at an assembly
show_diags("empty face at assembly", () -> build(Group((; g = G(1.0)); input_wires = ("" => "g/e",))))
# 19. a face '/' plus direction conflict
show_diags("face 'a/b' on output and input", () -> build(Group((; g = G(1.0)); input_wires = ("a/b" => "g/e",), output_wires = ("g/out" => "a/b",))))
# 20. a misnamed field in an m bare value and a misnamed key of s together with a misnamed child in an assembly: pass ordering
struct BadBoth <: AbstractComponent end
s_init(::BadBoth) = (var"q r" = 1,)
y_types(::BadBoth) = (var"n n" = Int,)
y_state(::BadBoth, _) = (var"n n" = 1,)
s_update(::BadBoth, (; s)) = s
show_diags("store key and port key and face, one model", () -> build(Group((; b = BadBoth(), g = G(1.0)); input_wires = ("e e" => "g/e",))))
end
