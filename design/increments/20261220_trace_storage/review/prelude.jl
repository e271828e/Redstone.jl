# Loads the framework, the suite's names and fixtures, and its helpers.
using Test, Random
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/review_wt"
include(joinpath(WT, "test", "repl.jl"))
include(joinpath(WT, "test", "utils.jl"))
using Redstone: RunTrace, _decoded_batches, _record!, _record_size, _largest_record, _face_types,
                TRACE_PAGE_BYTES, LOG_MAPPED

struct Mix3; a::Int8; b::Int16; c::Float32; end
struct Pad7; on::Bool; level::Float64; end
probe_value(::Type{Mix3}) = Mix3(0, 0, 0f0)
probe_value(::Type{Pad7}) = Pad7(false, 0.0)

const FUZZ_TYPES = (f = Float64, g = Float32, i8 = Int8, i = Int64, b = Bool, e = ModePhase,
                    p = Pad7, m = Mix3, v = SVector{3,Float64}, w = SVector{20,Float64},
                    t = NTuple{3,UInt8}, u = UInt16)
struct FuzzKinds <: AbstractComponent end
x_init(::FuzzKinds) = nothing
u_types(::FuzzKinds) = FUZZ_TYPES
y_types(::FuzzKinds) = (s = Float64,)
y_feedthrough(::FuzzKinds, _) = (s = 1.0,)
const FUZZ_FACES = collect(keys(FUZZ_TYPES))
fuzz_model() = Group((; k = FuzzKinds());
                     input_wires = Tuple(String(f) => "k/$(f)" for f in FUZZ_FACES))
fuzz_zero() = set(u = NamedTuple{Tuple(FUZZ_FACES)}(Tuple(probe_value(T) for T in values(FUZZ_TYPES))))

const SPECIAL = (NaN, -0.0, Inf, -Inf, reinterpret(Float64, 0x7ff8_0000_dead_beef), floatmin(), 5e-324)
randval(rng, ::Type{Float64}) = rand(rng) < 0.1 ? rand(rng, SPECIAL) : randn(rng) * 1e3
randval(rng, ::Type{Float32}) = rand(rng) < 0.1 ? NaN32 : randn(rng, Float32)
randval(rng, ::Type{T}) where {T<:Integer} = rand(rng, T)
randval(rng, ::Type{Bool}) = rand(rng, Bool)
randval(rng, ::Type{ModePhase}) = ModePhase(rand(rng, 0:2))
randval(rng, ::Type{Pad7}) = Pad7(rand(rng, Bool), randval(rng, Float64))
randval(rng, ::Type{Mix3}) = Mix3(rand(rng, Int8), rand(rng, Int16), randn(rng, Float32))
randval(rng, ::Type{SVector{N,Float64}}) where {N} = SVector{N,Float64}(ntuple(_ -> randval(rng, Float64), N))
randval(rng, ::Type{NTuple{3,UInt8}}) = (rand(rng, UInt8), rand(rng, UInt8), rand(rng, UInt8))

wide_root_inputs(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                      input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n],
                                          ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))

same_record(a::TraceBatch, b::TraceBatch) =
    a.frame == b.frame && a.writer == b.writer && length(a.entries) == length(b.entries) &&
    all(((x, y),) -> first(x) == first(y) && typeof(last(x)) === typeof(last(y)) && last(x) === last(y),
        zip(a.entries, b.entries))
same_batches(a, b) = length(a) == length(b) && all(same_record(x, y) for (x, y) in zip(a, b))
