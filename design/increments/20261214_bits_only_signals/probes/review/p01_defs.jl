# Every cause at every site: port (cont, disc), wired entry, root-input entry,
# Pinned / NoFeedthrough entry, s_init field, m_init field, bare store.
# Checks: no crash, diagnostics, messages, show, failure descriptor + JSON.
using Redstone, StaticArrays, ForwardDiff, JSON
import Redstone: diagnostics, message, descriptor, Pinned, NoFeedthrough, AbstractComponent,
                 x_init, s_init, m_init, u_types, y_types, y_feedthrough, y_state, s_update,
                 x_deriv, Group, build, refused_position, IllegalPortType, IllegalStoreField

struct Chain2; x::Float64; next::Chain2; Chain2() = new(1.0); end
mutable struct MutFn <: Function end
mutable struct MutReal <: Real; v::Float64; end
struct HasChar; c::Char; end
struct HasSym; s::Symbol; end
struct Opt; v::Union{Nothing,Float64}; end
closure = let k = 2.0; x -> k * x end
const CL = typeof(closure)

const CASES = Any[
    (:function, CL), (:function, MutFn), (:symbol, Symbol), (:big_real, BigFloat),
    (:big_real, MutReal), (:mutable, Vector{Float64}), (:mutable, String),
    (:primitive, Char), (:primitive, Ptr{Float64}), (:not_concrete, Opt),
    (:recursive, Chain2), (:symbol, HasSym), (:primitive, HasChar),
    (:not_concrete, Real), (:not_concrete, Union{Nothing,Float64}),
]

# continuous producer of P (stage never runs: placement refuses first)
struct CEmit{P} <: AbstractComponent end
x_init(::CEmit) = nothing
y_types(::CEmit{P}) where {P} = (o = P,)
y_feedthrough(::CEmit{P}, _) where {P} = error("never")
# discrete producer
struct DEmit{P} <: AbstractComponent end
s_init(::DEmit) = nothing
y_types(::DEmit{P}) where {P} = (o = P,)
y_feedthrough(::DEmit{P}, _) where {P} = error("never")
# continuous consumer with entry E
struct CCons{E} <: AbstractComponent end
x_init(::CCons) = nothing
u_types(::CCons{E}) where {E} = (q = E,)
y_types(::CCons) = (s = Float64,)
y_feedthrough(::CCons, _) = (s = 1.0,)
# discrete consumer
struct DCons{E} <: AbstractComponent end
s_init(::DCons) = nothing
u_types(::DCons{E}) where {E} = (q = E,)
y_types(::DCons) = (s = Float64,)
y_feedthrough(::DCons, _) = (s = 1.0,)
# stores, value-carrying
struct SStore{V} <: AbstractComponent; v::V; end
s_init(c::SStore) = (a = 1, b = c.v)
s_update(::SStore, (; s)) = s
y_types(::SStore) = (s = Float64,)
y_state(::SStore, _) = (s = 1.0,)
struct SBare{V} <: AbstractComponent; v::V; end
s_init(c::SBare) = c.v
s_update(::SBare, (; s)) = s
y_types(::SBare) = (s = Float64,)
y_state(::SBare, _) = (s = 1.0,)
struct MStore{V} <: AbstractComponent; v::V; end
x_init(::MStore) = (x = 0.0,)
m_init(c::MStore) = (k = c.v,)
x_deriv(::MStore, _) = (x = 0.0,)
y_types(::MStore) = (s = Float64,)
y_state(::MStore, _) = (s = 1.0,)

failure(f) = try f(); nothing catch err; err end

value_of(P) = P === CL ? closure : P === MutFn ? MutFn() : P === Symbol ? :a : P === BigFloat ? big"1.5" :
    P === MutReal ? MutReal(1.0) : P === Vector{Float64} ? [1.0] : P === String ? "a" :
    P === Char ? 'a' : P === Ptr{Float64} ? Ptr{Float64}(0) : P === Opt ? Opt(nothing) :
    P === Chain2 ? Chain2() : P === HasSym ? HasSym(:a) : P === HasChar ? HasChar('a') :
    P === Real ? nothing : P === Union{Nothing,Float64} ? nothing : error("no value")

