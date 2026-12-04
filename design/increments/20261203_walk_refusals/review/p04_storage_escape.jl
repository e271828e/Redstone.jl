module P04
include(joinpath(@__DIR__, "common.jl"))
const SVSV = SizedVector{2,Float64,SizedVector{2,Float64,Vector{Float64}}}
const SVSUB = SizedVector{2,Float64,SubArray{Float64,1,Vector{Float64},Tuple{UnitRange{Int64}},true}}
const SVV = SizedVector{2,Float64,Vector{Float64}}
val(::Type{SVSV}) = SVSV(SVV([1.0, 2.0]))
val(::Type{SVSUB}) = SVSUB(view([1.0, 2.0, 3.0], 1:2))
val(::Type{SVV}) = SVV([1.0, 2.0])
for acts in ((), (Float64, ProbeDual))
    show_outcome("wire Pinned SVSV acts=$(length(acts))", () -> build(pair(PE{Pinned{SVSV}}(), PC{Pinned{SVSV}}()); activations = acts))
    show_outcome("wire Pinned SVSUB acts=$(length(acts))", () -> build(pair(PE{Pinned{SVSUB}}(), PC{Pinned{SVSUB}}()); activations = acts))
    show_outcome("wire SVSUB acts=$(length(acts))", () -> build(pair(PE{SVSUB}(), PC{SVSUB}()); activations = acts))
    show_outcome("wire discrete SVSUB acts=$(length(acts))", () -> build(pair(DE{SVSUB}(), DC{SVSUB}()); activations = acts))
end
println("== run the nominal SVSUB wire: what does the consumer receive, and does a gather allocate?")
# consumer that records the arriving value's type
const SEEN = Ref{Any}(nothing)
val(::Type{Float64}) = 1.0
struct Rec{P} <: AbstractComponent end
x_init(::Rec) = nothing
u_types(::Rec{P}) where {P} = (q = P,)
y_types(::Rec) = (s = Float64,)
y_feedthrough(::Rec, (; u)) = (SEEN[] = u.q; (s = 1.0,))
for P in (SVSUB, Pinned{SVSUB})
    show_outcome("run $P", () -> begin
        sim = Simulation(pair(PE{P}(), Rec{P}()); Δt_frame = 1//10)
        init!(sim)
        step!(sim; frames = 3)
        q = SEEN[]
        (typeof(q), q, parent(parent(q)))
    end)
    show_outcome("alloc per step $P", () -> begin
        sim = Simulation(pair(PE{P}(), Rec{P}()); Δt_frame = 1//10)
        init!(sim); step!(sim; frames = 3)
        a = @allocated step!(sim; frames = 100)
        a
    end)
    show_outcome("alloc per step, Float64 control", () -> begin
        sim = Simulation(pair(PE{Float64}(), Rec{Float64}()); Δt_frame = 1//10)
        init!(sim); step!(sim; frames = 3)
        a = @allocated step!(sim; frames = 100)
        a
    end)
end
end
