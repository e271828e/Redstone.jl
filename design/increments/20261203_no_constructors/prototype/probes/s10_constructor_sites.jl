# Q3: which framework sites outside the store call a constructor of a user's
# type. Each type counts the calls of its own constructor. Run from a tree root
# with `julia --project=test s10_constructor_sites.jl <tree>`.
module S10
const TREE = ARGS[1]
include(joinpath(TREE, "test", "repl.jl"))
using Test
include(joinpath(TREE, "test", "utils.jl"))
all_diags(err) = err isa DiagnosticError ? (err.carried isa Vector ? err.carried : [err.carried]) : [err]
describe(err) = join((d isa Diagnostic ?
                      "$(nameof(typeof(d)))$(hasproperty(d, :reason) ? " :$(d.reason)" : "")" :
                      first(sprint(showerror, d), 200) for d in all_diags(err)), "; ")

println("tree: ", TREE)
const CALLS = Ref(0)
const SITES = String[]
# The first frame in the framework's own `src/` or in the probe: who called.
function record_site()
    CALLS[] += 1
    for frame in stacktrace()
        file = string(frame.file)
        if occursin("/src/", file) && !occursin("StaticArrays", file) && !occursin("julia/base", file)
            push!(SITES, string(basename(file), ":", frame.line, " ", frame.func)); return
        elseif occursin("s10_constructor_sites", file) && frame.func !== :record_site &&
               !occursin("CV", string(frame.func)) && !occursin("CP", string(frame.func))
            push!(SITES, string("probe:", frame.line)); return
        end
    end
    push!(SITES, "?")
end

# A parametric FieldVector and a parametric struct, each counting its constructor.
struct CV{T} <: FieldVector{3,T}
    a::T
    b::T
    c::T
    CV{T}(a, b, c) where {T} = (record_site(); new{T}(a, b, c))
end
CV(a::T, b::T, c::T) where {T} = CV{T}(a, b, c)
StaticArrays.similar_type(::Type{<:CV}, ::Type{T}, ::Size{(3,)}) where {T} = CV{T}
struct CP{T}
    a::T
    b::T
    CP{T}(a, b) where {T} = (record_site(); new{T}(a, b))
end
CP(a::T, b::T) where {T} = CP{T}(a, b)
probe_value(::Type{CV{Float64}}) = CV(1.0, 0.0, 0.0)
probe_value(::Type{CP{Float64}}) = CP(1.0, 0.0)

struct ReadsV{P} <: AbstractComponent end
x_init(::ReadsV) = nothing
u_types(::ReadsV{P}) where {P} = (v = P,)
y_types(::ReadsV) = (y = Float64,)
y_feedthrough(::ReadsV, (; u)) = (y = u.v.a + 2 * u.v.b,)

counted(label, f) = begin
    CALLS[] = 0
    empty!(SITES)
    result = try
        f(); "ran"
    catch err
        describe(err)
    end
    println("  ", rpad(label, 58), " constructor calls ", lpad(CALLS[], 3), "   ", result)
    isempty(SITES) || println("      sites: ", join(SITES, ", "))
end

for (P, value, other) in ((CV{Float64}, CV(0.6, 0.8, 0.0), SVector(0.6, 0.8, 0.0)),
                          (CP{Float64}, CP(0.6, 0.8), (a = 0.6, b = 0.8)))
    println("\n--- root input ", nameof(P))
    model = fed(ReadsV{P}(), :v)
    local sim
    counted("build at (Float64, LinearizeDual)",
            () -> build(model; activations = (Float64, LinearizeDual)))
    counted("Simulation + init! with the declared type",
            () -> (sim = Simulation(model; Δt_frame = 1 // 10); init!(sim, set(u = (in = value,)))))
    counted("step! 10 frames", () -> step!(sim; frames = 10))
    counted("stage! the declared type, step! 1", () -> (stage!(sim, "in" => value); step!(sim; frames = 1)))
    counted("stage! a $(nameof(typeof(other))), step! 1",
            () -> (stage!(sim, "in" => other); step!(sim; frames = 1)))
    sim2 = Simulation(model; Δt_frame = 1 // 10)
    counted("init! with a condition of a $(nameof(typeof(other)))",
            () -> init!(sim2, set(u = (in = other,))))
    sim3 = Simulation(model; Δt_frame = 1 // 10)
    init!(sim3, set(u = (in = value,)))
    counted("linearize about the current point",
            () -> linearize(sim3, taps(x = (;), u = (P <: CV ? (v = get_input_face("in[1]"),) : (;)),
                                       y = (y = get_output("c", :y),))))
    counted("linearize about a condition of the declared type",
            () -> linearize(sim3, taps(x = (;), u = (P <: CV ? (v = get_input_face("in[1]"),) : (;)),
                                       y = (y = get_output("c", :y),));
                            about = set(u = (in = value,))))
end
end
