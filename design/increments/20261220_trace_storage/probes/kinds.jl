include(joinpath(@__DIR__, "..", "wt", "test", "repl.jl"))
struct PaddedLevel
    on::Bool
    level::Float64
end
probe_value(::Type{PaddedLevel}) = PaddedLevel(false, 0.0)
struct RecordedKinds <: AbstractComponent end
x_init(::RecordedKinds) = nothing
u_types(::RecordedKinds) = (p = PaddedLevel, e = ModePhase, b = Bool, v = SVector{3,Float64})
y_types(::RecordedKinds) = (s = Float64,)
y_feedthrough(::RecordedKinds, _) = (s = 1.0,)
kinds() = Group((; k = RecordedKinds());
                input_wires = ("p" => "k/p", "e" => "k/e", "b" => "k/b", "v" => "k/v"))
@show build(RecordedKinds(); activations = (Float64, ProbeDual)) isa Build
sim = Simulation(kinds(); Δt_frame = 1//10)
init!(sim, set(u = (p = PaddedLevel(false, 0.0), e = IDLE, b = false, v = SVector(0.0, 0.0, 0.0))))
stage!(sim, "p" => PaddedLevel(true, 2.5), "v" => SVector(1.0, 2.0, 3.0)); step!(sim)
stage!(sim, "e" => ON, "b" => true); step!(sim)
@show trace(sim).batches
@show sim.run.trace.page_bytes sim.run.trace.used
