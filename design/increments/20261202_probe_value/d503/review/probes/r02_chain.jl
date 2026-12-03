# Reviewer's probes of the fallback arm under types the tests do not hold.
# Run from the worktree root: julia --project=test -L test/repl.jl <this>
struct PV{P} <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV{P}) where {P} = (q = P,)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)
feed(P) = Group((; c = PV{P}()); input_wires = ("in" => "c/q",))
vals(P) = (b = build(feed(P); activations = (Float64, ProbeDual));
           Tuple(last(only(activation(b, T).layout.root_inputs)) for T in (Float64, ProbeDual)))
catcherr(f) = try f(); nothing catch err; err end
function show_result(label, P)
    r = catcherr(() -> vals(P))
    if r === nothing
        v = vals(P)
        println(label, " => OK nominal ", v[1])
    elseif r isa DiagnosticError
        for d in (r isa DiagnosticError{Vector{Diagnostic}} ? diagnostics(r) : [diagnostic(r)])
            println(label, " => ", typeof(d), " : ", first(split(message(d), '\n')))
        end
    else
        println(label, " => RAW ", typeof(r), " ", first(split(sprint(showerror, r), '\n')))
    end
end

# 1. Partial UnionAll default: scalar last, default on Gain{N}.
struct UnitPair{N,T}
    v::SVector{N,T}
    function UnitPair{N,T}(v) where {N,T}
        new{N,T}(v / sqrt(sum(abs2, v)))
    end
end
UnitPair{N}() where {N} = UnitPair{N,Float64}(SVector{N,Float64}(ntuple(i -> i == 1 ? 1.0 : 0.0, N)))
show_result("1 UnitPair{2,Float64} partial default", UnitPair{2,Float64})
# 1b. alias of partial
struct Band{T,L}
    v::T
    Band{T,L}(v) where {T,L} = v == L ? new{T,L}(v) : throw(ArgumentError("Band takes $L"))
end
const Band1{T} = Band{T,1}
Band1() = Band1{Float64}(1.0)
show_result("1b Band{Float64,1} alias default", Band{Float64,1})

# 2. Nested: RQuat-like inside Tuple, NamedTuple, SVector
struct RQ{T}
    w::T; x::T; y::T; z::T
    function RQ{T}(w, x, y, z) where {T}
        m = sqrt(w^2 + x^2 + y^2 + z^2)
        new{T}(w / m, x / m, y / m, z / m)
    end
end
RQ(w::T, x::T, y::T, z::T) where {T} = RQ{T}(w, x, y, z)
const RQ_CALLS = Ref(0)
RQ() = (RQ_CALLS[] += 1; RQ(1.0, 0.0, 0.0, 0.0))
for P in (RQ{Float64}, Tuple{RQ{Float64},Float64}, @NamedTuple{q::RQ{Float64}, a::Float64}, SVector{2,RQ{Float64}})
    RQ_CALLS[] = 0
    r = catcherr(() -> vals(P))
    if r === nothing
        v = vals(P)
        println("2 ", P, " => ", v[1], "  calls(two builds)=", RQ_CALLS[])
    else
        println("2 ", P, " => ERR ", typeof(r), " ", first(split(sprint(showerror, r), '\n')))
    end
end

# 3. Name's method returning a non-P: nothing, a Float64, another parameterization; side effect counted
struct NonP{T}; v::T; end
const NONP_CALLS = Ref(0)
NonP() = (NONP_CALLS[] += 1; nothing)
NONP_CALLS[] = 0
show_result("3a NonP{Float64}, name returns nothing", NonP{Float64}); println("   calls=", NONP_CALLS[])
struct NonQ{T}; v::T; end
NonQ() = 3.0
show_result("3b NonQ{Float64}, name returns Float64", NonQ{Float64})

# 4. Own vararg, name non-vararg: goes to the name
struct OwnVa{T}; a::T; end
OwnVa{T}(xs::Integer...) where {T} = OwnVa{T}(T(sum(xs; init = 0)))
OwnVa() = OwnVa(2.0)
println("4 OwnVa own which isva: ", which(OwnVa{Float64}, Tuple{}).isva)
show_result("4 OwnVa{Float64} own vararg, name default", OwnVa{Float64})

# 5. Name's default through an abstract supertype's generic zero-arg ctor
abstract type AbsDef end
(::Type{T})() where {T<:AbsDef} = T(1.0)
struct ViaAbs{T} <: AbsDef; v::T; end
show_result("5 ViaAbs{Float64} supertype generic", ViaAbs{Float64})

# 6. A name's method that throws, nested in a Tuple: frame text
struct Raises{T}; v::T; end
Raises() = error("no default for Raises")
show_result("6a Raises{Float64}", Raises{Float64})
show_result("6b Tuple{Raises{Float64},Float64}", Tuple{Raises{Float64},Float64})
show_result("6c SVector{2,Raises{Float64}}", SVector{2,Raises{Float64}})

# 7. Lift frame where the constructor takes any scalar but refuses the value
struct Positive2{T}
    v::T
    Positive2{T}(v) where {T} = v > 0 ? new{T}(v) : throw(ArgumentError("positive"))
    Positive2{T}() where {T} = new{T}(zero(T))
end
show_result("7 Positive2{Float64} default bypasses check", Positive2{Float64})
r = catcherr(() -> vals(Positive2{Float64}))
r isa DiagnosticError && println(message(diagnostic(r)))
