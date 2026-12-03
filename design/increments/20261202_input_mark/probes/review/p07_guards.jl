# The guards the surviving mutants N01, N02 and N03 remove: an unmarked
# component's read of `u` is not `:no_feedthrough`; an author's own
# FieldError on another NamedTuple, naming a withheld face, is not classified,
# at the probe or at run time. Also N07's double mark. Run with the project of
# the tree under test: julia --project=<tree>/test p07_guards.jl <tree>
const TREE = isempty(ARGS) ? pwd() : ARGS[1]
include(joinpath(TREE, "test", "RedstoneTests.jl"))
module P07
using ..RedstoneTests
const R = RedstoneTests
import Redstone
import Redstone: AbstractComponent, NoFeedthrough, x_init, u_types, y_types, y_feedthrough, x_deriv
using Redstone: build, Simulation, init!, run!, set, StepError, BundleFieldError

# No inputs at all; y_feedthrough reads `u`.
struct NoInputsReadsU <: AbstractComponent end
x_init(::NoInputsReadsU) = 0.0
y_types(::NoInputsReadsU) = Float64
y_feedthrough(::NoInputsReadsU, (; x, u)) = x + u
x_deriv(::NoInputsReadsU, _) = 0.0

# A marked `b`, and the author's own tuple lacking a field named `b`.
const OWN = (q = 1.0,)
struct OwnTupleProbe <: AbstractComponent end
x_init(::OwnTupleProbe) = 0.0
u_types(::OwnTupleProbe) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::OwnTupleProbe) = Float64
y_feedthrough(::OwnTupleProbe, (; u)) = u.a + OWN.b
x_deriv(::OwnTupleProbe, (; u)) = u.b
struct OwnTupleLate <: AbstractComponent end
x_init(::OwnTupleLate) = 0.0
u_types(::OwnTupleLate) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::OwnTupleLate) = Float64
y_feedthrough(::OwnTupleLate, (; u, t)) = t > 0.05 ? u.a + OWN.b : u.a
x_deriv(::OwnTupleLate, (; u)) = u.b

struct DoubleMark <: AbstractComponent end
x_init(::DoubleMark) = 0.0
u_types(::DoubleMark) = (a = NoFeedthrough{NoFeedthrough{Float64}},)
y_types(::DoubleMark) = Float64
y_feedthrough(::DoubleMark, (; x)) = x
x_deriv(::DoubleMark, (; u)) = u.a

describe(err) = err === nothing ? "builds" :
    err isa Redstone.DiagnosticError{BundleFieldError} ? "BundleFieldError $(err.carried.reason)" :
    err isa Redstone.DiagnosticError ? "DiagnosticError $(typeof(err).parameters[1]) " *
        (err isa Redstone.DiagnosticError{Vector{Redstone.Diagnostic}} ?
         string([(nameof(typeof(d)), hasproperty(d, :reason) ? d.reason : nothing) for d in Redstone.diagnostics(err)]) : "") :
    err isa StepError ? "StepError{$(typeof(err.cause).name.name)}" * (err.cause isa BundleFieldError ? " $(err.cause.reason)" : "") :
    string(typeof(err))

function main()
    println("N01 no inputs, reads u:        ", describe(R.failure(() -> build(NoInputsReadsU()))))
    println("N03 own tuple at the probe:    ", describe(R.failure(() -> build(OwnTupleProbe()))))
    sim = Simulation(OwnTupleLate(); Δt_frame = 1//100)
    init!(sim, set(u = (a = 1.0, b = 2.0)))
    println("N02 own tuple at run time:     ", describe(R.failure(() -> run!(sim; t_end = 0.2))))
    println("N07 double mark:               ", describe(R.failure(() -> build(DoubleMark()))))
end
end
P07.main()
