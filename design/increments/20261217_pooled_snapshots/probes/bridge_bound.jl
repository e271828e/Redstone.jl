# Can a struct tie the table's type to its model's type? Stand-in types, no Redstone.
# Output on Julia 1.13.5:
#   field types concrete: true true
#   latest infers as: Union{Nothing, FloatTable}
#   mismatched pair: refused (TypeError)
struct Table{NT}; blocks::NT; end
struct Exec{T,S,B}; table::S; b::B; end
mutable struct Mdl{T,E,P}; exec::E; stepper::P; end
mutable struct Pub{S}; @atomic latest::Union{Nothing,S}; end
struct Plane{S}; published::Pub{S}; pool::Vector{S}; end
struct Sim{S<:Table, M<:Mdl{Float64,<:Exec{Float64,S}}}
    model::M
    plane::Plane{S}
end
Sim(m::M) where {S, M<:Mdl{Float64,<:Exec{Float64,S}}} = Sim{S,M}(m, Plane{S}(Pub{S}(nothing), S[]))
const FloatTable = Table{@NamedTuple{f::Vector{Float64}}}
m = Mdl{Float64,Exec{Float64,FloatTable,Int},Nothing}(Exec{Float64,FloatTable,Int}(Table((f = [1.0],)), 1), nothing)
s = Sim(m)
println("field types concrete: ", isconcretetype(fieldtype(typeof(s), :plane)), " ",
        isconcretetype(fieldtype(typeof(s), :model)))
f(s::Sim) = @atomic s.plane.published.latest
println("latest infers as: ", Base.return_types(f, (typeof(s),))[1])
try
    Sim{Table{@NamedTuple{g::Vector{Int}}}, typeof(m)}
    println("mismatched pair: accepted")
catch e
    println("mismatched pair: refused (", typeof(e), ")")
end
