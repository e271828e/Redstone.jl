# Every refusal site of the identifier policy, through a full build, at the patch.
# Run from the worktree: julia --startup-file=no --project=test <this file>
using Redstone, StaticArrays
import Redstone: AbstractComponent, x_init, s_init, m_init, u_types, y_types, y_state,
    y_feedthrough, x_deriv, s_update, local_wires, input_wires, output_wires,
    transparent_container, Group, build, diagnostics, DiagnosticError, message,
    input_passthrough, IllegalName, TransparentContainerUnknown

failure(f) = try f(); nothing catch err; err end
show_diags(label, f) = begin
    err = failure(f)
    println("== ", label)
    if err isa DiagnosticError
        for d in diagnostics(err)
            println("  ", nameof(typeof(d)), " ", d isa IllegalName ?
                    (d.site, d.name, d.declaration, d.entry, d.position) : "")
            println("    ", message(d))
        end
    else
        println("  built / ", err === nothing ? "no error" : err)
    end
end

struct G <: AbstractComponent; k::Float64; end
x_init(::G) = nothing
u_types(::G) = (e = Float64,)
y_types(::G) = (out = Float64,)
y_feedthrough(g::G, (; u)) = (out = g.k * u.e,)
struct Src <: AbstractComponent; k::Float64; end
x_init(::Src) = nothing
y_types(::Src) = (out = Float64,)
y_feedthrough(s::Src, b) = (out = s.k,)

for key in (Symbol("a b"), Symbol("a/b"), Symbol("a.b"), Symbol("1"), Symbol("true"), :θ, Symbol("x′"))
    show_diags("Group key $(repr(String(key)))", () -> build(Group(NamedTuple{(key,)}((Src(1.0),)))))
end

struct VarField <: AbstractComponent; var"my gain"::Src; end
local_wires(::VarField) = ()
show_diags("component field var\"my gain\"", () -> build(VarField(Src(1.0))))

struct VarContainer <: AbstractComponent; var"my units"::Tuple{Src,Src}; end
local_wires(::VarContainer) = ()
show_diags("container field var\"my units\"", () -> build(VarContainer((Src(1.0), Src(2.0)))))

struct NamedRoster <: AbstractComponent; units::NamedTuple; end
local_wires(::NamedRoster) = ()
show_diags("named container key a.b", () -> build(NamedRoster((var"a.b" = Src(1.0),))))
show_diags("named tuple container units/1 builds", () -> build(NamedRoster((r = Src(1.0),))))

struct TupleRoster2{U} <: AbstractComponent; units::U; end
local_wires(::TupleRoster2) = ()
input_wires(t::TupleRoster2) = (input_passthrough(t, "units/1")..., input_passthrough(t, "units/2")...)
show_diags("tuple container units/1 + passthrough", () -> build(TupleRoster2((G(1.0), G(2.0)))))
let b = build(TupleRoster2((G(1.0), G(2.0))))
    println("  root inputs: ", b.structure.root_inputs)
end
struct TransparentTuple{U} <: AbstractComponent; units::U; end
local_wires(::TransparentTuple) = ()
transparent_container(::TransparentTuple) = :units
show_diags("transparent tuple", () -> build(TransparentTuple((Src(1.0), Src(2.0)))))
show_diags("transparent empty tuple", () -> build(TransparentTuple(())))
show_diags("transparent empty named tuple", () -> build(TransparentTuple((;))))

show_diags("face a.b / empty / a b", () -> build(Group((; g = G(1.0)); input_wires = ("a.b" => "g/e",),
                                                         output_wires = ("g/out" => "",))))
struct BadContract <: AbstractComponent end
x_init(::BadContract) = nothing
u_types(::BadContract) = (var"a.b" = Float64, var"" = Float64)
y_types(::BadContract) = (var"true" = Float64,)
y_feedthrough(::BadContract, (; u)) = (var"true" = 1.0,)
show_diags("contract keys (primitive root)", () -> build(BadContract()))

struct BadStores <: AbstractComponent end
s_init(::BadStores) = (var"q r" = 1, ok = 2)
y_types(::BadStores) = (n = Int,)
y_state(::BadStores, (; s)) = (n = s.ok,)
s_update(::BadStores, (; s)) = s
show_diags("s_init key", () -> build(BadStores()))

struct BadX <: AbstractComponent end
x_init(::BadX) = (var"1" = 0.0,)
m_init(::BadX) = (var"a b" = false,)
y_types(::BadX) = (y = Float64,)
y_state(::BadX, b) = (y = 0.0,)
x_deriv(::BadX, b) = (var"1" = 0.0,)
show_diags("x_init and m_init keys", () -> build(BadX()))

struct Odd{T}; var"x.y"::T; ok::T; end
struct Deep{T}; inner::Odd{T}; end
struct PortOdd <: AbstractComponent end
x_init(::PortOdd) = nothing
y_types(::PortOdd) = (p = Deep{Float64}, a = SVector{2,Odd{Float64}}, t = Tuple{Float64,Odd{Float64}},
                      nt = NamedTuple{(Symbol("k k"),),Tuple{Float64}})
y_feedthrough(::PortOdd, b) = (p = Deep(Odd(1.0, 2.0)), a = SVector(Odd(1.0, 2.0), Odd(1.0, 2.0)),
                               t = (1.0, Odd(1.0, 2.0)), nt = NamedTuple{(Symbol("k k"),)}((1.0,)))
show_diags("port fields at depth, SArray, tuple, NamedTuple", () -> build(PortOdd()))

struct SOdd <: AbstractComponent end
s_init(::SOdd) = (st = Deep(Odd(1, 2)),)
y_types(::SOdd) = (n = Int,)
y_state(::SOdd, (; s)) = (n = 1,)
s_update(::SOdd, (; s)) = s
show_diags("s value field", () -> build(SOdd()))
struct MOdd <: AbstractComponent end
x_init(::MOdd) = (q = 0.0,)
m_init(::MOdd) = Odd(1, 2)
y_types(::MOdd) = (y = Float64,)
y_state(::MOdd, b) = (y = 0.0,)
x_deriv(::MOdd, b) = (q = 0.0,)
show_diags("bare m value field", () -> build(MOdd()))

struct RootOdd <: AbstractComponent end
x_init(::RootOdd) = nothing
u_types(::RootOdd) = (w = Odd{Float64},)
y_types(::RootOdd) = (y = Float64,)
y_feedthrough(::RootOdd, (; u)) = (y = u.w.ok,)
Redstone.probe_value(::Type{Odd{Float64}}) = Odd(0.0, 0.0)
show_diags("root input field (primitive root)", () -> build(RootOdd()))
show_diags("root input field (assembly root)", () -> build(Group((; r = RootOdd()); input_wires = ("w" => "r/w",))))

struct Handle; var"x y"::Vector{Float64}; end
struct Handled <: AbstractComponent end
x_init(::Handled) = nothing
y_types(::Handled) = (h = Handle,)
y_feedthrough(::Handled, b) = (h = Handle([1.0]),)
show_diags("opaque handle with an odd field builds", () -> build(Handled()))

struct MutOdd; var"x y"::Float64; end
mutable struct MutHolder; var"a b"::Float64; end
struct Both{T}; c::Char; var"z z"::T; end
struct BothPort <: AbstractComponent end
x_init(::BothPort) = nothing
y_types(::BothPort) = (b = Both{Float64},)
y_feedthrough(::BothPort, b) = (b = Both('a', 1.0),)
show_diags("unstorable and misnamed", () -> build(BothPort()))

struct Good{T}; θ::T; var"x′"::T; ω_eb_b::T; var"x!"::T; a₊b::T; end
struct GoodC <: AbstractComponent end
x_init(::GoodC) = (θ = 0.0, ω_eb_b = 0.0)
u_types(::GoodC) = (var"x′" = Float64,)
y_types(::GoodC) = (a₊b = Good{Float64},)
y_feedthrough(::GoodC, (; u)) = (a₊b = Good(1.0, 1.0, 1.0, 1.0, 1.0),)
x_deriv(::GoodC, b) = (θ = 0.0, ω_eb_b = 0.0)
show_diags("unicode names build", () -> build(Group((; θ = GoodC()); input_wires = ("x′" => "θ/x′",),
                                                     output_wires = ("θ/a₊b" => "x!",))))
