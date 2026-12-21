# --- the precompile workload (§9.7) ----------------------------------------------
# A fresh process declares component types of its own, as a user's file does, then
# runs the call that built the package image. A Redstone method it still compiles
# is one the image lacks or one the declarations invalidated. `test_build.jl`'s
# specialization counts hold the other half, that a new type needs no new code.

const DECLARE_THEN_WORKLOAD = """
using Redstone, StaticArrays
import Redstone: AbstractComponent, StateEvent, x_init, s_init, m_init, u_types, y_types,
    y_state, y_feedthrough, x_deriv, s_update, state_events

struct Oscillator <: AbstractComponent end
x_init(::Oscillator) = SVector(0.0, 0.0)
u_types(::Oscillator) = Float64
y_types(::Oscillator) = Float64
y_state(::Oscillator, (; x)) = x[1]
x_deriv(::Oscillator, (; x, u)) = SVector(x[2], u - x[1] - 0.6x[2])

struct Regulator <: AbstractComponent end
s_init(::Regulator) = 0.0
u_types(::Regulator) = (r = Float64, y = Float64)
y_types(::Regulator) = (u = Float64,)
y_feedthrough(::Regulator, (; s, u)) = (u = 2.0 * (u.r - u.y) + s,)
s_update(::Regulator, (; s, u)) = s + 0.02 * (u.r - u.y)

struct Crossings <: AbstractComponent end
x_init(::Crossings) = nothing
m_init(::Crossings) = (count = 0,)
u_types(::Crossings) = Float64
y_types(::Crossings) = (count = Int,)
y_state(::Crossings, (; m)) = (count = m.count,)
state_events(::Crossings) =
    (cross = StateEvent((_, (; u)) -> u - 0.02, (_, (; m)) -> (m = (count = m.count + 1,),)),)

Redstone.workload()
"""

# A first harness stage on the workload's model. The trace names only a
# compile's root, never a static callee such as the shim `stage_writes!`.
const STAGE_ON_WORKLOAD_MODEL = """
using Redstone
import Redstone: Simulation, build, stage!
sim = Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000)
stage!(sim, "disturbance" => 0.1)
"""

# The Redstone methods a fresh process running `script` compiles. An
# instrumented process ignores the image's native code.
function compiled_in_fresh_process(script)
    julia = filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)
    mktempdir() do dir
        trace_file = joinpath(dir, "trace.jl")
        run(`$julia --project=$(Base.active_project()) --trace-compile=$trace_file -e $script`)
        filter(contains("Redstone"), readlines(trace_file))
    end
end

function test_precompile()
    @testset "declaring components costs a cold process none of the package image (§9.7, D-289)" begin
        compiled = compiled_in_fresh_process(DECLARE_THEN_WORKLOAD)
        foreach(statement -> println(first(statement, 200)), first(compiled, 20))
        @test length(compiled) == 0
    end

    @testset "the image holds the workload's harness stage, so a first one on its model compiles none (§9.7, §11.4, D-289)" begin
        staging = filter(contains("stage"), compiled_in_fresh_process(STAGE_ON_WORKLOAD_MODEL))
        foreach(statement -> println(first(statement, 200)), staging)
        @test isempty(staging)
    end
end
