# P01: the location against the generated gather, on types the tests do not
# hold, at Float64 and at LinearizeDual. Run from the review worktree:
#   julia --project=test --startup-file=no ../leaf_locations_review_probes/p01_location_vs_gather.jl
module P01
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone: CellStore, StoreBundle, _cell_key, gather_cell, scatter_cell!, leaf_types, leaf_eltypes,
                 _leaves_before, LinearizeDual, LinearizeTag

@enum Mode2 MA MB MC
struct Hnd; r::Base.RefValue{Int}; end          # opaque: immutable, not isbits
struct Pt{T}; a::T; n::Int; end
struct EO{T}; a::T; e::Mode2; h::Hnd; s::Symbol; f::typeof(sin); b::T; end
struct Empty end
struct EF{T}; a::T; e::Mode2; f::typeof(sin); b::T; end
struct Outer{T}; x::T; inner::EO{T}; y::T; end
struct Z{T}; a::T; z::SVector{0,T}; e::Empty; t0::Tuple{}; b::T; end
struct FixedMix{T}; v::T; c::Float64; w::SVector{2,T}; d::Float64; end

function located(value)
    P = typeof(value)
    eltypes = leaf_eltypes(P)
    stores = Tuple(CellStore(Vector{L}(undef, 5 + count(==(L), leaf_types(P)))) for L in eltypes)
    table = StoreBundle(NamedTuple{Tuple(_cell_key(L) for L in eltypes)}(stores))
    addr = CellAddr{P,length(eltypes)}(ntuple(i -> 2 + i, length(eltypes)))
    scatter_cell!(table, addr, value)
    table, addr
end

prefixes(chain) = [chain[1:k] for k in 0:length(chain)]

function check(value; label = string(typeof(value)))
    table, addr = located(value)
    whole = gather_cell(table, addr)
    nbad = 0; nok = 0; unresolved = String[]
    whole === value || (println("  WHOLE MISMATCH ", label); nbad += 1)
    for name in leaf_names(typeof(value))
        parsed = parse_leaf("h" * (isempty(name) || startswith(name, "[") ? name : "." * name))
        if parsed isa Redstone.LeafRefusal
            push!(unresolved, "$name => parse $(parsed.reason)"); continue
        end
        resolved = resolve_leaf(typeof(value), last(parsed))
        if !(resolved isa Tuple)
            push!(unresolved, "$name => $(resolved.reason)"); continue
        end
        chain = first(resolved)
        for sub in prefixes(chain)
            got = try gather_cell(table, _location(addr, sub)) catch err; err end
            want = _walk_data(whole, sub)
            if got === want || (got isa Number && got isa typeof(want) && isequal(got, want))
                nok += 1
            else
                nbad += 1; println("  MISMATCH $label  $sub : got $(repr(got)) want $(repr(want))")
            end
        end
    end
    println(rpad(label, 70), " ok=$nok bad=$nbad", isempty(unresolved) ? "" : "  UNRESOLVED: $unresolved")
end

D(x) = ForwardDiff.Dual{LinearizeTag}(x, ntuple(i -> Float64(i) * x, Redstone.LINEARIZE_WIDTH)...)

h = Hnd(Ref(3))
for T in (Float64, LinearizeDual)
    c(x) = T === Float64 ? x : D(x)
    println("== activation ", T === Float64 ? "Float64" : "LinearizeDual")
    check(SVector(Pt(c(1.0), 2), Pt(c(3.0), 4)); label = "SVector of structs")
    check(SMatrix{2,2}((c(1.0), 1), (c(2.0), 2), (c(3.0), 3), (c(4.0), 4)); label = "SMatrix of tuples")
    check(EO(c(1.0), MB, h, :sym, sin, c(2.0)); label = "struct enum/opaque/Symbol/function between reals")
    check(EF(c(1.0), MB, sin, c(2.0)); label = "struct enum/function between reals")
    check(Outer(c(0.5), EO(c(1.0), MB, h, :sym, sin, c(2.0)), c(3.0)); label = "opaque struct between reals")
    check((c(1.0), :sym, h, MC, c(2.0)); label = "tuple w/ Symbol+handle (opaque whole)")
    check((u = c(1.0), f = cos, m = MA, w = (c(2.0), sin)); label = "NamedTuple with function leaves")
    check(Z(c(1.0), SVector{0,T}(), Empty(), (), c(2.0)); label = "size-0 SArray, empty struct, empty tuple")
    check(FixedMix(c(1.0), 2.0, SVector(c(3.0), c(4.0)), 5.0); label = "fixed Float64 beside scalar fields")
    check((a = (c(1.0), MC), b = SVector((1, c(2.0)), (3, c(4.0))), e = Empty(), s = :q); label = "NamedTuple mix")
    check(((c(1.0),), ((c(2.0), 3),), Pt(c(4.0), 5)); label = "nested 1-tuples")
end

# Names that are no identifier
println("== names")
check(NamedTuple{(Symbol("a b"), :c)}((1.0, 2.0)); label = "NamedTuple field \"a b\"")
check(NamedTuple{(Symbol("x.y"),)}((1.0,)); label = "NamedTuple field \"x.y\"")
check(NamedTuple{(Symbol("1"),)}((1.0,)); label = "NamedTuple field \"1\"")
check(NamedTuple{(Symbol("a[1]"),)}((1.0,)); label = "NamedTuple field \"a[1]\"")
check((α = 1.0, var"β′" = 2.0); label = "NamedTuple unicode fields")
end
