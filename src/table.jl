# The signal table and its cell addresses, the gathers and scatters over them,
# the generated tuple walks, and the clock with its exact grid arithmetic.
# Design: §7.1, §8.2, §9.7, D-162, D-263.

# The offsets are a field, not a parameter, so the instances of one component
# type share one compiled body.
"""
The address of a cell of port type `P`, one offset per leaf eltype in
`leaf_eltypes(P)`'s order, each into its own eltype's block.
"""
struct CellAddr{P,K}
    offsets::NTuple{K,Int}
end

# Design: §9.7, D-162.
# One concrete table type per model keeps `Chunk`'s table parameter one type,
# so the chunk-type count, not the model's size, bounds the compile curve.
"""The signal table, one homogeneous `Vector` per leaf eltype, keyed by `_cell_key`."""
struct SignalTable{NT<:NamedTuple}
    blocks::NT
end

# Design: §9.4.
# Never `Symbol(L)`, which prints `L` by the printing module, and a `@generated`
# body prints from another one (code_rules.md, authoring caveats).
"""The key of the block that holds leaf eltype `L`."""
_cell_key(::Type{L}) where {L} = Symbol(sprint(show, L; context = :module => nothing))

# Design: §13.5, D-316.
# Fixed once, since `_cell_key` prints and allocates.
const STOP_FLAG_KEY = _cell_key(StopFlag)

@generated function gather_cell(table::SignalTable, addr::CellAddr{P,K}) where {P,K}
    eltypes = leaf_eltypes(P)
    binds = [:($(Symbol(:block, k)) = getfield(table.blocks, $(QuoteNode(_cell_key(L)))))
             for (k, L) in enumerate(eltypes)]
    expr = _mreconstruct_expr(P, eltypes, zeros(Int, K))
    quote
        $(Expr(:meta, :inline))
        offsets = addr.offsets
        $(binds...)
        $expr
    end
end

@generated function scatter_cell!(table::SignalTable, addr::CellAddr{P,K}, value) where {P,K}
    eltypes = leaf_eltypes(P)
    binds = [:($(Symbol(:block, k)) = getfield(table.blocks, $(QuoteNode(_cell_key(L)))))
             for (k, L) in enumerate(eltypes)]
    writes = _mflatten_expr(P, :value, eltypes, zeros(Int, K))
    quote
        $(Expr(:meta, :inline))
        offsets = addr.offsets
        $(binds...)
        $writes
        nothing
    end
end

@generated function gather_group(addrs::NamedTuple{Ns}, table) where {Ns}
    args = [:(gather_cell(table, addrs[$i])) for i in 1:length(Ns)]
    quote
        $(Expr(:meta, :inline))
        NamedTuple{$Ns}(($(args...),))
    end
end

# Design: §5.2, D-437.
"""One bundle field, a named side's `NamedTuple` or a bare side's value."""
@inline gather_input(addrs::NamedTuple, table) = gather_group(addrs, table)
@inline gather_input(addr::CellAddr, table) = gather_cell(table, addr)

# A barrier, since Julia 1.13's escape analysis of a body that only writes field
# stores costs about the cube of the gathered leaf count. A 200-wide gather
# compiled in 40 s (`design/reports/20261106_update_entry_escape_analysis/`).
@noinline gather_input_barrier(addrs, table) = gather_input(addrs, table)

# Design: §9.5, D-235.
"""Write `y` to its cells, or throw a `ConformanceFailure` where it does not conform."""
@generated function scatter_group!(table, addrs::NamedTuple{Ns}, y::NamedTuple{Ys},
                                   ::Type{T}, path::String, what::Symbol) where {Ns,Ys,T}
    Set(Ys) == Set(Ns) ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), reason = :field_set, shape = :ports,
            observed_fields = $(collect(Ys)), declared_fields = $(collect(Ns))))))
    statements = Expr[]
    for (i, port_name) in enumerate(Ns)
        declared = fieldtype(addrs, i).parameters[1]  # the cell's type, CellAddr{P,K}
        observed = fieldtype(y, port_name)
        _accepts(declared, observed, T) ||
            return :(throw(DiagnosticError(ConformanceFailure(
                path = path, what = String(what), reason = :field_type, shape = :ports,
                field = $(QuoteNode(port_name)), observed = $observed,
                declared = $declared, activation = $T))))
        push!(statements, :(scatter_cell!(table, addrs[$i], getfield(y, $(QuoteNode(port_name))))))
    end
    quote
        $(Expr(:meta, :inline))
        $(statements...)
        nothing
    end
end

# Design: D-437.
@generated function scatter_group!(table, addr::CellAddr{P,K}, y, ::Type{T}, path::String,
                                   what::Symbol) where {P,K,T}
    _accepts(P, y, T) ||
        return :(throw(DiagnosticError(ConformanceFailure(
            path = path, what = String(what), reason = :field_type, shape = :ports,
            field = $(QuoteNode(default_name(y_types))), observed = $y, declared = $P,
            activation = $T))))
    quote
        $(Expr(:meta, :inline))
        scatter_cell!(table, addr, y)
        nothing
    end
end

# Design: §9.7.
# A `Base.tail` recursion or a `map` past 32 elements allocates (code_rules.md,
# authoring caveats). A generator calls only functions defined before it, so
# this sits above every walk, here and in the files included after this one.
"""The inlined walk body, `statement(i)` for each `i` in `1:n`, then `nothing`."""
_unrolled(statement, n::Int) =
    Expr(:block, Expr(:meta, :inline), map(statement, 1:n)..., :nothing)

"""The inlined tuple of `element(i)` for each `i` in `1:n`."""
_unrolled_tuple(element, n::Int) =
    Expr(:block, Expr(:meta, :inline), Expr(:tuple, map(element, 1:n)...))

# Design: §9.8.
"""One boundary's capture, the table with a fresh copy of every block."""
capture_table(table::SignalTable{NT}) where {NT} = SignalTable(NT(_captured_blocks(table.blocks)))
@generated _captured_blocks(blocks::NamedTuple) =
    _unrolled_tuple(i -> :(copy(getfield(blocks, $i))), fieldcount(blocks))

# Design: §9.8, §11.2.
"""Copy every block of `source` into `table`'s own, and return `table`."""
capture_table!(table::SignalTable{NT}, source::SignalTable{NT}) where {NT} =
    (_copy_blocks!(table.blocks, source.blocks); table)
@generated _copy_blocks!(blocks::NamedTuple, sources::NamedTuple) =
    _unrolled(i -> :(copyto!(getfield(blocks, $i), getfield(sources, $i))), fieldcount(blocks))

# Design: §5.2, §10.4, §12.6, D-260, D-317, D-456, D-457.
# Mutable, so the zero-arg phase bodies close over one cell. A clock the model
# knows exactly is set through `_instant`, never accumulated; a stage, trial or
# `t*` clock is set off its step.
"""The clock, its time `t` in the model's scalar and its exact origin and grid integers."""
mutable struct Clock{T}
    t::T
    t₀::Rational{Int}   # the origin, exact (D-457)
    origin::Int128      # `t₀` over the common denominator
    unit::Int128        # the lattice's unit over it
    scale::Int128       # the common denominator
end
Clock{T}() where {T} = Clock{T}(zero(T), 0//1, Int128(0), Int128(0), Int128(1))

# Design: D-457.
# The doors refuse an overflowing origin before they write (`_clock_integers`).
"""
The origin and the unit over their common denominator, and that denominator, as
`Int128`s, throwing `OverflowError` past `Int128`.
"""
function _grid_integers(t₀::Rational{Int}, unit::Rational{Int})
    scale = lcm(Int128(denominator(t₀)), Int128(denominator(unit)))
    Base.Checked.checked_mul(Int128(numerator(t₀)), div(scale, denominator(t₀))),
        Base.Checked.checked_mul(Int128(numerator(unit)), div(scale, denominator(unit))), scale
end

# Design: D-458.
# Boundary zero's clock goes through `_instant` (see `_origin_clock`).
function _set_origin!(clock::Clock{T}, t₀::Rational{Int}, unit::Rational{Int}) where {T}
    (clock.origin, clock.unit, clock.scale) = _grid_integers(t₀, unit)
    clock.t₀ = t₀
    clock.t = T(_instant(clock, 0))
    nothing
end
# Design: D-458.
# Never `Float64(t₀)`, which divides the two rounded parts and sits an ulp off
# for some origins whose parts pass `2^53`.
"""The float a reader of an origin takes, boundary zero's clock."""
_origin_clock(t₀::Rational{Int}) = _nearest(Int128(numerator(t₀)), Int128(denominator(t₀)))
_origin_clock(t::Float64) = t
# Design: D-456, D-457, D-458.
# `count` stays below `2^127`, so it never wraps. `mul` and `add` are the plain
# operators in the loop and the checked ones at the door (`_clock_integers`).
"""
The float nearest the instant `t₀ + (position + i·units/steps)·unit`, `i` of
`steps` equal steps across a span of `units` past `position`.
"""
@inline function _instant(origin::Int128, unit::Int128, scale::Int128, position::Int,
                          i::Int = 0, units::Int = 0, steps::Int = 1, mul = *, add = +)
    count = Int128(position) * steps + Int128(i) * units
    _nearest(add(mul(origin, steps), mul(unit, count)), mul(scale, steps))
end

const MAX_EXACT_INTEGER = Int128(2)^53
# Design: D-458.
# Within `2^53` both parts convert exactly, so the one division rounds once.
"""The float nearest `dividend / divisor`, for `divisor > 0`."""
@inline _nearest(dividend::Int128, divisor::Int128) =
    -MAX_EXACT_INTEGER ≤ dividend ≤ MAX_EXACT_INTEGER && divisor ≤ MAX_EXACT_INTEGER ?
    Float64(dividend) / Float64(divisor) : _rounded_quotient(dividend, divisor)

# Design: D-458.
# In `UInt128`, so nothing allocates. The quotient grows to 55 bits and the
# remainder folds into its last bit, below the rounding bit, so the one
# conversion rounds to nearest.
@noinline function _rounded_quotient(dividend::Int128, divisor::Int128)
    quotient, remainder = divrem(unsigned(abs(dividend)), unsigned(divisor))
    exponent = 0
    while quotient < UInt128(1) << 54 && remainder != 0
        shift = min(leading_zeros(remainder), leading_zeros(quotient) - 73)
        next_bits, remainder = divrem(remainder << shift, unsigned(divisor))
        quotient = quotient << shift | next_bits
        exponent -= shift
    end
    magnitude = ldexp(Float64(quotient | (remainder != 0)), exponent)
    dividend < 0 ? -magnitude : magnitude
end
@inline _instant(clock::Clock, position::Int, i::Int = 0, units::Int = 0, steps::Int = 1) =
    _instant(clock.origin, clock.unit, clock.scale, position, i, units, steps)

# Design: §9.4.
activation_scalar(::Clock{T}) where {T} = T
