# --- a walked value's field names (§14.4) ---------------------------------------
# Every field the leaf walk opens is named in a leaf address, so its name is an
# identifier: in a port, a root input, an `s` value and an `m` value, at any
# depth, behind an `SArray` or a tuple index. The walk never opens a handle.

struct OddField{T}
    var"x.y"::T
    ok::T
end
struct OddDeep{T}
    inner::OddField{T}
end
struct OddHandle                                         # an opaque leaf: never opened
    var"x y"::Vector{Float64}
end
struct OddChar{T}                                        # unstorable and misnamed at once
    c::Char
    var"z z"::T
end

struct OddPorts <: AbstractComponent end
x_init(::OddPorts) = nothing
y_types(::OddPorts) = (p = OddDeep{Float64}, a = SVector{2,OddField{Float64}},
                       t = Tuple{Float64,OddField{Float64}}, nt = NamedTuple{(Symbol("k k"),),Tuple{Float64}},
                       c = OddChar{Float64})
y_feedthrough(::OddPorts, _) =
    (p = OddDeep(OddField(1.0, 2.0)), a = SVector(OddField(1.0, 2.0), OddField(1.0, 2.0)),
     t = (1.0, OddField(1.0, 2.0)), nt = NamedTuple{(Symbol("k k"),)}((1.0,)), c = OddChar('a', 1.0))

struct HandleOut <: AbstractComponent end
x_init(::HandleOut) = nothing
y_types(::HandleOut) = (h = OddHandle,)
y_feedthrough(::HandleOut, _) = (h = OddHandle([1.0]),)

struct OddRootInput <: AbstractComponent end
x_init(::OddRootInput) = nothing
u_types(::OddRootInput) = (w = OddField{Float64},)
y_types(::OddRootInput) = (y = Float64,)
y_feedthrough(::OddRootInput, (; u)) = (y = u.w.ok,)

struct OddStoreValue <: AbstractComponent end
s_init(::OddStoreValue) = (st = OddDeep(OddField(1, 2)),)
y_types(::OddStoreValue) = (n = Int,)
y_state(::OddStoreValue, _) = (n = 1,)
s_update(::OddStoreValue, (; s)) = s

struct OddModeValue <: AbstractComponent end
x_init(::OddModeValue) = (q = 0.0,)
m_init(::OddModeValue) = OddField(1, 2)
y_types(::OddModeValue) = (y = Float64,)
y_state(::OddModeValue, _) = (y = 0.0,)
x_deriv(::OddModeValue, _) = (q = 0.0,)

function build_field_names()
    @testset "every field a walked value opens is an identifier, refused with its position (§14.4)" begin
        named(d) = (d.path, d.site, d.name, d.declaration, d.entry, d.position)
        diags = diagnostics(failure(() -> build(OddPorts())))
        @test [named(d) for d in diags if d isa IllegalName] ==
              [("", :field, "x.y", :y_types, :p, "inner.x.y"), ("", :field, "x.y", :y_types, :a, "[1].x.y"),
               ("", :field, "x.y", :y_types, :t, "[2].x.y"), ("", :field, "k k", :y_types, :nt, "k k")]
        @test only(d for d in diags if d isa IllegalName && d.entry === :p).declared === OddDeep{Float64}
        # A type the walk cannot store is refused for that alone, one refusal per entry.
        @test only(d for d in diags if !(d isa IllegalName)) isa IllegalPortType
        # A handle is one leaf, so a field inside it is never looked at.
        @test build(HandleOut()) isa Build
        # A root input, at a primitive root and at an assembly root.
        for model in (OddRootInput(), Group((; r = OddRootInput()); input_wires = ("w" => "r/w",)))
            d = only(diagnostics(failure(() -> build(model))))
            @test d isa IllegalName && named(d) == ("", :field, "x.y", :root_input, :w, "x.y")
        end
        # An `s` value and a bare `m` value, which no placement sees.
        d = only(diagnostics(failure(() -> build(OddStoreValue()))))
        @test d isa IllegalName && named(d) == ("", :field, "x.y", :s_init, :st, "inner.x.y")
        d = only(diagnostics(failure(() -> build(OddModeValue()))))
        @test d isa IllegalName && named(d) == ("", :field, "x.y", :m_init, :m, "x.y")
    end
end

