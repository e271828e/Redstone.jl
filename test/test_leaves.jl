# --- the leaf walk (§7.1, §7.2) -----------------------------------------------
# The closed value vocabulary — real scalars, static arrays, isbits structs of
# the same — walked to shape a flat buffer, to name a position in it, and to
# retype a declaration at the activation scalar. A leaf whose type is not
# `Float64` does not follow it, which is what the pins and the mixed cells in
# `test_table.jl` are laid out around.

# The fixtures cover the vocabulary one shape at a time. §7.1 admits real
# scalars and `SArray`s of a common eltype, so `Body` nests a struct, a static
# vector and a static matrix, and no static array of static arrays.
struct Pose
    x::Float64
    y::Float64
end

struct Body
    pose::Pose
    v::SVector{3,Float64}
    m::SMatrix{2,2,Float64,4}
end

# Two eltypes in one value: leaves that follow the activation scalar beside a
# pinned `Int`. `Counted` meets the same two the other way round, which is what
# holds `leaf_eltypes` to the walk's order rather than a canonical one.
struct Tagged{T}
    v::SVector{2,T}
    n::Int
end

struct Counted
    n::Int
    w::Float64
end

# The shape §13.4 names an offending leaf of: a state declaration.
const StateNT = @NamedTuple{q::Float64, v::SVector{3,Float64}}

# The abstract arm of the wire relation (§4.4, §8.2, D-236): one stable face
# with several concrete producer types below it.
abstract type Handle end

struct HandleA <: Handle
    a::Float64
end

# D-238's parameters: the facts that distinguish two concrete types carrying the
# same leaves. `Labeled`'s symbol tags the type without reaching a leaf, and
# `Placement` is the parametric shape the non-parametric `Pose` above is not.
struct Labeled{S}
    v::Float64
end

struct Placement{T}
    x::T
    y::T
end

# A struct nesting bulk data (`HeightField`, `fixtures.jl`) beside a plain leaf:
# immutable, but not isbits, and refused where the walk meets the `Matrix`.
struct Framed
    f::HeightField
    s::Float64
end

# A user's mutable `Real`: a port of this type would change under its readers.
mutable struct MutableReal <: Real
    value::Float64
end

# Fields whose types are not concrete: an abstract real and an optional value.
struct AbstractFielded
    x::Real
end
struct Optional
    v::Union{Nothing,Float64}
end

# A primitive type with no leaf kind, at the top and in a field (§4.3, D-507).
primitive type Bits16 16 end
struct CharTagged
    x::Float64
    c::Char
end

# Structs that hold their own type, directly and through another struct, each
# built with the field left undefined, since no value fills it (§4.3, D-519).
struct Chain
    x::Float64
    next::Chain
    Chain() = new(1.0)
end
struct Wrap{T}
    inner::T
end
struct Looped
    w::Wrap{Looped}
    Looped() = new()
end
# Structs whose name recurs at another type: one that holds itself at another
# parameter, and an isbits one holding a larger `Wrap` inside a `Wrap` (D-521).
struct SelfAtInt{T}
    x::T
    s::SelfAtInt{Int}
end
struct WrapHolder
    w::Wrap{SVector{3,Float64}}
end
# `Float64` inside `n` nested `Wrap`s.
wrap_nest(n) = foldl((T, _) -> Wrap{T}, 1:n; init = Float64)

# A mutable callable: a function type first, refused as such (D-518).
mutable struct MutableScaler <: Function
    k::Float64
end

# The record's constructors the store never calls (§7.1, D-507): none positional, one
# on the name alone that refuses a negative, one that normalizes.
struct ZeroArgPair
    a::Float64
    b::Float64
    ZeroArgPair() = new(1.0, 0.0)
end
struct NonNegative{T}
    v::T
    NonNegative(v::T) where {T} = v ≥ 0 ? new{T}(v) : throw(ArgumentError("negative"))
end
struct Normalized{T}
    q::SVector{4,T}
    Normalized{T}(q) where {T} = new{T}(q / sqrt(sum(abs2, q)))
end
struct UnitFV <: FieldVector{3,Float64}
    x::Float64
    y::Float64
    z::Float64
    UnitFV() = new(1.0, 0.0, 0.0)
end

# One round trip at a nonzero offset into an oversized buffer: the value comes
# back identical, and only the `nleaves` entries it owns were written. `E` is
# the buffer's eltype: a cell carrying an enum needs one that holds it.
function roundtrip(v, off; E = Float64)
    n = nleaves(typeof(v))
    buffer = Vector{E}(fill(NaN, off + n + 3))
    flatten!(buffer, off, v)
    @test reconstruct(typeof(v), buffer, off) === v
    @test all(isnan, buffer[1:off])
    @test all(isnan, buffer[off+n+1:end])
end

# `_reconstruct_expr` and `_flatten_expr` over `_block_leaves` build the bodies of `table.jl`'s
# generated gather and scatter: one block bound per leaf eltype, every index
# static against `offsets`. Compiling one into a function of exactly the arguments
# the generator binds runs it with no signal table in the way. Both take a
# `block2` even at `K = 1`, where the built expression ignores it. Each returns
# the leaves the builder took from each block as it walked, and wraps the compiled
# method in `invokelatest`, which is what a method defined mid-call costs.
function mgather(P)
    leaf = _block_leaves(leaf_eltypes(P))
    e = _reconstruct_expr(leaf, P)
    fn = Core.eval(@__MODULE__, Expr(:->, Expr(:tuple, :block1, :block2, :offsets), e))
    (a...) -> Base.invokelatest(fn, a...), leaf.taken
end

function mscatter(P)
    leaf = _block_leaves(leaf_eltypes(P))
    e = _flatten_expr(leaf, P, :v)
    fn = Core.eval(@__MODULE__, Expr(:->, Expr(:tuple, :block1, :block2, :offsets, :v), e))
    (a...) -> Base.invokelatest(fn, a...), leaf.taken
end

function leaves_shape()
    @testset "the flat shape of a value type (§7.1)" begin
        @test nleaves(Float64) == 1
        @test nleaves(SVector{3,Float64}) == 3
        @test nleaves(SMatrix{2,2,Float64,4}) == 4
        @test nleaves(Pose) == 2
        @test nleaves(Body) == 9
        @test nleaves(StateNT) == 4

        # `leaf_types` is the shape counterpart of `nleaves`, so the two must
        # agree entry for entry.
        @test leaf_types(Body) == fill(Float64, 9)
        @test length(leaf_types(StateNT)) == nleaves(StateNT)
        @test leaf_types(Tagged{Float64}) == Type[Float64, Float64, Int]

        # First-appearance order over the walk, and nothing else: the same two
        # eltypes come back in whichever order the walk meets them. That order
        # is the contract layout and the signal table share.
        @test leaf_eltypes(Tagged{Float64}) == Type[Float64, Int]
        @test leaf_eltypes(Counted) == Type[Int, Float64]
        @test leaf_eltypes(Body) == Type[Float64]

        # The walk has two kinds of leaf, a real and an enum, and opens every
        # struct: a parametric field's leaves are its numbers (§4.3, D-518).
        @test leaf_types(OffsetField{Float64}) == Type[Float64, Float64]
        @test leaf_names(OffsetField{Float64}) == ["h0", "slope"]
        # The relation enters a struct as it enters any value: a field built
        # from literals is lifted at a store as at a wire (D-518).
        @test _accepts(OffsetField{D8}, OffsetField{Float64}, D8)
        @test !_accepts(OffsetField{Float64}, OffsetField{D8}, D8)
        # The value walk agrees with the type walk, the tuple arms included.
        @test collect(_leaf_values((1.0, OffsetField(2.0, 0.5)))) == [1.0, 2.0, 0.5]
        @test length(collect(_leaf_values((a = 1.0, b = 2)))) == 2

        # An enum (`Gear`, `fixtures.jl`) is a primitive type with no fields:
        # one leaf of its own eltype, pinned, and the value walk agrees.
        @test nleaves(Gear) == 1
        @test leaf_types(Gear) == Type[Gear]
        @test leaf_names(Gear) == [""]
        @test leaf_types(@NamedTuple{g::Gear, x::Float64}) == Type[Gear, Float64]
        @test leaf_names(@NamedTuple{g::Gear, x::Float64}) == ["g", "x"]
        @test collect(_leaf_values((g = down, x = 1.0))) == Any[down, 1.0]
        @test retype(D8, Gear) === Gear
        @test _accepts(Gear, Gear, D8) && !_accepts(Gear, Int, D8)
        @test refused_position(Gear) === nothing
        @test probe_value(Gear) === up

        # `StopFlag` is an enum like any other to the walk: one leaf of its own
        # eltype, and a struct field holding one is that leaf, which is what the
        # nested refusal rests on (§13.5, D-316).
        @test leaf_types(StopFlag) == [StopFlag]
        @test nleaves(StopFlag) == 1
        @test leaf_types(@NamedTuple{flag::StopFlag, x::Float64}) == Type[StopFlag, Float64]
    end
end

function leaves_refusals()
    @testset "the walk names the first type that is not isbits or not admitted, by its cause, tested in order (§4.3, D-518)" begin
        # The port type itself is spelled `""`, a field by its dotted name and an
        # element by its index.
        @test refused_position(Float64) === nothing
        @test refused_position(Bool) === nothing && refused_position(UInt8) === nothing
        @test refused_position(OffsetField{Float64}) === nothing
        @test refused_position(SizedVector{2,Float64,SVector{2,Float64}}) === nothing
        # `:symbol`: a label is an enum.
        @test refused_position(Symbol) == (:symbol, "", Symbol)
        @test refused_position(@NamedTuple{s::Symbol, x::Float64}) == (:symbol, "s", Symbol)
        @test refused_position(SVector{2,Symbol}) == (:symbol, "[1]", Symbol)
        # `:mutable`: an array, a mutable struct, and bulk data where the walk meets
        # its storage, a static array over a `Vector` included.
        @test refused_position(Vector{Symbol}) == (:mutable, "", Vector{Symbol})
        @test refused_position(Matrix{Float64}) == (:mutable, "", Matrix{Float64})
        @test refused_position(MVector{2,Float64}) == (:mutable, "", MVector{2,Float64})
        @test refused_position(HeightField) == (:mutable, "z", Matrix{Float64})
        @test refused_position(Framed) == (:mutable, "f.z", Matrix{Float64})
        @test refused_position(SVector{2,Matrix{Float64}}) == (:mutable, "[1]", Matrix{Float64})
        @test refused_position(SizedVector{2,Float64,Vector{Float64}}) == (:mutable, "data", Vector{Float64})
        # `:big_real` comes ahead of `:mutable`, so a mutable `Real` is named as a
        # `Real`, and the walk never enters one, as the `BigInt`s of a
        # `Rational{BigInt}` or the `Memory` of a `BigFloat`.
        @test refused_position(BigInt) == (:big_real, "", BigInt)
        @test refused_position(MutableReal) == (:big_real, "", MutableReal)
        @test refused_position(BigFloat) == (:big_real, "", BigFloat)
        @test refused_position(Rational{BigInt}) == (:big_real, "", Rational{BigInt})
        @test refused_position(SVector{2,BigInt}) == (:big_real, "[1]", BigInt)
        # `:primitive`: a primitive type that is neither a real nor an enum.
        @test refused_position(Char) == (:primitive, "", Char)
        @test refused_position(CharTagged) == (:primitive, "c", Char)
        @test refused_position(SVector{2,CharTagged}) == (:primitive, "[1].c", Char)
        @test refused_position(@NamedTuple{p::Ptr{Float64}}) == (:primitive, "p", Ptr{Float64})
        @test refused_position(Bits16) == (:primitive, "", Bits16)
        # `:not_concrete`: an abstract type, the abstract `Real` among them, and an
        # optional value, at the top or in a field.
        @test refused_position(Real) == (:not_concrete, "", Real)
        @test refused_position(AbstractFielded) == (:not_concrete, "x", Real)
        @test refused_position(Union{Nothing,Float64}) == (:not_concrete, "", Union{Nothing,Float64})
        @test refused_position(Optional) == (:not_concrete, "v", Union{Nothing,Float64})
        # `:function` comes first: a closure is an isbits struct, and the walk
        # would otherwise open it, or find nothing in one with no captures. A
        # mutable callable is a function type before it is a mutable one.
        for fn in (let k = 2.0; x -> k * x end, x -> 2x)
            @test isbitstype(typeof(fn))
            @test refused_position(typeof(fn)) == (:function, "", typeof(fn))
            @test refused_position(Tuple{typeof(fn),Float64}) == (:function, "[1]", typeof(fn))
        end
        @test refused_position(MutableScaler) == (:function, "", MutableScaler)
        # `:recursive`, tested last: a struct met again inside itself, named where
        # it recurs, directly or through another struct, and inside a port type.
        @test refused_position(Chain) == (:recursive, "next", Chain)
        @test refused_position(Looped) == (:recursive, "w.inner", Looped)
        @test refused_position(Tuple{Float64,Chain}) == (:recursive, "[2].next", Chain)
        # A type met twice side by side is no recursion.
        @test refused_position(Tuple{Wrap{Float64},Wrap{Float64}}) === nothing
        # A name is refused at its 33rd occurrence on the path, where no type
        # repeats, and walks as any struct up to the 32nd (D-521).
        @test refused_position(wrap_nest(33)) == (:recursive, join(fill("inner", 32), "."), Wrap{Float64})
        @test refused_position(wrap_nest(32)) === nothing
        @test refused_position(SelfAtInt{Float64}) == (:recursive, "s.s", SelfAtInt{Int})
        # A nest that ends walks as any struct, its name recurring at a smaller
        # type or a larger one, and keeps its own cause.
        @test refused_position(Wrap{Wrap{Float64}}) === nothing
        @test isbitstype(Wrap{WrapHolder}) && refused_position(Wrap{WrapHolder}) === nothing
        @test refused_position(Wrap{Wrap{Vector{Float64}}}) == (:mutable, "inner.inner", Vector{Float64})
        # The path holds a struct's ancestors alone, so 40 siblings of one name pass.
        siblings = NamedTuple{Tuple(Symbol("w", i) for i in 1:40),
                              Tuple{(Wrap{SVector{i,Float64}} for i in 1:40)...}}
        @test isbitstype(siblings) && refused_position(siblings) === nothing
    end
end

function leaves_names()
    @testset "the dotted spelling of a flat position (§7.1, §13.4)" begin
        # One name per leaf in the flat order: a nested field dotted, a static
        # array's elements indexed, the matrix's by its indices in column-major
        # order, as a selector's index step spells them (D-276).
        @test leaf_names(Pose) == ["x", "y"]
        @test leaf_names(Body) == ["pose.x", "pose.y", "v[1]", "v[2]", "v[3]",
                                   "m[1,1]", "m[2,1]", "m[1,2]", "m[2,2]"]
        @test leaf_names(StateNT) == ["q", "v[1]", "v[2]", "v[3]"]
        # An `SArray` is spelled by index, any other struct by its fields, a
        # `FieldVector` included.
        @test leaf_names(SVector{2,Pose}) == ["[1].x", "[1].y", "[2].x", "[2].y"]
        @test leaf_names(UnitFV) == ["x", "y", "z"]
        @test length(leaf_names(Body)) == nleaves(Body)
        # A tuple's elements are spelled by index, as its index step spells them
        # (§14.4), and a `NamedTuple`'s by name.
        @test leaf_names(Tuple{Float64,Tuple{Int,Float64}}) == ["[1]", "[2][1]", "[2][2]"]
        @test leaf_names(@NamedTuple{a::Tuple{Float64,Bool}, b::Float64}) == ["a[1]", "a[2]", "b"]
    end
end

function leaves_roundtrip()
    @testset "the flat round trip (§7.1)" begin
        body = Body(Pose(1.0, 2.0), SVector(3.0, 4.0, 5.0),
                    SMatrix{2,2}(6.0, 7.0, 8.0, 9.0))

        # The flat order is the walk's: fields in declaration order, a static
        # array's elements linearly, so the matrix lies down column-major.
        buffer = zeros(20)
        flatten!(buffer, 5, body)
        @test buffer[6:14] == 1.0:9.0

        # Bit-faithful both ways, at an offset, over each case of the vocabulary.
        roundtrip(1.5, 4)
        roundtrip(SVector(1.0, 2.0, 3.0), 0)
        roundtrip(Pose(1.0, 2.0), 2)
        roundtrip(body, 7)
        # A NamedTuple takes its fields as one tuple rather than positionally,
        # which is its own branch of the reconstruct builder.
        roundtrip((q = 1.0, v = SVector(2.0, 3.0, 4.0)), 3)
        # A tuple is rebuilt as a literal, since a `Tuple` type has no
        # positional constructor: the third branch of the builder.
        roundtrip((1.0, SVector(2.0, 3.0), (q = 4.0, w = 5.0)), 1)

        # An enum leaf rides as its integer through the same builders.
        roundtrip(down, 3; E = Any)
        roundtrip((g = down, x = 2.5), 1; E = Any)

        # The store calls no constructor: a struct with none positional, one
        # whose constructor refuses the stored value, one that would normalize
        # it and a `FieldVector` with none positional come back as stored, at
        # `Float64` and at the `Dual` (§7.1, D-507).
        for (P, leaves) in ((ZeroArgPair, [3.0, 4.0]), (NonNegative{Float64}, [-1.0]),
                            (Normalized{Float64}, [0.0, 0.0, 0.0, 2.0]), (UnitFV, [1.0, 2.0, 3.0]))
            value = reconstruct(P, leaves, 0)
            @test value isa P && collect(_leaf_values(value)) == leaves
            roundtrip(value, 1)
        end
        dual = reconstruct(Normalized{D8}, D8.([0.0, 0.0, 0.0, 2.0]), 0)
        @test dual isa Normalized{D8} && dual.q[4] == D8(2.0)
        @test reconstruct(NonNegative{D8}, [D8(-1.0)], 0).v == D8(-1.0)
        # A leaf of another type is no conversion: `new` refuses it.
        @test_throws TypeError reconstruct(ZeroArgPair, Any[1, 2], 0)
        # An `SHermitianCompact` is its six stored leaves, not its nine elements.
        hermitian = SHermitianCompact(SMatrix{3,3}(1.0, 2.0, 3.0, 2.0, 4.0, 5.0, 3.0, 5.0, 6.0))
        @test nleaves(typeof(hermitian)) == 6
        roundtrip(hermitian, 2)
    end
end

function leaves_mixed()
    @testset "a value whose leaves span several eltypes (§8.2)" begin
        P = Tagged{Float64}
        value = P(SVector(1.5, 2.5), 7)

        # One running base per eltype, each left at that eltype's leaf count.
        scatter, scatter_counts = mscatter(P)
        @test scatter_counts == [2, 1]
        @test scatter_counts == [count(==(L), cell_types(P)) for L in leaf_eltypes(P)]

        # Every leaf lands in its own eltype's block, at that block's own
        # offset. The `Int` is stored as an `Int`, never widened into the
        # `Float64` block.
        block1, block2 = zeros(6), zeros(Int, 4)
        scatter(block1, block2, (3, 1), value)
        @test block1 == [0.0, 0.0, 0.0, 1.5, 2.5, 0.0]
        @test block2 == [0, 7, 0, 0]

        compiled_gather, gather_counts = mgather(P)
        @test gather_counts == scatter_counts
        @test compiled_gather(block1, block2, (3, 1)) === value

        # The NamedTuple branch of the same builder.
        namedtuple_gather, _ = mgather(@NamedTuple{a::Float64, n::Int})
        @test namedtuple_gather([9.5], [4], (0, 0)) === (a = 9.5, n = 4)
        # The tuple branch, over the same two buffers.
        tuple_gather, _ = mgather(Tuple{Float64, Int, Float64})
        @test tuple_gather([9.5, 8.5], [4], (0, 0)) === (9.5, 4, 8.5)
        # An enum's cell holds its integer, so it binds that type's buffer.
        enum_gather, _ = mgather(@NamedTuple{g::Gear, x::Float64})
        @test enum_gather([Int32(down)], [9.5], (0, 0)) === (g = down, x = 9.5)

        # `K = 1` is the homogeneous case, where the builders emit the
        # single-base expressions: what `flatten!` wrote reads back through them.
        body = Body(Pose(1.0, 2.0), SVector(3.0, 4.0, 5.0),
                    SMatrix{2,2}(6.0, 7.0, 8.0, 9.0))
        buffer = zeros(12)
        flatten!(buffer, 2, body)
        homogeneous_gather, homogeneous_counts = mgather(Body)
        @test homogeneous_counts == [nleaves(Body)]
        @test homogeneous_gather(buffer, buffer, (2,)) === body
    end
end

function leaves_retype()
    @testset "the activation walk (§7.2)" begin
        @test retype(D8, Float64) === D8
        @test retype(D8, SVector{3,Float64}) === SVector{3,D8}
        @test retype(D8, Int) === Int
        @test retype(Float64, SVector{2,Float64}) === SVector{2,Float64}
        @test retype_value(D8, (q = SVector(1.0, 2.0),)).q isa SVector{2,D8}
        # Only `Float64` leaves lift; an `Int` or an enum beside them is pinned.
        @test retype_value(D8, (h = 1.0, n = 3, g = down)) == (h = D8(1.0), n = 3, g = down)

        # The wire relation's lifted candidate retypes a declaration already
        # evaluated at `T`, so the walk is idempotent and passes through anything
        # with no `Float64` position to replace — a `Union` and a `UnionAll`
        # included, which `.parameters` would have thrown on.
        @test retype(D8, retype(D8, SVector{3,Float64})) === retype(D8, SVector{3,Float64})
        @test retype(D8, Tagged{D8}) === Tagged{D8}
        @test retype(D8, AbstractVector) == AbstractVector
        @test retype(D8, Union{Float64,Int}) === Union{Float64,Int}
        # A variadic tuple's tail is no type, but the type it carries follows
        # the scalar, with its count where it has one; an `Int` tail pins.
        @test retype(D8, Tuple{Vararg{Float64}}) === Tuple{Vararg{D8}}
        @test retype(D8, Tuple{Int,Vararg{Float64,2}}) === Tuple{Int,D8,D8}
        @test retype(D8, Tuple{Vararg{Int}}) === Tuple{Vararg{Int}}

        # The contract marker and the mutable rule (D-263, D-265): `Pinned{P}` at
        # the top of an entry yields `P` at any scalar, which is also how it is
        # stripped at nominal; a mutable type's parameters pin; a parametric
        # field's scalar parameter walks.
        @test retype_entry(Marker, Pinned{Float64}) === Float64
        @test retype_entry(Float64, Pinned{SVector{3,Float64}}) === SVector{3,Float64}
        @test retype_entry(Marker, OffsetField{Float64}) === OffsetField{Marker}
        @test retype(Marker, Vector{Float64}) === Vector{Float64}
        @test retype(Marker, OffsetField{Float64}) === OffsetField{Marker}
        for P in (Vector{Float64}, OffsetField{Float64})
            @test retype(Marker, retype(Marker, P)) === retype(Marker, P)
        end
        # A stripped pin is a plain `Float64` again, so a second pass walks it:
        # that is the wire relation's lifted candidate (§8.2, D-236).
        @test retype(Marker, retype_entry(Marker, Pinned{Float64})) === Marker
        # The marker is read at the top alone (D-265): `retype` has no arm for
        # it, and `_holds_marker` finds one below the top under either spelling.
        @test _holds_marker(SVector{2,Pinned{Float64}})
        @test _holds_marker(Pinned{SVector{2,Pinned{Float64}}})
        @test !_holds_marker(Pinned{SVector{2,Float64}})
        @test !_holds_marker(OffsetField{Float64})
        @test !_holds_marker(Float64)

        # A static array's parameters walk as any struct's do: a `SizedVector`
        # over a `Vector` couples its scalar to its pinned storage, so no type
        # walks to the scalar, and one stored in an `SVector` walks (§8.2, D-507).
        @test_throws TypeError retype(D8, SizedVector{2,Float64,Vector{Float64}})
        @test _walked_type(Marker, SizedVector{2,Float64,Vector{Float64}}) === nothing
        @test retype(D8, SizedVector{2,Float64,SVector{2,Float64}}) === SizedVector{2,D8,SVector{2,D8}}
        @test retype(D8, StaticVector{3,Float64}) === StaticVector{3,D8}
        # A bound that ties a walking parameter to a pinned one leaves no walked
        # type, which `retype` throws on and `_walked_type` reads as `nothing`.
        @test_throws TypeError retype(Marker, Diagonal{Float64,Vector{Float64}})
        @test _walked_type(Marker, Diagonal{Float64,Vector{Float64}}) === nothing
        @test _walked_type(D8, SVector{3,Float64}) === SVector{3,D8}
    end
end

function leaves_wire_relation()
    @testset "the wire relation with its abstract arm (§8.2, D-236)" begin
        # A concrete entry is embed-accept leaf by leaf: a pinned entry refuses a
        # walking producer and takes a frozen one, a walking entry takes both.
        @test !_accepts_wire(SVector{3,Float64}, SVector{3,D8}, D8)
        @test _accepts_wire(SVector{3,Float64}, SVector{3,Float64}, D8)
        @test _accepts_wire(SVector{3,D8}, SVector{3,Float64}, D8)

        # exact on the type (D-238): the relation walks the two parameter lists,
        # so a field name, a non-numeric parameter and an array's mutability are
        # refused like any other mismatch, where the leafwise form passed them.
        @test !_accepts(@NamedTuple{a::Float64}, @NamedTuple{b::Float64}, D8)
        @test !_accepts(Labeled{:a}, Labeled{:b}, D8)
        @test !_accepts(SVector{3,Float64}, MVector{3,Float64}, D8)
        @test _accepts(@NamedTuple{a::D8, b::Int}, @NamedTuple{a::Float64, b::Int}, D8)
        @test !_accepts(@NamedTuple{a::D8, b::Int}, @NamedTuple{b::Int, a::Float64}, D8)
        @test _accepts(SVector{2,Placement{D8}}, SVector{2,Placement{Float64}}, D8)

        # An abstract entry has no leaves to walk, so it is decided on the whole
        # declaration: `V` as declared, or `V` with every pinned leaf lifted.
        @test _accepts_wire(AbstractVector{D8}, SVector{3,D8}, D8)
        @test _accepts_wire(AbstractVector{D8}, SVector{3,Float64}, D8)   # the lifted candidate
        @test !_accepts_wire(AbstractVector{Float64}, SVector{3,D8}, D8)
        @test _accepts_wire(Real, D8, D8)
        @test _accepts_wire(Real, Float64, D8)
        @test _accepts_wire(Handle, HandleA, D8)      # §4.4's substitutability
        # A pinned producer with no walked type is decided as declared alone.
        @test !_accepts_wire(AbstractMatrix{D8}, Diagonal{Float64,Vector{Float64}}, D8)
        @test _accepts_wire(AbstractMatrix{Float64}, Diagonal{Float64,Vector{Float64}}, D8)
        @test !_accepts_wire(Handle, Float64, D8)

        # At nominal every lift is the identity and the relation is §6.1's bound
        # check: `<:`, degenerating to equality on a concrete entry.
        @test _accepts_wire(Float64, Float64, Float64)
        @test !_accepts_wire(Bool, Float64, Float64)
        @test _accepts_wire(Real, Float64, Float64)
        @test _accepts_wire(Handle, HandleA, Float64)

        # At the marker the same relation is the walk clause: a `Marker` leaf
        # walks, everything else is pinned, and a pinned leaf satisfies either
        # entry.
        @test !_accepts_wire(Float64, Marker, Marker)
        @test _accepts_wire(Marker, Float64, Marker)
        @test _accepts_wire(Marker, Marker, Marker)
        @test _accepts_wire(Int, Int, Marker)
        @test !_accepts_wire(AbstractVector{Float64}, SVector{3,Marker}, Marker)
        @test _accepts_wire(AbstractVector{Marker}, SVector{3,Float64}, Marker)

        # A store and a wire accept by one relation (D-518): a frozen field is
        # admitted at a tolerant field entry, and a walking one is still refused
        # at a pinned entry.
        @test _accepts_wire(OffsetField{D8}, OffsetField{Float64}, D8)
        @test _accepts_wire(OffsetField{Marker}, OffsetField{Float64}, Marker)
        @test !_accepts_wire(OffsetField{Float64}, OffsetField{Marker}, Marker)

        # A `WalkingFaceAtFrozenEntry` message spells a declaration at the marker as
        # its author wrote it, and the payload keeps the type.
        # (a parametric type's printed form carries its own module, so the
        # containment rather than equality — code_rules.md's caveat.)
        @test Redstone._scalar_spelling(Marker) == "T"
        @test occursin("SVector{3, T}", Redstone._scalar_spelling(SVector{3,Marker}))
    end
end

function leaves_bare_state_write()
    @testset "a bare state is one arrival at its type, decided at generation (§9.5, D-235)" begin
        write!(buffer, value, XT, T) =
            Redstone.flatten_state!(buffer, 0, value, XT, T, "p", :x_deriv, :x_init, nothing)
        buffer = zeros(2)
        write!(buffer, 2.5, Float64, Float64)
        @test buffer[1] === 2.5
        write!(buffer, SVector(1.0, -1.0), SVector{2,Float64}, Float64)
        @test buffer == [1.0, -1.0]
        # A `Float64` embeds at a `Dual` state as a zero-partial constant.
        dual_buffer = zeros(D8, 1)
        write!(dual_buffer, 3.0, D8, D8)
        @test ForwardDiff.value(dual_buffer[1]) === 3.0 && iszero(ForwardDiff.partials(dual_buffer[1]))
        # The declared shape picks the law: a `NamedTuple` against a bare state is
        # one wrong type, and a bare value against a named state the law's first clause.
        d = diagnostic(failure(() -> write!(buffer, (q = 1.0,), Float64, Float64)))
        @test d isa ConformanceFailure && d.reason === :field_type && d.field === :x &&
              d.observed === @NamedTuple{q::Float64} && d.declared === Float64
        d = diagnostic(failure(() -> write!(buffer, 1, Float64, Float64)))
        @test d.reason === :field_type && d.field === :x && d.observed === Int
        d = diagnostic(failure(() -> write!(buffer, 1.0, @NamedTuple{q::Float64}, Float64)))
        @test d.reason === :return_type && d.field === nothing
    end
    @testset "a bare state's leaves are named by their index steps alone (§13.4)" begin
        @test leaf_names(Float64) == [""]
        @test leaf_names(SVector{2,Float64}) == ["[1]", "[2]"]
        @test leaf_names(Nothing) == String[]
    end
end

function test_leaves()
    leaves_bare_state_write()
    leaves_shape()
    leaves_refusals()
    leaves_names()
    leaves_roundtrip()
    leaves_mixed()
    leaves_retype()
    leaves_wire_relation()
end
